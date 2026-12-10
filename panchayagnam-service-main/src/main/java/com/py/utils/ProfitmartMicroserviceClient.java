package com.py.utils;

import com.py.brokers.noren.NorenOmsBrokerService;
import com.py.common.enums.BrokerType;
import org.json.JSONArray;
import org.json.JSONObject;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import org.springframework.web.reactive.function.client.WebClient;

import java.util.concurrent.CompletableFuture;

/**
 * Unified client for Profitmart and other NorenOMS brokers (Shoonya, Flattrade).
 * Routes directly to the official Noren HTTPS gateways via NorenOmsBrokerService.
 */
@Service
public class ProfitmartMicroserviceClient {

    private static final Logger log = LoggerFactory.getLogger(ProfitmartMicroserviceClient.class);

    @Autowired
    private NorenOmsBrokerService norenOmsBrokerService;

    @Autowired(required = false)
    private com.py.ipconfig.service.BrokerProxyHttpService brokerProxyHttpService;

    public ProfitmartMicroserviceClient(WebClient.Builder webClientBuilder) {
    }

    private <T> T runScoped(String baseUrl, String clientId, java.util.function.Supplier<T> action) {
        return brokerProxyHttpService != null
                ? brokerProxyHttpService.runWithProxyContext(baseUrl, clientId, action)
                : action.get();
    }

    private <T> CompletableFuture<T> supplyScopedAsync(String baseUrl, String clientId, java.util.function.Supplier<T> action) {
        final var ctx = brokerProxyHttpService != null
                ? brokerProxyHttpService.resolveContext(baseUrl, clientId)
                : null;
        return CompletableFuture.supplyAsync(() ->
                brokerProxyHttpService != null && ctx != null
                        ? brokerProxyHttpService.runWithExplicitContext(ctx, action)
                        : action.get());
    }

    // ─── LOGIN ───────────────────────────────────────────────────────────────
    public JSONObject login(String baseUrl, String userId, String code, String checksum) {
        return runScoped(baseUrl, userId, () -> norenOmsBrokerService.exchangeAuthCode(BrokerType.PROFITMART, userId, code, checksum));
    }

    public JSONObject login(String baseUrl, String code, String checksum) {
        return runScoped(baseUrl, null, () -> norenOmsBrokerService.exchangeAuthCode(BrokerType.PROFITMART, null, code, checksum));
    }

    public JSONObject login(BrokerType brokerType, String userId, String code, String checksum) {
        log.info("{} OAuth code exchange | userId={}", brokerType, userId);
        return runScoped(null, userId, () -> norenOmsBrokerService.exchangeAuthCode(brokerType, userId, code, checksum));
    }

    public JSONObject loginWithCredentials(String baseUrl, String userId, String password,
                                           String twoFa, String vendorCode, String apiSecret, String imei) {
        return runScoped(baseUrl, userId, () -> norenOmsBrokerService.quickAuth(
                BrokerType.PROFITMART, userId, password, twoFa, vendorCode, apiSecret, imei));
    }

    public JSONObject loginWithCredentials(BrokerType brokerType, String userId, String password,
                                           String twoFa, String vendorCode, String apiSecret, String imei) {
        log.info("{} direct QuickAuth login | userId={}", brokerType, userId);
        return runScoped(null, userId, () -> norenOmsBrokerService.quickAuth(
                brokerType, userId, password, twoFa, vendorCode, apiSecret, imei));
    }

    public JSONObject flattradeExchangeToken(String apiKey, String apiSecret, String requestCode) {
        return runScoped(null, null, () -> norenOmsBrokerService.flattradeExchangeToken(apiKey, apiSecret, requestCode));
    }

    // ─── PLACE ORDER ─────────────────────────────────────────────────────────
    public CompletableFuture<JSONObject> placeOrder(
            String baseUrl, String userId, String susertoken,
            String exchange, String tradingSymbol, String tranType,
            int quantity, int discloseQty, String priceType, double price,
            Double triggerPrice, String productType, String retention,
            String remarks, String amo) {
        return supplyScopedAsync(baseUrl, userId, () ->
                norenOmsBrokerService.placeOrder(BrokerType.PROFITMART, userId, susertoken, exchange, tradingSymbol,
                        tranType, quantity, discloseQty, priceType, price, triggerPrice, productType, retention, remarks, amo));
    }

    public CompletableFuture<JSONObject> placeOrder(
            BrokerType brokerType, String userId, String susertoken,
            String exchange, String tradingSymbol, String tranType,
            int quantity, int discloseQty, String priceType, double price,
            Double triggerPrice, String productType, String retention,
            String remarks, String amo) {
        return supplyScopedAsync(null, userId, () ->
                norenOmsBrokerService.placeOrder(brokerType, userId, susertoken, exchange, tradingSymbol,
                        tranType, quantity, discloseQty, priceType, price, triggerPrice, productType, retention, remarks, amo));
    }

    // ─── MODIFY ORDER ────────────────────────────────────────────────────────
    public CompletableFuture<JSONObject> modifyOrder(
            String baseUrl, String userId, String susertoken, String orderNo, String exchange,
            String tradingSymbol, int newQuantity, String newPriceType,
            double newPrice, Double newTriggerPrice, String retention, String amo) {
        return supplyScopedAsync(baseUrl, userId, () ->
                norenOmsBrokerService.modifyOrder(BrokerType.PROFITMART, userId, susertoken, orderNo, exchange, tradingSymbol,
                        newQuantity, newPriceType, newPrice, newTriggerPrice, retention, amo));
    }

    public CompletableFuture<JSONObject> modifyOrder(
            BrokerType brokerType, String userId, String susertoken, String orderNo, String exchange,
            String tradingSymbol, int newQuantity, String newPriceType,
            double newPrice, Double newTriggerPrice, String retention, String amo) {
        return supplyScopedAsync(null, userId, () ->
                norenOmsBrokerService.modifyOrder(brokerType, userId, susertoken, orderNo, exchange, tradingSymbol,
                        newQuantity, newPriceType, newPrice, newTriggerPrice, retention, amo));
    }

    // ─── CANCEL ORDER ────────────────────────────────────────────────────────
    public CompletableFuture<JSONObject> cancelOrder(String baseUrl, String userId,
                                                     String susertoken, String orderNo) {
        return supplyScopedAsync(baseUrl, userId, () ->
                norenOmsBrokerService.cancelOrder(BrokerType.PROFITMART, userId, susertoken, orderNo));
    }

    public CompletableFuture<JSONObject> cancelOrder(BrokerType brokerType, String userId,
                                                     String susertoken, String orderNo) {
        return supplyScopedAsync(null, userId, () ->
                norenOmsBrokerService.cancelOrder(brokerType, userId, susertoken, orderNo));
    }

    // ─── ORDER BOOK ──────────────────────────────────────────────────────────
    public CompletableFuture<JSONArray> getOrderBook(String baseUrl, String userId, String susertoken) {
        return supplyScopedAsync(baseUrl, userId, () ->
                norenOmsBrokerService.getOrderBook(BrokerType.PROFITMART, userId, susertoken));
    }

    public CompletableFuture<JSONArray> getOrderBook(BrokerType brokerType, String userId, String susertoken) {
        return supplyScopedAsync(null, userId, () ->
                norenOmsBrokerService.getOrderBook(brokerType, userId, susertoken));
    }

    // ─── TRADE BOOK ──────────────────────────────────────────────────────────
    public CompletableFuture<JSONArray> getTradeBook(String baseUrl, String userId, String susertoken) {
        return supplyScopedAsync(baseUrl, userId, () ->
                norenOmsBrokerService.getTradeBook(BrokerType.PROFITMART, userId, susertoken));
    }

    public CompletableFuture<JSONArray> getTradeBook(BrokerType brokerType, String userId, String susertoken) {
        return supplyScopedAsync(null, userId, () ->
                norenOmsBrokerService.getTradeBook(brokerType, userId, susertoken));
    }

    // ─── ORDER HISTORY ───────────────────────────────────────────────────────
    public CompletableFuture<JSONArray> getOrderHistory(String baseUrl, String userId, String susertoken, String orderNo) {
        return supplyScopedAsync(baseUrl, userId, () ->
                norenOmsBrokerService.getOrderHistory(BrokerType.PROFITMART, userId, susertoken, orderNo));
    }

    // ─── HOLDINGS ────────────────────────────────────────────────────────────
    public CompletableFuture<JSONArray> getHoldings(String baseUrl, String userId, String susertoken) {
        return supplyScopedAsync(baseUrl, userId, () ->
                norenOmsBrokerService.getHoldings(BrokerType.PROFITMART, userId, susertoken));
    }

    public CompletableFuture<JSONArray> getHoldings(BrokerType brokerType, String userId, String susertoken) {
        return supplyScopedAsync(null, userId, () ->
                norenOmsBrokerService.getHoldings(brokerType, userId, susertoken));
    }

    // ─── POSITIONS ───────────────────────────────────────────────────────────
    public CompletableFuture<JSONArray> getPositions(String baseUrl, String userId, String susertoken) {
        return supplyScopedAsync(baseUrl, userId, () ->
                norenOmsBrokerService.getPositions(BrokerType.PROFITMART, userId, susertoken));
    }

    public CompletableFuture<JSONArray> getPositions(BrokerType brokerType, String userId, String susertoken) {
        return supplyScopedAsync(null, userId, () ->
                norenOmsBrokerService.getPositions(brokerType, userId, susertoken));
    }

    // ─── LIMITS ──────────────────────────────────────────────────────────────
    public CompletableFuture<JSONObject> getLimits(String baseUrl, String userId, String susertoken) {
        return supplyScopedAsync(baseUrl, userId, () ->
                norenOmsBrokerService.getLimits(BrokerType.PROFITMART, userId, susertoken));
    }

    public CompletableFuture<JSONObject> getLimits(BrokerType brokerType, String userId, String susertoken) {
        return supplyScopedAsync(null, userId, () ->
                norenOmsBrokerService.getLimits(brokerType, userId, susertoken));
    }

    // ─── SEARCH SCRIP ────────────────────────────────────────────────────────
    public CompletableFuture<JSONObject> searchScrip(String baseUrl, String userId, String susertoken,
                                                     String exchange, String searchText) {
        return supplyScopedAsync(baseUrl, userId, () ->
                norenOmsBrokerService.searchScrip(BrokerType.PROFITMART, userId, susertoken, exchange, searchText));
    }

    public CompletableFuture<JSONObject> searchScrip(BrokerType brokerType, String userId, String susertoken,
                                                     String exchange, String searchText) {
        return supplyScopedAsync(null, userId, () ->
                norenOmsBrokerService.searchScrip(brokerType, userId, susertoken, exchange, searchText));
    }

    // ─── QUOTES ──────────────────────────────────────────────────────────────
    public CompletableFuture<JSONObject> getQuotes(String baseUrl, String userId, String susertoken,
                                                   String exchange, String token) {
        return supplyScopedAsync(baseUrl, userId, () ->
                norenOmsBrokerService.getQuotes(BrokerType.PROFITMART, userId, susertoken, exchange, token));
    }

    public CompletableFuture<JSONObject> getQuotes(BrokerType brokerType, String userId, String susertoken,
                                                   String exchange, String token) {
        return supplyScopedAsync(null, userId, () ->
                norenOmsBrokerService.getQuotes(brokerType, userId, susertoken, exchange, token));
    }

    // ─── SECURITY INFO ───────────────────────────────────────────────────────
    public CompletableFuture<JSONObject> getSecurityInfo(String baseUrl, String userId, String susertoken,
                                                         String exchange, String token) {
        return supplyScopedAsync(baseUrl, userId, () ->
                norenOmsBrokerService.getSecurityInfo(BrokerType.PROFITMART, userId, susertoken, exchange, token));
    }
}
