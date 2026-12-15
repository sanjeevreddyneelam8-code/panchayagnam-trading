package com.py.brokers.angel.http;

import com.py.brokers.angel.exception.SmartAPIException;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.io.IOException;
import java.net.InetSocketAddress;
import java.net.Proxy;
import java.net.URI;
import java.util.concurrent.TimeUnit;
import okhttp3.Authenticator;
import okhttp3.Credentials;
import okhttp3.HttpUrl;
import org.json.JSONException;
import org.json.JSONObject;
import okhttp3.MediaType;
import okhttp3.OkHttpClient;
import okhttp3.Request;
import okhttp3.RequestBody;
import okhttp3.Response;
import okhttp3.Route;
import okhttp3.logging.HttpLoggingInterceptor;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;

/**
 *
 * @author abcom
 */
@Component
public class ApiRequestHandler {

    private OkHttpClient client;
    private OkHttpClient directClient;
    private String USER_AGENT = "javasmartapiconnect/3.0.0";
    private volatile boolean proxyConfigured = false;
    private static volatile boolean staticProxyBlocked = false;
    private static final Logger log = LoggerFactory.getLogger(ApiRequestHandler.class);

    public ApiRequestHandler() {
        OkHttpClient.Builder directBuilder = new OkHttpClient.Builder()
                .connectTimeout(15000, TimeUnit.MILLISECONDS)
                .readTimeout(20000, TimeUnit.MILLISECONDS);
        directClient = directBuilder.build();

        if (staticProxyBlocked) {
            client = directClient;
            return;
        }

        OkHttpClient.Builder proxyBuilder = new OkHttpClient.Builder()
                .connectTimeout(15000, TimeUnit.MILLISECONDS)
                .readTimeout(20000, TimeUnit.MILLISECONDS);
        configureStaticProxyIfPresent(proxyBuilder);
        client = proxyConfigured ? proxyBuilder.build() : directClient;
    }

    private void configureStaticProxyIfPresent(OkHttpClient.Builder builder) {
        String proxyUrl = firstNonBlank(
                System.getenv("BROKER_STATIC_PROXY_URL"),
                System.getenv("QUOTAGUARDSTATIC_URL"),
                System.getenv("FIXIE_URL"),
                System.getProperty("broker.static.proxy.url")
        );
        if (proxyUrl == null || proxyUrl.isBlank()) {
            return;
        }
        try {
            URI uri = URI.create(proxyUrl.trim());
            String host = uri.getHost();
            int port = uri.getPort() > 0 ? uri.getPort() : 9293;
            if (host == null || host.isBlank()) {
                log.warn("Invalid BROKER_STATIC_PROXY_URL (missing host): {}", proxyUrl);
                return;
            }
            builder.proxy(new Proxy(Proxy.Type.HTTP, new InetSocketAddress(host, port)));
            String userInfo = uri.getUserInfo();
            if (userInfo != null && userInfo.contains(":")) {
                int colon = userInfo.indexOf(':');
                String user = userInfo.substring(0, colon);
                String pass = userInfo.substring(colon + 1);
                String credential = Credentials.basic(user, pass);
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
            proxyConfigured = true;
            log.info("✅ Dedicated Static IP Proxy configured for Angel One API: {}:{}", host, port);
        } catch (Exception e) {
            log.error("Failed to configure dedicated static proxy: {}", e.getMessage());
        }
    }

    private String firstNonBlank(String... values) {
        for (String v : values) {
            if (v != null && !v.isBlank()) return v.trim();
        }
        return null;
    }

    public boolean isStaticProxyConfigured() {
        return proxyConfigured && !staticProxyBlocked;
    }

    private boolean isProxyFailure(Throwable e) {
        if (!proxyConfigured || e == null) return false;
        String msg = e.getMessage() != null ? e.getMessage().toLowerCase() : "";
        return msg.contains("connect: 403")
                || msg.contains("connect: 407")
                || msg.contains("connect: 502")
                || msg.contains("connect: 503")
                || msg.contains("proxy")
                || msg.contains("unexpected response code for connect");
    }

    private Response executeCall(Request request) throws IOException {
        OkHttpClient scopedClient = com.py.ipconfig.service.BrokerProxyHttpService.currentScopedClient();
        if (scopedClient != null) {
            try {
                return scopedClient.newCall(request).execute();
            } catch (IOException ex) {
                String msg = ex.getMessage() != null ? ex.getMessage().toLowerCase() : "";
                // Retry once on pre-connect timeouts/reset so slow proxy handshakes succeed without risk of duplicate writes
                if (msg.contains("connect timed out") || msg.contains("failed to connect") || msg.contains("connection reset")) {
                    log.warn("AngelOne proxy connect attempt failed ({}), retrying once...", ex.getMessage());
                    try {
                        Thread.sleep(400);
                    } catch (InterruptedException ie) {
                        Thread.currentThread().interrupt();
                    }
                    return scopedClient.newCall(request).execute();
                }
                throw ex;
            }
        }
        if (com.py.ipconfig.service.BrokerProxyHttpService.isStrictProxyActiveInCurrentScope()) {
            throw new IOException("Strict proxy required for this AngelOne connection — blocked unintended direct Hostinger IP call.");
        }
        if (proxyConfigured) {
            return client.newCall(request).execute();
        }
        return client.newCall(request).execute();
    }

    public JSONObject postRequest(String apiKey, String url, JSONObject params)
            throws IOException, JSONException, SmartAPIException {

        Request request = createPostRequest(apiKey, url, params);
        try {
            Response response = executeCall(request);
            String body = response.body() != null ? response.body().string() : "";
            String trimmed = body.trim();
            if (!trimmed.startsWith("{") && !trimmed.startsWith("[")) {
                if (response.code() == 429 || trimmed.toLowerCase().contains("exceeding access rate")) {
                    throw new SmartAPIException("AngelOne rate limit reached (Access denied because of exceeding access rate) — cooling down automatically; please wait 2-3 minutes before retrying", "AG429");
                }
                throw new SmartAPIException("AngelOne HTTP " + response.code() + ": " + (trimmed.length() > 160 ? trimmed.substring(0, 160) : trimmed), "AG" + response.code());
            }
            ObjectMapper objectMapper = new ObjectMapper();
            JsonNode jsonNode = objectMapper.readTree(body);
            if (jsonNode.get("status") == null) {
                log.error("Error in POST request. Request URL: {}, Request Headers: {}, Request Body: {},Response : {}",
                        url, request.headers(), params, body);
            }
            return new ApiResponseHandler().handle(response, body);
        } catch (Exception e) {
            log.error("Error in POST request. Request URL: {}, Request Headers: {}, Request Body: {},Response : {}",
                    url, request.headers(), params, e.getMessage());
            throw e;
        }

    }

    private String resolveClientPublicIp() {
        String scopedExit = com.py.ipconfig.service.BrokerProxyHttpService.currentScopedExitIp();
        if (scopedExit != null && scopedExit.matches("^\\d+\\.\\d+\\.\\d+\\.\\d+$")) {
            return scopedExit;
        }
        String ip = getPublicIp();
        if (ip != null && ip.matches("^\\d+\\.\\d+\\.\\d+\\.\\d+$")) {
            return ip;
        }
        return "200.97.177.140";
    }

    public Request createPostRequest(String apiKey, String url, JSONObject params) {
        try {

            MediaType JSON = MediaType.parse("application/json; charset=utf-8");
            RequestBody body = RequestBody.create(params.toString(), JSON);

            Request request = new Request.Builder().url(url).post(body)
                    .header("Content-Type", "application/json")
                    .header("Accept", "application/json")
                    .header("X-ClientLocalIP", "192.168.1.1")
                    .header("X-ClientPublicIP", resolveClientPublicIp())
                    .header("X-MACAddress", "00:00:00:00:00:00")
                    .header("X-PrivateKey", apiKey)
                    .header("X-UserType", "USER")
                    .header("X-SourceID", "WEB").build();
            return request;
        } catch (Exception e) {
            log.error("Exception in createPostRequest: {}", e.getMessage());
            return null;
        }
    }

    public JSONObject getRequest(String apiKey, String url, String accessToken)
            throws IOException, SmartAPIException, JSONException {
        Request request = createGetRequest(apiKey, url, accessToken);
        try {
            Response response = executeCall(request);
            String body = response.body() != null ? response.body().string() : "";
            String trimmed = body.trim();
            if (!trimmed.startsWith("{") && !trimmed.startsWith("[")) {
                if (response.code() == 429 || trimmed.toLowerCase().contains("exceeding access rate")) {
                    throw new SmartAPIException("AngelOne rate limit reached (Access denied because of exceeding access rate) — cooling down automatically; please wait 2-3 minutes before retrying", "AG429");
                }
                throw new SmartAPIException("AngelOne HTTP " + response.code() + ": " + (trimmed.length() > 160 ? trimmed.substring(0, 160) : trimmed), "AG" + response.code());
            }
            ObjectMapper objectMapper = new ObjectMapper();
            JsonNode jsonNode = objectMapper.readTree(body);
            if (jsonNode.get("status") == null) {
                log.error("Error in GET request. Request URL: {}, Request Headers: {},Response : {}",
                        url, request.headers(), body);
            }
            return new ApiResponseHandler().handle(response, body);
        } catch (Exception e) {
            log.error("Error in GET request. Request URL: {}, Request Headers: {},Response : {}",
                    url, request.headers(), e.getMessage());
            throw e;
        }
    }

    public Request createGetRequest(String apiKey, String url, String accessToken) throws IOException {

        HttpUrl.Builder httpBuilder = HttpUrl.parse(url).newBuilder();
        return new Request.Builder().url(httpBuilder.build()).header("User-Agent", USER_AGENT)
                .header("Authorization", "Bearer " + accessToken)
                .header("Content-Type", "application/json")
                .header("Accept", "application/json")
                .header("X-ClientLocalIP", "192.168.1.1")
                .header("X-ClientPublicIP", resolveClientPublicIp())
                .header("X-MACAddress", "00:00:00:00:00:00")
                .header("X-PrivateKey", apiKey)
                .header("X-UserType", "USER")
                .header("X-SourceID", "WEB").build();
    }

    private volatile String cachedPublicIp = null;

    public String getPublicIp() {
        if (cachedPublicIp == null || "unknown".equals(cachedPublicIp)) {
            try {
                Request ipRequest = new Request.Builder()
                        .url("https://api.ipify.org")
                        .build();
                Response ipResponse = executeCall(ipRequest);
                cachedPublicIp = ipResponse.body().string().trim();
                log.info("Public IP resolved and cached (proxy={}): {}", isStaticProxyConfigured(), cachedPublicIp);
            } catch (Exception e) {
                log.warn("Could not fetch public IP: {}", e.getMessage());
                cachedPublicIp = "unknown";
            }
        }
        return cachedPublicIp;
    }

    public JSONObject postRequest(String apiKey, String url, JSONObject params, String accessToken)
            throws IOException, SmartAPIException, JSONException {
        Request request = createPostRequest(apiKey, url, params, accessToken);

        log.info("API call outgoing | publicIp={} targetUrl={}", getPublicIp(), url);

        try {
            Response response = executeCall(request);
            String body = response.body() != null ? response.body().string() : "";
            String trimmed = body.trim();
            if (!trimmed.startsWith("{") && !trimmed.startsWith("[")) {
                if (response.code() == 429 || trimmed.toLowerCase().contains("exceeding access rate")) {
                    throw new SmartAPIException("AngelOne rate limit reached (Access denied because of exceeding access rate) — cooling down automatically; please wait 2-3 minutes before retrying", "AG429");
                }
                throw new SmartAPIException("AngelOne HTTP " + response.code() + ": " + (trimmed.length() > 160 ? trimmed.substring(0, 160) : trimmed), "AG" + response.code());
            }
            ObjectMapper objectMapper = new ObjectMapper();
            JsonNode jsonNode = objectMapper.readTree(body);
            if (jsonNode.get("status") == null) {
                log.error("Error in POST request. Request URL: {}, Request Headers: {}, Request Body: {}, Response: {}",
                        url, request.headers(), params, body);
            }
            return new ApiResponseHandler().handle(response, body);
        } catch (Exception e) {
            log.error("Error in POST request. Request URL: {}, Request Headers: {}, Request Body: {}, Response: {}",
                    url, request.headers(), params, e.getMessage());
            throw e;
        }
    }

    public Request createPostRequest(String apiKey, String url, JSONObject params, String accessToken) {
        try {

            MediaType JSON = MediaType.parse("application/json; charset=utf-8");
            RequestBody body = RequestBody.create(params.toString(), JSON);

            String privateKey = apiKey;

            Request request = new Request.Builder().url(url).post(body)
                    .header("Authorization", "Bearer " + accessToken)
                    .header("Content-Type", "application/json")
                    .header("Accept", "application/json")
                    .header("X-ClientLocalIP", "192.168.1.1")
                    .header("X-ClientPublicIP", resolveClientPublicIp())
                    .header("X-MACAddress", "00:00:00:00:00:00")
                    .header("X-PrivateKey", apiKey)
                    .header("X-UserType", "USER")
                    .header("X-SourceID", "WEB").build();
            return request;
        } catch (Exception e) {
            log.error(e.getMessage());
            return null;
        }
    }

    public String postRequestJSONObject(String apiKey, String url, JSONObject params, String accessToken)
            throws IOException, SmartAPIException, JSONException {
        Request request = createPostRequest(apiKey, url, params, accessToken);
        try {
            Response response = executeCall(request);
            String body = response.body().string();
            ObjectMapper objectMapper = new ObjectMapper();
            JsonNode jsonNode = objectMapper.readTree(body);
            if (jsonNode.get("status") == null) {
                log.error("Error in POST request. Request URL: {}, Request Headers: {}, Request Body: {},Response : {}",
                        url, request.headers(), params, body);
            }
            return new ApiResponseHandler().handler(response, body);
        } catch (Exception e) {
            log.error("Error in POST request. Request URL: {}, Request Headers: {}, Request Body: {},Response : {}",
                    url, request.headers(), params, e.getMessage());
            throw e;
        }
    }
}
