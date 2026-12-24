package com.py.wallet.service;

import com.py.common.util.PyJwtUtil;
import com.py.entity.PyUser;
import com.py.repo.PyUserRepository;
import com.py.service.PySubscriptionLifecycleService;
import com.py.wallet.entity.PyWalletRechargeRequestEntity;
import com.py.wallet.entity.PyWalletTransactionEntity;
import com.py.wallet.repository.PyWalletRechargeRequestRepository;
import com.py.wallet.repository.PyWalletTransactionRepository;
import jakarta.mail.internet.MimeMessage;
import jakarta.servlet.http.HttpServletRequest;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Lazy;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.mail.javamail.MimeMessageHelper;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.context.request.RequestContextHolder;
import org.springframework.web.context.request.ServletRequestAttributes;

import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.time.Duration;
import org.json.JSONObject;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.util.Base64;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;

@Service
public class PyWalletService {

    private static final Logger log = LoggerFactory.getLogger(PyWalletService.class);
    public static final double COST_PER_DEMAT_SLOT = 500.0;
    private static final DateTimeFormatter TXN_FMT = DateTimeFormatter.ofPattern("dd/MM/yyyy HH:mm");
    private static final String RUNTIME_FALLBACK_KEY = UUID.randomUUID().toString();

    @Autowired
    private PyUserRepository pyUserRepository;

    @Autowired
    private PyWalletTransactionRepository transactionRepository;

    @Autowired(required = false)
    private PyWalletRechargeRequestRepository rechargeRequestRepository;

    @Autowired(required = false)
    private JavaMailSender mailSender;

    @Autowired(required = false)
    private PyJwtUtil pyJwtUtil;

    @Autowired(required = false)
    @Lazy
    private PySubscriptionLifecycleService subscriptionLifecycleService;

    @Value("${app.mail.from:customersupport@panchayagnam.com}")
    private String mailFrom;

    @Value("${app.mail.alert-to:admin@panchayagnam.com}")
    private String mailAlertTo;

    @Value("${app.public-base-url:https://api.panchayagnam.com}")
    private String publicBaseUrl;

    @Value("${jwt.secret:}")
    private String jwtSecret;

    @Value("${razorpay.key-id:}")
    private String razorpayKeyId;

    @Value("${razorpay.key-secret:}")
    private String razorpayKeySecret;

    private final HttpClient razorpayHttpClient = HttpClient.newBuilder()
            .connectTimeout(Duration.ofSeconds(10))
            .build();

    public boolean isOwnerExempt(PyUser user) {
        if (user == null) return false;
        if (user.getRole() == PyUser.Role.SUPER_ADMIN) return true;
        if (Long.valueOf(1L).equals(user.getId()) || Long.valueOf(2L).equals(user.getId())) return true;
        String digits = user.getPhoneNumber() == null ? "" : user.getPhoneNumber().replaceAll("\\D", "");
        return digits.endsWith("9553382135") || digits.endsWith("9390076827");
    }

    /**
     * Resolves the authenticated PyUser from SecurityContext principal
     * using exact phone, normalized 10-digit/+91/91 phone, email, or JWT userId claim.
     */
    public PyUser resolveAuthenticatedUser() {
        Authentication auth = SecurityContextHolder.getContext().getAuthentication();
        if (auth == null || !auth.isAuthenticated() || "anonymousUser".equalsIgnoreCase(auth.getName())) {
            return null;
        }
        String principal = auth.getName() != null ? auth.getName().trim() : "";
        if (!principal.isEmpty()) {
            var exactPhone = pyUserRepository.findByPhoneNumber(principal);
            if (exactPhone.isPresent()) return exactPhone.get();

            String digits = principal.replaceAll("[^0-9]", "");
            if (digits.length() >= 10) {
                String phone10 = digits.substring(digits.length() - 10);
                var flex = pyUserRepository.findByPhoneNumber(phone10)
                        .or(() -> pyUserRepository.findByPhoneNumber("+91" + phone10))
                        .or(() -> pyUserRepository.findByPhoneNumber("91" + phone10));
                if (flex.isPresent()) return flex.get();
            }

            var byEmail = pyUserRepository.findByEmail(principal);
            if (byEmail.isPresent()) return byEmail.get();
        }
        if (pyJwtUtil != null && RequestContextHolder.getRequestAttributes() instanceof ServletRequestAttributes attrs) {
            try {
                HttpServletRequest req = attrs.getRequest();
                String header = req.getHeader("Authorization");
                if (header != null && header.startsWith("Bearer ")) {
                    Long jwtUid = pyJwtUtil.extractUserId(header.substring(7).trim());
                    if (jwtUid != null && jwtUid > 0) {
                        var byJwtId = pyUserRepository.findById(jwtUid);
                        if (byJwtId.isPresent()) return byJwtId.get();
                    }
                }
            } catch (Exception ignored) {}
        }
        try {
            long id = Long.parseLong(principal);
            if (id > 0) {
                return pyUserRepository.findById(id).orElse(null);
            }
        } catch (NumberFormatException ignored) {}
        return null;
    }

    public boolean hasSufficientBalanceForSlot(PyUser user) {
        if (isOwnerExempt(user)) return true;
        return user.getWalletBalance() >= COST_PER_DEMAT_SLOT;
    }

    public int calculateAvailableSlots(PyUser user) {
        if (isOwnerExempt(user)) return 999;
        return (int) Math.floor(user.getWalletBalance() / COST_PER_DEMAT_SLOT);
    }

    public Map<String, Object> getWalletSummary(PyUser user) {
        double bal = user.getWalletBalance();
        boolean owner = isOwnerExempt(user);
        List<Map<String, Object>> txns = transactionRepository
                .findTop50ByPyUserIdOrderByCreatedAtDesc(user.getId())
                .stream()
                .map(t -> {
                    Map<String, Object> m = new LinkedHashMap<>();
                    m.put("id", "TXN_" + t.getId());
                    m.put("title", t.getTitle());
                    m.put("type", t.getType());
                    m.put("amount", t.getAmount());
                    m.put("balanceAfter", t.getBalanceAfter());
                    m.put("utr", t.getReferenceId());
                    m.put("assignedIp", owner ? t.getAssignedIp() : (t.getAssignedIp() != null && !t.getAssignedIp().isBlank() ? "Protected Pool IP" : null));
                    m.put("date", t.getCreatedAt() != null ? t.getCreatedAt().format(TXN_FMT) : "");
                    m.put("status", "CONFIRMED");
                    return m;
                })
                .toList();

        double pendingAmount = 0.0;
        List<Map<String, Object>> pendingList = List.of();
        if (rechargeRequestRepository != null) {
            var allReqs = rechargeRequestRepository.findByPyUserIdOrderByCreatedAtDesc(user.getId());
            pendingAmount = allReqs.stream()
                    .filter(r -> "PENDING".equalsIgnoreCase(r.getStatus()))
                    .mapToDouble(r -> r.getAmount() != null ? r.getAmount() : 0.0)
                    .sum();
            pendingList = allReqs.stream().limit(20).map(this::mapRechargeRequest).toList();
        }

        Map<String, Object> summary = new LinkedHashMap<>();
        summary.put("userId", user.getId());
        summary.put("balance", bal);
        summary.put("pendingAmount", pendingAmount);
        summary.put("pendingRequests", pendingList);
        summary.put("costPerSlot", COST_PER_DEMAT_SLOT);
        summary.put("availableSlots", calculateAvailableSlots(user));
        summary.put("isOwnerExempt", owner);
        summary.put("transactions", txns);
        return summary;
    }

    private Map<String, Object> mapRechargeRequest(PyWalletRechargeRequestEntity r) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("id", r.getId());
        m.put("pyUserId", r.getPyUserId());
        m.put("userFullName", r.getUserFullName());
        m.put("userPhone", r.getUserPhone());
        m.put("amount", r.getAmount());
        m.put("method", r.getMethod());
        m.put("utr", r.getUtr());
        m.put("status", r.getStatus());
        m.put("adminRemarks", r.getAdminRemarks());
        m.put("date", r.getCreatedAt() != null ? r.getCreatedAt().format(TXN_FMT) : "");
        m.put("reviewedDate", r.getReviewedAt() != null ? r.getReviewedAt().format(TXN_FMT) : "");
        return m;
    }

    /**
     * Clients CANNOT instant-credit themselves without Owner payment verification.
     * Regular clients create a PENDING request with a valid UPI UTR; only Owner/SUPER_ADMIN
     * approval (or Owner direct top-up) increases walletBalance.
     */
    @Transactional
    public Map<String, Object> submitOrProcessRecharge(PyUser user, double amount, String method, String utr) {
        if (amount <= 0 || amount > 500000) {
            throw new IllegalArgumentException("Recharge amount must be between ₹1 and ₹5,00,000");
        }

        if (isOwnerExempt(user)) {
            return directCreditUser(user, amount, method != null ? method : "Owner Direct", utr);
        }

        String cleanUtr = utr == null ? "" : utr.trim();
        if (cleanUtr.length() < 8 || cleanUtr.toUpperCase().startsWith("AUTO") || cleanUtr.contains("PENDING")) {
            throw new IllegalArgumentException(
                    "Please complete the UPI QR payment and enter your valid 12-digit UPI UTR / Reference Number (minimum 8 characters).");
        }
        if (rechargeRequestRepository != null
                && rechargeRequestRepository.existsByUtrIgnoreCaseAndStatusNot(cleanUtr, "REJECTED")) {
            throw new IllegalArgumentException(
                    "This UTR (" + cleanUtr + ") has already been submitted. Wait for Owner verification.");
        }

        PyWalletRechargeRequestEntity req = new PyWalletRechargeRequestEntity();
        req.setPyUserId(user.getId());
        req.setUserFullName(user.getFullName());
        req.setUserPhone(user.getPhoneNumber());
        req.setAmount(amount);
        req.setMethod(method != null && !method.isBlank() ? method : "PhonePe UPI QR");
        req.setUtr(cleanUtr);
        req.setStatus("PENDING");
        if (rechargeRequestRepository != null) {
            rechargeRequestRepository.save(req);
            sendOwnerUtrAlertEmailAsync(req);
        }

        Map<String, Object> summary = getWalletSummary(user);
        summary.put("approvalStatus", "PENDING_APPROVAL");
        summary.put("pendingRequestId", req.getId());
        return summary;
    }

    public Map<String, Object> getPendingSummaryForOwner() {
        Map<String, Object> result = new LinkedHashMap<>();
        if (rechargeRequestRepository == null) {
            result.put("pendingCount", 0);
            result.put("pendingAmount", 0.0);
            result.put("latest", List.of());
            return result;
        }
        long count = rechargeRequestRepository.countByStatus("PENDING");
        List<PyWalletRechargeRequestEntity> pending = rechargeRequestRepository
                .findTop10ByStatusOrderByCreatedAtDesc("PENDING");
        double totalAmt = pending.stream()
                .mapToDouble(r -> r.getAmount() != null ? r.getAmount() : 0.0)
                .sum();
        result.put("pendingCount", count);
        result.put("pendingAmount", totalAmt);
        result.put("latest", pending.stream().map(this::mapRechargeRequest).toList());
        return result;
    }

    public String renderQuickActionPage(Long requestId, String action, long exp, String sig) {
        String cleanAction = action == null ? "" : action.trim().toUpperCase();
        if (!verifyQuickActionSignature(requestId, cleanAction, exp, sig)) {
            return buildHtmlResponse(false, "Invalid or Expired Approval Link",
                    "This 1-click UTR verification link is invalid or has expired. Please open Owner Panel -> Wallet Approvals in the app.");
        }
        if (rechargeRequestRepository == null) {
            return buildHtmlResponse(false, "Service Unavailable", "Wallet request repository unavailable.");
        }
        var opt = rechargeRequestRepository.findById(requestId);
        if (opt.isEmpty()) {
            return buildHtmlResponse(false, "Request Not Found", "UTR request #" + requestId + " was not found.");
        }
        PyWalletRechargeRequestEntity req = opt.get();
        if (!"PENDING".equalsIgnoreCase(req.getStatus())) {
            return buildHtmlResponse(true, "Already Processed (" + req.getStatus() + ")",
                    "UTR " + escapeHtml(req.getUtr()) + " for ₹" + Math.round(req.getAmount() != null ? req.getAmount() : 0)
                            + " (" + escapeHtml(req.getUserFullName()) + ") is already " + req.getStatus() + ".");
        }
        boolean isApprove = "APPROVE".equals(cleanAction);
        String btnColor = isApprove ? "#059669" : "#DC2626";
        String btnText = isApprove
                ? "Confirm Payment Received & Credit ₹" + Math.round(req.getAmount())
                : "Confirm Reject UTR Request";
        String base = publicBaseUrl.endsWith("/") ? publicBaseUrl.substring(0, publicBaseUrl.length() - 1) : publicBaseUrl;
        return "<!DOCTYPE html><html><head><meta charset='UTF-8'><meta name='viewport' content='width=device-width,initial-scale=1'>"
                + "<title>Owner Wallet Approval</title></head>"
                + "<body style='margin:0;padding:24px;background:#f8fafc;font-family:-apple-system,BlinkMacSystemFont,Segoe UI,Roboto,sans-serif;'>"
                + "<div style='max-width:440px;margin:20px auto;background:#fff;border-radius:14px;border:1px solid #e2e8f0;padding:24px;box-shadow:0 8px 24px rgba(15,23,42,0.08);'>"
                + "<h2 style='margin:0 0 8px;color:#0f172a;font-size:20px;'>Panchayagnam Owner Verification</h2>"
                + "<p style='margin:0 0 18px;color:#475569;font-size:13px;'>Verify PhonePe / UPI receipt before confirming:</p>"
                + "<div style='background:#f1f5f9;border-radius:10px;padding:14px;font-size:14px;line-height:1.7;color:#0f172a;'>"
                + "<div><b>Client:</b> " + escapeHtml(req.getUserFullName()) + " (" + escapeHtml(req.getUserPhone()) + ")</div>"
                + "<div><b>Amount:</b> ₹" + String.format("%.2f", req.getAmount()) + "</div>"
                + "<div><b>UPI UTR:</b> <span style='font-family:monospace;font-weight:700;'>" + escapeHtml(req.getUtr()) + "</span></div>"
                + "<div><b>User ID:</b> PY-" + req.getPyUserId() + "</div>"
                + "</div>"
                + "<form method='POST' action='" + base + "/api/v1/wallet/admin/quick-action' style='margin-top:20px;'>"
                + "<input type='hidden' name='id' value='" + requestId + "'/>"
                + "<input type='hidden' name='action' value='" + cleanAction + "'/>"
                + "<input type='hidden' name='exp' value='" + exp + "'/>"
                + "<input type='hidden' name='sig' value='" + escapeHtml(sig) + "'/>"
                + "<button type='submit' style='width:100%;padding:14px 16px;background:" + btnColor
                + ";color:#fff;border:none;border-radius:10px;font-size:15px;font-weight:800;cursor:pointer;'>" + btnText + "</button>"
                + "</form></div></body></html>";
    }

    @Transactional
    public String processQuickAction(Long requestId, String action, long exp, String sig) {
        String cleanAction = action == null ? "" : action.trim().toUpperCase();
        if (!verifyQuickActionSignature(requestId, cleanAction, exp, sig)) {
            return buildHtmlResponse(false, "Invalid or Expired Link",
                    "This 1-click verification link is invalid or expired.");
        }
        PyUser owner = resolvePrimaryOwnerUser();
        if (owner == null) {
            return buildHtmlResponse(false, "Owner Account Missing", "Could not locate owner account.");
        }
        try {
            if ("APPROVE".equals(cleanAction)) {
                Map<String, Object> res = approveRechargeRequest(requestId, owner, "1-Click Owner Email Approval");
                int cycles = (res.get("autoRenewedCycles") instanceof Number n) ? n.intValue() : 0;
                int days = (res.get("autoRenewedDays") instanceof Number n) ? n.intValue() : 0;
                String renewNote = cycles > 0
                        ? " Auto-renewed " + cycles + " active subscription cycle(s) (" + days + " days)!"
                        : "";
                return buildHtmlResponse(true, "Wallet Credited Successfully!",
                        "₹" + res.get("amount") + " has been credited to " + escapeHtml(String.valueOf(res.get("userFullName")))
                                + " (UTR: " + escapeHtml(String.valueOf(res.get("utr"))) + ")." + renewNote);
            } else if ("REJECT".equals(cleanAction)) {
                Map<String, Object> res = rejectRechargeRequest(requestId, owner, "Rejected by Owner via quick verification");
                return buildHtmlResponse(true, "Request Rejected",
                        "UTR " + escapeHtml(String.valueOf(res.get("utr"))) + " was marked REJECTED.");
            }
            return buildHtmlResponse(false, "Unsupported Action", "Unknown action: " + escapeHtml(cleanAction));
        } catch (Exception e) {
            return buildHtmlResponse(false, "Notice", e.getMessage() != null ? e.getMessage() : "Unable to process request");
        }
    }

    private PyUser resolvePrimaryOwnerUser() {
        List<PyUser> admins = pyUserRepository.findByRoleAndIsActive(PyUser.Role.SUPER_ADMIN, true);
        if (admins != null && !admins.isEmpty()) return admins.get(0);
        return pyUserRepository.findById(1L).or(() -> pyUserRepository.findById(2L)).orElse(null);
    }

    private void sendOwnerUtrAlertEmailAsync(PyWalletRechargeRequestEntity req) {
        if (mailSender == null) return;
        final Long reqId = req.getId();
        final String clientName = req.getUserFullName() != null ? req.getUserFullName() : "Client";
        final String phone = req.getUserPhone() != null ? req.getUserPhone() : "-";
        final Double amt = req.getAmount() != null ? req.getAmount() : 0.0;
        final String utrVal = req.getUtr() != null ? req.getUtr() : "-";
        final Long pyUid = req.getPyUserId();

        CompletableFuture.runAsync(() -> {
            try {
                Set<String> recipients = new LinkedHashSet<>();
                if (mailAlertTo != null && !mailAlertTo.isBlank()) {
                    for (String addr : mailAlertTo.split(",")) {
                        String clean = addr.trim();
                        if (clean.contains("@")) recipients.add(clean);
                    }
                }
                List<PyUser> superAdmins = pyUserRepository.findByRoleAndIsActive(PyUser.Role.SUPER_ADMIN, true);
                if (superAdmins != null) {
                    for (PyUser sa : superAdmins) {
                        if (sa.getEmail() != null && sa.getEmail().contains("@")) {
                            recipients.add(sa.getEmail().trim());
                        }
                    }
                }
                if (recipients.isEmpty()) return;

                long exp = Instant.now().plusSeconds(7 * 24 * 3600L).getEpochSecond();
                String base = publicBaseUrl.endsWith("/") ? publicBaseUrl.substring(0, publicBaseUrl.length() - 1) : publicBaseUrl;
                String approveSig = signQuickAction(reqId, "APPROVE", exp);
                String rejectSig = signQuickAction(reqId, "REJECT", exp);
                String approveUrl = base + "/api/v1/wallet/admin/quick-action?id=" + reqId + "&action=APPROVE&exp=" + exp + "&sig=" + approveSig;
                String rejectUrl = base + "/api/v1/wallet/admin/quick-action?id=" + reqId + "&action=REJECT&exp=" + exp + "&sig=" + rejectSig;
                String istTime = LocalDateTime.now(ZoneId.of("Asia/Kolkata")).format(DateTimeFormatter.ofPattern("dd MMM yyyy, hh:mm a")) + " IST";

                String htmlBody = "<div style='font-family:Arial,sans-serif;max-width:540px;margin:0 auto;border:1px solid #e2e8f0;border-radius:12px;overflow:hidden;'>"
                        + "<div style='background:#064e3b;color:#fff;padding:16px 20px;'>"
                        + "<h2 style='margin:0;font-size:18px;'>💰 New Client UTR Payment Submitted</h2>"
                        + "<p style='margin:4px 0 0;font-size:12px;color:#a7f3d0;'>Panchayagnam Instant Owner Alert · " + istTime + "</p></div>"
                        + "<div style='padding:20px;color:#0f172a;font-size:14px;line-height:1.6;'>"
                        + "<p style='margin-top:0;'>A client has submitted a PhonePe / UPI UTR and is waiting for wallet approval:</p>"
                        + "<table style='width:100%;border-collapse:collapse;background:#f8fafc;border-radius:8px;'>"
                        + "<tr><td style='padding:8px 12px;color:#64748b;'>Client Name</td><td style='padding:8px 12px;font-weight:700;'>" + escapeHtml(clientName) + " (PY-" + pyUid + ")</td></tr>"
                        + "<tr><td style='padding:8px 12px;color:#64748b;'>Phone</td><td style='padding:8px 12px;font-weight:700;'>" + escapeHtml(phone) + "</td></tr>"
                        + "<tr><td style='padding:8px 12px;color:#64748b;'>Amount</td><td style='padding:8px 12px;font-weight:800;color:#059669;font-size:16px;'>₹" + String.format("%.2f", amt) + "</td></tr>"
                        + "<tr><td style='padding:8px 12px;color:#64748b;'>12-Digit UTR</td><td style='padding:8px 12px;font-family:monospace;font-weight:800;font-size:15px;'>" + escapeHtml(utrVal) + "</td></tr>"
                        + "</table>"
                        + "<div style='margin-top:20px;text-align:center;'>"
                        + "<a href='" + approveUrl + "' style='display:inline-block;background:#059669;color:#fff;text-decoration:none;padding:12px 22px;border-radius:8px;font-weight:700;margin:4px;'>✅ Approve & Credit ₹" + Math.round(amt) + "</a> "
                        + "<a href='" + rejectUrl + "' style='display:inline-block;background:#dc2626;color:#fff;text-decoration:none;padding:12px 18px;border-radius:8px;font-weight:700;margin:4px;'>❌ Reject</a>"
                        + "</div>"
                        + "<p style='margin-top:16px;font-size:12px;color:#64748b;'>You can approve directly from your phone without logging in, or review inside Dashboard -> Owner Panel.</p>"
                        + "</div></div>";

                MimeMessage msg = mailSender.createMimeMessage();
                MimeMessageHelper helper = new MimeMessageHelper(msg, true, "UTF-8");
                helper.setFrom(mailFrom);
                helper.setTo(recipients.toArray(new String[0]));
                helper.setSubject("🔔 URGENT: ₹" + Math.round(amt) + " Client UTR Approval — " + clientName + " (" + phone + ")");
                helper.setText(htmlBody, true);
                mailSender.send(msg);
                log.info("Owner UTR alert email sent to {} for reqId={} utr={}", recipients, reqId, utrVal);
            } catch (Exception e) {
                log.warn("Owner UTR alert email failed for reqId={}: {}", reqId, e.getMessage());
            }
        });
    }

    private String signQuickAction(Long requestId, String action, long exp) {
        try {
            String keyStr = (jwtSecret != null && !jwtSecret.isBlank()) ? jwtSecret : RUNTIME_FALLBACK_KEY;
            String payload = requestId + ":" + action.toUpperCase() + ":" + exp;
            Mac mac = Mac.getInstance("HmacSHA256");
            mac.init(new SecretKeySpec(keyStr.getBytes(StandardCharsets.UTF_8), "HmacSHA256"));
            byte[] raw = mac.doFinal(payload.getBytes(StandardCharsets.UTF_8));
            return Base64.getUrlEncoder().withoutPadding().encodeToString(raw);
        } catch (Exception e) {
            throw new IllegalStateException("Unable to sign action", e);
        }
    }

    private boolean verifyQuickActionSignature(Long requestId, String action, long exp, String sig) {
        if (requestId == null || action == null || sig == null || sig.isBlank()) return false;
        if (Instant.now().getEpochSecond() > exp) return false;
        if (!"APPROVE".equalsIgnoreCase(action) && !"REJECT".equalsIgnoreCase(action)) return false;
        String expected = signQuickAction(requestId, action.toUpperCase(), exp);
        return MessageDigest.isEqual(expected.getBytes(StandardCharsets.UTF_8), sig.getBytes(StandardCharsets.UTF_8));
    }

    private static String escapeHtml(String s) {
        if (s == null) return "";
        return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
                .replace("\"", "&quot;").replace("'", "&#39;");
    }

    private static String buildHtmlResponse(boolean ok, String title, String message) {
        String col = ok ? "#059669" : "#DC2626";
        String icon = ok ? "✅" : "⚠️";
        return "<!DOCTYPE html><html><head><meta charset='UTF-8'><meta name='viewport' content='width=device-width,initial-scale=1'>"
                + "<title>" + escapeHtml(title) + "</title></head>"
                + "<body style='margin:0;padding:24px;background:#f8fafc;font-family:-apple-system,BlinkMacSystemFont,Segoe UI,Roboto,sans-serif;'>"
                + "<div style='max-width:440px;margin:24px auto;background:#fff;border-radius:14px;border:1px solid #e2e8f0;padding:24px;text-align:center;'>"
                + "<div style='font-size:38px;margin-bottom:8px;'>" + icon + "</div>"
                + "<h2 style='margin:0 0 10px;color:" + col + ";font-size:20px;'>" + escapeHtml(title) + "</h2>"
                + "<p style='color:#334155;font-size:14px;line-height:1.5;'>" + escapeHtml(message) + "</p>"
                + "<a href='https://panchayagnam.com/#/dashboard' style='display:inline-block;margin-top:14px;background:#0f172a;color:#fff;text-decoration:none;padding:10px 18px;border-radius:8px;font-weight:700;font-size:13px;'>Open Panchayagnam Dashboard</a>"
                + "</div></body></html>";
    }

    @Transactional
    public Map<String, Object> directCreditUser(PyUser user, double amount, String method, String referenceId) {
        double updated = user.getWalletBalance() + amount;
        user.setWalletBalance(updated);
        pyUserRepository.save(user);

        PyWalletTransactionEntity txn = new PyWalletTransactionEntity();
        txn.setPyUserId(user.getId());
        txn.setTitle("Wallet Credit via " + (method != null && !method.isBlank() ? method : "Owner Approved UPI"));
        txn.setType("CREDIT");
        txn.setAmount(amount);
        txn.setBalanceAfter(updated);
        txn.setReferenceId(referenceId);
        transactionRepository.save(txn);

        Map<String, Object> autoRenewInfo = Map.of("autoRenewed", false, "autoRenewedCycles", 0, "autoRenewedDays", 0);
        if (!isOwnerExempt(user) && amount >= COST_PER_DEMAT_SLOT && subscriptionLifecycleService != null) {
            autoRenewInfo = subscriptionLifecycleService.autoRenewAfterWalletCredit(user, amount, method, referenceId);
            user = pyUserRepository.findById(user.getId()).orElse(user);
        }

        Map<String, Object> summary = getWalletSummary(user);
        summary.put("approvalStatus", "APPROVED");
        summary.putAll(autoRenewInfo);
        return summary;
    }

    public List<Map<String, Object>> getAllRechargeRequestsForOwner() {
        if (rechargeRequestRepository == null) return List.of();
        return rechargeRequestRepository.findAllByOrderByCreatedAtDesc()
                .stream()
                .map(this::mapRechargeRequest)
                .toList();
    }

    @Transactional
    public Map<String, Object> approveRechargeRequest(Long requestId, PyUser owner, String remarks) {
        if (!isOwnerExempt(owner)) {
            throw new SecurityException("Only the Platform Owner can confirm and credit wallet recharges");
        }
        PyWalletRechargeRequestEntity req = rechargeRequestRepository.findById(requestId)
                .orElseThrow(() -> new IllegalArgumentException("Recharge request not found: " + requestId));
        if (!"PENDING".equalsIgnoreCase(req.getStatus())) {
            throw new IllegalStateException("Request is already " + req.getStatus());
        }
        PyUser targetUser = pyUserRepository.findById(req.getPyUserId())
                .orElseThrow(() -> new IllegalArgumentException("Target user not found"));

        req.setStatus("APPROVED");
        req.setReviewedBy(owner.getId());
        req.setReviewedAt(LocalDateTime.now());
        req.setAdminRemarks(remarks != null && !remarks.isBlank() ? remarks : "Payment verified & credited");
        rechargeRequestRepository.save(req);

        Map<String, Object> creditSummary = directCreditUser(
                targetUser, req.getAmount(), req.getMethod() + " (UTR: " + req.getUtr() + ")", req.getUtr());
        Map<String, Object> out = new LinkedHashMap<>(mapRechargeRequest(req));
        out.put("autoRenewed", creditSummary.getOrDefault("autoRenewed", false));
        out.put("autoRenewedCycles", creditSummary.getOrDefault("autoRenewedCycles", 0));
        out.put("autoRenewedDays", creditSummary.getOrDefault("autoRenewedDays", 0));
        return out;
    }

    @Transactional
    public Map<String, Object> rejectRechargeRequest(Long requestId, PyUser owner, String remarks) {
        if (!isOwnerExempt(owner)) {
            throw new SecurityException("Only the Platform Owner can reject wallet recharge requests");
        }
        PyWalletRechargeRequestEntity req = rechargeRequestRepository.findById(requestId)
                .orElseThrow(() -> new IllegalArgumentException("Recharge request not found: " + requestId));
        if (!"PENDING".equalsIgnoreCase(req.getStatus())) {
            throw new IllegalStateException("Request is already " + req.getStatus());
        }
        req.setStatus("REJECTED");
        req.setReviewedBy(owner.getId());
        req.setReviewedAt(LocalDateTime.now());
        req.setAdminRemarks(remarks != null && !remarks.isBlank() ? remarks : "Payment not received in PhonePe / Bank");
        rechargeRequestRepository.save(req);
        return mapRechargeRequest(req);
    }

    @Transactional
    public double deductSlotFee(PyUser user, String broker, String clientId, String assignedIp) {
        if (isOwnerExempt(user)) {
            return user.getWalletBalance();
        }
        double current = user.getWalletBalance();
        if (current < COST_PER_DEMAT_SLOT) {
            throw new IllegalStateException(
                    "Insufficient wallet balance (₹" + String.format("%.2f", current)
                            + "). Please add ₹500 to unlock a Demat account.");
        }
        double updated = current - COST_PER_DEMAT_SLOT;
        user.setWalletBalance(updated);
        pyUserRepository.save(user);

        PyWalletTransactionEntity txn = new PyWalletTransactionEntity();
        txn.setPyUserId(user.getId());
        txn.setTitle("Demat Account Slot: " + broker + " (" + clientId + ")");
        txn.setType("DEBIT");
        txn.setAmount(COST_PER_DEMAT_SLOT);
        txn.setBalanceAfter(updated);
        txn.setReferenceId(clientId);
        txn.setAssignedIp(assignedIp);
        transactionRepository.save(txn);

        return updated;
    }

    public boolean isRazorpayConfigured() {
        return razorpayKeyId != null && !razorpayKeyId.isBlank()
                && razorpayKeySecret != null && !razorpayKeySecret.isBlank();
    }

    public Map<String, Object> createRazorpayOrder(PyUser user, double amount, String planLabel) {
        if (amount < 1.0 || amount > 500000.0) {
            throw new IllegalArgumentException("Payment amount must be between ₹1 and ₹5,00,000");
        }
        if (!isRazorpayConfigured()) {
            Map<String, Object> res = new LinkedHashMap<>();
            res.put("configured", false);
            res.put("message", "Razorpay merchant keys are pending KYC configuration (set RAZORPAY_KEY_ID & RAZORPAY_KEY_SECRET on server). You can pay immediately using Manual UPI QR + UTR below.");
            return res;
        }
        long amountPaise = Math.round(amount * 100.0);
        String receipt = "PYW_" + user.getId() + "_" + System.currentTimeMillis();
        JSONObject payload = new JSONObject();
        payload.put("amount", amountPaise);
        payload.put("currency", "INR");
        payload.put("receipt", receipt);
        JSONObject notes = new JSONObject();
        notes.put("pyUserId", String.valueOf(user.getId()));
        notes.put("phone", user.getPhoneNumber() != null ? user.getPhoneNumber() : "");
        notes.put("plan", planLabel != null && !planLabel.isBlank() ? planLabel : "Wallet Recharge");
        payload.put("notes", notes);

        try {
            String creds = Base64.getEncoder().encodeToString(
                    (razorpayKeyId.trim() + ":" + razorpayKeySecret.trim()).getBytes(StandardCharsets.UTF_8));
            HttpRequest request = HttpRequest.newBuilder()
                    .uri(URI.create("https://api.razorpay.com/v1/orders"))
                    .timeout(Duration.ofSeconds(15))
                    .header("Authorization", "Basic " + creds)
                    .header("Content-Type", "application/json")
                    .POST(HttpRequest.BodyPublishers.ofString(payload.toString(), StandardCharsets.UTF_8))
                    .build();
            HttpResponse<String> response = razorpayHttpClient.send(request, HttpResponse.BodyHandlers.ofString(StandardCharsets.UTF_8));
            JSONObject respJson = new JSONObject(response.body());
            if (response.statusCode() < 200 || response.statusCode() >= 300 || !respJson.has("id")) {
                String errMsg = respJson.has("error") && respJson.getJSONObject("error").has("description")
                        ? respJson.getJSONObject("error").getString("description")
                        : "Razorpay order creation failed (HTTP " + response.statusCode() + ")";
                throw new IllegalStateException(errMsg);
            }
            Map<String, Object> out = new LinkedHashMap<>();
            out.put("configured", true);
            out.put("orderId", respJson.getString("id"));
            out.put("keyId", razorpayKeyId.trim());
            out.put("amountInPaise", amountPaise);
            out.put("amount", amount);
            out.put("currency", "INR");
            out.put("userName", user.getFullName() != null ? user.getFullName() : "Panchayagnam Client");
            out.put("userPhone", user.getPhoneNumber() != null ? user.getPhoneNumber() : "");
            out.put("userEmail", user.getEmail() != null ? user.getEmail() : "customersupport@panchayagnam.com");
            return out;
        } catch (IllegalStateException | IllegalArgumentException ex) {
            throw ex;
        } catch (Exception e) {
            throw new IllegalStateException("Unable to reach Razorpay Orders API: " + e.getMessage(), e);
        }
    }

    @Transactional
    public Map<String, Object> verifyAndCreditRazorpayPayment(
            PyUser user, String orderId, String paymentId, String signature, String planLabel) {
        if (!isRazorpayConfigured()) {
            throw new IllegalStateException("Razorpay is not configured on this server.");
        }
        if (orderId == null || orderId.isBlank() || paymentId == null || paymentId.isBlank() || signature == null || signature.isBlank()) {
            throw new IllegalArgumentException("Missing Razorpay payment verification parameters.");
        }

        String expectedHex = computeHmacSha256Hex(orderId.trim() + "|" + paymentId.trim(), razorpayKeySecret.trim());
        if (!MessageDigest.isEqual(
                expectedHex.getBytes(StandardCharsets.UTF_8),
                signature.trim().toLowerCase().getBytes(StandardCharsets.UTF_8))) {
            throw new SecurityException("Invalid Razorpay payment signature.");
        }

        if (transactionRepository.existsByReferenceId(paymentId.trim())) {
            Map<String, Object> existingSummary = getWalletSummary(user);
            existingSummary.put("approvalStatus", "APPROVED");
            existingSummary.put("alreadyProcessed", true);
            return existingSummary;
        }

        // Fetch authoritative captured/authorized amount directly from Razorpay API so client cannot tamper amount
        double verifiedAmountInr;
        try {
            String creds = Base64.getEncoder().encodeToString(
                    (razorpayKeyId.trim() + ":" + razorpayKeySecret.trim()).getBytes(StandardCharsets.UTF_8));
            HttpRequest req = HttpRequest.newBuilder()
                    .uri(URI.create("https://api.razorpay.com/v1/payments/" + paymentId.trim()))
                    .timeout(Duration.ofSeconds(15))
                    .header("Authorization", "Basic " + creds)
                    .GET()
                    .build();
            HttpResponse<String> resp = razorpayHttpClient.send(req, HttpResponse.BodyHandlers.ofString(StandardCharsets.UTF_8));
            JSONObject payJson = new JSONObject(resp.body());
            if (resp.statusCode() < 200 || resp.statusCode() >= 300) {
                throw new IllegalStateException("Unable to confirm Razorpay payment status (HTTP " + resp.statusCode() + ")");
            }
            String respOrderId = payJson.optString("order_id", "");
            if (!orderId.trim().equals(respOrderId)) {
                throw new SecurityException("Razorpay order mismatch for payment " + paymentId);
            }
            String status = payJson.optString("status", "").toLowerCase();
            if (!"captured".equals(status) && !"authorized".equals(status)) {
                throw new IllegalStateException("Payment is not captured/authorized (status: " + status + ")");
            }
            long paise = payJson.optLong("amount", 0L);
            if (paise <= 0) {
                throw new IllegalStateException("Invalid verified Razorpay amount.");
            }
            verifiedAmountInr = paise / 100.0;
        } catch (IllegalStateException | IllegalArgumentException | SecurityException ex) {
            throw ex;
        } catch (Exception e) {
            throw new IllegalStateException("Failed to verify payment with Razorpay API: " + e.getMessage(), e);
        }

        String methodLabel = "Razorpay Instant" + (planLabel != null && !planLabel.isBlank() ? " · " + planLabel : "");
        return directCreditUser(user, verifiedAmountInr, methodLabel, paymentId.trim());
    }

    private static String computeHmacSha256Hex(String payload, String secret) {
        try {
            Mac mac = Mac.getInstance("HmacSHA256");
            mac.init(new SecretKeySpec(secret.getBytes(StandardCharsets.UTF_8), "HmacSHA256"));
            byte[] raw = mac.doFinal(payload.getBytes(StandardCharsets.UTF_8));
            StringBuilder hex = new StringBuilder(raw.length * 2);
            for (byte b : raw) {
                hex.append(String.format("%02x", b));
            }
            return hex.toString();
        } catch (Exception e) {
            throw new IllegalStateException("Unable to compute HMAC-SHA256 signature", e);
        }
    }
}
