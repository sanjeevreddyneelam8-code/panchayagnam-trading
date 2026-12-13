package com.py.tokensValidation;

import com.py.common.enums.BrokerType;
import com.py.common.util.TotpUtil;
import com.py.demataccount.entity.PyBrokerAccountEntity;
import com.py.demataccount.entity.PyBrokerSecret;
import com.py.demataccount.entity.PyBrokerToken;
import com.py.demataccount.repository.PyBrokerAccountRepository;
import com.py.demataccount.repository.PyBrokerTokenRepository;
import com.py.tokenrefresh.service.TokenRefreshService;
import com.py.utils.AngelOneMicroserviceClient;
import com.py.utils.DhanMicroserviceClient;
import com.py.utils.MotilalMicroserviceClient;
import com.py.ipconfig.repository.PyBrokerIpConfigRepository;
import org.apache.commons.codec.digest.DigestUtils;
import org.json.JSONObject;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDate;
import java.time.LocalDateTime;

import static com.py.common.util.PyCommonUtil.getBaseUrl;

@Service
public class PyTokenValidationService {

    private static final Logger log = LoggerFactory
            .getLogger(PyTokenValidationService.class);

    @Autowired(required = false)
    private com.py.trading.service.PaperTradingService paperTradingService;

    @Value("${trading.paper-trading.enabled:${PAPER_TRADING_ENABLED:false}}")
    private boolean paperTradingEnabled;

    @Autowired
    private PyBrokerAccountRepository pyBrokerAccountRepository;

    @Autowired
    private PyBrokerTokenRepository pyBrokerTokenRepository;

    @Autowired
    private PyBrokerIpConfigRepository pyBrokerIpConfigRepository;

    @Autowired
    private TokenRefreshService angelOneTokenRefreshService;

    @Autowired
    private TotpUtil totpUtil;

    @Autowired
    private AngelOneMicroserviceClient angelOneClient;

    @Autowired
    private com.py.utils.ProfitmartMicroserviceClient profitmartClient;

    @Autowired
    private MotilalMicroserviceClient motilalClient;

    @Autowired
    private DhanMicroserviceClient dhanClient;

    private final java.util.Map<Long, Long> loginCooldownUntilMs = new java.util.concurrent.ConcurrentHashMap<>();

    public boolean isInLoginCooldown(Long accountId) {
        if (accountId == null) return false;
        Long until = loginCooldownUntilMs.get(accountId);
        return until != null && System.currentTimeMillis() < until;
    }

    private void applyLoginCooldown(Long accountId, String reason) {
        if (accountId == null) return;
        String lower = reason != null ? reason.toLowerCase() : "";
        long cooldownMs;
        if (lower.contains("mpin attempts exceeded") || lower.contains("exceeded limit")
                || lower.contains("try again after") || lower.contains("reset your mpin")
                || lower.contains("blocked for trading") || lower.contains("ab1006")) {
            cooldownMs = 720_000L; // 12 minutes so broker MPIN lock timer cleanly expires
        } else if (lower.contains("exceeding access rate") || lower.contains("rate limit")
                || lower.contains("access denied") || lower.contains("ag429") || lower.contains("429")) {
            cooldownMs = 180_000L; // 3 minutes for WAF rate limits
        } else {
            cooldownMs = 60_000L; // 60 seconds for other auth errors
        }
        loginCooldownUntilMs.put(accountId, System.currentTimeMillis() + cooldownMs);
    }

    public void clearLoginCooldown(Long accountId) {
        if (accountId != null) {
            loginCooldownUntilMs.remove(accountId);
        }
    }

    public boolean isProtectedAccount(PyBrokerAccountEntity account) {
        boolean isPaper = paperTradingService != null
                ? paperTradingService.isPaperTradingEnabled()
                : paperTradingEnabled;
        if (isPaper) {
            return true;
        }
        if (account == null) {
            return false;
        }
        String clientId = account.getClientId();
        if (clientId != null && (
                clientId.equals("1100345678") ||
                clientId.equals("AG_LIVE") ||
                clientId.toLowerCase().contains("demo") ||
                clientId.toLowerCase().contains("mock")
        )) {
            return true;
        }
        PyBrokerToken token = account.getToken();
        if (token != null && token.getAccessToken() != null) {
            String acc = token.getAccessToken();
            if (acc.contains("demo") || acc.startsWith("PAPER-")) {
                return true;
            }
        }
        return false;
    }

    // ── MAIN METHOD ───────────────────────────────────────────────────────────
    public String getValidAccessToken(Long brokerAccountId) {
        try {
            PyBrokerAccountEntity account = pyBrokerAccountRepository
                    .findById(brokerAccountId)
                    .orElseThrow(() -> new RuntimeException(
                    "Broker account not found: " + brokerAccountId));

            if (isProtectedAccount(account)) {
                if (account.getToken() != null && account.getToken().getAccessToken() != null && !account.getToken().getAccessToken().isBlank()) {
                    return account.getToken().getAccessToken();
                }
                return "PAPER-TOKEN-" + account.getBrokerType() + "-" + account.getClientId();
            }

            if (isTokenValid(account)) {
                log.info("Token valid for clientId={}", account.getClientId());
                return account.getToken().getAccessToken();
            }

            log.warn("Token expired for clientId={} broker={} — refreshing...",
                    account.getClientId(), account.getBrokerType());

            if (isInLoginCooldown(account.getId())) {
                log.info("Skipping auto-refresh for clientId={} — in rate-limit/retry cooldown", account.getClientId());
                return null;
            }

            return refreshTokenInNewTransaction(account);

        } catch (Exception e) {
            log.error("Token validation failed for brokerAccountId={}: {}",
                    brokerAccountId, e.getMessage());
            return null;
        }
    }

    // ── CHECK TOKEN VALIDITY ──────────────────────────────────────────────────
    public boolean isTokenValid(PyBrokerAccountEntity account) {
        if (isProtectedAccount(account)) {
            return true;
        }

        PyBrokerToken token = account.getToken();

        if (token == null) {
            log.warn("No token found for clientId={}", account.getClientId());
            return false;
        }

        if (token.getAccessToken() == null || token.getAccessToken().isBlank()) {
            log.warn("Access token is null for clientId={}", account.getClientId());
            return false;
        }

        LocalDateTime now = LocalDateTime.now();

        // ── BROKER SESSION EXPIRY RULES ───────────────────────────────────────
        // Angel One SmartAPI and Motilal sessions expire daily at 06:00 AM IST.
        if (account.getBrokerType() == BrokerType.ANGELONE || account.getBrokerType() == BrokerType.MOTILAL) {
            LocalDateTime todaySixAm = LocalDate.now().atTime(6, 0);
            LocalDateTime lastUpdated = token.getUpdatedAt() != null ? token.getUpdatedAt() : token.getCreatedAt();

            // If current time is past 06:00 AM today and token was issued/updated before 06:00 AM, it is expired!
            if (now.isAfter(todaySixAm) && lastUpdated != null && lastUpdated.isBefore(todaySixAm)) {
                log.warn("{} session expired (issued before today's 06:00 AM IST at {}) for clientId={}",
                        account.getBrokerType(), lastUpdated, account.getClientId());
                return false;
            }
        }

        if ("FAILED".equalsIgnoreCase(account.getLastLoginStatus())
                || "DISCONNECTED".equalsIgnoreCase(account.getLastLoginStatus())) {
            log.warn("Account {} has status {} — treating session as requiring refresh",
                    account.getClientId(), account.getLastLoginStatus());
            return false;
        }

        if (token.getExpiresAt() == null
                || token.getExpiresAt().isBefore(now)) {
            log.warn("Token expired at {} for clientId={}",
                    token.getExpiresAt(), account.getClientId());
            return false;
        }

        return true;
    }

    // ── REFRESH IN NEW TRANSACTION ────────────────────────────────────────────
    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public String refreshTokenInNewTransaction(PyBrokerAccountEntity account) {
        if (account == null || account.getBrokerType() == null) {
            return null;
        }
        if (isInLoginCooldown(account.getId())) {
            log.info("Skipping refreshTokenInNewTransaction for clientId={} — in active broker cooldown", account.getClientId());
            return null;
        }
        return switch (account.getBrokerType()) {
            case ANGELONE ->
                refreshAngelOneToken(account);
            case MOTILAL ->
                refreshMotilalToken(account);
            case DHAN ->
                refreshDhanToken(account);
            case PROFITMART, SHOONYA ->
                refreshNorenToken(account);
            default -> {
                log.error("Unsupported broker type: {} for clientId={}",
                        account.getBrokerType(), account.getClientId());
                yield null;
            }
        };
    }

    // ── ANGEL ONE REFRESH ─────────────────────────────────────────────────────
    private String refreshAngelOneToken(PyBrokerAccountEntity account) {
        try {
            log.info("Refreshing AngelOne token via microservice for clientId={}",
                    account.getClientId());

            PyBrokerSecret secret = account.getSecret();
            if (secret == null) {
                String msg = "AngelOne credentials missing for " + account.getClientId()
                        + " — please update API Key, MPIN and TOTP Key in Parent Children Trading";
                log.warn(msg);
                recordAccountLoginFailure(account, msg);
                return null;
            }
            java.util.List<String> missing = new java.util.ArrayList<>();
            if (secret.getApiKey() == null || secret.getApiKey().isBlank()) missing.add("API Key");
            if (secret.getPassword() == null || secret.getPassword().isBlank()) missing.add("MPIN");
            if (secret.getTotpSecret() == null || secret.getTotpSecret().isBlank()) missing.add("TOTP Key");
            if (!missing.isEmpty()) {
                String msg = "Cannot auto-refresh AngelOne session for " + account.getClientId()
                        + " — missing " + String.join(", ", missing) + ". Please update credentials in Parent Children Trading.";
                log.warn(msg);
                recordAccountLoginFailure(account, msg);
                return null;
            }

            String totp = totpUtil.generate(secret.getTotpSecret().trim());
            String baseUrl = getBaseUrl(account);

            JSONObject loginData = angelOneClient.login(
                    baseUrl,
                    account.getClientId().trim(),
                    secret.getPassword().trim(),
                    totp,
                    secret.getApiKey().trim());

            if (loginData == null) {
                throw new RuntimeException("Null response from AngelOne login");
            }

            String jwtToken = loginData.optString("jwtToken", loginData.optString("accessToken", ""));
            if (jwtToken == null || jwtToken.isBlank()) {
                throw new RuntimeException("AngelOne returned an empty session token");
            }

            PyBrokerToken token = account.getToken();
            if (token == null) {
                token = new PyBrokerToken();
                token.setBrokerAccount(account);
            }
            token.setAccessToken(jwtToken);
            token.setRefreshToken(loginData.optString("refreshToken", ""));
            token.setFeedToken(loginData.optString("feedToken", ""));
            token.setExpiresAt(getTokenExpiry(BrokerType.ANGELONE));
            PyBrokerToken saved = pyBrokerTokenRepository.save(token);

            account.setActive(true);
            account.setLastLoginStatus("SUCCESS");
            account.setLastLoginError(null);
            account.setLastLoginAttempt(LocalDateTime.now());
            pyBrokerAccountRepository.save(account);
            if (account.getId() != null) loginCooldownUntilMs.remove(account.getId());

            log.info("AngelOne token refreshed successfully for clientId={}",
                    account.getClientId());
            return saved.getAccessToken();

        } catch (Exception e) {
            log.error("AngelOne token refresh failed for clientId={}. Reason: {}",
                    account.getClientId(), e.getMessage());
            applyLoginCooldown(account.getId(), e.getMessage());
            recordAccountLoginFailure(account, "AngelOne token refresh failed: " + e.getMessage());
            return null;
        }
    }

    // ── MOTILAL REFRESH ───────────────────────────────────────────────────────
    private String refreshMotilalToken(PyBrokerAccountEntity account) {
        try {
            log.info("Refreshing Motilal token via microservice for clientId={}",
                    account.getClientId());

            PyBrokerSecret secret = account.getSecret();
            if (secret == null || secret.getTotpSecret() == null || secret.getTotpSecret().isBlank()
                    || secret.getPassword() == null || secret.getPassword().isBlank()
                    || secret.getApiKey() == null || secret.getApiKey().isBlank()) {
                String msg = "Cannot auto-refresh Motilal session for " + account.getClientId()
                        + " — missing API Key, password/MPIN, or TOTP Key.";
                recordAccountLoginFailure(account, msg);
                return null;
            }
            String totp = totpUtil.generate(secret.getTotpSecret().trim());
            String hashedPassword = DigestUtils.sha256Hex(
                    secret.getPassword().trim() + secret.getApiKey().trim());
            String baseUrl = getBaseUrl(account);

            log.info("Motilal re-login initiated for clientId={}",
                    account.getClientId());

            // ── Step 1: Login → get AuthToken ─────────────────────────────
            JSONObject loginResponse = motilalClient.login(
                    baseUrl,
                    account.getClientId().trim(),
                    hashedPassword,
                    secret.getTwoFa(),
                    totp,
                    secret.getApiKey().trim(),
                    secret.getApiSecret(),
                    secret.getVenderInfo());

            String authToken = loginResponse.getString("AuthToken");

            // ── Step 2: Exchange AuthToken → AccessToken ──────────────────
            JSONObject accessTokenResponse = motilalClient.getAccessToken(
                    baseUrl,
                    account.getClientId().trim(),
                    authToken,
                    secret.getApiKey().trim(),
                    secret.getApiSecret(),
                    secret.getVenderInfo());

            String accessToken = accessTokenResponse.getString("accesstoken");

            // ── Step 3: Persist new tokens ────────────────────────────────
            PyBrokerToken token = account.getToken();
            if (token == null) {
                token = new PyBrokerToken();
                token.setBrokerAccount(account);
            }
            token.setRefreshToken(authToken);
            token.setAccessToken(accessToken);
            token.setExpiresAt(getMotilalTokenExpiry());
            PyBrokerToken saved = pyBrokerTokenRepository.save(token);

            account.setActive(true);
            account.setLastLoginStatus("SUCCESS");
            account.setLastLoginError(null);
            account.setLastLoginAttempt(LocalDateTime.now());
            pyBrokerAccountRepository.save(account);

            log.info("Motilal token refreshed successfully for clientId={}",
                    account.getClientId());
            return saved.getAccessToken();

        } catch (Exception e) {
            log.error("Motilal token refresh failed for clientId={}. Reason: {}",
                    account.getClientId(), e.getMessage());
            applyLoginCooldown(account.getId(), e.getMessage());
            recordAccountLoginFailure(account, "Motilal token refresh failed: " + e.getMessage());
            return null;
        }
    }

    // ── DHAN REFRESH ──────────────────────────────────────────────────────────
    private String refreshDhanToken(PyBrokerAccountEntity account) {
        try {
            log.info("Refreshing Dhan token via microservice for clientId={}",
                    account.getClientId());

            PyBrokerSecret secret = account.getSecret();
            if (secret == null || secret.getTotpSecret() == null || secret.getTotpSecret().isBlank()
                    || secret.getPassword() == null || secret.getPassword().isBlank()) {
                String msg = "Cannot auto-refresh Dhan session for " + account.getClientId()
                        + " — missing PIN or TOTP Key.";
                recordAccountLoginFailure(account, msg);
                return null;
            }
            String totp = totpUtil.generate(secret.getTotpSecret().trim());
            String baseUrl = getBaseUrl(account);

            JSONObject loginResponse = dhanClient.login(
                    baseUrl,
                    account.getClientId().trim(),
                    secret.getPassword().trim(),
                    totp);

            String accessToken = loginResponse.getString("accessToken");

            PyBrokerToken token = account.getToken();
            if (token == null) {
                token = new PyBrokerToken();
                token.setBrokerAccount(account);
            }
            token.setAccessToken(accessToken);
            token.setExpiresAt(getTokenExpiry(BrokerType.DHAN));
            PyBrokerToken saved = pyBrokerTokenRepository.save(token);

            account.setActive(true);
            account.setLastLoginStatus("SUCCESS");
            account.setLastLoginError(null);
            account.setLastLoginAttempt(LocalDateTime.now());
            pyBrokerAccountRepository.save(account);

            log.info("Dhan token refreshed successfully for clientId={}",
                    account.getClientId());
            return saved.getAccessToken();

        } catch (Exception e) {
            log.error("Dhan token refresh failed for clientId={}. Reason: {}",
                    account.getClientId(), e.getMessage());
            recordAccountLoginFailure(account, "Dhan token refresh failed: " + e.getMessage());
            return null;
        }
    }

    // ── NOREN OMS (PROFITMART / SHOONYA) REFRESH ─────────────────────────────
    private String refreshNorenToken(PyBrokerAccountEntity account) {
        try {
            log.info("Refreshing {} token for clientId={}", account.getBrokerType(), account.getClientId());
            PyBrokerSecret secret = account.getSecret();
            if (secret == null) {
                recordAwaitingOAuth(account, account.getBrokerType() + " credentials missing — click Link icon to connect.");
                return null;
            }
            if (secret.getPassword() == null || secret.getPassword().isBlank()) {
                if (account.getBrokerType() == BrokerType.PROFITMART) {
                    recordAwaitingOAuth(account, "Click Link icon to sign in via ProfitMax OAuth");
                } else {
                    recordAccountLoginFailure(account, account.getBrokerType() + " password missing — please reconnect.");
                }
                return null;
            }
            String factor2 = "";
            if (secret.getTotpSecret() != null && !secret.getTotpSecret().isBlank()) {
                try {
                    factor2 = totpUtil.generate(secret.getTotpSecret().trim());
                } catch (Exception ignored) {
                    factor2 = secret.getTotpSecret().trim();
                }
            } else if (secret.getTwoFa() != null && !secret.getTwoFa().isBlank()) {
                factor2 = normalizeNorenDob(secret.getTwoFa());
            }
            if (factor2.isBlank()) {
                if (account.getBrokerType() == BrokerType.PROFITMART) {
                    recordAwaitingOAuth(account, "Click Link icon to sign in via ProfitMax OAuth");
                } else {
                    recordAccountLoginFailure(account, account.getBrokerType() + " TOTP/2FA missing — please click Connect.");
                }
                return null;
            }
            String cid = account.getClientId() != null ? account.getClientId().trim().toUpperCase() : "";
            String defaultVendor = cid.endsWith("_U") ? cid : cid + "_U";
            String rawKey = secret.getApiKey() != null ? secret.getApiKey().trim() : "";
            String rawSec = secret.getApiSecret() != null ? secret.getApiSecret().trim() : "";
            String rawVendor = secret.getVenderInfo() != null ? secret.getVenderInfo().trim() : "";
            String apiSecret = !rawSec.isBlank() ? rawSec : (!rawKey.isBlank() ? rawKey : defaultVendor);
            String vendorCode = (!rawVendor.isBlank() && !rawVendor.equals(apiSecret))
                    ? rawVendor
                    : ((!rawKey.isBlank() && !rawKey.equals(apiSecret)) ? rawKey : defaultVendor);

            JSONObject loginResp = profitmartClient.loginWithCredentials(
                    account.getBrokerType(),
                    account.getClientId(),
                    secret.getPassword().trim(),
                    factor2,
                    vendorCode,
                    apiSecret,
                    "EasyTrade");

            String accessToken = loginResp.optString("susertoken",
                    loginResp.optString("accessToken", loginResp.optString("access_token", "")));
            if (accessToken.isBlank()) {
                recordAccountLoginFailure(account, account.getBrokerType() + " token refresh returned empty token.");
                return null;
            }

            PyBrokerToken token = pyBrokerTokenRepository.findByBrokerAccount(account)
                    .orElse(new PyBrokerToken());
            token.setBrokerAccount(account);
            token.setAccessToken(accessToken);
            token.setExpiresAt(getTokenExpiry(account.getBrokerType()));
            token.setIsActive(true);
            PyBrokerToken saved = pyBrokerTokenRepository.save(token);

            account.setActive(true);
            account.setLastLoginStatus("SUCCESS");
            account.setLastLoginError(null);
            account.setLastLoginAttempt(LocalDateTime.now());
            pyBrokerAccountRepository.save(account);

            return saved.getAccessToken();
        } catch (Exception e) {
            String msg = e.getMessage() != null ? e.getMessage() : "";
            String lower = msg.toLowerCase();
            if (account.getBrokerType() == BrokerType.PROFITMART
                    && (lower.contains("vendor") || lower.contains("oauth") || lower.contains("appkey"))) {
                log.warn("PROFITMART QuickAuth deferred for clientId={} ({}) — keeping active for Connect OAuth",
                        account.getClientId(), msg);
                recordAwaitingOAuth(account, "Click Link icon to sign in via ProfitMax OAuth");
                return null;
            }
            log.error("{} token refresh failed for clientId={}: {}",
                    account.getBrokerType(), account.getClientId(), e.getMessage());
            recordAccountLoginFailure(account, account.getBrokerType() + " token refresh failed: " + e.getMessage());
            return null;
        }
    }

    public static String normalizeNorenDob(String rawTwoFa) {
        if (rawTwoFa == null) return "";
        String t = rawTwoFa.trim();
        if (t.matches("^\\d{4}[-/]\\d{2}[-/]\\d{2}$")) {
            String digits = t.replaceAll("[^0-9]", "");
            return digits.substring(6, 8) + digits.substring(4, 6) + digits.substring(0, 4);
        }
        String digits = t.replaceAll("[^0-9A-Za-z]", "");
        return !digits.isEmpty() ? digits : t;
    }

    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public void recordAwaitingOAuth(PyBrokerAccountEntity account, String reason) {
        try {
            PyBrokerAccountEntity dbAccount = pyBrokerAccountRepository
                    .findById(account.getId())
                    .orElse(null);
            if (dbAccount == null) {
                return;
            }
            dbAccount.setLastLoginStatus("DISCONNECTED");
            dbAccount.setLastLoginError(reason);
            dbAccount.setLastLoginAttempt(LocalDateTime.now());
            pyBrokerAccountRepository.save(dbAccount);
        } catch (Exception ex) {
            log.error("Failed to record DISCONNECTED OAuth state for clientId={}: {}",
                    account.getClientId(), ex.getMessage());
        }
    }

    // ── MARK ACCOUNT INACTIVE ─────────────────────────────────────────────────
    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public void markAccountInactive(PyBrokerAccountEntity account, String reason) {
        if (isProtectedAccount(account)) {
            log.info("Protected demo/paper account detected — suppressing deactivation for clientId={}",
                    account != null ? account.getClientId() : "unknown");
            return;
        }
        try {
            PyBrokerAccountEntity dbAccount = pyBrokerAccountRepository
                    .findById(account.getId())
                    .orElse(null);

            if (dbAccount == null) {
                log.error("Cannot mark inactive — account not found: {}", account.getId());
                return;
            }

            dbAccount.setActive(false);
            dbAccount.setLastLoginStatus("FAILED");
            dbAccount.setLastLoginError(reason);
            dbAccount.setLastLoginAttempt(LocalDateTime.now());
            pyBrokerAccountRepository.save(dbAccount);

            log.error("Account DEACTIVATED — clientId={} broker={} reason={}",
                    account.getClientId(), account.getBrokerType(), reason);

        } catch (Exception ex) {
            log.error("Failed to mark account inactive for clientId={}: {}",
                    account.getClientId(), ex.getMessage());
        }
    }

    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public void recordAccountLoginFailure(PyBrokerAccountEntity account, String reason) {
        try {
            PyBrokerAccountEntity dbAccount = pyBrokerAccountRepository
                    .findById(account.getId())
                    .orElse(null);

            if (dbAccount == null) {
                return;
            }

            dbAccount.setLastLoginStatus("FAILED");
            dbAccount.setLastLoginError(reason);
            dbAccount.setLastLoginAttempt(LocalDateTime.now());
            pyBrokerAccountRepository.save(dbAccount);

            log.warn("Account login status recorded FAILED for clientId={} broker={} reason={}",
                    account.getClientId(), account.getBrokerType(), reason);

        } catch (Exception ex) {
            log.error("Failed to record login failure for clientId={}: {}",
                    account.getClientId(), ex.getMessage());
        }
    }

    // ── TOKEN EXPIRY HELPERS ──────────────────────────────────────────────────
    private LocalDateTime getMotilalTokenExpiry() {
        LocalDateTime now = LocalDateTime.now();
        LocalDateTime todaySixAm = LocalDate.now().atTime(6, 0);
        return now.isBefore(todaySixAm) ? todaySixAm : todaySixAm.plusDays(1);
    }

    private LocalDateTime getTokenExpiry(BrokerType brokerType) {
        LocalDateTime now = LocalDateTime.now();
        LocalDateTime todaySixAm = LocalDate.now().atTime(6, 0);
        LocalDateTime nextSixAm = now.isBefore(todaySixAm) ? todaySixAm : todaySixAm.plusDays(1);

        return switch (brokerType) {
            case ANGELONE ->
                nextSixAm;
            case MOTILAL ->
                nextSixAm;
            case DHAN ->
                now.plusHours(24);
            default ->
                nextSixAm;
        };
    }
}
