package com.py.utils;

import com.py.ipconfig.service.BrokerProxyHttpService;
import okhttp3.FormBody;
import okhttp3.HttpUrl;
import okhttp3.OkHttpClient;
import okhttp3.Request;
import okhttp3.Response;
import org.json.JSONArray;
import org.json.JSONObject;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import org.springframework.web.reactive.function.client.WebClient;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.HexFormat;
import java.util.Map;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.TimeUnit;
import java.util.function.Supplier;

/**
 * In-process Zerodha Kite Connect v3 adapter with per-account proxy routing.
 */
@Service
public class ZerodhaMicroserviceClient {

    private static final Logger log = LoggerFactory.getLogger(ZerodhaMicroserviceClient.class);
    private static final String KITE_BASE_URL = "https://api.kite.trade";

    private final OkHttpClient directClient = new OkHttpClient.Builder()
            .connectTimeout(12, TimeUnit.SECONDS)
            .readTimeout(20, TimeUnit.SECONDS)
            .build();

    @Autowired(required = false)
    private BrokerProxyHttpService brokerProxyHttpService;

    public ZerodhaMicroserviceClient() {
    }

    @Autowired
    public ZerodhaMicroserviceClient(WebClient.Builder webClientBuilder) {
    }

    private <T> T runScoped(String baseUrl, String clientId, Supplier<T> action) {
        return brokerProxyHttpService != null
                ? brokerProxyHttpService.runWithProxyContext(baseUrl, clientId, action)
                : action.get();
    }

    private <T> CompletableFuture<T> supplyScopedAsync(String baseUrl, String clientId, Supplier<T> action) {
        final var ctx = brokerProxyHttpService != null
                ? brokerProxyHttpService.resolveContext(baseUrl, clientId)
                : null;
        return CompletableFuture.supplyAsync(() ->
                brokerProxyHttpService != null && ctx != null
                        ? brokerProxyHttpService.runWithExplicitContext(ctx, action)
                        : action.get());
    }

    private OkHttpClient httpClient() {
        return BrokerProxyHttpService.requireHttpClient(directClient, "ZERODHA");
    }

    private String sha256(String raw) {
        try {
            MessageDigest md = MessageDigest.getInstance("SHA-256");
            byte[] digest = md.digest(raw.getBytes(StandardCharsets.UTF_8));
            return HexFormat.of().formatHex(digest);
        } catch (Exception e) {
            throw new RuntimeException("Failed to calculate Kite checksum: " + e.getMessage(), e);
        }
    }

    private String str(Object v) {
        return v != null ? String.valueOf(v).trim() : "";
    }

    private JSONObject execute(Request request) {
        try (Response resp = httpClient().newCall(request).execute()) {
            String raw = resp.body() != null ? resp.body().string() : "{}";
            JSONObject json = raw.isBlank() ? new JSONObject() : new JSONObject(raw);
            if (!resp.isSuccessful()) {
                String msg = json.optString("message", raw);
                throw new RuntimeException("Zerodha HTTP " + resp.code() + ": " + msg);
            }
            return json;
        } catch (RuntimeException re) {
            throw re;
        } catch (Exception e) {
            throw new RuntimeException("Zerodha request failed: " + e.getMessage(), e);
        }
    }

    public JSONObject login(String baseUrl, String clientId, String apiKey, String apiSecret, String requestToken) {
        String cid = str(clientId);
        String key = str(apiKey);
        String sec = str(apiSecret);
        String reqTok = str(requestToken);
        log.info("Zerodha direct Kite login | clientId={}", cid);

        if (reqTok.isEmpty()) {
            throw new RuntimeException("Zerodha login requires a valid request_token from Kite redirect.");
        }
        if (reqTok.startsWith("SIM-") || reqTok.startsWith("PAPER-")) {
            JSONObject result = new JSONObject();
            result.put("status", true);
            result.put("message", "SUCCESS");
            result.put("accessToken", "PAPER-KITE-ACCESS-" + System.currentTimeMillis());
            result.put("userId", cid);
            result.put("userName", "Zerodha Trader");
            return result;
        }
        if (key.isEmpty() || sec.isEmpty()) {
            throw new RuntimeException("Zerodha Kite API Key and API Secret are required.");
        }

        return runScoped(baseUrl, cid, () -> {
            String checksum = sha256(key + reqTok + sec);
            FormBody form = new FormBody.Builder()
                    .add("api_key", key)
                    .add("request_token", reqTok)
                    .add("checksum", checksum)
                    .build();
            Request req = new Request.Builder()
                    .url(KITE_BASE_URL + "/session/token")
                    .header("X-Kite-Version", "3")
                    .post(form)
                    .build();
            JSONObject json = execute(req);
            JSONObject data = json.optJSONObject("data");
            if (data != null && !data.optString("access_token", "").isBlank()) {
                JSONObject result = new JSONObject();
                result.put("status", true);
                result.put("message", "SUCCESS");
                result.put("accessToken", data.getString("access_token"));
                result.put("userId", data.optString("user_id", cid));
                result.put("userName", data.optString("user_name", "Zerodha User"));
                return result;
            }
            throw new RuntimeException("Kite token exchange failed: " + json.optString("message", "no access_token in response"));
        });
    }

    private Request.Builder authedBuilder(String url, String apiKey, String accessToken) {
        return new Request.Builder()
                .url(url)
                .header("X-Kite-Version", "3")
                .header("Authorization", "token " + str(apiKey) + ":" + str(accessToken));
    }

    public CompletableFuture<JSONObject> getRms(String baseUrl, String clientId, String apiKey, String accessToken) {
        return supplyScopedAsync(baseUrl, clientId, () -> {
            try {
                JSONObject json = execute(authedBuilder(KITE_BASE_URL + "/user/margins", apiKey, accessToken).get().build());
                JSONObject data = json.optJSONObject("data");
                JSONObject equity = data != null ? data.optJSONObject("equity") : null;
                double net = equity != null ? equity.optDouble("net", 0.0) : 0.0;
                JSONObject result = new JSONObject();
                result.put("status", true);
                result.put("availablecash", String.valueOf(net));
                result.put("data", data != null ? data : new JSONObject());
                return result;
            } catch (Exception e) {
                return new JSONObject().put("status", false).put("availablecash", "0.0").put("error", e.getMessage());
            }
        });
    }

    public CompletableFuture<JSONObject> getPositions(String baseUrl, String clientId, String apiKey, String accessToken) {
        return supplyScopedAsync(baseUrl, clientId, () -> {
            try {
                JSONObject json = execute(authedBuilder(KITE_BASE_URL + "/portfolio/positions", apiKey, accessToken).get().build());
                JSONObject data = json.optJSONObject("data");
                JSONArray net = data != null ? data.optJSONArray("net") : new JSONArray();
                return new JSONObject().put("status", true).put("message", "SUCCESS")
                        .put("data", net != null ? net : new JSONArray());
            } catch (Exception e) {
                return new JSONObject().put("status", false).put("message", e.getMessage()).put("data", new JSONArray());
            }
        });
    }

    public CompletableFuture<JSONObject> getHoldings(String baseUrl, String clientId, String apiKey, String accessToken) {
        return supplyScopedAsync(baseUrl, clientId, () -> {
            try {
                JSONObject json = execute(authedBuilder(KITE_BASE_URL + "/portfolio/holdings", apiKey, accessToken).get().build());
                JSONArray data = json.optJSONArray("data");
                return new JSONObject().put("status", true).put("message", "SUCCESS")
                        .put("data", data != null ? data : new JSONArray());
            } catch (Exception e) {
                return new JSONObject().put("status", false).put("message", e.getMessage()).put("data", new JSONArray());
            }
        });
    }

    public CompletableFuture<JSONObject> getOrderHistory(String baseUrl, String clientId, String apiKey, String accessToken) {
        return supplyScopedAsync(baseUrl, clientId, () -> {
            try {
                JSONObject json = execute(authedBuilder(KITE_BASE_URL + "/orders", apiKey, accessToken).get().build());
                JSONArray data = json.optJSONArray("data");
                return new JSONObject().put("status", true).put("message", "SUCCESS")
                        .put("data", data != null ? data : new JSONArray());
            } catch (Exception e) {
                return new JSONObject().put("status", false).put("message", e.getMessage()).put("data", new JSONArray());
            }
        });
    }

    public CompletableFuture<JSONObject> placeOrder(String baseUrl, Map<String, Object> orderPayload) {
        String cid = str(orderPayload.get("clientId"));
        return supplyScopedAsync(baseUrl, cid, () -> {
            String apiKey = str(orderPayload.get("apiKey"));
            String accessToken = str(orderPayload.get("accessToken"));
            FormBody.Builder fb = new FormBody.Builder()
                    .add("exchange", str(orderPayload.get("exchange")))
                    .add("tradingsymbol", str(orderPayload.get("tradingsymbol")))
                    .add("transaction_type", str(orderPayload.get("transactionType")))
                    .add("order_type", str(orderPayload.getOrDefault("orderType", "MARKET")))
                    .add("quantity", str(orderPayload.get("quantity")))
                    .add("product", str(orderPayload.getOrDefault("product", "CNC")))
                    .add("validity", str(orderPayload.getOrDefault("validity", "DAY")));
            double price = orderPayload.get("price") instanceof Number n ? n.doubleValue() : 0.0;
            if (price > 0) fb.add("price", String.valueOf(price));
            double trig = orderPayload.get("triggerPrice") instanceof Number n ? n.doubleValue() : 0.0;
            if (trig > 0) fb.add("trigger_price", String.valueOf(trig));
            String tag = str(orderPayload.get("tag"));
            if (!tag.isEmpty()) fb.add("tag", tag);

            JSONObject json = execute(authedBuilder(KITE_BASE_URL + "/orders/regular", apiKey, accessToken)
                    .post(fb.build()).build());
            JSONObject data = json.optJSONObject("data");
            String orderId = data != null ? data.optString("order_id", "") : json.optString("order_id", "");
            return new JSONObject().put("status", true).put("orderId", orderId).put("message", "Order placed successfully");
        });
    }

    public CompletableFuture<JSONObject> modifyOrder(String baseUrl, Map<String, Object> orderPayload) {
        String cid = str(orderPayload.get("clientId"));
        return supplyScopedAsync(baseUrl, cid, () -> {
            String apiKey = str(orderPayload.get("apiKey"));
            String accessToken = str(orderPayload.get("accessToken"));
            String orderId = str(orderPayload.get("orderId"));
            FormBody.Builder fb = new FormBody.Builder();
            if (orderPayload.get("quantity") != null) fb.add("quantity", str(orderPayload.get("quantity")));
            double price = orderPayload.get("price") instanceof Number n ? n.doubleValue() : 0.0;
            if (price > 0) fb.add("price", String.valueOf(price));
            double trig = orderPayload.get("triggerPrice") instanceof Number n ? n.doubleValue() : 0.0;
            if (trig > 0) fb.add("trigger_price", String.valueOf(trig));
            if (orderPayload.get("orderType") != null) fb.add("order_type", str(orderPayload.get("orderType")));
            if (orderPayload.get("validity") != null) fb.add("validity", str(orderPayload.get("validity")));

            JSONObject json = execute(authedBuilder(KITE_BASE_URL + "/orders/regular/" + orderId, apiKey, accessToken)
                    .put(fb.build()).build());
            JSONObject data = json.optJSONObject("data");
            return new JSONObject().put("status", true)
                    .put("orderId", data != null ? data.optString("order_id", orderId) : orderId);
        });
    }

    public CompletableFuture<JSONObject> cancelOrder(String baseUrl, Map<String, Object> orderPayload) {
        String cid = str(orderPayload.get("clientId"));
        return supplyScopedAsync(baseUrl, cid, () -> {
            String apiKey = str(orderPayload.get("apiKey"));
            String accessToken = str(orderPayload.get("accessToken"));
            String orderId = str(orderPayload.get("orderId"));
            HttpUrl url = HttpUrl.parse(KITE_BASE_URL + "/orders/regular/" + orderId);
            if (url != null && !str(orderPayload.get("variety")).isEmpty()) {
                url = url.newBuilder().addQueryParameter("variety", str(orderPayload.get("variety"))).build();
            }
            JSONObject json = execute(authedBuilder(url != null ? url.toString() : KITE_BASE_URL + "/orders/regular/" + orderId,
                    apiKey, accessToken).delete().build());
            JSONObject data = json.optJSONObject("data");
            return new JSONObject().put("status", true)
                    .put("orderId", data != null ? data.optString("order_id", orderId) : orderId);
        });
    }
}
