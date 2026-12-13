package com.py.utils;

import com.py.brokers.motilal.MotilalBrokerService;
import com.py.brokers.motilal.dto.MotilalBaseRequest;
import com.py.brokers.motilal.dto.MotilalCancelOrderRequest;
import com.py.brokers.motilal.dto.MotilalConvertPositionRequest;
import com.py.brokers.motilal.dto.MotilalLoginRequest;
import com.py.brokers.motilal.dto.MotilalLtpRequest;
import com.py.brokers.motilal.dto.MotilalModifyOrderRequest;
import com.py.brokers.motilal.dto.MotilalPlaceOrderRequest;
import com.py.brokers.motilal.dto.MotilalTokenRequest;
import org.json.JSONObject;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import org.springframework.web.reactive.function.client.WebClient;

import java.util.concurrent.CompletableFuture;
import java.util.concurrent.ExecutorService;

@Service
public class MotilalMicroserviceClient {

    private static final Logger log = LoggerFactory.getLogger(MotilalMicroserviceClient.class);

    @Autowired
    private MotilalBrokerService motilalBrokerService;

    @Autowired
    private ExecutorService rmsExecutor;

    @Autowired(required = false)
    private com.py.ipconfig.service.BrokerProxyHttpService brokerProxyHttpService;

    public MotilalMicroserviceClient(WebClient.Builder webClientBuilder) {
    }

    private <T> T runScoped(String baseUrl, String clientId, java.util.function.Supplier<T> action) {
        return brokerProxyHttpService != null
                ? brokerProxyHttpService.runWithProxyContext(baseUrl, clientId, action)
                : action.get();
    }

    private <T> CompletableFuture<T> supplyScopedAsync(String baseUrl, String clientId, java.util.function.Supplier<T> action) {
        final var ctx = (clientId != null && !clientId.isBlank())
                ? (brokerProxyHttpService != null ? brokerProxyHttpService.resolveContext(baseUrl, clientId) : null)
                : (com.py.ipconfig.service.BrokerProxyHttpService.currentContext() != null
                    ? com.py.ipconfig.service.BrokerProxyHttpService.currentContext()
                    : (brokerProxyHttpService != null ? brokerProxyHttpService.resolveContext(baseUrl, null) : null));
        return CompletableFuture.supplyAsync(() ->
                brokerProxyHttpService != null && ctx != null
                        ? brokerProxyHttpService.runWithExplicitContext(ctx, action)
                        : action.get(), rmsExecutor);
    }

    // ─── LOGIN — blocking (called during login flow) ──────────────────────────
    public JSONObject login(String baseUrl, String userId, String hashedPassword,
            String twoFa, String totp,
            String apiKey, String apiSecret, String vendorInfo) {

        log.info("Motilal login | userId={}", userId);

        MotilalLoginRequest request = new MotilalLoginRequest();
        request.setUserId(userId);
        request.setHashedPassword(hashedPassword);
        request.setTwoFa(twoFa);
        request.setTotp(totp);
        request.setApiKey(apiKey);
        request.setApiSecret(apiSecret);
        request.setVendorInfo(vendorInfo);

        long start = System.currentTimeMillis();
        JSONObject response = runScoped(baseUrl, userId, () -> motilalBrokerService.login(request));
        log.info("Motilal login SUCCESS | userId={} durationMs={}", userId, System.currentTimeMillis() - start);
        return response;
    }

    // ─── GET ACCESS TOKEN — blocking (called during login flow) ──────────────
    public JSONObject getAccessToken(String baseUrl, String authToken,
            String apiKey, String apiSecret, String vendorInfo) {
        return getAccessToken(baseUrl, null, authToken, apiKey, apiSecret, vendorInfo);
    }

    public JSONObject getAccessToken(String baseUrl, String clientId, String authToken,
            String apiKey, String apiSecret, String vendorInfo) {

        log.info("Motilal getAccessToken initiated | clientId={}", clientId);

        MotilalTokenRequest request = new MotilalTokenRequest();
        request.setAuthToken(authToken);
        request.setApiKey(apiKey);
        request.setApiSecret(apiSecret);
        request.setVendorInfo(vendorInfo);

        long start = System.currentTimeMillis();
        JSONObject response = runScoped(baseUrl, clientId, () -> motilalBrokerService.getAccessToken(request));
        log.info("Motilal getAccessToken SUCCESS | clientId={} durationMs={}", clientId, System.currentTimeMillis() - start);
        return response;
    }

    // ─── RMS — async with rmsExecutor (parallel fetch across accounts) ────────
    public CompletableFuture<JSONObject> getRMS(String baseUrl,
            String apiKey, String apiSecret,
            String vendorInfo, String authToken, String accessToken) {
        return getRMS(baseUrl, null, apiKey, apiSecret, vendorInfo, authToken, accessToken);
    }

    public CompletableFuture<JSONObject> getRMS(String baseUrl, String clientId,
            String apiKey, String apiSecret,
            String vendorInfo, String authToken, String accessToken) {

        log.info("Motilal RMS initiated | clientId={}", clientId);

        MotilalBaseRequest request = new MotilalBaseRequest();
        request.setApiKey(apiKey);
        request.setApiSecret(apiSecret);
        request.setVendorInfo(vendorInfo);
        request.setAuthToken(authToken);
        request.setAccessToken(accessToken);

        return supplyScopedAsync(baseUrl, clientId, () -> {
            long start = System.currentTimeMillis();
            JSONObject result = motilalBrokerService.getRMS(request);
            log.info("Motilal RMS SUCCESS | clientId={} durationMs={}", clientId, System.currentTimeMillis() - start);
            return result;
        });
    }

    // ─── ORDER HISTORY — async with rmsExecutor ───────────────────────────────
    public CompletableFuture<JSONObject> getOrderHistory(String baseUrl,
            String apiKey, String apiSecret,
            String vendorInfo, String authToken, String accessToken) {
        return getOrderHistory(baseUrl, null, apiKey, apiSecret, vendorInfo, authToken, accessToken);
    }

    public CompletableFuture<JSONObject> getOrderHistory(String baseUrl, String clientId,
            String apiKey, String apiSecret,
            String vendorInfo, String authToken, String accessToken) {

        log.info("Motilal order history initiated | clientId={}", clientId);

        MotilalBaseRequest request = new MotilalBaseRequest();
        request.setApiKey(apiKey);
        request.setApiSecret(apiSecret);
        request.setVendorInfo(vendorInfo);
        request.setAuthToken(authToken);
        request.setAccessToken(accessToken);

        return supplyScopedAsync(baseUrl, clientId, () -> {
            long start = System.currentTimeMillis();
            JSONObject result = motilalBrokerService.getOrderBook(request);
            log.info("Motilal order history SUCCESS | clientId={} durationMs={}", clientId, System.currentTimeMillis() - start);
            return result;
        });
    }

    // ─── LTP — blocking (called inline during order placement) ───────────────
    public JSONObject getLtp(String baseUrl,
            String apiKey, String apiSecret, String vendorInfo,
            String authToken, String accessToken,
            String exchange, long scripCode) {
        return getLtp(baseUrl, null, apiKey, apiSecret, vendorInfo, authToken, accessToken, exchange, scripCode);
    }

    public JSONObject getLtp(String baseUrl, String clientId,
            String apiKey, String apiSecret, String vendorInfo,
            String authToken, String accessToken,
            String exchange, long scripCode) {

        log.info("Motilal LTP initiated | clientId={} exchange={} scripCode={}", clientId, exchange, scripCode);

        MotilalLtpRequest request = new MotilalLtpRequest();
        request.setApiKey(apiKey);
        request.setApiSecret(apiSecret);
        request.setVendorInfo(vendorInfo);
        request.setAuthToken(authToken);
        request.setAccessToken(accessToken);
        request.setExchange(exchange);
        request.setScripCode(scripCode);

        long start = System.currentTimeMillis();
        JSONObject result = runScoped(baseUrl, clientId, () -> motilalBrokerService.getLtp(request));
        log.info("Motilal LTP SUCCESS | clientId={} exchange={} scripCode={} ltp={} durationMs={}",
                clientId, exchange, scripCode,
                result != null ? result.optDouble("ltp", 0) : "null",
                System.currentTimeMillis() - start);
        return result;
    }

    // ─── PLACE ORDER — direct in-process call ─────────────────────────────────
    public CompletableFuture<JSONObject> placeOrder(String baseUrl,
            MotilalPlaceOrderRequest request) {
        return placeOrder(baseUrl, null, request);
    }

    public CompletableFuture<JSONObject> placeOrder(String baseUrl, String clientId,
            MotilalPlaceOrderRequest request) {

        log.info("Motilal place order | clientId={} exchange={} token={} side={}",
                clientId, request.getExchange(), request.getSymbolToken(), request.getBuyOrSell());

        return supplyScopedAsync(baseUrl, clientId, () -> {
            long start = System.currentTimeMillis();
            JSONObject json = motilalBrokerService.placeOrder(request);
            log.info("Motilal place order SUCCESS | clientId={} uniqueOrderId={} durationMs={}",
                    clientId, json.optString("uniqueorderid"), System.currentTimeMillis() - start);
            return json;
        });
    }

    // ─── MODIFY ORDER — direct in-process call ────────────────────────────────
    public CompletableFuture<JSONObject> modifyOrder(String baseUrl,
            MotilalModifyOrderRequest request) {
        return modifyOrder(baseUrl, null, request);
    }

    public CompletableFuture<JSONObject> modifyOrder(String baseUrl, String clientId,
            MotilalModifyOrderRequest request) {

        log.info("Motilal modify order | clientId={} uniqueOrderId={}", clientId, request.getUniqueOrderId());

        return supplyScopedAsync(baseUrl, clientId, () -> {
            long start = System.currentTimeMillis();
            JSONObject json = motilalBrokerService.modifyOrder(request);
            log.info("Motilal modify order SUCCESS | clientId={} uniqueOrderId={} durationMs={}",
                    clientId, json.optString("uniqueorderid"), System.currentTimeMillis() - start);
            return json;
        });
    }

    // ─── CANCEL ORDER — direct in-process call ────────────────────────────────
    public CompletableFuture<JSONObject> cancelOrder(String baseUrl,
            MotilalCancelOrderRequest request) {
        return cancelOrder(baseUrl, null, request);
    }

    public CompletableFuture<JSONObject> cancelOrder(String baseUrl, String clientId,
            MotilalCancelOrderRequest request) {

        log.info("Motilal cancel order | clientId={} uniqueOrderId={}", clientId, request.getUniqueOrderId());

        return supplyScopedAsync(baseUrl, clientId, () -> {
            long start = System.currentTimeMillis();
            JSONObject json = motilalBrokerService.cancelOrder(request);
            log.info("Motilal cancel order SUCCESS | clientId={} uniqueOrderId={} durationMs={}",
                    clientId, json.optString("uniqueorderid"), System.currentTimeMillis() - start);
            return json;
        });
    }

    // ─── CONVERT POSITION — direct in-process call ────────────────────────────
    public CompletableFuture<JSONObject> convertPosition(String baseUrl,
            MotilalConvertPositionRequest request) {
        return convertPosition(baseUrl, null, request);
    }

    public CompletableFuture<JSONObject> convertPosition(String baseUrl, String clientId,
            MotilalConvertPositionRequest request) {

        log.info("Motilal convert position | clientId={} exchange={} scripcode={} {} -> {}",
                clientId, request.getExchange(), request.getScripcode(),
                request.getOldproduct(), request.getNewproduct());

        return supplyScopedAsync(baseUrl, clientId, () -> {
            long start = System.currentTimeMillis();
            JSONObject json = motilalBrokerService.convertPosition(request);
            log.info("Motilal convert position SUCCESS | clientId={} exchange={} scripcode={} durationMs={}",
                    clientId, request.getExchange(), request.getScripcode(),
                    System.currentTimeMillis() - start);
            return json;
        });
    }
}
