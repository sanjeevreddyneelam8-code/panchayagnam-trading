package com.py.demataccount.service.impl;

import com.py.brokers.angel.exception.SmartAPIException;
import com.py.common.dto.ApiResponse;
import com.py.brokers.angel.dto.User;
import com.py.common.enums.BrokerType;
import com.py.demataccount.dto.DematAccountAddRequest;
import com.py.demataccount.entity.PyBrokerAccountEntity;
import com.py.ipconfig.entity.PyBrokerIpConfigEntity;
import com.py.demataccount.entity.PyBrokerSecret;
import com.py.demataccount.entity.PyBrokerToken;
import com.py.demataccount.repository.PyBrokerAccountRepository;
import com.py.demataccount.repository.PyTradeGroupMemberRepository;
import com.py.entity.PyTradeGroupMemberEntity;
import com.py.trading.entity.PaperPositionEntity;
import com.py.trading.repository.PaperAccountBalanceRepository;
import com.py.trading.repository.PaperPositionRepository;
import com.py.ipconfig.repository.PyBrokerIpConfigRepository;
import com.py.ipconfig.service.PyBrokerIpConfigService;
import com.py.demataccount.utils.BrokerProfileLoader;
import com.py.demataccount.utils.BrokerTokenSecretManager;
import com.py.entity.PyUser;
import org.apache.commons.lang3.StringUtils;
import org.json.JSONObject;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.io.IOException;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Optional;

@Service
public class BrokerAccountOperationService {

    private static final Logger log = LoggerFactory.getLogger(BrokerAccountOperationService.class);

    @Autowired
    private PyBrokerAccountRepository pyBrokerAccountRepository;

    @Autowired
    private PyBrokerIpConfigRepository pyBrokerIpConfigRepository;

    @Autowired
    private BrokerLoginService brokerLoginService;

    @Autowired
    private BrokerTokenSecretManager tokenSecretManager;

    @Autowired
    private BrokerProfileLoader profileLoader;

    @Autowired
    private PyBrokerIpConfigService accountValidator;

    @Autowired(required = false)
    private PyTradeGroupMemberRepository pyTradeGroupMemberRepository;

    @Autowired(required = false)
    private PaperAccountBalanceRepository paperAccountBalanceRepository;

    @Autowired(required = false)
    private PaperPositionRepository paperPositionRepository;

    @Autowired(required = false)
    private com.py.wallet.service.PyWalletService pyWalletService;

    @Autowired(required = false)
    private com.py.service.PySubscriptionLifecycleService subscriptionLifecycleService;

    // ── ADD ───────────────────────────────────────────────────────────────────
    @Transactional
    public ApiResponse<?> addAccount(DematAccountAddRequest request, PyUser pyUser)
            throws SmartAPIException, IOException {
        log.info("Adding broker account | clientId={}, broker={}",
                request.getClientId(), request.getBrokerType());

        String reqCid = request.getClientId() != null ? request.getClientId().trim() : "";
        if (reqCid.isEmpty() || reqCid.toUpperCase().matches("^PY-\\d+$") || "NONE".equalsIgnoreCase(reqCid)) {
            return ApiResponse.error(400,
                    "Please enter your actual Broker Demat Client ID (e.g. U8610001 for Profit Mart or S559395 for Angel One), not your Panchayagnam ID (" + reqCid + ").");
        }
        request.setClientId(reqCid);

        // Clean up any legacy placeholder PY-* rows belonging to this user so they don't consume slots
        if (pyUser != null && pyUser.getId() != null) {
            for (PyBrokerAccountEntity uAcc : pyBrokerAccountRepository.findByPyUserId(pyUser.getId())) {
                String uCid = uAcc.getClientId() != null ? uAcc.getClientId().trim().toUpperCase() : "";
                if (uCid.matches("^PY-\\d+$") || "NONE".equals(uCid)) {
                    deleteAccount(uAcc.getClientId(), pyUser.getId());
                }
            }
            pyBrokerAccountRepository.flush();
        }

        // ── Duplicate check ───────────────────────────────────────────────────
        Optional<PyBrokerAccountEntity> existing = pyBrokerAccountRepository.findByClientId(request.getClientId())
                .or(() -> pyBrokerAccountRepository.findByClientIdIgnoreCase(request.getClientId().trim()));
        if (existing.isPresent()) {
            PyBrokerAccountEntity existingAcc = existing.get();
            boolean sameOwner = existingAcc.getPyUser() != null
                    && pyUser != null
                    && existingAcc.getPyUser().getId().equals(pyUser.getId());
            if (sameOwner) {
                return ApiResponse.error(409,
                        "Broker account already exists for clientId: " + request.getClientId()
                        + ". Please use UPDATE to modify credentials.");
            }
            boolean hasActiveSession = "SUCCESS".equalsIgnoreCase(existingAcc.getLastLoginStatus())
                    && existingAcc.getToken() != null
                    && StringUtils.isNotBlank(existingAcc.getToken().getAccessToken());
            if (!hasActiveSession) {
                // Previous record never authenticated (DISCONNECTED/FAILED with no token) — free client_id for the new owner
                Long prevOwnerId = existingAcc.getPyUser() != null ? existingAcc.getPyUser().getId() : null;
                log.warn("Releasing unauthenticated stale broker account {} from pyUser={} for pyUser={}",
                        existingAcc.getClientId(), prevOwnerId, pyUser != null ? pyUser.getId() : null);
                deleteAccount(existingAcc.getClientId(), prevOwnerId);
                pyBrokerAccountRepository.flush();
            } else {
                return ApiResponse.error(409,
                        "Demat Client ID " + request.getClientId()
                        + " is already connected to another Panchayagnam account. Please unlink it there first.");
            }
        }

        // ── Trial / Subscription & Wallet Slot Check (5-day Free Trial allows up to 2 Demat accounts without payment) ──
        boolean requiresWalletFee = false;
        if (subscriptionLifecycleService != null) {
            var decision = subscriptionLifecycleService.evaluateDematAdditionPermission(pyUser);
            if (!decision.isAllowed()) {
                return ApiResponse.error(402, decision.getErrorMessage());
            }
            requiresWalletFee = decision.isRequiresWalletSlotFee();
        } else if (pyWalletService != null && !pyWalletService.hasSufficientBalanceForSlot(pyUser)) {
            return ApiResponse.error(402,
                    "Insufficient wallet balance (₹" + String.format("%.2f", pyUser.getWalletBalance())
                            + "). Please add ₹500 to your wallet to connect a Demat account and unlock a Static IP.");
        } else {
            requiresWalletFee = pyWalletService != null && !pyWalletService.isOwnerExempt(pyUser);
        }

        // ── Validate IP availability without consuming broker FCFS counter before login ─
        PyBrokerIpConfigEntity previewIpConfig = null;
        String requestedIp = request.getIp() == null ? "" : request.getIp().trim();
        boolean withoutIp = "NONE".equalsIgnoreCase(requestedIp)
                || "WITHOUT_IP".equalsIgnoreCase(requestedIp)
                || "NO_IP".equalsIgnoreCase(requestedIp);
        if (!withoutIp) {
            ApiResponse<PyBrokerIpConfigEntity> ipValidation = (requestedIp.isEmpty() || "AUTO".equalsIgnoreCase(requestedIp))
                    ? accountValidator.validateIpForAccount("AUTO", request.getBrokerType(), request.getClientId())
                    : accountValidator.validateIpForAccount(requestedIp, request.getBrokerType(), request.getClientId());
            if (!"SUCCESS".equals(ipValidation.getStatus())) {
                return ipValidation;
            }
            previewIpConfig = ipValidation.getData();
            if (previewIpConfig != null) {
                int safePort = previewIpConfig.getPortNo() != null ? previewIpConfig.getPortNo() : 8082;
                request.setIp(previewIpConfig.getIpAddress() + ":" + safePort);
            }
        } else {
            request.setIp(null);
        }

        // ── Login BEFORE any DB write — invalid credentials are caught here ───
        JSONObject loginData = null;
        try {
            loginData = brokerLoginService.login(request);
        } catch (RuntimeException e) {
            log.error("Broker login rejected on addAccount for clientId={}: {}",
                    request.getClientId(), e.getMessage());
            return ApiResponse.error(401,
                    "Broker Authentication Failed for " + request.getBrokerType()
                    + " [" + request.getClientId() + "]: " + e.getMessage());
        }

        // ── Persist new account + commit FCFS broker IP allocation record atomically ─
        PyBrokerIpConfigEntity resolvedIpConfig = previewIpConfig;
        if (!withoutIp) {
            var allocOutcome = accountValidator.allocateOrReuseForConnection(
                    request.getBrokerType(),
                    request.getClientId(),
                    null,
                    requestedIp.isEmpty() ? "AUTO" : requestedIp,
                    false);
            resolvedIpConfig = allocOutcome.ipConfig();
        }
        ApiResponse<?> persisted = persistNewAccount(request, pyUser, loginData, resolvedIpConfig, null);
        if ("SUCCESS".equals(persisted.getStatus()) && requiresWalletFee && pyWalletService != null) {
            pyWalletService.deductSlotFee(
                    pyUser,
                    request.getBrokerType().name(),
                    request.getClientId(),
                    resolvedIpConfig != null ? resolvedIpConfig.getIpAddress() : "DIRECT_NO_IP");
        }
        return persisted;
    }

    // ── UPDATE ────────────────────────────────────────────────────────────────
    public ApiResponse<?> updateAccount(DematAccountAddRequest request)
            throws SmartAPIException, IOException {
        log.info("Updating broker account | clientId={}", request.getClientId());

        Optional<PyBrokerAccountEntity> accountOpt = pyBrokerAccountRepository.findByClientId(request.getClientId())
                .or(() -> pyBrokerAccountRepository.findByClientIdIgnoreCase(request.getClientId().trim()));
        if (accountOpt.isEmpty()) {
            return ApiResponse.error(404,
                    "Broker account not found for clientId: " + request.getClientId());
        }

        PyBrokerAccountEntity account = accountOpt.get();
        // ── IP allocation / reconnection reuse on update ─────────────────────
        if (!request.isActive()) {
            account.setBrokerRegisteredIp(null);
            account.setActive(false);
            accountValidator.deactivateAllocationForConnection(account.getBrokerType(), account.getClientId());
            pyBrokerAccountRepository.save(account);
            return ApiResponse.success("Account deactivated successfully", account);
        } else if (StringUtils.isNotEmpty(request.getIp())) {
            String reqIp = request.getIp().trim();
            if ("WITHOUT_IP".equalsIgnoreCase(reqIp) || "NONE".equalsIgnoreCase(reqIp) || "NO_IP".equalsIgnoreCase(reqIp)) {
                account.setBrokerRegisteredIp(null);
                request.setIp(null);
                accountValidator.releaseAllocationForConnection(request.getBrokerType(), account.getClientId());
            } else if ("AUTO".equalsIgnoreCase(reqIp)) {
                var outcome = accountValidator.allocateOrReuseForConnection(
                        request.getBrokerType(), account.getClientId(), account.getId(),
                        StringUtils.isNotBlank(account.getBrokerRegisteredIp()) ? account.getBrokerRegisteredIp() : "AUTO",
                        false);
                PyBrokerIpConfigEntity allocated = outcome.ipConfig();
                String effectiveIp = (allocated.getVerifiedExitIp() != null && !allocated.getVerifiedExitIp().isBlank())
                        ? allocated.getVerifiedExitIp().trim()
                        : allocated.getIpAddress();
                String resolvedIpPort = effectiveIp + ":" + (allocated.getPortNo() != null ? allocated.getPortNo() : 8082);
                account.setBrokerRegisteredIp(resolvedIpPort);
                request.setIp(resolvedIpPort);
            } else {
                String currentShort = StringUtils.isNotBlank(account.getBrokerRegisteredIp())
                        ? account.getBrokerRegisteredIp().split(":")[0].trim()
                        : "";
                String requestedShort = reqIp.split(":")[0].trim();
                if (!account.getActive() || !requestedShort.equals(currentShort)) {
                    ApiResponse<PyBrokerIpConfigEntity> ipValidation = accountValidator.validateIpForAccount(
                            reqIp, request.getBrokerType(), account.getClientId());
                    if (!"SUCCESS".equals(ipValidation.getStatus())) {
                        return ipValidation;
                    }
                    var outcome = accountValidator.allocateOrReuseForConnection(
                            request.getBrokerType(), account.getClientId(), account.getId(), reqIp, false);
                    PyBrokerIpConfigEntity ipConfig = outcome.ipConfig();
                    String effectiveIp = (ipConfig.getVerifiedExitIp() != null && !ipConfig.getVerifiedExitIp().isBlank())
                            ? ipConfig.getVerifiedExitIp().trim()
                            : ipConfig.getIpAddress();
                    String resolvedIpPort = effectiveIp + ":" + (ipConfig.getPortNo() != null ? ipConfig.getPortNo() : 8082);
                    account.setBrokerRegisteredIp(resolvedIpPort);
                    request.setIp(resolvedIpPort);
                } else {
                    accountValidator.recordReconnectUsage(account, false);
                }
            }
        } else {
            if (StringUtils.isNotBlank(account.getBrokerRegisteredIp())) {
                request.setIp(account.getBrokerRegisteredIp());
            }
            accountValidator.recordReconnectUsage(account, false);
        }
        // ── Login BEFORE any further DB write ─────────────────────────────────
        JSONObject loginData = null;
        try {
            loginData = brokerLoginService.login(request);
        } catch (RuntimeException e) {
            log.error("Broker login failed on update for clientId={}: {}",
                    request.getClientId(), e.getMessage());
            account.setLastLoginStatus("FAILED");
            account.setLastLoginError(e.getMessage());
            account.setLastLoginAttempt(LocalDateTime.now());
            pyBrokerAccountRepository.save(account);
            return ApiResponse.error(401,
                    "Login failed for " + request.getBrokerType()
                    + " [" + request.getClientId() + "]: " + e.getMessage());
        }

        // ── Persist only after login is confirmed valid ────────────────────────
        return persistUpdate(account, request, loginData);
    }

    // ── DEACTIVATE ────────────────────────────────────────────────────────────
    @Transactional
    public ApiResponse<?> deActivateAccount(String clientId) {
        log.info("Deactivating broker account | clientId={}", clientId);

        Optional<PyBrokerAccountEntity> accountOpt = pyBrokerAccountRepository.findByClientId(clientId)
                .or(() -> pyBrokerAccountRepository.findByClientIdIgnoreCase(clientId.trim()));
        if (accountOpt.isEmpty()) {
            return ApiResponse.error(404,
                    "Broker account not found for clientId: " + clientId);
        }

        PyBrokerAccountEntity account = accountOpt.get();
        account.setActive(false);
        account.setBrokerRegisteredIp(null);
        accountValidator.deactivateAllocationForConnection(account.getBrokerType(), account.getClientId());
        pyBrokerAccountRepository.save(account);

        log.info("Broker account deactivated | clientId={}", clientId);
        return ApiResponse.success("Account deactivated successfully", null);
    }

    // ── DELETE / REMOVE ACCOUNT ──────────────────────────────────────────────
    @Transactional
    public ApiResponse<?> deleteAccount(String clientId, Long pyUserId) {
        log.info("Deleting broker account | clientId={}, pyUserId={}", clientId, pyUserId);

        Optional<PyBrokerAccountEntity> accountOpt = pyBrokerAccountRepository.findByClientId(clientId)
                .or(() -> pyBrokerAccountRepository.findByClientIdIgnoreCase(clientId.trim()));
        if (accountOpt.isEmpty()) {
            return ApiResponse.error(404,
                    "Broker account not found for clientId: " + clientId);
        }

        PyBrokerAccountEntity account = accountOpt.get();
        if (pyUserId != null && account.getPyUser() != null && !account.getPyUser().getId().equals(pyUserId)) {
            log.warn("Security rejection: pyUserId={} attempted to delete account {} owned by pyUserId={}",
                    pyUserId, clientId, account.getPyUser().getId());
            return ApiResponse.error(403, "Unauthorized: You do not own this broker account");
        }

        // 1. Clean up trade group memberships if any
        if (pyTradeGroupMemberRepository != null) {
            List<PyTradeGroupMemberEntity> groupMembers = pyTradeGroupMemberRepository.findByBrokerAccount(account);
            if (groupMembers != null && !groupMembers.isEmpty()) {
                pyTradeGroupMemberRepository.deleteAll(groupMembers);
                log.info("Removed {} trade group membership(s) for clientId={}", groupMembers.size(), clientId);
            }
        }

        // 2. Clean up paper positions if any
        if (paperPositionRepository != null) {
            List<PaperPositionEntity> positions = paperPositionRepository.findByDematAccountId(account.getId());
            if (positions != null && !positions.isEmpty()) {
                paperPositionRepository.deleteAll(positions);
                log.info("Removed {} paper position(s) for clientId={}", positions.size(), clientId);
            }
        }

        // 3. Clean up paper balance if any
        if (paperAccountBalanceRepository != null && account.getPyUser() != null) {
            paperAccountBalanceRepository.findByPyUserIdAndDematAccountId(account.getPyUser().getId(), account.getId())
                    .ifPresent(b -> {
                        paperAccountBalanceRepository.delete(b);
                        log.info("Removed paper balance for clientId={}", clientId);
                    });
        }

        // 4. Release persisted broker IP allocation record & delete account entity
        accountValidator.releaseAllocationForConnection(account.getBrokerType(), account.getClientId());
        pyBrokerAccountRepository.delete(account);
        log.info("Broker account successfully deleted | clientId={}", clientId);

        return ApiResponse.success("Broker account deleted successfully", null);
    }

    // ── PERSIST NEW ────────────────────────────────────────────────────────────
    @Transactional
    private ApiResponse<?> persistNewAccount(DematAccountAddRequest request,
            PyUser pyUser, JSONObject loginData, PyBrokerIpConfigEntity ipConfig, String initialLoginError)
            throws SmartAPIException, IOException {
        try {
            PyBrokerAccountEntity account = new PyBrokerAccountEntity();
            if (ipConfig != null) {
                int safePort = ipConfig.getPortNo() != null ? ipConfig.getPortNo() : 8082;
                String effectiveIp = (ipConfig.getVerifiedExitIp() != null && !ipConfig.getVerifiedExitIp().isBlank())
                        ? ipConfig.getVerifiedExitIp().trim()
                        : ipConfig.getIpAddress();
                account.setBrokerRegisteredIp(effectiveIp + ":" + safePort);
            } else {
                account.setBrokerRegisteredIp(null);
            }
            account.setPyUser(pyUser);
            account.setClientId(request.getClientId());
            account.setBrokerType(request.getBrokerType());
            account.setActive(true);

            // Require an official non-empty access token to mark status as SUCCESS / Connected
            boolean hasToken = hasValidAccessToken(loginData, request.getBrokerType());
            if (hasToken) {
                account.setLastLoginStatus("SUCCESS");
                account.setLastLoginError(null);
            } else {
                account.setLastLoginStatus(initialLoginError != null ? "FAILED" : "DISCONNECTED");
                account.setLastLoginError(initialLoginError != null ? initialLoginError : "Credentials saved. Connect account to establish active " + request.getBrokerType() + " session.");
            }
            account.setLastLoginAttempt(LocalDateTime.now());

            PyBrokerSecret secret = tokenSecretManager.createSecret(request);
            secret.setBrokerAccount(account);
            account.setSecret(secret);

            PyBrokerToken token = tokenSecretManager.createToken(loginData, request.getBrokerType());
            token.setBrokerAccount(account);
            account.setToken(token);

            User user = profileLoader.buildUserProfile(
                    request.getBrokerType(), request, loginData, secret);
            account.setUserName(profileLoader.getEffectiveUserName(request, user));
            account.setIsOwn(request.isOwn());

            pyBrokerAccountRepository.save(account);
            if (ipConfig != null) {
                accountValidator.recordReconnectUsage(account, false);
            }

            log.info("New broker account saved | clientId={}, broker={}",
                    request.getClientId(), request.getBrokerType());
            if (hasToken) {
                return ApiResponse.success("Broker account added and authenticated successfully", user);
            } else {
                return ApiResponse.success("Broker account credentials saved. Please click 'Connect' on the dashboard to authenticate with " + request.getBrokerType() + ".", user);
            }

        } catch (Exception e) {
            log.error("Failed to persist broker account | clientId={}: {}",
                    request.getClientId(), e.getMessage(), e);
            throw e;
        }
    }

    // ── PERSIST UPDATE (called only after login succeeds) ─────────────────────
    @Transactional
    private ApiResponse<?> persistUpdate(PyBrokerAccountEntity account,
            DematAccountAddRequest request, JSONObject loginData)
            throws SmartAPIException, IOException {
        try {
            log.info("Persisting update | clientId={}", request.getClientId());

            PyBrokerSecret secret = account.getSecret();
            tokenSecretManager.updateSecret(secret, request);

            PyBrokerToken token = account.getToken();
            tokenSecretManager.updateToken(token, loginData, request.getBrokerType());

            account.setBrokerType(request.getBrokerType());
            account.setClientId(request.getClientId());
            account.setActive(request.isActive());

            // Check if updated credentials or existing session has a valid official token
            boolean hasToken = hasValidAccessToken(loginData, request.getBrokerType())
                    || (account.getToken() != null && StringUtils.isNotEmpty(account.getToken().getAccessToken()));
            if (hasToken) {
                account.setLastLoginStatus("SUCCESS");
                account.setLastLoginError(null);
            } else {
                account.setLastLoginStatus("DISCONNECTED");
                account.setLastLoginError("Credentials updated. Connect account to establish active " + request.getBrokerType() + " session.");
            }
            account.setLastLoginAttempt(LocalDateTime.now());
            account.setIsOwn(request.isOwn());
            // Build user profile for response
            User user = profileLoader.buildUserProfile(request.getBrokerType(), request, loginData, secret);
            // Update username if provided

            if (StringUtils.isNotEmpty(request.getNickName())) {
                account.setUserName(request.getNickName());
            } else {
                account.setUserName(user.userName);
            }
            pyBrokerAccountRepository.save(account);

            log.info("Broker account updated | clientId={}", request.getClientId());
            if (request.getBrokerType().equals(BrokerType.PROFITMART)) {
                return ApiResponse.success("Broker account details updated successfully,Please Connect Account", user);
            }
            return ApiResponse.success("Broker account updated successfully", user);

        } catch (RuntimeException e) {
            log.error("Failed to persist update | clientId={}: {}",
                    request.getClientId(), e.getMessage(), e);
            throw e;
        }
    }

    private boolean hasValidAccessToken(JSONObject loginData, BrokerType brokerType) {
        if (loginData == null) {
            return false;
        }
        return switch (brokerType) {
            case ANGELONE -> loginData.optString("jwtToken", "").trim().length() > 0;
            case MOTILAL -> loginData.optString("AccessToken", "").trim().length() > 0;
            case PROFITMART, SHOONYA, FLATTRADE -> loginData.optString("susertoken",
                    loginData.optString("token",
                            loginData.optString("accessToken",
                                    loginData.optString("access_token", "")))).trim().length() > 0;
            case GROWW -> false;
            default -> loginData.optString("accessToken",
                    loginData.optString("token",
                            loginData.optString("access_token", ""))).trim().length() > 0;
        };
    }
}
