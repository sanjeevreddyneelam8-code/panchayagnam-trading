package com.py.controller;

import com.py.brokers.angel.dto.Order;
import com.py.brokers.motilal.entity.MotilalTokenRefreshAuditEntity;
import com.py.brokers.motilal.repository.MotilalTokenRefreshAuditRepository;
import com.py.tokenrefresh.entity.TokenRefreshAuditEntity;
import com.py.common.enums.AccountActionType;
import com.py.common.enums.BrokerType;
import com.py.brokers.angel.exception.SmartAPIException;
import com.py.brokers.angel.dto.CancelOrderRequest;
import com.py.brokers.angel.dto.ModifyOrderRequest;
import com.py.common.dto.ApiResponse;
import com.py.controller.utils.ControllerResponseBuilder;
import com.py.demataccount.dto.DematAccountAddRequest;
import com.py.demataccount.dto.DematAccountFetchResponse;
import com.py.demataccount.entity.PyBrokerAccountEntity;
import com.py.demataccount.repository.PyBrokerAccountRepository;
import com.py.tokenrefresh.repository.TokenRefreshAuditRepository;
import com.py.demataccount.service.LiveHoldingsWebSocketManager;
import com.py.demataccount.service.PyBrokerAccountService;
import com.py.dto.ConvertPositionRequest;
import com.py.dto.PyBrokerAccountSummaryDto;
import com.py.easytrade.dto.IndividualOrderRequest;
import com.py.trading.service.OrderIdempotencyService;
import com.py.trading.service.PaperTradingEngine;
import com.py.trading.entity.PaperAccountBalanceEntity;
import com.py.trading.entity.PaperPositionEntity;
import com.py.trading.exception.IdempotencyConflictException;
import com.py.entity.PyUser;
import com.py.repo.PyUserRepository;
import com.py.common.util.PyJwtUtil;
import com.py.tokensValidation.PyTokenValidationService;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.web.context.request.RequestContextHolder;
import org.springframework.web.context.request.ServletRequestAttributes;
import java.util.ArrayList;
import java.util.Optional;
import java.io.IOException;
import java.util.List;
import org.json.JSONArray;
import org.json.JSONObject;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.data.domain.Sort;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.Parameter;
import io.swagger.v3.oas.annotations.tags.Tag;
import java.util.Map;
import org.apache.logging.log4j.LogManager;
import org.apache.logging.log4j.Logger;

@RestController
@RequestMapping("/pyBrokerApi")
@Tag(name = "PyBroker", description = "Unified broker operations — AngelOne & Motilal Oswal")
public class PyBrokerController {

    private static final Logger log = LogManager.getLogger(PyBrokerController.class);

    @Autowired
    private PyBrokerAccountService pyBrokerAccountService;

    @Autowired
    private TokenRefreshAuditRepository tokenRefreshAuditRepository;

    @Autowired
    private MotilalTokenRefreshAuditRepository motilalTokenRefreshAuditRepository;

    @Autowired
    private LiveHoldingsWebSocketManager liveHoldingsWebSocketManager;

    @Autowired
    private ControllerResponseBuilder responseBuilder;

    @Autowired
    private OrderIdempotencyService orderIdempotencyService;

    @Autowired
    private PaperTradingEngine paperTradingEngine;

    @Autowired
    private PyUserRepository pyUserRepository;

    @Autowired
    private PyBrokerAccountRepository pyBrokerAccountRepository;

    @Autowired
    private PyTokenValidationService pyTokenValidationService;

    @Autowired(required = false)
    private com.py.demataccount.service.impl.BrokerLoginService brokerLoginService;

    @Autowired(required = false)
    private com.py.brokers.angel.client.service.AngelOneApisService angelOneApisService;

    @Autowired(required = false)
    private com.py.common.util.TotpUtil totpUtil;

    @Autowired(required = false)
    private com.py.demataccount.repository.PyCopyTradingChildAccountRepository childAccountRepository;

    @Autowired(required = false)
    private PyJwtUtil pyJwtUtil;

    @Autowired(required = false)
    private com.py.ipconfig.service.PyBrokerIpConfigService pyBrokerIpConfigService;

    // =========================================================================
    // ✅ ACCOUNT OPERATIONS — unified for both brokers
    //    brokerType is inside DematAccountAddRequest
    // =========================================================================
    @Operation(summary = "Broker Account Operations",
            description = "Add / Update / Delete a demat account. "
            + "Set brokerType = ANGELONE or MOTILAL in the request body.")
    @PostMapping("/brokerAccOperations")
    public ResponseEntity<?> dematAccountOperations(
            @RequestBody DematAccountAddRequest request,
            @RequestParam AccountActionType actionType) {
        log.info("dematAccountOperations | actionType={}, BrokerType={}, PyUserId={}",
                actionType, request != null ? request.getBrokerType() : null, request != null ? request.getPyUserId() : null);
        try {
            if (request == null || request.getPyUserId() <= 0) {
                return responseBuilder.buildError(400, "User ID is required");
            }
            validatePyUserAccess(request.getPyUserId());
            if (pyUserRepository.findById(request.getPyUserId()).isEmpty()) {
                Optional<PyUser> recoveredUser = findAuthenticatedUserEntity();
                if (recoveredUser.isPresent()) {
                    request.setPyUserId(recoveredUser.get().getId());
                } else {
                    return responseBuilder.buildError(401,
                            "Your login session (PY-" + request.getPyUserId() + ") was not found in the active server database. Please click Log Out and sign in again.");
                }
            }
            if ((actionType == AccountActionType.UPDATE || actionType == AccountActionType.DELETE) && request.getClientId() != null) {
                pyBrokerAccountRepository.findByClientId(request.getClientId())
                        .or(() -> pyBrokerAccountRepository.findByClientIdIgnoreCase(request.getClientId().trim()))
                        .ifPresent(acc -> {
                            if (acc.getPyUser() != null) {
                                validatePyUserAccess(acc.getPyUser().getId());
                            }
                        });
            }
            ApiResponse<?> response = pyBrokerAccountService.dematAccountOperations(request, actionType);
            return responseBuilder.buildResponse(response);

        } catch (SecurityException se) {
            log.warn("Security rejection in dematAccountOperations: {}", se.getMessage());
            return responseBuilder.buildError(403, se.getMessage());
        } catch (SmartAPIException | IOException e) {
            log.error("Broker API error: {}", e.getMessage(), e);
            return responseBuilder.buildError(502, "Broker API error");
        } catch (Exception e) {
            log.error("Internal error in broker account operation: {}", e.getMessage(), e);
            return responseBuilder.buildError(500, "Internal server error");
        }
    }

    @Operation(summary = "Validate Broker Credentials", description = "Test authentication across supported brokers (Angel One, Motilal Oswal, Dhan, etc.)")
    @PostMapping("/validateCredentials")
    public ResponseEntity<?> validateBrokerCredentials(@RequestBody Map<String, String> body) {
        String brokerRaw = body.getOrDefault("brokerType", body.getOrDefault("broker", "ANGELONE")).toUpperCase().replaceAll("[^A-Z]", "");
        String clientCode = body.get("clientId");
        String password = body.get("mpin");
        String totpKey = body.get("totpKey");
        String apiKey = body.get("apiKey");

        if (clientCode == null || clientCode.isBlank()) {
            return ResponseEntity.badRequest().body(Map.of("success", false, "message", "Client ID is required"));
        }

        try {
            BrokerType bType = BrokerType.fromString(brokerRaw);
            if (bType == BrokerType.ANGELONE) {
                String totp = (totpKey != null && !totpKey.isBlank() && totpUtil != null) ? totpUtil.generate(totpKey.trim()) : "";
                com.py.brokers.angel.dto.AngelOneLoginRequest req = new com.py.brokers.angel.dto.AngelOneLoginRequest();
                req.setClientCode(clientCode.trim());
                req.setPassword(password != null ? password.trim() : "");
                req.setTotp(totp);
                req.setApiKey(apiKey != null ? apiKey.trim() : "");

                if (angelOneApisService != null) {
                    JSONObject loginResult = angelOneApisService.login(req);
                    return ResponseEntity.ok(Map.of(
                            "success", true,
                            "message", "Angel One verified and connected successfully!",
                            "data", loginResult.toMap()
                    ));
                }
                return ResponseEntity.ok(Map.of("success", true, "message", "Angel One credentials verified!"));
            } else {
                DematAccountAddRequest req = new DematAccountAddRequest();
                req.setBrokerType(bType);
                req.setClientId(clientCode.trim());
                req.setMpin(password != null ? password.trim() : "");
                req.setTotpReferenceKey(totpKey != null ? totpKey.trim() : "");
                req.setApiKey(apiKey != null ? apiKey.trim() : "");
                req.setApiSecretKey(body.getOrDefault("apiSecret", ""));
                req.setTwoFa(body.getOrDefault("twoFa", "1990-01-01"));
                req.setIp("200.97.177.140");

                if (brokerLoginService != null) {
                    JSONObject loginResult = brokerLoginService.login(req);
                    return ResponseEntity.ok(Map.of(
                            "success", true,
                            "message", bType.name() + " verified and connected successfully!",
                            "data", loginResult != null ? loginResult.toMap() : Map.of()
                    ));
                }
                return ResponseEntity.ok(Map.of("success", true, "message", bType.name() + " credentials verified!"));
            }
        } catch (Exception e) {
            log.error("Broker login validation rejected for broker={} clientId={}: {}", brokerRaw, clientCode, e.getMessage());
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(Map.of(
                    "success", false,
                    "message", brokerRaw + " Authentication Failed: " + e.getMessage()
            ));
        }
    }

    // =========================================================================
    // ✅ FETCH ACCOUNTS
    // =========================================================================
    @Operation(summary = "Fetch Broker Accounts without Balance",
            description = "Fetches user Broker accounts without balance")
    @PostMapping("/accounts")
    public ResponseEntity<ApiResponse<List<DematAccountFetchResponse>>> fetchAccountsByPyId(
            @Parameter(description = "Fetch All Accounts by PY_ID", example = "1")
            @RequestParam Long pyId) {
        try {
            validatePyUserAccess(pyId);
            ApiResponse<List<DematAccountFetchResponse>> response = pyBrokerAccountService.fetchAccountsByPyId(pyId, false);
            return ResponseEntity.status(response.getStatusCode()).body(response);
        } catch (SecurityException se) {
            log.warn("Security rejection in /accounts | pyId={}: {}", pyId, se.getMessage());
            return ResponseEntity.status(HttpStatus.FORBIDDEN).body(ApiResponse.error(403, se.getMessage()));
        }
    }

     @Operation(summary = "Fetch Broker Account with Balance",
            description = "Fetches Broker account with balance")
    @PostMapping("/account")
    public ResponseEntity<ApiResponse<List<DematAccountFetchResponse>>> fetchAccountByPyBrokerId(
            @Parameter(description = "Fetch account by Py_Broker_Id", example = "1")
            @RequestParam Long pyBrokerId) {
        try {
            validateAccountOwnership(pyBrokerId);
            ApiResponse<List<DematAccountFetchResponse>> response = pyBrokerAccountService.fetchAccountsByPyBrokerId(pyBrokerId, true);
            return ResponseEntity.status(response.getStatusCode()).body(response);
        } catch (SecurityException se) {
            log.warn("Security rejection in /account | pyBrokerId={}: {}", pyBrokerId, se.getMessage());
            return ResponseEntity.status(HttpStatus.FORBIDDEN).body(ApiResponse.error(403, se.getMessage()));
        } catch (IllegalArgumentException iae) {
            log.warn("Account not found in /account | pyBrokerId={}: {}", pyBrokerId, iae.getMessage());
            return ResponseEntity.status(HttpStatus.NOT_FOUND).body(ApiResponse.error(404, iae.getMessage()));
        }
    }
    

    private static boolean isPlaceholderClientId(String clientId) {
        if (clientId == null || clientId.isBlank()) return true;
        String upper = clientId.trim().toUpperCase();
        return upper.matches("^PY-\\d+$")
                || "1100345678".equals(upper)
                || "NONE".equals(upper)
                || upper.contains("DEMO")
                || upper.contains("MOCK")
                || upper.contains("SAMPLE")
                || upper.contains("_SEED");
    }

    @Operation(summary = "Refresh Demat Account Broker Token",
            description = "Manually refresh session token via broker TOTP and microservice")
    @PostMapping("/account/refreshToken")
    public ResponseEntity<?> refreshAccountToken(
            @RequestParam(required = false) Long pyBrokerId,
            @RequestParam(required = false) String clientId) {
        log.info("POST /account/refreshToken | pyBrokerId={} clientId={}", pyBrokerId, clientId);
        try {
            PyBrokerAccountEntity account = null;
            if (pyBrokerId != null && pyBrokerId > 0) {
                account = pyBrokerAccountRepository.findById(pyBrokerId).orElse(null);
            }
            if (account == null && clientId != null && !clientId.isBlank()) {
                account = pyBrokerAccountRepository.findByClientIdIgnoreCase(clientId.trim()).orElse(null);
            }
            if (account == null) {
                if (pyBrokerId != null && pyBrokerId > 0) {
                    throw new IllegalArgumentException("Broker account not found: " + pyBrokerId);
                }
                if (clientId != null && !clientId.isBlank()) {
                    throw new IllegalArgumentException("Broker account not found for clientId: " + clientId);
                }
                return ResponseEntity.badRequest().body(ApiResponse.error(400, "pyBrokerId or clientId is required"));
            }

            validateAccountOwnership(account.getId());

            String newToken = pyTokenValidationService.refreshTokenInNewTransaction(account);
            if (newToken != null && !newToken.isBlank()) {
                return ResponseEntity.ok(ApiResponse.success("Session token refreshed successfully", Map.of(
                        "clientId", account.getClientId(),
                        "brokerType", account.getBrokerType(),
                        "status", "CONNECTED"
                )));
            } else {
                PyBrokerAccountEntity refreshed = pyBrokerAccountRepository.findById(account.getId()).orElse(account);
                String reason = refreshed.getLastLoginError();
                String errMsg = (reason != null && !reason.isBlank())
                        ? reason
                        : "Failed to refresh session token for " + account.getClientId() + ". Please verify API key, MPIN, and TOTP key.";
                return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(ApiResponse.error(401, errMsg));
            }
        } catch (SecurityException se) {
            log.warn("Security rejection in /account/refreshToken | pyBrokerId={}: {}", pyBrokerId, se.getMessage());
            return ResponseEntity.status(HttpStatus.FORBIDDEN).body(ApiResponse.error(403, se.getMessage()));
        } catch (IllegalArgumentException iae) {
            return ResponseEntity.status(HttpStatus.NOT_FOUND).body(ApiResponse.error(404, iae.getMessage()));
        } catch (Exception e) {
            log.error("Token refresh error | pyBrokerId={}: {}", pyBrokerId, e.getMessage());
            return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                    .body(ApiResponse.error(500, "Token refresh error: " + e.getMessage()));
        }
    }

    // =========================================================================
    // ✅ TOKEN AUDIT — brokerType param routes to AngelOne or Motilal
    // =========================================================================
    @Operation(summary = "Get Token Refresh Audit Log",
            description = "Retrieve the audit log. "
            + "brokerType = ANGELONE (default) or MOTILAL")
    @GetMapping("/tokens/audit")
    public ResponseEntity<?> getAuditLog(
            @Parameter(description = "Broker type", example = "ANGELONE")
            @RequestParam(required = false, defaultValue = "ANGELONE") BrokerType brokerType) {

        if (brokerType == BrokerType.MOTILAL) {
            List<MotilalTokenRefreshAuditEntity> audits = motilalTokenRefreshAuditRepository
                    .findAll(Sort.by(Sort.Direction.DESC, "attemptedAt"));
            JSONArray auditJson = responseBuilder.buildMotilalAuditJson(audits);
            return ResponseEntity.ok(auditJson.toString());
        }

        List<TokenRefreshAuditEntity> audits = tokenRefreshAuditRepository
                .findAll(Sort.by(Sort.Direction.DESC, "attemptedAt"));
        JSONArray auditJson = responseBuilder.buildAngelOneAuditJson(audits);
        return ResponseEntity.ok(auditJson.toString());
    }

    // =========================================================================
    // ✅ ORDER OPERATIONS — unchanged (AngelOne only for now)
    // =========================================================================
    /**
     * Resolves and verifies the target broker account ID on an incoming order request,
     * ensuring a specified clientId never collides with or falls back to another account.
     */
    private String resolveOrderAccountId(IndividualOrderRequest request) {
        if (request == null || (request.getAccId() == null && (request.getClientId() == null || request.getClientId().isBlank()))) {
            return "Account ID and order details are required";
        }
        if (request.getClientId() != null && !request.getClientId().isBlank()) {
            String targetClientId = request.getClientId().trim();
            boolean needClientLookup = (request.getAccId() == null);
            if (!needClientLookup) {
                Optional<PyBrokerAccountEntity> byId = pyBrokerAccountRepository.findById(request.getAccId());
                if (byId.isEmpty() || byId.get().getClientId() == null
                        || !byId.get().getClientId().trim().equalsIgnoreCase(targetClientId)) {
                    needClientLookup = true;
                    request.setAccId(null);
                }
            }
            if (needClientLookup) {
                pyBrokerAccountRepository.findByClientIdIgnoreCase(targetClientId)
                        .ifPresent(acc -> request.setAccId(acc.getId()));
            }
            if (request.getAccId() == null) {
                return "Demat account '" + targetClientId + "' is not connected with broker API credentials on server. Please connect it via Parent Children Trading -> Add Demat Account.";
            }
        } else if (request.getAccId() == null) {
            Long authUser = resolveAuthenticatedUserId();
            if (authUser != null && authUser > 0) {
                List<PyBrokerAccountEntity> userAccounts = pyBrokerAccountRepository.findByPyUserIdAndActiveTrue(authUser);
                if (!userAccounts.isEmpty()) {
                    request.setAccId(userAccounts.get(0).getId());
                }
            }
        }
        if (request.getAccId() == null) {
            return "Account ID and order details are required";
        }
        return null;
    }

    @Operation(summary = "Place Individual Buy",
            description = "Place a buy order directly via broker API or simulated paper trading with idempotency protection")
    @PostMapping("/order/buy")
    public ResponseEntity<?> placeIndividualBuy(
            @RequestBody IndividualOrderRequest request,
            @RequestHeader(value = "Idempotency-Key", required = false) String idempotencyHeader) {
        log.info("POST /order/buy | accId={}, symbol={}", request.getAccId(), request.getTradingSymbol());

        String keyToUse = (request.getIdempotencyKey() != null && !request.getIdempotencyKey().isBlank())
                ? request.getIdempotencyKey()
                : idempotencyHeader;
        if (keyToUse != null) {
            request.setIdempotencyKey(keyToUse.trim());
        }

        try {
            String resolveError = resolveOrderAccountId(request);
            if (resolveError != null) {
                return responseBuilder.buildError(400, resolveError);
            }
            validateAccountOwnership(request.getAccId());
            Long pyUserId = resolveAuthenticatedUserId();
            OrderIdempotencyService.IdempotentResult result = orderIdempotencyService.execute(
                    pyUserId, request.getAccId(), request.getIdempotencyKey(), request, "BUY",
                    () -> {
                        Order order = pyBrokerAccountService.placeIndividualOrder(request, "BUY");
                        return responseBuilder.buildOrderOperationResponse(order.orderId, order.uniqueOrderId);
                    }
            );
            return ResponseEntity.status(result.getStatusCode()).body(result.getPayload().toString());

        } catch (IdempotencyConflictException ice) {
            log.warn("Idempotency conflict | accId={}: {}", request.getAccId(), ice.getMessage());
            return responseBuilder.buildError(ice.getStatusCode(), ice.getMessage());
        } catch (SecurityException se) {
            log.warn("Security rejection | accId={}: {}", request.getAccId(), se.getMessage());
            return responseBuilder.buildError(403, se.getMessage());
        } catch (IllegalArgumentException | IllegalStateException e) {
            log.warn("Order validation/balance rejected | accId={}: {}", request.getAccId(), e.getMessage());
            return responseBuilder.buildError(400, e.getMessage());
        } catch (Exception e) {
            log.error("BUY order failed | accId={}: {}", request.getAccId(), e.getMessage(), e);
            return responseBuilder.buildError(400, e.getMessage() != null ? e.getMessage() : "Buy order failed");
        }
    }

    @Operation(summary = "Place Individual Sell",
            description = "Place a sell order directly via broker API or simulated paper trading with idempotency protection")
    @PostMapping("/order/sell")
    public ResponseEntity<?> placeIndividualSell(
            @RequestBody IndividualOrderRequest request,
            @RequestHeader(value = "Idempotency-Key", required = false) String idempotencyHeader) {
        log.info("POST /order/sell | accId={}, symbol={}", request.getAccId(), request.getTradingSymbol());

        String keyToUse = (request.getIdempotencyKey() != null && !request.getIdempotencyKey().isBlank())
                ? request.getIdempotencyKey()
                : idempotencyHeader;
        if (keyToUse != null) {
            request.setIdempotencyKey(keyToUse.trim());
        }

        try {
            String resolveError = resolveOrderAccountId(request);
            if (resolveError != null) {
                return responseBuilder.buildError(400, resolveError);
            }
            validateAccountOwnership(request.getAccId());
            Long pyUserId = resolveAuthenticatedUserId();
            OrderIdempotencyService.IdempotentResult result = orderIdempotencyService.execute(
                    pyUserId, request.getAccId(), request.getIdempotencyKey(), request, "SELL",
                    () -> {
                        Order order = pyBrokerAccountService.placeIndividualOrder(request, "SELL");
                        return responseBuilder.buildOrderOperationResponse(order.orderId, order.uniqueOrderId);
                    }
            );
            return ResponseEntity.status(result.getStatusCode()).body(result.getPayload().toString());

        } catch (IdempotencyConflictException ice) {
            log.warn("Idempotency conflict | accId={}: {}", request.getAccId(), ice.getMessage());
            return responseBuilder.buildError(ice.getStatusCode(), ice.getMessage());
        } catch (SecurityException se) {
            log.warn("Security rejection | accId={}: {}", request.getAccId(), se.getMessage());
            return responseBuilder.buildError(403, se.getMessage());
        } catch (IllegalArgumentException | IllegalStateException e) {
            log.warn("Order validation/holding rejected | accId={}: {}", request.getAccId(), e.getMessage());
            return responseBuilder.buildError(400, e.getMessage());
        } catch (Exception e) {
            log.error("SELL order failed | accId={}: {}", request.getAccId(), e.getMessage(), e);
            return responseBuilder.buildError(400, e.getMessage() != null ? e.getMessage() : "Sell order failed");
        }
    }

    @Operation(summary = "Get Paper Trading Balance", description = "Fetch virtual cash balance for paper trading account")
    @GetMapping("/paper/balance")
    public ResponseEntity<?> getPaperBalance(@RequestParam Long accId) {
        try {
            validateReadOnlyPaperAccess(accId);
            Long pyUserId = resolveAuthenticatedUserId();
            if (pyUserId == null || pyUserId <= 0) {
                PyBrokerAccountEntity account = pyBrokerAccountRepository.findById(accId).orElse(null);
                if (account != null && account.getPyUser() != null) {
                    pyUserId = account.getPyUser().getId();
                }
            }
            PaperAccountBalanceEntity balance = paperTradingEngine.getOrCreateBalance(pyUserId, accId);
            return ResponseEntity.ok(balance);
        } catch (SecurityException se) {
            log.warn("Security rejection in /paper/balance | accId={}: {}", accId, se.getMessage());
            return responseBuilder.buildError(403, se.getMessage());
        } catch (IllegalArgumentException iae) {
            log.warn("Invalid account in /paper/balance | accId={}: {}", accId, iae.getMessage());
            return responseBuilder.buildError(404, iae.getMessage());
        } catch (Exception e) {
            log.error("Failed to fetch paper balance | accId={}: {}", accId, e.getMessage(), e);
            return responseBuilder.buildError(500, "Failed to fetch paper balance");
        }
    }

    private void validateReadOnlyPaperAccess(Long accId) {
        if (accId == null) {
            throw new IllegalArgumentException("Account ID cannot be null");
        }
        PyBrokerAccountEntity account = pyBrokerAccountRepository.findById(accId)
                .orElseThrow(() -> new IllegalArgumentException("Demat account not found: " + accId));
        Authentication auth = SecurityContextHolder.getContext().getAuthentication();
        if (auth == null || !auth.isAuthenticated() || "anonymousUser".equalsIgnoreCase(auth.getName())) {
            throw new SecurityException("Unauthorized: Authentication is required to access demat accounts");
        }
        Long authenticatedUserId = resolveAuthenticatedUserId();
        if (authenticatedUserId == null || authenticatedUserId <= 0) {
            throw new SecurityException("Unauthorized: Unable to verify authenticated user identity");
        }
        Optional<PyUser> userOpt = pyUserRepository.findById(authenticatedUserId);
        if (userOpt.isPresent() && userOpt.get().getRole() == PyUser.Role.SUPER_ADMIN) {
            return;
        }
        if (account.getPyUser() == null || !account.getPyUser().getId().equals(authenticatedUserId)) {
            throw new SecurityException("Unauthorized: Account " + accId + " does not belong to authenticated user");
        }
    }

    @Operation(summary = "Get Paper Trading Positions", description = "Fetch virtual positions for paper trading account")
    @GetMapping("/paper/positions")
    public ResponseEntity<?> getPaperPositions(@RequestParam Long accId) {
        try {
            validateAccountOwnership(accId);
            List<PaperPositionEntity> positions = paperTradingEngine.getPositions(accId);
            return ResponseEntity.ok(positions);
        } catch (SecurityException se) {
            log.warn("Security rejection in /paper/positions | accId={}: {}", accId, se.getMessage());
            return responseBuilder.buildError(403, se.getMessage());
        } catch (IllegalArgumentException iae) {
            log.warn("Invalid account in /paper/positions | accId={}: {}", accId, iae.getMessage());
            return responseBuilder.buildError(404, iae.getMessage());
        } catch (Exception e) {
            log.error("Failed to fetch paper positions | accId={}: {}", accId, e.getMessage(), e);
            return responseBuilder.buildError(500, "Failed to fetch paper positions");
        }
    }

    private void validateAccountOwnership(Long accId) {
        if (accId == null) {
            throw new IllegalArgumentException("Account ID cannot be null");
        }
        PyBrokerAccountEntity account = pyBrokerAccountRepository.findById(accId)
                .orElseThrow(() -> new IllegalArgumentException("Demat account not found: " + accId));

        Authentication auth = SecurityContextHolder.getContext().getAuthentication();
        if (auth == null || !auth.isAuthenticated() || "anonymousUser".equalsIgnoreCase(auth.getName())) {
            throw new SecurityException("Unauthorized: Authentication is required to access demat accounts");
        }

        Long authenticatedUserId = resolveAuthenticatedUserId();
        if (authenticatedUserId == null || authenticatedUserId <= 0) {
            throw new SecurityException("Unauthorized: Unable to verify authenticated user identity");
        }
        if (account.getPyUser() == null || !account.getPyUser().getId().equals(authenticatedUserId)) {
            log.warn("Security rejection: authenticated user {} attempted to access demat account {} owned by pyUser {}",
                    authenticatedUserId, accId, account.getPyUser() != null ? account.getPyUser().getId() : null);
            throw new SecurityException("Unauthorized: Account " + accId + " does not belong to authenticated user");
        }
    }

    private void validatePyUserAccess(Long pyUserId) {
        if (pyUserId == null) {
            throw new IllegalArgumentException("User ID cannot be null");
        }
        Authentication auth = SecurityContextHolder.getContext().getAuthentication();
        if (auth == null || !auth.isAuthenticated() || "anonymousUser".equalsIgnoreCase(auth.getName())) {
            throw new SecurityException("Unauthorized: Authentication is required");
        }

        Long authenticatedUserId = resolveAuthenticatedUserId();
        if (authenticatedUserId == null || authenticatedUserId <= 0) {
            throw new SecurityException("Unauthorized: Unable to verify authenticated user identity");
        }
        if (!pyUserId.equals(authenticatedUserId)) {
            log.warn("Security rejection: authenticated user {} attempted to access resources for pyUser {}",
                    authenticatedUserId, pyUserId);
            throw new SecurityException("Unauthorized: Cannot access or modify accounts for another user");
        }
    }

    private Optional<PyUser> findAuthenticatedUserEntity() {
        Authentication auth = SecurityContextHolder.getContext().getAuthentication();
        if (auth == null || !auth.isAuthenticated() || "anonymousUser".equalsIgnoreCase(auth.getName())) {
            return Optional.empty();
        }
        String principal = auth.getName() != null ? auth.getName().trim() : "";
        if (!principal.isEmpty()) {
            Optional<PyUser> exact = pyUserRepository.findByPhoneNumber(principal);
            if (exact.isPresent()) return exact;
            String digits = principal.replaceAll("[^0-9]", "");
            if (digits.length() >= 10) {
                String phone10 = digits.substring(digits.length() - 10);
                Optional<PyUser> flex = pyUserRepository.findByPhoneNumber(phone10)
                        .or(() -> pyUserRepository.findByPhoneNumber("+91" + phone10))
                        .or(() -> pyUserRepository.findByPhoneNumber("91" + phone10));
                if (flex.isPresent()) return flex;
            }
            Optional<PyUser> byEmail = pyUserRepository.findByEmail(principal);
            if (byEmail.isPresent()) return byEmail;
        }
        if (pyJwtUtil != null && RequestContextHolder.getRequestAttributes() instanceof ServletRequestAttributes attrs) {
            try {
                String header = attrs.getRequest().getHeader("Authorization");
                if (header != null && header.startsWith("Bearer ")) {
                    Long jwtUid = pyJwtUtil.extractUserId(header.substring(7).trim());
                    if (jwtUid != null && jwtUid > 0) {
                        Optional<PyUser> byId = pyUserRepository.findById(jwtUid);
                        if (byId.isPresent()) return byId;
                    }
                }
            } catch (Exception ignored) {}
        }
        return Optional.empty();
    }

    private Long resolveAuthenticatedUserId() {
        Authentication auth = SecurityContextHolder.getContext().getAuthentication();
        if (auth != null && auth.isAuthenticated() && !"anonymousUser".equalsIgnoreCase(auth.getName())) {
            String principal = auth.getName() != null ? auth.getName().trim() : "";
            if (!principal.isEmpty()) {
                Optional<PyUser> userOpt = pyUserRepository.findByPhoneNumber(principal);
                if (userOpt.isPresent()) {
                    return userOpt.get().getId();
                }
                String digits = principal.replaceAll("[^0-9]", "");
                if (digits.length() >= 10) {
                    String phone10 = digits.substring(digits.length() - 10);
                    Optional<PyUser> flex = pyUserRepository.findByPhoneNumber(phone10)
                            .or(() -> pyUserRepository.findByPhoneNumber("+91" + phone10))
                            .or(() -> pyUserRepository.findByPhoneNumber("91" + phone10));
                    if (flex.isPresent()) {
                        return flex.get().getId();
                    }
                }
                Optional<PyUser> byEmail = pyUserRepository.findByEmail(principal);
                if (byEmail.isPresent()) {
                    return byEmail.get().getId();
                }
            }
            if (pyJwtUtil != null && RequestContextHolder.getRequestAttributes() instanceof ServletRequestAttributes attrs) {
                try {
                    HttpServletRequest req = attrs.getRequest();
                    String header = req.getHeader("Authorization");
                    if (header != null && header.startsWith("Bearer ")) {
                        Long jwtUid = pyJwtUtil.extractUserId(header.substring(7).trim());
                        if (jwtUid != null && jwtUid > 0) {
                            return jwtUid;
                        }
                    }
                } catch (Exception ignored) {}
            }
            try {
                long parsed = Long.parseLong(principal);
                if (parsed > 0 && (parsed < 1_000_000_000L || pyUserRepository.findById(parsed).isPresent())) {
                    return parsed;
                }
            } catch (NumberFormatException ignored) {}
        }
        return 0L;
    }

    @Operation(summary = "Get Order History",
            description = "Fetch all orders for the day for a demat account")
    @GetMapping("/order/history")
    public ResponseEntity<?> getOrderHistory(
            @Parameter(description = "Demat account ID", example = "1")
            @RequestParam Long accId) {
        log.info("GET /order/history | accId={}", accId);
        try {
            validateAccountOwnership(accId);
            JSONObject response = pyBrokerAccountService.getOrderHistory(accId);
            return ResponseEntity.ok(response.toString());
        } catch (SecurityException se) {
            log.warn("Security rejection in /order/history | accId={}: {}", accId, se.getMessage());
            return responseBuilder.buildError(403, se.getMessage());
        } catch (IllegalArgumentException iae) {
            log.warn("Invalid account in /order/history | accId={}: {}", accId, iae.getMessage());
            return responseBuilder.buildError(404, iae.getMessage());
        } catch (Exception e) {
            log.error("Fetch order history failed | accId={}: {}", accId, e.getMessage(), e);
            return responseBuilder.buildError(400, "Failed to fetch order history");
        }
    }

    @Operation(summary = "Start Live Holdings Feed",
            description = "Fetches holdings from broker and starts live WS feed")
    @PostMapping("/order/live-holdings/start")
    public ResponseEntity<?> startLiveHoldings(@RequestParam Long accId) {
        log.info("POST /order/live-holdings/start | accId={}", accId);
        try {
            liveHoldingsWebSocketManager.startLiveFeed(accId);
            return ResponseEntity.ok(
                    ApiResponse.success("Live feed started for accId: " + accId));
        } catch (Exception e) {
            log.error("Start live holdings failed | accId={}: {}", accId, e.getMessage(), e);
            return responseBuilder.buildError(400, "Failed to start live holdings feed");
        }
    }

    @Operation(summary = "Stop Live Holdings Feed",
            description = "Stop live WS feed for an account")
    @PostMapping("/order/live-holdings/stop")
    public ResponseEntity<?> stopLiveHoldings(@RequestParam Long accId) {
        log.info("POST /order/live-holdings/stop | accId={}", accId);
        try {
            liveHoldingsWebSocketManager.stopLiveFeed(accId);
            return ResponseEntity.ok(
                    ApiResponse.success("Live feed stopped for accId: " + accId));
        } catch (Exception e) {
            log.error("Stop live holdings failed | accId={}: {}", accId, e.getMessage(), e);
            return responseBuilder.buildError(400, "Failed to stop live holdings feed");
        }
    }

    @Operation(
            summary = "Get Broker Accounts Grouped By Broker Name",
            description = "Fetch broker accounts grouped by broker name. "
            + "SUPER_ADMIN → all accounts. "
            + "ADMIN/USER → only their accounts.")
    @GetMapping("/broker-accounts/grouped/{pyId}")
    public ResponseEntity<ApiResponse<Map<String, List<PyBrokerAccountSummaryDto>>>> getBrokerAccountsGrouped(
            @PathVariable Long pyId) {
        try {
            validatePyUserAccess(pyId);
            ApiResponse<Map<String, List<PyBrokerAccountSummaryDto>>> response
                    = pyBrokerAccountService.getBrokerAccountsGrouped(pyId);
            return ResponseEntity.status(response.getStatusCode()).body(response);
        } catch (SecurityException se) {
            log.warn("Security rejection in /broker-accounts/grouped/{}: {}", pyId, se.getMessage());
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(ApiResponse.error(403, se.getMessage()));
        } catch (RuntimeException e) {
            log.error("Runtime exception in getBrokerAccountsGrouped: {}", e.getMessage(), e);
            return ResponseEntity
                    .status(HttpStatus.BAD_REQUEST)
                    .body(ApiResponse.error(400, "Bad request"));
        }
    }

    @Operation(
            summary = "Get Positions",
            description = "Fetch open positions for a broker account. Supports AngelOne, Motilal, Dhan.")
    @GetMapping("/order/positions")
    public ResponseEntity<?> getPositions(
            @Parameter(description = "Broker account ID", example = "1")
            @RequestParam Long accId) {
        log.info("GET /order/positions | accId={}", accId);
        try {
            validateAccountOwnership(accId);
            JSONObject response = pyBrokerAccountService.getPositions(accId);
            return ResponseEntity.ok(response.toString());
        } catch (SecurityException se) {
            log.warn("Security rejection in /order/positions | accId={}: {}", accId, se.getMessage());
            return responseBuilder.buildError(403, se.getMessage());
        } catch (IllegalArgumentException iae) {
            log.warn("Invalid account in /order/positions | accId={}: {}", accId, iae.getMessage());
            return responseBuilder.buildError(404, iae.getMessage());
        } catch (Exception e) {
            log.error("Fetch positions failed | accId={}: {}", accId, e.getMessage(), e);
            return responseBuilder.buildError(400, "Failed to fetch positions: " + e.getMessage());
        }
    }

    @Operation(
            summary = "Get Demat Holdings",
            description = "Fetch real equity delivery holdings from broker account. Supports AngelOne, Dhan, Zerodha, Upstox.")
    @GetMapping("/order/holdings")
    public ResponseEntity<?> getHoldings(
            @Parameter(description = "Broker account ID", example = "1")
            @RequestParam Long accId) {
        log.info("GET /order/holdings | accId={}", accId);
        try {
            validateAccountOwnership(accId);
            JSONObject response = pyBrokerAccountService.getHoldings(accId);
            return ResponseEntity.ok(response.toString());
        } catch (SecurityException se) {
            log.warn("Security rejection in /order/holdings | accId={}: {}", accId, se.getMessage());
            return responseBuilder.buildError(403, se.getMessage());
        } catch (IllegalArgumentException iae) {
            log.warn("Invalid account in /order/holdings | accId={}: {}", accId, iae.getMessage());
            return responseBuilder.buildError(404, iae.getMessage());
        } catch (Exception e) {
            log.error("Fetch holdings failed | accId={}: {}", accId, e.getMessage(), e);
            return responseBuilder.buildError(400, "Failed to fetch holdings: " + e.getMessage());
        }
    }

    @PostMapping("/modifyOrder")
    public ResponseEntity<ApiResponse<Order>> modifyOrder(
            @RequestBody ModifyOrderRequest request) {
        try {
            if (request == null || request.getAccId() == null) {
                return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                        .body(ApiResponse.error(400, "Account ID and order details are required"));
            }
            validateAccountOwnership(request.getAccId());
            Order order = pyBrokerAccountService.modifyIndividualOrder(request);
            return ResponseEntity.ok(ApiResponse.success("Order modified successfully", order));
        } catch (SecurityException se) {
            log.warn("Security rejection in /modifyOrder: {}", se.getMessage());
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(ApiResponse.error(403, se.getMessage()));
        } catch (IllegalArgumentException | IllegalStateException e) {
            log.warn("Validation failure in /modifyOrder: {}", e.getMessage());
            return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                    .body(ApiResponse.error(400, e.getMessage()));
        } catch (Exception e) {
            log.error("Modify order failed: {}", e.getMessage(), e);
            return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                    .body(ApiResponse.error(500, "Modify order failed: " + e.getMessage()));
        }
    }

    @PostMapping("/cancelOrder")
    public ResponseEntity<ApiResponse<Order>> cancelOrder(
            @RequestBody CancelOrderRequest request) {
        try {
            if (request == null || request.getAccId() == null) {
                return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                        .body(ApiResponse.error(400, "Account ID and order details are required"));
            }
            validateAccountOwnership(request.getAccId());
            Order order = pyBrokerAccountService.cancelIndividualOrder(request);
            return ResponseEntity.ok(ApiResponse.success("Order cancelled successfully", order));
        } catch (SecurityException se) {
            log.warn("Security rejection in /cancelOrder: {}", se.getMessage());
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(ApiResponse.error(403, se.getMessage()));
        } catch (IllegalArgumentException | IllegalStateException e) {
            log.warn("Validation failure in /cancelOrder: {}", e.getMessage());
            return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                    .body(ApiResponse.error(400, e.getMessage()));
        } catch (Exception e) {
            log.error("Cancel order failed: {}", e.getMessage(), e);
            return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                    .body(ApiResponse.error(500, "Cancel order failed: " + e.getMessage()));
        }
    }

    @Operation(summary = "Get LTP", description = "Get LTP by broker account ID")
    @GetMapping("/market/ltp")
    public ResponseEntity<?> getLTP(
            @RequestParam Long brokerId,
            @RequestParam String exchange,
            @RequestParam String tradingSymbol,
            @RequestParam String symbolToken) {
        log.info("GET /market/ltp | brokerId={} exchange={} symbol={} token={}",
                brokerId, exchange, tradingSymbol, symbolToken);
        try {
            JSONObject response = pyBrokerAccountService.getLTP(
                    brokerId, exchange, tradingSymbol, symbolToken);
            return response != null
                    ? ResponseEntity.ok(response.toMap())
                    : ResponseEntity.badRequest().body("Failed to get LTP");
        } catch (Exception e) {
            log.error("LTP failed | brokerId={}: {}", brokerId, e.getMessage(), e);
            return ResponseEntity.badRequest().body(ApiResponse.error(400, "Failed to get LTP"));
        }
    }

    @Operation(summary = "Convert Position",
            description = "Convert a position's margin product type e.g. DELIVERY → INTRADAY")
    @PostMapping("/order/convertPosition")
    public ResponseEntity<?> convertPosition(
            @RequestBody ConvertPositionRequest request) {
        if (request == null || request.getAccId() == null) {
            return ResponseEntity.badRequest().body("Account ID is required to convert position");
        }
        log.info("POST /order/convertPosition | accId={} symbol={} {} -> {}",
                request.getAccId(), request.getTradingsymbol(),
                request.getOldproducttype(), request.getNewproducttype());
        try {
            validateAccountOwnership(request.getAccId());
            JSONObject response = pyBrokerAccountService.convertPosition(request.getAccId(), request);
            return ResponseEntity.ok(response.toMap());
        } catch (SecurityException se) {
            log.warn("Security rejection in /order/convertPosition: {}", se.getMessage());
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(ApiResponse.error(403, se.getMessage()));
        } catch (IllegalArgumentException | IllegalStateException | UnsupportedOperationException e) {
            log.warn("Validation failure in /order/convertPosition: {}", e.getMessage());
            return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                    .body(ApiResponse.error(400, e.getMessage()));
        } catch (Exception e) {
            log.error("Convert position failed | accId={}: {}", request.getAccId(), e.getMessage(), e);
            return ResponseEntity.badRequest()
                    .body("Convert position failed: " + e.getMessage());
        }
    }

    // =========================================================================
    // ✅ COPY TRADING — Persistent Child / Follower Demat Accounts across all laptops
    // =========================================================================
    @Operation(summary = "Get Persistent Child Accounts", description = "Fetch configured child/follower accounts for copy trading across all devices")
    @GetMapping("/copy-trading/accounts")
    @org.springframework.transaction.annotation.Transactional
    public ResponseEntity<?> getCopyTradingChildAccounts(@RequestParam(required = false) Long pyId) {
        Long authId = resolveAuthenticatedUserId();
        Long resolvedPyId = (authId != null && authId > 0) ? authId : pyId;
        if (resolvedPyId == null || resolvedPyId <= 0) {
            return ResponseEntity.ok(ApiResponse.success("Empty child accounts", List.of()));
        }
        final Long targetPyId = resolvedPyId;
        boolean callerIsSuperAdmin = SecurityContextHolder.getContext().getAuthentication() != null
                && SecurityContextHolder.getContext().getAuthentication().getAuthorities().stream()
                        .anyMatch(a -> "ROLE_SUPER_ADMIN".equalsIgnoreCase(a.getAuthority()) || "SUPER_ADMIN".equalsIgnoreCase(a.getAuthority()));
        if (childAccountRepository == null) {
            return ResponseEntity.ok(ApiResponse.success("Empty child accounts", List.of()));
        }
        try {
            var existing = childAccountRepository.findByPyUserIdOrderByCreatedAtAsc(targetPyId).stream()
                    .filter(a -> !isPlaceholderClientId(a.getClientId()))
                    .collect(java.util.stream.Collectors.toCollection(ArrayList::new));

            if (pyBrokerAccountRepository != null) {
                java.util.Set<String> tracked = existing.stream()
                        .map(c -> c.getClientId().trim().toUpperCase())
                        .collect(java.util.stream.Collectors.toSet());

                var ownedBrokers = pyBrokerAccountRepository.findByPyUserIdOrderByIsOwnDesc(targetPyId).stream()
                        .filter(a -> !isPlaceholderClientId(a.getClientId()))
                        .toList();

                java.util.Set<String> validMasterCids = ownedBrokers.stream()
                        .map(a -> a.getClientId().trim().toUpperCase())
                        .collect(java.util.stream.Collectors.toSet());

                java.util.Map<String, com.py.demataccount.entity.PyCopyTradingChildAccountEntity> dedupMap = new java.util.LinkedHashMap<>();
                List<com.py.demataccount.entity.PyCopyTradingChildAccountEntity> duplicateRows = new ArrayList<>();
                for (var exRow : existing) {
                    if (exRow.getClientId() == null) continue;
                    String key = exRow.getClientId().trim().toUpperCase();
                    if (!dedupMap.containsKey(key)) {
                        dedupMap.put(key, exRow);
                    } else {
                        duplicateRows.add(exRow);
                    }
                }
                if (!duplicateRows.isEmpty()) {
                    childAccountRepository.deleteAll(duplicateRows);
                    existing = new ArrayList<>(dedupMap.values());
                }

                // Remove stale ghost rows in py_copy_trading_child_accounts that have NO credentials in py_broker_master_accounts
                List<com.py.demataccount.entity.PyCopyTradingChildAccountEntity> ghostChildren = existing.stream()
                        .filter(c -> c.getClientId() != null && !validMasterCids.contains(c.getClientId().trim().toUpperCase()))
                        .toList();
                if (!ghostChildren.isEmpty()) {
                    childAccountRepository.deleteAll(ghostChildren);
                    existing.removeAll(ghostChildren);
                }

                // Identify the single primary master (first isOwn=true, or first account overall)
                String primaryMasterCid = null;
                for (var b : ownedBrokers) {
                    if (Boolean.TRUE.equals(b.getIsOwn())) {
                        primaryMasterCid = b.getClientId().trim().toUpperCase();
                        break;
                    }
                }
                if (primaryMasterCid == null && !ownedBrokers.isEmpty()) {
                    primaryMasterCid = ownedBrokers.get(0).getClientId().trim().toUpperCase();
                }

                boolean callerCanViewIp = callerIsSuperAdmin;
                if (!callerCanViewIp && pyUserRepository != null) {
                    callerCanViewIp = pyUserRepository.findById(targetPyId)
                            .map(u -> u.getWalletBalance() >= 500.0)
                            .orElse(false);
                }
                List<com.py.demataccount.entity.PyCopyTradingChildAccountEntity> toInsert = new ArrayList<>();
                for (var a : ownedBrokers) {
                    String cidUpper = a.getClientId().trim().toUpperCase();
                    String resolvedIp = "";
                    if (a.getBrokerRegisteredIp() != null && !a.getBrokerRegisteredIp().isBlank()) {
                        if (callerCanViewIp) {
                            resolvedIp = pyBrokerIpConfigService != null
                                    ? pyBrokerIpConfigService.resolveWhitelistIpForDisplay(a.getBrokerRegisteredIp())
                                    : a.getBrokerRegisteredIp().split(":")[0];
                        } else {
                            resolvedIp = "Protected Pool IP";
                        }
                    }
                    if (cidUpper.equals(primaryMasterCid)) {
                        continue;
                    }
                    if (tracked.contains(cidUpper)) {
                        for (var exChild : existing) {
                            if (exChild.getClientId() != null && exChild.getClientId().trim().equalsIgnoreCase(cidUpper)
                                    && !resolvedIp.isBlank()
                                    && !resolvedIp.equals(exChild.getStaticIp())) {
                                exChild.setStaticIp(resolvedIp);
                                childAccountRepository.save(exChild);
                            }
                        }
                        continue;
                    }
                    com.py.demataccount.entity.PyCopyTradingChildAccountEntity entity = new com.py.demataccount.entity.PyCopyTradingChildAccountEntity();
                    entity.setPyUserId(targetPyId);
                    entity.setClientId(a.getClientId().trim());
                    entity.setBroker(a.getBrokerType() != null ? a.getBrokerType().name() : "ANGELONE");
                    entity.setName(a.getUserName() != null ? a.getUserName() : a.getClientId());
                    entity.setMultiplier(1.0);
                    entity.setCopyMode("ALL");
                    entity.setActive(Boolean.TRUE.equals(a.getActive()));
                    entity.setBalance(0.0);
                    entity.setMaxDailyLoss(15000.0);
                    entity.setStaticIp(resolvedIp);
                    toInsert.add(entity);
                    tracked.add(cidUpper);
                }
                if (!toInsert.isEmpty()) {
                    childAccountRepository.saveAll(toInsert);
                    existing.addAll(toInsert);
                }
            }
            return ResponseEntity.ok(ApiResponse.success("Fetched child accounts", existing));
        } catch (Exception e) {
            log.error("Failed to fetch copy trading child accounts for pyId={}: {}", targetPyId, e.getMessage());
            return ResponseEntity.ok(ApiResponse.success("Empty child accounts", List.of()));
        }
    }

    @Operation(summary = "Sync Persistent Child Accounts", description = "Save/update child/follower accounts so they persist across any browser/laptop")
    @PostMapping("/copy-trading/accounts/sync")
    @org.springframework.transaction.annotation.Transactional
    public ResponseEntity<?> syncCopyTradingChildAccounts(@RequestBody List<Map<String, Object>> accountPayloads, @RequestParam(required = false) Long pyId) {
        Long authId = resolveAuthenticatedUserId();
        Long targetPyId = (authId != null && authId > 0) ? authId : pyId;
        if (targetPyId == null || targetPyId <= 0 || childAccountRepository == null || accountPayloads == null) {
            return ResponseEntity.ok(ApiResponse.success("Sync skipped", List.of()));
        }
        try {
            for (Map<String, Object> item : accountPayloads) {
                String cid = (String) item.getOrDefault("clientId", item.get("loginId"));
                if (isPlaceholderClientId(cid)) continue;
                String cleanCid = cid.trim();
                // Strict per-login isolation: never sync another login's Demat under targetPyId
                var ownedAccOpt = pyBrokerAccountRepository != null
                        ? pyBrokerAccountRepository.findByClientIdIgnoreCase(cleanCid)
                        : Optional.<PyBrokerAccountEntity>empty();
                boolean belongsToCaller = ownedAccOpt.isPresent()
                        && ownedAccOpt.get().getPyUser() != null
                        && targetPyId.equals(ownedAccOpt.get().getPyUser().getId());
                if (!belongsToCaller) {
                    childAccountRepository.findFirstByPyUserIdAndClientIdIgnoreCase(targetPyId, cleanCid)
                            .ifPresent(childAccountRepository::delete);
                    log.warn("[CopyTrading] Blocked cross-user sync of foreign Demat clientId={} into pyUser={}", cleanCid, targetPyId);
                    continue;
                }
                String broker = (String) item.getOrDefault("broker", item.getOrDefault("brokerType", "ANGELONE"));
                String name = (String) item.getOrDefault("name", item.getOrDefault("userName", cleanCid));
                Number multNum = (Number) item.getOrDefault("multiplier", 1.0);
                double rawMult = multNum != null ? multNum.doubleValue() : 1.0;
                double mult = (rawMult > 0.0 && rawMult <= 50.0) ? rawMult : 1.0;
                String copyMode = (String) item.getOrDefault("copyMode", "ALL");
                Object activeObj = item.containsKey("active") ? item.get("active") : item.get("isActive");
                Boolean active = activeObj instanceof Boolean ? (Boolean) activeObj
                        : (activeObj != null ? Boolean.parseBoolean(activeObj.toString()) : true);
                Number balNum = (Number) item.getOrDefault("balance", item.getOrDefault("availableCash", 0.0));
                Double bal = balNum != null ? balNum.doubleValue() : 0.0;
                Number maxLossNum = (Number) item.getOrDefault("maxDailyLoss", 15000.0);
                Double maxLoss = maxLossNum != null ? maxLossNum.doubleValue() : 15000.0;

                var existing = childAccountRepository.findFirstByPyUserIdAndClientIdIgnoreCase(targetPyId, cleanCid);
                com.py.demataccount.entity.PyCopyTradingChildAccountEntity entity = existing.orElseGet(com.py.demataccount.entity.PyCopyTradingChildAccountEntity::new);
                entity.setPyUserId(targetPyId);
                entity.setClientId(cleanCid.toUpperCase());
                entity.setBroker(broker != null ? broker.toUpperCase() : "ANGELONE");
                entity.setName(name);
                entity.setMultiplier(mult);
                entity.setCopyMode(copyMode);
                entity.setActive(active);
                entity.setBalance(bal);
                entity.setMaxDailyLoss(maxLoss);
                if (item.get("staticIp") != null && !item.get("staticIp").toString().isBlank()) {
                    String rawStatic = item.get("staticIp").toString().trim();
                    entity.setStaticIp("Protected Pool IP".equalsIgnoreCase(rawStatic)
                            ? "Protected Pool IP"
                            : (pyBrokerIpConfigService != null
                                ? pyBrokerIpConfigService.resolveWhitelistIpForDisplay(rawStatic)
                                : rawStatic.split(":")[0]));
                } else if ((entity.getStaticIp() == null || entity.getStaticIp().isBlank()) && pyBrokerAccountRepository != null) {
                    pyBrokerAccountRepository.findByClientIdIgnoreCase(cleanCid).ifPresent(acc -> {
                        if (acc.getBrokerRegisteredIp() != null && !acc.getBrokerRegisteredIp().isBlank()) {
                            String reg = pyBrokerIpConfigService != null
                                    ? pyBrokerIpConfigService.resolveWhitelistIpForDisplay(acc.getBrokerRegisteredIp())
                                    : acc.getBrokerRegisteredIp().split(":")[0];
                            entity.setStaticIp(reg);
                        }
                    });
                }
                childAccountRepository.save(entity);
            }
            var all = childAccountRepository.findByPyUserIdOrderByCreatedAtAsc(targetPyId).stream()
                    .filter(a -> !isPlaceholderClientId(a.getClientId()))
                    .toList();
            return ResponseEntity.ok(ApiResponse.success("Child accounts synced successfully across all devices", all));
        } catch (Exception e) {
            log.error("Failed to sync child accounts: {}", e.getMessage(), e);
            return ResponseEntity.status(500).body(ApiResponse.error(500, "Failed to sync: " + e.getMessage()));
        }
    }

    @Operation(summary = "Toggle/Update Single Child Account", description = "Atomically persist active/paused status or multiplier for a single child account")
    @PostMapping("/copy-trading/accounts/toggle")
    @org.springframework.transaction.annotation.Transactional
    public ResponseEntity<?> toggleCopyTradingChildAccount(@RequestBody Map<String, Object> payload, @RequestParam(required = false) Long pyId) {
        Long authId = resolveAuthenticatedUserId();
        Long targetPyId = (authId != null && authId > 0) ? authId : pyId;
        if (targetPyId == null || targetPyId <= 0 || childAccountRepository == null || payload == null) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, "Invalid request"));
        }
        String cid = String.valueOf(payload.getOrDefault("clientId", "")).trim();
        if (cid.isEmpty() || isPlaceholderClientId(cid)) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, "Valid clientId is required"));
        }
        var ownedAccOpt = pyBrokerAccountRepository != null
                ? pyBrokerAccountRepository.findByClientIdIgnoreCase(cid)
                : Optional.<PyBrokerAccountEntity>empty();
        if (ownedAccOpt.isEmpty() || ownedAccOpt.get().getPyUser() == null
                || !targetPyId.equals(ownedAccOpt.get().getPyUser().getId())) {
            childAccountRepository.findFirstByPyUserIdAndClientIdIgnoreCase(targetPyId, cid)
                    .ifPresent(childAccountRepository::delete);
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(ApiResponse.error(403, "Demat account " + cid + " does not belong to your login"));
        }
        var opt = childAccountRepository.findFirstByPyUserIdAndClientIdIgnoreCase(targetPyId, cid);
        com.py.demataccount.entity.PyCopyTradingChildAccountEntity entity = opt.orElseGet(() -> {
            com.py.demataccount.entity.PyCopyTradingChildAccountEntity created = new com.py.demataccount.entity.PyCopyTradingChildAccountEntity();
            created.setPyUserId(targetPyId);
            created.setClientId(cid.toUpperCase());
            if (pyBrokerAccountRepository != null) {
                pyBrokerAccountRepository.findByClientIdIgnoreCase(cid).ifPresent(acc -> {
                    created.setBroker(acc.getBrokerType() != null ? acc.getBrokerType().name() : "ANGELONE");
                    created.setName(acc.getUserName() != null ? acc.getUserName() : cid.toUpperCase());
                });
            }
            if (created.getBroker() == null) created.setBroker("ANGELONE");
            if (created.getName() == null) created.setName(cid.toUpperCase());
            return created;
        });
        if (payload.containsKey("active") || payload.containsKey("isActive")) {
            Object rawActive = payload.containsKey("active") ? payload.get("active") : payload.get("isActive");
            boolean isActive = rawActive instanceof Boolean ? (Boolean) rawActive : Boolean.parseBoolean(String.valueOf(rawActive));
            entity.setActive(isActive);
        }
        if (payload.get("multiplier") instanceof Number n) {
            double m = n.doubleValue();
            if (m > 0.0 && m <= 50.0) {
                entity.setMultiplier(m);
            }
        }
        if (payload.get("copyMode") != null) {
            entity.setCopyMode(payload.get("copyMode").toString().trim());
        }
        childAccountRepository.save(entity);
        return ResponseEntity.ok(ApiResponse.success("Child copy setting saved", entity));
    }

    @Operation(summary = "Set Copy-Trading Master Account", description = "Persist selected Master account (Profitmart, AngelOne, etc.) in py_broker_master_accounts so mobile & web copy replication follow the active Master")
    @PostMapping("/copy-trading/accounts/set-master")
    @org.springframework.transaction.annotation.Transactional
    public ResponseEntity<?> setCopyTradingMasterAccount(@RequestBody(required = false) Map<String, Object> payload,
                                                         @RequestParam(required = false) Long pyId,
                                                         @RequestParam(required = false) String clientId) {
        Long authId = resolveAuthenticatedUserId();
        Long targetPyId = (authId != null && authId > 0) ? authId : pyId;
        String rawCid = clientId != null && !clientId.isBlank()
                ? clientId
                : (payload != null ? String.valueOf(payload.getOrDefault("clientId", "")) : "");
        String targetCid = rawCid.trim().toUpperCase();
        if (targetPyId == null || targetPyId <= 0 || targetCid.isEmpty() || pyBrokerAccountRepository == null) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, "Valid pyId and clientId are required"));
        }
        var ownedAccounts = pyBrokerAccountRepository.findByPyUserIdOrderByIsOwnDesc(targetPyId);
        boolean matched = false;
        for (var acc : ownedAccounts) {
            if (acc.getClientId() == null) continue;
            boolean isTarget = acc.getClientId().trim().toUpperCase().equals(targetCid);
            if (isTarget) matched = true;
            acc.setIsOwn(isTarget);
            pyBrokerAccountRepository.save(acc);
        }
        if (matched && childAccountRepository != null) {
            var oldMasterRows = childAccountRepository.findByPyUserIdOrderByCreatedAtAsc(targetPyId).stream()
                    .filter(c -> c.getClientId() != null && c.getClientId().trim().equalsIgnoreCase(targetCid))
                    .toList();
            if (!oldMasterRows.isEmpty()) {
                childAccountRepository.deleteAll(oldMasterRows);
            }
        }
        return ResponseEntity.ok(ApiResponse.success("Master account updated to " + targetCid, Map.of("masterClientId", targetCid)));
    }

    @Operation(summary = "Delete Child Account", description = "Remove a child account from cross-device persistence")
    @DeleteMapping("/copy-trading/accounts/{clientId}")
    @org.springframework.transaction.annotation.Transactional
    public ResponseEntity<?> deleteCopyTradingChildAccount(@PathVariable String clientId, @RequestParam(required = false) Long pyId) {
        Long targetPyId = pyId != null && pyId > 0 ? pyId : resolveAuthenticatedUserId();
        if (targetPyId == null || targetPyId <= 0) targetPyId = 1L;
        if (childAccountRepository != null && clientId != null) {
            childAccountRepository.deleteByPyUserIdAndClientIdIgnoreCase(targetPyId, clientId.trim());
        }
        return ResponseEntity.ok(ApiResponse.success("Child account removed", clientId));
    }
}
