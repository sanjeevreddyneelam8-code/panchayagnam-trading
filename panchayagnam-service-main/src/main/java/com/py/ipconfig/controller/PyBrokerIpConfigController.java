package com.py.ipconfig.controller;

import com.py.common.dto.ApiResponse;
import com.py.common.enums.BrokerType;
import com.py.controller.utils.ControllerResponseBuilder;
import com.py.ipconfig.dto.ValidateIpRequest;
import com.py.ipconfig.service.PyBrokerIpConfigService;
import java.util.List;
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

    private boolean isSuperAdminCaller() {
        Authentication auth = SecurityContextHolder.getContext().getAuthentication();
        if (auth == null || !auth.isAuthenticated()) return false;
        return auth.getAuthorities().stream()
                .anyMatch(a -> "ROLE_SUPER_ADMIN".equalsIgnoreCase(a.getAuthority())
                        || "SUPER_ADMIN".equalsIgnoreCase(a.getAuthority()));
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
            description = "Loops pool IPs (1 to N) and returns masked slot info for clients (raw IP only for Super Admin)")
    @GetMapping("/ip/next")
    public ResponseEntity<ApiResponse<java.util.Map<String, Object>>> getNextIpForBroker(
            @RequestParam(defaultValue = "ANGELONE") BrokerType brokerType) {
        log.info("GET /ip/next | brokerType={}", brokerType);
        try {
            var info = pyBrokerIpConfigService.previewNextIpForBroker(brokerType);
            Object idx = info.getOrDefault("poolIndex", 1);
            Object size = info.getOrDefault("poolSize", 1);
            info.put("protectedLabel", "Protected Pool IP • Slot #" + idx + " of " + size);
            if (!isSuperAdminCaller()) {
                // Never expose raw IPv4 strings to client accounts so IPs cannot be copied and resold
                info.put("ipAddress", "");
                info.put("maskedIp", "***.***.***.***");
                info.put("protected", true);
            } else {
                info.put("protected", false);
            }
            return responseBuilder.buildSuccess(info, "Next Static IP slot ready for " + brokerType);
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
