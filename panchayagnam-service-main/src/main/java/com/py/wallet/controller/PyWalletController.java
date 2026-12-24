package com.py.wallet.controller;

import com.py.common.dto.ApiResponse;
import com.py.entity.PyUser;
import com.py.repo.PyUserRepository;
import com.py.wallet.service.PyWalletService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.web.bind.annotation.*;

import java.util.Map;
import java.util.Optional;

@RestController
@RequestMapping("/api/v1/wallet")
@Tag(name = "Wallet", description = "Per-user wallet balance, UPI UTR approval workflow, ₹500/slot demat & IP billing")
public class PyWalletController {

    @Autowired
    private PyWalletService walletService;

    @Autowired
    private PyUserRepository pyUserRepository;

    private PyUser resolveAuthenticatedUser() {
        return walletService.resolveAuthenticatedUser();
    }

    @GetMapping("/me")
    @Operation(summary = "Get Authenticated User Wallet Summary")
    public ResponseEntity<?> getMyWallet() {
        PyUser user = resolveAuthenticatedUser();
        if (user == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(ApiResponse.error(401, "Authentication required"));
        }
        return ResponseEntity.ok(ApiResponse.success("Wallet summary", walletService.getWalletSummary(user)));
    }

    @PostMapping("/recharge")
    @Operation(summary = "Submit Wallet Payment UTR for Owner Verification")
    public ResponseEntity<?> submitWalletRecharge(@RequestBody Map<String, Object> body) {
        PyUser user = resolveAuthenticatedUser();
        if (user == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(ApiResponse.error(401, "Authentication required"));
        }
        if (body == null || !(body.get("amount") instanceof Number)) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, "Valid recharge amount is required"));
        }
        double amount = ((Number) body.get("amount")).doubleValue();
        String method = body.get("method") != null ? body.get("method").toString() : "PhonePe UPI QR";
        String utr = body.get("utr") != null ? body.get("utr").toString() : "";
        try {
            Map<String, Object> summary = walletService.submitOrProcessRecharge(user, amount, method, utr);
            String msg = "PENDING_APPROVAL".equals(summary.get("approvalStatus"))
                    ? "Payment UTR submitted! Awaiting Owner confirmation before ₹" + Math.round(amount) + " is credited."
                    : "Wallet credited successfully";
            return ResponseEntity.ok(ApiResponse.success(msg, summary));
        } catch (IllegalArgumentException e) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, e.getMessage()));
        }
    }

    @GetMapping("/razorpay/status")
    @Operation(summary = "Check whether Razorpay Instant Gateway is configured on server")
    public ResponseEntity<?> getRazorpayStatus() {
        return ResponseEntity.ok(ApiResponse.success(
                "Razorpay gateway status",
                Map.of("configured", walletService.isRazorpayConfigured())
        ));
    }

    @PostMapping("/razorpay/create-order")
    @Operation(summary = "Create Razorpay Order ID for Instant UPI/Card/NetBanking Wallet Checkout")
    public ResponseEntity<?> createRazorpayOrder(@RequestBody Map<String, Object> body) {
        PyUser user = resolveAuthenticatedUser();
        if (user == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(ApiResponse.error(401, "Authentication required"));
        }
        if (body == null || !(body.get("amount") instanceof Number)) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, "Valid payment amount is required"));
        }
        double amount = ((Number) body.get("amount")).doubleValue();
        String planLabel = body.get("plan") != null ? body.get("plan").toString() : "Wallet Recharge";
        try {
            Map<String, Object> order = walletService.createRazorpayOrder(user, amount, planLabel);
            return ResponseEntity.ok(ApiResponse.success("Razorpay order response", order));
        } catch (IllegalArgumentException e) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, e.getMessage()));
        } catch (Exception e) {
            return ResponseEntity.status(HttpStatus.BAD_GATEWAY).body(ApiResponse.error(502, e.getMessage()));
        }
    }

    @PostMapping("/razorpay/verify")
    @Operation(summary = "Verify Razorpay Checkout HMAC-SHA256 Signature & Auto-Credit Wallet")
    public ResponseEntity<?> verifyRazorpayPayment(@RequestBody Map<String, Object> body) {
        PyUser user = resolveAuthenticatedUser();
        if (user == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(ApiResponse.error(401, "Authentication required"));
        }
        if (body == null) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, "Request body required"));
        }
        String orderId = body.get("razorpayOrderId") != null ? body.get("razorpayOrderId").toString() : "";
        String paymentId = body.get("razorpayPaymentId") != null ? body.get("razorpayPaymentId").toString() : "";
        String signature = body.get("razorpaySignature") != null ? body.get("razorpaySignature").toString() : "";
        String planLabel = body.get("plan") != null ? body.get("plan").toString() : "Wallet Recharge";
        try {
            Map<String, Object> summary = walletService.verifyAndCreditRazorpayPayment(
                    user, orderId, paymentId, signature, planLabel);
            return ResponseEntity.ok(ApiResponse.success("Razorpay payment verified & wallet credited", summary));
        } catch (SecurityException se) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN).body(ApiResponse.error(403, se.getMessage()));
        } catch (IllegalArgumentException e) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, e.getMessage()));
        } catch (Exception e) {
            return ResponseEntity.status(HttpStatus.BAD_GATEWAY).body(ApiResponse.error(502, e.getMessage()));
        }
    }

    @GetMapping("/admin/requests")
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    @Operation(summary = "Owner: List All Wallet Recharge Requests")
    public ResponseEntity<?> listWalletRequests() {
        PyUser owner = resolveAuthenticatedUser();
        if (owner == null || !walletService.isOwnerExempt(owner)) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(ApiResponse.error(403, "Owner permission required"));
        }
        return ResponseEntity.ok(ApiResponse.success("Wallet recharge requests", walletService.getAllRechargeRequestsForOwner()));
    }

    @GetMapping("/admin/pending-summary")
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    @Operation(summary = "Owner: Get Pending UTR Count & Latest Requests for Live Notification Badge")
    public ResponseEntity<?> getPendingSummary() {
        PyUser owner = resolveAuthenticatedUser();
        if (owner == null || !walletService.isOwnerExempt(owner)) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(ApiResponse.error(403, "Owner permission required"));
        }
        return ResponseEntity.ok(ApiResponse.success("Pending UTR summary", walletService.getPendingSummaryForOwner()));
    }

    @GetMapping(value = "/admin/quick-action", produces = MediaType.TEXT_HTML_VALUE)
    @Operation(summary = "Signed 1-Tap Email Verification Page for Owner UTR Approval/Rejection")
    public ResponseEntity<String> renderQuickActionPage(
            @RequestParam Long id,
            @RequestParam String action,
            @RequestParam long exp,
            @RequestParam String sig) {
        return ResponseEntity.ok()
                .contentType(MediaType.TEXT_HTML)
                .body(walletService.renderQuickActionPage(id, action, exp, sig));
    }

    @PostMapping(value = "/admin/quick-action", produces = MediaType.TEXT_HTML_VALUE)
    @Operation(summary = "Execute Signed 1-Tap Owner UTR Approval/Rejection")
    public ResponseEntity<String> executeQuickAction(
            @RequestParam Long id,
            @RequestParam String action,
            @RequestParam long exp,
            @RequestParam String sig) {
        return ResponseEntity.ok()
                .contentType(MediaType.TEXT_HTML)
                .body(walletService.processQuickAction(id, action, exp, sig));
    }

    @PostMapping("/admin/requests/{id}/approve")
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    @Operation(summary = "Owner: Confirm Payment & Credit Client Wallet")
    public ResponseEntity<?> approveWalletRequest(
            @PathVariable Long id,
            @RequestBody(required = false) Map<String, Object> body) {
        PyUser owner = resolveAuthenticatedUser();
        if (owner == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(ApiResponse.error(401, "Unauthorized"));
        }
        String remarks = body != null && body.get("remarks") != null ? body.get("remarks").toString() : null;
        try {
            var updated = walletService.approveRechargeRequest(id, owner, remarks);
            return ResponseEntity.ok(ApiResponse.success("Wallet payment confirmed & credited", updated));
        } catch (SecurityException se) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN).body(ApiResponse.error(403, se.getMessage()));
        } catch (Exception e) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, e.getMessage()));
        }
    }

    @PostMapping("/admin/requests/{id}/reject")
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    @Operation(summary = "Owner: Reject Unverified Wallet Request")
    public ResponseEntity<?> rejectWalletRequest(
            @PathVariable Long id,
            @RequestBody(required = false) Map<String, Object> body) {
        PyUser owner = resolveAuthenticatedUser();
        if (owner == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(ApiResponse.error(401, "Unauthorized"));
        }
        String remarks = body != null && body.get("remarks") != null ? body.get("remarks").toString() : null;
        try {
            var updated = walletService.rejectRechargeRequest(id, owner, remarks);
            return ResponseEntity.ok(ApiResponse.success("Wallet recharge request rejected", updated));
        } catch (SecurityException se) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN).body(ApiResponse.error(403, se.getMessage()));
        } catch (Exception e) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, e.getMessage()));
        }
    }

    @PostMapping("/admin/credit-user")
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    @Operation(summary = "Owner: Directly Credit a Client Wallet After Verified Transfer")
    public ResponseEntity<?> directCreditClient(@RequestBody Map<String, Object> body) {
        PyUser owner = resolveAuthenticatedUser();
        if (owner == null || !walletService.isOwnerExempt(owner)) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(ApiResponse.error(403, "Owner permission required"));
        }
        if (body == null || !(body.get("userId") instanceof Number) || !(body.get("amount") instanceof Number)) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, "userId and amount are required"));
        }
        long userId = ((Number) body.get("userId")).longValue();
        double amount = ((Number) body.get("amount")).doubleValue();
        if (amount <= 0 || amount > 500000) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, "Invalid credit amount"));
        }
        String utr = body.get("utr") != null ? body.get("utr").toString() : "OWNER_VERIFIED";
        PyUser target = pyUserRepository.findById(userId)
                .orElseThrow(() -> new IllegalArgumentException("User not found: " + userId));
        var summary = walletService.directCreditUser(target, amount, "Owner Verified Credit", utr);
        return ResponseEntity.ok(ApiResponse.success("Client wallet credited successfully", summary));
    }
}
