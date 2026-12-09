package com.py.demataccount.utils;

import com.py.common.enums.BrokerType;
import com.py.demataccount.dto.DematAccountAddRequest;
import com.py.demataccount.entity.PyBrokerSecret;
import com.py.demataccount.entity.PyBrokerToken;
import org.json.JSONObject;
import org.springframework.stereotype.Component;

import java.time.LocalDate;
import java.time.LocalDateTime;

/**
 * Utility class for managing broker tokens and secrets.
 * Handles token initialization and secret management across different broker types.
 */
@Component
public class BrokerTokenSecretManager {

    private String trimOrNull(String value) {
        return (value == null || value.isBlank()) ? null : value.trim();
    }

    private String resolveMpinOrPassword(DematAccountAddRequest request) {
        if (request.getMpin() != null && !request.getMpin().isBlank()) {
            return request.getMpin().trim();
        }
        return trimOrNull(request.getPin());
    }

    private String resolveTwoFa(DematAccountAddRequest request) {
        String tf = trimOrNull(request.getTwoFa());
        return tf != null ? tf : trimOrNull(request.getDob());
    }

    private String resolveVendorInfo(DematAccountAddRequest request) {
        String vi = trimOrNull(request.getVendorInfo());
        if (vi != null) return vi;
        return request.getBrokerType() == BrokerType.MOTILAL ? trimOrNull(request.getClientId()) : null;
    }

    /**
     * Creates and initializes a broker secret from request.
     *
     * @param request the account add request
     * @return initialized PyBrokerSecret
     */
    public PyBrokerSecret createSecret(DematAccountAddRequest request) {
        PyBrokerSecret secret = new PyBrokerSecret();
        String apiKey = trimOrNull(request.getApiKey());
        String apiSecret = trimOrNull(request.getApiSecretKey());
        if (request.getBrokerType() == BrokerType.PROFITMART) {
            if (apiKey == null) apiKey = apiSecret;
            if (apiSecret == null) apiSecret = apiKey;
        }
        secret.setApiKey(apiKey);
        secret.setApiSecret(apiSecret);
        secret.setTotpSecret(trimOrNull(request.getTotpReferenceKey()));
        secret.setPassword(resolveMpinOrPassword(request));
        secret.setVenderInfo(resolveVendorInfo(request));
        secret.setTwoFa(resolveTwoFa(request));
        secret.setMobileNo(trimOrNull(request.getMobileNumber()));
        String redir = trimOrNull(request.getRedirectUri());
        if (redir == null && request.getBrokerType() == BrokerType.PROFITMART) {
            redir = "https://api.panchayagnam.com/api/v1/oauth/callback/PROFITMART";
        }
        secret.setRedirectUrl(redir);
        return secret;
    }

    /**
     * Updates an existing broker secret.
     *
     * @param secret the secret to update
     * @param request the new data from request
     */
    private String trimUnmaskedOrNull(String value) {
        String trimmed = trimOrNull(value);
        return (trimmed == null || trimmed.startsWith("****")) ? null : trimmed;
    }

    public void updateSecret(PyBrokerSecret secret, DematAccountAddRequest request) {
        String apiKey = trimUnmaskedOrNull(request.getApiKey());
        String apiSecret = trimUnmaskedOrNull(request.getApiSecretKey());
        if (request.getBrokerType() == BrokerType.PROFITMART) {
            if (apiKey == null) apiKey = apiSecret != null ? apiSecret : trimOrNull(secret.getApiKey());
            if (apiSecret == null) apiSecret = apiKey != null ? apiKey : trimOrNull(secret.getApiSecret());
            if (apiKey == null) apiKey = apiSecret;
        } else {
            if (apiKey == null) apiKey = trimOrNull(secret.getApiKey());
            if (apiSecret == null) apiSecret = trimOrNull(secret.getApiSecret());
        }
        secret.setApiKey(apiKey);
        secret.setApiSecret(apiSecret);
        String newPwd = trimUnmaskedOrNull(resolveMpinOrPassword(request));
        if (newPwd != null) {
            secret.setPassword(newPwd);
        }
        String newTotp = trimUnmaskedOrNull(request.getTotpReferenceKey());
        if (newTotp != null) {
            secret.setTotpSecret(newTotp);
        }
        String newVendor = trimUnmaskedOrNull(resolveVendorInfo(request));
        if (newVendor != null) {
            secret.setVenderInfo(newVendor);
        }
        String newTwoFa = trimUnmaskedOrNull(resolveTwoFa(request));
        if (newTwoFa != null) {
            secret.setTwoFa(newTwoFa);
        }
        String newMobile = trimUnmaskedOrNull(request.getMobileNumber());
        if (newMobile != null) {
            secret.setMobileNo(newMobile);
        }
        String redir = trimOrNull(request.getRedirectUri());
        if (redir != null) {
            secret.setRedirectUrl(redir);
        } else if (secret.getRedirectUrl() == null && request.getBrokerType() == BrokerType.PROFITMART) {
            secret.setRedirectUrl("https://api.panchayagnam.com/api/v1/oauth/callback/PROFITMART");
        }
    }

    /**
     * Creates and initializes a broker token from login data.
     *
     * @param loginData the login response data from broker
     * @param brokerType the broker type
     * @return initialized PyBrokerToken
     */
    public PyBrokerToken createToken(JSONObject loginData, BrokerType brokerType) {
        PyBrokerToken token = new PyBrokerToken();
        populateTokenFromLoginData(token, loginData, brokerType);
        token.setExpiresAt(getTokenExpiry(brokerType));
        return token;
    }

    /**
     * Updates an existing broker token with new login data.
     *
     * @param token the token to update
     * @param loginData the new login data
     * @param brokerType the broker type
     */
    public void updateToken(PyBrokerToken token, JSONObject loginData, BrokerType brokerType) {
        if (token == null) {
            return;
        }
        populateTokenFromLoginData(token, loginData, brokerType);
        token.setExpiresAt(getTokenExpiry(brokerType));
    }

    /**
     * Populates token fields based on broker-specific login data.
     *
     * @param token the token entity
     * @param loginData the login response
     * @param brokerType the broker type
     */
    private void populateTokenFromLoginData(PyBrokerToken token, JSONObject loginData, BrokerType brokerType) {
        if (token == null) {
            return;
        }
        token.setIsActive(true);
        switch (brokerType) {
            case ANGELONE:
                token.setAccessToken(loginData != null ? loginData.optString("jwtToken", loginData.optString("accessToken", "")) : "");
                token.setRefreshToken(loginData != null ? loginData.optString("refreshToken", "") : "");
                token.setFeedToken(loginData != null ? loginData.optString("feedToken", "") : "");
                break;

            case MOTILAL:
                token.setAccessToken(loginData != null ? loginData.optString("AccessToken", loginData.optString("accessToken", "")) : "");
                token.setRefreshToken(loginData != null ? loginData.optString("AuthToken", loginData.optString("refreshToken", "")) : "");
                token.setFeedToken("");
                break;

            case DHAN:
                token.setAccessToken(loginData != null ? loginData.optString("accessToken", "") : "");
                token.setRefreshToken("");
                token.setFeedToken("");
                break;

            case UPSTOX:
                token.setAccessToken(loginData != null ? loginData.optString("accessToken", "") : "");
                token.setRefreshToken("");
                token.setFeedToken("");
                break;

            case PROFITMART, SHOONYA, FLATTRADE:
                token.setAccessToken(loginData != null ? loginData.optString("susertoken",
                        loginData.optString("token",
                                loginData.optString("accessToken",
                                        loginData.optString("access_token", "")))) : "");
                token.setRefreshToken(loginData != null ? loginData.optString("refreshToken", loginData.optString("refresh_token", "")) : "");
                token.setFeedToken("");
                break;

            case ZERODHA:
                token.setAccessToken(loginData != null ? loginData.optString("accessToken", "") : "");
                token.setRefreshToken(loginData != null ? loginData.optString("refreshToken", "") : "");
                token.setFeedToken("");
                break;

            case GOODWILL:
                token.setAccessToken(loginData != null ? loginData.optString("accessToken", "") : "");
                token.setRefreshToken("");
                token.setFeedToken("");
                break;

            case GROWW:
                token.setAccessToken("");
                token.setRefreshToken("");
                token.setFeedToken("");
                break;

            default:
                token.setAccessToken(loginData != null ? loginData.optString("accessToken",
                        loginData.optString("token",
                                loginData.optString("access_token", ""))) : "");
                token.setRefreshToken(loginData != null ? loginData.optString("refreshToken", loginData.optString("refresh_token", "")) : "");
                token.setFeedToken("");
                break;
        }
    }

    /**
     * Calculates token expiry time based on broker type.
     *
     * @param brokerType the broker type
     * @return expiry LocalDateTime
     */
    public LocalDateTime getTokenExpiry(BrokerType brokerType) {
        LocalDateTime now = LocalDateTime.now();
        LocalDateTime todaySixAm = LocalDate.now().atTime(6, 0);
        LocalDateTime nextSixAm = now.isBefore(todaySixAm) ? todaySixAm : todaySixAm.plusDays(1);

        return switch (brokerType) {
            case ANGELONE ->
                nextSixAm;          // AngelOne session tokens expire daily at 06:00 AM IST
            case MOTILAL ->
                nextSixAm;          // Motilal session tokens expire daily at 06:00 AM IST
            case DHAN ->
                now.plusHours(24);  // Dhan tokens valid for 24 hours
            case UPSTOX ->
                nextSixAm;          // Upstox tokens expire daily
            default ->
                nextSixAm;          // Default daily expiry
        };
    }
}
