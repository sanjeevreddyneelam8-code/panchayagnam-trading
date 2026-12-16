package com.py.brokers.noren;

import com.py.common.enums.BrokerType;
import com.py.demataccount.entity.PyBrokerAccountEntity;
import com.py.demataccount.repository.PyBrokerAccountRepository;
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
import java.net.Proxy;
import java.net.URI;
import java.net.URLEncoder;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.time.Duration;
import java.util.List;
import java.util.concurrent.ConcurrentHashMap;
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

    @Value("${server.outbound-ip:200.97.177.140}")
    private String fixedServerIp;

    @Autowired(required = false)
    private PyBrokerIpConfigRepository ipConfigRepository;

    @Autowired(required = false)
    private PyBrokerAccountRepository brokerAccountRepository;

    @Autowired(required = false)
    private com.py.ipconfig.service.BrokerProxyHttpService brokerProxyHttpService;

    private final HttpClient httpClient = HttpClient.newBuilder()
            .connectTimeout(Duration.ofSeconds(10))
            .build();

    // Per-IP isolated OkHttpClients so 100 individual clients can each use their own Proxy-Seller IP
    // without ever touching the fixed server IP (200.97.177.140).
    private final ConcurrentHashMap<String, OkHttpClient> perIpProxyClients = new ConcurrentHashMap<>();

    @PostConstruct
    public void initProfitmartProxy() {
        log.info("[NOREN-PROXY] Fixed server IP {} preserved; per-client proxies loaded on demand per assigned IP.",
                fixedServerIp);
    }

    public synchronized void reloadProfitmartProxy() {
        perIpProxyClients.clear();
        if (brokerProxyHttpService != null) {
            brokerProxyHttpService.evictAll();
        }
        log.info("[NOREN-PROXY] Cleared per-client proxy cache (fixed server IP {} untouched).", fixedServerIp);
    }

    public int getConfiguredPerClientProxyCount() {
        if (ipConfigRepository == null) return 0;
        int count = 0;
        for (PyBrokerIpConfigEntity cfg : ipConfigRepository.findAllByOrderByIdAsc()) {
            if (!isFixedServerIp(cfg.getIpAddress()) && cfg.getProxyPort() != null && cfg.getProxyPort() > 0) {
                count++;
            }
        }
        return count;
    }

    public boolean isProfitmartProxyActive() {
        return getConfiguredPerClientProxyCount() > 0;
    }

    private boolean isFixedServerIp(String ip) {
        if (ip == null || ip.isBlank()) return true;
        String clean = ip.split(":")[0].trim();
        String serverClean = (fixedServerIp != null && !fixedServerIp.isBlank())
                ? fixedServerIp.split(":")[0].trim()
                : "200.97.177.140";
        return clean.equals(serverClean) || "200.97.177.140".equals(clean);
    }

    private OkHttpClient getOrBuildClientForIp(String rawIp) {
        if (brokerProxyHttpService != null) {
            return brokerProxyHttpService.getOrBuildClientForIp(rawIp);
        }
        if (rawIp == null || rawIp.isBlank() || ipConfigRepository == null) {
            return null;
        }
        String ip = rawIp.split(":")[0].trim();
        if (isFixedServerIp(ip)) {
            return null;
        }
        OkHttpClient cached = perIpProxyClients.get(ip);
        if (cached != null) {
            return cached;
        }
        PyBrokerIpConfigEntity cfg = ipConfigRepository.findByIpAddress(ip)
                .filter(c -> c.getProxyPort() != null && c.getProxyPort() > 0)
                .or(() -> ipConfigRepository.findFirstByVerifiedExitIp(ip)
                        .filter(c -> c.getProxyPort() != null && c.getProxyPort() > 0))
                .orElse(null);
        if (cfg == null) {
            return null;
        }
        Proxy.Type proxyType = (cfg.getProxyType() != null && cfg.getProxyType().toUpperCase().startsWith("SOCKS"))
                ? Proxy.Type.SOCKS
                : Proxy.Type.HTTP;
        OkHttpClient.Builder builder = new OkHttpClient.Builder()
                .connectTimeout(12, TimeUnit.SECONDS)
                .readTimeout(18, TimeUnit.SECONDS)
                .proxy(new Proxy(proxyType, new InetSocketAddress(cfg.getIpAddress().split(":")[0].trim(), cfg.getProxyPort())));

        String user = cfg.getProxyUsername();
        String pass = cfg.getProxyPassword();
        if (user != null && !user.isBlank() && pass != null && proxyType == Proxy.Type.HTTP) {
            final String credential = Credentials.basic(user.trim(), pass);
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
        }
        OkHttpClient built = builder.build();
        perIpProxyClients.put(ip, built);
        return built;
    }

    private OkHttpClient resolveClientProxyForAccount(String clientId) {
        if (brokerProxyHttpService != null) {
            return brokerProxyHttpService.resolveClientForAccount(clientId);
        }
        if (clientId == null || clientId.isBlank() || brokerAccountRepository == null) {
            return null;
        }
        PyBrokerAccountEntity acc = brokerAccountRepository.findByClientIdIgnoreCase(clientId.trim()).orElse(null);
        if (acc == null || acc.getBrokerRegisteredIp() == null || acc.getBrokerRegisteredIp().isBlank()) {
            return null;
        }
        return getOrBuildClientForIp(acc.getBrokerRegisteredIp());
    }

    public String probeProxyIp(String rawIp) {
        OkHttpClient client = getOrBuildClientForIp(rawIp);
        if (client == null) {
            return null;
        }
        try {
            Request req = new Request.Builder()
                    .url("https://api.ipify.org")
                    .get()
                    .build();
            try (Response resp = client.newCall(req).execute()) {
                if (resp.isSuccessful() && resp.body() != null) {
                    String ip = resp.body().string().trim();
                    if (ip.matches("^\\d+\\.\\d+\\.\\d+\\.\\d+$")) {
                        return ip;
                    }
                }
            }
        } catch (Exception e) {
            log.warn("[NOREN-PROXY] Probe failed for {}: {}", rawIp, e.getMessage());
        }
        return null;
    }

    public String probeProfitmartOutboundIp() {
        if (ipConfigRepository == null) return null;
        for (PyBrokerIpConfigEntity cfg : ipConfigRepository.findAllByOrderByIdAsc()) {
            if (!isFixedServerIp(cfg.getIpAddress()) && cfg.getProxyPort() != null && cfg.getProxyPort() > 0) {
                return probeProxyIp(cfg.getIpAddress());
            }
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

            OkHttpClient scopedProxy = com.py.ipconfig.service.BrokerProxyHttpService.currentScopedClient();
            String respBody;
            if (scopedProxy != null) {
                Request okReq = new Request.Builder()
                        .url("https://authapi.flattrade.in/trade/apitoken")
                        .post(RequestBody.create(body.toString(), MediaType.parse("application/json; charset=utf-8")))
                        .build();
                try (Response okResp = scopedProxy.newCall(okReq).execute()) {
                    respBody = okResp.body() != null ? okResp.body().string() : "{}";
                }
            } else {
                if (com.py.ipconfig.service.BrokerProxyHttpService.isStrictProxyActiveInCurrentScope()) {
                    throw new IllegalStateException("Strict proxy required for Flattrade token exchange — blocked direct Hostinger IP fallback.");
                }
                HttpRequest req = HttpRequest.newBuilder()
                        .uri(URI.create("https://authapi.flattrade.in/trade/apitoken"))
                        .timeout(Duration.ofSeconds(15))
                        .header("Content-Type", "application/json")
                        .POST(HttpRequest.BodyPublishers.ofString(body.toString()))
                        .build();

                HttpResponse<String> res = httpClient.send(req, HttpResponse.BodyHandlers.ofString());
                respBody = res.body();
            }
            JSONObject json = new JSONObject(respBody != null && !respBody.isBlank() ? respBody : "{}");
            if (!"Ok".equalsIgnoreCase(json.optString("stat", "")) && json.optString("token", "").isBlank()) {
                throw new RuntimeException("Flattrade token exchange failed: " + json.optString("emsg", respBody));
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
        String normPriceType = priceType != null ? priceType.trim().toUpperCase() : "MKT";
        payload.put("prc", ("MKT".equals(normPriceType) && price <= 0.0) ? "0" : String.valueOf(price));
        payload.put("prd", productType != null ? productType : "I");
        payload.put("trantype", tranType != null ? tranType : "B");
        payload.put("prctyp", normPriceType);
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

            String uid = jData != null ? jData.optString("uid", "").trim() : "";
            OkHttpClient clientProxy = com.py.ipconfig.service.BrokerProxyHttpService.currentScopedClient();
            if (clientProxy == null) {
                clientProxy = resolveClientProxyForAccount(uid);
            }
            if (clientProxy != null) {
                Request.Builder okBuilder = new Request.Builder()
                        .url(url)
                        .post(RequestBody.create(form.toString(), TEXT_PLAIN));
                if (jKey != null && !jKey.isBlank()) {
                    okBuilder.header("Authorization", "Bearer " + jKey);
                }
                try (Response okResp = clientProxy.newCall(okBuilder.build()).execute()) {
                    String body = okResp.body() != null ? okResp.body().string().trim() : "{}";
                    if (okResp.code() >= 400 && !body.startsWith("{") && !body.startsWith("[")) {
                        throw new RuntimeException("HTTP " + okResp.code() + " from " + url + ": " + body);
                    }
                    return body;
                }
            }

            if (com.py.ipconfig.service.BrokerProxyHttpService.isStrictProxyActiveInCurrentScope()
                    || (brokerProxyHttpService != null && !uid.isBlank() && brokerProxyHttpService.isProxyRequiredForTarget(null, uid))) {
                throw new IllegalStateException("Assigned static proxy unavailable for "
                        + (uid.isBlank() ? "Noren request" : uid)
                        + " — blocked unintended direct connection through Hostinger IP 200.97.177.140.");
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
