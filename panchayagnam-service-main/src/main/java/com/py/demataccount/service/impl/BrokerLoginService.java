package com.py.demataccount.service.impl;

import com.py.common.util.PyCommonUtil;
import com.py.common.util.TotpUtil;
import com.py.brokers.upstox.service.UpstoxAuthService;
import com.py.demataccount.dto.DematAccountAddRequest;
import com.py.ipconfig.entity.PyBrokerIpConfigEntity;
import com.py.ipconfig.repository.PyBrokerIpConfigRepository;
import com.py.demataccount.utils.BrokerProfileLoader;
import com.py.utils.AngelOneMicroserviceClient;
import com.py.utils.DhanMicroserviceClient;
import com.py.utils.MotilalMicroserviceClient;
import org.json.JSONObject;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;

@Service
public class BrokerLoginService {

    private static final Logger log = LoggerFactory.getLogger(BrokerLoginService.class);

    @Autowired
    private TotpUtil totpUtil;

    @Autowired
    private PyBrokerIpConfigRepository pyBrokerIpConfigRepository;

    @Autowired
    private UpstoxAuthService upstoxAuthService;

    @Autowired
    private AngelOneMicroserviceClient angelOneClient;

    @Autowired
    private MotilalMicroserviceClient motilalClient;

    @Autowired
    private DhanMicroserviceClient dhanClient;

    @Autowired
    private com.py.utils.ZerodhaMicroserviceClient zerodhaClient;

    @Autowired
    private com.py.utils.UpstoxMicroserviceClient upstoxMicroserviceClient;

    @Autowired
    private com.py.utils.GoodwillMicroserviceClient goodwillClient;

    @Autowired
    private com.py.utils.ProfitmartMicroserviceClient profitmartClient;

    @Autowired
    private BrokerProfileLoader profileLoader;

    @org.springframework.beans.factory.annotation.Value("${trading.paper-trading.enabled:${PAPER_TRADING_ENABLED:false}}")
    private boolean paperTradingEnabled;

    private boolean isProtectedDemoAccount(DematAccountAddRequest request) {
        if (request == null) return false;
        String clientId = request.getClientId();
        if (clientId == null) return false;
        String clean = clientId.trim().toLowerCase();
        return clean.equals("1100345678") || clean.contains("demo") || clean.contains("mock");
    }

    // ── ROUTER ────────────────────────────────────────────────────────────────
    public JSONObject login(DematAccountAddRequest request) {
        log.info("Initiating login | broker={} clientId={}",
                request.getBrokerType(), request.getClientId());

        if (isProtectedDemoAccount(request)) {
            log.info("Paper trading mode / demo account active — returning permanent simulated login for clientId={} broker={}",
                    request.getClientId(), request.getBrokerType());
            JSONObject mockLogin = new JSONObject();
            mockLogin.put("status", true);
            mockLogin.put("jwtToken", "PAPER-TOKEN-" + request.getBrokerType() + "-" + request.getClientId());
            mockLogin.put("accessToken", "PAPER-TOKEN-" + request.getBrokerType() + "-" + request.getClientId());
            mockLogin.put("refreshToken", "PAPER-REFRESH-" + request.getClientId());
            mockLogin.put("feedToken", "PAPER-FEED-" + request.getClientId());
            return mockLogin;
        }

        return switch (request.getBrokerType()) {
            case ANGELONE   -> loginAngelOne(request);
            case MOTILAL    -> loginMotilal(request);
            case DHAN       -> loginDhan(request);
            case UPSTOX     -> loginUpstox(request);
            case ZERODHA    -> loginZerodha(request);
            case GOODWILL   -> loginGoodwill(request);
            case PROFITMART -> loginNorenQuickAuth(com.py.common.enums.BrokerType.PROFITMART, request);
            case SHOONYA    -> loginNorenQuickAuth(com.py.common.enums.BrokerType.SHOONYA, request);
            case FLATTRADE  -> loginFlattrade(request);
            case GROWW      -> throw new IllegalArgumentException(
                    "Groww does not provide an official trading API for third-party automated execution.");
            default         -> loginOAuthDeferred(request);
        };
    }

    private String resolveFactor2(DematAccountAddRequest request) {
        String totpSecret = request.getTotpReferenceKey();
        if (totpSecret != null && !totpSecret.isBlank()) {
            try {
                return totpUtil.generate(totpSecret.trim());
            } catch (Exception ignored) {
                return totpSecret.trim();
            }
        }
        if (request.getTwoFa() != null && !request.getTwoFa().isBlank()) {
            return request.getTwoFa().trim();
        }
        return request.getDob() != null ? request.getDob().trim() : "";
    }

    private JSONObject loginNorenQuickAuth(com.py.common.enums.BrokerType brokerType, DematAccountAddRequest request) {
        log.info("{} login attempt | clientId={}", brokerType, request.getClientId());
        String password = (request.getMpin() != null && !request.getMpin().isBlank())
                ? request.getMpin().trim()
                : (request.getPin() != null ? request.getPin().trim() : "");
        String factor2 = resolveFactor2(request);

        if (!password.isBlank() && !factor2.isBlank()) {
            String cidUpper = request.getClientId() != null ? request.getClientId().trim().toUpperCase() : "";
            boolean explicitVendorProvided = request.getVendorInfo() != null && !request.getVendorInfo().isBlank();
            String vendorCode = explicitVendorProvided
                    ? request.getVendorInfo().trim()
                    : ((request.getApiKey() != null && !request.getApiKey().isBlank())
                        ? request.getApiKey().trim()
                        : cidUpper + "_U");
            String apiSecret = (request.getApiSecretKey() != null && !request.getApiSecretKey().isBlank())
                    ? request.getApiSecretKey().trim()
                    : ((request.getApiKey() != null && !request.getApiKey().isBlank())
                        ? request.getApiKey().trim()
                        : vendorCode);
            try {
                return profitmartClient.loginWithCredentials(
                        brokerType,
                        request.getClientId(),
                        password,
                        factor2,
                        vendorCode,
                        apiSecret,
                        "EasyTrade");
            } catch (RuntimeException ex) {
                String msgLower = ex.getMessage() != null ? ex.getMessage().toLowerCase() : "";
                if (brokerType == com.py.common.enums.BrokerType.PROFITMART
                        && (msgLower.contains("vendor") || msgLower.contains("invalid input"))) {
                    // ProfitMax retail API accounts use OAuth (OAuthlogin -> GenAcsTok) instead of legacy QuickAuth vc
                    log.warn("ProfitMart QuickAuth rejected vc='{}' ({}); deferring clientId={} to ProfitMax OAuth.",
                            vendorCode, ex.getMessage(), request.getClientId());
                    JSONObject deferred = new JSONObject();
                    deferred.put("status", true);
                    deferred.put("accessToken", "");
                    deferred.put("oauthRequired", true);
                    return deferred;
                }
                throw ex;
            }
        }
        JSONObject json = new JSONObject();
        json.put("status", true);
        json.put("accessToken", "");
        return json;
    }

    private JSONObject loginFlattrade(DematAccountAddRequest request) {
        log.info("Flattrade login attempt | clientId={}", request.getClientId());
        if (request.getTwoFa() != null && !request.getTwoFa().isBlank()
                && request.getApiKey() != null && !request.getApiKey().isBlank()
                && request.getApiSecretKey() != null && !request.getApiSecretKey().isBlank()) {
            return profitmartClient.flattradeExchangeToken(
                    request.getApiKey(),
                    request.getApiSecretKey(),
                    request.getTwoFa());
        }
        return loginOAuthDeferred(request);
    }

    private JSONObject loginOAuthDeferred(DematAccountAddRequest request) {
        log.info("{} credentials saved for OAuth session connection | clientId={}",
                request.getBrokerType(), request.getClientId());
        JSONObject json = new JSONObject();
        json.put("status", true);
        json.put("accessToken", "");
        return json;
    }

    private JSONObject loginZerodha(DematAccountAddRequest request) {
        log.info("Zerodha login attempt | clientId={}", request.getClientId());
        if (request.getTwoFa() != null && !request.getTwoFa().isBlank()) {
            PyBrokerIpConfigEntity ipConfig = getIpConfig(request.getIp());
            String baseUrl = PyCommonUtil.getBaseUrl(ipConfig);
            return zerodhaClient.login(baseUrl, request.getClientId(), request.getApiKey(), request.getApiSecretKey(), request.getTwoFa());
        }
        JSONObject json = new JSONObject();
        json.put("status", true);
        json.put("accessToken", "");
        return json;
    }

    private JSONObject loginGoodwill(DematAccountAddRequest request) {
        String cid = request.getClientId() != null ? request.getClientId().trim() : "";
        String apiKey = request.getApiKey() != null ? request.getApiKey().trim() : "";
        String apiSecret = request.getApiSecretKey() != null ? request.getApiSecretKey().trim() : "";
        String mpin = request.getMpin() != null ? request.getMpin().trim() : "";
        log.info("Goodwill login attempt | clientId={}", cid);
        PyBrokerIpConfigEntity ipConfig = getIpConfig(request.getIp());
        String baseUrl = PyCommonUtil.getBaseUrl(ipConfig);
        return goodwillClient.login(baseUrl, cid, apiKey, apiSecret, mpin);
    }

    // ── ANGELONE ──────────────────────────────────────────────────────────────
    private JSONObject loginAngelOne(DematAccountAddRequest request) {
        String clientId = request.getClientId() != null ? request.getClientId().trim() : "";
        String mpin = (request.getMpin() != null && !request.getMpin().isBlank())
                ? request.getMpin().trim()
                : (request.getPin() != null ? request.getPin().trim() : "");
        String apiKey = request.getApiKey() != null ? request.getApiKey().trim() : "";
        String totpKey = request.getTotpReferenceKey() != null ? request.getTotpReferenceKey().trim() : "";

        if (clientId.isEmpty() || mpin.isEmpty() || apiKey.isEmpty() || totpKey.isEmpty()) {
            throw new IllegalArgumentException(
                    "Angel One requires Client ID, 4-digit MPIN, SmartAPI Key, and TOTP Secret Key.");
        }

        log.info("AngelOne login attempt | clientId={}", clientId);

        PyBrokerIpConfigEntity ipConfig = getIpConfig(request.getIp());
        String baseUrl = PyCommonUtil.getBaseUrl(ipConfig);
        String totp    = totpUtil.generate(totpKey);

        JSONObject data = angelOneClient.login(
                baseUrl,
                clientId,
                mpin,
                totp,
                apiKey);

        if (data == null) {
            throw new RuntimeException(
                    "AngelOne login failed: empty response from SmartAPI");
        }

        log.info("AngelOne login SUCCESS | clientId={}", clientId);
        return data;
    }

    // ── MOTILAL ───────────────────────────────────────────────────────────────
    // Motilal response structure:
    //   Success: { "status": "SUCCESS", "message": "SUCCESS", "errorcode": "", "data": { ... } }
    //   Failure: { "status": "FAILURE", "message": "...",     "errorcode": "MO1000", "data": "null" }
    //
    // Notes:
    //   - "status" is a string "SUCCESS" / "FAILURE"  (not boolean)
    //   - "errorcode" is always lowercase
    //   - "data" on failure is the string "null", not JSON null or JSONObject.NULL
    private JSONObject loginMotilal(DematAccountAddRequest request) {
        String clientId = request.getClientId() != null ? request.getClientId().trim() : "";
        String passwordOrMpin = (request.getMpin() != null && !request.getMpin().isBlank())
                ? request.getMpin().trim()
                : (request.getPin() != null ? request.getPin().trim() : "");
        String apiKey = request.getApiKey() != null ? request.getApiKey().trim() : "";
        String apiSecret = request.getApiSecretKey() != null ? request.getApiSecretKey().trim() : "";
        String totpKey = request.getTotpReferenceKey() != null ? request.getTotpReferenceKey().trim() : "";
        String twoFa = (request.getTwoFa() != null && !request.getTwoFa().isBlank())
                ? request.getTwoFa().trim()
                : (request.getDob() != null ? request.getDob().trim() : "");
        String rawVendor = request.getVendorInfo() != null ? request.getVendorInfo().trim() : "";
        String upperCid = clientId.toUpperCase();
        String initialVendor = rawVendor.isBlank() || rawVendor.equalsIgnoreCase(clientId)
                ? upperCid
                : rawVendor;

        if (apiKey.isBlank()) {
            throw new IllegalArgumentException("Motilal requires your API Key from the Motilal OpenAPI portal.");
        }
        if (twoFa.isBlank()) {
            throw new IllegalArgumentException("Motilal requires 2FA (Date of Birth or PAN).");
        }
        String effectiveSecret = !apiSecret.isBlank() ? apiSecret : apiKey;

        log.info("Motilal login attempt | clientId={}", clientId);

        PyBrokerIpConfigEntity ipConfig = getIpConfig(request.getIp());
        String baseUrl = PyCommonUtil.getBaseUrl(ipConfig);
        String totp    = totpUtil.generate(totpKey);

        // Candidate list: try standard credentials first, then handle MO2012 (vendorinfo) & MO2005/MO2006 (key/secret)
        java.util.List<String[]> attempts = new java.util.ArrayList<>();
        attempts.add(new String[]{clientId, apiKey, effectiveSecret, initialVendor});
        if (!upperCid.equals(clientId) || !upperCid.equals(initialVendor)) {
            attempts.add(new String[]{upperCid, apiKey, effectiveSecret, upperCid});
        }
        attempts.add(new String[]{upperCid, apiKey, effectiveSecret, apiKey});
        if (apiSecret.isBlank() || apiSecret.equals(apiKey)) {
            attempts.add(new String[]{upperCid, upperCid, apiKey, upperCid});
        } else {
            attempts.add(new String[]{upperCid, apiSecret, apiKey, upperCid});
        }

        String activeUserId = clientId;
        String activeApiKey = apiKey;
        String activeSecret = effectiveSecret;
        String activeVendor = initialVendor;
        JSONObject loginResponse = null;
        RuntimeException lastErr = null;

        for (int i = 0; i < attempts.size(); i++) {
            String[] cand = attempts.get(i);
            activeUserId = cand[0];
            activeApiKey = cand[1];
            activeSecret = cand[2];
            activeVendor = cand[3];
            try {
                String hashedPassword = profileLoader.generateMotilalPasswordHash(passwordOrMpin, activeApiKey);
                loginResponse = motilalClient.login(
                        baseUrl,
                        activeUserId,
                        hashedPassword,
                        twoFa,
                        totp,
                        activeApiKey,
                        activeSecret,
                        activeVendor);
                lastErr = null;
                break;
            } catch (RuntimeException err) {
                lastErr = err;
                String msg = err.getMessage() != null ? err.getMessage() : "";
                String lower = msg.toLowerCase();
                boolean retryable = msg.contains("MO2012") || msg.contains("MO2006") || msg.contains("MO2005")
                        || lower.contains("vendor info") || lower.contains("apisecretkey") || lower.contains("apikey");
                if (!retryable) {
                    throw err;
                }
                log.warn("Motilal login attempt #{} rejected ({}); trying next header mapping", i + 1, msg);
            }
        }
        if (lastErr != null) {
            throw lastErr;
        }
        request.setClientId(activeUserId);
        request.setApiKey(activeApiKey);
        request.setApiSecretKey(activeSecret);
        request.setVendorInfo(activeVendor);

        validateMotilalResponse(loginResponse, "Login", activeUserId);

        // ── Step 2: Get access token ──────────────────────────────────────────
        JSONObject tokenResponse = motilalClient.getAccessToken(
                baseUrl,
                activeUserId,
                loginResponse.getString("AuthToken"),
                activeApiKey,
                activeSecret,
                activeVendor);

        validateMotilalResponse(tokenResponse, "GetAccessToken", activeUserId);

        loginResponse.put("AccessToken", tokenResponse.get("accesstoken"));

        log.info("Motilal login SUCCESS | clientId={}", activeUserId);
        return loginResponse;
    }

    // ── DHAN ──────────────────────────────────────────────────────────────────
    private JSONObject loginDhan(DematAccountAddRequest request) {
        String cid = request.getClientId() != null ? request.getClientId().trim() : "";
        String mpin = (request.getMpin() != null && !request.getMpin().isBlank())
                ? request.getMpin().trim()
                : (request.getPin() != null ? request.getPin().trim() : "");
        String totpKey = request.getTotpReferenceKey() != null ? request.getTotpReferenceKey().trim() : "";
        log.info("Dhan login attempt | clientId={}", cid);
        if (cid.isEmpty() || mpin.isEmpty() || totpKey.isEmpty()) {
            throw new IllegalArgumentException("Dhan requires Client ID, PIN/MPIN, and TOTP Secret Key.");
        }

        PyBrokerIpConfigEntity ipConfig = getIpConfig(request.getIp());
        String baseUrl = PyCommonUtil.getBaseUrl(ipConfig);
        String totp    = totpUtil.generate(totpKey);

        JSONObject json = dhanClient.login(
                baseUrl,
                cid,
                mpin,
                totp);

        log.info("Dhan login SUCCESS | clientId={}", cid);
        return json;
    }

    // ── UPSTOX ────────────────────────────────────────────────────────────────
    private JSONObject loginUpstox(DematAccountAddRequest request) {
        String cid = request.getClientId() != null ? request.getClientId().trim() : "";
        log.info("Upstox login attempt | clientId={}", cid);

        // If authorization code is provided, exchange it for access token directly via Upstox v2 API
        if (request.getTwoFa() != null && !request.getTwoFa().isBlank()) {
            PyBrokerIpConfigEntity ipConfig = getIpConfig(request.getIp());
            String baseUrl = PyCommonUtil.getBaseUrl(ipConfig);
            String redirectUri = (request.getRedirectUri() != null && !request.getRedirectUri().isBlank())
                    ? request.getRedirectUri().trim()
                    : "https://api.panchayagnam.com/api/v1/oauth/callback/UPSTOX";
            return upstoxMicroserviceClient.login(
                    baseUrl,
                    cid,
                    request.getApiKey(),
                    request.getApiSecretKey(),
                    request.getTwoFa(),
                    redirectUri);
        }

        // If initial credentials are saved without an authorization code yet,
        // create account in Disconnected status so user can authenticate via OAuth
        JSONObject json = new JSONObject();
        json.put("status", true);
        json.put("accessToken", "");
        return json;
    }

    // ── MOTILAL RESPONSE VALIDATOR ────────────────────────────────────────────
    /**
     * Validates a Motilal API response.
     * Throws RuntimeException with a mapped error message on failure.
     *
     * @param response  raw JSONObject returned by the Motilal microservice client
     * @param step      label for logging (e.g. "Login", "GetAccessToken")
     * @param clientId  for logging
     */
    private void validateMotilalResponse(JSONObject response, String step, String clientId) {
        if (response == null) {
            log.error("Motilal {}: null response | clientId={}", step, clientId);
            throw new RuntimeException(
                    "Motilal " + step + " failed: no response from broker");
        }

        // "status" is a string: "SUCCESS" or "FAILURE"
        String status    = response.optString("status", "");
        String errorCode = response.optString("errorcode", ""); // always lowercase
        String message   = response.optString("message", step + " failed");

        if (!"SUCCESS".equalsIgnoreCase(status)) {
            log.error("Motilal {} rejected | clientId={} errorCode={} message={}",
                    step, clientId, errorCode, message);
            throw new RuntimeException(buildMotilalErrorMessage(errorCode, message));
        }

        // "data" on failure comes as the string "null" — guard against it
        Object dataRaw = response.opt("data");
        if (dataRaw != null && "null".equals(dataRaw.toString())) {
            log.warn("Motilal {}: data is string 'null' despite SUCCESS status | clientId={}",
                    step, clientId);
            // Don't throw — some endpoints return "null" data on success (e.g. cancel)
            // Only throw if status was not SUCCESS (handled above)
        }

        log.info("Motilal {} validated OK | clientId={}", step, clientId);
    }

    // ── MOTILAL ERROR CODE MAPPER ─────────────────────────────────────────────
    private String buildMotilalErrorMessage(String errorCode, String brokerMessage) {
        String friendly = switch (errorCode) {

            // ── Token errors ──────────────────────────────────────────────────
            case "MO8001" -> "Invalid token — please re-login";
            case "MO8002" -> "Token expired — please re-login";
            case "MO8003" -> "Token missing — authentication token was not sent";
            case "MO8050" -> "Invalid refresh token — please re-login";
            case "MO8051" -> "Refresh token expired — please re-login";
            case "MO8052" -> "Dashboard session invalid — please re-login";

            // ── Login / credential errors ─────────────────────────────────────
            case "MO1000" -> "Invalid user ID or password — check your credentials";
            case "MO1001" -> "Invalid user ID — check the client code";
            case "MO1002" -> "Invalid password length — check Motilal password requirements";
            case "MO1003" -> "Client already exists — use UPDATE instead of ADD";
            case "MO1004" -> "Invalid API key — check the API key in your Motilal account";
            case "MO1005" -> "API key not found — check the API key in your Motilal account";
            case "MO1006" -> "User not authorized for live trading — contact Motilal support";
            case "MO1007" -> "Invalid 2FA answer — check the date of birth or PAN entered";
            case "MO1008" -> "Invalid request checksum — possible data corruption, retry";
            case "MO1011" -> "Client not logged in — please login first";
            case "MO1093" -> "Invalid TOTP — check your authenticator app";
            case "MO1094" -> "Invalid TOTP key — re-scan the QR code in your authenticator";
            case "MO1095" -> "OTP session invalid — start login again";
            case "MO1096" -> "Too many OTP attempts — wait before retrying";
            case "MO1097" -> "Authorization verification failed — contact Motilal support";
            case "MO1098" -> "Dealer access invalid";
            case "MO1099" -> "Invalid OTP format";
            case "MO1100" -> "Login access invalid — account may be restricted";

            // ── Session errors ────────────────────────────────────────────────
            case "MO2000" -> "Maximum active sessions exceeded — logout from other devices";

            // ── Order errors ──────────────────────────────────────────────────
            case "MO1012" -> "Invalid product type — use DELIVERY, NORMAL, etc.";
            case "MO1013" -> "Order not found — the order ID may be invalid or settled";
            case "MO1014" -> "Trade not found";
            case "MO1015" -> "Holdings not found for this account";
            case "MO1016" -> "Positions not found for this account";
            case "MO1050" -> "Invalid input parameter — check request fields";
            case "MO1051" -> "Invalid exchange — use NSE, BSE, NFO, etc.";
            case "MO1052" -> "Invalid buy/sell value — use B or S";
            case "MO1053" -> "Invalid book type";
            case "MO1054" -> "Invalid order duration — use DAY, IOC, etc.";
            case "MO1055" -> "Invalid quantity";
            case "MO1056" -> "Invalid disclosed quantity";
            case "MO1057" -> "Invalid product type — use DELIVERY, NORMAL (not INTRADAY/MIS)";
            case "MO1058" -> "Invalid scrip code — check the symbol token";
            case "MO1059" -> "Quantity must be in multiples of market lot";
            case "MO1060" -> "Invalid order ID";
            case "MO1061" -> "Invalid AMO order input";
            case "MO1062" -> "Client code missing in request";
            case "MO1063" -> "Invalid Good Till Date format";
            case "MO1064" -> "Invalid Algo ID";
            case "MO1065" -> "Order status is unknown";
            case "MO1066" -> "Order is already cancelled";
            case "MO1067" -> "Order is already fully traded";
            case "MO1068" -> "Order is already rejected";
            case "MO1069" -> "Order is in error state";
            case "MO1070" -> "UniqueOrderId missing in request";
            case "MO1071" -> "Invalid disclosed quantity + IOC combination";
            case "MO1072" -> "Market orders not allowed for this product type — use LIMIT";
            case "MO1073" -> "Limit price is below the lower circuit limit";
            case "MO1074" -> "Limit price is above the upper circuit limit";
            case "MO1075" -> "Trigger price is required for this order type";
            case "MO1076" -> "Invalid trigger price";
            case "MO1077" -> "Trigger price must be less than order price";
            case "MO1078" -> "Trigger price must be greater than order price";
            case "MO1079" -> "Invalid trigger price and order type combination";
            case "MO1080" -> "Order tag exceeds allowed length";
            case "MO1081" -> "Order tag contains invalid special characters";
            case "MO1082" -> "Invalid exchange and disclosed quantity combination";
            case "MO1083" -> "Invalid order type and price combination";
            case "MO1084" -> "Invalid exchange and product type combination";
            case "MO1085" -> "Invalid order duration and GTD combination";
            case "MO1086" -> "Invalid exchange and GTC combination";
            case "MO1087" -> "Client code cannot be a dealer ID";
            case "MO1088" -> "Client code cannot be a vendor ID";
            case "MO1089" -> "Invalid lastModifiedTime in modify order request";
            case "MO1090" -> "Invalid qtyTradedToday in modify order request";
            case "MO1091" -> "Invalid modify order URL";
            case "MO1092" -> "Invalid consent check";
            case "MO1101" -> "Invalid time format";
            case "MO1102" -> "Invalid participant code";
            case "MO1103" -> "Bracket orders cannot be modified";
            case "MO1104" -> "Bracket orders cannot be cancelled";

            // ── Header / API config errors ────────────────────────────────────
            case "MO2001" -> "Method not allowed — check HTTP method (GET/POST)";
            case "MO2002" -> "Invalid JSON in request body — check request format";
            case "MO2003" -> "Invalid Accept header";
            case "MO2004" -> "Invalid User-Agent header";
            case "MO2005" -> "Invalid API key in header — check ApiKey header";
            case "MO2006" -> "Invalid API secret key in header";
            case "MO2007" -> "Invalid Authorization header";
            case "MO2008" -> "Invalid MAC address in header";
            case "MO2009" -> "Invalid ClientLocalIP in header";
            case "MO2010" -> "Invalid ClientPublicIP in header";
            case "MO2011" -> "Invalid SourceID in header";
            case "MO2012" -> "Invalid Vendor tag in header";
            case "MO2013" -> "Invalid version number in header";
            case "MO2014" -> "Invalid OS name in header";
            case "MO2015" -> "Invalid OS version in header";
            case "MO2016" -> "Invalid device model in header";
            case "MO2017" -> "Invalid manufacturer in header";
            case "MO2018" -> "Invalid product name in header";
            case "MO2019" -> "Invalid product version in header";
            case "MO2020" -> "Invalid installed App ID in header";
            case "MO2021" -> "Invalid IMEI number in header";
            case "MO2022" -> "Invalid browser name in header";
            case "MO2023" -> "Invalid browser version in header";
            case "MO2024" -> "Invalid latitude in header";
            case "MO2025" -> "Invalid longitude in header";
            case "MO2026" -> "Invalid SDK version in header";

            // ── Network / connectivity errors ─────────────────────────────────
            case "MO5000" -> "Motilal server connectivity failed — try again shortly";
            case "MO5001" -> "Request failed due to network issue — check connectivity";
            case "MO5002" -> "Response failed due to network issue — check connectivity";
            case "MO5003" -> "Invalid order input parameter — check order fields";

            // ── Other ─────────────────────────────────────────────────────────
            case "MO8000" -> "Motilal technical error — try again after some time";
            case "MO3001" -> "Multiple records found — refine the request";
            case "MO2035" -> "IP not whitelisted — add this server IP in your Motilal account";

            // ── Unknown — surface broker message as-is ────────────────────────
            default -> brokerMessage;
        };

        return "Motilal [" + errorCode + "]: " + friendly;
    }

    // ── IP CONFIG HELPER ──────────────────────────────────────────────────────
    private PyBrokerIpConfigEntity getIpConfig(String ipWithPort) {
        String raw = ipWithPort != null ? ipWithPort.trim() : "";
        String cleanIp = raw.isEmpty()
                || "AUTO".equalsIgnoreCase(raw)
                || "NONE".equalsIgnoreCase(raw)
                || "WITHOUT_IP".equalsIgnoreCase(raw)
                || "NO_IP".equalsIgnoreCase(raw)
                ? "200.97.177.140"
                : raw.split(":")[0].trim();

        return pyBrokerIpConfigRepository
                .findByIpAddress(cleanIp)
                .or(() -> pyBrokerIpConfigRepository.findFirstByVerifiedExitIp(cleanIp))
                .orElseGet(() -> {
                    PyBrokerIpConfigEntity cfg = new PyBrokerIpConfigEntity();
                    if (!cleanIp.matches("^((25[0-5]|(2[0-4]|1\\d|[1-9]|)\\d)\\.?\\b){4}$")) {
                        cfg.setIpAddress("200.97.177.140");
                        cfg.setPortNo(8082);
                        return cfg;
                    }
                    cfg.setIpAddress(cleanIp);
                    cfg.setPortNo(8082);
                    return pyBrokerIpConfigRepository.save(cfg);
                });
    }
}