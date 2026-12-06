package com.py.controller;

import com.py.common.dto.ApiResponse;
import com.py.demataccount.entity.PyBrokerAccountEntity;
import com.py.demataccount.repository.PyBrokerAccountRepository;
import com.py.entity.PySubscription;
import com.py.entity.PyUser;
import com.py.ipconfig.service.PyBrokerIpConfigService;
import com.py.repo.PySubscriptionRepository;
import com.py.repo.PyUserRepository;
import com.py.wallet.entity.PyWalletRechargeRequestEntity;
import com.py.wallet.entity.PyWalletTransactionEntity;
import com.py.wallet.repository.PyWalletRechargeRequestRepository;
import com.py.wallet.repository.PyWalletTransactionRepository;
import com.py.wallet.service.PyWalletService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;

import java.time.Duration;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.*;

@RestController
@RequestMapping("/api/v1/owner")
@PreAuthorize("hasRole('SUPER_ADMIN')")
@Tag(name = "Owner Admin Control Center", description = "Platform Owner visibility & access control over all clients, payments, Demats, and Static IPs")
public class PyOwnerAdminController {

    private static final DateTimeFormatter FMT = DateTimeFormatter.ofPattern("dd/MM/yyyy HH:mm");

    @Autowired
    private PyUserRepository pyUserRepository;

    @Autowired
    private PyBrokerAccountRepository pyBrokerAccountRepository;

    @Autowired
    private PySubscriptionRepository pySubscriptionRepository;

    @Autowired
    private PyWalletTransactionRepository walletTransactionRepository;

    @Autowired(required = false)
    private PyWalletRechargeRequestRepository rechargeRequestRepository;

    @Autowired
    private PyWalletService walletService;

    @Autowired(required = false)
    private PyBrokerIpConfigService ipConfigService;

    private PyUser requireOwnerCaller() {
        Authentication auth = SecurityContextHolder.getContext().getAuthentication();
        if (auth == null || !auth.isAuthenticated() || "anonymousUser".equalsIgnoreCase(auth.getName())) {
            return null;
        }
        String principal = auth.getName();
        PyUser caller = pyUserRepository.findByPhoneNumber(principal)
                .or(() -> pyUserRepository.findByEmail(principal))
                .orElse(null);
        if (caller == null) {
            try {
                caller = pyUserRepository.findById(Long.parseLong(principal)).orElse(null);
            } catch (NumberFormatException ignored) {}
        }
        if (caller == null || !walletService.isOwnerExempt(caller)) {
            return null;
        }
        return caller;
    }

    @GetMapping("/clients")
    @Operation(summary = "Owner: Full Client Directory with Wallets, Payments, Demats, Subscriptions & IPs")
    public ResponseEntity<?> listAllClientsOverview() {
        PyUser owner = requireOwnerCaller();
        if (owner == null) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN).body(ApiResponse.error(403, "Owner access required"));
        }

        List<PyUser> allUsers = pyUserRepository.findAll();
        allUsers.sort((a, b) -> Long.compare(
                b.getId() != null ? b.getId() : 0L,
                a.getId() != null ? a.getId() : 0L));

        Map<Long, List<PyBrokerAccountEntity>> accountsByUser = new HashMap<>();
        int totalDemats = 0;
        int dematsWithIp = 0;
        int dematsWithoutIp = 0;
        for (PyBrokerAccountEntity acc : pyBrokerAccountRepository.findAllWithUser()) {
            if (acc.getPyUser() == null || acc.getPyUser().getId() == null) continue;
            accountsByUser.computeIfAbsent(acc.getPyUser().getId(), k -> new ArrayList<>()).add(acc);
            totalDemats++;
            String regIp = acc.getBrokerRegisteredIp();
            if (regIp != null && !regIp.isBlank()
                    && !"NONE".equalsIgnoreCase(regIp)
                    && !"WITHOUT_IP".equalsIgnoreCase(regIp)) {
                dematsWithIp++;
            } else {
                dematsWithoutIp++;
            }
        }

        Map<Long, List<PyWalletTransactionEntity>> txnsByUser = new HashMap<>();
        for (PyWalletTransactionEntity txn : walletTransactionRepository.findAll()) {
            if (txn.getPyUserId() == null) continue;
            txnsByUser.computeIfAbsent(txn.getPyUserId(), k -> new ArrayList<>()).add(txn);
        }

        Map<Long, List<PyWalletRechargeRequestEntity>> reqsByUser = new HashMap<>();
        int totalPendingUtrCount = 0;
        double totalPendingUtrAmount = 0.0;
        if (rechargeRequestRepository != null) {
            for (PyWalletRechargeRequestEntity req : rechargeRequestRepository.findAllByOrderByCreatedAtDesc()) {
                if (req.getPyUserId() == null) continue;
                reqsByUser.computeIfAbsent(req.getPyUserId(), k -> new ArrayList<>()).add(req);
                if ("PENDING".equalsIgnoreCase(req.getStatus())) {
                    totalPendingUtrCount++;
                    totalPendingUtrAmount += req.getAmount() != null ? req.getAmount() : 0.0;
                }
            }
        }

        Map<Long, PySubscription> latestSubByUser = new HashMap<>();
        for (PySubscription sub : pySubscriptionRepository.findAll()) {
            if (sub.getPyUser() == null || sub.getPyUser().getId() == null) continue;
            Long uid = sub.getPyUser().getId();
            PySubscription existing = latestSubByUser.get(uid);
            if (existing == null || (sub.getCreatedAt() != null
                    && (existing.getCreatedAt() == null || sub.getCreatedAt().isAfter(existing.getCreatedAt())))) {
                latestSubByUser.put(uid, sub);
            }
        }

        int totalClients = 0;
        int activeClients = 0;
        int blockedClients = 0;
        double totalWalletLiquidity = 0.0;
        double totalCreditedAll = 0.0;

        List<Map<String, Object>> clientRows = new ArrayList<>();
        LocalDateTime now = LocalDateTime.now();

        for (PyUser u : allUsers) {
            boolean isOwnerUser = walletService.isOwnerExempt(u);
            if (!isOwnerUser) {
                totalClients++;
                if (Boolean.TRUE.equals(u.getIsActive())) activeClients++;
                else blockedClients++;
                totalWalletLiquidity += u.getWalletBalance();
            }

            List<PyBrokerAccountEntity> uAccs = accountsByUser.getOrDefault(u.getId(), List.of());
            Set<String> uniqueIps = new LinkedHashSet<>();
            List<Map<String, Object>> accDtos = new ArrayList<>();
            for (PyBrokerAccountEntity a : uAccs) {
                String cleanIp = (a.getBrokerRegisteredIp() != null && !a.getBrokerRegisteredIp().isBlank())
                        ? a.getBrokerRegisteredIp().split(":")[0].trim()
                        : "";
                if (!cleanIp.isEmpty() && !"WITHOUT_IP".equalsIgnoreCase(cleanIp) && !"NONE".equalsIgnoreCase(cleanIp)) {
                    uniqueIps.add(cleanIp);
                }
                Map<String, Object> am = new LinkedHashMap<>();
                am.put("id", a.getId());
                am.put("clientId", a.getClientId());
                am.put("userName", a.getUserName());
                am.put("brokerType", a.getBrokerType() != null ? a.getBrokerType().name() : "");
                am.put("ip", cleanIp);
                am.put("active", Boolean.TRUE.equals(a.getActive()));
                am.put("isOwn", Boolean.TRUE.equals(a.getIsOwn()));
                am.put("lastLoginStatus", a.getLastLoginStatus());
                am.put("lastLoginError", a.getLastLoginError());
                accDtos.add(am);
            }

            List<PyWalletTransactionEntity> uTxns = new ArrayList<>(txnsByUser.getOrDefault(u.getId(), List.of()));
            uTxns.sort((a, b) -> Long.compare(
                    b.getId() != null ? b.getId() : 0L,
                    a.getId() != null ? a.getId() : 0L));
            double userCredited = 0.0;
            double userSpent = 0.0;
            List<Map<String, Object>> txnDtos = new ArrayList<>();
            for (PyWalletTransactionEntity t : uTxns) {
                if ("CREDIT".equalsIgnoreCase(t.getType())) {
                    userCredited += t.getAmount() != null ? t.getAmount() : 0.0;
                } else {
                    userSpent += t.getAmount() != null ? t.getAmount() : 0.0;
                }
                if (txnDtos.size() < 15) {
                    Map<String, Object> tm = new LinkedHashMap<>();
                    tm.put("id", t.getId());
                    tm.put("title", t.getTitle());
                    tm.put("type", t.getType());
                    tm.put("amount", t.getAmount());
                    tm.put("utr", t.getReferenceId());
                    tm.put("assignedIp", t.getAssignedIp());
                    tm.put("date", t.getCreatedAt() != null ? t.getCreatedAt().format(FMT) : "");
                    txnDtos.add(tm);
                }
            }
            if (!isOwnerUser) {
                totalCreditedAll += userCredited;
            }

            List<PyWalletRechargeRequestEntity> uReqs = reqsByUser.getOrDefault(u.getId(), List.of());
            int uPendingCount = 0;
            double uPendingAmt = 0.0;
            List<Map<String, Object>> reqDtos = new ArrayList<>();
            for (PyWalletRechargeRequestEntity r : uReqs) {
                if ("PENDING".equalsIgnoreCase(r.getStatus())) {
                    uPendingCount++;
                    uPendingAmt += r.getAmount() != null ? r.getAmount() : 0.0;
                }
                if (reqDtos.size() < 10) {
                    Map<String, Object> rm = new LinkedHashMap<>();
                    rm.put("id", r.getId());
                    rm.put("amount", r.getAmount());
                    rm.put("utr", r.getUtr());
                    rm.put("status", r.getStatus());
                    rm.put("date", r.getCreatedAt() != null ? r.getCreatedAt().format(FMT) : "");
                    reqDtos.add(rm);
                }
            }

            PySubscription sub = latestSubByUser.get(u.getId());
            String subStatus = "NONE";
            long daysLeft = 0;
            String subEnd = "";
            if (isOwnerUser) {
                subStatus = "OWNER_UNLIMITED";
                daysLeft = 9999;
                subEnd = "Lifetime";
            } else if (sub != null) {
                subStatus = sub.getStatus() != null ? sub.getStatus().name() : "NONE";
                if (sub.getEndDate() != null) {
                    subEnd = sub.getEndDate().format(FMT);
                    daysLeft = Math.max(0, Duration.between(now, sub.getEndDate()).toDays());
                    if (sub.getEndDate().isBefore(now) && !"EXPIRED".equals(subStatus)) {
                        subStatus = "EXPIRED";
                    }
                }
            }

            Map<String, Object> row = new LinkedHashMap<>();
            row.put("userId", u.getId());
            row.put("pyCode", "PY-" + u.getId());
            row.put("fullName", u.getFullName());
            row.put("phoneNumber", u.getPhoneNumber());
            row.put("email", u.getEmail());
            row.put("role", u.getRole() != null ? u.getRole().name() : "USER");
            row.put("isOwner", isOwnerUser);
            row.put("isActive", Boolean.TRUE.equals(u.getIsActive()));
            row.put("isPhoneVerified", Boolean.TRUE.equals(u.getIsPhoneVerified()));
            row.put("joinedDate", u.getCreatedAt() != null ? u.getCreatedAt().format(FMT) : "");
            row.put("walletBalance", u.getWalletBalance());
            row.put("availableSlots", walletService.calculateAvailableSlots(u));
            row.put("totalCredited", userCredited);
            row.put("totalSpent", userSpent);
            row.put("pendingUtrCount", uPendingCount);
            row.put("pendingUtrAmount", uPendingAmt);
            row.put("subscriptionStatus", subStatus);
            row.put("daysRemaining", daysLeft);
            row.put("subscriptionEndDate", subEnd);
            row.put("dematCount", accDtos.size());
            row.put("assignedIps", new ArrayList<>(uniqueIps));
            row.put("accounts", accDtos);
            row.put("transactions", txnDtos);
            row.put("rechargeRequests", reqDtos);
            clientRows.add(row);
        }

        int poolSize = ipConfigService != null ? ipConfigService.getAllIpAddresses().size() : 0;

        Map<String, Object> summary = new LinkedHashMap<>();
        summary.put("totalClients", totalClients);
        summary.put("activeClients", activeClients);
        summary.put("blockedClients", blockedClients);
        summary.put("totalWalletLiquidity", totalWalletLiquidity);
        summary.put("totalPaidCredited", totalCreditedAll);
        summary.put("pendingUtrCount", totalPendingUtrCount);
        summary.put("pendingUtrAmount", totalPendingUtrAmount);
        summary.put("totalDematsConnected", totalDemats);
        summary.put("dematsWithStaticIp", dematsWithIp);
        summary.put("dematsWithoutIp", dematsWithoutIp);
        summary.put("poolTotalIps", poolSize);

        Map<String, Object> payload = new LinkedHashMap<>();
        payload.put("summary", summary);
        payload.put("clients", clientRows);
        return ResponseEntity.ok(ApiResponse.success("Owner clients control overview", payload));
    }

    @PostMapping("/clients/{userId}/access")
    @Transactional
    @Operation(summary = "Owner: Enable or Block a Client Login & Live API Access")
    public ResponseEntity<?> updateClientAccess(
            @PathVariable Long userId,
            @RequestBody Map<String, Object> body) {
        if (requireOwnerCaller() == null) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN).body(ApiResponse.error(403, "Owner access required"));
        }
        PyUser target = pyUserRepository.findById(userId)
                .orElseThrow(() -> new IllegalArgumentException("Client not found: " + userId));
        if (walletService.isOwnerExempt(target)) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, "Cannot block Platform Owner account"));
        }
        boolean active = body != null && Boolean.TRUE.equals(body.get("active"));
        target.setIsActive(active);
        pyUserRepository.save(target);
        return ResponseEntity.ok(ApiResponse.success(
                active ? ("Access enabled for " + target.getFullName()) : ("Access blocked for " + target.getFullName()),
                Map.of("userId", userId, "isActive", active)));
    }

    @PostMapping("/clients/{userId}/role")
    @Transactional
    @Operation(summary = "Owner: Promote or Demote Client Role (USER / ADMIN)")
    public ResponseEntity<?> updateClientRole(
            @PathVariable Long userId,
            @RequestBody Map<String, Object> body) {
        if (requireOwnerCaller() == null) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN).body(ApiResponse.error(403, "Owner access required"));
        }
        PyUser target = pyUserRepository.findById(userId)
                .orElseThrow(() -> new IllegalArgumentException("Client not found: " + userId));
        if (walletService.isOwnerExempt(target)) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, "Cannot change Owner role"));
        }
        String roleStr = body != null && body.get("role") != null ? body.get("role").toString().trim().toUpperCase() : "USER";
        PyUser.Role newRole = "ADMIN".equals(roleStr) ? PyUser.Role.ADMIN : PyUser.Role.USER;
        target.setRole(newRole);
        pyUserRepository.save(target);
        return ResponseEntity.ok(ApiResponse.success(
                "Updated role of " + target.getFullName() + " to " + newRole.name(),
                Map.of("userId", userId, "role", newRole.name())));
    }

    @PostMapping("/clients/{userId}/subscription")
    @Transactional
    @Operation(summary = "Owner: Grant or Extend Client Subscription Days")
    public ResponseEntity<?> grantClientSubscription(
            @PathVariable Long userId,
            @RequestBody Map<String, Object> body) {
        if (requireOwnerCaller() == null) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN).body(ApiResponse.error(403, "Owner access required"));
        }
        PyUser target = pyUserRepository.findById(userId)
                .orElseThrow(() -> new IllegalArgumentException("Client not found: " + userId));
        int days = 30;
        if (body != null && body.get("days") instanceof Number n) {
            days = Math.max(1, Math.min(3650, n.intValue()));
        }
        LocalDateTime now = LocalDateTime.now();
        PySubscription.Type subType = target.getRole() == PyUser.Role.ADMIN
                ? PySubscription.Type.ADMIN
                : PySubscription.Type.CLIENT;
        Optional<PySubscription> existingOpt = pySubscriptionRepository
                .findTopByPyUserAndTypeOrderByCreatedAtDesc(target, subType);
        PySubscription sub = existingOpt.orElseGet(PySubscription::new);
        sub.setPyUser(target);
        sub.setType(subType);
        sub.setIsTrial(false);
        sub.setStatus(PySubscription.Status.ACTIVE);
        LocalDateTime base = (sub.getEndDate() != null && sub.getEndDate().isAfter(now)) ? sub.getEndDate() : now;
        if (sub.getStartDate() == null) sub.setStartDate(now);
        sub.setEndDate(base.plusDays(days));
        sub.setPlanMonths(Math.max(1, days / 30));
        pySubscriptionRepository.save(sub);

        return ResponseEntity.ok(ApiResponse.success(
                "Granted +" + days + " subscription days to " + target.getFullName(),
                Map.of("userId", userId, "status", "ACTIVE", "endDate", sub.getEndDate().format(FMT))));
    }

    @PostMapping("/clients/{userId}/broker-accounts/{accountId}/toggle")
    @Transactional
    @Operation(summary = "Owner: Enable or Pause a Client's Demat Account")
    public ResponseEntity<?> toggleClientBrokerAccount(
            @PathVariable Long userId,
            @PathVariable Long accountId,
            @RequestBody Map<String, Object> body) {
        if (requireOwnerCaller() == null) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN).body(ApiResponse.error(403, "Owner access required"));
        }
        PyBrokerAccountEntity acc = pyBrokerAccountRepository.findById(accountId)
                .orElseThrow(() -> new IllegalArgumentException("Broker account not found: " + accountId));
        if (acc.getPyUser() == null || !Objects.equals(acc.getPyUser().getId(), userId)) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, "Broker account does not belong to user PY-" + userId));
        }
        boolean active = body != null && Boolean.TRUE.equals(body.get("active"));
        acc.setActive(active);
        pyBrokerAccountRepository.save(acc);
        return ResponseEntity.ok(ApiResponse.success(
                "Account " + acc.getClientId() + " set to " + (active ? "ACTIVE" : "PAUSED"),
                Map.of("accountId", accountId, "active", active)));
    }
}
