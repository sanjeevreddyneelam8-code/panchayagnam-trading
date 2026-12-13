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

    @Autowired(required = false)
    private com.py.utils.ProfitmartMicroserviceClient profitmartMicroserviceClient;

    @Autowired(required = false)
    private com.py.service.PySubscriptionLifecycleService subscriptionLifecycleService;

    @Autowired(required = false)
    private com.py.ipconfig.service.BrokerProxyHttpService brokerProxyHttpService;

    // Track processed order IDs and website-initiated order IDs so website trades are NEVER double-executed
    private static final Set<String> WEBSITE_HANDLED_ORDER_IDS = ConcurrentHashMap.newKeySet();
    private final Set<String> processedOrderIds = ConcurrentHashMap.newKeySet();
    private final Set<Long> initializedMasterIds = ConcurrentHashMap.newKeySet();

    private volatile boolean crossUserCleanupCompleted = false;

    public static void markWebsiteHandledOrder(String orderId) {
        if (orderId != null && !orderId.isBlank()) {
            WEBSITE_HANDLED_ORDER_IDS.add(orderId.trim());
        }
    }

    /**
     * Purges any legacy/contaminated py_copy_trading_child_accounts row whose clientId
     * does not actually belong to the same pyUserId in py_broker_master_accounts.
     */
    @org.springframework.context.event.EventListener(org.springframework.boot.context.event.ApplicationReadyEvent.class)
    public void purgeCrossUserChildAccountsOnStartup() {
        purgeCrossUserChildAccounts();
    }

    public int purgeCrossUserChildAccounts() {
        if (pyBrokerAccountRepository == null || childAccountRepository == null) {
            return 0;
        }
        try {
            Map<Long, Set<String>> ownedByUser = new HashMap<>();
            for (PyBrokerAccountEntity acc : pyBrokerAccountRepository.findAllWithUser()) {
                if (acc.getPyUser() == null || acc.getPyUser().getId() == null || acc.getClientId() == null) continue;
                ownedByUser.computeIfAbsent(acc.getPyUser().getId(), k -> new HashSet<>())
                        .add(acc.getClientId().trim().toUpperCase());
            }
            List<PyCopyTradingChildAccountEntity> badRows = new ArrayList<>();
            for (PyCopyTradingChildAccountEntity child : childAccountRepository.findAll()) {
                Long childPyId = child.getPyUserId();
                String cidUpper = child.getClientId() != null ? child.getClientId().trim().toUpperCase() : "";
                Set<String> validSet = childPyId != null ? ownedByUser.get(childPyId) : null;
                if (childPyId == null || cidUpper.isEmpty() || validSet == null || !validSet.contains(cidUpper)) {
                    badRows.add(child);
                }
            }
            if (!badRows.isEmpty()) {
                childAccountRepository.deleteAll(badRows);
                log.warn("[SECURITY CLEANUP] Removed {} cross-user/orphan child row(s) from py_copy_trading_child_accounts", badRows.size());
            }
            crossUserCleanupCompleted = true;
            return badRows.size();
        } catch (Exception e) {
            log.warn("Cross-user child cleanup skipped: {}", e.getMessage());
            return 0;
        }
    }

    /**
     * Polls active Master Demat accounts (AngelOne or Profitmart) order history every 2.5 seconds.
     * When the Master executes an order in their mobile app, this service automatically
     * detects the new order and replicates it across all active child accounts!
     */
    @Scheduled(fixedDelay = 2500, initialDelay = 10000)
    public void pollMasterOrdersAndReplicateToChildren() {
        try {
            if (pyBrokerAccountRepository == null) {
                return;
            }
            if (!crossUserCleanupCompleted) {
                purgeCrossUserChildAccounts();
            }

            List<PyBrokerAccountEntity> allAccounts = pyBrokerAccountRepository.findAll();
            // Pick explicit Master accounts (isOwn == true) strictly per login pyUser
            Map<Long, List<PyBrokerAccountEntity>> byUser = new LinkedHashMap<>();
            for (PyBrokerAccountEntity a : allAccounts) {
                if (a.getActive() != null && !Boolean.TRUE.equals(a.getActive())) continue;
                if (a.getPyUser() == null || a.getPyUser().getId() == null) continue;
                Long uid = a.getPyUser().getId();
                byUser.computeIfAbsent(uid, k -> new ArrayList<>()).add(a);
            }

            List<PyBrokerAccountEntity> masterAccounts = new ArrayList<>();
            for (List<PyBrokerAccountEntity> userAccs : byUser.values()) {
                List<PyBrokerAccountEntity> ownList = userAccs.stream()
                        .filter(a -> Boolean.TRUE.equals(a.getIsOwn())
                                && (a.getBrokerType() == BrokerType.ANGELONE || a.getBrokerType() == BrokerType.PROFITMART))
                        .toList();
                if (!ownList.isEmpty()) {
                    masterAccounts.addAll(ownList);
                } else {
                    userAccs.stream()
                            .filter(a -> a.getBrokerType() == BrokerType.ANGELONE || a.getBrokerType() == BrokerType.PROFITMART)
                            .findFirst()
                            .ifPresent(masterAccounts::add);
                }
            }

            for (PyBrokerAccountEntity master : masterAccounts) {
                if ("DISCONNECTED".equalsIgnoreCase(master.getLastLoginStatus())) {
                    continue;
                }
                if (pyTokenValidationService != null && pyTokenValidationService.isInLoginCooldown(master.getId())) {
                    continue;
                }
                String token = pyTokenValidationService != null
                        ? pyTokenValidationService.getValidAccessToken(master.getId())
                        : (master.getToken() != null ? master.getToken().getAccessToken() : null);
                if (token == null || token.isBlank() || token.startsWith("PAPER-")) {
                    continue;
                }

                JSONArray data = null;
                boolean isProfitmartMaster = master.getBrokerType() == BrokerType.PROFITMART;
                if (isProfitmartMaster) {
                    if (profitmartMicroserviceClient == null) continue;
                    try {
                        data = profitmartMicroserviceClient.getOrderBook(BrokerType.PROFITMART, master.getClientId(), token.trim()).get();
                    } catch (Exception ex) {
                        continue;
                    }
                } else {
                    if (angelOneApisService == null || master.getSecret() == null
                            || master.getSecret().getApiKey() == null || master.getSecret().getApiKey().isBlank()) {
                        continue;
                    }
                    AngelOneOrderHistoryRequest req = new AngelOneOrderHistoryRequest();
                    req.setApiKey(master.getSecret().getApiKey().trim());
                    req.setAccessToken(token.trim());

                    JSONObject orderHistory;
                    try {
                        orderHistory = brokerProxyHttpService != null
                                ? brokerProxyHttpService.runWithProxyContext(null, master.getClientId(), () -> angelOneApisService.getOrderHistory(req))
                                : angelOneApisService.getOrderHistory(req);
                    } catch (Exception ex) {
                        String errMsg = ex.getMessage() != null ? ex.getMessage() : "";
                        if (pyTokenValidationService != null
                                && !pyTokenValidationService.isInLoginCooldown(master.getId())
                                && (errMsg.contains("AG8001") || errMsg.contains("AG8002")
                                || errMsg.contains("AB1010") || errMsg.toLowerCase().contains("token"))) {
                            try {
                                String refreshed = pyTokenValidationService.refreshTokenInNewTransaction(master);
                                if (refreshed != null && !refreshed.isBlank()) {
                                    req.setAccessToken(refreshed.trim());
                                    orderHistory = brokerProxyHttpService != null
                                            ? brokerProxyHttpService.runWithProxyContext(null, master.getClientId(), () -> angelOneApisService.getOrderHistory(req))
                                            : angelOneApisService.getOrderHistory(req);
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
                    if (orderHistory != null) {
                        data = orderHistory.optJSONArray("data");
                    }
                }

                // On first poll for this master account, seed existing historical orders
                if (!initializedMasterIds.contains(master.getId())) {
                    if (data != null) {
                        for (int i = 0; i < data.length(); i++) {
                            JSONObject o = data.optJSONObject(i);
                            if (o != null) {
                                String oid = o.optString("orderid", o.optString("norenordno", "")).trim();
                                String uoid = o.optString("uniqueorderid", "").trim();
                                if (!oid.isBlank()) processedOrderIds.add(oid);
                                if (!uoid.isBlank()) processedOrderIds.add(uoid);
                            }
                        }
                    }
                    initializedMasterIds.add(master.getId());
                    log.info("MasterMobileCopyTradingService initialized for {} master {} ({}). Seeded {} historical orders.",
                            master.getBrokerType(), master.getClientId(), master.getId(), data != null ? data.length() : 0);
                    continue;
                }

                if (data == null || data.length() == 0) continue;

                // Check for new orders placed externally on Master's mobile app/web
                for (int i = 0; i < data.length(); i++) {
                    JSONObject orderObj = data.optJSONObject(i);
                    if (orderObj == null) continue;

                    String orderId = orderObj.optString("orderid", orderObj.optString("norenordno", "")).trim();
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

                    // Skip rejected / cancelled orders; mirror filled, open limit, trigger pending, or AMO orders once
                    if (orderStatus.contains("REJECT") || orderStatus.contains("CANCEL")) {
                        processedOrderIds.add(orderId);
                        if (!uniqueOrderId.isBlank()) processedOrderIds.add(uniqueOrderId);
                        continue;
                    }
                    boolean isExecutableStatus = "COMPLETE".equals(orderStatus) || "COMPLETED".equals(orderStatus)
                            || "FILLED".equals(orderStatus) || "TRADED".equals(orderStatus)
                            || "EXECUTED".equals(orderStatus) || "OPEN".equals(orderStatus)
                            || "PENDING".equals(orderStatus) || "TRIGGER PENDING".equals(orderStatus)
                            || "OPEN PENDING".equals(orderStatus) || "PUT ORDER REQ RECEIVED".equals(orderStatus)
                            || "VALIDATION PENDING".equals(orderStatus)
                            || orderStatus.contains("AMO") || orderStatus.contains("AFTER MARKET");
                    if (!isExecutableStatus) {
                        continue;
                    }

                    // Mark as processed immediately to prevent duplicate runs
                    processedOrderIds.add(orderId);
                    if (!uniqueOrderId.isBlank()) processedOrderIds.add(uniqueOrderId);

                    String tradingSymbol = orderObj.optString("tradingsymbol", orderObj.optString("tsym", "")).trim().toUpperCase();
                    String symbolToken = orderObj.optString("symboltoken", orderObj.optString("token", "")).trim();
                    String rawTran = orderObj.optString("transactiontype", orderObj.optString("trantype", "BUY")).trim().toUpperCase();
                    String transactionType = ("B".equals(rawTran) || "BUY".equals(rawTran)) ? "BUY" : "SELL";
                    int masterQty = Math.max(1, parseIntSafe(orderObj.opt("quantity"),
                            parseIntSafe(orderObj.opt("qty"), parseIntSafe(orderObj.opt("filledshares"), 1))));
                    double avgP = parseDoubleSafe(orderObj.opt("averageprice") != null ? orderObj.opt("averageprice") : orderObj.opt("avgprc"));
                    double ordP = parseDoubleSafe(orderObj.opt("price") != null ? orderObj.opt("price") : orderObj.opt("prc"));
                    double price = avgP > 0.0 ? avgP : ordP;
                    String exchange = orderObj.optString("exchange", orderObj.optString("exch", "NSE")).trim().toUpperCase();
                    boolean isDerivExchange = "NFO".equals(exchange) || "BFO".equals(exchange) || "MCX".equals(exchange);

                    String rawProd = orderObj.optString("producttype", orderObj.optString("prd", isDerivExchange ? "CARRYFORWARD" : "DELIVERY")).trim().toUpperCase();
                    String productType = switch (rawProd) {
                        case "CNC", "C", "DELIVERY" -> isDerivExchange ? "CARRYFORWARD" : "DELIVERY";
                        case "MIS", "I", "INTRADAY" -> "INTRADAY";
                        case "NRML", "M", "CARRYFORWARD", "MARGIN" -> "CARRYFORWARD";
                        default -> rawProd;
                    };
                    String rawOrdType = orderObj.optString("ordertype", orderObj.optString("prctyp", "MARKET")).trim().toUpperCase();
                    String orderType = (rawOrdType.contains("MKT") || rawOrdType.contains("MARKET")) ? "MARKET" : "LIMIT";
                    if ("MARKET".equals(orderType)) {
                        price = 0.0;
                    }
                    String rawVariety = orderObj.optString("variety", "NORMAL").trim().toUpperCase();
                    boolean isAmo = "AMO".equals(rawVariety) || orderStatus.contains("AMO") || orderStatus.contains("AFTER MARKET");

                    log.info("🎯 [Master Mobile Copy] Detected external {} order! orderId={}, symbol={}, token={}, exch={}, side={}, qty={}, price={}, status={}",
                            master.getBrokerType(), orderId, tradingSymbol, symbolToken, exchange, transactionType, masterQty, price, orderStatus);

                    // Strict per-login isolation: never fall back to user 1L
                    if (master.getPyUser() == null || master.getPyUser().getId() == null) {
                        continue;
                    }
                    Long pyUserId = master.getPyUser().getId();
                    if (subscriptionLifecycleService != null) {
                        try {
                            subscriptionLifecycleService.assertTradingAllowedForUser(pyUserId, master);
                        } catch (IllegalStateException subBlocked) {
                            log.info("[Master Mobile Copy] Skipped replication for pyUserId={}: {}", pyUserId, subBlocked.getMessage());
                            continue;
                        }
                    }
                    List<PyCopyTradingChildAccountEntity> allConfiguredChildren = childAccountRepository != null
                            ? childAccountRepository.findByPyUserIdOrderByCreatedAtAsc(pyUserId)
                            : List.of();
                    Map<String, PyCopyTradingChildAccountEntity> configByCid = new LinkedHashMap<>();
                    for (PyCopyTradingChildAccountEntity c : allConfiguredChildren) {
                        if (c.getClientId() != null && !c.getClientId().isBlank()) {
                            configByCid.put(c.getClientId().trim().toUpperCase(), c);
                        }
                    }

                    List<PyCopyTradingChildAccountEntity> children = new ArrayList<>();
                    List<PyBrokerAccountEntity> userBrokers = pyBrokerAccountRepository.findByPyUserIdOrderByIsOwnDesc(pyUserId);
                    for (PyBrokerAccountEntity acc : userBrokers) {
                        if (acc.getClientId() == null || acc.getClientId().isBlank()) continue;
                        String cidUpper = acc.getClientId().trim().toUpperCase();
                        if (cidUpper.equals(master.getClientId().trim().toUpperCase())) continue;
                        if (acc.getActive() != null && !Boolean.TRUE.equals(acc.getActive())) continue;
                        PyCopyTradingChildAccountEntity cfg = configByCid.get(cidUpper);
                        if (cfg != null) {
                            if (Boolean.TRUE.equals(cfg.getActive())) {
                                children.add(cfg);
                            }
                        } else {
                            PyCopyTradingChildAccountEntity autoChild = new PyCopyTradingChildAccountEntity();
                            autoChild.setClientId(cidUpper);
                            autoChild.setBroker(acc.getBrokerType() != null ? acc.getBrokerType().name() : "ANGELONE");
                            autoChild.setName(acc.getUserName() != null ? acc.getUserName() : cidUpper);
                            autoChild.setMultiplier(1.0);
                            autoChild.setCopyMode("ALL");
                            autoChild.setActive(true);
                            children.add(autoChild);
                        }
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
                            if (childAccOpt.isPresent()
                                    && childAccOpt.get().getPyUser() != null
                                    && pyUserId.equals(childAccOpt.get().getPyUser().getId())
                                    && pyBrokerAccountService != null) {
                                IndividualOrderRequest childReq = new IndividualOrderRequest();
                                childReq.setAccId(childAccOpt.get().getId());
                                childReq.setClientId(child.getClientId());
                                childReq.setTradingSymbol(tradingSymbol);
                                childReq.setSymbolToken(isProfitmartMaster ? "" : symbolToken);
                                childReq.setExchange(exchange);
                                childReq.setQuantity(childQty);
                                childReq.setOrderType(orderType);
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
