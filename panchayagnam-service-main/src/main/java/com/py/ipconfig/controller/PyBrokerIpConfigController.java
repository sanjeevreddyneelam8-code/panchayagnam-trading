package com.py.ipconfig.controller;

import com.py.common.dto.ApiResponse;
import com.py.common.enums.BrokerType;
import com.py.controller.utils.ControllerResponseBuilder;
import com.py.entity.PyUser;
import com.py.ipconfig.dto.ValidateIpRequest;
import com.py.ipconfig.service.PyBrokerIpConfigService;
import com.py.repo.PyUserRepository;
import com.py.wallet.service.PyWalletService;
import java.util.List;
import java.util.Optional;
import com.py.ipconfig.dto.ConsolidatedIpReport;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import org.apache.logging.log4j.LogManager;
import org.apache.logging.log4j.Logger;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/pyconfig")
@Tag(name = "pyconfig", description = "User to handle Configuration related apis")
public class PyBrokerIpConfigController {

    private static final Logger log = LogManager.getLogger(PyBrokerIpConfigController.class);

    @Autowired
    private PyBrokerIpConfigService pyBrokerIpConfigService;

    @Autowired
    private ControllerResponseBuilder responseBuilder;

    @Autowired(required = false)
    private PyUserRepository pyUserRepository;

    @Autowired(required = false)
    private PyWalletService walletService;

    private boolean isSuperAdminCaller() {
        Authentication auth = SecurityContextHolder.getContext().getAuthentication();
        if (auth == null || !auth.isAuthenticated()) return false;
        return auth.getAuthorities().stream()
                .anyMatch(a -> "ROLE_SUPER_ADMIN".equalsIgnoreCase(a.getAuthority())
                        || "SUPER_ADMIN".equalsIgnoreCase(a.getAuthority()));
    }

    private PyUser resolveAuthenticatedUser() {
        if (walletService != null) {
            return walletService.resolveAuthenticatedUser();
        }
        if (pyUserRepository == null) return null;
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

    @Operation(summary = "Get all registered IP addresses",
            description = "Returns a list of all IP addresses from the py_broker_ip_config table")
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    @GetMapping("/ip/all")
    public ResponseEntity<ApiResponse<List<String>>> getAllIpAddresses() {
        log.info("GET /ip/all");
        try {
            var ips = pyBrokerIpConfigService.getAllIpAddresses();
            return responseBuilder.buildSuccess(ips, "Fetched all IP addresses");
        } catch (Exception e) {
            log.error("Failed to fetch IP addresses: {}", e.getMessage(), e);
        return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
            .body(ApiResponse.error(500, "Failed to fetch IP addresses"));
        }
    }

    @Operation(summary = "Get consolidated IP report",
            description = "Returns counts and per-IP details including assigned accounts and broker types")
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    @GetMapping("/ip/report")
    public ResponseEntity<ApiResponse<ConsolidatedIpReport>> getIpReport() {
        log.info("GET /ip/report");
        try {
            ConsolidatedIpReport report = pyBrokerIpConfigService.getConsolidatedIpReport();
            return responseBuilder.buildSuccess(report, "Consolidated IP report");
        } catch (Exception e) {
            log.error("Failed to build IP report: {}", e.getMessage(), e);
        return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
            .body(ApiResponse.error(500, "Failed to build IP report"));
        }
    }

    @Operation(summary = "Save list of IP addresses",
            description = "Accepts a JSON array of IP addresses (strings). Ports are allowed (ip:port) and will be normalized to ip.")
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    @PostMapping(path = "/ip/save", consumes = "application/json")
    public ResponseEntity<ApiResponse<List<String>>> saveIpAddresses(@RequestBody List<String> ipAddresses) {
        log.info("POST /ip/save | count={}", ipAddresses == null ? 0 : ipAddresses.size());
        try {
            ApiResponse<List<String>> response = pyBrokerIpConfigService.saveIpAddresses(ipAddresses);
            return ResponseEntity.status(response.getStatusCode()).body(response);
        } catch (Exception e) {
            log.error("Failed to save IP addresses: {}", e.getMessage(), e);
        return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
            .body(ApiResponse.error(500, "Failed to save IP addresses"));
        }
    }

    @Operation(summary = "Check health of given IPs",
            description = "Accepts a JSON array of IP addresses and checks each IP's /api/smart/health endpoint")
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    @PostMapping(path = "/ip/health", consumes = "application/json")
    public ResponseEntity<ApiResponse<List<com.py.ipconfig.dto.IpHealthDto>>> checkIpsHealth(@RequestBody List<String> ipAddresses) {
        log.info("POST /ip/health | count={}", ipAddresses == null ? 0 : ipAddresses.size());
        try {
            var results = pyBrokerIpConfigService.checkIpsHealth(ipAddresses);
            return responseBuilder.buildSuccess(results, "IP health results");
        } catch (Exception e) {
            log.error("Failed to check IP health: {}", e.getMessage(), e);
        return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
            .body(ApiResponse.error(500, "Failed to check IP health"));
        }
    }

    @Operation(summary = "Preview/Allocate Next Static IP for Broker",
            description = "Loops pool IPs (1 to N) and reveals IP only if caller is Super Admin or has >= ₹500 in wallet (1 Demat slot)")
    @GetMapping("/ip/next")
    public ResponseEntity<ApiResponse<java.util.Map<String, Object>>> getNextIpForBroker(
            @RequestParam(defaultValue = "ANGELONE") BrokerType brokerType) {
        log.info("GET /ip/next | brokerType={}", brokerType);
        try {
            var info = pyBrokerIpConfigService.previewNextIpForBroker(brokerType);
            Object idx = info.getOrDefault("poolIndex", 1);
            Object size = info.getOrDefault("poolSize", 1);
            boolean superAdmin = isSuperAdminCaller();
            PyUser caller = superAdmin ? null : resolveAuthenticatedUser();
            double callerBalance = caller != null ? caller.getWalletBalance() : 0.0;
            boolean hasWalletSlot = superAdmin || (caller != null && walletService != null && walletService.hasSufficientBalanceForSlot(caller));

            info.put("walletBalance", callerBalance);
            info.put("requiredAmount", PyWalletService.COST_PER_DEMAT_SLOT);

            if (!hasWalletSlot) {
                // Rule: Minimum 1 Demat amount (₹500) in wallet required to reveal Static IP for API key creation
                info.put("ipAddress", "");
                info.put("maskedIp", "***.***.***.***");
                info.put("protected", true);
                info.put("insufficientWallet", true);
                info.put("protectedLabel",
                        "Wallet balance is less (₹" + Math.round(callerBalance)
                                + " / ₹500 min required). Add money to view Static IP.");
            } else {
                info.put("protected", false);
                info.put("insufficientWallet", false);
                info.put("protectedLabel", "Assigned Pool IP • Slot #" + idx + " of " + size);
            }
            return responseBuilder.buildSuccess(info, "Next Static IP status for " + brokerType);
        } catch (Exception e) {
            log.error("Failed to compute next IP: {}", e.getMessage(), e);
            return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                    .body(ApiResponse.error(500, "Failed to compute next IP"));
        }
    }

    @Operation(summary = "Delete an IP from the Static IP Pool")
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    @DeleteMapping("/ip/delete")
    public ResponseEntity<ApiResponse<List<String>>> deleteIpAddress(@RequestParam String ip) {
        log.info("DELETE /ip/delete | ip={}", ip);
        try {
            ApiResponse<List<String>> response = pyBrokerIpConfigService.removeIpAddress(ip);
            return ResponseEntity.status(response.getStatusCode()).body(response);
        } catch (Exception e) {
            log.error("Failed to delete IP {}: {}", ip, e.getMessage(), e);
            return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                    .body(ApiResponse.error(500, "Failed to delete IP"));
        }
    }

    @Operation(summary = "Validate IP Config",
            description = "Checks if IP exists in DB and whether it is already assigned to a broker")
    @PostMapping(path = "/ip/validate", consumes = "application/json")
    public ResponseEntity<ApiResponse<?>> validateIp(@RequestBody ValidateIpRequest request) {
        log.info("POST /ip/validate | ip={}", request == null ? null : request.getIpAddress());
        try {
            if(request == null){
                throw new IllegalStateException("Ip Request is NULL");
            }
            ApiResponse<?> response = pyBrokerIpConfigService.validateIpForAccount(request.getIpAddress(), request.getBrokerType());
            return ResponseEntity.status(response.getStatusCode()).body(response);
        } catch (Exception e) {
            log.error("IP validation failed | ip={}: {}", request == null ? null : request.getIpAddress(), e.getMessage(), e);
        return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
            .body(ApiResponse.error(500, "IP validation failed"));
        }
    }

}
