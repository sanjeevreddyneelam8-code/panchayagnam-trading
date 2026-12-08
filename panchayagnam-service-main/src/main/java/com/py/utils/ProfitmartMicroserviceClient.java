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

    public ProfitmartMicroserviceClient(WebClient.Builder webClientBuilder) {
    }

    // ─── LOGIN ───────────────────────────────────────────────────────────────
    public JSONObject login(String baseUrl, String userId, String code, String checksum) {
        return login(BrokerType.PROFITMART, userId, code, checksum);
    }

    public JSONObject login(String baseUrl, String code, String checksum) {
        return login(BrokerType.PROFITMART, null, code, checksum);
    }

    public JSONObject login(BrokerType brokerType, String userId, String code, String checksum) {
        log.info("{} OAuth code exchange | userId={}", brokerType, userId);
        return norenOmsBrokerService.exchangeAuthCode(brokerType, userId, code, checksum);
    }

    public JSONObject loginWithCredentials(String baseUrl, String userId, String password,
                                           String twoFa, String vendorCode, String apiSecret, String imei) {
        return loginWithCredentials(BrokerType.PROFITMART, userId, password, twoFa, vendorCode, apiSecret, imei);
    }

    public JSONObject loginWithCredentials(BrokerType brokerType, String userId, String password,
                                           String twoFa, String vendorCode, String apiSecret, String imei) {
        log.info("{} direct QuickAuth login | userId={}", brokerType, userId);
        return norenOmsBrokerService.quickAuth(brokerType, userId, password, twoFa, vendorCode, apiSecret, imei);
    }

    public JSONObject flattradeExchangeToken(String apiKey, String apiSecret, String requestCode) {
        return norenOmsBrokerService.flattradeExchangeToken(apiKey, apiSecret, requestCode);
    }

    // ─── PLACE ORDER ─────────────────────────────────────────────────────────
    public CompletableFuture<JSONObject> placeOrder(
            String baseUrl, String userId, String susertoken,
            String exchange, String tradingSymbol, String tranType,
            int quantity, int discloseQty, String priceType, double price,
            Double triggerPrice, String productType, String retention,
            String remarks, String amo) {
        return placeOrder(BrokerType.PROFITMART, userId, susertoken, exchange, tradingSymbol,
                tranType, quantity, discloseQty, priceType, price, triggerPrice, productType, retention, remarks, amo);
    }

    public CompletableFuture<JSONObject> placeOrder(
            BrokerType brokerType, String userId, String susertoken,
            String exchange, String tradingSymbol, String tranType,
            int quantity, int discloseQty, String priceType, double price,
            Double triggerPrice, String productType, String retention,
            String remarks, String amo) {
        return CompletableFuture.supplyAsync(() ->
                norenOmsBrokerService.placeOrder(brokerType, userId, susertoken, exchange, tradingSymbol,
                        tranType, quantity, discloseQty, priceType, price, triggerPrice, productType, retention, remarks, amo));
    }

    // ─── MODIFY ORDER ────────────────────────────────────────────────────────
    public CompletableFuture<JSONObject> modifyOrder(
            String baseUrl, String userId, String susertoken, String orderNo, String exchange,
            String tradingSymbol, int newQuantity, String newPriceType,
            double newPrice, Double newTriggerPrice, String retention, String amo) {
        return modifyOrder(BrokerType.PROFITMART, userId, susertoken, orderNo, exchange, tradingSymbol,
                newQuantity, newPriceType, newPrice, newTriggerPrice, retention, amo);
    }

    public CompletableFuture<JSONObject> modifyOrder(
            BrokerType brokerType, String userId, String susertoken, String orderNo, String exchange,
            String tradingSymbol, int newQuantity, String newPriceType,
            double newPrice, Double newTriggerPrice, String retention, String amo) {
        return CompletableFuture.supplyAsync(() ->
                norenOmsBrokerService.modifyOrder(brokerType, userId, susertoken, orderNo, exchange, tradingSymbol,
                        newQuantity, newPriceType, newPrice, newTriggerPrice, retention, amo));
    }

    // ─── CANCEL ORDER ────────────────────────────────────────────────────────
    public CompletableFuture<JSONObject> cancelOrder(String baseUrl, String userId,
                                                     String susertoken, String orderNo) {
        return cancelOrder(BrokerType.PROFITMART, userId, susertoken, orderNo);
    }

    public CompletableFuture<JSONObject> cancelOrder(BrokerType brokerType, String userId,
                                                     String susertoken, String orderNo) {
        return CompletableFuture.supplyAsync(() ->
                norenOmsBrokerService.cancelOrder(brokerType, userId, susertoken, orderNo));
    }

    // ─── ORDER BOOK ──────────────────────────────────────────────────────────
    public CompletableFuture<JSONArray> getOrderBook(String baseUrl, String userId, String susertoken) {
        return getOrderBook(BrokerType.PROFITMART, userId, susertoken);
    }

    public CompletableFuture<JSONArray> getOrderBook(BrokerType brokerType, String userId, String susertoken) {
        return CompletableFuture.supplyAsync(() ->
                norenOmsBrokerService.getOrderBook(brokerType, userId, susertoken));
    }

    // ─── TRADE BOOK ──────────────────────────────────────────────────────────
    public CompletableFuture<JSONArray> getTradeBook(String baseUrl, String userId, String susertoken) {
        return getTradeBook(BrokerType.PROFITMART, userId, susertoken);
    }

    public CompletableFuture<JSONArray> getTradeBook(BrokerType brokerType, String userId, String susertoken) {
        return CompletableFuture.supplyAsync(() ->
                norenOmsBrokerService.getTradeBook(brokerType, userId, susertoken));
    }

    // ─── ORDER HISTORY ───────────────────────────────────────────────────────
    public CompletableFuture<JSONArray> getOrderHistory(String baseUrl, String userId, String susertoken, String orderNo) {
        return CompletableFuture.supplyAsync(() ->
                norenOmsBrokerService.getOrderHistory(BrokerType.PROFITMART, userId, susertoken, orderNo));
    }

    // ─── HOLDINGS ────────────────────────────────────────────────────────────
    public CompletableFuture<JSONArray> getHoldings(String baseUrl, String userId, String susertoken) {
        return getHoldings(BrokerType.PROFITMART, userId, susertoken);
    }

    public CompletableFuture<JSONArray> getHoldings(BrokerType brokerType, String userId, String susertoken) {
        return CompletableFuture.supplyAsync(() ->
                norenOmsBrokerService.getHoldings(brokerType, userId, susertoken));
    }

    // ─── POSITIONS ───────────────────────────────────────────────────────────
    public CompletableFuture<JSONArray> getPositions(String baseUrl, String userId, String susertoken) {
        return getPositions(BrokerType.PROFITMART, userId, susertoken);
    }

    public CompletableFuture<JSONArray> getPositions(BrokerType brokerType, String userId, String susertoken) {
        return CompletableFuture.supplyAsync(() ->
                norenOmsBrokerService.getPositions(brokerType, userId, susertoken));
    }

    // ─── LIMITS ──────────────────────────────────────────────────────────────
    public CompletableFuture<JSONObject> getLimits(String baseUrl, String userId, String susertoken) {
        return getLimits(BrokerType.PROFITMART, userId, susertoken);
    }

    public CompletableFuture<JSONObject> getLimits(BrokerType brokerType, String userId, String susertoken) {
        return CompletableFuture.supplyAsync(() ->
                norenOmsBrokerService.getLimits(brokerType, userId, susertoken));
    }

    // ─── SEARCH SCRIP ────────────────────────────────────────────────────────
    public CompletableFuture<JSONObject> searchScrip(String baseUrl, String userId, String susertoken,
                                                     String exchange, String searchText) {
        return searchScrip(BrokerType.PROFITMART, userId, susertoken, exchange, searchText);
    }

    public CompletableFuture<JSONObject> searchScrip(BrokerType brokerType, String userId, String susertoken,
                                                     String exchange, String searchText) {
        return CompletableFuture.supplyAsync(() ->
                norenOmsBrokerService.searchScrip(brokerType, userId, susertoken, exchange, searchText));
    }

    // ─── QUOTES ──────────────────────────────────────────────────────────────
    public CompletableFuture<JSONObject> getQuotes(String baseUrl, String userId, String susertoken,
                                                   String exchange, String token) {
        return getQuotes(BrokerType.PROFITMART, userId, susertoken, exchange, token);
    }

    public CompletableFuture<JSONObject> getQuotes(BrokerType brokerType, String userId, String susertoken,
                                                   String exchange, String token) {
        return CompletableFuture.supplyAsync(() ->
                norenOmsBrokerService.getQuotes(brokerType, userId, susertoken, exchange, token));
    }

    // ─── SECURITY INFO ───────────────────────────────────────────────────────
    public CompletableFuture<JSONObject> getSecurityInfo(String baseUrl, String userId, String susertoken,
                                                         String exchange, String token) {
        return CompletableFuture.supplyAsync(() ->
                norenOmsBrokerService.getSecurityInfo(BrokerType.PROFITMART, userId, susertoken, exchange, token));
    }
}
