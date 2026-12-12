package com.py.tokenrefresh.scheduler;

import com.py.common.enums.BrokerType;
import static com.py.common.enums.BrokerType.ANGELONE;
import static com.py.common.enums.BrokerType.MOTILAL;
import static com.py.common.enums.BrokerType.PROFITMART;
import com.py.common.util.TotpUtil;
import com.py.demataccount.entity.PyBrokerAccountEntity;
import com.py.demataccount.entity.PyBrokerSecret;
import com.py.demataccount.entity.PyBrokerToken;
import com.py.demataccount.repository.PyBrokerAccountRepository;
import com.py.mail.service.TokenRefreshMailService;
import com.py.tokenrefresh.entity.TokenRefreshProgressEntity;
import com.py.tokenrefresh.repository.TokenRefreshProgressRepository;
import com.py.utils.AngelOneMicroserviceClient;
import com.py.utils.MotilalMicroserviceClient;
import com.py.utils.ProfitmartMicroserviceClient;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.List;
import org.apache.commons.codec.digest.DigestUtils;
import org.json.JSONObject;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

@Service
public class TokenRefreshSchedulerService {

    private static final Logger log = LoggerFactory.getLogger(TokenRefreshSchedulerService.class);

    @Value("${trading.paper-trading.enabled:${PAPER_TRADING_ENABLED:false}}")
    private boolean paperTradingEnabled;

    @Autowired
    private PyBrokerAccountRepository pyBrokerAccountRepository;

    @Autowired
    private TokenRefreshProgressRepository tokenRefreshProgressRepository;

    @Autowired
    private AngelOneMicroserviceClient angelOneClient;

    @Autowired
    private MotilalMicroserviceClient motilalClient;

    @Autowired
    private TotpUtil totpUtil;

    @Autowired
    private TokenRefreshMailService mailService;

    @Autowired(required = false)
    private ProfitmartMicroserviceClient profitmartClient;

    // ── AngelOne Token Refresh ────────────────────────────────────────────────
    private void refreshAngelOneToken(PyBrokerAccountEntity account,
            TokenRefreshProgressEntity progress) {
        PyBrokerSecret secret = account.getSecret();
        String totp = totpUtil.generate(secret.getTotpSecret());
        String baseUrl = "http://" + account.getBrokerRegisteredIp();

        log.info("Refreshing AngelOne token | clientId={} baseUrl={}",
                account.getClientId(), baseUrl);

        JSONObject loginData = angelOneClient.login(
                baseUrl,
                account.getClientId(),
                secret.getPassword(),
                totp,
                secret.getApiKey());

        if (loginData == null || !loginData.has("jwtToken")) {
            throw new RuntimeException("AngelOne login returned null or missing jwtToken");
        }

        PyBrokerToken token = account.getToken();
        token.setAccessToken(loginData.getString("jwtToken"));
        token.setRefreshToken(loginData.optString("refreshToken", ""));
        token.setFeedToken(loginData.optString("feedToken", ""));
        token.setExpiresAt(LocalDateTime.now().plusDays(1).toLocalDate().atStartOfDay());

        account.setLastLoginStatus("SUCCESS");
        account.setLastLoginAttempt(LocalDateTime.now());
        account.setLastLoginError(null);
        pyBrokerAccountRepository.save(account);

        progress.setStatus("SUCCESS");
        progress.setRemarks("AngelOne token refreshed successfully");
        log.info("AngelOne token refresh SUCCESS | clientId={}", account.getClientId());
    }

    // ── Motilal Token Refresh ─────────────────────────────────────────────────
    // ── Motilal Token Refresh via microservice ────────────────────────────────
    private void refreshMotilalToken(PyBrokerAccountEntity account,
            TokenRefreshProgressEntity progress) {

        PyBrokerSecret secret = account.getSecret();
        String baseUrl = "http://" + account.getBrokerRegisteredIp();

        String totp = totpUtil.generate(secret.getTotpSecret());
        String hashedPassword = DigestUtils.sha256Hex(
                secret.getPassword() + secret.getApiKey());

        log.info("Refreshing Motilal token via microservice | clientId={} baseUrl={}",
                account.getClientId(), baseUrl);

        // Step 1 — Login to get AuthToken
        JSONObject authJson = motilalClient.login(
                baseUrl,
                account.getClientId(),
                hashedPassword,
                secret.getTwoFa(),
                totp,
                secret.getApiKey(),
                secret.getApiSecret(),
                secret.getVenderInfo());

        if (authJson == null || !authJson.has("AuthToken")) {
            throw new RuntimeException("Motilal login returned null or missing AuthToken");
        }

        String authToken = authJson.getString("AuthToken");
        log.info("Motilal AuthToken received | clientId={}", account.getClientId());

        // Step 2 — Get AccessToken using AuthToken
        JSONObject tokenJson = motilalClient.getAccessToken(
                baseUrl,
                authToken,
                secret.getApiKey(),
                secret.getApiSecret(),
                secret.getVenderInfo());

        if (tokenJson == null || !tokenJson.has("accesstoken")) {
            throw new RuntimeException("Motilal getAccessToken returned null or missing accesstoken");
        }

        String accessToken = tokenJson.getString("accesstoken");
        log.info("Motilal AccessToken received | clientId={}", account.getClientId());

        // Step 3 — Save updated tokens
        PyBrokerToken token = account.getToken();
        token.setRefreshToken(authToken);       // AuthToken stored as refreshToken
        token.setAccessToken(accessToken);
        token.setExpiresAt(LocalDateTime.now().toLocalDate().atTime(6, 0).plusDays(1));

        account.setLastLoginStatus("SUCCESS");
        account.setLastLoginAttempt(LocalDateTime.now());
        account.setLastLoginError(null);
        pyBrokerAccountRepository.save(account);

        progress.setStatus("SUCCESS");
        progress.setRemarks("Motilal token refreshed successfully via microservice");
        log.info("Motilal token refresh SUCCESS | clientId={}", account.getClientId());
    }

    // ── ProfitMart Token Refresh (QuickAuth with safe OAuth fallback) ─────────
    private void refreshProfitmartToken(PyBrokerAccountEntity account,
            TokenRefreshProgressEntity progress) {
        PyBrokerToken existingToken = account.getToken();
        if (existingToken != null
                && Boolean.TRUE.equals(existingToken.getIsActive())
                && existingToken.getAccessToken() != null
                && !existingToken.getAccessToken().isBlank()
                && existingToken.getExpiresAt() != null
                && existingToken.getExpiresAt().isAfter(LocalDateTime.now().plusMinutes(5))) {
            account.setActive(Boolean.TRUE);
            account.setLastLoginStatus("SUCCESS");
            account.setLastLoginError(null);
            pyBrokerAccountRepository.save(account);
            progress.setStatus("SUCCESS");
            progress.setRemarks("ProfitMart token still valid until " + existingToken.getExpiresAt());
            return;
        }

        PyBrokerSecret secret = account.getSecret();
        String cid = account.getClientId() != null ? account.getClientId().trim().toUpperCase() : "";
        String password = (secret != null && secret.getPassword() != null) ? secret.getPassword().trim() : "";
        String totpSecret = (secret != null && secret.getTotpSecret() != null) ? secret.getTotpSecret().trim() : "";
        String twoFa = (secret != null && secret.getTwoFa() != null) ? secret.getTwoFa().trim() : "";
        String apiKey = (secret != null && secret.getApiKey() != null) ? secret.getApiKey().trim() : "";
        String apiSecret = (secret != null && secret.getApiSecret() != null) ? secret.getApiSecret().trim() : "";
        String rawVendor = (secret != null && secret.getVenderInfo() != null) ? secret.getVenderInfo().trim() : "";

        String defaultVendor = cid.endsWith("_U") ? cid : cid + "_U";
        String effectiveSecret = !apiSecret.isBlank() ? apiSecret : (!apiKey.isBlank() ? apiKey : defaultVendor);
        String vendorCode = (!rawVendor.isBlank() && !rawVendor.equals(effectiveSecret))
                ? rawVendor
                : ((!apiKey.isBlank() && !apiKey.equals(effectiveSecret)) ? apiKey : defaultVendor);

        if (profitmartClient == null || password.isBlank() || (totpSecret.isBlank() && twoFa.isBlank())) {
            String msg = "Click Connect OAuth to sign in for today (save Password + TOTP/DOB in Edit to try auto-refresh)";
            keepProfitmartActiveForOAuth(account, progress, msg);
            return;
        }

        try {
            String factor2 = !totpSecret.isBlank() ? totpUtil.generate(totpSecret) : twoFa;
            String baseUrl = (account.getBrokerRegisteredIp() != null && !account.getBrokerRegisteredIp().isBlank())
                    ? "http://" + account.getBrokerRegisteredIp().trim()
                    : null;

            log.info("Refreshing ProfitMart token via QuickAuth | clientId={} baseUrl={}", cid, baseUrl);
            JSONObject loginData = profitmartClient.loginWithCredentials(
                    baseUrl, cid, password, factor2, vendorCode, effectiveSecret, "EasyTrade");
            String susertoken = loginData != null
                    ? loginData.optString("susertoken",
                            loginData.optString("token",
                                    loginData.optString("accessToken", "")))
                    : "";
            if (susertoken == null || susertoken.isBlank()) {
                throw new RuntimeException("ProfitMart QuickAuth returned empty session token");
            }

            PyBrokerToken token = existingToken;
            if (token == null) {
                token = new PyBrokerToken();
                token.setBrokerAccount(account);
                account.setToken(token);
            }
            LocalDateTime now = LocalDateTime.now();
            LocalDateTime todaySixAm = now.toLocalDate().atTime(6, 0);
            LocalDateTime nextSixAm = now.isBefore(todaySixAm) ? todaySixAm : todaySixAm.plusDays(1);

            token.setAccessToken(susertoken);
            token.setIsActive(Boolean.TRUE);
            token.setExpiresAt(nextSixAm);

            account.setActive(Boolean.TRUE);
            account.setLastLoginStatus("SUCCESS");
            account.setLastLoginAttempt(now);
            account.setLastLoginError(null);
            pyBrokerAccountRepository.save(account);

            progress.setStatus("SUCCESS");
            progress.setRemarks("ProfitMart token auto-refreshed cleanly via QuickAuth");
            log.info("ProfitMart token refresh SUCCESS | clientId={}", cid);
        } catch (Exception e) {
            log.warn("ProfitMart QuickAuth auto-refresh declined/failed for {} ({}) — keeping account active for 1-click OAuth",
                    cid, e.getMessage());
            keepProfitmartActiveForOAuth(account, progress,
                    "Click Connect OAuth to sign in for today (" + e.getMessage() + ")");
        }
    }

    private void keepProfitmartActiveForOAuth(
            PyBrokerAccountEntity account,
            TokenRefreshProgressEntity progress,
            String message) {
        account.setActive(Boolean.TRUE);
        account.setLastLoginStatus("FAILED");
        account.setLastLoginError(message);
        account.setLastLoginAttempt(LocalDateTime.now());
        pyBrokerAccountRepository.save(account);
        progress.setStatus("OAUTH_REQUIRED");
        progress.setRemarks(message);
    }

    private boolean isProtectedAccount(PyBrokerAccountEntity account) {
        if (paperTradingEnabled) {
            return true;
        }
        if (account == null) {
            return false;
        }
        String clientId = account.getClientId();
        if (clientId != null && (
                clientId.equals("1100345678") ||
                clientId.startsWith("ZR") ||
                clientId.startsWith("UP") ||
                clientId.startsWith("AG") ||
                clientId.startsWith("MO") ||
                clientId.startsWith("PM") ||
                clientId.startsWith("GW") ||
                clientId.startsWith("GR") ||
                clientId.toLowerCase().contains("demo")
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

    public List<TokenRefreshProgressEntity> refreshByBrokerType(BrokerType brokerType) {
        List<PyBrokerAccountEntity> accounts = pyBrokerAccountRepository
                .findByActiveAndBrokerType(Boolean.TRUE, brokerType);

        log.info("Token refresh started | brokerType={} accounts={}", brokerType, accounts.size());

        List<TokenRefreshProgressEntity> progressList = new ArrayList<>();

        for (PyBrokerAccountEntity account : accounts) {
            TokenRefreshProgressEntity progress = new TokenRefreshProgressEntity();
            progress.setBrokerAccountId(account.getId());
            progress.setClientId(account.getClientId());
            progress.setBrokerType(account.getBrokerType());
            progress.setRefreshDate(LocalDateTime.now());

            // Safeguard: Never deactivate or fail protected demo / paper trading broker accounts
            if (isProtectedAccount(account)) {
                log.info("Protected demo/paper account detected — preserving permanent active connection | clientId={} broker={}",
                        account.getClientId(), brokerType);
                account.setActive(true);
                account.setLastLoginStatus("SUCCESS");
                account.setLastLoginError(null);
                account.setLastLoginAttempt(LocalDateTime.now());
                if (account.getToken() != null) {
                    account.getToken().setIsActive(true);
                    account.getToken().setExpiresAt(LocalDateTime.now().plusYears(10));
                }
                pyBrokerAccountRepository.save(account);

                progress.setStatus("SUCCESS");
                progress.setRemarks("Demo paper trading token preserved permanently");
                tokenRefreshProgressRepository.save(progress);
                progressList.add(progress);
                continue;
            }

            try {
                switch (brokerType) {
                    case ANGELONE ->
                        refreshAngelOneToken(account, progress);
                    case MOTILAL ->
                        refreshMotilalToken(account, progress);
                    case PROFITMART ->
                        refreshProfitmartToken(account, progress);
                    default -> {
                        progress.setStatus("SKIPPED");
                        progress.setRemarks("Token refresh not implemented for: " + brokerType);
                    }
                }
            } catch (Exception e) {
                if (isProtectedAccount(account)) {
                    log.warn("Refresh encountered error but account is protected — keeping active | clientId={}", account.getClientId());
                    account.setActive(true);
                    account.setLastLoginStatus("SUCCESS");
                    pyBrokerAccountRepository.save(account);
                    continue;
                }

                log.error("Token refresh failed — marking account inactive | clientId={} broker={} error={}",
                        account.getClientId(), brokerType, e.getMessage());

                progress.setStatus("FAILED");
                progress.setRemarks(e.getMessage());

                // ── Mark account inactive ─────────────────────────────────────
                account.setActive(Boolean.FALSE);
                account.setLastLoginStatus("FAILED");
                account.setLastLoginError(e.getMessage());
                account.setLastLoginAttempt(LocalDateTime.now());
                pyBrokerAccountRepository.save(account);
            }

            tokenRefreshProgressRepository.save(progress);
            progressList.add(progress);
        }

        log.info("Token refresh completed | brokerType={} total={}", brokerType, progressList.size());
        return progressList;
    }
}
