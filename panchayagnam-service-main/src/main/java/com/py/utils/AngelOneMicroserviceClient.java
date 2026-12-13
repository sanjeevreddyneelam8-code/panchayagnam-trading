package com.py.utils;

import com.py.brokers.angel.client.service.AngelOneApisService;
import com.py.brokers.angel.dto.AngelOneCancelOrderRequest;
import com.py.brokers.angel.dto.AngelOneConvertPositionRequest;
import com.py.brokers.angel.dto.AngelOneLoginRequest;
import com.py.brokers.angel.dto.AngelOneLtpRequest;
import com.py.brokers.angel.dto.AngelOneModifyOrderRequest;
import com.py.brokers.angel.dto.AngelOneOrderHistoryRequest;
import com.py.brokers.angel.dto.AngelOnePlaceOrderRequest;
import com.py.brokers.angel.dto.AngelOneRMSRequest;
import java.util.concurrent.CompletableFuture;
import org.json.JSONObject;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatusCode;
import org.springframework.http.MediaType;
import org.springframework.stereotype.Service;
import org.springframework.web.reactive.function.client.WebClient;

@Service
public class AngelOneMicroserviceClient {

    private final WebClient.Builder webClientBuilder;
    @Autowired
    private AngelOneApisService angelOneApisService;
    @Autowired(required = false)
    private com.py.ipconfig.service.BrokerProxyHttpService brokerProxyHttpService;
    private static final Logger log = LoggerFactory.getLogger(AngelOneMicroserviceClient.class);

    public AngelOneMicroserviceClient(WebClient.Builder webClientBuilder) {
        this.webClientBuilder = webClientBuilder;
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
                        : action.get());
    }

    private WebClient clientFor(String baseUrl) {
        return webClientBuilder
                .clone()
                .baseUrl(baseUrl)
                .defaultHeader(HttpHeaders.CONTENT_TYPE, MediaType.APPLICATION_JSON_VALUE)
                .codecs(configurer -> configurer
                .defaultCodecs()
                .maxInMemorySize(10 * 1024 * 1024))
                .build();
    }

    // ─── LOGIN ───────────────────────────────────────────────────────────────
    public JSONObject login(String baseUrl, String clientCode,
            String password, String totp, String apiKey) {
        log.info("AngelOne login request | baseUrl={} clientCode={}", baseUrl, clientCode);

        AngelOneLoginRequest request = new AngelOneLoginRequest();
        request.setClientCode(clientCode);
        request.setPassword(password);
        request.setTotp(totp);
        request.setApiKey(apiKey);

        return runScoped(baseUrl, clientCode, () -> angelOneApisService.login(request));
    }

    // ─── PLACE ORDER ─────────────────────────────────────────────────────────
    public CompletableFuture<JSONObject> placeOrder(
            String baseUrl, AngelOnePlaceOrderRequest request) {
        return placeOrder(baseUrl, null, request);
    }

    public CompletableFuture<JSONObject> placeOrder(
            String baseUrl, String clientId, AngelOnePlaceOrderRequest request) {
        log.info("AngelOne direct place order request | clientId={} symbol={} qty={} type={}",
                clientId, request.getTradingsymbol(),
                request.getQuantity(), request.getTransactiontype());

        return supplyScopedAsync(baseUrl, clientId, () -> angelOneApisService.placeOrder(request));
    }

    // ─── MODIFY ORDER ────────────────────────────────────────────────────────
    public CompletableFuture<JSONObject> modifyOrder(
            String baseUrl, AngelOneModifyOrderRequest request) {
        return modifyOrder(baseUrl, null, request);
    }

    public CompletableFuture<JSONObject> modifyOrder(
            String baseUrl, String clientId, AngelOneModifyOrderRequest request) {
        log.info("AngelOne direct modify order request | clientId={} orderId={} symbol={} qty={} price={}",
                clientId, request.getOrderId(), request.getTradingSymbol(),
                request.getQuantity(), request.getPrice());

        return supplyScopedAsync(baseUrl, clientId, () -> angelOneApisService.modifyOrder(request));
    }

    // ─── CANCEL ORDER ────────────────────────────────────────────────────────
    public CompletableFuture<JSONObject> cancelOrder(
            String baseUrl, AngelOneCancelOrderRequest request) {
        return cancelOrder(baseUrl, null, request);
    }

    public CompletableFuture<JSONObject> cancelOrder(
            String baseUrl, String clientId, AngelOneCancelOrderRequest request) {
        log.info("AngelOne direct cancel order request | clientId={} orderId={} variety={}",
                clientId, request.getOrderId(), request.getVariety());

        return supplyScopedAsync(baseUrl, clientId, () -> angelOneApisService.cancelOrder(request));
    }

    // ─── ORDER HISTORY ───────────────────────────────────────────────────────
    public CompletableFuture<JSONObject> getOrderHistory(String baseUrl,
            String apiKey, String accessToken) {
        return getOrderHistory(baseUrl, null, apiKey, accessToken);
    }

    public CompletableFuture<JSONObject> getOrderHistory(String baseUrl, String clientId,
            String apiKey, String accessToken) {
        log.info("AngelOne order history request | clientId={} baseUrl={}", clientId, baseUrl);

        AngelOneOrderHistoryRequest request = new AngelOneOrderHistoryRequest();
        request.setApiKey(apiKey);
        request.setAccessToken(accessToken);

        return supplyScopedAsync(baseUrl, clientId, () -> angelOneApisService.getOrderHistory(request));
    }

    // ─── RMS ─────────────────────────────────────────────────────────────────
    public CompletableFuture<JSONObject> getRMS(String baseUrl,
            String apiKey, String accessToken) {
        return getRMS(baseUrl, null, apiKey, accessToken);
    }

    public CompletableFuture<JSONObject> getRMS(String baseUrl, String clientId,
            String apiKey, String accessToken) {
        log.info("AngelOne RMS request | clientId={} baseUrl={}", clientId, baseUrl);

        AngelOneRMSRequest request = new AngelOneRMSRequest();
        request.setApiKey(apiKey);
        request.setAccessToken(accessToken);

        return supplyScopedAsync(baseUrl, clientId, () -> angelOneApisService.getRMS(request));
    }

    // ─── LTP ─────────────────────────────────────────────────────────────────
    public CompletableFuture<JSONObject> getLTP(String baseUrl,
            String apiKey, String accessToken,
            String exchange, String tradingSymbol, String symbolToken) {
        return getLTP(baseUrl, null, apiKey, accessToken, exchange, tradingSymbol, symbolToken);
    }

    public CompletableFuture<JSONObject> getLTP(String baseUrl, String clientId,
            String apiKey, String accessToken,
            String exchange, String tradingSymbol, String symbolToken) {
        log.info("AngelOne LTP request | clientId={} baseUrl={} exchange={} symbol={} token={}",
                clientId, baseUrl, exchange, tradingSymbol, symbolToken);

        AngelOneLtpRequest request = new AngelOneLtpRequest();
        request.setApiKey(apiKey);
        request.setAccessToken(accessToken);
        request.setExchange(exchange);
        request.setTradingSymbol(tradingSymbol);
        request.setSymbolToken(symbolToken);

        return supplyScopedAsync(baseUrl, clientId, () -> angelOneApisService.getLTP(request));
    }

    // ─── CONVERT POSITION ────────────────────────────────────────────────────
    public CompletableFuture<JSONObject> convertPosition(String baseUrl,
            AngelOneConvertPositionRequest request) {
        return convertPosition(baseUrl, null, request);
    }

    public CompletableFuture<JSONObject> convertPosition(String baseUrl, String clientId,
            AngelOneConvertPositionRequest request) {
        log.info("AngelOne direct convert position request | clientId={} symbol={} {} -> {}",
                clientId, request.getTradingsymbol(),
                request.getOldproducttype(), request.getNewproducttype());

        return supplyScopedAsync(baseUrl, clientId, () -> angelOneApisService.convertPosition(request));
    }
}
