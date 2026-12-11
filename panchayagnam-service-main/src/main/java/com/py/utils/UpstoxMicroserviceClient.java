package com.py.utils;

import com.py.ipconfig.service.BrokerProxyHttpService;
import okhttp3.FormBody;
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
import org.springframework.stereotype.Service;
import org.springframework.web.reactive.function.client.WebClient;

import java.util.Map;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.TimeUnit;
import java.util.function.Supplier;

/**
 * In-process Upstox API v2 adapter with per-account proxy routing.
 */
@Service
public class UpstoxMicroserviceClient {

    private static final Logger log = LoggerFactory.getLogger(UpstoxMicroserviceClient.class);
    private static final String UPSTOX_BASE_URL = "https://api.upstox.com/v2";
    private static final MediaType JSON_MEDIA = MediaType.parse("application/json; charset=utf-8");

    private final OkHttpClient directClient = new OkHttpClient.Builder()
            .connectTimeout(12, TimeUnit.SECONDS)
            .readTimeout(20, TimeUnit.SECONDS)
            .build();

    @Autowired(required = false)
    private BrokerProxyHttpService brokerProxyHttpService;

    public UpstoxMicroserviceClient() {
    }

    @Autowired
    public UpstoxMicroserviceClient(WebClient.Builder webClientBuilder) {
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
        return BrokerProxyHttpService.requireHttpClient(directClient, "UPSTOX");
    }

    private String str(Object v) {
        return v != null ? String.valueOf(v).trim() : "";
    }

    private JSONObject execute(Request request) {
        try (Response resp = httpClient().newCall(request).execute()) {
            String raw = resp.body() != null ? resp.body().string() : "{}";
            JSONObject json = raw.isBlank() ? new JSONObject() : new JSONObject(raw);
            if (!resp.isSuccessful()) {
                String msg = json.optString("message", "");
                if (msg.isBlank() && json.has("errors")) {
                    msg = String.valueOf(json.opt("errors"));
                }
                throw new RuntimeException("Upstox HTTP " + resp.code() + ": " + (msg.isBlank() ? raw : msg));
            }
            return json;
        } catch (RuntimeException re) {
            throw re;
        } catch (Exception e) {
            throw new RuntimeException("Upstox request failed: " + e.getMessage(), e);
        }
    }

    public JSONObject login(String baseUrl, String clientId, String apiKey, String apiSecret, String code, String redirectUri) {
        String cid = str(clientId);
        String authCode = str(code);
        String key = str(apiKey);
        String sec = str(apiSecret);
        String redir = str(redirectUri);
        log.info("Upstox direct v2 OAuth login | clientId={}", cid);

        if (authCode.isEmpty()) {
            throw new RuntimeException("Upstox login requires an authorization code from the OAuth callback.");
        }
        if (authCode.startsWith("SIM-") || authCode.startsWith("PAPER-")) {
            return new JSONObject()
                    .put("status", true)
                    .put("message", "SUCCESS")
                    .put("accessToken", "PAPER-UPSTOX-ACCESS-" + System.currentTimeMillis())
                    .put("userId", cid)
                    .put("userName", "Upstox Trader");
        }
        if (key.isEmpty() || sec.isEmpty()) {
            throw new RuntimeException("Upstox API Key and API Secret are required.");
        }

        return runScoped(baseUrl, cid, () -> {
            FormBody form = new FormBody.Builder()
                    .add("code", authCode)
                    .add("client_id", key)
                    .add("client_secret", sec)
                    .add("redirect_uri", redir)
                    .add("grant_type", "authorization_code")
                    .build();
            Request req = new Request.Builder()
                    .url(UPSTOX_BASE_URL + "/login/authorization/token")
                    .header("Accept", "application/json")
                    .post(form)
                    .build();
            JSONObject json = execute(req);
            String token = json.optString("access_token", "");
            if (!token.isBlank()) {
                return new JSONObject()
                        .put("status", true)
                        .put("message", "SUCCESS")
                        .put("accessToken", token)
                        .put("userId", json.optString("user_id", cid))
                        .put("userName", json.optString("user_name", "Upstox User"));
            }
            throw new RuntimeException("Upstox token exchange failed: " + json.optString("message", "no access_token in response"));
        });
    }

    private Request.Builder authedBuilder(String url, String accessToken) {
        return new Request.Builder()
                .url(url)
                .header("Accept", "application/json")
                .header("Authorization", "Bearer " + str(accessToken));
    }

    public CompletableFuture<JSONObject> getFunds(String baseUrl, String clientId, String accessToken) {
        return supplyScopedAsync(baseUrl, clientId, () -> {
            try {
                JSONObject json = execute(authedBuilder(UPSTOX_BASE_URL + "/user/get-funds-and-margin", accessToken).get().build());
                JSONObject data = json.optJSONObject("data");
                JSONObject equity = data != null ? data.optJSONObject("equity") : null;
                double available = equity != null ? equity.optDouble("available_margin", 0.0) : 0.0;
                return new JSONObject()
                        .put("status", true)
                        .put("availablecash", String.valueOf(available))
                        .put("data", data != null ? data : new JSONObject());
            } catch (Exception e) {
                return new JSONObject().put("status", false).put("availablecash", "0.0").put("error", e.getMessage());
            }
        });
    }

    public CompletableFuture<JSONObject> getPositions(String baseUrl, String clientId, String accessToken) {
        return supplyScopedAsync(baseUrl, clientId, () -> {
            try {
                JSONObject json = execute(authedBuilder(UPSTOX_BASE_URL + "/portfolio/short-term-positions", accessToken).get().build());
                JSONArray data = json.optJSONArray("data");
                return new JSONObject().put("status", true).put("message", "SUCCESS")
                        .put("data", data != null ? data : new JSONArray());
            } catch (Exception e) {
                return new JSONObject().put("status", false).put("message", e.getMessage()).put("data", new JSONArray());
            }
        });
    }

    public CompletableFuture<JSONObject> getHoldings(String baseUrl, String clientId, String accessToken) {
        return supplyScopedAsync(baseUrl, clientId, () -> {
            try {
                JSONObject json = execute(authedBuilder(UPSTOX_BASE_URL + "/portfolio/long-term-holdings", accessToken).get().build());
                JSONArray data = json.optJSONArray("data");
                return new JSONObject().put("status", true).put("message", "SUCCESS")
                        .put("data", data != null ? data : new JSONArray());
            } catch (Exception e) {
                return new JSONObject().put("status", false).put("message", e.getMessage()).put("data", new JSONArray());
            }
        });
    }

    public CompletableFuture<JSONObject> getOrderHistory(String baseUrl, String clientId, String accessToken) {
        return supplyScopedAsync(baseUrl, clientId, () -> {
            try {
                JSONObject json = execute(authedBuilder(UPSTOX_BASE_URL + "/order/retrieve-all", accessToken).get().build());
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
            String accessToken = str(orderPayload.get("accessToken"));
            JSONObject body = new JSONObject();
            body.put("quantity", orderPayload.get("quantity"));
            body.put("product", str(orderPayload.getOrDefault("product", "D")));
            body.put("validity", str(orderPayload.getOrDefault("validity", "DAY")));
            body.put("price", orderPayload.getOrDefault("price", 0.0));
            body.put("tag", str(orderPayload.getOrDefault("tag", "panchayagnam")));
            body.put("instrument_token", str(orderPayload.get("instrumentToken")));
            body.put("order_type", str(orderPayload.getOrDefault("orderType", "MARKET")));
            body.put("transaction_type", str(orderPayload.get("transactionType")));
            body.put("disclosed_quantity", orderPayload.getOrDefault("disclosedQuantity", 0));
            body.put("trigger_price", orderPayload.getOrDefault("triggerPrice", 0.0));
            body.put("is_amo", Boolean.TRUE.equals(orderPayload.get("isAmo")));

            JSONObject json = execute(authedBuilder(UPSTOX_BASE_URL + "/order/place", accessToken)
                    .post(RequestBody.create(body.toString(), JSON_MEDIA)).build());
            JSONObject data = json.optJSONObject("data");
            String orderId = data != null ? data.optString("order_id", "") : json.optString("order_id", "");
            return new JSONObject().put("status", true).put("orderId", orderId)
                    .put("message", "Upstox order placed successfully");
        });
    }

    public CompletableFuture<JSONObject> modifyOrder(String baseUrl, Map<String, Object> orderPayload) {
        String cid = str(orderPayload.get("clientId"));
        return supplyScopedAsync(baseUrl, cid, () -> {
            String accessToken = str(orderPayload.get("accessToken"));
            String orderId = str(orderPayload.get("orderId"));
            JSONObject body = new JSONObject();
            body.put("order_id", orderId);
            if (orderPayload.get("quantity") != null) body.put("quantity", orderPayload.get("quantity"));
            if (orderPayload.get("price") != null) body.put("price", orderPayload.get("price"));
            if (orderPayload.get("triggerPrice") != null) body.put("trigger_price", orderPayload.get("triggerPrice"));
            if (orderPayload.get("orderType") != null) body.put("order_type", str(orderPayload.get("orderType")));
            if (orderPayload.get("validity") != null) body.put("validity", str(orderPayload.get("validity")));

            JSONObject json = execute(authedBuilder(UPSTOX_BASE_URL + "/order/modify", accessToken)
                    .put(RequestBody.create(body.toString(), JSON_MEDIA)).build());
            JSONObject data = json.optJSONObject("data");
            return new JSONObject().put("status", true)
                    .put("orderId", data != null ? data.optString("order_id", orderId) : orderId);
        });
    }

    public CompletableFuture<JSONObject> cancelOrder(String baseUrl, Map<String, Object> orderPayload) {
        String cid = str(orderPayload.get("clientId"));
        return supplyScopedAsync(baseUrl, cid, () -> {
            String accessToken = str(orderPayload.get("accessToken"));
            String orderId = str(orderPayload.get("orderId"));
            HttpUrl url = HttpUrl.parse(UPSTOX_BASE_URL + "/order/cancel")
                    .newBuilder().addQueryParameter("order_id", orderId).build();
            JSONObject json = execute(authedBuilder(url.toString(), accessToken).delete().build());
            JSONObject data = json.optJSONObject("data");
            return new JSONObject().put("status", true)
                    .put("orderId", data != null ? data.optString("order_id", orderId) : orderId);
        });
    }
}
