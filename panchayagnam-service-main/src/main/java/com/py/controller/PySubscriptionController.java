package com.py.controller;

import com.py.common.dto.ApiResponse;
import com.py.entity.PyUser;
import com.py.repo.PyUserRepository;
import com.py.service.PySubscriptionLifecycleService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.web.bind.annotation.*;

import java.util.Map;
import java.util.Optional;

@RestController
@RequestMapping("/api/v1/subscription")
@Tag(name = "Subscription", description = "Panchayagnam 5-Day Free Trial & 30-Day Paid Subscription Management")
public class PySubscriptionController {

    @Autowired
    private PySubscriptionLifecycleService lifecycleService;

    @Autowired
    private PyUserRepository pyUserRepository;

    private PyUser resolveAuthenticatedUser() {
        Authentication auth = SecurityContextHolder.getContext().getAuthentication();
        if (auth == null || !auth.isAuthenticated() || "anonymousUser".equalsIgnoreCase(auth.getName())) {
            return null;
        }
        String principal = auth.getName();
        Optional<PyUser> byPhone = pyUserRepository.findByPhoneNumber(principal);
        if (byPhone.isPresent()) return byPhone.get();
        Optional<PyUser> byEmail = pyUserRepository.findByEmail(principal);
        if (byEmail.isPresent()) return byEmail.get();
        try {
            return pyUserRepository.findById(Long.parseLong(principal)).orElse(null);
        } catch (NumberFormatException ignored) {
            return null;
        }
    }

    @GetMapping("/me")
    @Operation(summary = "Get Authenticated User Free Trial / Subscription Status & Notifications")
    public ResponseEntity<?> getMySubscription() {
        PyUser user = resolveAuthenticatedUser();
        if (user == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(ApiResponse.error(401, "Authentication required"));
        }
        return ResponseEntity.ok(ApiResponse.success("Subscription status", lifecycleService.evaluateAndGetStatus(user)));
    }

    @GetMapping("/status/{userId}")
    @Operation(summary = "Get Subscription Status for User")
    public ResponseEntity<?> getStatusForUser(@PathVariable Long userId) {
        PyUser caller = resolveAuthenticatedUser();
        if (caller == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(ApiResponse.error(401, "Authentication required"));
        }
        if (!lifecycleService.isOwnerExempt(caller) && !userId.equals(caller.getId())) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN).body(ApiResponse.error(403, "Access denied"));
        }
        PyUser target = pyUserRepository.findById(userId)
                .orElseThrow(() -> new IllegalArgumentException("User not found: " + userId));
        return ResponseEntity.ok(ApiResponse.success("Subscription status", lifecycleService.evaluateAndGetStatus(target)));
    }

    @PostMapping("/renew")
    @Operation(summary = "Renew / Activate 30-Day Subscription (Wallet, UPI UTR Verification, or Gateway Callback)")
    public ResponseEntity<?> renewSubscription(@RequestBody(required = false) Map<String, Object> body) {
        PyUser user = resolveAuthenticatedUser();
        if (user == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(ApiResponse.error(401, "Authentication required"));
        }

        double amount = PySubscriptionLifecycleService.DEFAULT_MONTHLY_FEE;
        if (body != null && body.get("amount") instanceof Number n && n.doubleValue() > 0) {
            amount = n.doubleValue();
        }
        String paymentMethod = body != null && body.get("paymentMethod") != null
                ? body.get("paymentMethod").toString().trim().toUpperCase()
                : "WALLET";
        String utr = body != null && body.get("utr") != null ? body.get("utr").toString().trim() : "";

        try {
            if ("UPI_UTR".equals(paymentMethod) || "UPI".equals(paymentMethod)) {
                Map<String, Object> res = lifecycleService.submitUpiRenewalRequest(user, amount, "PhonePe UPI QR", utr);
                return ResponseEntity.ok(ApiResponse.success(
                        "Subscription payment UTR submitted! Awaiting Owner confirmation before 30-day activation.", res));
            }

            if ("GATEWAY".equals(paymentMethod)) {
                boolean paymentSuccess = body != null && Boolean.TRUE.equals(body.get("paymentSuccess"));
                String ref = !utr.isEmpty() ? utr : "GW-" + System.currentTimeMillis();
                if (!paymentSuccess) {
                    String reason = body != null && body.get("failureReason") != null
                            ? body.get("failureReason").toString()
                            : "Payment failed or cancelled at gateway";
                    lifecycleService.recordFailedPaymentAttempt(user, amount, "GATEWAY", ref, reason);
                    return ResponseEntity.status(HttpStatus.PAYMENT_REQUIRED)
                            .body(ApiResponse.error(402, reason));
                }
                Map<String, Object> okRes = lifecycleService.activate30DaySubscriptionAfterPayment(
                        user, amount, "GATEWAY", ref, "Panchayagnam 30-Day Pro");
                return ResponseEntity.ok(ApiResponse.success(
                        "Subscription renewed for 30 days and eligible Demat accounts reactivated!", okRes));
            }

            // Default: Instant WALLET renewal
            Map<String, Object> res = lifecycleService.renewViaWallet(user, amount);
            return ResponseEntity.ok(ApiResponse.success(
                    "Subscription renewed for 30 days and eligible Demat accounts reactivated!", res));

        } catch (IllegalStateException ise) {
            return ResponseEntity.status(HttpStatus.PAYMENT_REQUIRED)
                    .body(ApiResponse.error(402, ise.getMessage()));
        } catch (IllegalArgumentException iae) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, iae.getMessage()));
        }
    }

    @GetMapping("/admin/payments")
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    @Operation(summary = "Owner: List All Subscription Renewal Payment Requests & History")
    public ResponseEntity<?> listAdminPayments() {
        PyUser owner = resolveAuthenticatedUser();
        if (owner == null || !lifecycleService.isOwnerExempt(owner)) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN).body(ApiResponse.error(403, "Owner permission required"));
        }
        return ResponseEntity.ok(ApiResponse.success("Subscription payments", lifecycleService.listAllSubscriptionPaymentsForAdmin()));
    }

    @PostMapping("/admin/payments/{id}/approve")
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    @Operation(summary = "Owner: Approve Subscription Payment -> Activate 30 Days & Reactivate Accounts")
    public ResponseEntity<?> approvePayment(
            @PathVariable Long id,
            @RequestBody(required = false) Map<String, Object> body) {
        PyUser owner = resolveAuthenticatedUser();
        if (owner == null || !lifecycleService.isOwnerExempt(owner)) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN).body(ApiResponse.error(403, "Owner permission required"));
        }
        String remarks = body != null && body.get("remarks") != null ? body.get("remarks").toString() : null;
        try {
            Map<String, Object> res = lifecycleService.approveSubscriptionPayment(id, owner, remarks);
            return ResponseEntity.ok(ApiResponse.success("Subscription activated for 30 days & eligible accounts reactivated", res));
        } catch (Exception e) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, e.getMessage()));
        }
    }

    @PostMapping("/admin/payments/{id}/reject")
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    @Operation(summary = "Owner: Reject Failed Subscription Payment (Never Reactivates Accounts)")
    public ResponseEntity<?> rejectPayment(
            @PathVariable Long id,
            @RequestBody(required = false) Map<String, Object> body) {
        PyUser owner = resolveAuthenticatedUser();
        if (owner == null || !lifecycleService.isOwnerExempt(owner)) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN).body(ApiResponse.error(403, "Owner permission required"));
        }
        String remarks = body != null && body.get("remarks") != null ? body.get("remarks").toString() : null;
        try {
            Map<String, Object> res = lifecycleService.rejectSubscriptionPayment(id, owner, remarks);
            return ResponseEntity.ok(ApiResponse.success("Subscription payment marked FAILED", res));
        } catch (Exception e) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, e.getMessage()));
        }
    }

    @PostMapping("/admin/users/{userId}/activate-30d")
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    @Operation(summary = "Owner: Directly Activate / Renew a Client's 30-Day Subscription")
    public ResponseEntity<?> ownerActivate30Days(
            @PathVariable Long userId,
            @RequestBody(required = false) Map<String, Object> body) {
        PyUser owner = resolveAuthenticatedUser();
        if (owner == null || !lifecycleService.isOwnerExempt(owner)) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN).body(ApiResponse.error(403, "Owner permission required"));
        }
        PyUser target = pyUserRepository.findById(userId)
                .orElseThrow(() -> new IllegalArgumentException("User not found: " + userId));
        double amount = body != null && body.get("amount") instanceof Number n
                ? n.doubleValue()
                : PySubscriptionLifecycleService.DEFAULT_MONTHLY_FEE;
        String ref = "OWNER-" + System.currentTimeMillis();
        Map<String, Object> res = lifecycleService.activate30DaySubscriptionAfterPayment(
                target, amount, "OWNER_VERIFIED", ref, "Panchayagnam 30-Day Pro");
        return ResponseEntity.ok(ApiResponse.success("Activated 30-day subscription & reactivated eligible Demat accounts", res));
    }
}
