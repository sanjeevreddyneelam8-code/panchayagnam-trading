package com.py.brokers.angel.client.service;

import com.py.brokers.angel.client.Routes;
import com.py.brokers.angel.client.SmartConnect;
import com.py.brokers.angel.dto.AngelOneCancelOrderRequest;
import com.py.brokers.angel.dto.AngelOneConvertPositionRequest;
import com.py.brokers.angel.dto.AngelOneLoginRequest;
import com.py.brokers.angel.dto.AngelOneLtpRequest;
import com.py.brokers.angel.dto.AngelOneModifyOrderRequest;
import com.py.brokers.angel.dto.AngelOneOrderHistoryRequest;
import com.py.brokers.angel.dto.AngelOnePlaceOrderRequest;
import com.py.brokers.angel.dto.AngelOneRMSRequest;
import com.py.brokers.angel.dto.Order;
import com.py.brokers.angel.dto.OrderParams;
import com.py.brokers.angel.exception.SmartAPIException;
import com.py.brokers.angel.http.ApiRequestHandler;
import java.io.IOException;
import java.time.DayOfWeek;
import java.time.LocalDate;
import java.time.ZoneId;
import java.time.ZonedDateTime;
import java.time.format.DateTimeFormatter;
import java.time.format.DateTimeFormatterBuilder;
import java.util.Locale;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import org.json.JSONArray;
import org.json.JSONObject;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;

@Service
public class AngelOneApisService {

    private final ApiRequestHandler apiRequestHandler;
    private final Routes routes;
    @org.springframework.beans.factory.annotation.Autowired(required = false)
    private AngelOneScripMasterService scripMasterService;
    private static final Logger log = LoggerFactory.getLogger(AngelOneApisService.class);

    public AngelOneApisService(ApiRequestHandler apiRequestHandler, Routes routes) {
        this.apiRequestHandler = apiRequestHandler;
        this.routes = routes;
    }

    // ─── LOGIN ───────────────────────────────────────────────────────────────
    public JSONObject login(AngelOneLoginRequest request) {
        try {
            JSONObject params = new JSONObject();
            params.put("clientcode", request.getClientCode());
            params.put("password", request.getPassword());
            params.put("totp", request.getTotp());

            JSONObject loginResult = apiRequestHandler.postRequest(
                    request.getApiKey(), routes.getLoginUrl(), params);

            log.info("AngelOne login response received: status={}, errorCode={}",
                    loginResult.optString("status"),
                    loginResult.optString("errorCode", loginResult.optString("errorcode", "")));

            boolean successBool = loginResult.optBoolean("success", false);
            boolean successString = "true".equalsIgnoreCase(loginResult.optString("status", ""));
            boolean isSuccess = successBool || successString;

            String errorCode = loginResult.optString("errorCode",
                    loginResult.optString("errorcode", ""));
            String message = loginResult.optString("message", "Login failed");

            if (!isSuccess) {
                log.error("AngelOne login rejected | clientCode={} errorCode={} message={}",
                        request.getClientCode(), errorCode, message);
                throw new RuntimeException(buildErrorMessage(errorCode, message));
            }

            Object dataRaw = loginResult.opt("data");
            if (dataRaw == null || dataRaw.equals(JSONObject.NULL)) {
                log.error("AngelOne login: data is null despite success | response={}", loginResult);
                throw new RuntimeException(
                        "AngelOne login succeeded but data block is null — please try again");
            }
            if (!(dataRaw instanceof JSONObject)) {
                log.error("AngelOne login: data is not a JSONObject | type={} value={}",
                        dataRaw.getClass().getSimpleName(), dataRaw);
                throw new RuntimeException(
                        "AngelOne login succeeded but data block is invalid ("
                        + dataRaw.getClass().getSimpleName() + ") — please try again");
            }

            log.info("AngelOne login SUCCESS | clientCode={}", request.getClientCode());
            return (JSONObject) dataRaw;

        } catch (IOException | SmartAPIException e) {
            log.error("AngelOne login HTTP/API error: {}", e.getMessage(), e);
            throw new RuntimeException("AngelOne login failed: " + e.getMessage(), e);
        }
    }

    // ─── ERROR CODE MAPPER ────────────────────────────────────────────────────
    private String buildErrorMessage(String errorCode, String brokerMessage) {
        String friendly = switch (errorCode) {
            case "AG8001" -> "Invalid token — please re-login to refresh your session";
            case "AG8002" -> "Token expired — please re-login to get a new token";
            case "AG8003" -> "Token missing — authentication token was not sent";
            case "AB8050" -> "Invalid refresh token — please re-login";
            case "AB8051" -> "Refresh token expired — please re-login";
            case "AB1000" -> "Invalid email or password — check your credentials";
            case "AB1001" -> "Invalid email address format";
            case "AB1002" -> "Password length is invalid — check AngelOne password requirements";
            case "AB1006" -> "This client is blocked for trading — contact AngelOne support";
            case "AB1010" -> "AMX session expired — please re-login";
            case "AB1011" -> "Client not logged in — please login first";
            case "AB1031" -> "Old password mismatch";
            case "AB1032" -> "User not found — check the client code";
            case "AB1034" -> "Invalid API Key — check the API key in your AngelOne developer app";
            case "AB1003" -> "Client already exists — use UPDATE instead of ADD";
            case "AB1005" -> "User type must be USER — check your AngelOne account type";
            case "AB1008" -> "Invalid order variety — use NORMAL, AMO, STOPLOSS, or ROBO";
            case "AB1009" -> "Symbol not found — check the trading symbol or token";
            case "AB1012" -> "Invalid product type — use DELIVERY, INTRADAY, or MARGIN";
            case "AB1013" -> "Order not found — the order ID may be invalid or already settled";
            case "AB1014" -> "Trade not found";
            case "AB2002" -> "ROBO orders are blocked for this account";
            case "AB4008" -> "Order tag exceeds 20 characters — shorten the tag and retry";
            case "AB1015" -> "Holdings not found for this account";
            case "AB1016" -> "Positions not found for this account";
            case "AB1017" -> "Position conversion failed — contact AngelOne support";
            case "AB1018" -> "Failed to fetch symbol details — try again or check the token";
            case "AB1004" -> "AngelOne server error — please try again after some time";
            case "AB1007" -> "AMX error — AngelOne backend issue, try again shortly";
            case "AB2000" -> "Unspecified error from AngelOne — check credentials and try again";
            case "AB2001" -> "AngelOne internal error — please try again after some time";
            case "AG7002" -> "IP not whitelisted — add this server IP in your AngelOne account";
            case "AB4036" -> "Token is categorised under cautionary listings by the exchange — Angel One blocks API orders on cautionary stocks";
            default -> brokerMessage;
        };
        String detail = (brokerMessage != null && !brokerMessage.isBlank()
                && !brokerMessage.equalsIgnoreCase(friendly)
                && !"Login failed".equalsIgnoreCase(brokerMessage))
                ? friendly + " [" + brokerMessage.trim() + "]"
                : friendly;
        return "AngelOne [" + errorCode + "]: " + detail;
    }

    // ─── RMS ─────────────────────────────────────────────────────────────────
    public JSONObject getRMS(AngelOneRMSRequest request) {
        try {
            log.info("AngelOne RMS fetch initiated");
            String url = routes.get("api.order.rms.data");
            JSONObject response = apiRequestHandler.getRequest(
                    request.getApiKey(), url, request.getAccessToken());

            log.info("AngelOne RMS fetch completed");
            if (response.isNull("data")) {
                return new JSONObject();
            }

            return response.getJSONObject("data");

        } catch (Exception | SmartAPIException e) {
            log.error("AngelOne RMS failed: {}", e.getMessage());
            return new JSONObject();
        }
    }

    // ─── PLACE ORDER ─────────────────────────────────────────────────────────
    public JSONObject placeOrder(AngelOnePlaceOrderRequest request) {
        try {
            String exchange = (request.getExchange() != null && !request.getExchange().isBlank())
                    ? request.getExchange().trim().toUpperCase()
                    : "NSE";
            String tradingSymbol = request.getTradingsymbol() != null ? request.getTradingsymbol().trim() : "";
            String symbolToken = request.getSymboltoken() != null ? request.getSymboltoken().trim() : "";
            String productType = (request.getProducttype() != null && !request.getProducttype().isBlank())
                    ? request.getProducttype().trim().toUpperCase()
                    : "INTRADAY";

            String upperSym = tradingSymbol
                    .replaceAll("\\([^)]*\\)", "") // strip trailing "(Dec MCX)" etc.
                    .replaceAll("\\s+", " ")
                    .trim()
                    .toUpperCase();

            // Detect Options (e.g. "NIFTY 24800 CE", "BANKNIFTY 62000 PE", "CRUDEOIL 8100 CE")
            Matcher optMatcher = Pattern.compile("^([A-Z]+)\\s+(\\d+)\\s+(CE|PE)$").matcher(upperSym);
            boolean isOption = optMatcher.matches() || upperSym.endsWith("CE") || upperSym.endsWith("PE");
            boolean isCommodity = upperSym.startsWith("CRUDEOIL") || upperSym.startsWith("GOLD")
                    || upperSym.startsWith("SILVER") || upperSym.startsWith("NATURALGAS")
                    || upperSym.startsWith("NATGASMINI")
                    || upperSym.startsWith("COPPER") || upperSym.startsWith("ZINC")
                    || upperSym.startsWith("ALUMINIUM") || upperSym.startsWith("LEAD")
                    || upperSym.startsWith("NICKEL");
            boolean isFuture = upperSym.contains(" FUT") || upperSym.endsWith("FUT") || (isCommodity && !isOption);

            if (isCommodity) {
                exchange = "MCX";
            } else if (isOption || isFuture) {
                if (upperSym.startsWith("SENSEX") || upperSym.startsWith("BANKEX")) {
                    exchange = "BFO";
                } else if ("NSE".equals(exchange) || "BSE".equals(exchange)) {
                    exchange = "NFO";
                }
            }

            // Angel One requires CARRYFORWARD for NFO / BFO / MCX, and DELIVERY for NSE / BSE cash equity
            if ("NFO".equals(exchange) || "BFO".equals(exchange) || "MCX".equals(exchange)) {
                if ("DELIVERY".equals(productType) || "CNC".equals(productType) || "NRML".equals(productType)) {
                    productType = "CARRYFORWARD";
                }
            } else {
                // Cash market (NSE / BSE) - only DELIVERY, INTRADAY, or MARGIN allowed
                if ("CARRYFORWARD".equals(productType) || "NRML".equals(productType) || "CNC".equals(productType)) {
                    productType = "DELIVERY";
                }
            }
            if ("MIS".equals(productType)) {
                productType = "INTRADAY";
            }

            // 1. Instant O(1) lookup from Angel One official OpenAPIScripMaster
            // Always resolve lotSize & contract details even when caller pre-filled symbolToken (prevents AB4014 lot-size mismatches on NFO/MCX)
            int resolvedLotSize = 1;
            if (!upperSym.isEmpty() && scripMasterService != null) {
                AngelOneScripMasterService.ScripEntry match = scripMasterService.findBySymbol(upperSym.replace(" ", ""));

                if (match == null && optMatcher.matches()) {
                    String underlying = optMatcher.group(1);
                    int strikeInt = Integer.parseInt(optMatcher.group(2));
                    String optType = optMatcher.group(3);
                    match = scripMasterService.findNearestOption(underlying, strikeInt, optType);
                } else if (match == null) {
                    Matcher optWithExpMatcher = Pattern.compile("^([A-Z]+)\\s+(\\d{1,2}[A-Z]{3}\\d{2,4})\\s+(\\d+)\\s+(CE|PE)$").matcher(upperSym);
                    if (optWithExpMatcher.matches()) {
                        String underlying = optWithExpMatcher.group(1);
                        String expiry = optWithExpMatcher.group(2);
                        int strikeInt = Integer.parseInt(optWithExpMatcher.group(3));
                        String optType = optWithExpMatcher.group(4);
                        match = scripMasterService.findNearestOption(underlying, expiry, strikeInt, optType);
                    }
                }
                if (match == null && isFuture) {
                    String underlying = upperSym.split("[\\s-]")[0];
                    match = scripMasterService.findNearestFuture(exchange, underlying);
                } else if (match == null && !isOption) {
                    match = scripMasterService.findEquity(exchange, upperSym);
                }
                if (match != null) {
                    resolvedLotSize = Math.max(1, match.lotSize);
                    if (symbolToken.isEmpty() || (!isOption && !isFuture && !isCommodity)) {
                        exchange = match.exchange;
                        tradingSymbol = match.symbol;
                        symbolToken = match.token;
                    }
                    log.info("✅ Resolved from AngelOneScripMaster | query={} -> exchange={} symbol={} token={} lot={}",
                            upperSym, exchange, tradingSymbol, symbolToken, resolvedLotSize);
                }
            }

            if (resolvedLotSize > 1) {
                if (request.getQuantity() == null || request.getQuantity() <= 0) {
                    request.setQuantity(resolvedLotSize);
                    log.info("Defaulted quantity to 1 lot ({}) for {}", resolvedLotSize, tradingSymbol);
                } else if (request.getQuantity() % resolvedLotSize != 0) {
                    int origQty = request.getQuantity();
                    int adjustedQty = Math.max(resolvedLotSize, Math.round((float) origQty / resolvedLotSize) * resolvedLotSize);
                    log.info("Auto-adjusted quantity from {} to lot multiple {} for {}", origQty, adjustedQty, tradingSymbol);
                    request.setQuantity(adjustedQty);
                }
            }

            // 2. Fallback to Angel One searchScrip API if not in ScripMaster
            if (symbolToken.isEmpty() && !upperSym.isEmpty()) {
                try {
                    if (optMatcher.matches()) {
                        String underlying = optMatcher.group(1);
                        String strike = optMatcher.group(2);
                        String optType = optMatcher.group(3);
                        // Angel One tradingsymbol format: NIFTY19NOV2625250CE -> search by strike+optType ("25250CE")
                        String[] queries = new String[]{
                                strike + optType,
                                underlying + " " + strike + " " + optType,
                                underlying + strike + optType
                        };
                        JSONObject bestMatch = null;
                        LocalDate bestExpiry = null;
                        LocalDate today = LocalDate.now();
                        Pattern expPat = Pattern.compile("^" + Pattern.quote(underlying) + "(\\d{2}[A-Z]{3}\\d{2})" + Pattern.quote(strike + optType) + "$");
                        DateTimeFormatter dtf = new DateTimeFormatterBuilder().parseCaseInsensitive().appendPattern("ddMMMyy").toFormatter(Locale.ENGLISH);

                        for (String q : queries) {
                            JSONObject searchParams = new JSONObject();
                            searchParams.put("exchange", exchange);
                            searchParams.put("searchscrip", q);
                            JSONObject searchResp = apiRequestHandler.postRequest(
                                    request.getApiKey(),
                                    routes.get("api.search.script.data"),
                                    searchParams,
                                    request.getAccessToken());
                            JSONArray dataArr = searchResp != null ? searchResp.optJSONArray("data") : null;
                            if (dataArr != null && dataArr.length() > 0) {
                                for (int i = 0; i < dataArr.length(); i++) {
                                    JSONObject item = dataArr.optJSONObject(i);
                                    if (item == null) continue;
                                    String sym = item.optString("tradingsymbol", "").toUpperCase();
                                    Matcher m = expPat.matcher(sym);
                                    if (m.matches()) {
                                        try {
                                            LocalDate expDate = LocalDate.parse(m.group(1), dtf);
                                            if (!expDate.isBefore(today) && (bestExpiry == null || expDate.isBefore(bestExpiry))) {
                                                bestExpiry = expDate;
                                                bestMatch = item;
                                            }
                                        } catch (Exception ignored) {
                                            if (bestMatch == null) bestMatch = item;
                                        }
                                    }
                                }
                                if (bestMatch != null) break;
                            }
                        }
                        if (bestMatch != null) {
                            tradingSymbol = bestMatch.optString("tradingsymbol", tradingSymbol);
                            symbolToken = bestMatch.optString("symboltoken", symbolToken);
                            log.info("Auto-resolved AngelOne option | query={} -> exchange={} symbol={} token={}",
                                    upperSym, exchange, tradingSymbol, symbolToken);
                        }
                    } else if (isFuture) {
                        String underlying = upperSym.split("[\\s-]")[0];
                        JSONObject searchParams = new JSONObject();
                        searchParams.put("exchange", exchange);
                        searchParams.put("searchscrip", underlying);
                        JSONObject searchResp = apiRequestHandler.postRequest(
                                request.getApiKey(),
                                routes.get("api.search.script.data"),
                                searchParams,
                                request.getAccessToken());
                        JSONArray dataArr = searchResp != null ? searchResp.optJSONArray("data") : null;
                        if (dataArr != null && dataArr.length() > 0) {
                            JSONObject bestMatch = null;
                            LocalDate bestExpiry = null;
                            LocalDate today = LocalDate.now();
                            Pattern expPat = Pattern.compile("^" + Pattern.quote(underlying) + "(\\d{2}[A-Z]{3}\\d{2})FUT$");
                            DateTimeFormatter dtf = new DateTimeFormatterBuilder().parseCaseInsensitive().appendPattern("ddMMMyy").toFormatter(Locale.ENGLISH);
                            for (int i = 0; i < dataArr.length(); i++) {
                                JSONObject item = dataArr.optJSONObject(i);
                                if (item == null) continue;
                                String sym = item.optString("tradingsymbol", "").toUpperCase();
                                Matcher m = expPat.matcher(sym);
                                if (m.matches()) {
                                    try {
                                        LocalDate expDate = LocalDate.parse(m.group(1), dtf);
                                        if (!expDate.isBefore(today) && (bestExpiry == null || expDate.isBefore(bestExpiry))) {
                                            bestExpiry = expDate;
                                            bestMatch = item;
                                        }
                                    } catch (Exception ignored) {
                                        if (bestMatch == null) bestMatch = item;
                                    }
                                }
                            }
                            if (bestMatch == null) bestMatch = dataArr.optJSONObject(0);
                            if (bestMatch != null) {
                                tradingSymbol = bestMatch.optString("tradingsymbol", tradingSymbol);
                                symbolToken = bestMatch.optString("symboltoken", symbolToken);
                                log.info("Auto-resolved AngelOne future | query={} -> exchange={} symbol={} token={}",
                                        upperSym, exchange, tradingSymbol, symbolToken);
                            }
                        }
                    } else {
                        String baseTicker = upperSym.split("[\\s-]")[0];
                        String knownToken = com.py.controller.LiveMarketDataController.getTokenForSymbol(baseTicker);
                        if (knownToken != null && !knownToken.isBlank()) {
                            symbolToken = knownToken;
                            tradingSymbol = baseTicker + "-EQ";
                            log.info("Auto-resolved AngelOne equity from static token map | symbol={} token={}",
                                    tradingSymbol, symbolToken);
                        } else {
                            JSONObject searchParams = new JSONObject();
                            searchParams.put("exchange", exchange);
                            searchParams.put("searchscrip", baseTicker);
                            JSONObject searchResp = apiRequestHandler.postRequest(
                                    request.getApiKey(),
                                    routes.get("api.search.script.data"),
                                    searchParams,
                                    request.getAccessToken());
                            JSONArray dataArr = searchResp != null ? searchResp.optJSONArray("data") : null;
                            if (dataArr != null && dataArr.length() > 0) {
                                JSONObject bestMatch = null;
                                String eqTarget = baseTicker + "-EQ";
                                for (int i = 0; i < dataArr.length(); i++) {
                                    JSONObject item = dataArr.optJSONObject(i);
                                    if (item == null) continue;
                                    String sym = item.optString("tradingsymbol", "").toUpperCase();
                                    if (sym.equals(upperSym) || sym.equals(eqTarget)) {
                                        bestMatch = item;
                                        break;
                                    }
                                    if (bestMatch == null && sym.startsWith(baseTicker)) {
                                        bestMatch = item;
                                    }
                                }
                                if (bestMatch == null) {
                                    bestMatch = dataArr.optJSONObject(0);
                                }
                                if (bestMatch != null) {
                                    tradingSymbol = bestMatch.optString("tradingsymbol", tradingSymbol);
                                    symbolToken = bestMatch.optString("symboltoken", symbolToken);
                                    log.info("Auto-resolved AngelOne equity | query={} -> exchange={} symbol={} token={}",
                                            upperSym, exchange, tradingSymbol, symbolToken);
                                }
                            }
                        }
                    }
                } catch (Exception | SmartAPIException ex) {
                    log.warn("AngelOne searchScrip auto-resolve failed for {}: {}", tradingSymbol, ex.getMessage());
                }
            }

            if (symbolToken.isEmpty()) {
                throw new RuntimeException("Could not find live Angel One contract for '" + tradingSymbol
                        + "' on " + exchange + ". Please verify the strike/symbol is active today.");
            }

            // ── Variety sanitization for Angel One SmartAPI ───────────────────
            // Angel One SmartAPI supports NORMAL, STOPLOSS, AMO, or ROBO.
            String variety = (request.getVariety() != null && !request.getVariety().isBlank())
                    ? request.getVariety().trim().toUpperCase()
                    : "NORMAL";
            if (!"STOPLOSS".equalsIgnoreCase(variety)
                    && !"ROBO".equalsIgnoreCase(variety)
                    && !"AMO".equalsIgnoreCase(variety)) {
                variety = "NORMAL";
            }

            SmartConnect smartConnect = new SmartConnect(request.getApiKey());
            smartConnect.setAccessToken(request.getAccessToken());

            // ── Options ordertype check: NSE forbids MARKET orders on options ──
            String orderType = request.getOrdertype() != null ? request.getOrdertype().trim().toUpperCase() : "LIMIT";
            Double price = request.getPrice();

            if (isOption && "MARKET".equals(orderType)) {
                // Convert to LIMIT at LTP to prevent Angel One / NSE rejecting with "Market orders not allowed on options"
                orderType = "LIMIT";
                if (price == null || price <= 0.0) {
                    try {
                        JSONObject ltpObj = smartConnect.getLTP(exchange, tradingSymbol, symbolToken, request.getApiKey(), request.getAccessToken());
                        if (ltpObj != null && ltpObj.has("ltp")) {
                            price = ltpObj.optDouble("ltp", 0.0);
                            log.info("Auto-converted Option MARKET order to LIMIT at live LTP ₹{} for {}", price, tradingSymbol);
                        }
                    } catch (Exception ex) {
                        log.warn("Could not fetch live LTP for Option MARKET conversion: {}", ex.getMessage());
                    }
                }
            } else if ("LIMIT".equalsIgnoreCase(orderType) && (price == null || price <= 0.0)) {
                // Prevent "price exceeds circuit limit" error if LIMIT order has 0 or null price
                if (!isOption && !isFuture && !isCommodity) {
                    orderType = "MARKET";
                    price = 0.0;
                } else {
                    try {
                        JSONObject ltpObj = smartConnect.getLTP(exchange, tradingSymbol, symbolToken, request.getApiKey(), request.getAccessToken());
                        if (ltpObj != null && ltpObj.has("ltp")) {
                            price = ltpObj.optDouble("ltp", 0.0);
                            log.info("Populated zero-price LIMIT order with live LTP ₹{} for {}", price, tradingSymbol);
                        }
                    } catch (Exception ex) {
                        log.warn("Could not fetch live LTP for zero-price LIMIT order: {}", ex.getMessage());
                    }
                }
            }

            // ── Instrument & Exchange Safeguards ──────────────────────────────
            if (!isOption && !isFuture && !isCommodity) {
                // Pure Cash Equity: Can NEVER use NFO or CARRYFORWARD/NRML
                if ("NFO".equalsIgnoreCase(exchange) || "BFO".equalsIgnoreCase(exchange)) {
                    exchange = "NSE";
                }
                if ("CARRYFORWARD".equalsIgnoreCase(productType) || "NRML".equalsIgnoreCase(productType) || "CNC".equalsIgnoreCase(productType)) {
                    productType = "DELIVERY";
                } else if ("MIS".equalsIgnoreCase(productType)) {
                    productType = "INTRADAY";
                }
            }
            if ("NSE".equalsIgnoreCase(exchange) || "BSE".equalsIgnoreCase(exchange)) {
                if ("CARRYFORWARD".equalsIgnoreCase(productType) || "NRML".equalsIgnoreCase(productType) || "CNC".equalsIgnoreCase(productType)) {
                    productType = "DELIVERY";
                }
            } else if ("NFO".equalsIgnoreCase(exchange) || "BFO".equalsIgnoreCase(exchange) || "MCX".equalsIgnoreCase(exchange)) {
                if ("DELIVERY".equalsIgnoreCase(productType) || "CNC".equalsIgnoreCase(productType) || "NRML".equalsIgnoreCase(productType)) {
                    productType = "CARRYFORWARD";
                }
            }

            // ── Cash equity symbol check: NSE cash equities require -EQ ────────
            if (!isOption && !isFuture && !isCommodity && "NSE".equals(exchange)) {
                if (!tradingSymbol.endsWith("-EQ")) {
                    tradingSymbol = tradingSymbol + "-EQ";
                }
            }

            if ("MARKET".equalsIgnoreCase(orderType)) {
                price = 0.0;
            }

            OrderParams orderParams = new OrderParams();
            orderParams.setExchange(exchange);
            orderParams.setTradingsymbol(tradingSymbol);
            orderParams.setSymboltoken(symbolToken);
            orderParams.setOrdertype(orderType);
            orderParams.setProducttype(productType);
            orderParams.setQuantity(request.getQuantity());
            orderParams.setPrice(price != null ? price : 0.0);
            orderParams.setDuration(request.getDuration() != null ? request.getDuration() : "DAY");
            orderParams.setSquareoff(request.getSquareoff() != null ? request.getSquareoff() : "0");
            orderParams.setStoploss(request.getStoploss() != null ? request.getStoploss() : "0");
            orderParams.setTriggerprice(request.getTriggerprice() != null ? request.getTriggerprice().toString() : "0");
            orderParams.setTransactiontype(request.getTransactiontype());

            Order order;
            try {
                order = smartConnect.placeOrder(orderParams, variety);
            } catch (RuntimeException primaryErr) {
                String msg = primaryErr.getMessage() != null ? primaryErr.getMessage() : "";
                String lowerMsg = msg.toLowerCase();
                if (msg.contains("AB1019") || lowerMsg.contains("symbol token is mismatch")) {
                    // Recover official tradingsymbol + symboltoken live from AngelOne searchScrip and retry once
                    try {
                        String baseTicker = com.py.controller.LiveMarketDataController.getNormalizedEquityTicker(orderParams.getTradingsymbol());
                        JSONObject searchParams = new JSONObject();
                        searchParams.put("exchange", orderParams.getExchange());
                        searchParams.put("searchscrip", baseTicker);
                        JSONObject searchResp = apiRequestHandler.postRequest(
                                request.getApiKey(),
                                routes.get("api.search.script.data"),
                                searchParams,
                                request.getAccessToken());
                        JSONArray dataArr = searchResp != null ? searchResp.optJSONArray("data") : null;
                        if (dataArr != null && dataArr.length() > 0) {
                            JSONObject best = dataArr.optJSONObject(0);
                            String eqTarget = baseTicker + "-EQ";
                            for (int i = 0; i < dataArr.length(); i++) {
                                JSONObject item = dataArr.optJSONObject(i);
                                if (item != null && eqTarget.equalsIgnoreCase(item.optString("tradingsymbol", ""))) {
                                    best = item;
                                    break;
                                }
                            }
                            if (best != null && !best.optString("symboltoken", "").isBlank()) {
                                orderParams.setTradingsymbol(best.optString("tradingsymbol", orderParams.getTradingsymbol()));
                                orderParams.setSymboltoken(best.optString("symboltoken"));
                                log.warn("AB1019 auto-recovered symbol/token via searchScrip -> {} ({})",
                                        orderParams.getTradingsymbol(), orderParams.getSymboltoken());
                                order = smartConnect.placeOrder(orderParams, variety);
                            } else {
                                throw primaryErr;
                            }
                        } else {
                            throw primaryErr;
                        }
                    } catch (IOException | SmartAPIException searchErr) {
                        log.warn("AB1019 searchScrip recovery failed: {}", searchErr.getMessage());
                        throw primaryErr;
                    }
                } else if ("NORMAL".equalsIgnoreCase(variety)
                        && (msg.contains("AB2001") || lowerMsg.contains("after market"))) {
                    log.warn("AngelOne NORMAL order rejected ({}); retrying with AMO variety for {}", msg, tradingSymbol);
                    try {
                        order = smartConnect.placeOrder(orderParams, "AMO");
                    } catch (RuntimeException amoErr) {
                        String amoMsg = amoErr.getMessage() != null ? amoErr.getMessage() : msg;
                        if (amoMsg.contains("AB2001")) {
                            throw new RuntimeException(
                                    "Angel One Gateway Internal Error (AB2001): Angel One's order server is temporarily unavailable (common during Sunday evening maintenance / market closure). Your credentials are verified — please retry shortly or during market hours (9:15 AM – 3:30 PM).",
                                    amoErr);
                        }
                        throw amoErr;
                    }
                } else if ("AMO".equalsIgnoreCase(variety) && msg.contains("AB1007")) {
                    log.warn("AngelOne AMO order returned AB1007; retrying with NORMAL variety for {}", tradingSymbol);
                    order = smartConnect.placeOrder(orderParams, "NORMAL");
                } else if (msg.contains("AB2001")) {
                    throw new RuntimeException(
                            "Angel One Gateway Internal Error (AB2001): Angel One's order server is temporarily unavailable (common during Sunday evening maintenance / market closure). Your credentials are verified — please retry shortly or during market hours (9:15 AM – 3:30 PM).",
                            primaryErr);
                } else {
                    throw primaryErr;
                }
            }

            if (order == null || order.orderId == null) {
                throw new RuntimeException("Order failed — null response from broker");
            }

            // ── Fast RMS verification from order book (max 1.5s timeout) ─────
            // Angel One assigns an orderId, but if margin is insufficient or contract is invalid,
            // the order is rejected by RMS in <350ms. We verify this with a strict 1.5s timeout
            // so we catch immediate rejections without risking frontend timeout!
            String realStatus = "PENDING";
            String rejectionReason = null;
            try {
                java.util.concurrent.CompletableFuture<JSONObject> checkTask = java.util.concurrent.CompletableFuture.supplyAsync(() -> {
                    try {
                        Thread.sleep(250);
                        return smartConnect.getOrderHistory();
                    } catch (Exception e) {
                        return null;
                    }
                });
                JSONObject orderHistory = checkTask.get(1500, java.util.concurrent.TimeUnit.MILLISECONDS);
                JSONArray dataArr = orderHistory != null ? orderHistory.optJSONArray("data") : null;
                if (dataArr != null && dataArr.length() > 0) {
                    for (int i = 0; i < dataArr.length(); i++) {
                        JSONObject item = dataArr.optJSONObject(i);
                        if (item != null && order.orderId.equals(item.optString("orderid"))) {
                            realStatus = item.optString("status", item.optString("orderstatus", "PENDING")).toUpperCase();
                            String text = item.optString("text", "");
                            if ("REJECTED".equals(realStatus) || "CANCELLED".equals(realStatus)) {
                                rejectionReason = text.isEmpty() ? ("Rejected by Angel One RMS (" + realStatus + ")") : text;
                            }
                            break;
                        }
                    }
                }
            } catch (Exception ex) {
                log.debug("Fast order verification skipped or timed out: {}", ex.getMessage());
            }

            if (rejectionReason != null) {
                log.error("❌ AngelOne order {} was REJECTED by RMS: {}", order.orderId, rejectionReason);
                if (rejectionReason.contains("AB4036") || rejectionReason.toLowerCase().contains("cautionary")) {
                    throw new RuntimeException("Exchange Cautionary Listing (Code: AB4036): Intraday (MIS) is not allowed by the exchange for " + tradingSymbol + ". Please switch to DELIVERY (CNC) to place this order.");
                }
                if (rejectionReason.toLowerCase().contains("circuit limit")) {
                    throw new RuntimeException("Circuit Limit: Order price exceeds the circuit limit. Place as a MARKET order for instant execution at live market price.");
                }
                throw new RuntimeException("Angel One rejected: " + rejectionReason);
            }

            JSONObject response = new JSONObject();
            response.put("orderId", order.orderId);
            response.put("uniqueOrderId", order.uniqueOrderId != null ? order.uniqueOrderId : order.orderId);
            response.put("orderStatus", realStatus);
            response.put("status", "SUCCESS");
            return response;

        } catch (Exception e) {
            log.error("AngelOne place order error: {}", e.getMessage(), e);
            if (e instanceof RuntimeException re) {
                throw re;
            }
            throw new RuntimeException(e.getMessage(), e);
        }
    }

    // ─── MODIFY ORDER ────────────────────────────────────────────────────────
    public JSONObject modifyOrder(AngelOneModifyOrderRequest request) {
        try {
            SmartConnect smartConnect = new SmartConnect(request.getApiKey());
            smartConnect.setAccessToken(request.getAccessToken());

            OrderParams orderParams = new OrderParams();
            orderParams.setExchange(request.getExchange());
            orderParams.setTradingsymbol(request.getTradingSymbol());
            orderParams.setSymboltoken(request.getSymbolToken());
            orderParams.setOrdertype(request.getOrderType());
            orderParams.setProducttype(request.getProductType());
            orderParams.setQuantity(request.getQuantity());
            orderParams.setPrice(request.getPrice());
            orderParams.setDuration(request.getDuration() != null ? request.getDuration() : "DAY");
            orderParams.setTriggerprice(
                    request.getTriggerPrice() != null
                    ? String.valueOf(request.getTriggerPrice()) : "0");

            String variety = request.getVariety() != null ? request.getVariety() : "NORMAL";

            log.info("Modifying AngelOne order | orderId={} symbol={} qty={} price={}",
                    request.getOrderId(), request.getTradingSymbol(),
                    request.getQuantity(), request.getPrice());

            Order order = smartConnect.modifyOrder(request.getOrderId(), orderParams, variety);

            if (order == null || order.orderId == null) {
                throw new RuntimeException("Modify order failed — null response from broker");
            }

            JSONObject response = new JSONObject();
            response.put("orderId", order.orderId);
            response.put("status", "MODIFIED");
            return response;

        } catch (Exception e) {
            log.error("AngelOne modify order failed: {}", e.getMessage(), e);
            throw new RuntimeException("Modify order failed: " + e.getMessage(), e);
        }
    }

    // ─── CANCEL ORDER ────────────────────────────────────────────────────────
    public JSONObject cancelOrder(AngelOneCancelOrderRequest request) {
        try {
            SmartConnect smartConnect = new SmartConnect(request.getApiKey());
            smartConnect.setAccessToken(request.getAccessToken());

            String variety = request.getVariety() != null ? request.getVariety() : "NORMAL";

            log.info("Cancelling AngelOne order | orderId={} variety={}",
                    request.getOrderId(), variety);

            Order order = smartConnect.cancelOrder(request.getOrderId(), variety);

            if (order == null || order.orderId == null) {
                throw new RuntimeException("Cancel order failed — null response from broker");
            }

            JSONObject response = new JSONObject();
            response.put("orderId", order.orderId);
            response.put("status", "CANCELLED");
            return response;

        } catch (Exception e) {
            log.error("AngelOne cancel order failed: {}", e.getMessage(), e);
            throw new RuntimeException("Cancel order failed: " + e.getMessage(), e);
        }
    }

    // ─── ORDER HISTORY ───────────────────────────────────────────────────────
    public JSONObject getOrderHistory(AngelOneOrderHistoryRequest request) {
        try {
            SmartConnect smartConnect = new SmartConnect(request.getApiKey());
            smartConnect.setAccessToken(request.getAccessToken());

            JSONObject response = smartConnect.getOrderHistory();

            if (response == null) {
                throw new RuntimeException("Failed to fetch order history");
            }

            return response;

        } catch (Exception e) {
            log.error("AngelOne order history failed: {}", e.getMessage(), e);
            throw new RuntimeException("Order history failed: " + e.getMessage(), e);
        }
    }

    // ─── LTP ─────────────────────────────────────────────────────────────────
    public JSONObject getLTP(AngelOneLtpRequest request) {
        try {
            log.info("AngelOne LTP request | exchange={} symbol={} token={}",
                    request.getExchange(), request.getTradingSymbol(), request.getSymbolToken());

            JSONObject params = new JSONObject();
            params.put("exchange", request.getExchange());
            params.put("tradingsymbol", request.getTradingSymbol());
            params.put("symboltoken", request.getSymbolToken());

            String url = routes.get("api.ltp.data");
            JSONObject response = apiRequestHandler.postRequest(
                    request.getApiKey(), url, params, request.getAccessToken());

            if (response.isNull("data")) {
                return new JSONObject();
            }

            log.info("AngelOne LTP success | symbol={}", request.getTradingSymbol());
            return response.getJSONObject("data");

        } catch (Exception | SmartAPIException e) {
            log.error("AngelOne LTP failed: {}", e.getMessage());
            return new JSONObject();
        }
    }

    // ─── CONVERT POSITION ────────────────────────────────────────────────────
    public JSONObject convertPosition(AngelOneConvertPositionRequest request) {
        try {
            log.info("AngelOne convert position initiated | symbol={} {} -> {}",
                    request.getTradingsymbol(),
                    request.getOldproducttype(),
                    request.getNewproducttype());

            JSONObject params = new JSONObject();
            params.put("exchange",        request.getExchange());
            params.put("symboltoken",     request.getSymboltoken());
            params.put("oldproducttype",  request.getOldproducttype());
            params.put("newproducttype",  request.getNewproducttype());
            params.put("tradingsymbol",   request.getTradingsymbol());
            params.put("symbolname",      request.getSymbolname());
            params.put("instrumenttype",  request.getInstrumenttype() != null ? request.getInstrumenttype() : "");
            params.put("priceden",        request.getPriceden());
            params.put("pricenum",        request.getPricenum());
            params.put("genden",          request.getGenden());
            params.put("gennum",          request.getGennum());
            params.put("precision",       request.getPrecision());
            params.put("multiplier",      request.getMultiplier());
            params.put("boardlotsize",    request.getBoardlotsize());
            params.put("buyqty",          request.getBuyqty());
            params.put("sellqty",         request.getSellqty());
            params.put("buyamount",       request.getBuyamount());
            params.put("sellamount",      request.getSellamount());
            params.put("transactiontype", request.getTransactiontype());
            params.put("quantity",        request.getQuantity());
            params.put("type",            request.getType());

            String url = routes.get("api.order.rms.position.convert");
            JSONObject response = apiRequestHandler.postRequest(
                    request.getApiKey(), url, params, request.getAccessToken());

            if (response.isNull("data")) {
                return new JSONObject();
            }

            log.info("AngelOne convert position success | symbol={}", request.getTradingsymbol());
            return response;

        } catch (Exception | SmartAPIException e) {
            log.error("AngelOne convert position failed: {}", e.getMessage());
            return new JSONObject();
        }
    }
}