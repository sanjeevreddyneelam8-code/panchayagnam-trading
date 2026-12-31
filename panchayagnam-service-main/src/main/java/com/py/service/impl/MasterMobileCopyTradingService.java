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
import java.util.concurrent.CompletableFuture;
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

    // Parent-to-Child Position-Sync Auto-Exit tracking (closes orphaned child positions whenever Master closes)
    private record MasterPosSnapshot(String canonicalKey, String rawSymbol, String exchange, int netQty, String productType) {}
    private record PendingMasterExit(Long masterAccId, Long pyUserId, MasterPosSnapshot closedPos, long detectedAtMs, int attempts) {}

    private final Map<Long, Map<String, MasterPosSnapshot>> prevMasterOpenPositions = new ConcurrentHashMap<>();
    private final Set<Long> initializedPositionMasters = ConcurrentHashMap.newKeySet();
    private final Map<String, PendingMasterExit> pendingMasterExits = new ConcurrentHashMap<>();
    private final Map<String, Long> childAutoExitCooldownMs = new ConcurrentHashMap<>();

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
                        .filter(a -> Boolean.TRUE.equals(a.getIsOwn()) && a.getBrokerType() != null)
                        .toList();
                if (!ownList.isEmpty()) {
                    masterAccounts.addAll(ownList);
                } else {
                    userAccs.stream()
                            .filter(a -> a.getBrokerType() == BrokerType.ANGELONE || a.getBrokerType() == BrokerType.PROFITMART)
                            .findFirst()
                            .ifPresentOrElse(masterAccounts::add, () ->
                                    userAccs.stream().filter(a -> a.getBrokerType() != null).findFirst().ifPresent(masterAccounts::add));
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
                boolean isProfitmartMaster = master.getBrokerType() == BrokerType.PROFITMART
                        || master.getBrokerType() == BrokerType.SHOONYA
                        || master.getBrokerType() == BrokerType.FLATTRADE;
                boolean isAngelMaster = master.getBrokerType() == BrokerType.ANGELONE;
                if (isProfitmartMaster) {
                    if (profitmartMicroserviceClient == null) continue;
                    try {
                        data = profitmartMicroserviceClient.getOrderBook(master.getBrokerType(), master.getClientId(), token.trim()).get();
                    } catch (Exception ex) {
                        continue;
                    }
                } else if (isAngelMaster) {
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
                } else if (pyBrokerAccountService != null) {
                    try {
                        JSONObject orderHistory = pyBrokerAccountService.getOrderHistory(master.getId());
                        if (orderHistory != null) {
                            data = orderHistory.optJSONArray("data");
                        }
                    } catch (Exception ex) {
                        continue;
                    }
                } else {
                    continue;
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
                    checkMasterPositionsForChildAutoExit(master);
                    log.info("MasterMobileCopyTradingService initialized for {} master {} ({}). Seeded {} historical orders.",
                            master.getBrokerType(), master.getClientId(), master.getId(), data != null ? data.length() : 0);
                    continue;
                }

                if (data == null || data.length() == 0) {
                    checkMasterPositionsForChildAutoExit(master);
                    continue;
                }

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

                    boolean masterFilled = "COMPLETE".equals(orderStatus) || "COMPLETED".equals(orderStatus)
                            || "FILLED".equals(orderStatus) || "TRADED".equals(orderStatus)
                            || "EXECUTED".equals(orderStatus);
                    boolean isOptionOrder = isOptionSymbol(tradingSymbol);
                    int masterLotSize = parseIntSafe(orderObj.opt("lotsize"),
                            parseIntSafe(orderObj.opt("ls"), inferContractLotSize(tradingSymbol, exchange)));

                    if (children.isEmpty()) {
                        log.info("[Master Mobile Copy] No active follower child accounts configured for pyUserId={}", pyUserId);
                        continue;
                    }

                    Map<String, PyBrokerAccountEntity> userBrokerByCid = new HashMap<>();
                    for (PyBrokerAccountEntity ub : userBrokers) {
                        if (ub.getClientId() != null && !ub.getClientId().isBlank()) {
                            userBrokerByCid.putIfAbsent(ub.getClientId().trim().toUpperCase(), ub);
                        }
                    }

                    // Replicate trade across all active child accounts in parallel with lot snapping & retry
                    List<CompletableFuture<Void>> childTasks = new ArrayList<>();
                    for (int cIdx = 0; cIdx < children.size(); cIdx++) {
                        final PyCopyTradingChildAccountEntity child = children.get(cIdx);
                        final int staggerIdx = cIdx;
                        final double finalPrice = price;
                        final String finalOrderType = orderType;
                        childTasks.add(CompletableFuture.runAsync(() -> {
                            try {
                                String cUpper = child.getClientId() != null ? child.getClientId().trim().toUpperCase() : "";
                                if (cUpper.isEmpty() || cUpper.equals(master.getClientId().trim().toUpperCase())) return;
                                PyBrokerAccountEntity childAcc = userBrokerByCid.get(cUpper);
                                if (childAcc == null || pyBrokerAccountService == null) return;
                                if ("DISCONNECTED".equalsIgnoreCase(childAcc.getLastLoginStatus())) {
                                    log.warn("[Master Mobile Copy] Child {} is DISCONNECTED, attempting auto-resync during copy...", cUpper);
                                }

                                if (staggerIdx > 0) {
                                    try { Thread.sleep(Math.min(500L, staggerIdx * 60L)); } catch (InterruptedException ignored) {}
                                }

                                double multiplier = child.getMultiplier() != null && child.getMultiplier() > 0 ? child.getMultiplier() : 1.0;
                                int childQty = snapChildQtyToLot(masterQty, multiplier, masterLotSize, tradingSymbol);
                                String childSide = transactionType;
                                if ("INVERSE".equalsIgnoreCase(child.getCopyMode())) {
                                    childSide = "BUY".equalsIgnoreCase(transactionType) ? "SELL" : "BUY";
                                }

                                boolean sameBroker = childAcc.getBrokerType() != null && childAcc.getBrokerType() == master.getBrokerType();
                                boolean childIsMotilal = childAcc.getBrokerType() == BrokerType.MOTILAL;
                                String childOrderType = (isOptionOrder || childIsMotilal)
                                        ? ((masterFilled || "MARKET".equals(finalOrderType)) && finalPrice > 0 ? "LIMIT" : finalOrderType)
                                        : (masterFilled ? "MARKET" : finalOrderType);
                                double childPrice = 0.0;
                                if ("LIMIT".equals(childOrderType)) {
                                    double refPx = finalPrice > 0 ? finalPrice : 0.0;
                                    if (refPx > 0 && (masterFilled || isOptionOrder)) {
                                        double rawBuf = "SELL".equals(childSide) ? Math.max(0.05, refPx * 0.975) : (refPx * 1.025);
                                        childPrice = snapTick(rawBuf);
                                    } else {
                                        childPrice = refPx;
                                    }
                                }

                                IndividualOrderRequest childReq = new IndividualOrderRequest();
                                childReq.setAccId(childAcc.getId());
                                childReq.setClientId(childAcc.getClientId());
                                childReq.setTradingSymbol(tradingSymbol);
                                childReq.setSymbolToken(sameBroker ? symbolToken : "");
                                childReq.setExchange(exchange);
                                childReq.setQuantity(childQty);
                                childReq.setOrderType(childOrderType);
                                childReq.setPrice(childPrice);
                                childReq.setProductType(productType);
                                childReq.setVariety(isAmo ? "AMO" : "NORMAL");
                                childReq.setAmo(isAmo ? "Y" : "N");
                                childReq.setIdempotencyKey("MOBILE-COPY-" + cUpper + "-" + orderId);

                                log.info("🚀 [Master Mobile Copy] Replicating to Child [{}] ({}x) -> {} {} {} @ {} ({})",
                                        cUpper, multiplier, childSide, childQty, tradingSymbol, childPrice, childOrderType);
                                boolean ok = placeChildOrderWithRetry(childAcc, childReq, childSide);
                                if (ok) {
                                    log.info("✅ [Master Mobile Copy] Child {} filled/submitted for {}", cUpper, tradingSymbol);
                                }
                            } catch (Exception childEx) {
                                log.error("❌ [Master Mobile Copy] Failed to replicate order for child {}: {}", child.getClientId(), childEx.getMessage());
                            }
                        }));
                    }
                    try {
                        CompletableFuture.allOf(childTasks.toArray(new CompletableFuture[0])).join();
                    } catch (Exception ignored) {}
                }

                // Always run Parent-to-Child Position-Sync check so any closed Master position guarantees child exit
                checkMasterPositionsForChildAutoExit(master);
            }
        } catch (Exception e) {
            log.warn("MasterMobileCopyTradingService cycle warning: {}", e.getMessage());
        }
    }

    /**
     * Authoritative Parent -> Child exit safety net.
     * Tracks Master's open positions via normalized position book; whenever Master closes a position
     * (netqty transitions from non-zero to 0 or reverses direction), checks all active Child accounts
     * after a short 3s grace period and automatically squares off any remaining open Child position
     * in the same canonical symbol (handling AngelOne <-> ProfitMart symbol format differences cleanly).
     */
    private void checkMasterPositionsForChildAutoExit(PyBrokerAccountEntity master) {
        if (master == null || master.getId() == null || master.getPyUser() == null || master.getPyUser().getId() == null) {
            return;
        }
        if (pyBrokerAccountService == null) {
            return;
        }
        Long masterId = master.getId();
        Long pyUserId = master.getPyUser().getId();
        try {
            JSONObject posResp = pyBrokerAccountService.getPositions(masterId);
            if (posResp == null || !posResp.optBoolean("status", true)) {
                return;
            }
            JSONArray posArr = posResp.optJSONArray("data");
            Map<String, MasterPosSnapshot> currOpen = new LinkedHashMap<>();
            if (posArr != null) {
                for (int i = 0; i < posArr.length(); i++) {
                    JSONObject p = posArr.optJSONObject(i);
                    if (p == null) continue;
                    String sym = p.optString("tradingsymbol", p.optString("tsym", "")).trim();
                    if (sym.isBlank()) continue;
                    int netQty = parseIntSafe(p.opt("netqty"), 0);
                    if (netQty == 0) {
                        int bq = parseIntSafe(p.opt("buyqty"), parseIntSafe(p.opt("daybuyqty"), 0));
                        int sq = parseIntSafe(p.opt("sellqty"), parseIntSafe(p.opt("daysellqty"), 0));
                        netQty = bq - sq;
                    }
                    if (netQty == 0) continue;
                    String exch = p.optString("exchange", p.optString("exch", "NSE")).trim().toUpperCase();
                    String prod = p.optString("producttype", p.optString("prd", "INTRADAY")).trim().toUpperCase();
                    String canon = canonicalSymbolKey(sym, exch);
                    MasterPosSnapshot prev = currOpen.get(canon);
                    int mergedQty = prev != null ? (prev.netQty() + netQty) : netQty;
                    if (mergedQty != 0) {
                        currOpen.put(canon, new MasterPosSnapshot(canon, sym, exch, mergedQty, prod));
                    } else {
                        currOpen.remove(canon);
                    }
                }
            }

            if (!initializedPositionMasters.contains(masterId)) {
                prevMasterOpenPositions.put(masterId, currOpen);
                initializedPositionMasters.add(masterId);
                return;
            }

            long now = System.currentTimeMillis();
            Map<String, MasterPosSnapshot> prevOpen = prevMasterOpenPositions.getOrDefault(masterId, Map.of());

            // 1. Detect newly closed or direction-flipped positions on Master
            for (Map.Entry<String, MasterPosSnapshot> entry : prevOpen.entrySet()) {
                String canon = entry.getKey();
                MasterPosSnapshot prevSnap = entry.getValue();
                MasterPosSnapshot nowSnap = currOpen.get(canon);
                boolean closedOrFlipped = nowSnap == null
                        || (prevSnap.netQty() > 0 && nowSnap.netQty() <= 0)
                        || (prevSnap.netQty() < 0 && nowSnap.netQty() >= 0);
                if (closedOrFlipped) {
                    String pendingKey = masterId + ":" + canon;
                    pendingMasterExits.putIfAbsent(pendingKey,
                            new PendingMasterExit(masterId, pyUserId, prevSnap, now, 0));
                }
            }

            // If Master re-opened in the same direction, cancel pending exit
            for (String activeCanon : currOpen.keySet()) {
                String pendingKey = masterId + ":" + activeCanon;
                PendingMasterExit pend = pendingMasterExits.get(pendingKey);
                MasterPosSnapshot activeSnap = currOpen.get(activeCanon);
                if (pend != null && activeSnap != null
                        && ((pend.closedPos().netQty() > 0 && activeSnap.netQty() > 0)
                        || (pend.closedPos().netQty() < 0 && activeSnap.netQty() < 0))) {
                    pendingMasterExits.remove(pendingKey);
                }
            }

            prevMasterOpenPositions.put(masterId, currOpen);

            // 2. Process confirmed Master exits (>= 2500ms after flatten so parallel website exits settle first)
            List<String> keysToCheck = new ArrayList<>();
            for (Map.Entry<String, PendingMasterExit> pe : pendingMasterExits.entrySet()) {
                if (masterId.equals(pe.getValue().masterAccId()) && (now - pe.getValue().detectedAtMs()) >= 2500L) {
                    keysToCheck.add(pe.getKey());
                }
            }
            for (String pendingKey : keysToCheck) {
                PendingMasterExit exitEvent = pendingMasterExits.remove(pendingKey);
                if (exitEvent != null) {
                    boolean allChildrenFlat = exitOpenChildPositionsForSymbol(master, exitEvent.pyUserId(), exitEvent.closedPos());
                    if (!allChildrenFlat && exitEvent.attempts() < 3) {
                        pendingMasterExits.putIfAbsent(pendingKey,
                                new PendingMasterExit(masterId, exitEvent.pyUserId(), exitEvent.closedPos(), now, exitEvent.attempts() + 1));
                    }
                }
            }
        } catch (Exception ex) {
            log.debug("Master position sync check skipped for master {}: {}", masterId, ex.getMessage());
        }
    }

    private boolean exitOpenChildPositionsForSymbol(
            PyBrokerAccountEntity master,
            Long pyUserId,
            MasterPosSnapshot closedMasterPos) {
        try {
            if (subscriptionLifecycleService != null) {
                subscriptionLifecycleService.assertTradingAllowedForUser(pyUserId, master);
            }
        } catch (Exception blocked) {
            return true;
        }
        String masterCid = master.getClientId() != null ? master.getClientId().trim().toUpperCase() : "";
        String targetCanon = closedMasterPos.canonicalKey();

        List<PyCopyTradingChildAccountEntity> configured = childAccountRepository != null
                ? childAccountRepository.findByPyUserIdOrderByCreatedAtAsc(pyUserId)
                : List.of();
        Map<String, PyCopyTradingChildAccountEntity> cfgByCid = new HashMap<>();
        for (PyCopyTradingChildAccountEntity c : configured) {
            if (c.getClientId() != null && !c.getClientId().isBlank()) {
                cfgByCid.put(c.getClientId().trim().toUpperCase(), c);
            }
        }

        List<PyBrokerAccountEntity> userBrokers = pyBrokerAccountRepository.findByPyUserIdOrderByIsOwnDesc(pyUserId);
        List<PyBrokerAccountEntity> candidateChildren = new ArrayList<>();
        for (PyBrokerAccountEntity childAcc : userBrokers) {
            if (childAcc.getClientId() == null || childAcc.getClientId().isBlank()) continue;
            String childCid = childAcc.getClientId().trim().toUpperCase();
            if (childCid.equals(masterCid)) continue;
            if (childAcc.getActive() != null && !Boolean.TRUE.equals(childAcc.getActive())) continue;
            PyCopyTradingChildAccountEntity cfg = cfgByCid.get(childCid);
            if (cfg != null && !Boolean.TRUE.equals(cfg.getActive())) continue;
            candidateChildren.add(childAcc);
        }
        if (candidateChildren.isEmpty()) return true;

        long now = System.currentTimeMillis();
        List<CompletableFuture<Boolean>> futures = new ArrayList<>();
        for (int idx = 0; idx < candidateChildren.size(); idx++) {
            final PyBrokerAccountEntity childAcc = candidateChildren.get(idx);
            final int staggerIdx = idx;
            futures.add(CompletableFuture.supplyAsync(() -> {
                String childCid = childAcc.getClientId().trim().toUpperCase();
                PyCopyTradingChildAccountEntity cfg = cfgByCid.get(childCid);
                boolean isInverse = cfg != null && "INVERSE".equalsIgnoreCase(cfg.getCopyMode());
                try {
                    if (staggerIdx > 0) {
                        try { Thread.sleep(Math.min(450L, staggerIdx * 60L)); } catch (InterruptedException ignored) {}
                    }
                    JSONObject childPosResp = pyBrokerAccountService.getPositions(childAcc.getId());
                    JSONArray arr = childPosResp != null ? childPosResp.optJSONArray("data") : null;
                    if (arr == null || arr.length() == 0) return true;

                    boolean allLegsExited = true;
                    for (int i = 0; i < arr.length(); i++) {
                        JSONObject p = arr.optJSONObject(i);
                        if (p == null) continue;
                        String childSym = p.optString("tradingsymbol", p.optString("tsym", "")).trim();
                        if (childSym.isBlank()) continue;
                        String childExch = p.optString("exchange", p.optString("exch", "NSE")).trim().toUpperCase();
                        if (!targetCanon.equals(canonicalSymbolKey(childSym, childExch))) continue;

                        int childNetQty = parseIntSafe(p.opt("netqty"), 0);
                        if (childNetQty == 0) {
                            int bq = parseIntSafe(p.opt("buyqty"), parseIntSafe(p.opt("daybuyqty"), 0));
                            int sq = parseIntSafe(p.opt("sellqty"), parseIntSafe(p.opt("daysellqty"), 0));
                            childNetQty = bq - sq;
                        }
                        if (childNetQty == 0) continue;

                        // Verify same trade orientation as Master's closed leg (or opposite for INVERSE copy mode)
                        boolean expectsLongChild = isInverse ? (closedMasterPos.netQty() < 0) : (closedMasterPos.netQty() > 0);
                        if (expectsLongChild && childNetQty < 0) continue;
                        if (!expectsLongChild && childNetQty > 0) continue;

                        String coolKey = childAcc.getId() + ":" + targetCanon;
                        Long prevCool = childAutoExitCooldownMs.get(coolKey);
                        if (prevCool != null && (now - prevCool) < 12_000L) continue;

                        String exitSide = childNetQty > 0 ? "SELL" : "BUY";
                        String childTok = p.optString("symboltoken", p.optString("token", "")).trim();
                        String childProd = p.optString("producttype", p.optString("prd", "INTRADAY")).trim().toUpperCase();
                        String normProd = switch (childProd) {
                            case "I" -> "INTRADAY";
                            case "C" -> "DELIVERY";
                            case "M" -> "CARRYFORWARD";
                            default -> childProd;
                        };
                        double childLtp = parseDoubleSafe(p.opt("ltp") != null ? p.opt("ltp") : p.opt("lp"));
                        boolean isOptExit = isOptionSymbol(childSym);
                        boolean isMotilalExit = childAcc.getBrokerType() == BrokerType.MOTILAL;
                        String exitOrdType = (isOptExit || isMotilalExit) && childLtp > 0 ? "LIMIT" : "MARKET";
                        double exitPrice = "LIMIT".equals(exitOrdType) && childLtp > 0
                                ? snapTick("SELL".equals(exitSide) ? Math.max(0.05, childLtp * 0.975) : (childLtp * 1.025))
                                : 0.0;

                        IndividualOrderRequest exitReq = new IndividualOrderRequest();
                        exitReq.setAccId(childAcc.getId());
                        exitReq.setClientId(childAcc.getClientId());
                        exitReq.setTradingSymbol(childSym.toUpperCase());
                        exitReq.setSymbolToken(childTok);
                        exitReq.setExchange(childExch);
                        exitReq.setQuantity(Math.abs(childNetQty));
                        exitReq.setOrderType(exitOrdType);
                        exitReq.setPrice(exitPrice);
                        exitReq.setProductType(normProd);
                        exitReq.setVariety("NORMAL");
                        exitReq.setAmo("N");
                        exitReq.setIdempotencyKey("AUTO-EXIT-" + childCid + "-" + targetCanon.hashCode() + "-" + (now / 4000));

                        log.info("🔄 [Parent-Child Position Exit Sync] Master {} closed {} -> auto-exiting Child {} ({} {} Qty {} @ {} {})",
                                masterCid, closedMasterPos.rawSymbol(), childCid, exitSide, childSym, Math.abs(childNetQty), exitOrdType, exitPrice);
                        boolean exited = placeChildOrderWithRetry(childAcc, exitReq, exitSide);
                        if (exited) {
                            childAutoExitCooldownMs.put(coolKey, System.currentTimeMillis());
                        } else {
                            allLegsExited = false;
                        }
                    }
                    return allLegsExited;
                } catch (Exception ex) {
                    log.warn("[Parent-Child Position Exit Sync] Failed checking/exiting child {}: {}", childCid, ex.getMessage());
                    return false;
                }
            }));
        }
        boolean allOk = true;
        for (CompletableFuture<Boolean> f : futures) {
            try {
                if (!Boolean.TRUE.equals(f.join())) allOk = false;
            } catch (Exception e) {
                allOk = false;
            }
        }
        return allOk;
    }

    private boolean placeChildOrderWithRetry(PyBrokerAccountEntity childAcc, IndividualOrderRequest req, String side) {
        for (int attempt = 0; attempt < 3; attempt++) {
            try {
                com.py.brokers.angel.dto.Order ord = pyBrokerAccountService.placeIndividualOrder(req, side);
                if (ord != null && ord.orderId != null && !ord.orderId.isBlank()) {
                    return true;
                }
            } catch (Exception ex) {
                String msg = ex.getMessage() != null ? ex.getMessage().toLowerCase() : "";
                boolean isSessionErr = msg.contains("session") || msg.contains("token") || msg.contains("ag800")
                        || msg.contains("ab1010") || msg.contains("mo800") || msg.contains("unauthorized");
                boolean isTransient = isSessionErr || msg.contains("429") || msg.contains("rate")
                        || msg.contains("limit") || msg.contains("timeout") || msg.contains("ab1004")
                        || msg.contains("temporarily");
                if (isSessionErr && pyTokenValidationService != null) {
                    try { pyTokenValidationService.refreshTokenInNewTransaction(childAcc); } catch (Exception ignored) {}
                }
                if (!isTransient || attempt >= 2) {
                    log.warn("❌ [Parent-Child Order] Failed on child {} ({} {} attempt {}): {}",
                            childAcc.getClientId(), side, req.getTradingSymbol(), attempt + 1, ex.getMessage());
                    return false;
                }
                try { Thread.sleep(250L * (attempt + 1)); } catch (InterruptedException ignored) {}
            }
        }
        return false;
    }

    private static boolean isOptionSymbol(String rawSym) {
        if (rawSym == null) return false;
        String s = rawSym.trim().toUpperCase().replaceAll("\\s+", "");
        return s.matches(".*\\d+(CE|PE)$") || s.matches("^([A-Z&-]+?)(\\d{1,2}[A-Z]{3}\\d{2,4})([CP])(\\d+(?:\\.\\d+)?)$");
    }

    private static int inferContractLotSize(String rawSym, String exchange) {
        if (rawSym == null) return 1;
        String s = rawSym.trim().toUpperCase().replaceAll("\\s+", "");
        boolean isDeriv = isOptionSymbol(s) || s.endsWith("FUT") || "NFO".equalsIgnoreCase(exchange)
                || "BFO".equalsIgnoreCase(exchange) || "MCX".equalsIgnoreCase(exchange);
        if (!isDeriv) return 1;
        if (s.startsWith("BANKNIFTY")) return 30;
        if (s.startsWith("FINNIFTY")) return 65;
        if (s.startsWith("MIDCPNIFTY")) return 120;
        if (s.startsWith("NIFTY")) return 75;
        if (s.startsWith("SENSEX")) return 20;
        if (s.startsWith("BANKEX")) return 15;
        if (s.startsWith("CRUDEOILM")) return 10;
        if (s.startsWith("CRUDEOIL")) return 100;
        if (s.startsWith("NATGASMINI")) return 250;
        if (s.startsWith("NATURALGAS")) return 1250;
        if (s.startsWith("GOLDM")) return 100;
        if (s.startsWith("SILVERM")) return 5;
        if (s.startsWith("COPPER")) return 2500;
        return 1;
    }

    private static int snapChildQtyToLot(int masterQty, double multiplier, int lotSize, String sym) {
        int effLot = lotSize > 1 ? lotSize : inferContractLotSize(sym, "");
        if (effLot <= 1) {
            return (int) Math.max(1, Math.round(masterQty * multiplier));
        }
        double raw = masterQty * multiplier;
        int lots = (int) Math.max(1, Math.round(raw / effLot));
        return lots * effLot;
    }

    private static double snapTick(double px) {
        return Math.round(px * 20.0) / 20.0;
    }

    private static String canonicalSymbolKey(String rawSym, String exchange) {
        if (rawSym == null) return "";
        String compact = rawSym.trim().toUpperCase().replaceAll("\\s+", "");
        java.util.regex.Matcher mAngel = java.util.regex.Pattern
                .compile("^([A-Z&-]+?)(\\d{1,2}[A-Z]{3}\\d{2,4})(\\d+(?:\\.\\d+)?)(CE|PE)$")
                .matcher(compact);
        if (mAngel.find()) {
            return "OPT:" + mAngel.group(1) + ":" + mAngel.group(2) + ":"
                    + Math.round(Double.parseDouble(mAngel.group(3))) + ":" + mAngel.group(4);
        }
        java.util.regex.Matcher mNoren = java.util.regex.Pattern
                .compile("^([A-Z&-]+?)(\\d{1,2}[A-Z]{3}\\d{2,4})([CP])(\\d+(?:\\.\\d+)?)$")
                .matcher(compact);
        if (mNoren.find()) {
            String cp = "C".equals(mNoren.group(3)) ? "CE" : "PE";
            return "OPT:" + mNoren.group(1) + ":" + mNoren.group(2) + ":"
                    + Math.round(Double.parseDouble(mNoren.group(4))) + ":" + cp;
        }
        java.util.regex.Matcher mFut = java.util.regex.Pattern
                .compile("^([A-Z&-]+?)(\\d{1,2}[A-Z]{3}\\d{2,4})FUT$")
                .matcher(compact);
        if (mFut.find()) {
            return "FUT:" + mFut.group(1) + ":" + mFut.group(2);
        }
        String eq = compact.replaceFirst("-(EQ|BE)$", "");
        if (!eq.isEmpty()) {
            return "EQ:" + eq;
        }
        return (exchange != null ? exchange : "") + ":" + compact;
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
