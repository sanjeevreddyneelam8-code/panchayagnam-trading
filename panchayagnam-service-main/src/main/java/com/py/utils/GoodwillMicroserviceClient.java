package com.py.utils;

import com.py.ipconfig.service.BrokerProxyHttpService;
import okhttp3.HttpUrl;
import okhttp3.MediaType;
import okhttp3.OkHttpClient;
import okhttp3.Request;
import okhttp3.RequestBody;
import okhttp3.Response;
import org.json.JSONArray;
import org.json.JSONObject;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import org.springframework.web.reactive.function.client.WebClient;

import java.util.Map;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.TimeUnit;
import java.util.function.Supplier;

/**
 * In-process Goodwill Giga Interactive API adapter with per-account proxy routing.
 */
@Service
public class GoodwillMicroserviceClient {

    private static final Logger log = LoggerFactory.getLogger(GoodwillMicroserviceClient.class);
    private static final String GOODWILL_BASE_URL = "https://giga.gwcindia.in/interactive";
    private static final MediaType JSON_MEDIA = MediaType.parse("application/json; charset=utf-8");

    private final OkHttpClient directClient = new OkHttpClient.Builder()
            .connectTimeout(12, TimeUnit.SECONDS)
            .readTimeout(20, TimeUnit.SECONDS)
            .build();

    @Autowired(required = false)
    private BrokerProxyHttpService brokerProxyHttpService;

    @Value("${trading.paper-trading.enabled:false}")
    private boolean paperTradingEnabled;

    public GoodwillMicroserviceClient() {
    }

    @Autowired
    public GoodwillMicroserviceClient(WebClient.Builder webClientBuilder) {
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
        return BrokerProxyHttpService.requireHttpClient(directClient, "GOODWILL");
    }

    private String str(Object v) {
        return v != null ? String.valueOf(v).trim() : "";
    }

    private JSONObject execute(Request request) {
        try (Response resp = httpClient().newCall(request).execute()) {
            String raw = resp.body() != null ? resp.body().string() : "{}";
            JSONObject json = raw.isBlank() ? new JSONObject() : new JSONObject(raw);
            if (!resp.isSuccessful()) {
                String msg = json.optString("description", json.optString("message", raw));
                throw new RuntimeException("Goodwill HTTP " + resp.code() + ": " + msg);
            }
            return json;
        } catch (RuntimeException re) {
            throw re;
        } catch (Exception e) {
            throw new RuntimeException("Goodwill request failed: " + e.getMessage(), e);
        }
    }

    public JSONObject login(String baseUrl, String clientId, String apiKey, String apiSecret, String password) {
        String cid = str(clientId);
        String key = str(apiKey);
        String sec = str(apiSecret);
        log.info("Goodwill direct Giga login | clientId={}", cid);

        if (paperTradingEnabled && (key.startsWith("SIM-") || sec.startsWith("SIM-") || cid.startsWith("SIM-"))) {
            return new JSONObject()
                    .put("status", true)
                    .put("message", "SUCCESS")
                    .put("accessToken", "PAPER-SIM-GW-" + System.currentTimeMillis())
                    .put("userId", cid);
        }
        if (key.isEmpty() || sec.isEmpty()) {
            throw new RuntimeException("Goodwill App Key (API Key) and Secret Key are required.");
        }

        return runScoped(baseUrl, cid, () -> {
            JSONObject body = new JSONObject()
                    .put("secretKey", sec)
                    .put("appKey", key)
                    .put("source", "WEBAPI");
            Request req = new Request.Builder()
                    .url(GOODWILL_BASE_URL + "/user/session")
                    .header("Content-Type", "application/json")
                    .header("Accept", "application/json")
                    .post(RequestBody.create(body.toString(), JSON_MEDIA))
                    .build();
            JSONObject json = execute(req);
            JSONObject result = json.optJSONObject("result");
            if (result != null && !result.optString("token", "").isBlank()) {
                return new JSONObject()
                        .put("status", true)
                        .put("message", "SUCCESS")
                        .put("accessToken", result.getString("token"))
                        .put("userId", result.optString("userID", cid));
            }
            throw new RuntimeException("Goodwill login failed: " + json.optString("description", "no token in response"));
        });
    }

    private Request.Builder authedBuilder(String url, String accessToken) {
        return new Request.Builder()
                .url(url)
                .header("Content-Type", "application/json")
                .header("Accept", "application/json")
                .header("Authorization", str(accessToken));
    }

    public CompletableFuture<JSONObject> getLimits(String baseUrl, String clientId, String accessToken) {
        return supplyScopedAsync(baseUrl, clientId, () -> {
            try {
                JSONObject json = execute(authedBuilder(GOODWILL_BASE_URL + "/user/limits", accessToken).get().build());
                JSONObject result = json.optJSONObject("result");
                double cash = result != null ? result.optDouble("RMSLimit", result.optDouble("Balance", 0.0)) : 0.0;
                return new JSONObject().put("status", true).put("availablecash", String.valueOf(cash))
                        .put("data", result != null ? result : new JSONObject());
            } catch (Exception e) {
                return new JSONObject().put("status", false).put("availablecash", "0.0").put("error", e.getMessage());
            }
        });
    }

    public CompletableFuture<JSONObject> getPositions(String baseUrl, String clientId, String accessToken) {
        return supplyScopedAsync(baseUrl, clientId, () -> {
            try {
                JSONObject json = execute(authedBuilder(GOODWILL_BASE_URL + "/portfolio/positions", accessToken).get().build());
                JSONObject result = json.optJSONObject("result");
                JSONArray list = result != null ? result.optJSONArray("positionList") : new JSONArray();
                return new JSONObject().put("status", true).put("message", "SUCCESS")
                        .put("data", list != null ? list : new JSONArray());
            } catch (Exception e) {
                return new JSONObject().put("status", false).put("message", e.getMessage()).put("data", new JSONArray());
            }
        });
    }

    public CompletableFuture<JSONObject> getHoldings(String baseUrl, String clientId, String accessToken) {
        return supplyScopedAsync(baseUrl, clientId, () -> {
            try {
                JSONObject json = execute(authedBuilder(GOODWILL_BASE_URL + "/portfolio/holdings", accessToken).get().build());
                JSONObject result = json.optJSONObject("result");
                JSONArray list = result != null ? result.optJSONArray("holdingList") : new JSONArray();
                return new JSONObject().put("status", true).put("message", "SUCCESS")
                        .put("data", list != null ? list : new JSONArray());
            } catch (Exception e) {
                return new JSONObject().put("status", false).put("message", e.getMessage()).put("data", new JSONArray());
            }
        });
    }

    public CompletableFuture<JSONObject> getOrderHistory(String baseUrl, String clientId, String accessToken) {
        return supplyScopedAsync(baseUrl, clientId, () -> {
            try {
                JSONObject json = execute(authedBuilder(GOODWILL_BASE_URL + "/orders", accessToken).get().build());
                JSONObject result = json.optJSONObject("result");
                JSONArray list = result != null ? result.optJSONArray("orderList") : new JSONArray();
                return new JSONObject().put("status", true).put("message", "SUCCESS")
                        .put("data", list != null ? list : new JSONArray());
            } catch (Exception e) {
                return new JSONObject().put("status", false).put("message", e.getMessage()).put("data", new JSONArray());
            }
        });
    }

    public CompletableFuture<JSONObject> placeOrder(String baseUrl, Map<String, Object> orderPayload) {
        String cid = str(orderPayload.get("clientId"));
        return supplyScopedAsync(baseUrl, cid, () -> {
            String accessToken = str(orderPayload.get("accessToken"));
            JSONObject body = new JSONObject();
            body.put("exchangeSegment", str(orderPayload.getOrDefault("exchangeSegment", "NSE")));
            body.put("exchangeInstrumentID", str(orderPayload.get("exchangeInstrumentId")));
            body.put("productType", str(orderPayload.getOrDefault("productType", "CNC")));
            body.put("orderType", str(orderPayload.getOrDefault("orderType", "MARKET")));
            body.put("orderSide", str(orderPayload.get("orderSide")));
            body.put("timeInForce", str(orderPayload.getOrDefault("timeInForce", "DAY")));
            body.put("disclosedQuantity", orderPayload.getOrDefault("disclosedQuantity", 0));
            body.put("orderQuantity", orderPayload.get("orderQuantity"));
            body.put("limitPrice", orderPayload.getOrDefault("limitPrice", 0.0));
            body.put("stopPrice", orderPayload.getOrDefault("stopPrice", 0.0));
            body.put("orderUniqueIdentifier", str(orderPayload.getOrDefault("orderUniqueIdentifier", "PY-ORDER")));

            JSONObject json = execute(authedBuilder(GOODWILL_BASE_URL + "/orders", accessToken)
                    .post(RequestBody.create(body.toString(), JSON_MEDIA)).build());
            JSONObject result = json.optJSONObject("result");
            String orderId = result != null ? result.optString("AppOrderID", "") : "";
            return new JSONObject().put("status", true).put("orderId", orderId)
                    .put("message", "Goodwill order placed successfully");
        });
    }

    public CompletableFuture<JSONObject> modifyOrder(String baseUrl, Map<String, Object> orderPayload) {
        String cid = str(orderPayload.get("clientId"));
        return supplyScopedAsync(baseUrl, cid, () -> {
            String accessToken = str(orderPayload.get("accessToken"));
            String appOrderId = str(orderPayload.get("appOrderId"));
            JSONObject body = new JSONObject();
            body.put("appOrderID", appOrderId);
            if (orderPayload.get("orderQuantity") != null) body.put("modifiedOrderQuantity", orderPayload.get("orderQuantity"));
            if (orderPayload.get("limitPrice") != null) body.put("modifiedLimitPrice", orderPayload.get("limitPrice"));
            if (orderPayload.get("stopPrice") != null) body.put("modifiedStopPrice", orderPayload.get("stopPrice"));
            if (orderPayload.get("orderType") != null) body.put("modifiedOrderType", str(orderPayload.get("orderType")));

            JSONObject json = execute(authedBuilder(GOODWILL_BASE_URL + "/orders", accessToken)
                    .put(RequestBody.create(body.toString(), JSON_MEDIA)).build());
            JSONObject result = json.optJSONObject("result");
            return new JSONObject().put("status", true)
                    .put("orderId", result != null ? result.optString("AppOrderID", appOrderId) : appOrderId);
        });
    }

    public CompletableFuture<JSONObject> cancelOrder(String baseUrl, Map<String, Object> orderPayload) {
        String cid = str(orderPayload.get("clientId"));
        return supplyScopedAsync(baseUrl, cid, () -> {
            String accessToken = str(orderPayload.get("accessToken"));
            String appOrderId = str(orderPayload.get("appOrderId"));
            HttpUrl url = HttpUrl.parse(GOODWILL_BASE_URL + "/orders")
                    .newBuilder().addQueryParameter("appOrderID", appOrderId).build();
            JSONObject json = execute(authedBuilder(url.toString(), accessToken).delete().build());
            JSONObject result = json.optJSONObject("result");
            return new JSONObject().put("status", true)
                    .put("orderId", result != null ? result.optString("AppOrderID", appOrderId) : appOrderId);
        });
    }
}
