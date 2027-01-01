package com.py.demataccount.service.impl;

import com.py.brokers.angel.exception.DeActivatedAccountException;
import com.py.common.dto.ApiResponse;
import com.py.common.enums.AccountActionType;
import com.py.common.enums.BrokerType;
import com.py.common.util.PyCommonUtil;
import com.py.common.util.TotpUtil;
import com.py.brokers.angel.client.Routes;
import com.py.brokers.angel.client.SmartConnect;
import com.py.brokers.angel.dto.AngelOneCancelOrderRequest;
import com.py.brokers.angel.dto.AngelOneConvertPositionRequest;
import com.py.brokers.angel.dto.AngelOneModifyOrderRequest;
import com.py.brokers.angel.dto.AngelOnePlaceOrderRequest;
import com.py.brokers.angel.dto.Order;
import com.py.brokers.angel.dto.OrderParams;
import com.py.brokers.angel.dto.User;
import com.py.brokers.angel.exception.SmartAPIException;
import com.py.brokers.angel.http.ApiRequestHandler;
import com.py.brokers.angel.dto.CancelOrderRequest;
import com.py.brokers.angel.dto.ModifyOrderRequest;
import com.py.brokers.dhan.DhanAccountService;
import com.py.brokers.dhan.dto.DhanCancelOrderRequest;
import com.py.brokers.dhan.dto.DhanModifyOrderRequest;
import com.py.brokers.dhan.dto.DhanOrderParams;
import com.py.brokers.dhan.dto.DhanPlaceOrderRequest;
import com.py.brokers.motilal.MotilalAccountService;
import com.py.brokers.motilal.MotilalScripMasterService;
import com.py.brokers.motilal.dto.MotilalCancelOrderRequest;
import com.py.brokers.motilal.dto.MotilalConvertPositionRequest;
import com.py.brokers.motilal.dto.MotilalModifyOrderRequest;
import com.py.brokers.motilal.dto.MotilalPlaceOrderRequest;
import com.py.brokers.motilal.dto.MotilolOrderParams;
import com.py.brokers.upstox.service.UpstoxAuthService;
import com.py.common.dto.BrokerRmsDto;
import com.py.demataccount.dto.DematAccountAddRequest;
import com.py.demataccount.dto.DematAccountFetchResponse;
import com.py.demataccount.entity.PyBrokerAccountEntity;
import com.py.ipconfig.entity.PyBrokerIpConfigEntity;
import com.py.demataccount.entity.PyBrokerSecret;
import com.py.demataccount.entity.PyBrokerToken;
import com.py.demataccount.repository.PyBrokerAccountRepository;
import com.py.ipconfig.repository.PyBrokerIpConfigRepository;
import com.py.demataccount.service.PyBrokerAccountService;
import com.py.ipconfig.service.PyBrokerIpConfigService;
import com.py.dto.PyBrokerAccountSummaryDto;
import com.py.easytrade.dto.IndividualOrderRequest;
import com.py.easytrade.entity.IndividualOrderAuditEntity;
import com.py.easytrade.repository.IndividualOrderAuditRepository;
import com.py.entity.PyUser;
import com.py.repo.PyUserRepository;
import com.py.service.GrowwPriceService;
import com.py.tokensValidation.PyTokenValidationService;

import com.py.utils.AngelOneMicroserviceClient;
import com.py.utils.DhanMicroserviceClient;
import com.py.utils.MotilalMicroserviceClient;
import com.py.utils.ProfitmartMicroserviceClient;
import com.py.utils.ZerodhaMicroserviceClient;
import com.py.utils.UpstoxMicroserviceClient;
import com.py.utils.GoodwillMicroserviceClient;

import org.apache.commons.codec.digest.DigestUtils;
import org.apache.commons.lang3.StringUtils;
import org.json.JSONArray;
import org.json.JSONObject;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.io.IOException;

import static com.py.common.util.PyCommonUtil.getBaseUrl;
import com.py.dto.ConvertPositionRequest;
import static java.lang.Double.parseDouble;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.ExecutorService;
import java.util.stream.Collectors;
import org.springframework.transaction.annotation.Propagation;

@Service
public class PyBrokerAccountServiceImpl implements PyBrokerAccountService {

    private static final Logger log = LoggerFactory.getLogger(PyBrokerAccountServiceImpl.class);

    private final Routes routes = new Routes();

    @Autowired
    private PyUserRepository pyUserRepository;

    @Autowired
    private DhanMicroserviceClient dhanClient;

    @Autowired
    private PyBrokerAccountRepository pyBrokerAccountRepository;

    @Autowired
    private TotpUtil totpUtil;

    @Autowired
    private MotilalAccountService motilalAccountService;

    @Autowired
    private MotilalScripMasterService motilalScripMasterService;

    @Autowired
    private ApiRequestHandler apiRequestHandler;

    @Autowired
    private ExecutorService rmsExecutor;

    @Autowired
    private IndividualOrderAuditRepository individualOrderAuditRepository;

    @Autowired
    private DhanAccountService dhanAccountService;

    @Autowired
    private PyTokenValidationService pyTokenValidationService;

    @Autowired
    private UpstoxAuthService upstoxAuthService;

    @Autowired
    private AngelOneMicroserviceClient angelOneClient;

    @Autowired
    private MotilalMicroserviceClient motilalClient;

    @Autowired
    private ProfitmartMicroserviceClient profitmartClient;

    @Autowired
    private ZerodhaMicroserviceClient zerodhaClient;

    @Autowired
    private UpstoxMicroserviceClient upstoxClient;

    @Autowired
    private GoodwillMicroserviceClient goodwillClient;

    @Autowired
    private PyBrokerIpConfigRepository pyBrokerIpConfigRepository;

    @Autowired
    private GrowwPriceService growwPriceService;

    @Autowired
    private BrokerAccountOperationService brokerAccountOperationService;

    @Autowired
    private PyBrokerIpConfigService pyBrokerIpConfigService;

    @Autowired
    private PyCommonUtil pyCommonUtil;

    @Autowired
    private com.py.trading.service.PaperTradingService paperTradingService;

    @Autowired(required = false)
    private com.py.wallet.service.PyWalletService pyWalletService;

    @Autowired(required = false)
    private com.py.service.PySubscriptionLifecycleService subscriptionLifecycleService;

    @Autowired(required = false)
    private com.py.brokers.angel.client.service.AngelOneScripMasterService scripMasterService;

    private final java.util.concurrent.ConcurrentHashMap<String, String> norenSymbolCache =
            new java.util.concurrent.ConcurrentHashMap<>();

    private double fetchAngelOneLiveLtp(String apiKey, String accessToken, String exchange, String symbolToken) {
        if (apiRequestHandler == null || apiKey == null || accessToken == null || symbolToken == null || symbolToken.isBlank()) {
            return 0.0;
        }
        try {
            JSONObject exTokens = new JSONObject();
            exTokens.put(exchange, new JSONArray().put(symbolToken));
            JSONObject payload = new JSONObject();
            payload.put("mode", "LTP");
            payload.put("exchangeTokens", exTokens);
            JSONObject resp = apiRequestHandler.postRequest(apiKey, routes.get("api.market.data"), payload, accessToken);
            JSONObject data = resp != null ? resp.optJSONObject("data") : null;
            JSONArray fetched = data != null ? data.optJSONArray("fetched") : null;
            if (fetched != null && fetched.length() > 0) {
                return fetched.getJSONObject(0).optDouble("ltp", 0.0);
            }
        } catch (Throwable e) {
            log.debug("fetchAngelOneLiveLtp skipped for {}:{}: {}", exchange, symbolToken, e.getMessage());
        }
        return 0.0;
    }

    private double snapTickPrice(double price) {
        if (price <= 0) return 0.0;
        return Math.round(price * 20.0) / 20.0;
    }

    private String resolveProfitmartNorenSymbol(BrokerType brokerType, String userId, String accessToken,
                                                String exchange, String tradingSymbol) {
        if (tradingSymbol == null || tradingSymbol.isBlank()) return "";
        String ex = (exchange != null && !exchange.isBlank()) ? exchange.trim().toUpperCase() : "NSE";
        String raw = tradingSymbol.trim().toUpperCase().replaceAll("\\s*\\([^)]*\\)\\s*$", "").trim();
        boolean isDerivEx = "NFO".equals(ex) || "BFO".equals(ex) || "MCX".equals(ex);
        if (!isDerivEx) {
            if ("NSE".equals(ex) && !raw.endsWith("-EQ") && !raw.endsWith("-BE") && !raw.contains(" ")) {
                return raw + "-EQ";
            }
            return raw;
        }
        String cacheKey = brokerType.name() + ":" + ex + ":" + raw;
        String cached = norenSymbolCache.get(cacheKey);
        if (cached != null && !cached.isBlank()) return cached;

        // Parse underlying, optional expiry + strike, CE/PE/FUT from AngelOne OR Noren formats
        String compact = raw.replaceAll("\\s+", "");
        String optType = compact.endsWith("CE") ? "CE" : (compact.endsWith("PE") ? "PE" : "");
        boolean isFut = compact.endsWith("FUT") || raw.contains(" FUT");
        String queryText = raw;
        String targetStrike = "";
        String targetExpiry = "";
        java.util.regex.Matcher mOpt = java.util.regex.Pattern
                .compile("^([A-Z&-]+?)(\\d{1,2}[A-Z]{3}\\d{2,4})?(\\d+)(CE|PE)$")
                .matcher(compact);
        java.util.regex.Matcher mNorenOpt = java.util.regex.Pattern
                .compile("^([A-Z&-]+?)(\\d{1,2}[A-Z]{3}\\d{2,4})?(C|P)(\\d+)$")
                .matcher(compact);
        if (mOpt.matches()) {
            String u = mOpt.group(1);
            targetExpiry = mOpt.group(2) != null ? mOpt.group(2) : "";
            targetStrike = mOpt.group(3);
            optType = mOpt.group(4);
            queryText = u + " " + targetStrike + " " + optType;
        } else if (mNorenOpt.matches()) {
            String u = mNorenOpt.group(1);
            targetExpiry = mNorenOpt.group(2) != null ? mNorenOpt.group(2) : "";
            optType = "C".equals(mNorenOpt.group(3)) ? "CE" : "PE";
            targetStrike = mNorenOpt.group(4);
            queryText = u + " " + targetStrike + " " + optType;
        } else if (isFut) {
            String u = compact.replaceFirst("(?:\\d{1,2}[A-Z]{3}\\d{2,4})?FUT$", "");
            if (!u.isBlank()) queryText = u + " FUT";
        }
        final String dayMonthExp = targetExpiry.length() >= 5 ? targetExpiry.substring(0, 5) : targetExpiry;

        try {
            JSONObject res = profitmartClient.searchScrip(brokerType, userId, accessToken, ex, queryText).get();
            org.json.JSONArray vals = res != null ? res.optJSONArray("values") : null;
            if ((vals == null || vals.length() == 0) && !queryText.equals(raw.split("\\s+")[0])) {
                String fallbackQuery = !targetStrike.isEmpty()
                        ? compact.replaceFirst("(?:\\d{1,2}[A-Z]{3}\\d{2,4})?(?:[CP]?\\d+(?:CE|PE)?)$", "") + " " + targetStrike
                        : compact.replaceFirst("(?:\\d{1,2}[A-Z]{3}\\d{2,4})?FUT$", "");
                res = profitmartClient.searchScrip(brokerType, userId, accessToken, ex, fallbackQuery).get();
                vals = res != null ? res.optJSONArray("values") : null;
            }
            if (vals != null && vals.length() > 0) {
                String strikeFallback = null;
                for (int i = 0; i < vals.length(); i++) {
                    JSONObject v = vals.optJSONObject(i);
                    if (v == null) continue;
                    String tsym = v.optString("tsym", "").trim();
                    String upperTsym = tsym.toUpperCase();
                    String optt = v.optString("optt", "").trim().toUpperCase();
                    String inst = v.optString("instname", "").trim().toUpperCase();
                    if (!optType.isEmpty()) {
                        String norenSideChar = optType.startsWith("C") ? "C" : "P";
                        boolean matchesSideAndStrike = (optType.equals(optt)
                                || upperTsym.contains(norenSideChar + targetStrike)
                                || upperTsym.contains(optType + targetStrike)
                                || upperTsym.endsWith(optType))
                                && (targetStrike.isEmpty() || tsym.contains(targetStrike));
                        if (matchesSideAndStrike) {
                            if (dayMonthExp.isEmpty() || upperTsym.contains(targetExpiry) || upperTsym.contains(dayMonthExp)) {
                                norenSymbolCache.put(cacheKey, tsym);
                                return tsym;
                            }
                            if (strikeFallback == null) strikeFallback = tsym;
                        }
                    } else if (isFut && inst.startsWith("FUT")) {
                        if (dayMonthExp.isEmpty() || upperTsym.contains(targetExpiry) || upperTsym.contains(dayMonthExp)) {
                            norenSymbolCache.put(cacheKey, tsym);
                            return tsym;
                        }
                        if (strikeFallback == null) strikeFallback = tsym;
                    }
                }
                if (strikeFallback != null) {
                    norenSymbolCache.put(cacheKey, strikeFallback);
                    return strikeFallback;
                }
                String first = vals.optJSONObject(0).optString("tsym", "").trim();
                if (!first.isEmpty()) {
                    norenSymbolCache.put(cacheKey, first);
                    return first;
                }
            }
        } catch (Exception exSearch) {
            log.debug("Noren SearchScrip skipped for {}: {}", raw, exSearch.getMessage());
        }
        // Fallback: convert AngelOne CE/PE/FUT pattern (e.g. NIFTY10DEC2625300CE -> NIFTY10DEC26C25300, NIFTY30DEC26FUT -> NIFTY30DEC26F)
        if (mOpt.matches()) {
            java.util.regex.Matcher mExp = java.util.regex.Pattern
                    .compile("^([A-Z&-]+?)(\\d{1,2}[A-Z]{3}\\d{2})(\\d+)(CE|PE)$")
                    .matcher(compact);
            if (mExp.matches()) {
                return mExp.group(1) + mExp.group(2) + (mExp.group(4).startsWith("C") ? "C" : "P") + mExp.group(3);
            }
        }
        return raw;
    }

    private void resolveSymbolAndTokenIfMissing(IndividualOrderRequest request) {
        if (request == null || request.getTradingSymbol() == null || request.getTradingSymbol().isBlank()) {
            return;
        }
        String rawSym = request.getTradingSymbol().trim().toUpperCase()
                .replaceAll("\\s*\\([^)]*\\)\\s*$", "")
                .trim();
        request.setTradingSymbol(rawSym);
        String ex = request.getExchange() != null ? request.getExchange().trim().toUpperCase() : "NSE";
        boolean isNorenOption = rawSym.matches("^([A-Z&-]+?)\\s*(\\d{1,2}[A-Z]{3}\\d{2,4})\\s*([CP])(\\d+(?:\\.\\d+)?)$");
        boolean isOption = rawSym.matches(".*(?:^|\\s|\\d)(CE|PE)$") || isNorenOption;
        boolean isFuture = rawSym.endsWith("FUT") || rawSym.matches(".*\\bFUT\\b.*");
        boolean isDerivative = isOption || isFuture || "NFO".equals(ex) || "BFO".equals(ex) || "MCX".equals(ex);

        // Cash equities: ALWAYS authoritatively verify symbol + token against OpenAPIScripMaster / built-in map
        // so stale client tokens (e.g. NHPC 13270 -> 17400, REC -> RECLTD 15355) never trigger AB1019.
        if (!isDerivative && ("NSE".equals(ex) || "BSE".equals(ex))) {
            if (scripMasterService != null) {
                try {
                    com.py.brokers.angel.client.service.AngelOneScripMasterService.ScripEntry entry =
                            scripMasterService.findEquity(ex, rawSym);
                    if (entry != null && entry.token != null && !entry.token.isBlank()) {
                        request.setTradingSymbol(entry.symbol);
                        request.setSymbolToken(entry.token);
                        return;
                    }
                } catch (Exception e) {
                    log.debug("ScripMaster cash verify skipped for {}: {}", rawSym, e.getMessage());
                }
            }
            String normTicker = com.py.controller.LiveMarketDataController.getNormalizedEquityTicker(rawSym);
            String quickTok = com.py.controller.LiveMarketDataController.getTokenForSymbol(normTicker);
            if (quickTok != null && !quickTok.isBlank()) {
                if ("NSE".equals(ex)) {
                    request.setTradingSymbol(normTicker + "-EQ");
                }
                request.setSymbolToken(quickTok);
                return;
            }
        }

        // Resolve Options & Futures against AngelOne OpenAPIScripMaster when token missing OR formatted with spaces
        if (scripMasterService != null && isDerivative) {
            try {
                String compact = rawSym.replaceAll("\\s+", "");
                com.py.brokers.angel.client.service.AngelOneScripMasterService.ScripEntry exact =
                        scripMasterService.findBySymbol(compact);
                if (exact != null && exact.token != null && !exact.token.isBlank()) {
                    request.setTradingSymbol(exact.symbol);
                    request.setSymbolToken(exact.token);
                    if (exact.exchange != null && !exact.exchange.isBlank()) {
                        request.setExchange(exact.exchange);
                    }
                    return;
                }
                if (isOption) {
                    String underlying = null, prefExp = null, optType = null;
                    int strikeInt = 0;
                    java.util.regex.Matcher mNoren = java.util.regex.Pattern
                            .compile("^([A-Z&-]+?)\\s*(\\d{1,2}[A-Z]{3}\\d{2,4})\\s*([CP])(\\d+(?:\\.\\d+)?)$")
                            .matcher(compact);
                    if (mNoren.find()) {
                        underlying = mNoren.group(1).trim();
                        prefExp = mNoren.group(2);
                        optType = "C".equals(mNoren.group(3)) ? "CE" : "PE";
                        strikeInt = (int) Math.round(Double.parseDouble(mNoren.group(4)));
                    } else {
                        java.util.regex.Matcher m = java.util.regex.Pattern
                                .compile("^([A-Z&-]+?)\\s*(?:(\\d{1,2}[A-Z]{3}\\d{2,4})\\s*)?(\\d+(?:\\.\\d+)?)\\s*(CE|PE)$")
                                .matcher(rawSym);
                        if (m.find()) {
                            underlying = m.group(1).trim();
                            prefExp = m.group(2);
                            strikeInt = (int) Math.round(Double.parseDouble(m.group(3)));
                            optType = m.group(4);
                        }
                    }
                    if (underlying != null && optType != null && strikeInt > 0) {
                        var optEntry = scripMasterService.findNearestOption(underlying, prefExp, strikeInt, optType);
                        if (optEntry != null && optEntry.token != null && !optEntry.token.isBlank()) {
                            request.setTradingSymbol(optEntry.symbol);
                            request.setSymbolToken(optEntry.token);
                            if (optEntry.exchange != null && !optEntry.exchange.isBlank()) {
                                request.setExchange(optEntry.exchange);
                            }
                            return;
                        }
                    }
                }
                if (isFuture || "MCX".equals(ex)) {
                    String base = compact
                            .replaceFirst("(?:NOV|DEC|JAN|FEB|MAR|APR|MAY|JUN|JUL|AUG|SEP|OCT)?FUT$", "")
                            .replaceFirst("\\d{1,2}[A-Z]{3}\\d{2,4}$", "")
                            .trim();
                    if (!base.isEmpty()) {
                        var futEntry = scripMasterService.findNearestFuture(ex, base);
                        if (futEntry != null && futEntry.token != null && !futEntry.token.isBlank()) {
                            request.setTradingSymbol(futEntry.symbol);
                            request.setSymbolToken(futEntry.token);
                            if (futEntry.exchange != null && !futEntry.exchange.isBlank()) {
                                request.setExchange(futEntry.exchange);
                            }
                            return;
                        }
                    }
                }
            } catch (Exception e) {
                log.debug("Derivative ScripMaster resolution failed for {}: {}", rawSym, e.getMessage());
            }
        }

        if (request.getSymbolToken() != null && !request.getSymbolToken().isBlank()) {
            return;
        }

        // Fallback: Check built-in NSE equity token map
        String quickTok = com.py.controller.LiveMarketDataController.getTokenForSymbol(rawSym);
        if (quickTok != null && !quickTok.isBlank()) {
            request.setSymbolToken(quickTok);
            return;
        }

        // Check AngelOne OpenAPIScripMaster for remaining instruments
        if (scripMasterService != null) {
            try {
                com.py.brokers.angel.client.service.AngelOneScripMasterService.ScripEntry entry =
                        scripMasterService.findBySymbol(rawSym);
                if (entry == null && (rawSym.endsWith("-EQ") || !rawSym.contains(" "))) {
                    entry = scripMasterService.findEquity(ex, rawSym);
                }
                if (entry != null && entry.token != null && !entry.token.isBlank()) {
                    request.setSymbolToken(entry.token);
                    if (entry.symbol != null && !entry.symbol.isBlank() && request.getTradingSymbol().indexOf('-') < 0) {
                        request.setTradingSymbol(entry.symbol);
                    }
                }
            } catch (Exception e) {
                log.debug("ScripMaster auto-resolve skipped for {}: {}", rawSym, e.getMessage());
            }
        }
    }

    @Autowired
    private com.py.trading.service.PaperTradingEngine paperTradingEngine;

    @Autowired(required = false)
    private com.py.trading.repository.PaperAccountBalanceRepository paperBalanceRepository;

    // ── ADD / UPDATE / DELETE ────────────────────────────────────────────────
    @Override
    public ApiResponse<?> dematAccountOperations(DematAccountAddRequest request, AccountActionType actionType) throws SmartAPIException, IOException {
        try {
            if (actionType == AccountActionType.DELETE) {
                if (request == null || StringUtils.isBlank(request.getClientId())) {
                    return ApiResponse.error(400, "Client ID is required for deleting an account");
                }
            } else {
                ApiResponse<?> validationResult = pyCommonUtil.validateAccountRequest(request);
                if (!"SUCCESS".equals(validationResult.getStatus())) {
                    return validationResult;
                }
            }
            PyUser pyUser = pyUserRepository.findById(request.getPyUserId())
                    .orElseThrow(() -> new RuntimeException("User not found with pyId: " + request.getPyUserId()));

            return switch (actionType) {
                case ADD    -> brokerAccountOperationService.addAccount(request, pyUser);
                case UPDATE -> brokerAccountOperationService.updateAccount(request);
                case DELETE -> brokerAccountOperationService.deleteAccount(request.getClientId(), pyUser.getId());
                default     -> ApiResponse.error(400, "Invalid action type: " + actionType);
            };

        } catch (RuntimeException e) {
            log.error("Broker account operation failed for clientId={}: {}",
                    request.getClientId(), e.getMessage(), e);
            return ApiResponse.error(502, "Error: " + e.getMessage());
        }
    }

    // ── FETCH ALL ────────────────────────────────────────────────────────────
    private boolean isSuperAdminCallerOnRequestThread() {
        var auth = org.springframework.security.core.context.SecurityContextHolder.getContext().getAuthentication();
        if (auth == null || !auth.isAuthenticated()) return false;
        return auth.getAuthorities().stream()
                .anyMatch(a -> "ROLE_SUPER_ADMIN".equalsIgnoreCase(a.getAuthority())
                        || "SUPER_ADMIN".equalsIgnoreCase(a.getAuthority()));
    }

    private static final java.util.Set<String> DEMO_SEED_CLIENT_IDS = java.util.Set.of(
            "1100345678", "FP9876543", "AG789012", "ZR123456", "ZR442190",
            "UP654321", "UP662910", "MO554433", "PM998877", "GW332211",
            "GR887766", "GR88766"
    );

    private boolean isFakeDemoAccount(PyBrokerAccountEntity account) {
        if (account == null) return true;
        String cid = account.getClientId() != null ? account.getClientId().trim().toUpperCase() : "";
        if (cid.isEmpty() || "NONE".equals(cid) || cid.matches("^PY-\\d+$") || DEMO_SEED_CLIENT_IDS.contains(cid)) {
            return true;
        }
        PyUser owner = account.getPyUser();
        if (owner != null) {
            String fullName = owner.getFullName() != null ? owner.getFullName().trim() : "";
            String phone = owner.getPhoneNumber() != null ? owner.getPhoneNumber().trim() : "";
            if ("Demo Trader".equalsIgnoreCase(fullName) || "9999999999".equals(phone)) {
                return true;
            }
        }
        return false;
    }

    @Override
    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public ApiResponse<List<DematAccountFetchResponse>> fetchAllBrokerAccounts(boolean amountRequired) {
        try {
            boolean revealIpForCaller = isSuperAdminCallerOnRequestThread();
            List<PyBrokerAccountEntity> accounts = pyBrokerAccountRepository.findAllWithUser().stream()
                    .filter(account -> !isFakeDemoAccount(account))
                    .collect(Collectors.toList());
            List<DematAccountFetchResponse> result = amountRequired
                    ? fetchAccountsParallel(accounts, true, revealIpForCaller)
                    : accounts.stream()
                            .map(account -> mapToFetchResponse(account, false, revealIpForCaller))
                            .collect(Collectors.toList());
            return ApiResponse.success("Fetched all broker accounts", result);
        } catch (Exception e) {
            log.error("Failed to fetch accounts: {}", e.getMessage(), e);
            return ApiResponse.error(500, "Failed to fetch accounts: " + e.getMessage());
        }
    }

    // ── FETCH BY PY_ID ───────────────────────────────────────────────────────
    @Override
    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public ApiResponse<List<DematAccountFetchResponse>> fetchAccountsByPyId(
            Long pyId, boolean amountRequired) {
        try {
            Optional<PyUser> userOpt = pyUserRepository.findById(pyId);
            if (userOpt.isEmpty()) {
                return ApiResponse.error(404, "User not found: " + pyId);
            }
            boolean ownerExempt = pyWalletService != null && pyWalletService.isOwnerExempt(userOpt.get());
            boolean revealIpForCaller = isSuperAdminCallerOnRequestThread()
                    || ownerExempt
                    || userOpt.get().getWalletBalance() >= 500.0;
            List<PyBrokerAccountEntity> accounts = pyBrokerAccountRepository.findByPyUserIdOrderByIsOwnDesc(pyId);
            List<DematAccountFetchResponse> result = accounts.stream()
                    .map(account -> mapToFetchResponse(account, amountRequired, revealIpForCaller))
                    .collect(Collectors.toList());
            return ApiResponse.success("Fetched accounts for pyId: " + pyId, result);
        } catch (Exception e) {
            log.error("Failed to fetch accounts for pyId={}: {}", pyId, e.getMessage());
            return ApiResponse.error(500, "Failed to fetch accounts: " + e.getMessage());
        }
    }

    @Override
    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public ApiResponse<List<DematAccountFetchResponse>> fetchAccountsByPyBrokerId(
            Long id, boolean amountRequired) {
        try {
            Optional<PyBrokerAccountEntity> userOpt = pyBrokerAccountRepository.findById(id);
            if (userOpt.isEmpty()) {
                return ApiResponse.error(404, "Broker Account not found: " + id);
            }
            boolean revealIpForCaller = isSuperAdminCallerOnRequestThread();
            DematAccountFetchResponse result = mapToFetchResponse(userOpt.get(), amountRequired, revealIpForCaller);
            return ApiResponse.success("Fetched account for pyId: " + id, List.of(result));
        } catch (Exception e) {
            log.error("Failed to fetch account for pyBrokerId={}: {}", id, e.getMessage());
            return ApiResponse.error(500, "Failed to fetch account: " + e.getMessage());
        }
    }

    // ── PARALLEL FETCH ───────────────────────────────────────────────────────
    private List<DematAccountFetchResponse> fetchAccountsParallel(
            List<PyBrokerAccountEntity> accounts, boolean amountRequired, boolean revealIpForCaller) {

        List<CompletableFuture<DematAccountFetchResponse>> futures = accounts.stream()
                .map(account -> CompletableFuture.supplyAsync(
                        () -> mapToFetchResponse(account, amountRequired, revealIpForCaller), rmsExecutor))
                .toList();

        CompletableFuture.allOf(futures.toArray(new CompletableFuture[0])).join();

        return futures.stream().map(CompletableFuture::join).toList();
    }

    // ── MAP ENTITY TO RESPONSE ───────────────────────────────────────────────
    private DematAccountFetchResponse mapToFetchResponse(
            PyBrokerAccountEntity account, boolean amountRequired, boolean callerIsSuperAdmin) {

        DematAccountFetchResponse dto = new DematAccountFetchResponse();
        dto.setId(account.getId());
        dto.setClientId(account.getClientId());
        dto.setUserName(account.getUserName());
        dto.setBrokerType(account.getBrokerType());
        dto.setActive(account.getActive());
        dto.setCreatedDate(account.getCreatedAt());
        dto.setAssignedTo(account.getPyUser().getFullName());
        dto.setIsOwnAccount(account.getIsOwn());
        dto.setLastLoginStatus(account.getLastLoginStatus());
        dto.setLastLoginError(account.getLastLoginError());
        dto.setLastLoginAttempt(account.getLastLoginAttempt());
        boolean hasValidToken = account.getToken() != null
                && StringUtils.isNotBlank(account.getToken().getAccessToken())
                && !Boolean.FALSE.equals(account.getToken().getIsActive())
                && (account.getToken().getExpiresAt() == null
                        || account.getToken().getExpiresAt().isAfter(LocalDateTime.now()));
        dto.setTokenUpdated("SUCCESS".equalsIgnoreCase(account.getLastLoginStatus()) && hasValidToken);
        boolean hasRegIp = account.getBrokerRegisteredIp() != null && !account.getBrokerRegisteredIp().isEmpty();
        boolean allowRawIp = callerIsSuperAdmin
                || (account.getPyUser() != null && account.getPyUser().getWalletBalance() >= 500.0);
        String displayIp = "";
        if (hasRegIp) {
            if (allowRawIp) {
                displayIp = pyBrokerIpConfigService != null
                        ? pyBrokerIpConfigService.resolveWhitelistIpForDisplay(account.getBrokerRegisteredIp())
                        : account.getBrokerRegisteredIp().split(":")[0];
            } else {
                displayIp = "Protected Pool IP";
            }
        }
        dto.setIp(displayIp);

        if (account.getSecret() != null) {
            String rawApiKey = account.getSecret().getApiKey();
            if (rawApiKey != null && rawApiKey.length() > 4) {
                dto.setApiKey("****" + rawApiKey.substring(rawApiKey.length() - 4));
            } else if (rawApiKey != null && !rawApiKey.isEmpty()) {
                dto.setApiKey("****");
            } else {
                dto.setApiKey(null);
            }

            String rawMobile = account.getSecret().getMobileNo();
            if (rawMobile != null && rawMobile.length() > 4) {
                dto.setMobileNumber("******" + rawMobile.substring(rawMobile.length() - 4));
            } else {
                dto.setMobileNumber(rawMobile);
            }

            // Sensitive broker secrets are NEVER leaked in API responses
            dto.setMpin(null);
            dto.setTotpKey(null);
            dto.setPassword(null);
            dto.setDob(null);
            dto.setApiSecretKey(null);

            // Boolean indicators informing the UI whether credentials are configured
            dto.setHasPassword(StringUtils.isNotBlank(account.getSecret().getPassword()));
            dto.setHasMpin(StringUtils.isNotBlank(account.getSecret().getPassword()));
            dto.setHasTotpKey(StringUtils.isNotBlank(account.getSecret().getTotpSecret()));
            dto.setHasApiKey(StringUtils.isNotBlank(account.getSecret().getApiKey()));
            dto.setHasApiSecretKey(StringUtils.isNotBlank(account.getSecret().getApiSecret()));
        }

        if (amountRequired) {
            try {
                JSONObject rmsData = getRMS(account);
                BrokerRmsDto rms = mapToRmsDto(account.getBrokerType(), rmsData);
                dto.setRms(rms);
                dto.setAvailableCash(rms != null ? rms.getAvailableCash() : 0.0);
            } catch (Exception e) {
                log.warn("RMS failed for clientId={}: {}", account.getClientId(), e.getMessage());
                dto.setAvailableCash(0.0);
            }
            // Re-sync live status & token flag after getRMS in case getValidAccessToken auto-recovered this session
            PyBrokerAccountEntity latest = account.getId() != null
                    ? pyBrokerAccountRepository.findById(account.getId()).orElse(account)
                    : account;
            dto.setLastLoginStatus(latest.getLastLoginStatus());
            dto.setLastLoginError(latest.getLastLoginError());
            dto.setLastLoginAttempt(latest.getLastLoginAttempt());
            boolean freshValidToken = latest.getToken() != null
                    && StringUtils.isNotBlank(latest.getToken().getAccessToken())
                    && !Boolean.FALSE.equals(latest.getToken().getIsActive())
                    && (latest.getToken().getExpiresAt() == null
                            || latest.getToken().getExpiresAt().isAfter(LocalDateTime.now()));
            dto.setTokenUpdated("SUCCESS".equalsIgnoreCase(latest.getLastLoginStatus()) && freshValidToken);
        }

        return dto;
    }

    // ── RMS ──────────────────────────────────────────────────────────────────
    public JSONObject getRMS(PyBrokerAccountEntity account) {
        if (paperTradingService != null && paperTradingService.isPaperTradingEnabled()) {
            double balance = 1000000.0;
            try {
                if (paperBalanceRepository != null && account.getPyUser() != null) {
                    balance = paperBalanceRepository.findByPyUserIdAndDematAccountId(account.getPyUser().getId(), account.getId())
                            .map(b -> b.getVirtualCashBalance() != null ? b.getVirtualCashBalance() : 1000000.0)
                            .orElse(1000000.0);
                }
            } catch (Exception ex) {
                log.warn("Could not fetch paper balance from repo for account {}, defaulting to 1000000", account.getId());
            }
            JSONObject paperRms = new JSONObject();
            paperRms.put("availablecash", String.valueOf(balance));
            paperRms.put("availableCash", balance);
            paperRms.put("availabelBalance", balance);
            paperRms.put("cash", String.valueOf(balance));
            paperRms.put("net", String.valueOf(balance));
            paperRms.put("withdrawableBalance", balance);
            paperRms.put("collateral", 0.0);
            paperRms.put("m2mrealized", "0.0");
            paperRms.put("m2munrealized", "0.0");

            JSONArray motilalItems = new JSONArray();
            JSONObject mItem = new JSONObject();
            mItem.put("srno", 102);
            mItem.put("amount", balance);
            motilalItems.put(mItem);
            paperRms.put("data", motilalItems);

            JSONObject eq = new JSONObject();
            eq.put("availablecash", String.valueOf(balance));
            eq.put("collateral", 0.0);
            eq.put("utilised", 0.0);
            eq.put("net", balance);
            paperRms.put("equity", eq);

            return paperRms;
        }

        try {
            return switch (account.getBrokerType()) {
                case ANGELONE   -> getAngelOneRMS(account);
                case MOTILAL    -> getMotilalRMS(account);
                case DHAN       -> getDhanRMS(account);
                case PROFITMART, SHOONYA, FLATTRADE -> getProfitmartRMS(account);
                case UPSTOX     -> getUpstoxRMS(account);
                case ZERODHA    -> getZerodhaRMS(account);
                case GOODWILL   -> getGoodwillRMS(account);
                default         -> new JSONObject();
            };
        } catch (Exception e) {
            log.error("RMS fetch failed for clientId={}: {}",
                    account.getClientId(), e.getMessage(), e);
            return new JSONObject();
        }
    }

    private JSONObject getUpstoxRMS(PyBrokerAccountEntity account) {
        try {
            String accessToken = pyTokenValidationService.getValidAccessToken(account.getId());
            if (accessToken == null) {
                log.error("Upstox RMS skipped — token unavailable for clientId={}", account.getClientId());
                return new JSONObject();
            }
            JSONObject result = upstoxClient.getFunds(
                    getBaseUrl(account),
                    account.getClientId(),
                    accessToken).get();
            return result != null ? result : new JSONObject();
        } catch (Exception e) {
            log.error("Upstox RMS failed for clientId={}: {}", account.getClientId(), e.getMessage());
            return new JSONObject();
        }
    }

    private JSONObject getZerodhaRMS(PyBrokerAccountEntity account) {
        try {
            String accessToken = pyTokenValidationService.getValidAccessToken(account.getId());
            if (accessToken == null) {
                log.error("Zerodha RMS skipped — token unavailable for clientId={}", account.getClientId());
                return new JSONObject();
            }
            String apiKey = account.getSecret() != null ? account.getSecret().getApiKey() : "";
            JSONObject result = zerodhaClient.getRms(
                    getBaseUrl(account),
                    account.getClientId(),
                    apiKey,
                    accessToken).get();
            return result != null ? result : new JSONObject();
        } catch (Exception e) {
            log.error("Zerodha RMS failed for clientId={}: {}", account.getClientId(), e.getMessage());
            return new JSONObject();
        }
    }

    private JSONObject getGoodwillRMS(PyBrokerAccountEntity account) {
        try {
            String accessToken = pyTokenValidationService.getValidAccessToken(account.getId());
            if (accessToken == null) {
                log.error("Goodwill RMS skipped — token unavailable for clientId={}", account.getClientId());
                return new JSONObject();
            }
            JSONObject result = goodwillClient.getLimits(
                    getBaseUrl(account),
                    account.getClientId(),
                    accessToken).get();
            return result != null ? result : new JSONObject();
        } catch (Exception e) {
            log.error("Goodwill RMS failed for clientId={}: {}", account.getClientId(), e.getMessage());
            return new JSONObject();
        }
    }

    private JSONObject getAngelOneRMS(PyBrokerAccountEntity account) {
        try {
            String accessToken = pyTokenValidationService.getValidAccessToken(account.getId());
            if (accessToken == null) {
                log.error("AngelOne RMS skipped — token unavailable for clientId={}", account.getClientId());
                return new JSONObject();
            }
            if (account.getBrokerRegisteredIp() != null && !account.getBrokerRegisteredIp().isBlank()) {
                try {
                    return angelOneClient.getRMS(getBaseUrl(account), account.getClientId(),
                            account.getSecret().getApiKey(), accessToken).get();
                } catch (Throwable firstErr) {
                    String msg = firstErr.getMessage() != null ? firstErr.getMessage() : "";
                    if (msg.contains("AG8001") || msg.contains("AG8002") || msg.contains("AB1010")
                            || msg.toLowerCase().contains("token") || msg.toLowerCase().contains("unauthorized")) {
                        String fresh = pyTokenValidationService.refreshTokenInNewTransaction(account);
                        if (fresh != null && !fresh.isBlank()) {
                            return angelOneClient.getRMS(getBaseUrl(account), account.getClientId(),
                                    account.getSecret().getApiKey(), fresh).get();
                        }
                    }
                    throw firstErr;
                }
            } else {
                // Direct Angel One SmartAPI RMS call without microservice dependency
                String url = routes.get("api.order.rms.data");
                JSONObject response = apiRequestHandler.getRequest(
                        account.getSecret().getApiKey(), url, accessToken);
                if (response != null && response.has("data") && !response.isNull("data")) {
                    return response.getJSONObject("data");
                }
                return new JSONObject();
            }
        } catch (Throwable e) {
            log.error("AngelOne RMS failed for clientId={}: {}", account.getClientId(), e.getMessage());
            return new JSONObject();
        }
    }

    private JSONObject getMotilalRMS(PyBrokerAccountEntity account) {
        try {
            String accessToken = pyTokenValidationService.getValidAccessToken(account.getId());
            if (accessToken == null) {
                log.error("Motilal RMS skipped — token unavailable for clientId={}", account.getClientId());
                return new JSONObject();
            }
            JSONObject json = motilalClient.getRMS(
                    getBaseUrl(account),
                    account.getClientId(),
                    account.getSecret().getApiKey(),
                    account.getSecret().getApiSecret(),
                    account.getSecret().getVenderInfo(),
                    account.getToken().getRefreshToken(),
                    accessToken).get();

            if (json == null || !json.optString("status", "").equalsIgnoreCase("SUCCESS")) {
                log.warn("Motilal RMS failed for clientId={}; refreshing token and retrying once...", account.getClientId());
                String fresh = pyTokenValidationService.refreshTokenInNewTransaction(account);
                if (fresh != null && !fresh.isBlank()) {
                    PyBrokerAccountEntity refreshedAcc = pyBrokerAccountRepository.findById(account.getId()).orElse(account);
                    String refreshTok = refreshedAcc.getToken() != null ? refreshedAcc.getToken().getRefreshToken() : "";
                    json = motilalClient.getRMS(
                            getBaseUrl(refreshedAcc),
                            refreshedAcc.getClientId(),
                            refreshedAcc.getSecret().getApiKey(),
                            refreshedAcc.getSecret().getApiSecret(),
                            refreshedAcc.getSecret().getVenderInfo(),
                            refreshTok,
                            fresh).get();
                }
                if (json == null || !json.optString("status", "").equalsIgnoreCase("SUCCESS")) {
                    return new JSONObject();
                }
            }
            return json;
        } catch (Exception e) {
            log.error("Motilal RMS failed for clientId={}: {}", account.getClientId(), e.getMessage());
            return new JSONObject();
        }
    }

    private JSONObject getDhanRMS(PyBrokerAccountEntity account) {
        try {
            String accessToken = pyTokenValidationService.getValidAccessToken(account.getId());
            if (accessToken == null) {
                log.error("Dhan RMS skipped — token unavailable for clientId={}", account.getClientId());
                return new JSONObject();
            }
            JSONObject result = dhanClient.getRMS(
                    getBaseUrl(account),
                    account.getClientId(),
                    accessToken).get();
            return result != null ? result : new JSONObject();
        } catch (Exception e) {
            log.error("Dhan RMS failed for clientId={}: {}", account.getClientId(), e.getMessage());
            return new JSONObject();
        }
    }

    private JSONObject getProfitmartRMS(PyBrokerAccountEntity account) {
        try {
            boolean hasStoredToken = account.getToken() != null
                    && StringUtils.isNotBlank(account.getToken().getAccessToken());
            if (!hasStoredToken || "DISCONNECTED".equalsIgnoreCase(account.getLastLoginStatus())) {
                log.debug("Profitmart RMS skipped — awaiting OAuth session for clientId={}", account.getClientId());
                return new JSONObject();
            }
            String accessToken = pyTokenValidationService.getValidAccessToken(account.getId());
            if (accessToken == null) {
                log.error("Profitmart RMS skipped — token unavailable for clientId={}", account.getClientId());
                return new JSONObject();
            }
            JSONObject result = profitmartClient.getLimits(
                    account.getBrokerType(),
                    account.getClientId(),
                    accessToken).get();
            return result != null ? result : new JSONObject();
        } catch (Exception e) {
            log.error("Profitmart RMS failed for clientId={}: {}", account.getClientId(), e.getMessage());
            return new JSONObject();
        }
    }

    // ── LOGIN ────────────────────────────────────────────────────────────────
    private JSONObject loginAndGetTokens(DematAccountAddRequest request)
            throws IOException, SmartAPIException {
        return switch (request.getBrokerType()) {
            case ANGELONE   -> loginAngelOne(request);
            case MOTILAL    -> loginMotilal(request);
            case DHAN       -> loginDhan(request);
            case UPSTOX     -> loginUpstox(request);
            case ZERODHA    -> loginZerodha(request);
            case GOODWILL   -> loginGoodwill(request);
            case PROFITMART, SHOONYA, FLATTRADE -> new JSONObject();
            default         -> new JSONObject();
        };
    }

    private JSONObject loginZerodha(DematAccountAddRequest request) {
        PyBrokerIpConfigEntity ipConfig = pyBrokerIpConfigRepository
                .findByIpAddress(request.getIp().split(":")[0])
                .orElseThrow(() -> new RuntimeException("IP not found in DB: " + request.getIp()));
        String baseUrl = "http://" + ipConfig.getIpAddress() + ":" + ipConfig.getPortNo();
        log.info("Zerodha login via microservice | baseUrl={} clientId={}", baseUrl, request.getClientId());
        return zerodhaClient.login(baseUrl, request.getClientId(), request.getApiKey(), request.getApiSecretKey(), request.getTwoFa());
    }

    private JSONObject loginGoodwill(DematAccountAddRequest request) {
        PyBrokerIpConfigEntity ipConfig = pyBrokerIpConfigRepository
                .findByIpAddress(request.getIp().split(":")[0])
                .orElseThrow(() -> new RuntimeException("IP not found in DB: " + request.getIp()));
        String baseUrl = "http://" + ipConfig.getIpAddress() + ":" + ipConfig.getPortNo();
        log.info("Goodwill login via microservice | baseUrl={} clientId={}", baseUrl, request.getClientId());
        return goodwillClient.login(baseUrl, request.getClientId(), request.getApiKey(), request.getApiSecretKey(), request.getMpin());
    }

    private JSONObject loginUpstox(DematAccountAddRequest request) {
        log.info("Upstox login attempt for clientId={}", request.getClientId());
        String accessToken = upstoxAuthService.getUpstoxtoken(
                request.getApiKey(),
                request.getApiSecretKey(),
                request.getRedirectUri());
        if (accessToken == null || accessToken.startsWith("FAILED")) {
            throw new RuntimeException("Upstox login failed for clientId="
                    + request.getClientId() + ": " + accessToken);
        }
        log.info("Upstox login SUCCESS for clientId={}", request.getClientId());
        JSONObject json = new JSONObject();
        json.put("accessToken", accessToken);
        return json;
    }

    private JSONObject loginDhan(DematAccountAddRequest request) {
        PyBrokerIpConfigEntity ipConfig = pyBrokerIpConfigRepository
                .findByIpAddress(request.getIp().split(":")[0])
                .orElseThrow(() -> new RuntimeException("IP not found in DB: " + request.getIp()));
        String baseUrl = "http://" + ipConfig.getIpAddress() + ":" + ipConfig.getPortNo();
        log.info("Dhan login via microservice | baseUrl={} clientId={}", baseUrl, request.getClientId());
        String totp = totpUtil.generate(request.getTotpReferenceKey());
        JSONObject json = dhanClient.login(baseUrl, request.getClientId(), request.getMpin(), totp);
        log.info("Dhan login SUCCESS for clientId={}", request.getClientId());
        return json;
    }

    private JSONObject loginMotilal(DematAccountAddRequest request) {
        PyBrokerIpConfigEntity ipConfig = pyBrokerIpConfigRepository
                .findByIpAddress(request.getIp().split(":")[0])
                .orElseThrow(() -> new RuntimeException("IP not found in DB: " + request.getIp()));
        String baseUrl = "http://" + ipConfig.getIpAddress() + ":" + ipConfig.getPortNo();
        log.info("Motilal login via microservice | baseUrl={} clientId={}", baseUrl, request.getClientId());
        String totp = totpUtil.generate(request.getTotpReferenceKey());
        String hashedPassword = DigestUtils.sha256Hex(request.getMpin() + request.getApiKey());
        JSONObject loginJson = motilalClient.login(
                baseUrl,
                request.getClientId(),
                hashedPassword,
                request.getTwoFa(),
                totp,
                request.getApiKey(),
                request.getApiSecretKey(),
                request.getVendorInfo());
        JSONObject tokenJson = motilalClient.getAccessToken(
                baseUrl,
                loginJson.getString("AuthToken"),
                request.getApiKey(),
                request.getApiSecretKey(),
                request.getVendorInfo());
        loginJson.put("AccessToken", tokenJson.get("accesstoken"));
        log.info("Motilal login SUCCESS for clientId={}", request.getClientId());
        return loginJson;
    }

    private JSONObject loginAngelOne(DematAccountAddRequest request)
            throws IOException, SmartAPIException {
        PyBrokerIpConfigEntity ipConfig = pyBrokerIpConfigRepository
                .findByIpAddress(request.getIp().split(":")[0])
                .orElseThrow(() -> new RuntimeException("IP not found in DB: " + request.getIp()));
        String baseUrl = "http://" + ipConfig.getIpAddress() + ":" + ipConfig.getPortNo();
        log.info("AngelOne login via microservice | baseUrl={} clientId={}", baseUrl, request.getClientId());
        String totp = totpUtil.generate(request.getTotpReferenceKey());
        JSONObject data = angelOneClient.login(
                baseUrl,
                request.getClientId(),
                request.getMpin(),
                totp,
                request.getApiKey());
        if (data == null) {
            throw new RuntimeException("AngelOne login failed: null response from microservice");
        }
        log.info("AngelOne login SUCCESS for clientId={}", request.getClientId());
        return data;
    }

    // ── PROFILE FETCH ────────────────────────────────────────────────────────
    private User fetchUserProfile(DematAccountAddRequest request,
            JSONObject loginData, PyBrokerSecret secret)
            throws IOException, SmartAPIException {
        return switch (request.getBrokerType()) {
            case ANGELONE -> fetchAngelOneProfile(request.getApiKey(), loginData.getString("jwtToken"));
            case MOTILAL  -> fetchMotilalProfile(secret, loginData);
            default       -> throw new IllegalArgumentException(
                    "Unsupported broker: " + request.getBrokerType());
        };
    }

    private User fetchAngelOneProfile(String apiKey, String jwtToken)
            throws IOException, SmartAPIException {
        return new User().parseResponse(
                apiRequestHandler.getRequest(apiKey, routes.get("api.user.profile"), jwtToken));
    }

    private User fetchMotilalProfile(PyBrokerSecret secret, JSONObject loginData) {
        User user = new User();
        try {
            JSONObject json = motilalAccountService.getProfile(secret, loginData);
            if (json == null || !json.optString("status", "").equalsIgnoreCase("SUCCESS")) {
                throw new RuntimeException("Motilal profile fetch failed: "
                        + (json != null ? json.optString("message", "Unknown error") : "null response"));
            }
            JSONObject data = json.getJSONObject("data");
            user.setUserId(data.optString("clientcode", ""));
            user.setUserName(data.optString("name", ""));
            user.setBrokerName("MOTILAL");
            if (data.has("exchanges")) {
                JSONArray arr = data.getJSONArray("exchanges");
                String[] exchanges = new String[arr.length()];
                for (int i = 0; i < arr.length(); i++) exchanges[i] = arr.getString(i);
                user.setExchanges(exchanges);
            }
            if (data.has("products")) {
                JSONArray arr = data.getJSONArray("products");
                String[] products = new String[arr.length()];
                for (int i = 0; i < arr.length(); i++) products[i] = arr.getString(i);
                user.setProducts(products);
            }
            user.setMobileNo("");
            user.setEmail("");
            log.info("Motilal profile fetched for clientId={}", user.getUserId());
        } catch (Exception e) {
            log.error("Failed to parse Motilal profile: {}", e.getMessage(), e);
            throw new RuntimeException("Motilal profile parse failed: " + e.getMessage());
        }
        return user;
    }

    // ── TOKEN EXPIRY ─────────────────────────────────────────────────────────
    private LocalDateTime getTokenExpiry(BrokerType brokerType) {
        LocalDateTime now = LocalDateTime.now();
        LocalDateTime todaySixAm = LocalDate.now().atTime(6, 0);
        LocalDateTime nextSixAm = now.isBefore(todaySixAm) ? todaySixAm : todaySixAm.plusDays(1);

        return switch (brokerType) {
            case ANGELONE   -> nextSixAm;
            case MOTILAL    -> nextSixAm;
            case DHAN       -> now.plusHours(24);
            case UPSTOX     -> nextSixAm;
            case PROFITMART -> nextSixAm;
            default         -> nextSixAm;
        };
    }

    // ── GET LATEST TOKEN ─────────────────────────────────────────────────────
    @Override
    public Map<String, String> getLatestAccessToken(long pyUserId) {
        Map<String, String> map = new HashMap<>();
        List<PyBrokerAccountEntity> accounts = pyBrokerAccountRepository.findByPyUserId(pyUserId);
        map.put("apiKey",      accounts.get(0).getSecret().getApiKey());
        map.put("accessToken", accounts.get(0).getToken().getAccessToken());
        return map;
    }

    @Override
    public String getApiKey() {
        return null;
    }

    // ── PLACE INDIVIDUAL ORDER ───────────────────────────────────────────────
    @Override
    public Order placeIndividualOrder(IndividualOrderRequest request, String transactionType) {

        PyBrokerAccountEntity dematAccount = pyBrokerAccountRepository
                .findById(request.getAccId())
                .orElseThrow(() -> new RuntimeException(
                        "Demat account not found: " + request.getAccId()));

        if (subscriptionLifecycleService != null) {
            Long ownerUserId = dematAccount.getPyUser() != null ? dematAccount.getPyUser().getId() : null;
            subscriptionLifecycleService.assertTradingAllowedForUser(ownerUserId, dematAccount);
        }

        IndividualOrderAuditEntity audit = new IndividualOrderAuditEntity();
        audit.setDematAccountId(dematAccount.getId());
        audit.setClientId(dematAccount.getClientId());
        audit.setUserName(dematAccount.getUserName());
        audit.setTradingSymbol(request.getTradingSymbol());
        audit.setExchange(request.getExchange());
        audit.setQuantity(request.getQuantity());
        audit.setOrderType(request.getOrderType());
        audit.setProductType(request.getProductType());
        audit.setPrice(request.getPrice());
        audit.setTransactionType(transactionType);
        audit.setVariety(request.getVariety() != null ? request.getVariety() : "NORMAL");
        audit.setExecutedAt(LocalDateTime.now());
        audit.setBrokerType(dematAccount.getBrokerType());
        audit.setSymbolToken(request.getSymbolToken());

        // ── PAPER TRADING ENGINE ─────────────────────────────────────────
        if (paperTradingService.isPaperTradingEnabled()) {
            log.info("🛡️ Routing order to PaperTradingEngine | clientId={} symbol={} side={}",
                    dematAccount.getClientId(), request.getTradingSymbol(), transactionType);
            return paperTradingEngine.executePaperOrder(dematAccount, request, transactionType);
        }

        // ── LIVE TRADING SAFEGUARD ───────────────────────────────────────
        paperTradingService.validateLiveOrderAllowed();

        try {
            PyBrokerSecret secret = dematAccount.getSecret();
            if (secret == null) {
                audit.setStatus("FAILED");
                audit.setRemarks("No API credentials found");
                individualOrderAuditRepository.save(audit);
                throw new RuntimeException("No API credentials found for: " + dematAccount.getClientId());
            }

            String accessToken = pyTokenValidationService.getValidAccessToken(dematAccount.getId());
            if (accessToken == null) {
                PyBrokerAccountEntity latestAccount = pyBrokerAccountRepository
                        .findById(dematAccount.getId())
                        .orElse(dematAccount);
                String loginError = latestAccount.getLastLoginError();
                String reason = (loginError != null && !loginError.isBlank())
                        ? loginError
                        : "Broker session expired or credentials need refresh. Please reconnect in Parent Children Trading.";
                audit.setStatus("FAILED");
                audit.setRemarks("Session unavailable — " + reason);
                individualOrderAuditRepository.save(audit);
                throw new RuntimeException("Broker session unavailable for clientId "
                        + dematAccount.getClientId() + ": " + reason);
            }

            audit.setSymbolToken(request.getSymbolToken());
            resolveSymbolAndTokenIfMissing(request);
            if (request.getSymbolToken() != null && !request.getSymbolToken().isBlank()) {
                audit.setSymbolToken(request.getSymbolToken());
            }

            log.info("Placing {} order — clientId={} symbol={} token={}",
                    transactionType, dematAccount.getClientId(),
                    request.getTradingSymbol(), request.getSymbolToken());

            Order order = new Order();

            // ── ANGELONE ─────────────────────────────────────────────────────
            if (dematAccount.getBrokerType().equals(BrokerType.ANGELONE)) {
                AngelOnePlaceOrderRequest orderRequest = new AngelOnePlaceOrderRequest();
                orderRequest.setApiKey(secret.getApiKey());
                orderRequest.setAccessToken(accessToken);
                String varietyToUse = audit.getVariety();
                if ("Y".equalsIgnoreCase(request.getAmo())) {
                    varietyToUse = "AMO";
                } else if (varietyToUse == null
                        || (!"STOPLOSS".equalsIgnoreCase(varietyToUse)
                        && !"ROBO".equalsIgnoreCase(varietyToUse)
                        && !"AMO".equalsIgnoreCase(varietyToUse))) {
                    varietyToUse = "NORMAL";
                }
                orderRequest.setVariety(varietyToUse);

                String exchange = request.getExchange() != null ? request.getExchange().trim().toUpperCase() : "NSE";
                String productType = request.getProductType() != null ? request.getProductType().trim().toUpperCase() : "DELIVERY";
                String tradingSymbol = request.getTradingSymbol() != null ? request.getTradingSymbol().trim().toUpperCase() : "";

                // RMS Safeguard: Cash equities cannot use CARRYFORWARD/NRML; Derivatives (NFO/BFO/MCX) cannot use DELIVERY/CNC.
                boolean isOptSym = tradingSymbol.matches(".*(?:^|\\s|\\d)(CE|PE)$");
                boolean isFutSym = tradingSymbol.endsWith("FUT") || tradingSymbol.matches(".*\\bFUT\\b.*");
                boolean isCommSym = "MCX".equalsIgnoreCase(exchange);

                if (!isOptSym && !isFutSym && !isCommSym) {
                    if ("NFO".equalsIgnoreCase(exchange) || "BFO".equalsIgnoreCase(exchange)) {
                        exchange = "NSE";
                    }
                    if ("CARRYFORWARD".equalsIgnoreCase(productType) || "NRML".equalsIgnoreCase(productType) || "CNC".equalsIgnoreCase(productType)) {
                        productType = "DELIVERY";
                    } else if ("MIS".equalsIgnoreCase(productType)) {
                        productType = "INTRADAY";
                    }
                } else {
                    if ("DELIVERY".equalsIgnoreCase(productType) || "CNC".equalsIgnoreCase(productType)
                            || "NRML".equalsIgnoreCase(productType) || "MARGIN".equalsIgnoreCase(productType)) {
                        productType = "CARRYFORWARD";
                    } else if ("MIS".equalsIgnoreCase(productType)) {
                        productType = "INTRADAY";
                    }
                }

                String tokenToUse = request.getSymbolToken();
                if (tokenToUse == null || tokenToUse.isBlank()) {
                    String tok = com.py.controller.LiveMarketDataController.getTokenForSymbol(tradingSymbol);
                    if (tok != null && !tok.isBlank()) {
                        tokenToUse = tok;
                    }
                }

                String orderTypeToUse = request.getOrderType() != null ? request.getOrderType().trim().toUpperCase() : "LIMIT";
                Double priceToUse = "MARKET".equalsIgnoreCase(orderTypeToUse) ? 0.0 : request.getPrice();

                // Options across NFO / BFO / MCX require LIMIT orders on AngelOne (apply marketable 1% slip when MARKET converted so exits fill immediately)
                if (isOptSym) {
                    if ("MARKET".equalsIgnoreCase(orderTypeToUse) || priceToUse == null || priceToUse <= 0.0) {
                        orderTypeToUse = "LIMIT";
                        double liveOptLtp = fetchAngelOneLiveLtp(secret.getApiKey(), accessToken, exchange, tokenToUse);
                        if (liveOptLtp > 0.0) {
                            priceToUse = "SELL".equalsIgnoreCase(transactionType)
                                    ? Math.max(0.05, liveOptLtp * 0.99)
                                    : (liveOptLtp * 1.01);
                        }
                    } else if ("MCX".equalsIgnoreCase(exchange)) {
                        double liveOptLtp = fetchAngelOneLiveLtp(secret.getApiKey(), accessToken, exchange, tokenToUse);
                        if (liveOptLtp > 0.0 && Math.abs(priceToUse - liveOptLtp) > (liveOptLtp * 0.15)) {
                            log.info("MCX option limit price {} adjusted toward live LTP {} for {}", priceToUse, liveOptLtp, tradingSymbol);
                            priceToUse = liveOptLtp;
                        }
                    }
                    if (priceToUse != null && priceToUse > 0.0) {
                        priceToUse = snapTickPrice(priceToUse);
                    }
                } else if ("LIMIT".equalsIgnoreCase(orderTypeToUse) && (isFutSym || isCommSym) && priceToUse != null && priceToUse > 0.0) {
                    priceToUse = snapTickPrice(priceToUse);
                }

                String angelSymbol = tradingSymbol;
                if (!isOptSym && !isFutSym && !isCommSym && "NSE".equalsIgnoreCase(exchange)
                        && !angelSymbol.endsWith("-EQ") && !angelSymbol.endsWith("-BE")) {
                    angelSymbol = angelSymbol + "-EQ";
                }

                orderRequest.setExchange(exchange);
                orderRequest.setTradingsymbol(angelSymbol);
                orderRequest.setSymboltoken(tokenToUse != null ? tokenToUse : "");
                orderRequest.setOrdertype(orderTypeToUse);
                orderRequest.setProducttype(productType);
                orderRequest.setQuantity(request.getQuantity());
                orderRequest.setPrice(priceToUse != null ? priceToUse : 0.0);
                orderRequest.setDuration("DAY");
                orderRequest.setTransactiontype(transactionType);
                orderRequest.setSquareoff("0");
                orderRequest.setStoploss("0");
                orderRequest.setTriggerprice(0.0);

                JSONObject response;
                try {
                    response = angelOneClient.placeOrder(getBaseUrl(dematAccount), dematAccount.getClientId(), orderRequest).get();
                } catch (Exception e) {
                    String msg = e.getMessage() != null ? e.getMessage() : "";
                    String lowerMsg = msg.toLowerCase();
                    if (lowerMsg.contains("unauthorized access") || lowerMsg.contains("jwttoken")
                            || lowerMsg.contains("token expired") || lowerMsg.contains("invalid token")
                            || msg.contains("AG8001") || msg.contains("AG8002")) {
                        log.warn("AngelOne token expired/invalid during placeOrder for clientId={}. Refreshing via TOTP and retrying...",
                                dematAccount.getClientId());
                        String freshToken = pyTokenValidationService.refreshTokenInNewTransaction(dematAccount);
                        if (freshToken != null && !freshToken.isBlank()) {
                            orderRequest.setAccessToken(freshToken);
                            response = angelOneClient.placeOrder(getBaseUrl(dematAccount), dematAccount.getClientId(), orderRequest).get();
                            log.info("AngelOne placeOrder retry SUCCEEDED after token refresh for clientId={}", dematAccount.getClientId());
                        } else {
                            throw e;
                        }
                    } else {
                        throw e;
                    }
                }
                order.orderId      = response.optString("orderId");
                order.uniqueOrderId = response.optString("uniqueOrderId", order.orderId);

                if (order.orderId == null || order.orderId.isEmpty()) {
                    audit.setStatus("FAILED");
                    audit.setRemarks("Null response from broker");
                    individualOrderAuditRepository.save(audit);
                    throw new RuntimeException("Order failed — null response from broker");
                }
                com.py.service.impl.MasterMobileCopyTradingService.markWebsiteHandledOrder(order.orderId);
                com.py.service.impl.MasterMobileCopyTradingService.markWebsiteHandledOrder(order.uniqueOrderId);
            }

            // ── DHAN ──────────────────────────────────────────────────────────
            if (dematAccount.getBrokerType().equals(BrokerType.DHAN)) {
                DhanPlaceOrderRequest placeRequest = new DhanPlaceOrderRequest();
                placeRequest.setClientId(dematAccount.getClientId());
                placeRequest.setAccessToken(accessToken);
                placeRequest.setDhanClientId(dematAccount.getClientId());
                placeRequest.setCorrelationId("PANCHAYAGAM_" + System.currentTimeMillis());
                placeRequest.setTransactionType(transactionType);
                placeRequest.setExchangeSegment(toDhanExchange(request.getExchange()));
                placeRequest.setProductType(toDhanProductType(request.getProductType()));
                placeRequest.setOrderType(toDhanOrderType(request.getOrderType()));
                placeRequest.setValidity("DAY");
                placeRequest.setSecurityId(request.getSymbolToken());
                placeRequest.setQuantity(request.getQuantity());
                placeRequest.setDisclosedQuantity(0);
                placeRequest.setPrice(request.getPrice());
                placeRequest.setTriggerPrice(0.0);
                placeRequest.setAfterMarketOrder("Y".equals(request.getAmo()));

                JSONObject dhanResponse = dhanClient.placeOrder(getBaseUrl(dematAccount), placeRequest).get();
                order.orderId      = dhanResponse.optString("orderId", "");
                order.uniqueOrderId = dhanResponse.optString("orderId", "");
            }

            // ── MOTILAL ───────────────────────────────────────────────────────
            if (dematAccount.getBrokerType().equals(BrokerType.MOTILAL)) {
                String moVendor = (secret.getVenderInfo() != null && !secret.getVenderInfo().isBlank())
                        ? secret.getVenderInfo().trim()
                        : dematAccount.getClientId().trim().toUpperCase();
                String moAuthToken = dematAccount.getToken() != null ? dematAccount.getToken().getRefreshToken() : "";
                String moExchange = motilalScripMasterService.toMotilalExchange(request.getExchange());
                Integer inputToken = (request.getSymbolToken() != null && request.getSymbolToken().trim().matches("\\d+"))
                        ? Integer.parseInt(request.getSymbolToken().trim())
                        : null;
                Integer resolvedMoToken = motilalScripMasterService.resolveScripCode(
                        moExchange, request.getTradingSymbol(), inputToken,
                        secret.getApiKey(), secret.getApiSecret(), moVendor, moAuthToken, accessToken, false);
                if (resolvedMoToken == null || resolvedMoToken <= 0) {
                    throw new RuntimeException("Symbol token unavailable for " + request.getTradingSymbol()
                            + ". Select an exact exchange scrip/contract from Market Search.");
                }
                request.setSymbolToken(String.valueOf(resolvedMoToken));
                MotilolOrderParams orderParams = getMotiolOrderParams(request);
                orderParams.setExchange(moExchange);
                orderParams.setSymbolToken(resolvedMoToken);
                orderParams.setBuyOrSell(transactionType);

                // Motilal expects `quantityinlot` = number of lots (not shares) on NSEFO/BSEFO/MCX
                if ("NSEFO".equalsIgnoreCase(moExchange) || "BSEFO".equalsIgnoreCase(moExchange) || "MCX".equalsIgnoreCase(moExchange)) {
                    int lotSz = motilalScripMasterService.resolveLotSize(moExchange, resolvedMoToken);
                    int reqQty = orderParams.getQuantityInLot() != null ? orderParams.getQuantityInLot() : 1;
                    if (lotSz > 1 && reqQty >= lotSz && (reqQty % lotSz) == 0) {
                        int convertedLots = reqQty / lotSz;
                        orderParams.setQuantityInLot(convertedLots);
                        log.info("Motilal F&O qty shares->lots | symbol={} shares={} lotSize={} -> lots={}",
                                request.getTradingSymbol(), reqQty, lotSz, convertedLots);
                    }
                    if ("DELIVERY".equalsIgnoreCase(orderParams.getProductType())) {
                        orderParams.setProductType("NORMAL");
                    }
                }

                if ("MARKET".equals(orderParams.getOrderType())) {
                    double ltp = 0.0;
                    try {
                        JSONObject ltpData = motilalClient.getLtp(
                                getBaseUrl(dematAccount),
                                dematAccount.getClientId(),
                                secret.getApiKey(),
                                secret.getApiSecret(),
                                moVendor,
                                moAuthToken,
                                accessToken,
                                moExchange,
                                resolvedMoToken.longValue());
                        ltp = ltpData != null ? ltpData.optDouble("ltp", 0.0) / 100.0 : 0.0;
                    } catch (Exception ltpErr) {
                        log.warn("Motilal LTP lookup failed for {}: {}", request.getTradingSymbol(), ltpErr.getMessage());
                    }
                    if (ltp <= 0 && request.getPrice() != null && request.getPrice() > 0) {
                        ltp = request.getPrice();
                    }
                    if (ltp <= 0) {
                        throw new RuntimeException("Could not fetch live LTP for: " + request.getTradingSymbol() + ". Please place a LIMIT order with a valid price.");
                    }
                    orderParams.setOrderType("LIMIT");
                    double tickRoundedLtp = Math.round(ltp * 20.0) / 20.0;
                    orderParams.setPrice(tickRoundedLtp > 0 ? tickRoundedLtp : ltp);
                    log.info("Motilal MARKET→LIMIT | symbol={} ltp=₹{}", request.getTradingSymbol(), orderParams.getPrice());
                }

                MotilalPlaceOrderRequest placeRequest = new MotilalPlaceOrderRequest();
                placeRequest.setApiKey(secret.getApiKey());
                placeRequest.setApiSecret(secret.getApiSecret());
                placeRequest.setVendorInfo(moVendor);
                placeRequest.setAuthToken(moAuthToken);
                placeRequest.setAccessToken(accessToken);
                placeRequest.setExchange(orderParams.getExchange());
                placeRequest.setSymbolToken(orderParams.getSymbolToken());
                placeRequest.setBuyOrSell(orderParams.getBuyOrSell());
                placeRequest.setOrderType(orderParams.getOrderType());
                placeRequest.setProductType(orderParams.getProductType());
                placeRequest.setOrderDuration(orderParams.getOrderDuration());
                placeRequest.setPrice(orderParams.getPrice());
                placeRequest.setTriggerPrice(orderParams.getTriggerPrice());
                placeRequest.setQuantityInLot(orderParams.getQuantityInLot());
                placeRequest.setDisclosedQuantity(orderParams.getDisclosedQuantity());
                placeRequest.setAmoOrder(orderParams.getAmoOrder());
                placeRequest.setGoodTillDate(orderParams.getGoodTillDate());
                placeRequest.setAlgoId(orderParams.getAlgoId());
                placeRequest.setParticipantCode(orderParams.getParticipantCode());

                JSONObject moResponse;
                try {
                    moResponse = motilalClient.placeOrder(getBaseUrl(dematAccount), dematAccount.getClientId(), placeRequest).get();
                } catch (Exception moErr) {
                    String errMsg = moErr.getCause() != null && moErr.getCause().getMessage() != null
                            ? moErr.getCause().getMessage()
                            : (moErr.getMessage() != null ? moErr.getMessage() : "");
                    String lower = errMsg.toLowerCase();
                    if (lower.contains("100024") || lower.contains("after mkt order")) {
                        if ("Y".equalsIgnoreCase(placeRequest.getAmoOrder())) {
                            placeRequest.setAmoOrder("N");
                            log.warn("Motilal 100024 (AMO not allowed / live session active) for {}; retrying with amoOrder=N",
                                    request.getTradingSymbol());
                            moResponse = motilalClient.placeOrder(getBaseUrl(dematAccount), dematAccount.getClientId(), placeRequest).get();
                        } else {
                            throw new RuntimeException(errMsg);
                        }
                    } else if (lower.contains("16387") || lower.contains("not allowed to trade")) {
                        boolean changed = false;
                        if ("Y".equalsIgnoreCase(placeRequest.getAmoOrder())) {
                            placeRequest.setAmoOrder("N");
                            changed = true;
                        }
                        Integer refreshedToken = motilalScripMasterService.resolveScripCode(
                                moExchange, request.getTradingSymbol(), resolvedMoToken,
                                secret.getApiKey(), secret.getApiSecret(), moVendor, moAuthToken, accessToken, true);
                        if (refreshedToken != null && !refreshedToken.equals(placeRequest.getSymbolToken())) {
                            placeRequest.setSymbolToken(refreshedToken);
                            changed = true;
                        }
                        if (changed) {
                            log.warn("Motilal 16387 retry for {} | exch={} token={} amo={}",
                                    request.getTradingSymbol(), moExchange, placeRequest.getSymbolToken(), placeRequest.getAmoOrder());
                            moResponse = motilalClient.placeOrder(getBaseUrl(dematAccount), dematAccount.getClientId(), placeRequest).get();
                        } else {
                            throw new RuntimeException(errMsg + String.format(
                                    " [exch=%s, token=%s, prod=%s, ord=%s, amo=%s]",
                                    placeRequest.getExchange(), placeRequest.getSymbolToken(),
                                    placeRequest.getProductType(), placeRequest.getOrderType(), placeRequest.getAmoOrder()));
                        }
                    } else if (lower.contains("100026") || lower.contains("exchange connectivity failed") || lower.contains("mo5000")) {
                        boolean switchedAmo = false;
                        if (!isLiveHoursNow() && "N".equalsIgnoreCase(placeRequest.getAmoOrder())) {
                            placeRequest.setAmoOrder("Y");
                            switchedAmo = true;
                        }
                        log.warn("Motilal connectivity notice (100026) for clientId={}; retrying (switchedAmo={})...",
                                dematAccount.getClientId(), switchedAmo);
                        try { Thread.sleep(600); } catch (InterruptedException ie) { Thread.currentThread().interrupt(); }
                        try {
                            moResponse = motilalClient.placeOrder(getBaseUrl(dematAccount), dematAccount.getClientId(), placeRequest).get();
                        } catch (Exception retryErr) {
                            String retryMsg = retryErr.getCause() != null && retryErr.getCause().getMessage() != null
                                    ? retryErr.getCause().getMessage()
                                    : (retryErr.getMessage() != null ? retryErr.getMessage() : errMsg);
                            throw new RuntimeException(retryMsg + " [Motilal OMS gateway is currently offline — common during late-night/weekend maintenance]");
                        }
                    } else if (lower.contains("100048") || lower.contains("valueplus orders not allowed")) {
                        String fallbackProd = ("NSE".equalsIgnoreCase(moExchange) || "BSE".equalsIgnoreCase(moExchange))
                                ? "DELIVERY"
                                : "NORMAL";
                        log.warn("Motilal 100048 (ValuePlus not allowed in this session) for {}; retrying with productType={}",
                                request.getTradingSymbol(), fallbackProd);
                        placeRequest.setProductType(fallbackProd);
                        moResponse = motilalClient.placeOrder(getBaseUrl(dematAccount), dematAccount.getClientId(), placeRequest).get();
                    } else if (lower.contains("token") || lower.contains("unauthorized")
                            || lower.contains("expired") || lower.contains("mo800") || lower.contains("mo2006")
                            || lower.contains("session expired") || lower.contains("invalid session")
                            || lower.contains("invalid auth")) {
                        log.warn("Motilal session expired for clientId={}; refreshing token via TOTP and retrying...", dematAccount.getClientId());
                        String freshAccess = pyTokenValidationService.refreshTokenInNewTransaction(dematAccount);
                        if (freshAccess != null && !freshAccess.isBlank()) {
                            PyBrokerAccountEntity refreshedAcc = pyBrokerAccountRepository.findById(dematAccount.getId()).orElse(dematAccount);
                            placeRequest.setAccessToken(freshAccess);
                            if (refreshedAcc.getToken() != null && refreshedAcc.getToken().getRefreshToken() != null) {
                                placeRequest.setAuthToken(refreshedAcc.getToken().getRefreshToken());
                            }
                            if (refreshedAcc.getSecret() != null && refreshedAcc.getSecret().getVenderInfo() != null) {
                                placeRequest.setVendorInfo(refreshedAcc.getSecret().getVenderInfo());
                            }
                            moResponse = motilalClient.placeOrder(getBaseUrl(dematAccount), dematAccount.getClientId(), placeRequest).get();
                        } else {
                            throw moErr;
                        }
                    } else {
                        throw moErr;
                    }
                }
                order.orderId      = moResponse.optString("uniqueorderid", "");
                order.uniqueOrderId = moResponse.optString("uniqueorderid", "");
            }

            // ── PROFITMART / SHOONYA / FLATTRADE (NOREN OMS) ──────────────────
            if (dematAccount.getBrokerType().isNorenBroker()) {
                log.info("Placing {} order | clientId={} tsym={} qty={} side={}",
                        dematAccount.getBrokerType(), dematAccount.getClientId(), request.getTradingSymbol(),
                        request.getQuantity(), transactionType);

                String tranType = "BUY".equalsIgnoreCase(transactionType) ? "B" : "S";
                String upperSym = request.getTradingSymbol() != null ? request.getTradingSymbol().trim().toUpperCase() : "";
                String norenExch = request.getExchange() != null ? request.getExchange().trim().toUpperCase() : "NSE";
                boolean isNorenDeriv = "NFO".equals(norenExch) || "BFO".equals(norenExch) || "MCX".equals(norenExch);
                boolean isNorenOpt = upperSym.matches(".*(?:^|\\s|\\d)(CE|PE)$")
                        || upperSym.matches("^([A-Z&-]+?)(\\d{1,2}[A-Z]{3}\\d{2,4})?(C|P)(\\d+)$");
                boolean isNorenFut = upperSym.endsWith("FUT") || upperSym.matches(".*\\bFUT\\b.*");

                String priceType = switch (request.getOrderType() != null ? request.getOrderType().toUpperCase() : "MARKET") {
                    case "LIMIT" -> "LMT";
                    case "STOPLOSS", "STOPLOSS_LIMIT" -> "SL-LMT";
                    case "STOPLOSS_MKT", "STOPLOSS_MARKET" -> "SL-MKT";
                    default -> "MKT";
                };
                Double reqPriceObj = request.getPrice();
                double orderPrice = "MKT".equals(priceType) ? 0.0 : (reqPriceObj != null ? reqPriceObj : 0.0);

                // NFO/BFO/MCX Options require LIMIT orders on exchange (Square-Off/Market SELLs auto-convert to Limit @ LTP)
                if (isNorenOpt && ("MKT".equals(priceType) || orderPrice <= 0.0)) {
                    priceType = "LMT";
                    if (reqPriceObj != null && reqPriceObj > 0.0) {
                        orderPrice = reqPriceObj;
                    }
                    if (orderPrice <= 0.0) {
                        String tok = request.getSymbolToken();
                        if ((tok == null || tok.isBlank())) {
                            tok = com.py.controller.LiveMarketDataController.getTokenForSymbol(upperSym);
                        }
                        if (tok != null && !tok.isBlank()) {
                            try {
                                JSONObject qRes = profitmartClient.getQuotes(
                                        dematAccount.getBrokerType(), dematAccount.getClientId(),
                                        accessToken, norenExch, tok).get();
                                if (qRes != null) {
                                    double lp = qRes.optDouble("lp", 0.0);
                                    if (lp > 0.0) {
                                        orderPrice = "SELL".equalsIgnoreCase(transactionType)
                                                ? Math.max(0.05, lp * 0.99)
                                                : (lp * 1.01);
                                    }
                                }
                            } catch (Exception ignored) {}
                        }
                    } else if ("MARKET".equalsIgnoreCase(request.getOrderType())) {
                        orderPrice = "SELL".equalsIgnoreCase(transactionType)
                                ? Math.max(0.05, orderPrice * 0.99)
                                : (orderPrice * 1.01);
                    }
                    if (orderPrice > 0.0) {
                        orderPrice = snapTickPrice(orderPrice);
                    }
                } else if ("LMT".equals(priceType) && (isNorenDeriv || isNorenOpt || isNorenFut) && orderPrice > 0.0) {
                    orderPrice = snapTickPrice(orderPrice);
                }

                String rawProdType = request.getProductType() != null ? request.getProductType().toUpperCase() : "INTRADAY";
                String productType = switch (rawProdType) {
                    case "DELIVERY", "CNC" -> isNorenDeriv ? "M" : "C";
                    case "CARRYFORWARD", "NRML", "MARGIN" -> "M";
                    case "COVER" -> "H";
                    case "BRACKET" -> "B";
                    default -> "I";
                };

                String norenSymbol = resolveProfitmartNorenSymbol(
                        dematAccount.getBrokerType(),
                        dematAccount.getClientId(),
                        accessToken,
                        norenExch,
                        request.getTradingSymbol());

                JSONObject response = null;
                Exception lastNorenEx = null;
                for (int attempt = 0; attempt < 2; attempt++) {
                    try {
                        response = profitmartClient.placeOrder(
                                dematAccount.getBrokerType(),
                                dematAccount.getClientId(),
                                accessToken,
                                norenExch,
                                norenSymbol,
                                tranType,
                                request.getQuantity(),
                                0,
                                priceType,
                                "MKT".equals(priceType) ? 0.0 : orderPrice,
                                null,
                                productType,
                                "DAY",
                                "",
                                "Y".equalsIgnoreCase(request.getAmo()) ? "Yes" : null).get();

                        String stat = response != null ? response.optString("stat", "") : "";
                        String norenOrdNo = response != null ? response.optString("norenordno", "") : "";
                        String emsg = response != null ? response.optString("emsg", "") : "";
                        String lowerEmsg = emsg.toLowerCase();

                        if (attempt == 0 && (norenOrdNo.isBlank() || "Not_Ok".equalsIgnoreCase(stat))
                                && (lowerEmsg.contains("session expired") || lowerEmsg.contains("invalid session")
                                || lowerEmsg.contains("token") || lowerEmsg.contains("unauthorized"))) {
                            log.warn("{} session expired during placeOrder for clientId={}; refreshing and retrying...",
                                    dematAccount.getBrokerType(), dematAccount.getClientId());
                            String refreshed = pyTokenValidationService.refreshTokenInNewTransaction(dematAccount);
                            if (refreshed != null && !refreshed.isBlank()) {
                                accessToken = refreshed;
                                continue;
                            }
                        }
                        break;
                    } catch (Exception exNoren) {
                        lastNorenEx = exNoren;
                        Throwable cause = exNoren.getCause() != null ? exNoren.getCause() : exNoren;
                        String em = cause.getMessage() != null ? cause.getMessage().toLowerCase() : "";
                        if (attempt == 0 && (em.contains("session expired") || em.contains("invalid session")
                                || em.contains("token") || em.contains("unauthorized"))) {
                            String refreshed = pyTokenValidationService.refreshTokenInNewTransaction(dematAccount);
                            if (refreshed != null && !refreshed.isBlank()) {
                                accessToken = refreshed;
                                continue;
                            }
                        }
                        if (attempt == 0 && (em.contains("timed out") || em.contains("timeout")
                                || em.contains("gateway call failed") || em.contains("reset") || em.contains("eof"))) {
                            try { Thread.sleep(350); } catch (InterruptedException ie) { Thread.currentThread().interrupt(); }
                            continue;
                        }
                        throw exNoren;
                    }
                }
                if (response == null && lastNorenEx != null) {
                    throw lastNorenEx;
                }

                order.orderId      = response != null ? response.optString("norenordno", "") : "";
                order.uniqueOrderId = order.orderId;

                if (order.orderId == null || order.orderId.isEmpty()
                        || (response != null && "Not_Ok".equalsIgnoreCase(response.optString("stat", "")))) {
                    String emsg = response != null
                            ? response.optString("emsg", "Rejected by " + dematAccount.getBrokerType())
                            : ("Null response from " + dematAccount.getBrokerType());
                    audit.setStatus("FAILED");
                    audit.setRemarks(emsg);
                    individualOrderAuditRepository.save(audit);
                    throw new RuntimeException("Order failed — " + emsg);
                }
                com.py.service.impl.MasterMobileCopyTradingService.markWebsiteHandledOrder(order.orderId);
            }

            // ── UPSTOX ────────────────────────────────────────────────────────
            if (dematAccount.getBrokerType().equals(BrokerType.UPSTOX)) {
                Map<String, Object> orderPayload = new HashMap<>();
                orderPayload.put("clientId", dematAccount.getClientId());
                orderPayload.put("accessToken", accessToken);
                orderPayload.put("quantity", request.getQuantity());
                orderPayload.put("product", request.getProductType() != null ? request.getProductType() : "D");
                orderPayload.put("validity", "DAY");
                orderPayload.put("price", request.getPrice() != null ? request.getPrice() : 0.0);
                orderPayload.put("tag", "panchayagnam");
                orderPayload.put("instrumentToken", request.getSymbolToken() != null ? request.getSymbolToken() : request.getTradingSymbol());
                orderPayload.put("orderType", request.getOrderType() != null ? request.getOrderType() : "MARKET");
                orderPayload.put("transactionType", transactionType);
                orderPayload.put("disclosedQuantity", 0);
                orderPayload.put("triggerPrice", 0.0);
                orderPayload.put("isAmo", "Y".equals(request.getAmo()));

                JSONObject response = upstoxClient.placeOrder(getBaseUrl(dematAccount), orderPayload).get();
                order.orderId = response.optString("orderId", "");
                order.uniqueOrderId = response.optString("orderId", "");
            }

            // ── ZERODHA ───────────────────────────────────────────────────────
            if (dematAccount.getBrokerType().equals(BrokerType.ZERODHA)) {
                Map<String, Object> orderPayload = new HashMap<>();
                orderPayload.put("clientId", dematAccount.getClientId());
                orderPayload.put("apiKey", secret.getApiKey());
                orderPayload.put("accessToken", accessToken);
                String kiteSym = request.getTradingSymbol() != null ? request.getTradingSymbol().trim().toUpperCase() : "";
                if ("NSE".equalsIgnoreCase(request.getExchange()) && kiteSym.endsWith("-EQ")) {
                    kiteSym = kiteSym.substring(0, kiteSym.length() - 3);
                }
                orderPayload.put("tradingsymbol", kiteSym);
                orderPayload.put("exchange", request.getExchange());
                orderPayload.put("transactionType", transactionType);
                orderPayload.put("orderType", request.getOrderType() != null ? request.getOrderType() : "MARKET");
                orderPayload.put("quantity", request.getQuantity());
                orderPayload.put("product", request.getProductType() != null ? request.getProductType() : "CNC");
                orderPayload.put("price", request.getPrice() != null ? request.getPrice() : 0.0);
                orderPayload.put("triggerPrice", 0.0);
                orderPayload.put("validity", "DAY");
                orderPayload.put("disclosedQuantity", 0);
                orderPayload.put("tag", "panchayagnam");

                JSONObject response = zerodhaClient.placeOrder(getBaseUrl(dematAccount), orderPayload).get();
                order.orderId = response.optString("orderId", "");
                order.uniqueOrderId = response.optString("orderId", "");
            }

            // ── GOODWILL ──────────────────────────────────────────────────────
            if (dematAccount.getBrokerType().equals(BrokerType.GOODWILL)) {
                Map<String, Object> orderPayload = new HashMap<>();
                orderPayload.put("clientId", dematAccount.getClientId());
                orderPayload.put("accessToken", accessToken);
                orderPayload.put("exchangeSegment", request.getExchange() != null ? request.getExchange() : "NSE");
                orderPayload.put("exchangeInstrumentId", request.getSymbolToken() != null ? request.getSymbolToken() : "");
                orderPayload.put("productType", request.getProductType() != null ? request.getProductType() : "CNC");
                orderPayload.put("orderType", request.getOrderType() != null ? request.getOrderType() : "MARKET");
                orderPayload.put("orderSide", transactionType);
                orderPayload.put("timeInForce", "DAY");
                orderPayload.put("disclosedQuantity", 0);
                orderPayload.put("orderQuantity", request.getQuantity());
                orderPayload.put("limitPrice", request.getPrice() != null ? request.getPrice() : 0.0);
                orderPayload.put("stopPrice", 0.0);
                orderPayload.put("orderUniqueIdentifier", "PANCHAYAGNAM_" + System.currentTimeMillis());

                JSONObject response = goodwillClient.placeOrder(getBaseUrl(dematAccount), orderPayload).get();
                order.orderId = response.optString("orderId", "");
                order.uniqueOrderId = response.optString("orderId", "");
            }

            audit.setStatus("SUCCESS");
            audit.setOrderId(order.orderId);
            audit.setUniqueOrderId(order.uniqueOrderId);
            audit.setRemarks(null);
            individualOrderAuditRepository.save(audit);
            com.py.service.impl.MasterMobileCopyTradingService.markWebsiteHandledOrder(order.orderId);
            com.py.service.impl.MasterMobileCopyTradingService.markWebsiteHandledOrder(order.uniqueOrderId);

            log.info("{} order SUCCESS — clientId={} symbol={} orderId={}",
                    transactionType, dematAccount.getClientId(),
                    request.getTradingSymbol(), order.orderId);

            return order;

        } catch (RuntimeException e) {
            throw e;
        } catch (Exception e) {
            Throwable root = (e instanceof java.util.concurrent.ExecutionException && e.getCause() != null)
                    ? e.getCause()
                    : e;
            String cleanMsg = root.getMessage() != null ? root.getMessage() : "Order execution failed";
            cleanMsg = cleanMsg.replaceFirst("^(Order failed:\\s*)+", "")
                    .replaceFirst("^(Place order failed:\\s*)+", "")
                    .trim();
            audit.setStatus("FAILED");
            audit.setRemarks(cleanMsg);
            individualOrderAuditRepository.save(audit);
            log.error("Order failed — clientId={} symbol={} error={}",
                    dematAccount.getClientId(), request.getTradingSymbol(), cleanMsg);
            throw new RuntimeException(cleanMsg);
        }
    }

    // ── GROUPED BROKER ACCOUNTS ───────────────────────────────────────────────
    public Map<String, List<Map<String, Object>>> getBrokerAccountsGroupedByType(Long pyId) {
        List<PyBrokerAccountEntity> accounts = pyBrokerAccountRepository
                .findByPyUserIdAndActive(pyId, true);

        Map<String, List<Map<String, Object>>> groupedAccounts = new LinkedHashMap<>();
        for (BrokerType brokerType : BrokerType.values()) {
            groupedAccounts.put(brokerType.name(), new ArrayList<>());
        }
        for (PyBrokerAccountEntity account : accounts) {
            Map<String, Object> accountMap = new LinkedHashMap<>();
            accountMap.put("brokerId", account.getId());
            accountMap.put("clientId", account.getClientId());
            groupedAccounts.get(account.getBrokerType().name()).add(accountMap);
        }
        return groupedAccounts;
    }

    // ── ORDER HISTORY ─────────────────────────────────────────────────────────
    @Override
    public JSONObject getOrderHistory(Long accId) throws DeActivatedAccountException {
        PyBrokerAccountEntity dematAccount = pyBrokerAccountRepository
                .findById(accId)
                .orElseThrow(() -> new RuntimeException("Account not found: " + accId));

        if (!dematAccount.getActive()) {
            throw new DeActivatedAccountException(
                    "Live Feed can't be run for deactivated accounts: " + accId);
        }

        // ── PAPER TRADING ORDER HISTORY ──────────────────────────────
        if (paperTradingService.isPaperTradingEnabled()) {
            return getPaperOrderHistory(accId, dematAccount);
        }

        JSONObject resultJson = switch (dematAccount.getBrokerType()) {

            case ANGELONE -> {
                try {
                    String accessToken = pyTokenValidationService.getValidAccessToken(accId);
                    if (accessToken == null) throw new RuntimeException(
                            "Token unavailable for clientId: " + dematAccount.getClientId());
                    JSONObject result;
                    try {
                        result = angelOneClient.getOrderHistory(
                                getBaseUrl(dematAccount),
                                dematAccount.getClientId(),
                                dematAccount.getSecret().getApiKey(),
                                accessToken).get();
                    } catch (Exception angelEx) {
                        String em = angelEx.getMessage() != null ? angelEx.getMessage().toLowerCase() : "";
                        if (em.contains("ag8001") || em.contains("ag8002") || em.contains("ab1010")
                                || em.contains("invalid token") || em.contains("token expired")
                                || em.contains("unauthorized")) {
                            String refreshed = pyTokenValidationService.refreshTokenInNewTransaction(dematAccount);
                            if (refreshed != null && !refreshed.isBlank()) {
                                result = angelOneClient.getOrderHistory(
                                        getBaseUrl(dematAccount),
                                        dematAccount.getClientId(),
                                        dematAccount.getSecret().getApiKey(),
                                        refreshed).get();
                            } else {
                                throw angelEx;
                            }
                        } else {
                            throw angelEx;
                        }
                    }
                    yield normalizeAngelOneOrders(result);
                } catch (Exception e) {
                    throw new RuntimeException("Failed to fetch order history: " + e.getMessage(), e);
                }
            }

            case MOTILAL -> {
                try {
                    String accessToken = pyTokenValidationService.getValidAccessToken(accId);
                    if (accessToken == null) throw new RuntimeException(
                            "Token unavailable for clientId: " + dematAccount.getClientId());
                    JSONObject response = motilalClient.getOrderHistory(
                            getBaseUrl(dematAccount),
                            dematAccount.getClientId(),
                            dematAccount.getSecret().getApiKey(),
                            dematAccount.getSecret().getApiSecret(),
                            dematAccount.getSecret().getVenderInfo(),
                            dematAccount.getToken().getRefreshToken(),
                            accessToken).get();
                    if (response == null) throw new RuntimeException("Failed to fetch order history");
                    yield normalizeMotilalOrders(response);
                } catch (Exception e) {
                    throw new RuntimeException("Failed to fetch Motilal order history: " + e.getMessage(), e);
                }
            }

            case DHAN -> {
                try {
                    String accessToken = pyTokenValidationService.getValidAccessToken(accId);
                    if (accessToken == null) throw new RuntimeException(
                            "Token unavailable for clientId: " + dematAccount.getClientId());
                    JSONObject response = dhanClient.getOrderHistory(
                            getBaseUrl(dematAccount),
                            dematAccount.getClientId(),
                            accessToken).get();
                    if (response == null) throw new RuntimeException("Failed to fetch Dhan order history");
                    yield normalizeDhanOrders(response);
                } catch (Exception e) {
                    throw new RuntimeException("Failed to fetch Dhan order history: " + e.getMessage(), e);
                }
            }

            case PROFITMART, SHOONYA, FLATTRADE -> {
                try {
                    String accessToken = pyTokenValidationService.getValidAccessToken(accId);
                    if (accessToken == null) throw new RuntimeException(
                            "Token unavailable for clientId: " + dematAccount.getClientId());
                    JSONArray result;
                    try {
                        result = profitmartClient.getOrderBook(
                                dematAccount.getBrokerType(),
                                dematAccount.getClientId(),
                                accessToken).get();
                    } catch (Exception norenEx) {
                        String em = norenEx.getMessage() != null ? norenEx.getMessage().toLowerCase() : "";
                        if (em.contains("session") || em.contains("invalid") || em.contains("token")) {
                            String refreshed = pyTokenValidationService.refreshTokenInNewTransaction(dematAccount);
                            if (refreshed != null && !refreshed.isBlank()) {
                                result = profitmartClient.getOrderBook(
                                        dematAccount.getBrokerType(),
                                        dematAccount.getClientId(),
                                        refreshed).get();
                            } else {
                                throw norenEx;
                            }
                        } else {
                            throw norenEx;
                        }
                    }
                    yield normalizeProfitmartOrders(result, dematAccount.getBrokerType().name());
                } catch (Exception e) {
                    throw new RuntimeException("Failed to fetch " + dematAccount.getBrokerType() + " order history: " + e.getMessage(), e);
                }
            }

            case UPSTOX -> {
                try {
                    String accessToken = pyTokenValidationService.getValidAccessToken(accId);
                    if (accessToken == null) throw new RuntimeException(
                            "Token unavailable for clientId: " + dematAccount.getClientId());
                    JSONObject result = upstoxClient.getOrderHistory(
                            getBaseUrl(dematAccount),
                            dematAccount.getClientId(),
                            accessToken).get();
                    yield result != null ? result : buildOrderResponse(new JSONArray());
                } catch (Exception e) {
                    throw new RuntimeException("Failed to fetch Upstox order history: " + e.getMessage(), e);
                }
            }

            case ZERODHA -> {
                try {
                    String accessToken = pyTokenValidationService.getValidAccessToken(accId);
                    if (accessToken == null) throw new RuntimeException(
                            "Token unavailable for clientId: " + dematAccount.getClientId());
                    String apiKey = dematAccount.getSecret() != null ? dematAccount.getSecret().getApiKey() : "";
                    JSONObject result = zerodhaClient.getOrderHistory(
                            getBaseUrl(dematAccount),
                            dematAccount.getClientId(),
                            apiKey,
                            accessToken).get();
                    yield result != null ? result : buildOrderResponse(new JSONArray());
                } catch (Exception e) {
                    throw new RuntimeException("Failed to fetch Zerodha order history: " + e.getMessage(), e);
                }
            }

            case GOODWILL -> {
                try {
                    String accessToken = pyTokenValidationService.getValidAccessToken(accId);
                    if (accessToken == null) throw new RuntimeException(
                            "Token unavailable for clientId: " + dematAccount.getClientId());
                    JSONObject result = goodwillClient.getOrderHistory(
                            getBaseUrl(dematAccount),
                            dematAccount.getClientId(),
                            accessToken).get();
                    yield result != null ? result : buildOrderResponse(new JSONArray());
                } catch (Exception e) {
                    throw new RuntimeException("Failed to fetch Goodwill order history: " + e.getMessage(), e);
                }
            }

            default -> buildOrderResponse(new JSONArray());
        };
        return enrichOrdersWithClientAndAuditFailures(accId, dematAccount, resultJson);
    }

    private JSONObject enrichOrdersWithClientAndAuditFailures(
            Long accId, PyBrokerAccountEntity dematAccount, JSONObject orderResp) {
        if (orderResp == null) {
            orderResp = buildOrderResponse(new JSONArray());
        }
        JSONArray data = orderResp.optJSONArray("data");
        if (data == null) {
            data = new JSONArray();
            orderResp.put("data", data);
        }
        String clientId = dematAccount.getClientId() != null ? dematAccount.getClientId() : "";
        String brokerName = dematAccount.getBrokerType() != null ? dematAccount.getBrokerType().name() : "BROKER";
        java.util.Set<String> seenIds = new java.util.HashSet<>();
        for (int i = 0; i < data.length(); i++) {
            JSONObject o = data.optJSONObject(i);
            if (o == null) continue;
            if (!o.has("clientId") || o.optString("clientId", "").isBlank()) o.put("clientId", clientId);
            if (!o.has("accId")) o.put("accId", accId);
            if (!o.has("broker") || o.optString("broker", "").isBlank()) o.put("broker", brokerName);
            String oid = o.optString("orderid", "");
            if (!oid.isBlank()) seenIds.add(oid);
        }

        // Include today's pre-orderbook FAILED audits so rejected legs (e.g. session/margin/timeout) are visible
        if (individualOrderAuditRepository != null) {
            try {
                LocalDate today = LocalDate.now();
                List<IndividualOrderAuditEntity> audits =
                        individualOrderAuditRepository.findByDematAccountIdOrderByExecutedAtDesc(accId);
                for (IndividualOrderAuditEntity a : audits) {
                    if (a.getExecutedAt() == null || !today.equals(a.getExecutedAt().toLocalDate())) continue;
                    if (!"FAILED".equalsIgnoreCase(a.getStatus())) continue;
                    String auditOid = a.getOrderId() != null && !a.getOrderId().isBlank()
                            ? a.getOrderId()
                            : "FAIL-" + a.getId();
                    if (seenIds.contains(auditOid)) continue;
                    int qty = a.getQuantity() != null ? a.getQuantity() : 0;
                    double p = a.getPrice() != null ? a.getPrice() : 0.0;
                    String time = a.getExecutedAt().format(java.time.format.DateTimeFormatter.ofPattern("dd-MMM-yyyy HH:mm:ss"));
                    JSONObject obj = buildUnifiedOrder(
                            a.getVariety() != null ? a.getVariety() : "NORMAL",
                            a.getOrderType() != null ? a.getOrderType() : "MARKET",
                            a.getProductType() != null ? a.getProductType() : "INTRADAY",
                            "DAY",
                            p, 0.0, qty, 0,
                            a.getTradingSymbol() != null ? a.getTradingSymbol() : "",
                            a.getTransactionType() != null ? a.getTransactionType() : "SELL",
                            a.getExchange() != null ? a.getExchange() : "NSE",
                            a.getSymbolToken() != null ? a.getSymbolToken() : "",
                            p, 0, qty,
                            auditOid, auditOid, "",
                            "rejected",
                            time, time,
                            a.getRemarks() != null ? a.getRemarks() : "Order failed before reaching broker",
                            brokerName);
                    obj.put("clientId", clientId);
                    obj.put("accId", accId);
                    data.put(obj);
                }
            } catch (Exception ignored) {}
        }
        return orderResp;
    }

    private JSONObject getPaperOrderHistory(Long accId, PyBrokerAccountEntity dematAccount) {
        List<IndividualOrderAuditEntity> audits =
                individualOrderAuditRepository.findByDematAccountIdOrderByExecutedAtDesc(accId);

        JSONArray normalized = new JSONArray();
        for (IndividualOrderAuditEntity a : audits) {
            String status = "SUCCESS".equalsIgnoreCase(a.getStatus()) ? "complete" : "rejected";
            int qty = a.getQuantity() != null ? a.getQuantity() : 0;
            int filled = "complete".equals(status) ? qty : 0;
            double p = a.getPrice() != null ? a.getPrice() : 0.0;
            String time = a.getExecutedAt() != null ? a.getExecutedAt().toString() : "";

            JSONObject obj = buildUnifiedOrder(
                    a.getVariety() != null ? a.getVariety() : "NORMAL",
                    a.getOrderType() != null ? a.getOrderType() : "LIMIT",
                    a.getProductType() != null ? a.getProductType() : "DELIVERY",
                    "DAY",
                    p,
                    0.0,
                    qty,
                    0,
                    a.getTradingSymbol() != null ? a.getTradingSymbol() : "",
                    a.getTransactionType() != null ? a.getTransactionType() : "BUY",
                    a.getExchange() != null ? a.getExchange() : "NSE",
                    a.getSymbolToken() != null ? a.getSymbolToken() : "",
                    p,
                    filled,
                    qty - filled,
                    a.getOrderId() != null ? a.getOrderId() : "",
                    a.getUniqueOrderId() != null ? a.getUniqueOrderId() : "",
                    a.getOrderId() != null ? a.getOrderId() : "",
                    status,
                    time,
                    time,
                    a.getRemarks() != null ? a.getRemarks() : "[PAPER TRADING - SIMULATED ORDER]",
                    dematAccount.getBrokerType() != null ? dematAccount.getBrokerType().name() : "SIMULATED"
            );
            obj.put("isSimulated", true);
            normalized.put(obj);
        }
        return buildOrderResponse(normalized);
    }

    // ── NORMALIZE ORDERS ──────────────────────────────────────────────────────
    private JSONObject normalizeAngelOneOrders(JSONObject response) {
        try {
            JSONArray data = response.optJSONArray("data");
            if (data == null) return buildOrderResponse(new JSONArray());
            JSONArray normalized = new JSONArray();
            for (int i = 0; i < data.length(); i++) {
                JSONObject o = data.getJSONObject(i);
                normalized.put(buildUnifiedOrder(
                        o.optString("variety", "NORMAL"),
                        o.optString("ordertype", ""),
                        o.optString("producttype", ""),
                        o.optString("duration", "DAY"),
                        o.optDouble("price", 0),
                        o.optDouble("triggerprice", 0),
                        o.optInt("quantity", 0),
                        o.optInt("disclosedquantity", 0),
                        o.optString("tradingsymbol", ""),
                        o.optString("transactiontype", ""),
                        o.optString("exchange", ""),
                        o.optString("symboltoken", ""),
                        o.optDouble("averageprice", 0),
                        o.optInt("filledshares", 0),
                        o.optInt("unfilledshares", 0),
                        o.optString("orderid", ""),
                        o.optString("uniqueorderid", ""),
                        o.optString("exchangeorderid", ""),
                        o.optString("orderstatus", ""),
                        o.optString("updatetime", ""),
                        o.optString("exchtime", ""),
                        o.optString("text", ""),
                        "ANGELONE"));
            }
            return buildOrderResponse(normalized);
        } catch (Exception e) {
            log.error("normalizeAngelOneOrders failed: {}", e.getMessage());
            return buildOrderResponse(new JSONArray());
        }
    }

    private JSONObject normalizeMotilalOrders(JSONObject response) {
        try {
            JSONArray data = response.optJSONArray("data");
            if (data == null) return buildOrderResponse(new JSONArray());
            JSONArray normalized = new JSONArray();
            for (int i = 0; i < data.length(); i++) {
                JSONObject o = data.getJSONObject(i);
                normalized.put(buildUnifiedOrder(
                        o.optString("ordercategory", "NORMAL"),
                        o.optString("ordertype", "").toUpperCase(),
                        o.optString("producttype", ""),
                        o.optString("orderduration", "DAY").toUpperCase(),
                        o.optDouble("price", 0),
                        o.optDouble("triggerprice", 0),
                        o.optInt("orderqty", 0),
                        o.optInt("disclosedqty", 0),
                        o.optString("symbol", ""),
                        o.optString("buyorsell", "").toUpperCase(),
                        o.optString("exchange", ""),
                        String.valueOf(o.optLong("symboltoken", 0)),
                        o.optDouble("averageprice", 0),
                        o.optInt("totalqtytraded", 0),
                        o.optInt("totalqtyremaining", 0),
                        o.optString("orderid", ""),
                        o.optString("uniqueorderid", ""),
                        "",
                        mapMotilalStatus(o.optString("orderstatus", "")),
                        o.optString("lastmodifiedtime", ""),
                        o.optString("entrydatetime", ""),
                        o.optString("error", ""),
                        "MOTILAL"));
            }
            return buildOrderResponse(normalized);
        } catch (Exception e) {
            log.error("normalizeMotilalOrders failed: {}", e.getMessage());
            return buildOrderResponse(new JSONArray());
        }
    }

    private JSONObject normalizeDhanOrders(JSONObject response) {
        try {
            JSONArray data = response.optJSONArray("data");
            if (data == null) return buildOrderResponse(new JSONArray());
            JSONArray normalized = new JSONArray();
            for (int i = 0; i < data.length(); i++) {
                JSONObject o = data.getJSONObject(i);
                normalized.put(buildUnifiedOrder(
                        "NORMAL",
                        o.optString("orderType", ""),
                        o.optString("productType", ""),
                        o.optString("validity", "DAY"),
                        o.optDouble("price", 0),
                        o.optDouble("triggerPrice", 0),
                        o.optInt("quantity", 0),
                        o.optInt("disclosedQuantity", 0),
                        o.optString("tradingSymbol", ""),
                        o.optString("transactionType", ""),
                        o.optString("exchangeSegment", ""),
                        o.optString("securityId", ""),
                        o.optDouble("averageTradedPrice", 0),
                        o.optInt("filledQty", 0),
                        o.optInt("remainingQuantity", 0),
                        o.optString("orderId", ""),
                        o.optString("orderId", ""),
                        o.optString("exchangeOrderId", ""),
                        mapDhanStatus(o.optString("orderStatus", "")),
                        o.optString("updateTime", ""),
                        o.optString("createTime", ""),
                        o.optString("omsErrorDescription", ""),
                        "DHAN"));
            }
            return buildOrderResponse(normalized);
        } catch (Exception e) {
            log.error("normalizeDhanOrders failed: {}", e.getMessage());
            return buildOrderResponse(new JSONArray());
        }
    }

    private JSONObject normalizeProfitmartOrders(JSONArray data, String brokerLabel) {
        try {
            if (data == null) return buildOrderResponse(new JSONArray());
            JSONArray normalized = new JSONArray();
            for (int i = 0; i < data.length(); i++) {
                JSONObject o = data.getJSONObject(i);
                int totalQty  = o.optInt("qty", 0);
                int filledQty = o.optInt("fillshares", 0);
                String rawTran = o.optString("trantype", "").trim().toUpperCase();
                String txType = "B".equals(rawTran) || "BUY".equals(rawTran) ? "BUY"
                        : ("S".equals(rawTran) || "SELL".equals(rawTran) ? "SELL" : rawTran);
                String rawOrdType = o.optString("prctyp", "").trim().toUpperCase();
                String ordType = switch (rawOrdType) {
                    case "MKT" -> "MARKET";
                    case "LMT" -> "LIMIT";
                    case "SL-LMT" -> "STOPLOSS_LIMIT";
                    case "SL-MKT" -> "STOPLOSS_MARKET";
                    default -> rawOrdType;
                };
                String rawPrd = o.optString("prd", "").trim().toUpperCase();
                String prodType = switch (rawPrd) {
                    case "I" -> "INTRADAY";
                    case "C" -> "DELIVERY";
                    case "M" -> "CARRYFORWARD";
                    case "H" -> "COVER";
                    case "B" -> "BRACKET";
                    default -> rawPrd;
                };
                double orderPrc = o.optDouble("prc", 0);
                double avgPrc = o.optDouble("avgprc", 0);
                if (avgPrc <= 0.0) avgPrc = orderPrc;
                String remarks = o.optString("rejreason", "");
                if (remarks.isBlank()) remarks = o.optString("emsg", "");
                normalized.put(buildUnifiedOrder(
                        "NORMAL",
                        ordType,
                        prodType,
                        o.optString("ret", "DAY"),
                        orderPrc,
                        o.optDouble("trgprc", 0),
                        totalQty,
                        o.optInt("dscqty", 0),
                        o.optString("tsym", ""),
                        txType,
                        o.optString("exch", ""),
                        o.optString("token", ""),
                        avgPrc,
                        filledQty,
                        Math.max(0, totalQty - filledQty),
                        o.optString("norenordno", ""),
                        o.optString("norenordno", ""),
                        o.optString("exch_tm", ""),
                        mapProfitmartStatus(o.optString("status", "")),
                        o.optString("norentm", ""),
                        o.optString("exch_tm", ""),
                        remarks,
                        brokerLabel != null ? brokerLabel : "PROFITMART"));
            }
            return buildOrderResponse(normalized);
        } catch (Exception e) {
            log.error("normalizeProfitmartOrders failed: {}", e.getMessage());
            return buildOrderResponse(new JSONArray());
        }
    }

    // ── STATUS MAPPERS ────────────────────────────────────────────────────────
    private String mapProfitmartStatus(String status) {
        if (status == null) return "unknown";
        return switch (status.toUpperCase()) {
            case "OPEN"            -> "open";
            case "COMPLETE"        -> "complete";
            case "CANCELLED"       -> "cancelled";
            case "REJECTED"        -> "rejected";
            case "TRIGGER_PENDING" -> "trigger pending";
            case "OPEN_PENDING"    -> "open";
            default                -> status.toLowerCase();
        };
    }

    private String mapMotilalStatus(String status) {
        if (status == null) return "unknown";
        return switch (status.toLowerCase()) {
            case "confirm", "confirmed"           -> "open";
            case "executed", "fully executed"     -> "complete";
            case "cancelled", "cancel"            -> "cancelled";
            case "rejected", "error"              -> "rejected";
            case "open pending", "modify pending" -> "open";
            case "trigger pending"                -> "trigger pending";
            default                               -> status.toLowerCase();
        };
    }

    private String mapDhanStatus(String status) {
        if (status == null) return "unknown";
        return switch (status.toUpperCase()) {
            case "PENDING", "TRANSIT", "PART_TRADED" -> "open";
            case "TRADED"                            -> "complete";
            case "CANCELLED", "EXPIRED"              -> "cancelled";
            case "REJECTED"                          -> "rejected";
            default                                  -> status.toLowerCase();
        };
    }

    // ── UNIFIED ORDER BUILDER ─────────────────────────────────────────────────
    private JSONObject buildUnifiedOrder(
            String variety, String orderType, String productType,
            String duration, double price, double triggerPrice,
            int quantity, int disclosedQty, String tradingSymbol,
            String txType, String exchange, String symbolToken,
            double avgPrice, int filledShares, int unfilledShares,
            String orderId, String uniqueOrderId, String exchangeOrderId,
            String orderStatus, String updateTime, String exchTime,
            String remarks, String broker) {

        JSONObject obj = new JSONObject();
        obj.put("variety",          variety);
        obj.put("ordertype",        orderType);
        obj.put("producttype",      productType);
        obj.put("duration",         duration);
        obj.put("price",            round(price));
        obj.put("triggerprice",     round(triggerPrice));
        obj.put("quantity",         quantity);
        obj.put("disclosedquantity",disclosedQty);
        obj.put("tradingsymbol",    tradingSymbol);
        obj.put("transactiontype",  txType);
        obj.put("exchange",         exchange);
        obj.put("symboltoken",      symbolToken);
        obj.put("averageprice",     round(avgPrice));
        obj.put("filledshares",     filledShares);
        obj.put("unfilledshares",   unfilledShares);
        if (broker.equals("MOTILAL")) {
            obj.put("orderid",      uniqueOrderId);
            obj.put("uniqueorderid",orderId);
        } else {
            obj.put("orderid",      orderId);
            obj.put("uniqueorderid",uniqueOrderId);
        }
        obj.put("exchangeorderid",  exchangeOrderId);
        obj.put("orderstatus",      orderStatus);
        obj.put("status",           orderStatus);
        obj.put("updatetime",       updateTime);
        obj.put("exchtime",         exchTime);
        obj.put("text",             remarks);
        obj.put("broker",           broker);
        return obj;
    }

    private JSONObject buildOrderResponse(JSONArray orders) {
        JSONObject response = new JSONObject();
        response.put("status",    true);
        response.put("message",   "SUCCESS");
        response.put("errorcode", "");
        response.put("data",      orders);
        return response;
    }

    private double round(double value) {
        return Math.round(value * 100.0) / 100.0;
    }

    // ── BUILD SMART CONNECT ───────────────────────────────────────────────────
    private SmartConnect buildSmartConnect(Long accId) {
        PyBrokerAccountEntity dematAccount = pyBrokerAccountRepository
                .findById(accId)
                .orElseThrow(() -> new RuntimeException("Account not found: " + accId));
        PyBrokerSecret secret = dematAccount.getSecret();
        if (secret == null) throw new RuntimeException(
                "No API credentials for: " + dematAccount.getClientId());
        String accessToken = pyTokenValidationService.getValidAccessToken(accId);
        if (accessToken == null) throw new RuntimeException(
                "Token unavailable for clientId: " + dematAccount.getClientId());
        SmartConnect smartConnect = new SmartConnect(secret.getApiKey());
        smartConnect.setAccessToken(accessToken);
        return smartConnect;
    }

    // ── ORDER PARAMS BUILDERS ─────────────────────────────────────────────────
    public OrderParams getAngelOneOrderParams(IndividualOrderRequest request) {
        OrderParams orderParams = new OrderParams();
        orderParams.setExchange(request.getExchange());
        orderParams.setTradingsymbol(request.getTradingSymbol());
        orderParams.setSymboltoken(request.getSymbolToken());
        orderParams.setOrdertype(request.getOrderType());
        orderParams.setProducttype(request.getProductType());
        orderParams.setQuantity(request.getQuantity());
        orderParams.setPrice(request.getPrice());
        orderParams.setDuration("DAY");
        orderParams.setSquareoff("0");
        orderParams.setStoploss("0");
        orderParams.setTriggerprice("0");
        return orderParams;
    }

    public DhanOrderParams getDhanOrderParams(IndividualOrderRequest request) {
        DhanOrderParams orderParams = new DhanOrderParams();
        orderParams.setDhanClientId("");
        orderParams.setCorrelationId("PANCHAYAGAM_" + System.currentTimeMillis());
        orderParams.setExchangeSegment(dhanAccountService.toDhanExchange(request.getExchange()));
        orderParams.setProductType(dhanAccountService.toDhanProductType(request.getProductType()));
        orderParams.setOrderType(dhanAccountService.toDhanOrderType(request.getOrderType()));
        orderParams.setValidity("DAY");
        orderParams.setSecurityId(request.getSymbolToken());
        orderParams.setQuantity(request.getQuantity());
        orderParams.setDisclosedQuantity(0);
        orderParams.setPrice(request.getPrice());
        orderParams.setTriggerPrice(0.0);
        orderParams.setAfterMarketOrder(false);
        orderParams.setAmoTime("OPEN");
        return orderParams;
    }

    private static boolean isLiveHoursNow() {
        java.time.ZonedDateTime istNow = java.time.ZonedDateTime.now(java.time.ZoneId.of("Asia/Kolkata"));
        java.time.DayOfWeek dow = istNow.getDayOfWeek();
        int mins = istNow.getHour() * 60 + istNow.getMinute();
        return dow != java.time.DayOfWeek.SATURDAY && dow != java.time.DayOfWeek.SUNDAY
                && mins >= (9 * 60 + 15) && mins <= (15 * 60 + 30);
    }

    private static boolean isMcxLiveHoursNow() {
        java.time.ZonedDateTime istNow = java.time.ZonedDateTime.now(java.time.ZoneId.of("Asia/Kolkata"));
        java.time.DayOfWeek dow = istNow.getDayOfWeek();
        int mins = istNow.getHour() * 60 + istNow.getMinute();
        return dow != java.time.DayOfWeek.SATURDAY && dow != java.time.DayOfWeek.SUNDAY
                && mins >= (9 * 60) && mins <= (23 * 60 + 30);
    }

    public MotilolOrderParams getMotiolOrderParams(IndividualOrderRequest request) {
        MotilolOrderParams orderParams = new MotilolOrderParams();
        orderParams.setExchange(request.getExchange());
        orderParams.setSymbolToken(Integer.parseInt(request.getSymbolToken().trim()));
        String orderType = switch (request.getOrderType()) {
            case "STOPLOSS_LIMIT", "STOPLOSS_MARKET" -> "STOPLOSS";
            case "MARKET"                            -> "MARKET";
            case "LIMIT"                             -> "LIMIT";
            default                                  -> "MARKET";
        };
        orderParams.setOrderType(orderType);
        String reqEx = request.getExchange() != null ? request.getExchange().toUpperCase() : "NSE";
        boolean isLiveHours = ("MCX".equals(reqEx) || "NCDEX".equals(reqEx))
                ? isMcxLiveHoursNow()
                : isLiveHoursNow();

        String productType = switch (request.getProductType()) {
            case "DELIVERY"              -> "DELIVERY";
            case "INTRADAY"              -> "VALUEPLUS";
            case "CARRYFORWARD", "MARGIN" -> "NORMAL";
            default                      -> "NORMAL";
        };
        if (!isLiveHours && "VALUEPLUS".equals(productType)) {
            productType = ("NSE".equals(reqEx) || "BSE".equals(reqEx)) ? "DELIVERY" : "NORMAL";
        }
        orderParams.setProductType(productType);
        orderParams.setOrderDuration("DAY");
        orderParams.setPrice(request.getPrice());
        orderParams.setTriggerPrice(0.0);
        orderParams.setQuantityInLot(request.getQuantity());
        orderParams.setDisclosedQuantity(0);
        boolean isAmo = !isLiveHours || "Y".equalsIgnoreCase(request.getAmo()) || "AMO".equalsIgnoreCase(request.getVariety());
        orderParams.setAmoOrder(isAmo ? "Y" : "N");
        orderParams.setGoodTillDate("");
        orderParams.setAlgoId("");
        orderParams.setTag("PANCHAYAGM");
        orderParams.setParticipantCode("");
        return orderParams;
    }

    // ── GROUPED BROKER ACCOUNTS (Summary DTO) ─────────────────────────────────
    @Override
    @Transactional(readOnly = true)
    public ApiResponse<Map<String, List<PyBrokerAccountSummaryDto>>> getBrokerAccountsGrouped(Long pyId) {
        try {
            PyUser user = pyUserRepository.findById(pyId)
                    .orElseThrow(() -> new RuntimeException("User not found with pyId: " + pyId));
            List<PyBrokerAccountEntity> accounts = pyBrokerAccountRepository.findByPyUserIdAndActiveTrue(pyId);

            Map<String, List<PyBrokerAccountSummaryDto>> groupedAccounts = new LinkedHashMap<>();
            for (BrokerType brokerType : BrokerType.values()) {
                groupedAccounts.put(brokerType.name(), new ArrayList<>());
            }
            for (PyBrokerAccountEntity account : accounts) {
                PyBrokerAccountSummaryDto dto = new PyBrokerAccountSummaryDto();
                dto.setBrokerId(account.getId());
                dto.setBrokerClientId(account.getClientId());
                dto.setUserName(account.getUserName());
                dto.setPyId(account.getPyUser().getId());
                dto.setIsActive(account.getActive());
                dto.setIsOwn(account.getIsOwn());
                groupedAccounts.get(account.getBrokerType().name()).add(dto);
            }
            return ApiResponse.success("Broker accounts fetched successfully", groupedAccounts);
        } catch (Exception e) {
            log.error("Failed to fetch grouped broker accounts for pyId={}: {}", pyId, e.getMessage());
            return ApiResponse.error(500, "Failed to fetch broker accounts: " + e.getMessage());
        }
    }

    // ── POSITIONS ─────────────────────────────────────────────────────────────
    @Override
    public JSONObject getPositions(Long accId) {
        PyBrokerAccountEntity account = pyBrokerAccountRepository
                .findById(accId)
                .orElseThrow(() -> new RuntimeException("Account not found: " + accId));

        if (paperTradingService.isPaperTradingEnabled()) {
            List<com.py.trading.entity.PaperPositionEntity> paperPositions = paperTradingEngine.getPositions(accId);
            JSONObject response = new JSONObject();
            response.put("status", true);
            response.put("message", "SUCCESS");
            JSONArray data = new JSONArray();
            for (com.py.trading.entity.PaperPositionEntity pos : paperPositions) {
                JSONObject p = new JSONObject();
                p.put("tradingsymbol", pos.getTradingSymbol());
                p.put("symboltoken", pos.getSymbolToken());
                p.put("exchange", pos.getExchange());
                p.put("producttype", pos.getProductType());
                p.put("netqty", pos.getQuantity());
                p.put("buyavgprice", pos.getAverageBuyPrice());
                p.put("sellavgprice", 0.0);
                p.put("realised", pos.getRealizedPnl());
                double ltp = pos.getLastSimulatedPrice() != null ? pos.getLastSimulatedPrice() : pos.getAverageBuyPrice();
                double unrealised = (ltp - pos.getAverageBuyPrice()) * (pos.getQuantity() != null ? pos.getQuantity() : 0);
                p.put("unrealised", unrealised);
                p.put("ltp", ltp);
                data.put(p);
            }
            response.put("data", data);
            return response;
        }

        String accessToken = pyTokenValidationService.getValidAccessToken(accId);
        if (accessToken == null) throw new RuntimeException(
                "Token unavailable for clientId: " + account.getClientId());

        JSONObject rawPositions = switch (account.getBrokerType()) {

            case ANGELONE -> {
                try {
                    SmartConnect smartConnect = new SmartConnect(account.getSecret().getApiKey());
                    smartConnect.setAccessToken(accessToken);
                    JSONObject pos = smartConnect.getPosition();
                    if (pos == null || (!pos.optBoolean("status", true)
                            && (pos.optString("errorcode", "").startsWith("AG800")
                            || pos.optString("message", "").toLowerCase().contains("token")
                            || pos.optString("message", "").toLowerCase().contains("unauthorized")))) {
                        String refreshed = pyTokenValidationService.refreshTokenInNewTransaction(account);
                        if (refreshed != null && !refreshed.isBlank()) {
                            SmartConnect retrySc = new SmartConnect(account.getSecret().getApiKey());
                            retrySc.setAccessToken(refreshed);
                            pos = retrySc.getPosition();
                        }
                    }
                    yield pos;
                } catch (Exception ex) {
                    String em = ex.getMessage() != null ? ex.getMessage().toLowerCase() : "";
                    if (em.contains("ag800") || em.contains("ab1010") || em.contains("token") || em.contains("unauthorized")) {
                        String refreshed = pyTokenValidationService.refreshTokenInNewTransaction(account);
                        if (refreshed != null && !refreshed.isBlank()) {
                            SmartConnect retrySc = new SmartConnect(account.getSecret().getApiKey());
                            retrySc.setAccessToken(refreshed);
                            yield retrySc.getPosition();
                        }
                    }
                    throw (ex instanceof RuntimeException re)
                            ? re
                            : new RuntimeException("Failed to fetch AngelOne positions: " + ex.getMessage(), ex);
                }
            }

            case PROFITMART, SHOONYA, FLATTRADE -> {
                try {
                    JSONArray result;
                    try {
                        result = profitmartClient.getPositions(
                                account.getBrokerType(),
                                account.getClientId(),
                                accessToken).get();
                    } catch (Exception norenEx) {
                        String em = norenEx.getMessage() != null ? norenEx.getMessage().toLowerCase() : "";
                        if (em.contains("session") || em.contains("invalid") || em.contains("token")) {
                            String refreshed = pyTokenValidationService.refreshTokenInNewTransaction(account);
                            if (refreshed != null && !refreshed.isBlank()) {
                                result = profitmartClient.getPositions(
                                        account.getBrokerType(),
                                        account.getClientId(),
                                        refreshed).get();
                            } else {
                                throw norenEx;
                            }
                        } else {
                            throw norenEx;
                        }
                    }
                    yield normalizeProfitmartPositions(result, account);
                } catch (Exception e) {
                    throw new RuntimeException("Failed to fetch " + account.getBrokerType() + " positions: " + e.getMessage(), e);
                }
            }

            case DHAN -> {
                try {
                    JSONObject result = dhanClient.getPositions(
                            getBaseUrl(account),
                            account.getClientId(),
                            accessToken).get();
                    yield result != null ? result : new JSONObject().put("status", true).put("data", new JSONArray());
                } catch (Exception e) {
                    throw new RuntimeException("Failed to fetch Dhan positions: " + e.getMessage(), e);
                }
            }

            case ZERODHA -> {
                try {
                    String apiKey = account.getSecret() != null ? account.getSecret().getApiKey() : "";
                    JSONObject result = zerodhaClient.getPositions(
                            getBaseUrl(account),
                            account.getClientId(),
                            apiKey,
                            accessToken).get();
                    yield result != null ? result : new JSONObject().put("status", true).put("data", new JSONArray());
                } catch (Exception e) {
                    throw new RuntimeException("Failed to fetch Zerodha positions: " + e.getMessage(), e);
                }
            }

            case UPSTOX -> {
                try {
                    JSONObject result = upstoxClient.getPositions(
                            getBaseUrl(account),
                            account.getClientId(),
                            accessToken).get();
                    yield result != null ? result : new JSONObject().put("status", true).put("data", new JSONArray());
                } catch (Exception e) {
                    throw new RuntimeException("Failed to fetch Upstox positions: " + e.getMessage(), e);
                }
            }

            case GOODWILL -> {
                try {
                    JSONObject result = goodwillClient.getPositions(
                            getBaseUrl(account),
                            account.getClientId(),
                            accessToken).get();
                    yield result != null ? result : new JSONObject().put("status", true).put("data", new JSONArray());
                } catch (Exception e) {
                    throw new RuntimeException("Failed to fetch Goodwill positions: " + e.getMessage(), e);
                }
            }

            default -> throw new IllegalArgumentException(
                    "Positions not supported for broker: " + account.getBrokerType());
        };
        if (rawPositions == null) {
            rawPositions = new JSONObject().put("status", true).put("data", new JSONArray());
        }
        JSONArray posArr = rawPositions.optJSONArray("data");
        if (posArr != null) {
            String cid = account.getClientId() != null ? account.getClientId() : "";
            String brokerLabel = account.getBrokerType() != null ? account.getBrokerType().name() : "BROKER";
            for (int i = 0; i < posArr.length(); i++) {
                JSONObject row = posArr.optJSONObject(i);
                if (row == null) continue;
                if (!row.has("clientId") || row.optString("clientId", "").isBlank()) row.put("clientId", cid);
                if (!row.has("accId")) row.put("accId", accId);
                if (!row.has("broker") || row.optString("broker", "").isBlank()) row.put("broker", brokerLabel);
            }
        }
        return rawPositions;
    }

    private JSONObject normalizeProfitmartPositions(JSONArray data, PyBrokerAccountEntity account) {
        JSONArray normalized = new JSONArray();
        if (data != null) {
            String brokerLabel = account != null && account.getBrokerType() != null
                    ? account.getBrokerType().name()
                    : "PROFITMART";
            String clientId = account != null && account.getClientId() != null ? account.getClientId() : "";
            for (int i = 0; i < data.length(); i++) {
                JSONObject o = data.optJSONObject(i);
                if (o == null) continue;
                String tsym = o.optString("tsym", "").trim();
                String exch = o.optString("exch", "NSE").trim();
                String tok = o.optString("token", "").trim();
                String rawPrd = o.optString("prd", "I").trim().toUpperCase();
                String prodType = switch (rawPrd) {
                    case "I" -> "INTRADAY";
                    case "C" -> "DELIVERY";
                    case "M" -> "CARRYFORWARD";
                    case "H" -> "COVER";
                    case "B" -> "BRACKET";
                    default -> rawPrd;
                };
                int dayBuy = o.optInt("daybuyqty", 0);
                int daySell = o.optInt("daysellqty", 0);
                int cfBuy = o.optInt("cfbuyqty", 0);
                int cfSell = o.optInt("cfsellqty", 0);
                int totalBuy = dayBuy + cfBuy;
                int totalSell = daySell + cfSell;
                int netQty = o.has("netqty") ? o.optInt("netqty", totalBuy - totalSell) : (totalBuy - totalSell);
                double buyAvg = o.optDouble("daybuyavgprc", 0.0);
                if (buyAvg <= 0.0) buyAvg = o.optDouble("netavgprc", 0.0);
                double sellAvg = o.optDouble("daysellavgprc", 0.0);
                double netAvg = o.optDouble("netavgprc", buyAvg > 0.0 ? buyAvg : sellAvg);
                double ltp = o.optDouble("lp", netAvg);
                double urmtom = o.optDouble("urmtom", 0.0);
                double rpnl = o.optDouble("rpnl", 0.0);
                double pnl = (urmtom != 0.0 || rpnl != 0.0) ? (urmtom + rpnl) : ((ltp - netAvg) * netQty);

                JSONObject p = new JSONObject();
                p.put("tradingsymbol", tsym);
                p.put("tsym", tsym);
                p.put("exchange", exch);
                p.put("symboltoken", tok);
                p.put("producttype", prodType);
                p.put("prd", rawPrd);
                p.put("netqty", netQty);
                p.put("buyqty", totalBuy);
                p.put("sellqty", totalSell);
                p.put("buyavgprice", round(buyAvg > 0.0 ? buyAvg : netAvg));
                p.put("sellavgprice", round(sellAvg));
                p.put("avgprice", round(netAvg));
                p.put("ltp", round(ltp));
                p.put("unrealised", round(urmtom));
                p.put("realised", round(rpnl));
                p.put("pnl", round(pnl));
                p.put("broker", brokerLabel);
                p.put("clientId", clientId);
                if (account != null) p.put("accId", account.getId());
                normalized.put(p);
            }
        }
        return new JSONObject()
                .put("status", true)
                .put("message", "SUCCESS")
                .put("data", normalized);
    }

    // ── HOLDINGS ──────────────────────────────────────────────────────────────
    @Override
    public JSONObject getHoldings(Long accId) {
        PyBrokerAccountEntity account = pyBrokerAccountRepository
                .findById(accId)
                .orElseThrow(() -> new RuntimeException("Account not found: " + accId));

        if (paperTradingService.isPaperTradingEnabled()) {
            JSONObject response = new JSONObject();
            response.put("status", true);
            response.put("message", "SUCCESS");
            response.put("data", new JSONArray());
            return response;
        }

        String accessToken = pyTokenValidationService.getValidAccessToken(accId);
        if (accessToken == null) throw new RuntimeException(
                "Token unavailable for clientId: " + account.getClientId());

        return switch (account.getBrokerType()) {
            case ANGELONE -> {
                SmartConnect smartConnect = new SmartConnect(account.getSecret().getApiKey());
                smartConnect.setAccessToken(accessToken);
                yield smartConnect.getHolding();
            }
            case DHAN -> {
                try {
                    JSONObject result = dhanClient.getHoldings(
                            getBaseUrl(account),
                            account.getClientId(),
                            accessToken).get();
                    yield result != null ? result : new JSONObject().put("status", true).put("data", new JSONArray());
                } catch (Exception e) {
                    throw new RuntimeException("Failed to fetch Dhan holdings: " + e.getMessage(), e);
                }
            }
            case PROFITMART, SHOONYA, FLATTRADE -> {
                try {
                    JSONArray result = profitmartClient.getHoldings(
                            account.getBrokerType(),
                            account.getClientId(),
                            accessToken).get();
                    JSONObject response = new JSONObject();
                    response.put("status", true);
                    response.put("message", "SUCCESS");
                    response.put("data", result != null ? result : new JSONArray());
                    yield response;
                } catch (Exception e) {
                    throw new RuntimeException("Failed to fetch " + account.getBrokerType() + " holdings: " + e.getMessage(), e);
                }
            }
            case ZERODHA -> {
                try {
                    String apiKey = account.getSecret() != null ? account.getSecret().getApiKey() : "";
                    JSONObject result = zerodhaClient.getHoldings(
                            getBaseUrl(account),
                            account.getClientId(),
                            apiKey,
                            accessToken).get();
                    yield result != null ? result : new JSONObject().put("status", true).put("data", new JSONArray());
                } catch (Exception e) {
                    throw new RuntimeException("Failed to fetch Zerodha holdings: " + e.getMessage(), e);
                }
            }
            case UPSTOX -> {
                try {
                    JSONObject result = upstoxClient.getHoldings(
                            getBaseUrl(account),
                            account.getClientId(),
                            accessToken).get();
                    yield result != null ? result : new JSONObject().put("status", true).put("data", new JSONArray());
                } catch (Exception e) {
                    throw new RuntimeException("Failed to fetch Upstox holdings: " + e.getMessage(), e);
                }
            }
            case GOODWILL -> {
                try {
                    JSONObject result = goodwillClient.getHoldings(
                            getBaseUrl(account),
                            account.getClientId(),
                            accessToken).get();
                    yield result != null ? result : new JSONObject().put("status", true).put("data", new JSONArray());
                } catch (Exception e) {
                    throw new RuntimeException("Failed to fetch Goodwill holdings: " + e.getMessage(), e);
                }
            }
            case MOTILAL -> {
                try {
                    if (account.getSecret() == null || account.getToken() == null) {
                        throw new RuntimeException("Motilal credentials/token missing for clientId: " + account.getClientId());
                    }
                    JSONObject result = motilalAccountService.getHoldings(
                            account.getSecret().getApiKey(),
                            account.getSecret().getApiSecret(),
                            account.getSecret().getVenderInfo(),
                            account.getToken().getRefreshToken(),
                            accessToken);
                    if (result == null) {
                        JSONObject empty = new JSONObject();
                        empty.put("status", true);
                        empty.put("message", "SUCCESS");
                        empty.put("data", new JSONArray());
                        yield empty;
                    }
                    if (!result.has("data")) {
                        JSONObject wrapped = new JSONObject();
                        wrapped.put("status", true);
                        wrapped.put("message", "SUCCESS");
                        wrapped.put("data", new JSONArray());
                        yield wrapped;
                    }
                    yield result;
                } catch (Exception e) {
                    log.warn("Motilal holdings fetch notice for clientId={}: {}", account.getClientId(), e.getMessage());
                    JSONObject fallback = new JSONObject();
                    fallback.put("status", true);
                    fallback.put("message", e.getMessage() != null ? e.getMessage() : "No holdings");
                    fallback.put("data", new JSONArray());
                    yield fallback;
                }
            }
            default -> {
                JSONObject res = new JSONObject();
                res.put("status", true);
                res.put("message", "SUCCESS");
                res.put("data", new JSONArray());
                yield res;
            }
        };
    }

    // ── MODIFY ORDER ─────────────────────────────────────────────────────────
    @Override
    public Order modifyIndividualOrder(ModifyOrderRequest request) {

        PyBrokerAccountEntity dematAccount = pyBrokerAccountRepository
                .findById(request.getAccId())
                .orElseThrow(() -> new RuntimeException(
                        "Demat account not found: " + request.getAccId()));

        if (subscriptionLifecycleService != null) {
            Long ownerUserId = dematAccount.getPyUser() != null ? dematAccount.getPyUser().getId() : null;
            subscriptionLifecycleService.assertTradingAllowedForUser(ownerUserId, dematAccount);
        }

        IndividualOrderAuditEntity audit = new IndividualOrderAuditEntity();
        audit.setDematAccountId(dematAccount.getId());
        audit.setClientId(dematAccount.getClientId());
        audit.setUserName(dematAccount.getUserName());
        audit.setTradingSymbol(request.getTradingSymbol());
        audit.setExchange(request.getExchange());
        audit.setQuantity(request.getQuantity());
        audit.setOrderType(request.getOrderType());
        audit.setProductType(request.getProductType());
        audit.setPrice(request.getPrice());
        audit.setTransactionType("MODIFY");
        audit.setVariety(request.getVariety() != null ? request.getVariety() : "NORMAL");
        audit.setSymbolToken(request.getSymbolToken());
        audit.setExecutedAt(LocalDateTime.now());
        audit.setBrokerType(dematAccount.getBrokerType());
        audit.setOrderId(request.getOrderId());

        // ── PAPER TRADING ENGINE / SIMULATED ORDER CHECK ──────────────────
        boolean isSimulatedOrder = (request.getOrderId() != null && request.getOrderId().startsWith("PAPER-SIM-"));
        if (paperTradingService.isPaperTradingEnabled() || isSimulatedOrder) {
            String targetOrderId = request.getOrderId();
            if (targetOrderId == null || targetOrderId.trim().isEmpty()) {
                audit.setStatus("FAILED");
                audit.setRemarks("Order ID is required to modify an order");
                individualOrderAuditRepository.save(audit);
                throw new IllegalArgumentException("Order ID is required to modify an order");
            }

            Optional<IndividualOrderAuditEntity> origOpt = individualOrderAuditRepository
                    .findFirstByOrderIdOrderByExecutedAtDesc(targetOrderId);
            if (origOpt.isEmpty()) {
                audit.setStatus("FAILED");
                audit.setRemarks("Simulated order not found: " + targetOrderId);
                individualOrderAuditRepository.save(audit);
                throw new IllegalArgumentException("Simulated order not found: " + targetOrderId);
            }

            IndividualOrderAuditEntity origOrder = origOpt.get();
            if (!dematAccount.getId().equals(origOrder.getDematAccountId())) {
                audit.setStatus("FAILED");
                audit.setRemarks("Order does not belong to demat account: " + dematAccount.getId());
                individualOrderAuditRepository.save(audit);
                throw new SecurityException("Order " + targetOrderId + " does not belong to demat account " + dematAccount.getId());
            }

            String status = origOrder.getStatus() != null ? origOrder.getStatus().toUpperCase() : "";
            if ("SUCCESS".equals(status) || "COMPLETE".equals(status)) {
                audit.setStatus("FAILED");
                audit.setRemarks("Cannot modify simulated order: order is already executed / filled");
                individualOrderAuditRepository.save(audit);
                throw new IllegalStateException("Cannot modify order " + targetOrderId + ": simulated order is already executed / filled");
            }
            if ("CANCELLED".equals(status)) {
                audit.setStatus("FAILED");
                audit.setRemarks("Cannot modify simulated order: order is already cancelled");
                individualOrderAuditRepository.save(audit);
                throw new IllegalStateException("Cannot modify order " + targetOrderId + ": simulated order is already cancelled");
            }
            if ("FAILED".equals(status) || "REJECTED".equals(status)) {
                audit.setStatus("FAILED");
                audit.setRemarks("Cannot modify simulated order: order is in terminal state (" + status + ")");
                individualOrderAuditRepository.save(audit);
                throw new IllegalStateException("Cannot modify order " + targetOrderId + ": simulated order is in terminal state (" + status + ")");
            }

            if ("OPEN".equals(status) || "PENDING".equals(status)) {
                if (request.getPrice() != null && request.getPrice() > 0) {
                    origOrder.setPrice(request.getPrice());
                }
                if (request.getQuantity() != null && request.getQuantity() > 0) {
                    origOrder.setQuantity(request.getQuantity());
                }
                origOrder.setRemarks("SIMULATED MODIFY - Updated at " + LocalDateTime.now());
                individualOrderAuditRepository.save(origOrder);

                audit.setStatus("SUCCESS");
                audit.setRemarks("SIMULATED ORDER MODIFIED");
                individualOrderAuditRepository.save(audit);

                Order o = new Order();
                o.orderId = targetOrderId;
                return o;
            }

            audit.setStatus("FAILED");
            audit.setRemarks("Cannot modify simulated order with status: " + status);
            individualOrderAuditRepository.save(audit);
            throw new IllegalStateException("Cannot modify order " + targetOrderId + " with status: " + status);
        }

        // ── LIVE TRADING SAFEGUARD ───────────────────────────────────────
        paperTradingService.validateLiveOrderAllowed();

        try {
            PyBrokerSecret secret = dematAccount.getSecret();
            if (secret == null) {
                audit.setStatus("FAILED");
                audit.setRemarks("No API credentials found");
                individualOrderAuditRepository.save(audit);
                throw new RuntimeException("No API credentials found for: " + dematAccount.getClientId());
            }

            String accessToken = pyTokenValidationService.getValidAccessToken(dematAccount.getId());
            if (accessToken == null) {
                audit.setStatus("FAILED");
                audit.setRemarks("Token unavailable — account deactivated");
                individualOrderAuditRepository.save(audit);
                throw new RuntimeException("Token unavailable for clientId: " + dematAccount.getClientId());
            }

            return switch (dematAccount.getBrokerType()) {

                case ANGELONE -> {
                    AngelOneModifyOrderRequest modifyRequest = new AngelOneModifyOrderRequest();
                    modifyRequest.setApiKey(secret.getApiKey());
                    modifyRequest.setAccessToken(accessToken);
                    modifyRequest.setOrderId(request.getOrderId());
                    modifyRequest.setExchange(request.getExchange());
                    modifyRequest.setTradingSymbol(request.getTradingSymbol());
                    modifyRequest.setSymbolToken(request.getSymbolToken());
                    modifyRequest.setOrderType(request.getOrderType());
                    modifyRequest.setProductType(request.getProductType());
                    modifyRequest.setQuantity(request.getQuantity());
                    modifyRequest.setPrice(request.getPrice());
                    modifyRequest.setDuration(request.getDuration() != null ? request.getDuration() : "DAY");
                    modifyRequest.setTriggerPrice(request.getTriggerPrice());
                    modifyRequest.setVariety(request.getVariety() != null ? request.getVariety() : "NORMAL");

                    log.info("Modifying AngelOne order | clientId={} orderId={} symbol={}",
                            dematAccount.getClientId(), request.getOrderId(), request.getTradingSymbol());

                    JSONObject response = angelOneClient.modifyOrder(getBaseUrl(dematAccount), dematAccount.getClientId(), modifyRequest).get();
                    String orderId = response.optString("orderId");
                    if (orderId == null || orderId.isEmpty()) {
                        audit.setStatus("FAILED");
                        audit.setRemarks("Null response from broker on modify");
                        individualOrderAuditRepository.save(audit);
                        throw new RuntimeException("Modify order failed — null response from broker");
                    }
                    audit.setStatus("SUCCESS");
                    audit.setOrderId(orderId);
                    audit.setRemarks("MODIFIED");
                    individualOrderAuditRepository.save(audit);
                    log.info("AngelOne modify order SUCCESS | clientId={} orderId={}", dematAccount.getClientId(), orderId);
                    Order o1 = new Order();
                    o1.orderId = orderId;
                    yield o1;
                }

                case MOTILAL -> {
                    log.info("Modifying Motilal order | clientId={} orderId={}", dematAccount.getClientId(), request.getOrderId());
                    PyBrokerToken tokenEntity = dematAccount.getToken();
                    if (tokenEntity == null) {
                        audit.setStatus("FAILED");
                        audit.setRemarks("No Motilal token found");
                        individualOrderAuditRepository.save(audit);
                        throw new RuntimeException("No Motilal token for: " + dematAccount.getClientId());
                    }
                    String authToken = tokenEntity.getRefreshToken();
                    JSONObject ordersResponse = motilalClient.getOrderHistory(
                            getBaseUrl(dematAccount),
                            dematAccount.getClientId(),
                            secret.getApiKey(), secret.getApiSecret(),
                            secret.getVenderInfo(), authToken, accessToken).get();
                    JSONArray orderData = ordersResponse.optJSONArray("data");
                    if (orderData == null) {
                        audit.setStatus("FAILED");
                        audit.setRemarks("Empty order book from Motilal");
                        individualOrderAuditRepository.save(audit);
                        throw new RuntimeException("Empty order book from Motilal for: " + dematAccount.getClientId());
                    }
                    String lastModifiedTime = null;
                    int qtyTradedToday = 0;
                    for (int i = 0; i < orderData.length(); i++) {
                        JSONObject o = orderData.getJSONObject(i);
                        if (request.getOrderId().equals(o.optString("uniqueorderid"))) {
                            lastModifiedTime = o.optString("lastmodifiedtime", "0");
                            qtyTradedToday   = o.optInt("qtytradedtoday", 0);
                            break;
                        }
                    }
                    if (lastModifiedTime == null) {
                        audit.setStatus("FAILED");
                        audit.setRemarks("Order not found in Motilal order book: " + request.getOrderId());
                        individualOrderAuditRepository.save(audit);
                        throw new RuntimeException("Order not found in Motilal order book: " + request.getOrderId());
                    }
                    String resolvedOrderType = request.getOrderType();
                    double resolvedPrice     = request.getPrice();
                    if ("MARKET".equalsIgnoreCase(resolvedOrderType)) {
                        JSONObject ltpData = motilalClient.getLtp(
                                getBaseUrl(dematAccount),
                                dematAccount.getClientId(),
                                secret.getApiKey(), secret.getApiSecret(),
                                secret.getVenderInfo(), authToken, accessToken,
                                request.getExchange(), Long.parseLong(request.getSymbolToken()));
                        double ltp = ltpData.optDouble("ltp", 0.0) / 100.0;
                        if (ltp <= 0) {
                            audit.setStatus("FAILED");
                            audit.setRemarks("Could not fetch LTP for MARKET→LIMIT conversion");
                            individualOrderAuditRepository.save(audit);
                            throw new RuntimeException("Could not fetch live LTP for: " + request.getTradingSymbol());
                        }
                        resolvedOrderType = "LIMIT";
                        resolvedPrice     = ltp;
                        log.info("Motilal MODIFY MARKET→LIMIT | symbol={} ltp=₹{}", request.getTradingSymbol(), ltp);
                    }
                    MotilalModifyOrderRequest modifyRequest = new MotilalModifyOrderRequest();
                    modifyRequest.setApiKey(secret.getApiKey());
                    modifyRequest.setApiSecret(secret.getApiSecret());
                    modifyRequest.setVendorInfo(secret.getVenderInfo());
                    modifyRequest.setAuthToken(authToken);
                    modifyRequest.setAccessToken(accessToken);
                    modifyRequest.setUniqueOrderId(request.getOrderId());
                    modifyRequest.setNewOrderType(resolvedOrderType);
                    modifyRequest.setNewOrderDuration(request.getDuration() != null ? request.getDuration() : "DAY");
                    modifyRequest.setNewPrice(resolvedPrice);
                    modifyRequest.setNewTriggerPrice(request.getTriggerPrice());
                    modifyRequest.setNewQuantityInLot(request.getQuantity());
                    modifyRequest.setLastModifiedTime(lastModifiedTime);
                    modifyRequest.setQtyTradedToday(qtyTradedToday);
                    JSONObject response = motilalClient.modifyOrder(getBaseUrl(dematAccount), dematAccount.getClientId(), modifyRequest).get();
                    String uniqueOrderId = response.optString("uniqueorderid", request.getOrderId());
                    audit.setStatus("SUCCESS");
                    audit.setOrderId(uniqueOrderId);
                    audit.setRemarks("MODIFIED");
                    individualOrderAuditRepository.save(audit);
                    log.info("Motilal modify order SUCCESS | clientId={} orderId={}", dematAccount.getClientId(), uniqueOrderId);
                    Order o2 = new Order();
                    o2.orderId = uniqueOrderId;
                    yield o2;
                }

                case DHAN -> {
                    log.info("Modifying Dhan order | clientId={} orderId={}", dematAccount.getClientId(), request.getOrderId());
                    DhanModifyOrderRequest modifyRequest = new DhanModifyOrderRequest();
                    modifyRequest.setClientId(dematAccount.getClientId());
                    modifyRequest.setAccessToken(accessToken);
                    modifyRequest.setDhanClientId(dematAccount.getClientId());
                    modifyRequest.setOrderId(request.getOrderId());
                    modifyRequest.setOrderType(toDhanOrderType(request.getOrderType()));
                    modifyRequest.setQuantity(request.getQuantity());
                    modifyRequest.setValidity("DAY");
                    modifyRequest.setDisclosedQuantity(0);
                    modifyRequest.setPrice(request.getPrice());
                    modifyRequest.setTriggerPrice(request.getTriggerPrice() != null ? request.getTriggerPrice() : 0.0);
                    JSONObject response = dhanClient.modifyOrder(getBaseUrl(dematAccount), modifyRequest).get();
                    String orderId = response.optString("orderId", request.getOrderId());
                    if (orderId == null || orderId.isEmpty()) {
                        audit.setStatus("FAILED");
                        audit.setRemarks("Null response from Dhan on modify");
                        individualOrderAuditRepository.save(audit);
                        throw new RuntimeException("Modify order failed — null response from Dhan");
                    }
                    audit.setStatus("SUCCESS");
                    audit.setOrderId(orderId);
                    audit.setRemarks("MODIFIED");
                    individualOrderAuditRepository.save(audit);
                    log.info("Dhan modify order SUCCESS | clientId={} orderId={}", dematAccount.getClientId(), orderId);
                    Order o3 = new Order();
                    o3.orderId = orderId;
                    yield o3;
                }

                case PROFITMART, SHOONYA, FLATTRADE -> {
                    log.info("Modifying {} order | clientId={} orderNo={}", dematAccount.getBrokerType(), dematAccount.getClientId(), request.getOrderId());
                    JSONObject response = profitmartClient.modifyOrder(
                            dematAccount.getBrokerType(),
                            dematAccount.getClientId(),
                            accessToken,
                            request.getOrderId(),
                            request.getExchange(),
                            request.getTradingSymbol(),
                            request.getQuantity(),
                            request.getOrderType(),
                            request.getPrice(),
                            request.getTriggerPrice(),
                            request.getDuration() != null ? request.getDuration() : "DAY",
                            "No").get();
                    String orderNo = response.optString("result", request.getOrderId());
                    audit.setStatus("SUCCESS");
                    audit.setOrderId(orderNo);
                    audit.setRemarks("MODIFIED");
                    individualOrderAuditRepository.save(audit);
                    log.info("Profitmart modify order SUCCESS | clientId={} orderNo={}", dematAccount.getClientId(), orderNo);
                    Order o4 = new Order();
                    o4.orderId = orderNo;
                    yield o4;
                }

                case UPSTOX -> {
                    Map<String, Object> payload = new HashMap<>();
                    payload.put("clientId", dematAccount.getClientId());
                    payload.put("accessToken", accessToken);
                    payload.put("orderId", request.getOrderId());
                    payload.put("quantity", request.getQuantity());
                    payload.put("price", request.getPrice());
                    payload.put("orderType", request.getOrderType());
                    payload.put("triggerPrice", request.getTriggerPrice());
                    payload.put("validity", request.getDuration() != null ? request.getDuration() : "DAY");
                    JSONObject response = upstoxClient.modifyOrder(getBaseUrl(dematAccount), payload).get();
                    String orderId = response.optString("orderId", request.getOrderId());
                    audit.setStatus("SUCCESS");
                    audit.setOrderId(orderId);
                    audit.setRemarks("MODIFIED");
                    individualOrderAuditRepository.save(audit);
                    Order o = new Order();
                    o.orderId = orderId;
                    yield o;
                }

                case ZERODHA -> {
                    Map<String, Object> payload = new HashMap<>();
                    payload.put("clientId", dematAccount.getClientId());
                    payload.put("apiKey", secret.getApiKey());
                    payload.put("accessToken", accessToken);
                    payload.put("orderId", request.getOrderId());
                    payload.put("quantity", request.getQuantity());
                    payload.put("price", request.getPrice());
                    payload.put("orderType", request.getOrderType());
                    payload.put("triggerPrice", request.getTriggerPrice());
                    payload.put("validity", request.getDuration() != null ? request.getDuration() : "DAY");
                    JSONObject response = zerodhaClient.modifyOrder(getBaseUrl(dematAccount), payload).get();
                    String orderId = response.optString("orderId", request.getOrderId());
                    audit.setStatus("SUCCESS");
                    audit.setOrderId(orderId);
                    audit.setRemarks("MODIFIED");
                    individualOrderAuditRepository.save(audit);
                    Order o = new Order();
                    o.orderId = orderId;
                    yield o;
                }

                case GOODWILL -> {
                    Map<String, Object> payload = new HashMap<>();
                    payload.put("clientId", dematAccount.getClientId());
                    payload.put("accessToken", accessToken);
                    payload.put("appOrderId", request.getOrderId());
                    payload.put("orderQuantity", request.getQuantity());
                    payload.put("limitPrice", request.getPrice());
                    payload.put("orderType", request.getOrderType());
                    payload.put("stopPrice", request.getTriggerPrice());
                    JSONObject response = goodwillClient.modifyOrder(getBaseUrl(dematAccount), payload).get();
                    String orderId = response.optString("orderId", request.getOrderId());
                    audit.setStatus("SUCCESS");
                    audit.setOrderId(orderId);
                    audit.setRemarks("MODIFIED");
                    individualOrderAuditRepository.save(audit);
                    Order o = new Order();
                    o.orderId = orderId;
                    yield o;
                }
            default -> {
                    audit.setStatus("FAILED");
                    audit.setRemarks("Broker not supported: " + dematAccount.getBrokerType());
                    individualOrderAuditRepository.save(audit);
                    throw new RuntimeException("Modify order not yet implemented for broker: "
                            + dematAccount.getBrokerType());
                }
            };

        } catch (RuntimeException e) {
            throw e;
        } catch (Exception e) {
            audit.setStatus("FAILED");
            audit.setRemarks(e.getMessage());
            individualOrderAuditRepository.save(audit);
            log.error("Modify order failed | clientId={} orderId={} error={}",
                    dematAccount.getClientId(), request.getOrderId(), e.getMessage());
            throw new RuntimeException("Modify order failed: " + e.getMessage());
        }
    }

    // ── CANCEL ORDER ─────────────────────────────────────────────────────────
    @Override
    public Order cancelIndividualOrder(CancelOrderRequest request) {

        PyBrokerAccountEntity dematAccount = pyBrokerAccountRepository
                .findById(request.getAccId())
                .orElseThrow(() -> new RuntimeException(
                        "Demat account not found: " + request.getAccId()));

        if (subscriptionLifecycleService != null) {
            Long ownerUserId = dematAccount.getPyUser() != null ? dematAccount.getPyUser().getId() : null;
            subscriptionLifecycleService.assertTradingAllowedForUser(ownerUserId, dematAccount);
        }

        IndividualOrderAuditEntity audit = new IndividualOrderAuditEntity();
        audit.setDematAccountId(dematAccount.getId());
        audit.setClientId(dematAccount.getClientId());
        audit.setUserName(dematAccount.getUserName());
        audit.setTransactionType("CANCEL");
        audit.setVariety(request.getVariety() != null ? request.getVariety() : "NORMAL");
        audit.setExecutedAt(LocalDateTime.now());
        audit.setBrokerType(dematAccount.getBrokerType());
        audit.setOrderId(request.getOrderId());

        // ── PAPER TRADING ENGINE / SIMULATED ORDER CHECK ──────────────────
        boolean isSimulatedOrder = (request.getOrderId() != null && request.getOrderId().startsWith("PAPER-SIM-"));
        if (paperTradingService.isPaperTradingEnabled() || isSimulatedOrder) {
            String targetOrderId = request.getOrderId();
            if (targetOrderId == null || targetOrderId.trim().isEmpty()) {
                audit.setStatus("FAILED");
                audit.setRemarks("Order ID is required to cancel an order");
                individualOrderAuditRepository.save(audit);
                throw new IllegalArgumentException("Order ID is required to cancel an order");
            }

            Optional<IndividualOrderAuditEntity> origOpt = individualOrderAuditRepository
                    .findFirstByOrderIdOrderByExecutedAtDesc(targetOrderId);
            if (origOpt.isEmpty()) {
                audit.setStatus("FAILED");
                audit.setRemarks("Simulated order not found: " + targetOrderId);
                individualOrderAuditRepository.save(audit);
                throw new IllegalArgumentException("Simulated order not found: " + targetOrderId);
            }

            IndividualOrderAuditEntity origOrder = origOpt.get();
            if (!dematAccount.getId().equals(origOrder.getDematAccountId())) {
                audit.setStatus("FAILED");
                audit.setRemarks("Order does not belong to demat account: " + dematAccount.getId());
                individualOrderAuditRepository.save(audit);
                throw new SecurityException("Order " + targetOrderId + " does not belong to demat account " + dematAccount.getId());
            }

            String status = origOrder.getStatus() != null ? origOrder.getStatus().toUpperCase() : "";
            if ("SUCCESS".equals(status) || "COMPLETE".equals(status)) {
                audit.setStatus("FAILED");
                audit.setRemarks("Cannot cancel simulated order: order is already executed / filled");
                individualOrderAuditRepository.save(audit);
                throw new IllegalStateException("Cannot cancel order " + targetOrderId + ": simulated order is already executed / filled");
            }
            if ("CANCELLED".equals(status)) {
                audit.setStatus("FAILED");
                audit.setRemarks("Cannot cancel simulated order: order is already cancelled");
                individualOrderAuditRepository.save(audit);
                throw new IllegalStateException("Cannot cancel order " + targetOrderId + ": simulated order is already cancelled");
            }
            if ("FAILED".equals(status) || "REJECTED".equals(status)) {
                audit.setStatus("FAILED");
                audit.setRemarks("Cannot cancel simulated order: order is in terminal state (" + status + ")");
                individualOrderAuditRepository.save(audit);
                throw new IllegalStateException("Cannot cancel order " + targetOrderId + ": simulated order is in terminal state (" + status + ")");
            }

            if ("OPEN".equals(status) || "PENDING".equals(status)) {
                origOrder.setStatus("CANCELLED");
                origOrder.setRemarks("SIMULATED CANCEL - Cancelled by user at " + LocalDateTime.now());
                individualOrderAuditRepository.save(origOrder);

                audit.setStatus("SUCCESS");
                audit.setRemarks("SIMULATED ORDER CANCELLED");
                individualOrderAuditRepository.save(audit);

                Order o = new Order();
                o.orderId = targetOrderId;
                return o;
            }

            audit.setStatus("FAILED");
            audit.setRemarks("Cannot cancel simulated order with status: " + status);
            individualOrderAuditRepository.save(audit);
            throw new IllegalStateException("Cannot cancel order " + targetOrderId + " with status: " + status);
        }

        // ── LIVE TRADING SAFEGUARD ───────────────────────────────────────
        paperTradingService.validateLiveOrderAllowed();

        try {
            PyBrokerSecret secret = dematAccount.getSecret();
            if (secret == null) {
                audit.setStatus("FAILED");
                audit.setRemarks("No API credentials found");
                individualOrderAuditRepository.save(audit);
                throw new RuntimeException("No API credentials found for: " + dematAccount.getClientId());
            }

            String accessToken = pyTokenValidationService.getValidAccessToken(dematAccount.getId());
            if (accessToken == null) {
                audit.setStatus("FAILED");
                audit.setRemarks("Token unavailable — account deactivated");
                individualOrderAuditRepository.save(audit);
                throw new RuntimeException("Token unavailable for clientId: " + dematAccount.getClientId());
            }

            return switch (dematAccount.getBrokerType()) {

                case ANGELONE -> {
                    String variety = request.getVariety() != null ? request.getVariety() : "NORMAL";
                    log.info("Cancelling AngelOne order | clientId={} orderId={}", dematAccount.getClientId(), request.getOrderId());
                    AngelOneCancelOrderRequest cancelRequest = new AngelOneCancelOrderRequest();
                    cancelRequest.setApiKey(secret.getApiKey());
                    cancelRequest.setAccessToken(accessToken);
                    cancelRequest.setOrderId(request.getOrderId());
                    cancelRequest.setVariety(variety);
                    JSONObject response = angelOneClient.cancelOrder(getBaseUrl(dematAccount), dematAccount.getClientId(), cancelRequest).get();
                    String orderId = response.optString("orderId");
                    if (orderId == null || orderId.isEmpty()) {
                        audit.setStatus("FAILED");
                        audit.setRemarks("Null response from broker on cancel");
                        individualOrderAuditRepository.save(audit);
                        throw new RuntimeException("Cancel order failed — null response from broker");
                    }
                    audit.setStatus("SUCCESS");
                    audit.setOrderId(orderId);
                    audit.setRemarks("CANCELLED");
                    individualOrderAuditRepository.save(audit);
                    log.info("AngelOne cancel order SUCCESS | clientId={} orderId={}", dematAccount.getClientId(), orderId);
                    Order o1 = new Order();
                    o1.orderId = orderId;
                    yield o1;
                }

                case MOTILAL -> {
                    log.info("Cancelling Motilal order | clientId={} orderId={}", dematAccount.getClientId(), request.getOrderId());
                    PyBrokerToken tokenEntity = dematAccount.getToken();
                    if (tokenEntity == null) {
                        audit.setStatus("FAILED");
                        audit.setRemarks("No Motilal token found");
                        individualOrderAuditRepository.save(audit);
                        throw new RuntimeException("No Motilal token for: " + dematAccount.getClientId());
                    }
                    MotilalCancelOrderRequest cancelRequest = new MotilalCancelOrderRequest();
                    cancelRequest.setApiKey(secret.getApiKey());
                    cancelRequest.setApiSecret(secret.getApiSecret());
                    cancelRequest.setVendorInfo(secret.getVenderInfo());
                    cancelRequest.setAuthToken(tokenEntity.getRefreshToken());
                    cancelRequest.setAccessToken(accessToken);
                    cancelRequest.setUniqueOrderId(request.getOrderId());
                    JSONObject response = motilalClient.cancelOrder(getBaseUrl(dematAccount), dematAccount.getClientId(), cancelRequest).get();
                    String uniqueOrderId = response.optString("uniqueorderid", request.getOrderId());
                    audit.setStatus("SUCCESS");
                    audit.setOrderId(uniqueOrderId);
                    audit.setRemarks("CANCELLED");
                    individualOrderAuditRepository.save(audit);
                    log.info("Motilal cancel order SUCCESS | clientId={} orderId={}", dematAccount.getClientId(), uniqueOrderId);
                    Order o2 = new Order();
                    o2.orderId = uniqueOrderId;
                    yield o2;
                }

                case DHAN -> {
                    log.info("Cancelling Dhan order | clientId={} orderId={}", dematAccount.getClientId(), request.getOrderId());
                    DhanCancelOrderRequest cancelRequest = new DhanCancelOrderRequest();
                    cancelRequest.setClientId(dematAccount.getClientId());
                    cancelRequest.setAccessToken(accessToken);
                    cancelRequest.setOrderId(request.getOrderId());
                    JSONObject response = dhanClient.cancelOrder(getBaseUrl(dematAccount), cancelRequest).get();
                    String orderId    = response.optString("orderId",     request.getOrderId());
                    String orderStatus = response.optString("orderStatus", "");
                    if ("FAILED".equals(orderStatus)) {
                        audit.setStatus("FAILED");
                        audit.setRemarks("Dhan cancel failed: " + response.optString("errorBody", ""));
                        individualOrderAuditRepository.save(audit);
                        throw new RuntimeException("Cancel order failed for Dhan orderId: " + request.getOrderId());
                    }
                    audit.setStatus("SUCCESS");
                    audit.setOrderId(orderId);
                    audit.setRemarks("CANCELLED");
                    individualOrderAuditRepository.save(audit);
                    log.info("Dhan cancel order SUCCESS | clientId={} orderId={}", dematAccount.getClientId(), orderId);
                    Order o3 = new Order();
                    o3.orderId = orderId;
                    yield o3;
                }

                case PROFITMART, SHOONYA, FLATTRADE -> {
                    log.info("Cancelling {} order | clientId={} orderNo={}", dematAccount.getBrokerType(), dematAccount.getClientId(), request.getOrderId());
                    JSONObject response = profitmartClient.cancelOrder(
                            dematAccount.getBrokerType(),
                            dematAccount.getClientId(),
                            accessToken,
                            request.getOrderId()).get();
                    String orderNo = response.optString("result", request.getOrderId());
                    audit.setStatus("SUCCESS");
                    audit.setOrderId(orderNo);
                    audit.setRemarks("CANCELLED");
                    individualOrderAuditRepository.save(audit);
                    log.info("Profitmart cancel order SUCCESS | clientId={} orderNo={}", dematAccount.getClientId(), orderNo);
                    Order o4 = new Order();
                    o4.orderId = orderNo;
                    yield o4;
                }

                case UPSTOX -> {
                    Map<String, Object> payload = new HashMap<>();
                    payload.put("clientId", dematAccount.getClientId());
                    payload.put("accessToken", accessToken);
                    payload.put("orderId", request.getOrderId());
                    JSONObject response = upstoxClient.cancelOrder(getBaseUrl(dematAccount), payload).get();
                    String orderId = response.optString("orderId", request.getOrderId());
                    audit.setStatus("SUCCESS");
                    audit.setOrderId(orderId);
                    audit.setRemarks("CANCELLED");
                    individualOrderAuditRepository.save(audit);
                    Order o = new Order();
                    o.orderId = orderId;
                    yield o;
                }

                case ZERODHA -> {
                    Map<String, Object> payload = new HashMap<>();
                    payload.put("clientId", dematAccount.getClientId());
                    payload.put("apiKey", secret.getApiKey());
                    payload.put("accessToken", accessToken);
                    payload.put("orderId", request.getOrderId());
                    JSONObject response = zerodhaClient.cancelOrder(getBaseUrl(dematAccount), payload).get();
                    String orderId = response.optString("orderId", request.getOrderId());
                    audit.setStatus("SUCCESS");
                    audit.setOrderId(orderId);
                    audit.setRemarks("CANCELLED");
                    individualOrderAuditRepository.save(audit);
                    Order o = new Order();
                    o.orderId = orderId;
                    yield o;
                }

                case GOODWILL -> {
                    Map<String, Object> payload = new HashMap<>();
                    payload.put("clientId", dematAccount.getClientId());
                    payload.put("accessToken", accessToken);
                    payload.put("appOrderId", request.getOrderId());
                    JSONObject response = goodwillClient.cancelOrder(getBaseUrl(dematAccount), payload).get();
                    String orderId = response.optString("orderId", request.getOrderId());
                    audit.setStatus("SUCCESS");
                    audit.setOrderId(orderId);
                    audit.setRemarks("CANCELLED");
                    individualOrderAuditRepository.save(audit);
                    Order o = new Order();
                    o.orderId = orderId;
                    yield o;
                }

                default -> throw new RuntimeException(
                        "Cancel order not yet implemented for broker: " + dematAccount.getBrokerType());
            };

        } catch (RuntimeException e) {
            throw e;
        } catch (Exception e) {
            audit.setStatus("FAILED");
            audit.setRemarks(e.getMessage());
            individualOrderAuditRepository.save(audit);
            log.error("Cancel order failed | clientId={} orderId={} error={}",
                    dematAccount.getClientId(), request.getOrderId(), e.getMessage());
            throw new RuntimeException("Cancel order failed: " + e.getMessage());
        }
    }

    // ── VALIDATE IP ───────────────────────────────────────────────────────────
    @Override
    public ApiResponse<?> validateIpConfig(String ipAddress, BrokerType brokerType) {
        return pyBrokerIpConfigService.validateIpForAccount(ipAddress, brokerType);
    }

    // ── EXCHANGE CONVERTERS ───────────────────────────────────────────────────
    private String toDhanExchange(String exchange) {
        return switch (exchange.toUpperCase()) {
            case "NSE" -> "NSE_EQ";
            case "BSE" -> "BSE_EQ";
            case "NFO" -> "NSE_FNO";
            case "BFO" -> "BSE_FNO";
            case "CDS" -> "NSE_CURRENCY";
            case "MCX" -> "MCX_COMM";
            default    -> exchange;
        };
    }

    private String toDhanProductType(String productType) {
        return switch (productType.toUpperCase()) {
            case "DELIVERY", "CNC"      -> "CNC";
            case "INTRADAY", "MIS"      -> "INTRADAY";
            case "MARGIN"               -> "MARGIN";
            case "CARRYFORWARD", "MTF"  -> "MTF";
            default                     -> "INTRADAY";
        };
    }

    private String toDhanOrderType(String orderType) {
        return switch (orderType.toUpperCase()) {
            case "MARKET"                    -> "MARKET";
            case "LIMIT"                     -> "LIMIT";
            case "STOPLOSS_LIMIT", "SL"      -> "STOP_LOSS";
            case "STOPLOSS_MARKET", "SL-M"   -> "STOP_LOSS_MARKET";
            default                          -> "MARKET";
        };
    }

    // ── LTP ───────────────────────────────────────────────────────────────────
    @Override
    public JSONObject getLTP(Long pyUserId, String exchange,
            String tradingSymbol, String symbolToken) {

        List<PyBrokerAccountEntity> accounts = pyBrokerAccountRepository
                .findByPyUserIdAndActiveTrue(pyUserId);
        if (accounts.isEmpty()) throw new RuntimeException(
                "No active broker accounts found for pyUserId: " + pyUserId);

        List<BrokerType> priority = List.of(
                BrokerType.ANGELONE,
                BrokerType.MOTILAL,
                BrokerType.DHAN,
                BrokerType.PROFITMART,
                BrokerType.UPSTOX);

        for (BrokerType brokerType : priority) {
            Optional<PyBrokerAccountEntity> accountOpt = accounts.stream()
                    .filter(a -> a.getBrokerType().equals(brokerType))
                    .findFirst();
            if (accountOpt.isEmpty()) continue;

            PyBrokerAccountEntity account = accountOpt.get();
            String accessToken = pyTokenValidationService.getValidAccessToken(account.getId());
            if (accessToken == null) {
                log.warn("Token invalid for broker={} clientId={} — trying next", brokerType, account.getClientId());
                continue;
            }
            try {
                return fetchLTP(account, accessToken, exchange, tradingSymbol, symbolToken);
            } catch (Exception e) {
                log.warn("LTP failed for broker={} clientId={}: {} — trying next",
                        brokerType, account.getClientId(), e.getMessage());
            }
        }

        log.warn("All brokers failed for LTP | pyUserId={} symbol={} — falling back to Groww", pyUserId, tradingSymbol);
        return growwPriceService.getLTP(tradingSymbol);
    }

    private JSONObject fetchLTP(PyBrokerAccountEntity account, String accessToken,
            String exchange, String tradingSymbol, String symbolToken) throws Exception {

        return switch (account.getBrokerType()) {

            case ANGELONE -> {
                JSONObject result = angelOneClient.getLTP(
                        getBaseUrl(account),
                        account.getClientId(),
                        account.getSecret().getApiKey(),
                        accessToken, exchange, tradingSymbol, symbolToken).get();
                JSONObject data = new JSONObject();
                data.put("exchange",      result.optString("exchange", exchange));
                data.put("tradingsymbol", result.optString("tradingsymbol", tradingSymbol));
                data.put("ltp",           result.optDouble("ltp", 0));
                data.put("brokerUsed",    "ANGELONE");
                yield data;
            }

            case MOTILAL -> {
                JSONObject result = motilalClient.getLtp(
                        getBaseUrl(account),
                        account.getClientId(),
                        account.getSecret().getApiKey(),
                        account.getSecret().getApiSecret(),
                        account.getSecret().getVenderInfo(),
                        account.getToken().getRefreshToken(),
                        accessToken, exchange, Long.parseLong(symbolToken));
                JSONObject data = new JSONObject();
                data.put("exchange",      exchange);
                data.put("tradingsymbol", tradingSymbol);
                data.put("ltp",           result.optDouble("ltp", 0) / 100.0);
                data.put("brokerUsed",    "MOTILAL");
                yield data;
            }

            case PROFITMART, SHOONYA, FLATTRADE -> {
                JSONObject result = profitmartClient.getQuotes(
                        account.getBrokerType(),
                        account.getClientId(),
                        accessToken, exchange, symbolToken).get();
                JSONObject data = new JSONObject();
                data.put("exchange",      exchange);
                data.put("tradingsymbol", tradingSymbol);
                data.put("ltp",           result.optDouble("lp", 0));
                data.put("brokerUsed",    account.getBrokerType().name());
                yield data;
            }

            default -> growwPriceService.getLTP(tradingSymbol);
        };
    }

    // ── RMS DTO MAPPER ────────────────────────────────────────────────────────
    public BrokerRmsDto mapToRmsDto(BrokerType brokerType, JSONObject rmsData) {
        BrokerRmsDto rms = new BrokerRmsDto();
        if (rmsData == null) return rms;

        switch (brokerType) {

            case ANGELONE -> {
                rms.setAvailableCash(       Double.valueOf(rmsData.optString("availablecash",       "0")));
                rms.setCollateral(          Double.valueOf(rmsData.optString("collateral",          "0")));
                rms.setUtilizedAmount(      Double.valueOf(rmsData.optString("utiliseddebits",      "0")));
                rms.setWithdrawableBalance( Double.valueOf(rmsData.optString("net",                 "0")));
                rms.setAvailableFno(        Double.valueOf(rmsData.optString("availablelimitmargin","0")));
                double m2mR = parseDouble(rmsData.optString("m2mrealized",   "0"));
                double m2mU = parseDouble(rmsData.optString("m2munrealized", "0"));
                rms.setTotalPnl(m2mR + m2mU);
            }

            case MOTILAL -> {
                JSONArray data = rmsData.optJSONArray("data");
                if (data != null) {
                    for (int i = 0; i < data.length(); i++) {
                        JSONObject item = data.getJSONObject(i);
                        int    srno = item.optInt("srno",   -1);
                        double amt  = item.optDouble("amount", 0);
                        switch (srno) {
                            case 102 -> rms.setAvailableCash(amt);
                            case 103 -> rms.setAvailableFno(amt);
                            case 301 -> rms.setUtilizedAmount(amt);
                            case 600 -> rms.setTotalPnl(amt);
                        }
                    }
                }
            }

            case DHAN -> {
                rms.setAvailableCash(      rmsData.optDouble("availabelBalance",    0));
                rms.setCollateral(         rmsData.optDouble("collateralAmount",    0));
                rms.setUtilizedAmount(     rmsData.optDouble("utilizedAmount",      0));
                rms.setWithdrawableBalance(rmsData.optDouble("withdrawableBalance", 0));
            }

            case PROFITMART, SHOONYA, FLATTRADE -> {
                rms.setAvailableCash(      parseDouble(rmsData.optString("cash",        "0")));
                rms.setCollateral(         parseDouble(rmsData.optString("brkcollamt",  "0")));
                rms.setUtilizedAmount(     parseDouble(rmsData.optString("blk_amt",     "0")));
                rms.setWithdrawableBalance(parseDouble(rmsData.optString("payin",       "0")));
                rms.setAvailableFno(       parseDouble(rmsData.optString("turnoverlmt", "0")));
            }

            case ZERODHA -> {
                rms.setAvailableCash(Double.valueOf(rmsData.optString("availablecash", "0")));
                JSONObject data = rmsData.optJSONObject("data");
                if (data != null) {
                    JSONObject equity = data.optJSONObject("equity");
                    if (equity != null) {
                        rms.setCollateral(equity.optDouble("collateral", 0.0));
                        rms.setUtilizedAmount(equity.optDouble("utilised", 0.0));
                        rms.setWithdrawableBalance(equity.optDouble("net", 0.0));
                    }
                }
            }

            case UPSTOX -> {
                rms.setAvailableCash(Double.valueOf(rmsData.optString("availablecash", "0")));
                JSONObject data = rmsData.optJSONObject("data");
                if (data != null) {
                    JSONObject equity = data.optJSONObject("equity");
                    if (equity != null) {
                        rms.setUtilizedAmount(equity.optDouble("used_margin", 0.0));
                        rms.setWithdrawableBalance(equity.optDouble("payin_amount", 0.0));
                    }
                }
            }

            case GOODWILL -> {
                rms.setAvailableCash(Double.valueOf(rmsData.optString("availablecash", "0")));
            }

            default -> log.warn("RMS mapping not implemented for broker={}", brokerType);
        }

        return rms;
    }

    // ── CONVERT POSITION ─────────────────────────────────────────────────────
    @Override
    public JSONObject convertPosition(Long accId, ConvertPositionRequest request) {

        PyBrokerAccountEntity account = pyBrokerAccountRepository
                .findById(accId)
                .orElseThrow(() -> new RuntimeException("Account not found: " + accId));

        if (paperTradingService.isPaperTradingEnabled()) {
            throw new UnsupportedOperationException("Position conversion is not supported in paper trading mode.");
        }

        paperTradingService.validateLiveOrderAllowed();

        String accessToken = pyTokenValidationService.getValidAccessToken(accId);
        if (accessToken == null) throw new RuntimeException(
                "Token unavailable for clientId: " + account.getClientId());

        switch (account.getBrokerType()) {

            case ANGELONE -> {
                PyBrokerSecret secret = account.getSecret();
                if (secret == null) throw new RuntimeException(
                        "No API credentials found for: " + account.getClientId());
                log.info("AngelOne convert position | clientId={} symbol={} {} -> {}",
                        account.getClientId(), request.getTradingsymbol(),
                        request.getOldproducttype(), request.getNewproducttype());
                AngelOneConvertPositionRequest convertRequest = new AngelOneConvertPositionRequest();
                convertRequest.setApiKey(secret.getApiKey());
                convertRequest.setAccessToken(accessToken);
                convertRequest.setExchange(request.getExchange());
                convertRequest.setSymboltoken(request.getSymboltoken());
                convertRequest.setOldproducttype(request.getOldproducttype());
                convertRequest.setNewproducttype(request.getNewproducttype());
                convertRequest.setTradingsymbol(request.getTradingsymbol());
                convertRequest.setSymbolname(request.getSymbolname());
                convertRequest.setInstrumenttype(request.getInstrumenttype());
                convertRequest.setPriceden(request.getPriceden());
                convertRequest.setPricenum(request.getPricenum());
                convertRequest.setGenden(request.getGenden());
                convertRequest.setGennum(request.getGennum());
                convertRequest.setPrecision(request.getPrecision());
                convertRequest.setMultiplier(request.getMultiplier());
                convertRequest.setBoardlotsize(request.getBoardlotsize());
                convertRequest.setBuyqty(request.getBuyqty());
                convertRequest.setSellqty(request.getSellqty());
                convertRequest.setBuyamount(request.getBuyamount());
                convertRequest.setSellamount(request.getSellamount());
                convertRequest.setTransactiontype(request.getTransactiontype());
                convertRequest.setQuantity(request.getQuantity());
                convertRequest.setType(request.getType());
                try {
                    JSONObject response = angelOneClient.convertPosition(getBaseUrl(account), account.getClientId(), convertRequest).get();
                    log.info("AngelOne convert position SUCCESS | clientId={}", account.getClientId());
                    return response;
                } catch (Exception e) {
                    log.error("AngelOne convert position failed | clientId={}: {}", account.getClientId(), e.getMessage(), e);
                    throw new RuntimeException("Convert position failed: " + e.getMessage(), e);
                }
            }

            case MOTILAL -> {
                PyBrokerSecret secret = account.getSecret();
                if (secret == null) throw new RuntimeException(
                        "No API credentials found for: " + account.getClientId());
                log.info("Motilal convert position | clientId={} scripcode={} {} -> {}",
                        account.getClientId(), request.getSymboltoken(),
                        request.getOldproducttype(), request.getNewproducttype());
                MotilalConvertPositionRequest convertRequest = new MotilalConvertPositionRequest();
                convertRequest.setApiKey(secret.getApiKey());
                convertRequest.setApiSecret(secret.getApiSecret());
                convertRequest.setVendorInfo(secret.getVenderInfo());
                convertRequest.setAuthToken(account.getToken().getRefreshToken());
                convertRequest.setAccessToken(accessToken);
                convertRequest.setClientcode(account.getClientId());
                convertRequest.setExchange(request.getExchange());
                convertRequest.setScripcode(Long.parseLong(request.getSymboltoken()));
                convertRequest.setQuantity(request.getQuantity());
                convertRequest.setOldproduct(request.getOldproducttype());
                convertRequest.setNewproduct(request.getNewproducttype());
                try {
                    JSONObject response = motilalClient.convertPosition(getBaseUrl(account), account.getClientId(), convertRequest).get();
                    log.info("Motilal convert position SUCCESS | clientId={}", account.getClientId());
                    return response;
                } catch (RuntimeException e) {
                    throw e;
                } catch (Exception e) {
                    log.error("Motilal convert position failed | clientId={}: {}", account.getClientId(), e.getMessage(), e);
                    throw new RuntimeException("Convert position failed: " + e.getMessage(), e);
                }
            }

            default -> throw new RuntimeException(
                    "Convert position not supported for broker: " + account.getBrokerType());
        }
    }
}