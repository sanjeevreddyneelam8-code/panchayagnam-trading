package com.py.service.impl;

import com.py.brokers.angel.client.service.AngelOneApisService;
import com.py.brokers.angel.dto.AngelOneOrderHistoryRequest;
import com.py.common.enums.BrokerType;
import com.py.demataccount.entity.PyBrokerAccountEntity;
import com.py.demataccount.entity.PyCopyTradingChildAccountEntity;
import com.py.demataccount.repository.PyBrokerAccountRepository;
import com.py.demataccount.repository.PyCopyTradingChildAccountRepository;
import com.py.demataccount.service.PyBrokerAccountService;
import com.py.easytrade.dto.IndividualOrderRequest;
import com.py.easytrade.repository.IndividualOrderAuditRepository;
import com.py.tokensValidation.PyTokenValidationService;
import org.apache.logging.log4j.LogManager;
import org.apache.logging.log4j.Logger;
import org.json.JSONArray;
import org.json.JSONObject;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.scheduling.annotation.EnableScheduling;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;

import java.time.DayOfWeek;
import java.time.LocalTime;
import java.time.ZoneId;
import java.time.ZonedDateTime;
import java.util.*;
import java.util.concurrent.ConcurrentHashMap;

@Service
@EnableScheduling
public class MasterMobileCopyTradingService {

    private static final Logger log = LogManager.getLogger(MasterMobileCopyTradingService.class);

    @Autowired
    private PyBrokerAccountRepository pyBrokerAccountRepository;

    @Autowired(required = false)
    private PyCopyTradingChildAccountRepository childAccountRepository;

    @Autowired(required = false)
    private AngelOneApisService angelOneApisService;

    @Autowired(required = false)
    private PyTokenValidationService pyTokenValidationService;

    @Autowired(required = false)
    private PyBrokerAccountService pyBrokerAccountService;

    @Autowired(required = false)
    private IndividualOrderAuditRepository individualOrderAuditRepository;

    // Track processed order IDs and website-initiated order IDs so website trades are NEVER double-executed
    private static final Set<String> WEBSITE_HANDLED_ORDER_IDS = ConcurrentHashMap.newKeySet();
    private final Set<String> processedOrderIds = ConcurrentHashMap.newKeySet();
    private final Set<Long> initializedMasterIds = ConcurrentHashMap.newKeySet();

    public static void markWebsiteHandledOrder(String orderId) {
        if (orderId != null && !orderId.isBlank()) {
            WEBSITE_HANDLED_ORDER_IDS.add(orderId.trim());
        }
    }

    /**
     * Polls the Master Demat account order history every 4 seconds.
     * When the Master executes an order in their mobile app, this service automatically
     * detects the newly completed order and replicates it across all active child accounts!
     */
    @Scheduled(fixedDelay = 4000, initialDelay = 12000)
    public void pollMasterOrdersAndReplicateToChildren() {
        try {
            // Check IST market hours (09:15 - 15:35 on weekdays)
            ZoneId istZone = ZoneId.of("Asia/Kolkata");
            ZonedDateTime nowIst = ZonedDateTime.now(istZone);
            boolean isWeekend = (nowIst.getDayOfWeek() == DayOfWeek.SATURDAY || nowIst.getDayOfWeek() == DayOfWeek.SUNDAY);
            LocalTime time = nowIst.toLocalTime();
            boolean isTradingHours = !isWeekend && !time.isBefore(LocalTime.of(9, 14)) && !time.isAfter(LocalTime.of(15, 35));

            if (angelOneApisService == null || pyBrokerAccountRepository == null) {
                return;
            }

            // Find all active Master accounts (isOwn = true or default)
            List<PyBrokerAccountEntity> masterAccounts = pyBrokerAccountRepository.findAll().stream()
                    .filter(a -> (a.getIsOwn() == null || Boolean.TRUE.equals(a.getIsOwn()))
                            && (a.getActive() == null || Boolean.TRUE.equals(a.getActive()))
                            && a.getBrokerType() == BrokerType.ANGELONE
                            && a.getSecret() != null
                            && a.getSecret().getApiKey() != null
                            && !a.getSecret().getApiKey().isBlank())
                    .toList();

            for (PyBrokerAccountEntity master : masterAccounts) {
                String token = pyTokenValidationService != null ? pyTokenValidationService.getValidAccessToken(master.getId()) : null;
                if (token == null && master.getToken() != null) {
                    token = master.getToken().getAccessToken();
                }
                if (token == null || token.isBlank() || token.startsWith("PAPER-")) {
                    continue;
                }

                AngelOneOrderHistoryRequest req = new AngelOneOrderHistoryRequest();
                req.setApiKey(master.getSecret().getApiKey().trim());
                req.setAccessToken(token.trim());

                JSONObject orderHistory;
                try {
                    orderHistory = angelOneApisService.getOrderHistory(req);
                } catch (Exception ex) {
                    String errMsg = ex.getMessage() != null ? ex.getMessage() : "";
                    if (pyTokenValidationService != null && (errMsg.contains("AG8001") || errMsg.contains("AG8002")
                            || errMsg.toLowerCase().contains("unauthorized") || errMsg.toLowerCase().contains("token"))) {
                        try {
                            String refreshed = pyTokenValidationService.refreshTokenInNewTransaction(master);
                            if (refreshed != null && !refreshed.isBlank()) {
                                req.setAccessToken(refreshed.trim());
                                orderHistory = angelOneApisService.getOrderHistory(req);
                            } else {
                                continue;
                            }
                        } catch (Exception retryEx) {
                            continue;
                        }
                    } else {
                        continue;
                    }
                }

                if (orderHistory == null) continue;
                JSONArray data = orderHistory.optJSONArray("data");

                // On first poll for this master account, seed existing historical orders (even if 0 orders today!)
                // so the very first live order placed on mobile later WILL be replicated!
                if (!initializedMasterIds.contains(master.getId())) {
                    if (data != null) {
                        for (int i = 0; i < data.length(); i++) {
                            JSONObject o = data.optJSONObject(i);
                            if (o != null) {
                                String oid = o.optString("orderid", "").trim();
                                String uoid = o.optString("uniqueorderid", "").trim();
                                if (!oid.isBlank()) processedOrderIds.add(oid);
                                if (!uoid.isBlank()) processedOrderIds.add(uoid);
                            }
                        }
                    }
                    initializedMasterIds.add(master.getId());
                    log.info("MasterMobileCopyTradingService initialized for master {} ({}). Seeded {} historical orders.",
                            master.getClientId(), master.getId(), data != null ? data.length() : 0);
                    continue;
                }

                if (data == null || data.length() == 0) continue;

                // Check for new orders placed externally on Angel One app/web (even stocks not listed on our site!)
                for (int i = 0; i < data.length(); i++) {
                    JSONObject orderObj = data.optJSONObject(i);
                    if (orderObj == null) continue;

                    String orderId = orderObj.optString("orderid", "").trim();
                    String uniqueOrderId = orderObj.optString("uniqueorderid", "").trim();
                    String orderStatus = orderObj.optString("orderstatus", orderObj.optString("status", "")).trim().toUpperCase();

                    if (orderId.isBlank() || processedOrderIds.contains(orderId)
                            || (!uniqueOrderId.isBlank() && processedOrderIds.contains(uniqueOrderId))) {
                        continue;
                    }
                    if (WEBSITE_HANDLED_ORDER_IDS.contains(orderId)
                            || (!uniqueOrderId.isBlank() && WEBSITE_HANDLED_ORDER_IDS.contains(uniqueOrderId))
                            || (individualOrderAuditRepository != null
                                && individualOrderAuditRepository.findFirstByOrderIdOrderByExecutedAtDesc(orderId).isPresent())) {
                        processedOrderIds.add(orderId);
                        if (!uniqueOrderId.isBlank()) processedOrderIds.add(uniqueOrderId);
                        continue;
                    }

                    // Skip rejected / cancelled orders; mirror filled, open limit, or AMO orders once
                    if (orderStatus.contains("REJECT") || orderStatus.contains("CANCEL")) {
                        processedOrderIds.add(orderId);
                        if (!uniqueOrderId.isBlank()) processedOrderIds.add(uniqueOrderId);
                        continue;
                    }
                    boolean isExecutableStatus = "COMPLETE".equals(orderStatus) || "COMPLETED".equals(orderStatus)
                            || "FILLED".equals(orderStatus) || "TRADED".equals(orderStatus)
                            || "EXECUTED".equals(orderStatus) || "OPEN".equals(orderStatus)
                            || orderStatus.contains("AMO") || orderStatus.contains("AFTER MARKET");
                    if (!isExecutableStatus) {
                        continue;
                    }

                    // Mark as processed immediately to prevent duplicate runs
                    processedOrderIds.add(orderId);
                    if (!uniqueOrderId.isBlank()) processedOrderIds.add(uniqueOrderId);

                    String tradingSymbol = orderObj.optString("tradingsymbol", "").trim().toUpperCase();
                    String symbolToken = orderObj.optString("symboltoken", "").trim();
                    String transactionType = orderObj.optString("transactiontype", "BUY").trim().toUpperCase();
                    int masterQty = Math.max(1, parseIntSafe(orderObj.opt("quantity"), parseIntSafe(orderObj.opt("filledshares"), 1)));
                    double avgP = parseDoubleSafe(orderObj.opt("averageprice"));
                    double ordP = parseDoubleSafe(orderObj.opt("price"));
                    double price = avgP > 0.0 ? avgP : ordP;
                    String rawProd = orderObj.optString("producttype", "DELIVERY").trim().toUpperCase();
                    String productType = switch (rawProd) {
                        case "CNC" -> "DELIVERY";
                        case "MIS" -> "INTRADAY";
                        case "NRML" -> "CARRYFORWARD";
                        default -> rawProd;
                    };
                    String exchange = orderObj.optString("exchange", "NSE").trim().toUpperCase();
                    String orderType = orderObj.optString("ordertype", "MARKET").trim().toUpperCase();
                    String rawVariety = orderObj.optString("variety", "NORMAL").trim().toUpperCase();
                    boolean isAmo = "AMO".equals(rawVariety) || orderStatus.contains("AMO") || orderStatus.contains("AFTER MARKET");

                    log.info("🎯 [Master Mobile Copy] Detected external AngelOne order! orderId={}, symbol={}, token={}, exch={}, side={}, qty={}, price={}, status={}",
                            orderId, tradingSymbol, symbolToken, exchange, transactionType, masterQty, price, orderStatus);

                    // Fetch configured children strictly respecting PAUSED (active=false) state
                    Long pyUserId = master.getPyUser() != null ? master.getPyUser().getId() : 1L;
                    List<PyCopyTradingChildAccountEntity> allConfiguredChildren = childAccountRepository != null
                            ? childAccountRepository.findByPyUserIdOrderByCreatedAtAsc(pyUserId)
                            : List.of();

                    List<PyCopyTradingChildAccountEntity> children;
                    if (!allConfiguredChildren.isEmpty()) {
                        Map<String, PyCopyTradingChildAccountEntity> dedupActive = new LinkedHashMap<>();
                        for (PyCopyTradingChildAccountEntity c : allConfiguredChildren) {
                            if (c.getClientId() == null || !Boolean.TRUE.equals(c.getActive())) continue;
                            dedupActive.putIfAbsent(c.getClientId().trim().toUpperCase(), c);
                        }
                        children = new ArrayList<>(dedupActive.values());
                    } else if (pyBrokerAccountRepository != null) {
                        children = pyBrokerAccountRepository.findByPyUserIdOrderByIsOwnDesc(pyUserId).stream()
                                .filter(a -> !Boolean.TRUE.equals(a.getIsOwn()) && (a.getActive() == null || Boolean.TRUE.equals(a.getActive())))
                                .map(a -> {
                                    PyCopyTradingChildAccountEntity c = new PyCopyTradingChildAccountEntity();
                                    c.setClientId(a.getClientId());
                                    c.setBroker(a.getBrokerType() != null ? a.getBrokerType().name() : "ANGELONE");
                                    c.setName(a.getUserName() != null ? a.getUserName() : a.getClientId());
                                    c.setMultiplier(1.0);
                                    c.setCopyMode("ALL");
                                    c.setActive(true);
                                    return c;
                                })
                                .toList();
                    } else {
                        children = List.of();
                    }

                    if (children.isEmpty()) {
                        log.info("[Master Mobile Copy] No active follower child accounts configured for pyUserId={}", pyUserId);
                        continue;
                    }

                    // Replicate trade across each active child account
                    for (PyCopyTradingChildAccountEntity child : children) {
                        try {
                            if (child.getClientId().trim().equalsIgnoreCase(master.getClientId().trim())) continue;
                            double multiplier = child.getMultiplier() != null && child.getMultiplier() > 0 ? child.getMultiplier() : 1.0;
                            int childQty = (int) Math.max(1, Math.round(masterQty * multiplier));
                            String childSide = transactionType;
                            if ("INVERSE".equalsIgnoreCase(child.getCopyMode())) {
                                childSide = "BUY".equalsIgnoreCase(transactionType) ? "SELL" : "BUY";
                            }

                            log.info("🚀 [Master Mobile Copy] Replicating to Child [{}] ({}x multiplier) -> {} {} Qty {}",
                                    child.getClientId(), multiplier, childSide, childQty, tradingSymbol);

                            Optional<PyBrokerAccountEntity> childAccOpt = pyBrokerAccountRepository.findByClientIdIgnoreCase(child.getClientId().trim());
                            if (childAccOpt.isPresent() && pyBrokerAccountService != null) {
                                IndividualOrderRequest childReq = new IndividualOrderRequest();
                                childReq.setAccId(childAccOpt.get().getId());
                                childReq.setClientId(child.getClientId());
                                childReq.setTradingSymbol(tradingSymbol);
                                childReq.setSymbolToken(symbolToken);
                                childReq.setExchange(exchange);
                                childReq.setQuantity(childQty);
                                childReq.setOrderType(orderType.contains("MARKET") ? "MARKET" : "LIMIT");
                                childReq.setPrice(price);
                                childReq.setProductType(productType);
                                childReq.setVariety(isAmo ? "AMO" : "NORMAL");
                                childReq.setAmo(isAmo ? "Y" : "N");
                                childReq.setIdempotencyKey("MOBILE-COPY-" + child.getClientId().trim().toUpperCase() + "-" + orderId);

                                pyBrokerAccountService.placeIndividualOrder(childReq, childSide);
                                log.info("✅ [Master Mobile Copy] Order placed successfully for child {}", child.getClientId());
                            }
                        } catch (Exception childEx) {
                            log.error("❌ [Master Mobile Copy] Failed to replicate order for child {}: {}", child.getClientId(), childEx.getMessage());
                        }
                    }
                }
            }
        } catch (Exception e) {
            log.warn("MasterMobileCopyTradingService cycle warning: {}", e.getMessage());
        }
    }

    private int parseIntSafe(Object val, int fallback) {
        if (val == null || JSONObject.NULL.equals(val)) return fallback;
        if (val instanceof Number n) return n.intValue();
        try {
            return (int) Math.round(Double.parseDouble(val.toString().trim()));
        } catch (Exception e) {
            return fallback;
        }
    }

    private double parseDoubleSafe(Object val) {
        if (val == null || JSONObject.NULL.equals(val)) return 0.0;
        if (val instanceof Number n) return n.doubleValue();
        try {
            return Double.parseDouble(val.toString().trim());
        } catch (Exception e) {
            return 0.0;
        }
    }
}
