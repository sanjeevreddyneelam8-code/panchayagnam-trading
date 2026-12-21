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

    @Autowired(required = false)
    private com.py.ipconfig.repository.PyBrokerIpConfigRepository ipConfigRepository;

    @Autowired(required = false)
    private com.py.brokers.noren.NorenOmsBrokerService norenOmsBrokerService;

    @Autowired(required = false)
    private com.py.ipconfig.service.BrokerProxyHttpService brokerProxyHttpService;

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
            description = "Loops pool IPs (1 to N) per broker FCFS sequence (reusing existing assignment on reconnect) and reveals IP only if caller is Super Admin or has >= ₹500 in wallet (1 Demat slot)")
    @GetMapping("/ip/next")
    public ResponseEntity<ApiResponse<java.util.Map<String, Object>>> getNextIpForBroker(
            @RequestParam(defaultValue = "ANGELONE") BrokerType brokerType,
            @RequestParam(required = false) String clientId) {
        log.info("GET /ip/next | brokerType={} clientId={}", brokerType, clientId);
        try {
            var info = pyBrokerIpConfigService.previewNextIpForBroker(brokerType, clientId);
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
                info.put("proxyIp", "");
                info.put("verifiedExitIp", "");
                info.put("whitelistIp", "");
                info.put("maskedIp", "***.***.***.***");
                info.put("protected", true);
                info.put("insufficientWallet", true);
                info.put("protectedLabel",
                        "Wallet balance is less (₹" + Math.round(callerBalance)
                                + " / ₹500 min required). Add money to view Static IP.");
            } else {
                info.put("protected", false);
                info.put("insufficientWallet", false);
                boolean reused = Boolean.TRUE.equals(info.get("reused"));
                Object seq = reused ? info.getOrDefault("sequenceNumber", idx) : info.getOrDefault("nextSequence", idx);
                String whitelistIp = info.getOrDefault("whitelistIp", info.getOrDefault("ipAddress", "")).toString().trim();
                String prefix = reused
                        ? ("Reusing Assigned IP • " + brokerType + " #" + seq)
                        : ("Static IP • " + brokerType + " #" + seq + " (Slot " + idx + " of " + size + ")");
                // Never show internal proxy ingress IP alongside whitelist IP to clients (avoids 2-IP confusion)
                info.put("protectedLabel", whitelistIp.isBlank()
                        ? prefix
                        : (prefix + " • Whitelist ONLY this IP: " + whitelistIp));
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

    @Operation(summary = "List IP pool entries with safe proxy metadata")
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    @GetMapping("/ip/proxies")
    public ResponseEntity<ApiResponse<java.util.Map<String, Object>>> getProxyConfigs() {
        java.util.List<java.util.Map<String, Object>> items = new java.util.ArrayList<>();
        if (ipConfigRepository != null) {
            for (var cfg : pyBrokerIpConfigService.getUniquePoolConfigs()) {
                java.util.Map<String, Object> m = new java.util.LinkedHashMap<>();
                m.put("id", cfg.getId());
                m.put("ipAddress", cfg.getIpAddress());
                m.put("proxyPort", cfg.getProxyPort());
                m.put("proxyUsername", cfg.getProxyUsername());
                m.put("hasPassword", cfg.getProxyPassword() != null && !cfg.getProxyPassword().isBlank());
                m.put("proxyType", cfg.getProxyType() != null ? cfg.getProxyType() : "HTTP");
                String exitIp = cfg.getVerifiedExitIp() != null ? cfg.getVerifiedExitIp() : cfg.getIpAddress();
                m.put("verifiedExitIp", cfg.getVerifiedExitIp());
                m.put("whitelistIp", exitIp);
                m.put("hasNatMismatch", cfg.getVerifiedExitIp() != null && !cfg.getVerifiedExitIp().equals(cfg.getIpAddress()));
                m.put("exclusiveIp", cfg.getExclusiveIp() == null || Boolean.TRUE.equals(cfg.getExclusiveIp()));
                m.put("whitelistCompatible", cfg.getWhitelistCompatible());
                m.put("verificationMessage", cfg.getVerificationMessage());
                m.put("lastVerifiedAt", cfg.getLastVerifiedAt() != null ? cfg.getLastVerifiedAt().toString() : null);
                items.add(m);
            }
        }
        java.util.Map<String, Object> out = new java.util.LinkedHashMap<>();
        out.put("proxies", items);
        boolean active = norenOmsBrokerService != null && norenOmsBrokerService.isProfitmartProxyActive();
        out.put("profitmartProxyActive", active);
        out.put("profitmartOutboundIp", active ? norenOmsBrokerService.probeProfitmartOutboundIp() : null);
        out.put("allocations", pyBrokerIpConfigService.getBrokerAllocationSummary());
        return responseBuilder.buildSuccess(out, "Fetched proxy configs");
    }

    @Operation(summary = "Save Proxy-Seller / static proxy credentials from website UI and verify outgoing IP + broker whitelist compatibility")
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    @PostMapping(path = "/ip/proxy/save", consumes = "application/json")
    public ResponseEntity<ApiResponse<java.util.Map<String, Object>>> saveProxyConfig(
            @RequestBody java.util.Map<String, Object> payload) {
        if (ipConfigRepository == null) {
            return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                    .body(ApiResponse.error(500, "IP repository unavailable"));
        }
        String rawIp = payload != null && payload.get("ipAddress") != null ? payload.get("ipAddress").toString().trim() : "";
        if (!rawIp.matches("^\\d{1,3}(\\.\\d{1,3}){3}$")) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, "Enter a valid IPv4 address (e.g. 62.93.164.201)"));
        }
        if ("200.97.177.140".equals(rawIp)) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, "200.97.177.140 is the fixed server IP and cannot be overridden with a proxy."));
        }
        Integer proxyPort = null;
        Object rawPort = payload.get("proxyPort");
        if (rawPort != null && !rawPort.toString().trim().isEmpty()) {
            try {
                proxyPort = Integer.parseInt(rawPort.toString().trim());
            } catch (NumberFormatException nfe) {
                return ResponseEntity.badRequest().body(ApiResponse.error(400, "Invalid proxy port number"));
            }
        }
        String proxyUser = payload.get("proxyUsername") != null ? payload.get("proxyUsername").toString().trim() : null;
        String proxyPass = payload.get("proxyPassword") != null ? payload.get("proxyPassword").toString() : null;
        String proxyType = payload.get("proxyType") != null ? payload.get("proxyType").toString().trim().toUpperCase() : "HTTP";
        if (!proxyType.equals("SOCKS") && !proxyType.equals("SOCKS5")) {
            proxyType = "HTTP";
        } else {
            proxyType = "SOCKS";
        }
        Boolean exclusiveFlag = payload.get("exclusiveIp") != null
                ? Boolean.parseBoolean(payload.get("exclusiveIp").toString())
                : Boolean.TRUE;

        var entity = ipConfigRepository.findByIpAddress(rawIp).orElseGet(() -> {
            var e = new com.py.ipconfig.entity.PyBrokerIpConfigEntity();
            e.setIpAddress(rawIp);
            e.setPortNo(8082);
            return e;
        });
        entity.setProxyPort(proxyPort);
        entity.setProxyUsername(proxyUser != null && !proxyUser.isEmpty() ? proxyUser : null);
        if (proxyPass != null && !proxyPass.isBlank()) {
            entity.setProxyPassword(proxyPass);
        } else if (proxyPort == null) {
            entity.setProxyPassword(null);
        }
        entity.setProxyType(proxyType);
        entity.setExclusiveIp(exclusiveFlag);
        entity.setEnabled(Boolean.TRUE);
        ipConfigRepository.save(entity);

        if (brokerProxyHttpService != null) {
            brokerProxyHttpService.evictIp(rawIp);
        }
        if (norenOmsBrokerService != null) {
            norenOmsBrokerService.reloadProfitmartProxy();
        }

        boolean active = proxyPort != null && proxyPort > 0;
        String probedIp = null;
        boolean whitelistCompatible = false;
        boolean symmetric = false;
        String verifyMsg = null;

        if (active && brokerProxyHttpService != null) {
            var verify = brokerProxyHttpService.verifyProxyAndCompatibility(entity, BrokerType.PROFITMART, false);
            probedIp = verify.verifiedExitIp();
            whitelistCompatible = verify.whitelistCompatible();
            symmetric = verify.symmetric();
            verifyMsg = verify.message();
            if (probedIp != null) {
                pyBrokerIpConfigService.syncExitIpPropagation(rawIp, probedIp, whitelistCompatible, verifyMsg);
            }
        } else if (active && norenOmsBrokerService != null) {
            probedIp = norenOmsBrokerService.probeProxyIp(rawIp);
            whitelistCompatible = probedIp != null;
            symmetric = rawIp.equals(probedIp);
            if (probedIp != null) {
                entity.setVerifiedExitIp(probedIp);
                entity.setWhitelistCompatible(whitelistCompatible);
                ipConfigRepository.save(entity);
                pyBrokerIpConfigService.syncExitIpPropagation(rawIp, probedIp, whitelistCompatible,
                        "Verified exit IP " + probedIp);
            }
        } else {
            entity.setVerifiedExitIp(null);
            entity.setWhitelistCompatible(null);
            entity.setVerificationMessage("Proxy cleared for " + rawIp);
            ipConfigRepository.save(entity);
        }

        java.util.Map<String, Object> out = new java.util.LinkedHashMap<>();
        out.put("ipAddress", rawIp);
        out.put("proxyPort", proxyPort);
        out.put("proxyType", proxyType);
        out.put("exclusiveIp", exclusiveFlag);
        out.put("profitmartProxyActive", active);
        out.put("profitmartOutboundIp", probedIp);
        out.put("verifiedExitIp", probedIp);
        out.put("whitelistIp", probedIp != null ? probedIp : rawIp);
        out.put("whitelistCompatible", whitelistCompatible);
        out.put("symmetric", symmetric);
        out.put("verificationMessage", verifyMsg);
        String msg = verifyMsg != null
                ? verifyMsg
                : (active && probedIp != null
                    ? "Proxy active! Outbound IP verified as " + probedIp
                    : (active ? "Proxy saved, but live IP probe did not answer (check port/login/password/IP type)" : "Proxy cleared for " + rawIp));
        return responseBuilder.buildSuccess(out, msg);
    }

    @Operation(summary = "List broker-wise FCFS IP counters and persisted allocations")
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    @GetMapping("/ip/allocations")
    public ResponseEntity<ApiResponse<java.util.Map<String, Object>>> getBrokerAllocations() {
        return responseBuilder.buildSuccess(
                pyBrokerIpConfigService.getBrokerAllocationSummary(),
                "Fetched broker-wise FCFS IP allocations");
    }

    @Operation(summary = "Allocate or reuse a proxy IP for a broker connection in FCFS order")
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    @PostMapping(path = "/ip/allocate", consumes = "application/json")
    public ResponseEntity<ApiResponse<java.util.Map<String, Object>>> allocateProxyForConnection(
            @RequestBody java.util.Map<String, Object> payload) {
        try {
            String rawBroker = payload != null && payload.get("brokerType") != null
                    ? payload.get("brokerType").toString() : "ANGELONE";
            BrokerType brokerType = BrokerType.fromString(rawBroker);
            String connectionKey = payload != null && payload.get("connectionKey") != null
                    ? payload.get("connectionKey").toString()
                    : (payload != null && payload.get("clientId") != null ? payload.get("clientId").toString() : "");
            String requestedIp = payload != null && payload.get("ipAddress") != null
                    ? payload.get("ipAddress").toString() : "AUTO";
            boolean verifyLive = payload != null && Boolean.TRUE.equals(payload.get("verifyLive"));

            var outcome = pyBrokerIpConfigService.assignIpToAccount(
                    brokerType, connectionKey, requestedIp, verifyLive);
            var a = outcome.allocation();
            java.util.Map<String, Object> out = new java.util.LinkedHashMap<>();
            out.put("brokerType", brokerType.name());
            out.put("connectionKey", a.getConnectionKey());
            out.put("sequenceNumber", a.getSequenceNumber());
            out.put("brokerCounter", outcome.brokerCounterValue());
            out.put("reused", outcome.reused());
            out.put("proxyIp", a.getProxyIp());
            out.put("proxyPort", a.getProxyPort());
            out.put("verifiedExitIp", a.getVerifiedExitIp());
            out.put("whitelistIp", a.getWhitelistIp());
            out.put("whitelistCompatible", a.getWhitelistCompatible());
            out.put("verificationMessage", a.getVerificationMessage());
            String msg = outcome.reused()
                    ? ("Reused existing " + brokerType + " assignment #" + a.getSequenceNumber() + " -> " + a.getProxyIp())
                    : ("Allocated " + brokerType + " #" + a.getSequenceNumber() + " -> " + a.getProxyIp());
            return responseBuilder.buildSuccess(out, msg);
        } catch (IllegalArgumentException ex) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, ex.getMessage()));
        } catch (IllegalStateException ex) {
            return ResponseEntity.status(HttpStatus.CONFLICT).body(ApiResponse.error(409, ex.getMessage()));
        } catch (Exception e) {
            log.error("Failed to allocate proxy IP: {}", e.getMessage(), e);
            return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                    .body(ApiResponse.error(500, "Failed to allocate proxy IP: " + e.getMessage()));
        }
    }

    @Operation(summary = "Verify actual outgoing IP and broker whitelist compatibility for a proxy")
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    @PostMapping(path = "/ip/verify", consumes = "application/json")
    public ResponseEntity<ApiResponse<java.util.Map<String, Object>>> verifyProxyCompatibility(
            @RequestBody java.util.Map<String, Object> payload) {
        String ipAddress = payload != null && payload.get("ipAddress") != null ? payload.get("ipAddress").toString().trim() : "";
        String rawBroker = payload != null && payload.get("brokerType") != null ? payload.get("brokerType").toString() : null;
        BrokerType brokerType = rawBroker != null && !rawBroker.isBlank() ? BrokerType.fromString(rawBroker) : BrokerType.PROFITMART;
        String expectedWhitelistIp = payload != null && payload.get("expectedWhitelistIp") != null
                ? payload.get("expectedWhitelistIp").toString().trim() : null;
        boolean checkEndpoint = payload != null && Boolean.TRUE.equals(payload.get("checkBrokerEndpoint"));
        var res = pyBrokerIpConfigService.verifyProxyAndWhitelist(ipAddress, brokerType, expectedWhitelistIp, checkEndpoint);
        return ResponseEntity.status(res.getStatusCode()).body(res);
    }

    @Operation(summary = "Release a persisted broker IP allocation record")
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    @DeleteMapping("/ip/allocations/release")
    public ResponseEntity<ApiResponse<Object>> releaseAllocation(
            @RequestParam BrokerType brokerType,
            @RequestParam String connectionKey) {
        pyBrokerIpConfigService.releaseAllocationForConnection(brokerType, connectionKey);
        return ResponseEntity.ok(ApiResponse.success("Released allocation for " + brokerType + " / " + connectionKey, null));
    }

    @Operation(summary = "Deduplicate repeated IP pool entries and reconcile broker allocations")
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    @PostMapping("/ip/cleanup")
    public ResponseEntity<ApiResponse<java.util.Map<String, Object>>> cleanupDuplicateIps() {
        java.util.Map<String, Object> dedup = pyBrokerIpConfigService.deduplicateIpPool();
        int reconciled = pyBrokerIpConfigService.reconcileExclusiveBrokerAllocations();
        java.util.Map<String, Object> out = new java.util.LinkedHashMap<>(dedup);
        out.put("reconciledAccounts", reconciled);
        out.put("report", pyBrokerIpConfigService.getConsolidatedIpReport());
        return responseBuilder.buildSuccess(
                out,
                "Cleaned " + dedup.getOrDefault("removedCount", 0)
                        + " duplicate IP(s). Active pool now has "
                        + dedup.getOrDefault("remainingPoolCount", 0) + " unique IP(s).");
    }

}
