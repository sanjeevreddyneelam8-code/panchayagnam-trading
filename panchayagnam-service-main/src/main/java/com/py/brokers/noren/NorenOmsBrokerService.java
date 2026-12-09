package com.py.brokers.noren;

import com.py.common.enums.BrokerType;
import com.py.ipconfig.entity.PyBrokerIpConfigEntity;
import com.py.ipconfig.repository.PyBrokerIpConfigRepository;
import jakarta.annotation.PostConstruct;
import okhttp3.Authenticator;
import okhttp3.Credentials;
import okhttp3.MediaType;
import okhttp3.OkHttpClient;
import okhttp3.Request;
import okhttp3.RequestBody;
import okhttp3.Response;
import okhttp3.Route;
import org.json.JSONArray;
import org.json.JSONObject;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

import java.net.InetSocketAddress;
import java.net.PasswordAuthentication;
import java.net.Proxy;
import java.net.URI;
import java.net.URLDecoder;
import java.net.URLEncoder;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.time.Duration;
import java.util.List;
import java.util.concurrent.TimeUnit;

/**
 * Direct REST client for Kambala / NorenOMS brokers (Profitmart, Shoonya, Flattrade).
 * Eliminates external localhost microservice dependency by calling each broker's
 * official HTTPS Noren gateway directly, with optional dedicated static proxy routing
 * for Profitmart (e.g. proxy-seller.com 62.93.164.201).
 */
@Service
public class NorenOmsBrokerService {

    private static final Logger log = LoggerFactory.getLogger(NorenOmsBrokerService.class);
    private static final MediaType TEXT_PLAIN = MediaType.parse("text/plain; charset=utf-8");

    @Value("${trading.noren.profitmart-url:https://profitmax.profitmart.in/NorenWClientAPI}")
    private String profitmartBaseUrl;

    @Value("${trading.noren.shoonya-url:https://api.shoonya.com/NorenWClientAPI}")
    private String shoonyaBaseUrl;

    @Value("${trading.noren.flattrade-url:https://piconnect.flattrade.in/PiConnectAPI}")
    private String flattradeBaseUrl;

    @Value("${trading.noren.profitmart-proxy-url:${PROFITMART_PROXY_URL:}}")
    private String profitmartProxyUrl;

    @Value("${trading.noren.profitmart-proxy-host:${PROFITMART_PROXY_HOST:}}")
    private String profitmartProxyHost;

    @Value("${trading.noren.profitmart-proxy-port:${PROFITMART_PROXY_PORT:}}")
    private String profitmartProxyPort;

    @Value("${trading.noren.profitmart-proxy-user:${PROFITMART_PROXY_USER:}}")
    private String profitmartProxyUser;

    @Value("${trading.noren.profitmart-proxy-pass:${PROFITMART_PROXY_PASS:}}")
    private String profitmartProxyPass;

    @Value("${trading.noren.profitmart-proxy-type:${PROFITMART_PROXY_TYPE:HTTP}}")
    private String profitmartProxyType;

    @Autowired(required = false)
    private PyBrokerIpConfigRepository ipConfigRepository;

    private final HttpClient httpClient = HttpClient.newBuilder()
            .connectTimeout(Duration.ofSeconds(10))
            .build();

    private volatile OkHttpClient profitmartProxyClient;
    private volatile String cachedProfitmartProbeIp;
    private volatile long lastProfitmartProbeMs = 0L;
    private volatile long lastDbReloadMs = 0L;

    @PostConstruct
    public void initProfitmartProxy() {
        reloadProfitmartProxy();
    }

    public synchronized void reloadProfitmartProxy() {
        lastDbReloadMs = System.currentTimeMillis();
        cachedProfitmartProbeIp = null;
        lastProfitmartProbeMs = 0L;

        String rawUrl = firstNonBlank(profitmartProxyUrl, System.getenv("PROFITMART_PROXY_URL"));
        String host = firstNonBlank(profitmartProxyHost, System.getenv("PROFITMART_PROXY_HOST"));
        String portStr = firstNonBlank(profitmartProxyPort, System.getenv("PROFITMART_PROXY_PORT"));
        String user = firstNonBlank(profitmartProxyUser, System.getenv("PROFITMART_PROXY_USER"));
        String pass = firstNonBlank(profitmartProxyPass, System.getenv("PROFITMART_PROXY_PASS"));
        String typeStr = firstNonBlank(profitmartProxyType, System.getenv("PROFITMART_PROXY_TYPE"), "HTTP");

        int port = -1;
        Proxy.Type proxyType = "SOCKS".equalsIgnoreCase(typeStr) || "SOCKS5".equalsIgnoreCase(typeStr)
                ? Proxy.Type.SOCKS
                : Proxy.Type.HTTP;

        if (rawUrl != null) {
            try {
                URI uri = URI.create(rawUrl.trim());
                if (uri.getScheme() != null && uri.getScheme().toLowerCase().startsWith("socks")) {
                    proxyType = Proxy.Type.SOCKS;
                }
                if (uri.getHost() != null && !uri.getHost().isBlank()) {
                    host = uri.getHost().trim();
                }
                if (uri.getPort() > 0) {
                    port = uri.getPort();
                }
                String ui = uri.getRawUserInfo();
                if (ui != null && ui.contains(":")) {
                    int idx = ui.indexOf(':');
                    user = URLDecoder.decode(ui.substring(0, idx), StandardCharsets.UTF_8);
                    pass = URLDecoder.decode(ui.substring(idx + 1), StandardCharsets.UTF_8);
                }
            } catch (Exception e) {
                log.error("Invalid PROFITMART_PROXY_URL: {}", e.getMessage());
            }
        }

        if (port <= 0 && portStr != null) {
            try {
                port = Integer.parseInt(portStr.trim());
            } catch (NumberFormatException ignored) {
                log.warn("Invalid PROFITMART_PROXY_PORT '{}'", portStr);
            }
        }

        // Fallback to proxy credentials saved via the Website UI (Static IP Pool Manager -> PostgreSQL)
        if ((host == null || host.isBlank() || port <= 0) && ipConfigRepository != null) {
            try {
                List<PyBrokerIpConfigEntity> configs = ipConfigRepository.findAllByOrderByIdAsc();
                PyBrokerIpConfigEntity chosen = null;
                for (PyBrokerIpConfigEntity cfg : configs) {
                    if (cfg.getProxyPort() != null && cfg.getProxyPort() > 0) {
                        if ("62.93.164.201".equals(cfg.getIpAddress())) {
                            chosen = cfg;
                            break;
                        }
                        if (chosen == null) {
                            chosen = cfg;
                        }
                    }
                }
                if (chosen != null) {
                    host = chosen.getIpAddress();
                    port = chosen.getProxyPort();
                    user = chosen.getProxyUsername();
                    pass = chosen.getProxyPassword();
                    String dbType = chosen.getProxyType();
                    proxyType = (dbType != null && dbType.toUpperCase().startsWith("SOCKS"))
                            ? Proxy.Type.SOCKS
                            : Proxy.Type.HTTP;
                }
            } catch (Exception e) {
                log.warn("[PROFITMART-PROXY] Could not load proxy config from DB: {}", e.getMessage());
            }
        }

        if (host == null || host.isBlank() || port <= 0) {
            this.profitmartProxyClient = null;
            log.info("[PROFITMART-PROXY] No proxy configured yet (configure on Static IP Pool UI or .env).");
            return;
        }

        OkHttpClient.Builder builder = new OkHttpClient.Builder()
                .connectTimeout(12, TimeUnit.SECONDS)
                .readTimeout(18, TimeUnit.SECONDS)
                .proxy(new Proxy(proxyType, new InetSocketAddress(host.trim(), port)));

        if (user != null && !user.isBlank() && pass != null) {
            final String u = user.trim();
            final String p = pass;
            if (proxyType == Proxy.Type.HTTP) {
                final String credential = Credentials.basic(u, p);
                builder.proxyAuthenticator(new Authenticator() {
                    @Override
                    public Request authenticate(Route route, Response response) {
                        if (response.request().header("Proxy-Authorization") != null) {
                            return null;
                        }
                        return response.request().newBuilder()
                                .header("Proxy-Authorization", credential)
                                .build();
                    }
                });
            } else {
                final String targetHost = host.trim();
                java.net.Authenticator.setDefault(new java.net.Authenticator() {
                    @Override
                    protected PasswordAuthentication getPasswordAuthentication() {
                        if (getRequestorType() == RequestorType.PROXY
                                && targetHost.equalsIgnoreCase(getRequestingHost())) {
                            return new PasswordAuthentication(u, p.toCharArray());
                        }
                        return null;
                    }
                });
            }
        }

        this.profitmartProxyClient = builder.build();
        log.info("[PROFITMART-PROXY] Dedicated {} proxy ACTIVE -> {}:{} (auth={})",
                proxyType, host.trim(), port, (user != null && !user.isBlank()));
    }

    public boolean isProfitmartProxyActive() {
        return profitmartProxyClient != null;
    }

    public String probeProfitmartOutboundIp() {
        if (profitmartProxyClient == null) {
            return null;
        }
        long now = System.currentTimeMillis();
        if (cachedProfitmartProbeIp != null && (now - lastProfitmartProbeMs) < 60_000L) {
            return cachedProfitmartProbeIp;
        }
        try {
            Request req = new Request.Builder()
                    .url("https://api.ipify.org")
                    .get()
                    .build();
            try (Response resp = profitmartProxyClient.newCall(req).execute()) {
                if (resp.isSuccessful() && resp.body() != null) {
                    String ip = resp.body().string().trim();
                    if (ip.matches("^\\d+\\.\\d+\\.\\d+\\.\\d+$")) {
                        cachedProfitmartProbeIp = ip;
                        lastProfitmartProbeMs = now;
                        return ip;
                    }
                }
            }
        } catch (Exception e) {
            log.warn("[PROFITMART-PROXY] Outbound IP probe failed: {}", e.getMessage());
        }
        return cachedProfitmartProbeIp;
    }

    private static String firstNonBlank(String... values) {
        if (values == null) return null;
        for (String v : values) {
            if (v != null && !v.isBlank()) return v.trim();
        }
        return null;
    }

    public String resolveGatewayUrl(BrokerType brokerType) {
        if (brokerType == null) {
            return profitmartBaseUrl;
        }
        return switch (brokerType) {
            case SHOONYA -> shoonyaBaseUrl;
            case FLATTRADE -> flattradeBaseUrl;
            case PROFITMART -> profitmartBaseUrl;
            default -> profitmartBaseUrl;
        };
    }

    /**
     * Direct QuickAuth login for NorenOMS brokers (Profitmart & Shoonya).
     */
    public JSONObject quickAuth(BrokerType brokerType, String userId, String password,
                                String factor2, String vendorCode, String apiSecret, String imei) {
        String uid = userId != null ? userId.trim().toUpperCase() : "";
        String vc = (vendorCode != null && !vendorCode.isBlank()) ? vendorCode.trim() : uid + "_U";
        String secretToUse = (apiSecret != null && !apiSecret.isBlank()) ? apiSecret.trim() : vc;
        String appKey = sha256(uid + "|" + secretToUse);

        JSONObject payload = new JSONObject();
        payload.put("apkversion", "1.0.0");
        payload.put("uid", uid);
        payload.put("pwd", sha256(password != null ? password.trim() : ""));
        payload.put("factor2", factor2 != null ? factor2.trim() : "");
        payload.put("vc", vc);
        payload.put("appkey", appKey);
        payload.put("imei", (imei != null && !imei.isBlank()) ? imei.trim() : "abc1234");
        payload.put("source", "API");

        JSONObject response = postObject(resolveGatewayUrl(brokerType) + "/QuickAuth", payload, null);
        if (!"Ok".equalsIgnoreCase(response.optString("stat", ""))) {
            String emsg = response.optString("emsg", "Login rejected by " + brokerType.name());
            throw new RuntimeException(brokerType.name() + " login failed: " + emsg);
        }
        return response;
    }

    /**
     * Flattrade OAuth authorization code -> session token exchange.
     */
    public JSONObject flattradeExchangeToken(String apiKey, String apiSecret, String requestCode) {
        try {
            String hash = sha256((apiKey != null ? apiKey.trim() : "")
                    + (requestCode != null ? requestCode.trim() : "")
                    + (apiSecret != null ? apiSecret.trim() : ""));
            JSONObject body = new JSONObject();
            body.put("api_key", apiKey != null ? apiKey.trim() : "");
            body.put("request_code", requestCode != null ? requestCode.trim() : "");
            body.put("api_secret", hash);

            HttpRequest req = HttpRequest.newBuilder()
                    .uri(URI.create("https://authapi.flattrade.in/trade/apitoken"))
                    .timeout(Duration.ofSeconds(15))
                    .header("Content-Type", "application/json")
                    .POST(HttpRequest.BodyPublishers.ofString(body.toString()))
                    .build();

            HttpResponse<String> res = httpClient.send(req, HttpResponse.BodyHandlers.ofString());
            JSONObject json = new JSONObject(res.body() != null && !res.body().isBlank() ? res.body() : "{}");
            if (!"Ok".equalsIgnoreCase(json.optString("stat", "")) && json.optString("token", "").isBlank()) {
                throw new RuntimeException("Flattrade token exchange failed: " + json.optString("emsg", res.body()));
            }
            if (!json.has("susertoken") && json.has("token")) {
                json.put("susertoken", json.optString("token", ""));
            }
            return json;
        } catch (RuntimeException re) {
            throw re;
        } catch (Exception e) {
            throw new RuntimeException("Flattrade token exchange error: " + e.getMessage(), e);
        }
    }

    /**
     * Profitmart / Shoonya OAuth GenAcsTok exchange using code + SHA-256 appkey checksum.
     */
    public JSONObject exchangeAuthCode(BrokerType brokerType, String userId, String code, String checksum) {
        JSONObject payload = new JSONObject();
        if (userId != null && !userId.isBlank()) {
            payload.put("uid", userId.trim().toUpperCase());
        }
        payload.put("code", code != null ? code.trim() : "");
        String safeChecksum = checksum != null ? checksum.trim() : "";
        payload.put("appkey", safeChecksum);
        payload.put("checksum", safeChecksum);
        return postObject(resolveGatewayUrl(brokerType) + "/GenAcsTok", payload, null);
    }

    public JSONObject placeOrder(BrokerType brokerType, String userId, String susertoken,
                                 String exchange, String tradingSymbol, String tranType,
                                 int quantity, int discloseQty, String priceType, double price,
                                 Double triggerPrice, String productType, String retention,
                                 String remarks, String amo) {
        String uid = userId != null ? userId.trim().toUpperCase() : "";
        JSONObject payload = new JSONObject();
        payload.put("uid", uid);
        payload.put("actid", uid);
        payload.put("exch", exchange != null ? exchange.trim().toUpperCase() : "NSE");
        payload.put("tsym", tradingSymbol != null ? tradingSymbol.trim() : "");
        payload.put("qty", String.valueOf(quantity));
        payload.put("prc", String.valueOf(price));
        payload.put("prd", productType != null ? productType : "I");
        payload.put("trantype", tranType != null ? tranType : "B");
        payload.put("prctyp", priceType != null ? priceType : "MKT");
        payload.put("ret", (retention != null && !retention.isBlank()) ? retention : "DAY");
        payload.put("ordersource", "API");
        if (triggerPrice != null && triggerPrice > 0) {
            payload.put("trgprc", String.valueOf(triggerPrice));
        }
        if (discloseQty > 0) {
            payload.put("dscqty", String.valueOf(discloseQty));
        }
        if (remarks != null && !remarks.isBlank()) {
            payload.put("remarks", remarks);
        }
        if ("Yes".equalsIgnoreCase(amo)) {
            payload.put("amo", "Yes");
        }
        return postObject(resolveGatewayUrl(brokerType) + "/PlaceOrder", payload, cleanToken(susertoken));
    }

    public JSONObject modifyOrder(BrokerType brokerType, String userId, String susertoken,
                                  String orderNo, String exchange, String tradingSymbol,
                                  int newQuantity, String newPriceType, double newPrice,
                                  Double newTriggerPrice, String retention, String amo) {
        String uid = userId != null ? userId.trim().toUpperCase() : "";
        JSONObject payload = new JSONObject();
        payload.put("uid", uid);
        payload.put("norenordno", orderNo);
        payload.put("exch", exchange != null ? exchange.trim().toUpperCase() : "NSE");
        payload.put("tsym", tradingSymbol != null ? tradingSymbol.trim() : "");
        payload.put("qty", String.valueOf(newQuantity));
        payload.put("prctyp", newPriceType != null ? newPriceType : "LMT");
        payload.put("prc", String.valueOf(newPrice));
        if (newTriggerPrice != null && newTriggerPrice > 0) {
            payload.put("trgprc", String.valueOf(newTriggerPrice));
        }
        payload.put("ret", (retention != null && !retention.isBlank()) ? retention : "DAY");
        if ("Yes".equalsIgnoreCase(amo)) {
            payload.put("amo", "Yes");
        }
        return postObject(resolveGatewayUrl(brokerType) + "/ModifyOrder", payload, cleanToken(susertoken));
    }

    public JSONObject cancelOrder(BrokerType brokerType, String userId, String susertoken, String orderNo) {
        JSONObject payload = new JSONObject();
        payload.put("uid", userId != null ? userId.trim().toUpperCase() : "");
        payload.put("norenordno", orderNo);
        return postObject(resolveGatewayUrl(brokerType) + "/CancelOrder", payload, cleanToken(susertoken));
    }

    public JSONArray getOrderBook(BrokerType brokerType, String userId, String susertoken) {
        JSONObject payload = new JSONObject();
        payload.put("uid", userId != null ? userId.trim().toUpperCase() : "");
        return postArray(resolveGatewayUrl(brokerType) + "/OrderBook", payload, cleanToken(susertoken));
    }

    public JSONArray getTradeBook(BrokerType brokerType, String userId, String susertoken) {
        JSONObject payload = new JSONObject();
        payload.put("uid", userId != null ? userId.trim().toUpperCase() : "");
        payload.put("actid", userId != null ? userId.trim().toUpperCase() : "");
        return postArray(resolveGatewayUrl(brokerType) + "/TradeBook", payload, cleanToken(susertoken));
    }

    public JSONArray getOrderHistory(BrokerType brokerType, String userId, String susertoken, String orderNo) {
        JSONObject payload = new JSONObject();
        payload.put("uid", userId != null ? userId.trim().toUpperCase() : "");
        payload.put("norenordno", orderNo);
        return postArray(resolveGatewayUrl(brokerType) + "/SingleOrdHist", payload, cleanToken(susertoken));
    }

    public JSONArray getHoldings(BrokerType brokerType, String userId, String susertoken) {
        String uid = userId != null ? userId.trim().toUpperCase() : "";
        JSONObject payload = new JSONObject();
        payload.put("uid", uid);
        payload.put("actid", uid);
        payload.put("prd", "C");
        return postArray(resolveGatewayUrl(brokerType) + "/Holdings", payload, cleanToken(susertoken));
    }

    public JSONArray getPositions(BrokerType brokerType, String userId, String susertoken) {
        String uid = userId != null ? userId.trim().toUpperCase() : "";
        JSONObject payload = new JSONObject();
        payload.put("uid", uid);
        payload.put("actid", uid);
        return postArray(resolveGatewayUrl(brokerType) + "/PositionBook", payload, cleanToken(susertoken));
    }

    public JSONObject getLimits(BrokerType brokerType, String userId, String susertoken) {
        String uid = userId != null ? userId.trim().toUpperCase() : "";
        JSONObject payload = new JSONObject();
        payload.put("uid", uid);
        payload.put("actid", uid);
        return postObject(resolveGatewayUrl(brokerType) + "/Limits", payload, cleanToken(susertoken));
    }

    public JSONObject searchScrip(BrokerType brokerType, String userId, String susertoken,
                                  String exchange, String searchText) {
        JSONObject payload = new JSONObject();
        payload.put("uid", userId != null ? userId.trim().toUpperCase() : "");
        payload.put("exch", exchange != null ? exchange.trim().toUpperCase() : "NSE");
        payload.put("stext", searchText != null ? searchText.trim() : "");
        return postObject(resolveGatewayUrl(brokerType) + "/SearchScrip", payload, cleanToken(susertoken));
    }

    public JSONObject getQuotes(BrokerType brokerType, String userId, String susertoken,
                                String exchange, String token) {
        JSONObject payload = new JSONObject();
        payload.put("uid", userId != null ? userId.trim().toUpperCase() : "");
        payload.put("exch", exchange != null ? exchange.trim().toUpperCase() : "NSE");
        payload.put("token", token != null ? token.trim() : "");
        return postObject(resolveGatewayUrl(brokerType) + "/GetQuotes", payload, cleanToken(susertoken));
    }

    public JSONObject getSecurityInfo(BrokerType brokerType, String userId, String susertoken,
                                      String exchange, String token) {
        JSONObject payload = new JSONObject();
        payload.put("uid", userId != null ? userId.trim().toUpperCase() : "");
        payload.put("exch", exchange != null ? exchange.trim().toUpperCase() : "NSE");
        payload.put("token", token != null ? token.trim() : "");
        return postObject(resolveGatewayUrl(brokerType) + "/GetSecurityInfo", payload, cleanToken(susertoken));
    }

    private String cleanToken(String raw) {
        if (raw == null) return "";
        String t = raw.trim();
        if (t.regionMatches(true, 0, "Bearer ", 0, 7)) {
            t = t.substring(7).trim();
        }
        return t;
    }

    private String sendForm(String url, JSONObject jData, String jKey) {
        try {
            StringBuilder form = new StringBuilder();
            form.append("jData=").append(jData.toString());
            if (jKey != null && !jKey.isBlank()) {
                form.append("&jKey=").append(jKey);
            }

            if (url != null && url.toLowerCase().contains("profitmart")) {
                if (profitmartProxyClient == null && (System.currentTimeMillis() - lastDbReloadMs) > 15_000L) {
                    reloadProfitmartProxy();
                }
                if (profitmartProxyClient != null) {
                    Request.Builder okBuilder = new Request.Builder()
                            .url(url)
                            .post(RequestBody.create(form.toString(), TEXT_PLAIN));
                    if (jKey != null && !jKey.isBlank()) {
                        okBuilder.header("Authorization", "Bearer " + jKey);
                    }
                    try (Response okResp = profitmartProxyClient.newCall(okBuilder.build()).execute()) {
                        String body = okResp.body() != null ? okResp.body().string().trim() : "{}";
                        if (okResp.code() >= 400 && !body.startsWith("{") && !body.startsWith("[")) {
                            throw new RuntimeException("HTTP " + okResp.code() + " from " + url + ": " + body);
                        }
                        return body;
                    }
                }
            }

            HttpRequest.Builder reqBuilder = HttpRequest.newBuilder()
                    .uri(URI.create(url))
                    .timeout(Duration.ofSeconds(15))
                    .header("Content-Type", "text/plain");
            if (jKey != null && !jKey.isBlank()) {
                reqBuilder.header("Authorization", "Bearer " + jKey);
            }
            HttpRequest request = reqBuilder
                    .POST(HttpRequest.BodyPublishers.ofString(form.toString()))
                    .build();

            HttpResponse<String> response = httpClient.send(request, HttpResponse.BodyHandlers.ofString());
            String body = response.body() != null ? response.body().trim() : "{}";
            if (response.statusCode() >= 400 && !body.startsWith("{") && !body.startsWith("[")) {
                throw new RuntimeException("HTTP " + response.statusCode() + " from " + url + ": " + body);
            }
            return body;
        } catch (RuntimeException re) {
            throw re;
        } catch (Exception e) {
            log.error("Noren OMS HTTP error | url={} error={}", url, e.getMessage());
            throw new RuntimeException("Noren gateway call failed: " + e.getMessage(), e);
        }
    }

    private JSONObject postObject(String url, JSONObject jData, String jKey) {
        String raw = sendForm(url, jData, jKey);
        if (raw.startsWith("[")) {
            JSONArray arr = new JSONArray(raw);
            return arr.length() > 0 ? arr.optJSONObject(0) : new JSONObject();
        }
        return new JSONObject(raw.isEmpty() ? "{}" : raw);
    }

    private JSONArray postArray(String url, JSONObject jData, String jKey) {
        String raw = sendForm(url, jData, jKey);
        if (raw.startsWith("[")) {
            return new JSONArray(raw);
        }
        if (raw.startsWith("{")) {
            JSONObject obj = new JSONObject(raw);
            if ("Not_Ok".equalsIgnoreCase(obj.optString("stat", ""))) {
                String emsg = obj.optString("emsg", "Noren error");
                if (emsg.toLowerCase().contains("no data")) {
                    return new JSONArray();
                }
                throw new RuntimeException(emsg);
            }
        }
        return new JSONArray();
    }

    public static String sha256(String input) {
        try {
            MessageDigest md = MessageDigest.getInstance("SHA-256");
            byte[] digest = md.digest((input != null ? input : "").getBytes(StandardCharsets.UTF_8));
            StringBuilder sb = new StringBuilder(digest.length * 2);
            for (byte b : digest) {
                sb.append(String.format("%02x", b));
            }
            return sb.toString();
        } catch (Exception e) {
            throw new RuntimeException("SHA-256 failed", e);
        }
    }
}
