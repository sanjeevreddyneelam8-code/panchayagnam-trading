package com.py.wallet.controller;

import com.py.common.dto.ApiResponse;
import com.py.entity.PyUser;
import com.py.repo.PyUserRepository;
import com.py.wallet.service.PyWalletService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.web.bind.annotation.*;

import java.util.Map;
import java.util.Optional;

@RestController
@RequestMapping("/api/v1/wallet")
@Tag(name = "Wallet", description = "Per-user wallet balance, ₹500/slot demat & static IP billing, and ledger")
public class PyWalletController {

    @Autowired
    private PyWalletService walletService;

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
    @Operation(summary = "Add Money to Wallet")
    public ResponseEntity<?> rechargeMyWallet(@RequestBody Map<String, Object> body) {
        PyUser user = resolveAuthenticatedUser();
        if (user == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(ApiResponse.error(401, "Authentication required"));
        }
        if (body == null || !(body.get("amount") instanceof Number)) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, "Valid recharge amount is required"));
        }
        double amount = ((Number) body.get("amount")).doubleValue();
        String method = body.get("method") != null ? body.get("method").toString() : "UPI";
        String utr = body.get("utr") != null ? body.get("utr").toString() : null;
        try {
            Map<String, Object> summary = walletService.rechargeWallet(user, amount, method, utr);
            return ResponseEntity.ok(ApiResponse.success("Wallet recharged successfully", summary));
        } catch (IllegalArgumentException e) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, e.getMessage()));
        }
    }
}
