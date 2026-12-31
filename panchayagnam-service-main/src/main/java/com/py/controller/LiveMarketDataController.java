package com.py.controller;

import com.py.brokers.angel.client.Routes;
import com.py.brokers.angel.client.service.AngelOneApisService;
import com.py.brokers.angel.client.service.AngelOneScripMasterService;
import com.py.brokers.angel.dto.AngelOneRMSRequest;
import com.py.brokers.angel.http.ApiRequestHandler;
import com.py.common.enums.BrokerType;
import com.py.demataccount.entity.PyBrokerAccountEntity;
import com.py.demataccount.repository.PyBrokerAccountRepository;
import com.py.tokensValidation.PyTokenValidationService;
import com.py.trading.service.PaperTradingService;
import org.json.JSONArray;
import org.json.JSONObject;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.core.env.Environment;
import org.springframework.http.ResponseEntity;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.web.bind.annotation.*;

import java.net.URI;
import java.net.URLEncoder;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.time.LocalDate;
import java.time.ZoneId;
import java.time.ZonedDateTime;
import java.time.format.DateTimeFormatter;
import java.time.format.DateTimeFormatterBuilder;
import java.util.*;
import java.util.concurrent.*;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

@RestController
@RequestMapping("/api/v1/market")
public class LiveMarketDataController {

    private static final Logger log = LoggerFactory.getLogger(LiveMarketDataController.class);

    @Autowired(required = false)
    private PyBrokerAccountRepository pyBrokerAccountRepository;

    @Autowired(required = false)
    private ApiRequestHandler apiRequestHandler;

    @Autowired(required = false)
    private Routes routes;

    @Autowired(required = false)
    private AngelOneApisService angelOneApisService;

    @Autowired(required = false)
    private AngelOneScripMasterService scripMasterService;

    @Autowired(required = false)
    private PyTokenValidationService pyTokenValidationService;

    @Autowired(required = false)
    private PaperTradingService paperTradingService;

    @Autowired(required = false)
    private Environment environment;

    @Autowired(required = false)
    private com.py.brokers.noren.NorenOmsBrokerService norenOmsBrokerService;

    @Autowired(required = false)
    private com.py.service.MarketRecommendationService recommendationService;

    private static final ZoneId IST = ZoneId.of("Asia/Kolkata");
    private final java.util.concurrent.ConcurrentHashMap<String, Map<String, Object>> cachedRecommendationsByCategory =
            new java.util.concurrent.ConcurrentHashMap<>();
    private final java.util.concurrent.ConcurrentHashMap<String, String> cachedRecommendationsDateByCategory =
            new java.util.concurrent.ConcurrentHashMap<>();

    private static final Set<String> NSE_INDICES = Set.of(
            "NIFTY", "BANKNIFTY", "FINNIFTY", "MIDCPNIFTY", "INDIAVIX",
            "NIFTYIT", "NIFTYAUTO", "NIFTYPHARMA", "NIFTYMETAL", "NIFTYENERGY", "NIFTYFMCG");
    private static final Set<String> BSE_INDICES = Set.of("SENSEX", "BANKEX");

    private static final List<String> DEFAULT_SYMBOLS = List.of(
            "NIFTY", "BANKNIFTY", "SENSEX", "INDIAVIX", "FINNIFTY", "MIDCPNIFTY",
            "NIFTYIT", "NIFTYAUTO", "NIFTYPHARMA", "NIFTYMETAL", "NIFTYENERGY", "NIFTYFMCG",
            "RELIANCE", "HDFCBANK", "INFY", "TCS", "SBIN", "ICICIBANK",
            "BHARTIARTL", "ITC", "LT", "KOTAKBANK", "AXISBANK", "BAJFINANCE",
            "TATAMOTORS", "MARUTI", "SUNPHARMA", "ADANIENT", "WIPRO",
            "HCLTECH", "TITAN", "TATASTEEL", "IDEA", "YESBANK",
            "PERSISTENT", "DIXON", "TRENT", "COFORGE", "NESTLEIND", "INDUSINDBK",
            "ABB", "BEL", "HAL", "IOC", "POLICYBZR", "POWERINDIA", "SIEMENS",
            "ZOMATO", "PNB", "JIOFIN", "HINDALCO", "JSWSTEEL",
            "ASIANPAINT", "DIVISLAB", "POLYCAB", "BHEL", "PFC", "REC",
            "INDHOTEL", "MOTHERSON", "CGPOWER", "TATACOMM", "MAZDOCK",
            "CHOLAFIN", "BHARATFORG", "SUPREMEIND", "SOLARINDS", "MCX", "BERGEPAINT",
            "NTPC", "ONGC", "POWERGRID", "ADANIPORTS", "TATAPOWER", "COALINDIA",
            "BPCL", "GAIL", "NHPC", "BANKBARODA", "CANBK", "IDFCFIRSTB",
            "BAJAJFINSV", "SHRIRAMFIN", "SBILIFE", "HDFCLIFE", "TECHM", "LTIM",
            "NAUKRI", "M&M", "BAJAJ-AUTO", "EICHERMOT", "HEROMOTOCO", "TVSMOTOR",
            "VEDL", "JINDALSTEL", "HINDUNILVR", "ULTRACEMCO", "GRASIM", "CIPLA",
            "DRREDDY", "BRITANNIA", "APOLLOHOSP"
    );

    private static final List<String> DEFAULT_COMMODITIES = List.of(
            "CRUDEOIL", "CRUDEOILM", "NATURALGAS", "NATGASMINI",
            "GOLD", "GOLDM", "GOLDPETAL", "GOLDGUINEA",
            "SILVER", "SILVERM", "SILVERMIC",
            "COPPER", "ZINC", "ZINCMINI", "ALUMINIUM", "LEAD", "NICKEL"
    );

    private static final Map<String, String> ANGEL_NSE_TOKENS = new LinkedHashMap<>();
    private static final Map<String, String> SYMBOL_TO_TOKEN = new ConcurrentHashMap<>();

    static {
        ANGEL_NSE_TOKENS.put("99926000", "NIFTY");
        ANGEL_NSE_TOKENS.put("99926009", "BANKNIFTY");
        ANGEL_NSE_TOKENS.put("99926037", "FINNIFTY");
        ANGEL_NSE_TOKENS.put("99926074", "MIDCPNIFTY");
        ANGEL_NSE_TOKENS.put("99926017", "INDIAVIX");
        ANGEL_NSE_TOKENS.put("2885", "RELIANCE");
        ANGEL_NSE_TOKENS.put("1333", "HDFCBANK");
        ANGEL_NSE_TOKENS.put("1594", "INFY");
        ANGEL_NSE_TOKENS.put("11536", "TCS");
        ANGEL_NSE_TOKENS.put("3045", "SBIN");
        ANGEL_NSE_TOKENS.put("4963", "ICICIBANK");
        ANGEL_NSE_TOKENS.put("10604", "BHARTIARTL");
        ANGEL_NSE_TOKENS.put("1660", "ITC");
        ANGEL_NSE_TOKENS.put("11483", "LT");
        ANGEL_NSE_TOKENS.put("1922", "KOTAKBANK");
        ANGEL_NSE_TOKENS.put("5900", "AXISBANK");
        ANGEL_NSE_TOKENS.put("317", "BAJFINANCE");
        ANGEL_NSE_TOKENS.put("3456", "TMPV");
        ANGEL_NSE_TOKENS.put("10999", "MARUTI");
        ANGEL_NSE_TOKENS.put("3351", "SUNPHARMA");
        ANGEL_NSE_TOKENS.put("25", "ADANIENT");
        ANGEL_NSE_TOKENS.put("3787", "WIPRO");
        ANGEL_NSE_TOKENS.put("7229", "HCLTECH");
        ANGEL_NSE_TOKENS.put("3506", "TITAN");
        ANGEL_NSE_TOKENS.put("3499", "TATASTEEL");
        ANGEL_NSE_TOKENS.put("14366", "IDEA");
        ANGEL_NSE_TOKENS.put("11915", "YESBANK");
        ANGEL_NSE_TOKENS.put("18365", "PERSISTENT");
        ANGEL_NSE_TOKENS.put("21690", "DIXON");
        ANGEL_NSE_TOKENS.put("1964", "TRENT");
        ANGEL_NSE_TOKENS.put("11543", "COFORGE");
        ANGEL_NSE_TOKENS.put("17963", "NESTLEIND");
        ANGEL_NSE_TOKENS.put("5258", "INDUSINDBK");
        ANGEL_NSE_TOKENS.put("13", "ABB");
        ANGEL_NSE_TOKENS.put("383", "BEL");
        ANGEL_NSE_TOKENS.put("2303", "HAL");
        ANGEL_NSE_TOKENS.put("1624", "IOC");
        ANGEL_NSE_TOKENS.put("6656", "POLICYBZR");
        ANGEL_NSE_TOKENS.put("18457", "POWERINDIA");
        ANGEL_NSE_TOKENS.put("3150", "SIEMENS");
        ANGEL_NSE_TOKENS.put("5097", "ETERNAL");
        ANGEL_NSE_TOKENS.put("10666", "PNB");
        ANGEL_NSE_TOKENS.put("18143", "JIOFIN");
        ANGEL_NSE_TOKENS.put("1363", "HINDALCO");
        ANGEL_NSE_TOKENS.put("11723", "JSWSTEEL");
        ANGEL_NSE_TOKENS.put("11630", "NTPC");
        ANGEL_NSE_TOKENS.put("2475", "ONGC");
        ANGEL_NSE_TOKENS.put("14977", "POWERGRID");
        ANGEL_NSE_TOKENS.put("15083", "ADANIPORTS");
        ANGEL_NSE_TOKENS.put("3426", "TATAPOWER");
        ANGEL_NSE_TOKENS.put("20374", "COALINDIA");
        ANGEL_NSE_TOKENS.put("526", "BPCL");
        ANGEL_NSE_TOKENS.put("4717", "GAIL");
        ANGEL_NSE_TOKENS.put("14299", "PFC");
        ANGEL_NSE_TOKENS.put("15355", "RECLTD");
        ANGEL_NSE_TOKENS.put("438", "BHEL");
        ANGEL_NSE_TOKENS.put("17400", "NHPC");
        ANGEL_NSE_TOKENS.put("4668", "BANKBARODA");
        ANGEL_NSE_TOKENS.put("10794", "CANBK");
        ANGEL_NSE_TOKENS.put("11184", "IDFCFIRSTB");
        ANGEL_NSE_TOKENS.put("16675", "BAJAJFINSV");
        ANGEL_NSE_TOKENS.put("4306", "SHRIRAMFIN");
        ANGEL_NSE_TOKENS.put("21808", "SBILIFE");
        ANGEL_NSE_TOKENS.put("467", "HDFCLIFE");
        ANGEL_NSE_TOKENS.put("685", "CHOLAFIN");
        ANGEL_NSE_TOKENS.put("13538", "TECHM");
        ANGEL_NSE_TOKENS.put("17818", "LTM");
        ANGEL_NSE_TOKENS.put("13751", "NAUKRI");
        ANGEL_NSE_TOKENS.put("2031", "M&M");
        ANGEL_NSE_TOKENS.put("16669", "BAJAJ-AUTO");
        ANGEL_NSE_TOKENS.put("910", "EICHERMOT");
        ANGEL_NSE_TOKENS.put("1348", "HEROMOTOCO");
        ANGEL_NSE_TOKENS.put("8479", "TVSMOTOR");
        ANGEL_NSE_TOKENS.put("422", "BHARATFORG");
        ANGEL_NSE_TOKENS.put("4204", "MOTHERSON");
        ANGEL_NSE_TOKENS.put("3063", "VEDL");
        ANGEL_NSE_TOKENS.put("6733", "JINDALSTEL");
        ANGEL_NSE_TOKENS.put("1394", "HINDUNILVR");
        ANGEL_NSE_TOKENS.put("236", "ASIANPAINT");
        ANGEL_NSE_TOKENS.put("11532", "ULTRACEMCO");
        ANGEL_NSE_TOKENS.put("1232", "GRASIM");
        ANGEL_NSE_TOKENS.put("694", "CIPLA");
        ANGEL_NSE_TOKENS.put("881", "DRREDDY");
        ANGEL_NSE_TOKENS.put("547", "BRITANNIA");
        ANGEL_NSE_TOKENS.put("157", "APOLLOHOSP");
        ANGEL_NSE_TOKENS.put("10940", "DIVISLAB");
        ANGEL_NSE_TOKENS.put("509", "MAZDOCK");
        ANGEL_NSE_TOKENS.put("3363", "SUPREMEIND");
        ANGEL_NSE_TOKENS.put("13332", "SOLARINDS");
        ANGEL_NSE_TOKENS.put("31181", "MCX");
        ANGEL_NSE_TOKENS.put("404", "BERGEPAINT");
        ANGEL_NSE_TOKENS.put("1512", "INDHOTEL");
        ANGEL_NSE_TOKENS.put("760", "CGPOWER");
        ANGEL_NSE_TOKENS.put("3721", "TATACOMM");

        // Build reverse lookup + legacy ticker aliases
        ANGEL_NSE_TOKENS.forEach((token, sym) -> SYMBOL_TO_TOKEN.put(sym, token));
        SYMBOL_TO_TOKEN.put("TATAMOTORS", "3456");
        SYMBOL_TO_TOKEN.put("ZOMATO", "5097");
        SYMBOL_TO_TOKEN.put("REC", "15355");
        SYMBOL_TO_TOKEN.put("LTIM", "17818");
    }

    public static String getNormalizedEquityTicker(String symbol) {
        if (symbol == null || symbol.isBlank()) return "";
        String clean = symbol.trim().toUpperCase()
                .replaceAll("-EQ$", "")
                .replaceAll(" EQ$", "")
                .replaceAll("\\s+", "");
        return switch (clean) {
            case "REC" -> "RECLTD";
            case "TATAMOTORS" -> "TMPV";
            case "ZOMATO" -> "ETERNAL";
            case "LTIM" -> "LTM";
            default -> clean;
        };
    }

    public static String getTokenForSymbol(String symbol) {
        if (symbol == null || symbol.isBlank()) return null;
        String clean = getNormalizedEquityTicker(symbol);
        return SYMBOL_TO_TOKEN.get(clean);
    }

    private final HttpClient httpClient = HttpClient.newBuilder()
            .connectTimeout(Duration.ofSeconds(4))
            .build();

    private final ExecutorService executor = Executors.newFixedThreadPool(24);

    private static final List<String> PRIORITY_SYMBOLS = List.of(
            "NIFTY", "BANKNIFTY", "SENSEX", "INDIAVIX", "FINNIFTY",
            "NIFTYBEES", "BANKBEES",
            "RELIANCE", "HDFCBANK", "INFY", "TCS", "ICICIBANK", "SBIN", "TATAMOTORS"
    );

    private volatile Map<String, Map<String, Object>> cachedDefaultQuotes = new ConcurrentHashMap<>();
    private final ConcurrentHashMap<String, Long> activeWatchSymbols = new ConcurrentHashMap<>();
    private volatile long lastCacheEpochMs = 0L;
    private volatile long lastPriorityCacheEpochMs = 0L;
    private volatile boolean quotesRefreshRunning = false;
    private volatile boolean priorityRefreshRunning = false;
    private volatile String lastSource = "LIVE_NSE";
    private volatile long growwBlockedUntilMs = 0L;
    private volatile long lastYahooFallbackMs = 0L;
    private final Semaphore growwConcurrencyLimiter = new Semaphore(6);
    private static final long CACHE_TTL_MS = 650L;
    private static final long PRIORITY_CACHE_TTL_MS = 220L;
    private static final long COMMODITY_CACHE_TTL_MS = 250L;

    // MCX commodity active future token cache (refreshed every 6 hours)
    private final Map<String, String[]> mcxTokenCache = new ConcurrentHashMap<>(); // sym -> [token, tradingsymbol]
    private volatile long lastMcxTokenResolveMs = 0L;
    private volatile boolean mcxWarmupRunning = false;
    private volatile Map<String, Map<String, Object>> cachedCommodityQuotes = new ConcurrentHashMap<>();
    private volatile long lastCommodityCacheMs = 0L;
    private volatile boolean commodityRefreshRunning = false;

    @Scheduled(fixedDelay = 250L, initialDelay = 2000L)
    public void backgroundRefreshPriorityQuotes() {
        refreshPriorityQuotesAsync();
    }

    @Scheduled(fixedDelay = 700L, initialDelay = 3000L)
    public void backgroundRefreshLiveQuotes() {
        refreshDefaultQuotesAsync(false);
    }

    @Scheduled(fixedDelay = 550L, initialDelay = 4500L)
    public void backgroundRefreshCommodities() {
        refreshCommoditiesAsync();
    }

    private void trackWatchSymbols(Collection<String> symbols) {
        if (symbols == null || symbols.isEmpty()) return;
        long now = System.currentTimeMillis();
        for (String sym : symbols) {
            if (sym != null && !sym.isBlank() && activeWatchSymbols.size() < 24) {
                activeWatchSymbols.put(sym.trim().toUpperCase(), now);
            }
        }
    }

    private List<String> buildPriorityWatchList() {
        LinkedHashSet<String> set = new LinkedHashSet<>(PRIORITY_SYMBOLS);
        long cutoff = System.currentTimeMillis() - 45_000L;
        activeWatchSymbols.entrySet().removeIf(e -> e.getValue() < cutoff);
        for (String s : activeWatchSymbols.keySet()) {
            if (set.size() >= 18) break;
            set.add(s);
        }
        return new ArrayList<>(set);
    }

    private void refreshPriorityQuotesAsync() {
        if (priorityRefreshRunning) return;
        if (!com.py.utils.IndianMarketHours.isAnyMarketOpenNow() && !cachedDefaultQuotes.isEmpty()) return;
        long now = System.currentTimeMillis();
        if (!cachedDefaultQuotes.isEmpty() && (now - lastPriorityCacheEpochMs) < PRIORITY_CACHE_TTL_MS) return;
        priorityRefreshRunning = true;
        executor.submit(() -> {
            try {
                List<String> priority = buildPriorityWatchList();
                Map<String, Map<String, Object>> fresh = fetchAllLiveQuotes(priority);
                if (!fresh.isEmpty()) {
                    Map<String, Map<String, Object>> merged = new ConcurrentHashMap<>(cachedDefaultQuotes);
                    merged.putAll(fresh);
                    cachedDefaultQuotes = merged;
                    lastPriorityCacheEpochMs = System.currentTimeMillis();
                }
            } catch (Exception e) {
                log.debug("Priority quotes refresh skipped: {}", e.getMessage());
            } finally {
                priorityRefreshRunning = false;
            }
        });
    }

    private void refreshDefaultQuotesAsync(boolean force) {
        if (quotesRefreshRunning) return;
        if (!com.py.utils.IndianMarketHours.isNseOpenNow() && !cachedDefaultQuotes.isEmpty()) return;
        long now = System.currentTimeMillis();
        if (!force && !cachedDefaultQuotes.isEmpty() && (now - lastCacheEpochMs) < CACHE_TTL_MS) return;
        quotesRefreshRunning = true;
        executor.submit(() -> {
            try {
                Map<String, Map<String, Object>> fresh = fetchAllLiveQuotes(DEFAULT_SYMBOLS);
                if (!fresh.isEmpty()) {
                    Map<String, Map<String, Object>> merged = new ConcurrentHashMap<>(cachedDefaultQuotes);
                    merged.putAll(fresh);
                    cachedDefaultQuotes = merged;
                    lastCacheEpochMs = System.currentTimeMillis();
                }
            } catch (Exception e) {
                log.debug("Background quotes refresh skipped: {}", e.getMessage());
            } finally {
                quotesRefreshRunning = false;
            }
        });
    }

    private void refreshCommoditiesAsync() {
        if (commodityRefreshRunning) return;
        if (!com.py.utils.IndianMarketHours.isMcxOpenNow() && !cachedCommodityQuotes.isEmpty()) return;
        long now = System.currentTimeMillis();
        if (!cachedCommodityQuotes.isEmpty() && (now - lastCommodityCacheMs) < COMMODITY_CACHE_TTL_MS) return;
        commodityRefreshRunning = true;
        executor.submit(() -> {
            try {
                Map<String, Map<String, Object>> fresh = fetchMcxCommoditiesLive();
                if (!fresh.isEmpty()) {
                    cachedCommodityQuotes = new ConcurrentHashMap<>(fresh);
                    lastCommodityCacheMs = System.currentTimeMillis();
                } else if (cachedCommodityQuotes.isEmpty() || com.py.utils.IndianMarketHours.isMcxOpenNow()) {
                    Map<String, Map<String, Object>> liveGlobal = fetchLiveCommoditiesFromYahoo();
                    if (!liveGlobal.isEmpty()) {
                        cachedCommodityQuotes = new ConcurrentHashMap<>(liveGlobal);
                        lastCommodityCacheMs = System.currentTimeMillis();
                    }
                }
            } catch (Exception e) {
                log.debug("Background commodities refresh skipped: {}", e.getMessage());
            } finally {
                commodityRefreshRunning = false;
            }
        });
    }

    // Rate limiter lock for Angel One searchScrip (max ~2 req/sec to avoid AB1004/rate-limit)
    private final Object searchRateLock = new Object();
    private volatile long lastSearchEpochMs = 0L;

    private JSONArray angelSearchScrip(String apiKey, String accessToken, String exchange, String query) {
        synchronized (searchRateLock) {
            long waitMs = 450L - (System.currentTimeMillis() - lastSearchEpochMs);
            if (waitMs > 0) {
                try {
                    Thread.sleep(waitMs);
                } catch (InterruptedException ie) {
                    Thread.currentThread().interrupt();
                }
            }
            lastSearchEpochMs = System.currentTimeMillis();
            try {
                JSONObject sp = new JSONObject();
                sp.put("exchange", exchange);
                sp.put("searchscrip", query);
                JSONObject resp = apiRequestHandler.postRequest(
                        apiKey, routes.get("api.search.script.data"), sp, accessToken);
                return resp != null ? resp.optJSONArray("data") : null;
            } catch (Throwable e) {
                log.debug("searchScrip failed for {} {}: {}", exchange, query, e.getMessage());
                return null;
            }
        }
    }

    // Option chain token cache: key = underlying_atm -> { expiry, tokenMap }
    private final Map<String, Map<String, Object>> optionTokenCache = new ConcurrentHashMap<>();
    private final Map<String, Long> optionTokenCacheTime = new ConcurrentHashMap<>();
    private final Map<String, Map<String, Object>> optionChainResponseCache = new ConcurrentHashMap<>();
    private final Map<String, Long> optionChainResponseCacheTime = new ConcurrentHashMap<>();

    // Outbound public IP cache
    private volatile String cachedOutboundIp = null;
    private volatile long lastIpFetchMs = 0L;

    private String resolveOutboundIp() {
        if (apiRequestHandler != null && apiRequestHandler.isStaticProxyConfigured()) {
            String proxyIp = apiRequestHandler.getPublicIp();
            if (proxyIp != null && proxyIp.matches("^\\d+\\.\\d+\\.\\d+\\.\\d+$")) {
                return proxyIp;
            }
        }
        long now = System.currentTimeMillis();
        if (cachedOutboundIp != null && (now - lastIpFetchMs) < 300_000L) {
            return cachedOutboundIp;
        }
        try {
            HttpRequest req = HttpRequest.newBuilder()
                    .uri(URI.create("https://api.ipify.org"))
                    .timeout(Duration.ofSeconds(3))
                    .GET()
                    .build();
            HttpResponse<String> resp = httpClient.send(req, HttpResponse.BodyHandlers.ofString());
            if (resp.statusCode() == 200 && resp.body() != null) {
                String ip = resp.body().trim();
                if (ip.matches("^\\d+\\.\\d+\\.\\d+\\.\\d+$")) {
                    cachedOutboundIp = ip;
                    lastIpFetchMs = now;
                    return ip;
                }
            }
        } catch (Exception ignored) {
        }
        return cachedOutboundIp != null ? cachedOutboundIp : "200.97.177.140";
    }

    private PyBrokerAccountEntity findActiveAngelOneAccount(String preferredClientId) {
        if (pyBrokerAccountRepository == null) return null;
        try {
            List<PyBrokerAccountEntity> accounts = pyBrokerAccountRepository.findAll();
            PyBrokerAccountEntity healthyFallback = null;
            for (PyBrokerAccountEntity acc : accounts) {
                if (acc.getBrokerType() == BrokerType.ANGELONE
                        && Boolean.TRUE.equals(acc.getActive())
                        && "SUCCESS".equalsIgnoreCase(acc.getLastLoginStatus())
                        && acc.getSecret() != null
                        && acc.getToken() != null
                        && acc.getToken().getAccessToken() != null
                        && !acc.getToken().getAccessToken().isBlank()
                        && !acc.getToken().getAccessToken().startsWith("PAPER-")) {
                    if (preferredClientId != null && !preferredClientId.isBlank()
                            && preferredClientId.equalsIgnoreCase(acc.getClientId())) {
                        return acc;
                    }
                    if (healthyFallback == null) {
                        healthyFallback = acc;
                    }
                }
            }
            return healthyFallback;
        } catch (Exception e) {
            return null;
        }
    }

    private String getFreshToken(PyBrokerAccountEntity acc) {
        if (acc == null) return null;
        if ("SUCCESS".equalsIgnoreCase(acc.getLastLoginStatus()) && acc.getToken() != null
                && acc.getToken().getAccessToken() != null && !acc.getToken().getAccessToken().isBlank()
                && (acc.getToken().getExpiresAt() == null
                    || acc.getToken().getExpiresAt().isAfter(java.time.LocalDateTime.now()))) {
            return acc.getToken().getAccessToken();
        }
        if (pyTokenValidationService != null && !"FAILED".equalsIgnoreCase(acc.getLastLoginStatus())) {
            String valid = pyTokenValidationService.getValidAccessToken(acc.getId());
            if (valid != null && !valid.isBlank() && !valid.startsWith("PAPER-")) {
                return valid;
            }
        }
        return acc.getToken() != null ? acc.getToken().getAccessToken() : null;
    }

    @GetMapping("/mode")
    public ResponseEntity<Map<String, Object>> getTradingMode() {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("paperTradingEnabled", paperTradingService != null && paperTradingService.isPaperTradingEnabled());
        body.put("liveTradingEnabled", paperTradingService != null && paperTradingService.isLiveTradingEnabled());
        body.put("activeProfiles", environment != null ? Arrays.asList(environment.getActiveProfiles()) : List.of());
        body.put("serverOutboundIp", resolveOutboundIp());
        body.put("staticProxyActive", apiRequestHandler != null && apiRequestHandler.isStaticProxyConfigured());
        int perClientProxies = norenOmsBrokerService != null ? norenOmsBrokerService.getConfiguredPerClientProxyCount() : 0;
        body.put("perClientProxiesCount", perClientProxies);
        return ResponseEntity.ok(body);
    }

    @GetMapping("/server-ip")
    public ResponseEntity<Map<String, Object>> getServerIp() {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("status", "SUCCESS");
        body.put("ip", resolveOutboundIp());
        return ResponseEntity.ok(body);
    }

    @GetMapping("/funds")
    public ResponseEntity<Map<String, Object>> getLiveFunds(
            @RequestParam(required = false) String clientId) {
        Map<String, Object> body = new LinkedHashMap<>();
        PyBrokerAccountEntity acc = findActiveAngelOneAccount(clientId);
        if (acc == null || angelOneApisService == null) {
            body.put("status", "UNAVAILABLE");
            body.put("availableCash", 0.0);
            body.put("net", 0.0);
            return ResponseEntity.ok(body);
        }
        try {
            String token = getFreshToken(acc);
            AngelOneRMSRequest rmsReq = new AngelOneRMSRequest();
            rmsReq.setApiKey(acc.getSecret().getApiKey());
            rmsReq.setAccessToken(token);
            JSONObject rms = angelOneApisService.getRMS(rmsReq);
            double availableCash = parseDoubleSafe(rms.opt("availablecash"));
            double net = parseDoubleSafe(rms.opt("net"));
            if (availableCash <= 0 && net > 0) availableCash = net;
            body.put("status", "SUCCESS");
            body.put("clientId", acc.getClientId());
            body.put("availableCash", round2(availableCash));
            body.put("net", round2(net));
            body.put("utilisedDebits", round2(parseDoubleSafe(rms.opt("utiliseddebits"))));
            body.put("collateral", round2(parseDoubleSafe(rms.opt("collateral"))));
            return ResponseEntity.ok(body);
        } catch (Exception e) {
            log.warn("Failed to fetch live RMS funds: {}", e.getMessage());
            body.put("status", "ERROR");
            body.put("message", e.getMessage());
            return ResponseEntity.ok(body);
        }
    }

    private boolean isMcxCommoditySymbol(String sym) {
        if (sym == null || sym.isBlank()) return false;
        String s = sym.trim().toUpperCase().replace("MCX:", "");
        if ("MCX".equals(s)) return false;
        if (s.length() > 3 && s.endsWith("MCX")) {
            s = s.substring(0, s.length() - 3);
        }
        return DEFAULT_COMMODITIES.contains(s)
                || s.startsWith("GOLD")
                || s.startsWith("SILVER")
                || s.startsWith("CRUDE")
                || s.startsWith("NATURAL")
                || s.startsWith("NATGAS");
    }

    private String normalizeMcxSymbol(String sym) {
        if (sym == null) return "";
        String s = sym.trim().toUpperCase()
                .replace("MCX:", "")
                .replace("-EQ", "")
                .replace(" EQ", "")
                .replace(" ", "");
        if (s.length() > 3 && s.endsWith("MCX")) {
            String base = s.substring(0, s.length() - 3);
            if (isMcxCommoditySymbol(base)) {
                return base;
            }
        }
        return s;
    }

    @GetMapping("/search")
    public ResponseEntity<Map<String, Object>> searchInstruments(
            @RequestParam String q,
            @RequestParam(required = false, defaultValue = "NSE") String exchange) {
        String query = q != null ? q.trim().toUpperCase() : "";
        String ex = (exchange != null && !exchange.isBlank()) ? exchange.trim().toUpperCase() : "NSE";
        if (query.startsWith("MCX:")) {
            query = query.substring(4).trim();
            ex = "MCX";
        } else if (query.length() > 3 && query.endsWith("MCX")) {
            String stripped = query.substring(0, query.length() - 3).trim();
            if (isMcxCommoditySymbol(stripped)) {
                query = stripped;
                ex = "MCX";
            }
        }
        final String matchQuery = query.replace(" ", "");
        boolean matchesCommodityKeyword = isMcxCommoditySymbol(matchQuery)
                || DEFAULT_COMMODITIES.stream().anyMatch(c -> c.contains(matchQuery));
        boolean includeMcx = "MCX".equals(ex) || "ALL".equals(ex) || matchesCommodityKeyword;
        String angelEx = "MCX".equals(ex) || isMcxCommoditySymbol(matchQuery) ? "MCX" : ex;

        List<Map<String, Object>> items = new ArrayList<>();
        Set<String> seen = new LinkedHashSet<>();

        if (query.length() >= 2) {
            // 0. If query matches an MCX commodity (e.g. GOLDM, GOLDMMCX, SILVER, CRUDEOIL), include live MCX entries first
            if (includeMcx) {
                if (cachedCommodityQuotes.isEmpty()) {
                    Map<String, Map<String, Object>> freshComm = fetchMcxCommoditiesLive();
                    if (freshComm.isEmpty()) {
                        freshComm = fetchLiveCommoditiesFromYahoo();
                    }
                    if (!freshComm.isEmpty()) {
                        cachedCommodityQuotes = new ConcurrentHashMap<>(freshComm);
                        lastCommodityCacheMs = System.currentTimeMillis();
                    }
                }
                for (String comm : DEFAULT_COMMODITIES) {
                    if (items.size() >= 15) break;
                    if (comm.contains(matchQuery) || matchQuery.contains(comm)) {
                        if (!seen.add("MCX:" + comm)) continue;
                        Map<String, Object> qData = cachedCommodityQuotes.get(comm);
                        String[] tokPair = mcxTokenCache.get(comm);
                        Map<String, Object> item = new LinkedHashMap<>();
                        item.put("symbol", comm);
                        item.put("tradingSymbol", qData != null && qData.get("tradingSymbol") != null
                                ? String.valueOf(qData.get("tradingSymbol"))
                                : (tokPair != null ? tokPair[1] : comm));
                        item.put("token", tokPair != null ? tokPair[0] : "");
                        item.put("exchange", "MCX");
                        item.put("ltp", qData != null ? parseDoubleSafe(qData.get("ltp")) : 0.0);
                        item.put("prevClose", qData != null ? parseDoubleSafe(qData.get("prevClose")) : 0.0);
                        item.put("change", qData != null ? parseDoubleSafe(qData.get("change")) : 0.0);
                        item.put("changePct", qData != null ? parseDoubleSafe(qData.get("changePct")) : 0.0);
                        items.add(item);
                    }
                }
            }

            // 1. Live Angel One searchScrip across active broker session
            if (apiRequestHandler != null && routes != null && pyBrokerAccountRepository != null) {
                try {
                    List<PyBrokerAccountEntity> angelAccs = pyBrokerAccountRepository.findAll().stream()
                            .filter(a -> a.getBrokerType() == BrokerType.ANGELONE
                                    && (a.getActive() == null || Boolean.TRUE.equals(a.getActive()))
                                    && a.getSecret() != null && a.getSecret().getApiKey() != null)
                            .toList();
                    String apiKey = null;
                    String accessTok = null;
                    for (PyBrokerAccountEntity acc : angelAccs) {
                        String tok = pyTokenValidationService != null
                                ? pyTokenValidationService.getValidAccessToken(acc.getId())
                                : (acc.getToken() != null ? acc.getToken().getAccessToken() : null);
                        if (tok != null && !tok.isBlank() && !tok.startsWith("PAPER-")) {
                            apiKey = acc.getSecret().getApiKey().trim();
                            accessTok = tok.trim();
                            break;
                        }
                    }
                    if (apiKey != null && accessTok != null) {
                        JSONObject params = new JSONObject();
                        params.put("exchange", "ALL".equals(angelEx) ? "NSE" : angelEx);
                        params.put("searchscrip", matchQuery);
                        JSONObject resp = apiRequestHandler.postRequest(
                                apiKey, routes.get("api.search.script.data"), params, accessTok);
                        JSONArray arr = resp != null ? resp.optJSONArray("data") : null;
                        if (arr != null) {
                            for (int i = 0; i < arr.length() && items.size() < 25; i++) {
                                JSONObject row = arr.optJSONObject(i);
                                if (row == null) continue;
                                String tradSym = row.optString("tradingsymbol", "").trim().toUpperCase();
                                String symTok = row.optString("symboltoken", "").trim();
                                String rowEx = row.optString("exchange", angelEx).trim().toUpperCase();
                                if (tradSym.isEmpty() || symTok.isEmpty()) continue;
                                // For NSE cash search, prefer -EQ equity series first
                                if ("NSE".equals(rowEx) && !tradSym.endsWith("-EQ") && !tradSym.endsWith("-BE")) continue;
                                String key = rowEx + ":" + tradSym;
                                if (!seen.add(key)) continue;

                                String cleanSym = tradSym.replaceAll("-EQ$", "").replaceAll("-BE$", "");
                                Map<String, Object> qData = "MCX".equals(rowEx)
                                        ? cachedCommodityQuotes.get(cleanSym)
                                        : fetchGrowwSingle(cleanSym);
                                double ltp = qData != null ? parseDoubleSafe(qData.get("ltp")) : 0.0;
                                double prevClose = qData != null ? parseDoubleSafe(qData.get("prevClose")) : ltp;
                                double change = qData != null ? parseDoubleSafe(qData.get("change")) : 0.0;
                                double changePct = qData != null ? parseDoubleSafe(qData.get("changePct")) : 0.0;

                                Map<String, Object> item = new LinkedHashMap<>();
                                item.put("symbol", cleanSym);
                                item.put("tradingSymbol", tradSym);
                                item.put("token", symTok);
                                item.put("exchange", rowEx);
                                item.put("ltp", ltp);
                                item.put("prevClose", prevClose);
                                item.put("change", change);
                                item.put("changePct", changePct);
                                items.add(item);
                            }
                        }
                    }
                } catch (Throwable e) {
                    log.debug("AngelOne searchScrip failed for {}: {}", query, e.getMessage());
                }
            }

            // 2. Fallback: Match DEFAULT_SYMBOLS (100+ NSE Equities/Indices) + Direct Groww lookup
            if (items.size() < 15 && ("NSE".equals(ex) || "ALL".equals(ex)) && !isMcxCommoditySymbol(matchQuery)) {
                for (String sym : DEFAULT_SYMBOLS) {
                    if (items.size() >= 20) break;
                    if (sym.contains(query) && seen.add("NSE:" + sym + "-EQ")) {
                        Map<String, Object> qData = cachedDefaultQuotes.get(sym);
                        if (qData == null) {
                            qData = fetchGrowwSingle(sym);
                        }
                        String tok = getTokenForSymbol(sym);
                        Map<String, Object> item = new LinkedHashMap<>();
                        item.put("symbol", sym);
                        item.put("tradingSymbol", NSE_INDICES.contains(sym) ? sym : sym + "-EQ");
                        item.put("token", tok != null ? tok : "");
                        item.put("exchange", "NSE");
                        item.put("ltp", qData != null ? parseDoubleSafe(qData.get("ltp")) : 0.0);
                        item.put("prevClose", qData != null ? parseDoubleSafe(qData.get("prevClose")) : 0.0);
                        item.put("change", qData != null ? parseDoubleSafe(qData.get("change")) : 0.0);
                        item.put("changePct", qData != null ? parseDoubleSafe(qData.get("changePct")) : 0.0);
                        items.add(item);
                    }
                }
                if (items.isEmpty()) {
                    String cleanQ = getNormalizedEquityTicker(query);
                    Map<String, Object> qData = fetchGrowwSingle(cleanQ);
                    if (qData != null) {
                        String tok = getTokenForSymbol(cleanQ);
                        Map<String, Object> item = new LinkedHashMap<>();
                        item.put("symbol", cleanQ);
                        item.put("tradingSymbol", cleanQ + "-EQ");
                        item.put("token", tok != null ? tok : "");
                        item.put("exchange", "NSE");
                        item.put("ltp", parseDoubleSafe(qData.get("ltp")));
                        item.put("prevClose", parseDoubleSafe(qData.get("prevClose")));
                        item.put("change", parseDoubleSafe(qData.get("change")));
                        item.put("changePct", parseDoubleSafe(qData.get("changePct")));
                        items.add(item);
                    }
                }
            }
        }

        Map<String, Object> body = new LinkedHashMap<>();
        body.put("status", "SUCCESS");
        body.put("count", items.size());
        body.put("data", items);
        return ResponseEntity.ok(body);
    }

    @GetMapping("/quotes")
    public ResponseEntity<Map<String, Object>> getLiveQuotes(
            @RequestParam(required = false) String symbols) {

        Map<String, Map<String, Object>> result;

        if (symbols == null || symbols.isBlank()) {
            long now = System.currentTimeMillis();
            if (cachedDefaultQuotes.isEmpty()) {
                Map<String, Map<String, Object>> fresh = fetchAllLiveQuotes(DEFAULT_SYMBOLS);
                if (!fresh.isEmpty()) {
                    cachedDefaultQuotes = new ConcurrentHashMap<>(fresh);
                    lastCacheEpochMs = now;
                }
            } else if ((now - lastCacheEpochMs) > CACHE_TTL_MS) {
                refreshDefaultQuotesAsync(true);
            }
            result = cachedDefaultQuotes;
        } else {
            List<String> requested = new ArrayList<>();
            for (String raw : symbols.split(",")) {
                String clean = raw.trim().toUpperCase();
                if (!clean.isEmpty()) requested.add(clean);
            }
            trackWatchSymbols(requested);
            Map<String, Map<String, Object>> fastMap = new LinkedHashMap<>();
            List<String> toFetch = new ArrayList<>();
            long latestEpoch = Math.max(lastPriorityCacheEpochMs, lastCacheEpochMs);
            boolean nseOpen = com.py.utils.IndianMarketHours.isNseOpenNow();
            boolean mcxOpen = com.py.utils.IndianMarketHours.isMcxOpenNow();
            boolean cacheWarm = (System.currentTimeMillis() - latestEpoch) < PRIORITY_CACHE_TTL_MS;
            for (String sym : requested) {
                Map<String, Object> c = cachedDefaultQuotes.get(sym);
                boolean symOpen = isMcxCommoditySymbol(sym) ? mcxOpen : nseOpen;
                if (c != null && (cacheWarm || !symOpen)) {
                    fastMap.put(sym, c);
                } else {
                    toFetch.add(sym);
                }
            }
            if (!toFetch.isEmpty()) {
                Map<String, Map<String, Object>> liveFetched = fetchAllLiveQuotes(toFetch);
                if (!liveFetched.isEmpty()) {
                    cachedDefaultQuotes.putAll(liveFetched);
                    lastPriorityCacheEpochMs = System.currentTimeMillis();
                }
                fastMap.putAll(liveFetched);
            }
            result = fastMap;
        }

        Map<String, Object> body = new LinkedHashMap<>();
        body.put("status", "SUCCESS");
        body.put("source", com.py.utils.IndianMarketHours.isAnyMarketOpenNow() ? lastSource : "MARKET_CLOSED_SNAPSHOT");
        body.putAll(com.py.utils.IndianMarketHours.buildStatusPayload());
        body.put("updatedAt", System.currentTimeMillis());
        body.put("count", result.size());
        body.put("data", result);
        return ResponseEntity.ok(body);
    }

    @GetMapping("/recommendations")
    public ResponseEntity<Map<String, Object>> getMarketRecommendations(
            @RequestParam(defaultValue = "false") boolean refresh,
            @RequestParam(defaultValue = "false") boolean forceRebuild,
            @RequestParam(defaultValue = "16") int limit,
            @RequestParam(defaultValue = "ALL") String category) {
        long now = System.currentTimeMillis();
        int safeLimit = Math.max(4, Math.min(limit, 36));
        String normCat = com.py.service.MarketRecommendationService.normalizeCategory(category);
        String todayIst = LocalDate.now(IST).toString();

        // Ensure fresh live quotes so CMP updates continuously while morning BUY/SELL/SL/Target stay locked
        if (now - lastCacheEpochMs > CACHE_TTL_MS || cachedDefaultQuotes.isEmpty() || refresh) {
            Map<String, Map<String, Object>> freshQuotes = fetchAllLiveQuotes(DEFAULT_SYMBOLS);
            if (!freshQuotes.isEmpty()) {
                cachedDefaultQuotes = freshQuotes;
                lastCacheEpochMs = now;
            }
        }
        Map<String, Map<String, Object>> liveQuotes = cachedDefaultQuotes;

        // Once-per-IST-day morning lock: never rotate stocks or change Buy/Sell/SL/Target levels mid-day
        Map<String, Object> cachedCat = cachedRecommendationsByCategory.get(normCat);
        String cachedDate = cachedRecommendationsDateByCategory.get(normCat);
        boolean hasValidDailyCache = cachedCat != null
                && todayIst.equals(cachedDate)
                && cachedCat.get("items") instanceof List<?> cachedItems
                && !cachedItems.isEmpty();

        if (!forceRebuild && hasValidDailyCache) {
            return ResponseEntity.ok(overlayLivePricesOnRecommendations(cachedCat, liveQuotes));
        }

        var engine = recommendationService != null
                ? recommendationService
                : new com.py.service.MarketRecommendationService();
        var regime = engine.computeMarketRegime(liveQuotes);
        List<String> dynamicCandidates = engine.selectDynamicCandidates(liveQuotes, regime, 28, normCat);

        CompletableFuture<Map<String, Object>> niftyFut = CompletableFuture.supplyAsync(
                () -> analyzeWithCandles(engine, "NIFTY", "NIFTY 50 Index", liveQuotes.get("NIFTY"), regime, "Intraday Index", "INTRADAY"),
                executor);
        CompletableFuture<Map<String, Object>> bankFut = CompletableFuture.supplyAsync(
                () -> analyzeWithCandles(engine, "BANKNIFTY", "BANK NIFTY Index", liveQuotes.get("BANKNIFTY"), regime, "Intraday Index", "INTRADAY"),
                executor);

        List<CompletableFuture<Map<String, Object>>> stockFuts = dynamicCandidates.stream()
                .map(sym -> CompletableFuture.supplyAsync(
                        () -> analyzeWithCandles(engine, sym, sym, liveQuotes.get(sym), regime, "Intraday / Swing", normCat),
                        executor))
                .toList();

        Map<String, Object> niftyPlan = joinQuietly(niftyFut, null);
        Map<String, Object> bankPlan = joinQuietly(bankFut, null);
        List<Map<String, Object>> scored = new ArrayList<>();
        for (CompletableFuture<Map<String, Object>> f : stockFuts) {
            Map<String, Object> item = joinQuietly(f, null);
            if (item != null) scored.add(item);
        }

        List<Map<String, Object>> bestPicks = engine.rankAndSelectBest(scored, safeLimit);

        String lockedLabel = ZonedDateTime.now(IST).format(DateTimeFormatter.ofPattern("dd MMM yyyy, hh:mm a")) + " IST";
        Map<String, Object> payload = new LinkedHashMap<>();
        payload.put("status", "SUCCESS");
        payload.put("category", normCat);
        payload.put("source", lastSource);
        payload.put("lockedDateIst", todayIst);
        payload.put("lockedAtIst", lockedLabel);
        payload.put("dailyLocked", true);
        payload.put("updatedAt", System.currentTimeMillis());
        payload.put("scannedUniverseCount", liveQuotes.size());
        payload.put("candidatesAnalyzed", dynamicCandidates.size());
        payload.put("regime", regime.toMap());
        payload.put("niftyPlan", niftyPlan);
        payload.put("bankNiftyPlan", bankPlan);
        payload.put("items", bestPicks);

        if (!bestPicks.isEmpty()) {
            cachedRecommendationsByCategory.put(normCat, payload);
            cachedRecommendationsDateByCategory.put(normCat, todayIst);
        }
        return ResponseEntity.ok(payload);
    }

    private Map<String, Object> analyzeWithCandles(
            com.py.service.MarketRecommendationService engine,
            String symbol,
            String displayName,
            Map<String, Object> quote,
            com.py.service.MarketRecommendationService.MarketRegime regime,
            String horizon,
            String category) {
        List<Map<String, Object>> c15m = fetchCandlesInternal(symbol, "NSE", "15m", null, 80);
        List<Map<String, Object>> c1d = fetchCandlesInternal(symbol, "NSE", "1D", null, 100);
        return engine.analyzeCandidate(symbol, displayName, quote, c15m, c1d, regime, horizon, category);
    }

    private Map<String, Object> overlayLivePricesOnRecommendations(
            Map<String, Object> cached,
            Map<String, Map<String, Object>> liveQuotes) {
        if (liveQuotes == null || liveQuotes.isEmpty()) return cached;
        Map<String, Object> copy = new LinkedHashMap<>(cached);
        copy.put("updatedAt", System.currentTimeMillis());
        if (cached.get("niftyPlan") instanceof Map<?, ?> nMap) {
            copy.put("niftyPlan", overlaySingleRecQuote(nMap, liveQuotes));
        }
        if (cached.get("bankNiftyPlan") instanceof Map<?, ?> bMap) {
            copy.put("bankNiftyPlan", overlaySingleRecQuote(bMap, liveQuotes));
        }
        Object rawItems = cached.get("items");
        if (rawItems instanceof List<?> list) {
            List<Map<String, Object>> updated = new ArrayList<>(list.size());
            for (Object obj : list) {
                if (obj instanceof Map<?, ?> m) {
                    updated.add(overlaySingleRecQuote(m, liveQuotes));
                }
            }
            copy.put("items", updated);
        }
        return copy;
    }

    @SuppressWarnings("unchecked")
    private Map<String, Object> overlaySingleRecQuote(Map<?, ?> raw, Map<String, Map<String, Object>> liveQuotes) {
        Map<String, Object> item = new LinkedHashMap<>((Map<String, Object>) raw);
        String sym = String.valueOf(item.getOrDefault("symbol", ""));
        Map<String, Object> q = liveQuotes.get(sym);
        if (q != null && q.get("ltp") instanceof Number n && n.doubleValue() > 0) {
            item.put("ltp", round2(n.doubleValue()));
            if (q.get("changePct") instanceof Number cp) {
                item.put("changePct", round2(cp.doubleValue()));
            }
        }
        return item;
    }

    private <T> T joinQuietly(CompletableFuture<T> fut, T fallback) {
        try {
            return fut.get(6, TimeUnit.SECONDS);
        } catch (Exception e) {
            return fallback;
        }
    }

    @GetMapping("/commodities")
    public ResponseEntity<Map<String, Object>> getLiveCommodities() {
        long now = System.currentTimeMillis();
        String commSource = "ANGELONE_LIVE_MCX";
        if (cachedCommodityQuotes.isEmpty()) {
            Map<String, Map<String, Object>> fresh = fetchMcxCommoditiesLive();
            if (!fresh.isEmpty()) {
                cachedCommodityQuotes = new ConcurrentHashMap<>(fresh);
                lastCommodityCacheMs = now;
            } else {
                Map<String, Map<String, Object>> liveGlobal = fetchLiveCommoditiesFromYahoo();
                if (!liveGlobal.isEmpty()) {
                    cachedCommodityQuotes = new ConcurrentHashMap<>(liveGlobal);
                    lastCommodityCacheMs = now;
                    commSource = "YAHOO_LIVE_COMMODITY_INR";
                }
            }
        } else if (com.py.utils.IndianMarketHours.isMcxOpenNow() && (now - lastCommodityCacheMs) > COMMODITY_CACHE_TTL_MS) {
            refreshCommoditiesAsync();
        }
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("status", "SUCCESS");
        body.put("source", cachedCommodityQuotes.isEmpty() ? "UNAVAILABLE" : (com.py.utils.IndianMarketHours.isMcxOpenNow() ? commSource : "MCX_CLOSED_SNAPSHOT"));
        body.putAll(com.py.utils.IndianMarketHours.buildStatusPayload());
        body.put("updatedAt", System.currentTimeMillis());
        body.put("count", cachedCommodityQuotes.size());
        body.put("data", cachedCommodityQuotes);
        return ResponseEntity.ok(body);
    }

    private double[] fetchYahooCommodityMeta(String ticker) {
        try {
            String url = "https://query1.finance.yahoo.com/v8/finance/chart/"
                    + URLEncoder.encode(ticker, StandardCharsets.UTF_8)
                    + "?interval=1d&range=2d";
            HttpRequest req = HttpRequest.newBuilder()
                    .uri(URI.create(url))
                    .header("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36")
                    .timeout(Duration.ofSeconds(4))
                    .GET()
                    .build();
            HttpResponse<String> resp = httpClient.send(req, HttpResponse.BodyHandlers.ofString());
            if (resp.statusCode() != 200 || resp.body() == null) return null;
            JSONObject json = new JSONObject(resp.body());
            JSONArray results = json.getJSONObject("chart").getJSONArray("result");
            if (results.length() == 0) return null;
            JSONObject meta = results.getJSONObject(0).getJSONObject("meta");
            double price = meta.optDouble("regularMarketPrice", 0.0);
            double prev = meta.optDouble("chartPreviousClose", meta.optDouble("previousClose", price));
            double high = meta.optDouble("regularMarketDayHigh", Math.max(price, prev));
            double low = meta.optDouble("regularMarketDayLow", Math.min(price, prev));
            long vol = meta.optLong("regularMarketVolume", 0L);
            if (price <= 0) return null;
            return new double[]{price, prev, high, low, (double) vol};
        } catch (Exception e) {
            return null;
        }
    }

    private Map<String, Map<String, Object>> fetchLiveCommoditiesFromYahoo() {
        Map<String, Map<String, Object>> map = new LinkedHashMap<>();
        try {
            Map<String, CompletableFuture<double[]>> futures = new LinkedHashMap<>();
            for (String t : List.of("INR=X", "CL=F", "NG=F", "GC=F", "SI=F", "HG=F", "ALI=F")) {
                futures.put(t, CompletableFuture.supplyAsync(() -> fetchYahooCommodityMeta(t), executor));
            }
            Map<String, double[]> raw = new HashMap<>();
            for (Map.Entry<String, CompletableFuture<double[]>> e : futures.entrySet()) {
                try {
                    double[] v = e.getValue().get(5, TimeUnit.SECONDS);
                    if (v != null) raw.put(e.getKey(), v);
                } catch (Exception ignored) {}
            }

            double usdInr = raw.containsKey("INR=X") ? raw.get("INR=X")[0] : 0.0;
            if (usdInr <= 0) return map;

            // Convert international commodity futures directly to live INR MCX-equivalent rates
            if (raw.containsKey("CL=F")) {
                double[] v = raw.get("CL=F");
                putLiveCommEntry(map, "CRUDEOIL", "CRUDEOIL (LIVE)", v[0] * usdInr, v[1] * usdInr, v[2] * usdInr, v[3] * usdInr, (long) v[4]);
                putLiveCommEntry(map, "CRUDEOILM", "CRUDEOILM (LIVE)", v[0] * usdInr, v[1] * usdInr, v[2] * usdInr, v[3] * usdInr, (long) v[4]);
            }
            if (raw.containsKey("NG=F")) {
                double[] v = raw.get("NG=F");
                putLiveCommEntry(map, "NATURALGAS", "NATURALGAS (LIVE)", v[0] * usdInr, v[1] * usdInr, v[2] * usdInr, v[3] * usdInr, (long) v[4]);
                putLiveCommEntry(map, "NATGASMINI", "NATGASMINI (LIVE)", v[0] * usdInr, v[1] * usdInr, v[2] * usdInr, v[3] * usdInr, (long) v[4]);
            }
            if (raw.containsKey("GC=F")) {
                double[] v = raw.get("GC=F");
                double f10g = (10.0 / 31.1034768) * usdInr;
                putLiveCommEntry(map, "GOLD", "GOLD (LIVE)", v[0] * f10g, v[1] * f10g, v[2] * f10g, v[3] * f10g, (long) v[4]);
                putLiveCommEntry(map, "GOLDM", "GOLDM (LIVE)", v[0] * f10g, v[1] * f10g, v[2] * f10g, v[3] * f10g, (long) v[4]);
                putLiveCommEntry(map, "GOLDPETAL", "GOLDPETAL (LIVE)", (v[0] * f10g) / 10.0, (v[1] * f10g) / 10.0, (v[2] * f10g) / 10.0, (v[3] * f10g) / 10.0, (long) v[4]);
                putLiveCommEntry(map, "GOLDGUINEA", "GOLDGUINEA (LIVE)", (v[0] * f10g) * 0.8, (v[1] * f10g) * 0.8, (v[2] * f10g) * 0.8, (v[3] * f10g) * 0.8, (long) v[4]);
            }
            if (raw.containsKey("SI=F")) {
                double[] v = raw.get("SI=F");
                double f1kg = (1000.0 / 31.1034768) * usdInr;
                putLiveCommEntry(map, "SILVER", "SILVER (LIVE)", v[0] * f1kg, v[1] * f1kg, v[2] * f1kg, v[3] * f1kg, (long) v[4]);
                putLiveCommEntry(map, "SILVERM", "SILVERM (LIVE)", v[0] * f1kg, v[1] * f1kg, v[2] * f1kg, v[3] * f1kg, (long) v[4]);
                putLiveCommEntry(map, "SILVERMIC", "SILVERMIC (LIVE)", v[0] * f1kg, v[1] * f1kg, v[2] * f1kg, v[3] * f1kg, (long) v[4]);
            }
            if (raw.containsKey("HG=F")) {
                double[] v = raw.get("HG=F");
                double f1kg = 2.20462 * usdInr;
                putLiveCommEntry(map, "COPPER", "COPPER (LIVE)", v[0] * f1kg, v[1] * f1kg, v[2] * f1kg, v[3] * f1kg, (long) v[4]);
            }
            if (raw.containsKey("ALI=F")) {
                double[] v = raw.get("ALI=F");
                double f1kg = (usdInr / 1000.0);
                putLiveCommEntry(map, "ALUMINIUM", "ALUMINIUM (LIVE)", v[0] * f1kg, v[1] * f1kg, v[2] * f1kg, v[3] * f1kg, (long) v[4]);
            }
        } catch (Exception e) {
            log.debug("Yahoo commodity fallback skipped: {}", e.getMessage());
        }
        return map;
    }

    private void putLiveCommEntry(Map<String, Map<String, Object>> map, String key, String ts,
                                  double ltp, double prev, double high, double low, long vol) {
        double chg = ltp - prev;
        double pct = prev > 0 ? (chg / prev) * 100.0 : 0.0;
        Map<String, Object> q = new LinkedHashMap<>();
        q.put("symbol", key);
        q.put("tradingSymbol", ts);
        q.put("ltp", round2(ltp));
        q.put("prevClose", round2(prev));
        q.put("change", round2(chg));
        q.put("changePct", round2(pct));
        q.put("high", round2(high));
        q.put("low", round2(low));
        q.put("volume", vol);
        q.put("oi", 0L);
        map.put(key, q);
    }

    @GetMapping("/option-chain")
    public ResponseEntity<Map<String, Object>> getLiveOptionChain(
            @RequestParam(defaultValue = "NIFTY") String underlying) {
        String sym = underlying.trim().toUpperCase();
        long now = System.currentTimeMillis();
        Long lastTs = optionChainResponseCacheTime.get(sym);
        if (lastTs != null && (now - lastTs) < 2000L && optionChainResponseCache.containsKey(sym)) {
            return ResponseEntity.ok(optionChainResponseCache.get(sym));
        }

        Map<String, Object> response = buildLiveOptionChain(sym);
        if ("SUCCESS".equals(response.get("status"))) {
            optionChainResponseCache.put(sym, response);
            optionChainResponseCacheTime.put(sym, now);
        }
        return ResponseEntity.ok(response);
    }

    private Map<String, Map<String, Object>> fetchMcxCommoditiesLive() {
        Map<String, Map<String, Object>> out = new LinkedHashMap<>();
        PyBrokerAccountEntity angelAcc = findActiveAngelOneAccount(null);
        if (angelAcc == null || apiRequestHandler == null || routes == null) {
            return out;
        }
        String apiKey = angelAcc.getSecret().getApiKey();
        String accessToken = getFreshToken(angelAcc);
        if (accessToken == null || accessToken.isBlank()) {
            return out;
        }

        // Prefer instant nearest-expiry resolution from Angel One official OpenAPIScripMaster
        if (scripMasterService != null) {
            for (String comm : DEFAULT_COMMODITIES) {
                AngelOneScripMasterService.ScripEntry entry = scripMasterService.findNearestFuture("MCX", comm);
                if (entry != null) {
                    mcxTokenCache.put(comm, new String[]{entry.token, entry.symbol});
                }
            }
        }

        long now = System.currentTimeMillis();
        boolean cacheStale = (now - lastMcxTokenResolveMs) > 21_600_000L;
        if ((mcxTokenCache.size() < 10 || cacheStale) && !mcxWarmupRunning) {
            mcxWarmupRunning = true;
            // Resolve top 4 commodities immediately if cache is empty, then resolve the rest in background
            List<String> priority = List.of("CRUDEOIL", "GOLD", "SILVER", "NATURALGAS");
            if (mcxTokenCache.isEmpty()) {
                for (String comm : priority) {
                    resolveMcxSymbol(apiKey, accessToken, comm);
                }
            }
            CompletableFuture.runAsync(() -> {
                try {
                    for (String comm : DEFAULT_COMMODITIES) {
                        if (!mcxTokenCache.containsKey(comm) || cacheStale) {
                            resolveMcxSymbol(apiKey, accessToken, comm);
                        }
                    }
                    if (!mcxTokenCache.isEmpty()) {
                        lastMcxTokenResolveMs = System.currentTimeMillis();
                    }
                } finally {
                    mcxWarmupRunning = false;
                }
            }, executor);
        }

        if (mcxTokenCache.isEmpty()) {
            return out;
        }

        try {
            Map<String, String> tokenToComm = new HashMap<>();
            Map<String, String> tokenToTs = new HashMap<>();
            JSONArray mcxTokens = new JSONArray();
            for (Map.Entry<String, String[]> e : mcxTokenCache.entrySet()) {
                String tok = e.getValue()[0];
                tokenToComm.put(tok, e.getKey());
                tokenToTs.put(tok, e.getValue()[1]);
                mcxTokens.put(tok);
            }

            JSONObject exchangeTokens = new JSONObject();
            exchangeTokens.put("MCX", mcxTokens);

            JSONObject payload = new JSONObject();
            payload.put("mode", "FULL");
            payload.put("exchangeTokens", exchangeTokens);

            JSONObject resp = apiRequestHandler.postRequest(
                    apiKey, routes.get("api.market.data"), payload, accessToken);
            if (resp == null || !resp.optBoolean("status", false)) {
                return out;
            }
            JSONObject data = resp.optJSONObject("data");
            JSONArray fetched = data != null ? data.optJSONArray("fetched") : null;
            if (fetched == null) return out;

            for (int i = 0; i < fetched.length(); i++) {
                JSONObject item = fetched.optJSONObject(i);
                if (item == null) continue;
                String tok = item.optString("symbolToken", "");
                String comm = tokenToComm.get(tok);
                if (comm == null) continue;
                double ltp = item.optDouble("ltp", 0.0);
                if (ltp <= 0.0) continue;
                double close = item.optDouble("close", ltp);
                double change = ltp - close;
                double changePct = close > 0 ? (change / close) * 100.0 : 0.0;

                Map<String, Object> q = new LinkedHashMap<>();
                q.put("symbol", comm);
                q.put("tradingSymbol", tokenToTs.getOrDefault(tok, comm));
                q.put("ltp", round2(ltp));
                q.put("prevClose", round2(close));
                q.put("change", round2(change));
                q.put("changePct", round2(changePct));
                q.put("high", round2(item.optDouble("high", ltp)));
                q.put("low", round2(item.optDouble("low", ltp)));
                q.put("volume", item.optLong("tradeVolume", 0L));
                q.put("oi", item.optLong("opnInterest", 0L));
                out.put(comm, q);
            }
        } catch (Throwable e) {
            log.debug("AngelOne MCX batch quote skipped: {}", e.getMessage());
        }
        return out;
    }

    private static final DateTimeFormatter ANGEL_EXPIRY_FMT = new DateTimeFormatterBuilder()
            .parseCaseInsensitive()
            .appendPattern("ddMMMyy")
            .toFormatter(Locale.ENGLISH);

    private void resolveMcxSymbol(String apiKey, String accessToken, String comm) {
        JSONArray arr = angelSearchScrip(apiKey, accessToken, "MCX", comm);
        if (arr == null || arr.length() == 0) return;
        JSONObject best = null;
        LocalDate bestExpiry = null;
        LocalDate today = LocalDate.now();
        Pattern pat = Pattern.compile("^" + Pattern.quote(comm) + "(\\d{2}[A-Z]{3}\\d{2})FUT$");

        for (int i = 0; i < arr.length(); i++) {
            JSONObject item = arr.optJSONObject(i);
            if (item == null) continue;
            String ts = item.optString("tradingsymbol", "").toUpperCase();
            Matcher m = pat.matcher(ts);
            if (m.matches()) {
                try {
                    LocalDate exp = LocalDate.parse(m.group(1), ANGEL_EXPIRY_FMT);
                    if (!exp.isBefore(today) && (bestExpiry == null || exp.isBefore(bestExpiry))) {
                        bestExpiry = exp;
                        best = item;
                    }
                } catch (Exception ignored) {
                    if (best == null) best = item;
                }
            }
        }
        if (best != null) {
            String tok = best.optString("symboltoken", "");
            String ts = best.optString("tradingsymbol", "");
            if (!tok.isBlank()) {
                mcxTokenCache.put(comm, new String[]{tok, ts});
            }
        }
    }

    @SuppressWarnings("unchecked")
    private Map<String, Object> buildLiveOptionChain(String underlying) {
        Map<String, Object> out = new LinkedHashMap<>();
        PyBrokerAccountEntity angelAcc = findActiveAngelOneAccount(null);
        if (angelAcc == null || apiRequestHandler == null || routes == null) {
            return fetchLiveOptionChainFromGroww(underlying);
        }
        String apiKey = angelAcc.getSecret().getApiKey();
        String accessToken = getFreshToken(angelAcc);
        if (accessToken == null || accessToken.isBlank()) {
            return fetchLiveOptionChainFromGroww(underlying);
        }

        // 1. Get live spot price (NSE/BSE indices/stocks OR MCX commodities)
        boolean isMcxUnderlying = DEFAULT_COMMODITIES.contains(underlying)
                || underlying.startsWith("CRUDE")
                || underlying.startsWith("GOLD")
                || underlying.startsWith("SILVER")
                || underlying.startsWith("NATURALGAS")
                || underlying.startsWith("COPPER")
                || underlying.startsWith("ZINC");
        Map<String, Object> spotQuote = null;
        if (!isMcxUnderlying) {
            Map<String, Map<String, Object>> spotMap = fetchAllLiveQuotes(List.of(underlying));
            spotQuote = spotMap.get(underlying);
        }
        if (spotQuote == null && isMcxUnderlying) {
            if (cachedCommodityQuotes.isEmpty() || (System.currentTimeMillis() - lastCommodityCacheMs > CACHE_TTL_MS)) {
                Map<String, Map<String, Object>> mcxFresh = fetchMcxCommoditiesLive();
                if (!mcxFresh.isEmpty()) cachedCommodityQuotes.putAll(mcxFresh);
            }
            spotQuote = cachedCommodityQuotes.get(underlying);
            if (spotQuote == null) {
                Map<String, Map<String, Object>> yMcx = fetchLiveCommoditiesFromYahoo();
                spotQuote = yMcx.get(underlying);
            }
        }
        if (spotQuote == null) {
            return fetchLiveOptionChainFromGroww(underlying);
        }
        double spot = ((Number) spotQuote.get("ltp")).doubleValue();
        double spotChange = ((Number) spotQuote.getOrDefault("change", 0.0)).doubleValue();
        double spotChangePct = ((Number) spotQuote.getOrDefault("changePct", 0.0)).doubleValue();

        String exchange = isMcxUnderlying
                ? "MCX"
                : (("SENSEX".equals(underlying) || "BANKEX".equals(underlying)) ? "BFO" : "NFO");
        double step = switch (underlying) {
            case "BANKNIFTY", "SENSEX", "BANKEX" -> 100.0;
            case "MIDCPNIFTY" -> 25.0;
            case "NIFTY", "FINNIFTY", "CRUDEOIL", "CRUDEOILM" -> 50.0;
            case "GOLD", "GOLDM", "SILVER" -> 500.0;
            case "NATURALGAS" -> 5.0;
            default -> spot > 3000 ? 50.0 : (spot > 1000 ? 20.0 : (spot > 500 ? 10.0 : 5.0));
        };
        double atm = Math.round(spot / step) * step;
        int lotSize = switch (underlying) {
            case "NIFTY" -> 65;
            case "BANKNIFTY" -> 30;
            case "FINNIFTY" -> 60;
            case "MIDCPNIFTY" -> 120;
            case "SENSEX" -> 20;
            case "CRUDEOIL" -> 100;
            case "NATURALGAS" -> 1250;
            case "GOLD" -> 100;
            case "SILVER" -> 30;
            default -> 1;
        };

        Map<Integer, String[]> ceTokens = new LinkedHashMap<>();
        Map<Integer, String[]> peTokens = new LinkedHashMap<>();
        String expiry = "";

        // 1. Instant O(1) lookup from Angel One official OpenAPIScripMaster (exact nearest expiry, zero rate limit!)
        if (scripMasterService != null) {
            Map<String, Object> masterChain = scripMasterService.getNearestExpiryOptionChainEntries(underlying, spot, step, 7);
            if (!masterChain.isEmpty()) {
                expiry = String.valueOf(masterChain.getOrDefault("expiry", ""));
                lotSize = ((Number) masterChain.getOrDefault("lotSize", lotSize)).intValue();
                exchange = String.valueOf(masterChain.getOrDefault("exchange", exchange));
                Map<Integer, AngelOneScripMasterService.ScripEntry> ceMap =
                        (Map<Integer, AngelOneScripMasterService.ScripEntry>) masterChain.get("ceMap");
                Map<Integer, AngelOneScripMasterService.ScripEntry> peMap =
                        (Map<Integer, AngelOneScripMasterService.ScripEntry>) masterChain.get("peMap");
                if (ceMap != null) {
                    ceMap.forEach((k, v) -> ceTokens.put(k, new String[]{v.token, v.symbol}));
                }
                if (peMap != null) {
                    peMap.forEach((k, v) -> peTokens.put(k, new String[]{v.token, v.symbol}));
                }
            }
        }

        if (ceTokens.isEmpty() && peTokens.isEmpty()) {
            return fetchLiveOptionChainFromGroww(underlying);
        }

        JSONArray allTokens = new JSONArray();
        for (String[] pair : ceTokens.values()) allTokens.put(pair[0]);
        for (String[] pair : peTokens.values()) allTokens.put(pair[0]);

        Map<String, JSONObject> liveByToken = new HashMap<>();
        try {
            JSONObject exTokens = new JSONObject();
            exTokens.put(exchange, allTokens);
            JSONObject payload = new JSONObject();
            payload.put("mode", "FULL");
            payload.put("exchangeTokens", exTokens);

            JSONObject resp = apiRequestHandler.postRequest(
                    apiKey, routes.get("api.market.data"), payload, accessToken);
            JSONObject data = resp != null ? resp.optJSONObject("data") : null;
            JSONArray fetched = data != null ? data.optJSONArray("fetched") : null;
            if (fetched != null) {
                for (int i = 0; i < fetched.length(); i++) {
                    JSONObject item = fetched.optJSONObject(i);
                    if (item != null) {
                        liveByToken.put(item.optString("symbolToken", ""), item);
                    }
                }
            }
        } catch (Throwable e) {
            log.debug("Option chain batch quote failed for {}: {}", underlying, e.getMessage());
        }

        List<Map<String, Object>> strikes = new ArrayList<>();
        for (int offset = -7; offset <= 7; offset++) {
            int strikeInt = (int) (atm + (offset * step));
            String[] cePair = ceTokens.get(strikeInt);
            String[] pePair = peTokens.get(strikeInt);
            JSONObject ceLive = cePair != null ? liveByToken.get(cePair[0]) : null;
            JSONObject peLive = pePair != null ? liveByToken.get(pePair[0]) : null;
            if (ceLive == null && peLive == null) continue;

            double ceLtp = ceLive != null ? ceLive.optDouble("ltp", 0.0) : 0.0;
            double ceClose = ceLive != null ? ceLive.optDouble("close", ceLtp) : ceLtp;
            double ceChg = ceLtp - ceClose;
            double ceChgPct = ceClose > 0 ? (ceChg / ceClose) * 100.0 : 0.0;
            long ceOi = ceLive != null ? ceLive.optLong("opnInterest", 0L) : 0L;
            long ceVol = ceLive != null ? ceLive.optLong("tradeVolume", 0L) : 0L;

            double peLtp = peLive != null ? peLive.optDouble("ltp", 0.0) : 0.0;
            double peClose = peLive != null ? peLive.optDouble("close", peLtp) : peLtp;
            double peChg = peLtp - peClose;
            double peChgPct = peClose > 0 ? (peChg / peClose) * 100.0 : 0.0;
            long peOi = peLive != null ? peLive.optLong("opnInterest", 0L) : 0L;
            long peVol = peLive != null ? peLive.optLong("tradeVolume", 0L) : 0L;

            Map<String, Object> row = new LinkedHashMap<>();
            row.put("strike", strikeInt);
            row.put("isAtm", offset == 0);
            row.put("callLtp", round2(ceLtp));
            row.put("callChange", round2(ceChg));
            row.put("callChangePct", round2(ceChgPct));
            row.put("callOi", round2(ceOi / 100000.0)); // in Lakhs
            row.put("callVolume", ceVol);
            row.put("callSymbol", cePair != null ? cePair[1] : (underlying + " " + strikeInt + " CE"));
            row.put("callToken", cePair != null ? cePair[0] : "");
            row.put("putLtp", round2(peLtp));
            row.put("putChange", round2(peChg));
            row.put("putChangePct", round2(peChgPct));
            row.put("putOi", round2(peOi / 100000.0)); // in Lakhs
            row.put("putVolume", peVol);
            row.put("putSymbol", pePair != null ? pePair[1] : (underlying + " " + strikeInt + " PE"));
            row.put("putToken", pePair != null ? pePair[0] : "");
            strikes.add(row);
        }

        if (strikes.isEmpty()) {
            return fetchLiveOptionChainFromGroww(underlying);
        }

        out.put("status", "SUCCESS");
        out.put("source", "ANGELONE_LIVE_" + exchange);
        out.put("underlying", underlying);
        out.put("exchange", exchange);
        out.put("expiry", expiry);
        out.put("lotSize", lotSize);
        out.put("spot", round2(spot));
        out.put("spotChange", round2(spotChange));
        out.put("spotChangePct", round2(spotChangePct));
        out.put("atm", (int) atm);
        out.put("strikes", strikes);
        out.put("updatedAt", System.currentTimeMillis());
        return out;
    }

    private Map<String, Object> fetchLiveOptionChainFromGroww(String underlying) {
        Map<String, Object> out = new LinkedHashMap<>();
        try {
            String slug = switch (underlying.toUpperCase().trim()) {
                case "NIFTY", "NIFTY50", "NIFTY 50" -> "nifty";
                case "BANKNIFTY", "BANK NIFTY" -> "nifty-bank";
                case "FINNIFTY", "FIN NIFTY" -> "finnifty";
                case "MIDCPNIFTY", "MIDCAP NIFTY" -> "nifty-midcap-select";
                case "SENSEX" -> "sensex";
                default -> underlying.toLowerCase().trim();
            };

            Map<String, Map<String, Object>> spotMap = fetchAllLiveQuotes(List.of(underlying));
            Map<String, Object> spotQuote = spotMap.get(underlying);
            double spot = spotQuote != null ? ((Number) spotQuote.get("ltp")).doubleValue() : 0.0;
            double spotChange = spotQuote != null ? ((Number) spotQuote.getOrDefault("change", 0.0)).doubleValue() : 0.0;
            double spotChangePct = spotQuote != null ? ((Number) spotQuote.getOrDefault("changePct", 0.0)).doubleValue() : 0.0;

            String url = "https://groww.in/v1/api/option_chain_service/v1/option_chain/" + URLEncoder.encode(slug, StandardCharsets.UTF_8);
            HttpRequest req = HttpRequest.newBuilder()
                    .uri(URI.create(url))
                    .header("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36")
                    .header("Accept", "application/json")
                    .timeout(Duration.ofSeconds(6))
                    .GET()
                    .build();
            HttpResponse<String> resp = httpClient.send(req, HttpResponse.BodyHandlers.ofString());
            if (resp.statusCode() != 200 || resp.body() == null || resp.body().isBlank()) {
                out.put("status", "UNAVAILABLE");
                return out;
            }

            JSONObject root = new JSONObject(resp.body());
            JSONObject oc = root.optJSONObject("optionChain");
            if (oc == null) {
                out.put("status", "UNAVAILABLE");
                return out;
            }
            JSONArray chains = oc.optJSONArray("optionChains");
            JSONObject expDto = oc.optJSONObject("expiryDetailsDto");
            String expiry = expDto != null ? expDto.optString("currentExpiry", "") : "";
            int lotSize = expDto != null ? expDto.optInt("expiryLotSize", 1) : 1;

            if (chains == null || chains.length() == 0) {
                out.put("status", "UNAVAILABLE");
                return out;
            }

            String exchange = ("SENSEX".equals(underlying) || "BANKEX".equals(underlying)) ? "BFO" : "NFO";
            double step = switch (underlying) {
                case "BANKNIFTY", "SENSEX", "BANKEX" -> 100.0;
                case "MIDCPNIFTY" -> 25.0;
                case "NIFTY", "FINNIFTY" -> 50.0;
                default -> spot > 3000 ? 50.0 : (spot > 1000 ? 20.0 : (spot > 500 ? 10.0 : 5.0));
            };

            if (spot <= 0) {
                // Estimate spot from mid strike where CE ~= PE if quote was unavailable
                double bestDiff = Double.MAX_VALUE;
                for (int i = 0; i < chains.length(); i++) {
                    JSONObject row = chains.optJSONObject(i);
                    if (row == null) continue;
                    JSONObject ce = row.optJSONObject("callOption");
                    JSONObject pe = row.optJSONObject("putOption");
                    if (ce != null && pe != null && ce.optDouble("ltp", 0) > 0 && pe.optDouble("ltp", 0) > 0) {
                        double d = Math.abs(ce.optDouble("ltp", 0) - pe.optDouble("ltp", 0));
                        if (d < bestDiff) {
                            bestDiff = d;
                            spot = row.optDouble("strikePrice", 0) / 100.0;
                        }
                    }
                }
            }

            double atm = Math.round(spot / step) * step;

            // Optional AngelOne scripMaster exact token mapping for order execution
            Map<Integer, AngelOneScripMasterService.ScripEntry> angelCe = Map.of();
            Map<Integer, AngelOneScripMasterService.ScripEntry> angelPe = Map.of();
            if (scripMasterService != null && spot > 0) {
                try {
                    Map<String, Object> mc = scripMasterService.getNearestExpiryOptionChainEntries(underlying, spot, step, 9);
                    if (mc != null && !mc.isEmpty()) {
                        Object ceObj = mc.get("ceMap");
                        Object peObj = mc.get("peMap");
                        if (ceObj instanceof Map) angelCe = (Map<Integer, AngelOneScripMasterService.ScripEntry>) ceObj;
                        if (peObj instanceof Map) angelPe = (Map<Integer, AngelOneScripMasterService.ScripEntry>) peObj;
                    }
                } catch (Exception ignored) {}
            }

            List<Map<String, Object>> strikes = new ArrayList<>();
            for (int i = 0; i < chains.length(); i++) {
                JSONObject item = chains.optJSONObject(i);
                if (item == null) continue;
                int strikeInt = (int) Math.round(item.optDouble("strikePrice", 0.0) / 100.0);
                if (strikeInt <= 0) continue;
                if (atm > 0 && Math.abs(strikeInt - atm) > (step * 9.5)) continue;

                JSONObject ce = item.optJSONObject("callOption");
                JSONObject pe = item.optJSONObject("putOption");
                if (ce == null && pe == null) continue;

                double ceLtp = ce != null ? ce.optDouble("ltp", 0.0) : 0.0;
                double ceChg = ce != null ? ce.optDouble("dayChange", 0.0) : 0.0;
                double ceChgPct = ce != null ? ce.optDouble("dayChangePerc", 0.0) : 0.0;
                long ceOi = ce != null ? ce.optLong("openInterest", 0L) : 0L;
                long ceVol = ce != null ? ce.optLong("volume", 0L) : 0L;
                if (ce != null && lotSize <= 1 && ce.optInt("marketLot", 0) > 1) {
                    lotSize = ce.optInt("marketLot", 1);
                }

                double peLtp = pe != null ? pe.optDouble("ltp", 0.0) : 0.0;
                double peChg = pe != null ? pe.optDouble("dayChange", 0.0) : 0.0;
                double peChgPct = pe != null ? pe.optDouble("dayChangePerc", 0.0) : 0.0;
                long peOi = pe != null ? pe.optLong("openInterest", 0L) : 0L;
                long peVol = pe != null ? pe.optLong("volume", 0L) : 0L;

                AngelOneScripMasterService.ScripEntry ace = angelCe.get(strikeInt);
                AngelOneScripMasterService.ScripEntry ape = angelPe.get(strikeInt);

                Map<String, Object> row = new LinkedHashMap<>();
                row.put("strike", strikeInt);
                row.put("isAtm", atm > 0 && Math.abs(strikeInt - atm) < (step * 0.5));
                row.put("callLtp", round2(ceLtp));
                row.put("callChange", round2(ceChg));
                row.put("callChangePct", round2(ceChgPct));
                row.put("callOi", round2(ceOi / 100000.0));
                row.put("callVolume", ceVol);
                row.put("callSymbol", ace != null ? ace.symbol : (underlying + " " + strikeInt + " CE"));
                row.put("callToken", ace != null ? ace.token : (ce != null ? ce.optString("token", "") : ""));
                row.put("putLtp", round2(peLtp));
                row.put("putChange", round2(peChg));
                row.put("putChangePct", round2(peChgPct));
                row.put("putOi", round2(peOi / 100000.0));
                row.put("putVolume", peVol);
                row.put("putSymbol", ape != null ? ape.symbol : (underlying + " " + strikeInt + " PE"));
                row.put("putToken", ape != null ? ape.token : (pe != null ? pe.optString("token", "") : ""));
                strikes.add(row);
            }

            out.put("status", strikes.isEmpty() ? "UNAVAILABLE" : "SUCCESS");
            out.put("source", "GROWW_LIVE_" + exchange);
            out.put("underlying", underlying);
            out.put("exchange", exchange);
            out.put("expiry", expiry);
            out.put("lotSize", lotSize);
            out.put("spot", round2(spot));
            out.put("spotChange", round2(spotChange));
            out.put("spotChangePct", round2(spotChangePct));
            out.put("atm", (int) atm);
            out.put("strikes", strikes);
            out.put("updatedAt", System.currentTimeMillis());
            return out;
        } catch (Exception e) {
            log.debug("Groww option chain fallback skipped for {}: {}", underlying, e.getMessage());
            out.put("status", "UNAVAILABLE");
            return out;
        }
    }

    @GetMapping("/candles")
    public ResponseEntity<Map<String, Object>> getLiveCandles(
            @RequestParam String symbol,
            @RequestParam(defaultValue = "NSE") String exchange,
            @RequestParam(defaultValue = "5m") String timeframe,
            @RequestParam(required = false) Long endMs,
            @RequestParam(defaultValue = "600") int limit) {
        Map<String, Object> body = new LinkedHashMap<>();
        String rawClean = symbol != null ? symbol.trim().toUpperCase()
                .replace("-EQ", "")
                .replace(" EQ", "")
                .replace("NIFTY 50", "NIFTY")
                .replace("NIFTY-50", "NIFTY")
                .replace("BANK NIFTY", "BANKNIFTY")
                .replace(" ", "") : "";
        boolean isMcx = "MCX".equalsIgnoreCase(exchange) || isMcxCommoditySymbol(rawClean);
        String clean = isMcx ? normalizeMcxSymbol(rawClean) : rawClean;
        String resolvedEx = isMcx ? "MCX" : ("BSE".equalsIgnoreCase(exchange) || "SENSEX".equals(clean) || "BANKEX".equals(clean) ? "BSE" : "NSE");
        List<Map<String, Object>> candles = fetchCandlesInternal(clean, resolvedEx, timeframe, endMs, limit);
        body.put("status", candles.isEmpty() ? "UNAVAILABLE" : "SUCCESS");
        body.put("symbol", clean);
        body.put("exchange", resolvedEx);
        body.put("timeframe", timeframe);
        body.put("candles", candles);
        return ResponseEntity.ok(body);
    }

    private double resolveMcxInrScale(String cleanComm, String yfTicker) {
        if (cachedCommodityQuotes.isEmpty()) {
            Map<String, Map<String, Object>> fresh = fetchMcxCommoditiesLive();
            if (!fresh.isEmpty()) {
                cachedCommodityQuotes = new ConcurrentHashMap<>(fresh);
                lastCommodityCacheMs = System.currentTimeMillis();
            }
        }
        Map<String, Object> cached = cachedCommodityQuotes.get(cleanComm);
        double cachedInr = cached != null ? parseDoubleSafe(cached.get("ltp")) : 0.0;
        if (cachedInr > 0 && yfTicker != null && !yfTicker.isBlank()) {
            double[] yfLatest = fetchYahooCommodityMeta(yfTicker);
            if (yfLatest != null && yfLatest[0] > 0) {
                return cachedInr / yfLatest[0];
            }
        }

        double usdInr = 86.5;
        try {
            double[] fx = fetchYahooCommodityMeta("INR=X");
            if (fx != null && fx[0] > 40.0) {
                usdInr = fx[0];
            }
        } catch (Exception ignored) {}
        return switch (cleanComm) {
            case "GOLD", "GOLDM" -> (10.0 / 31.1034768) * usdInr;
            case "GOLDPETAL" -> ((10.0 / 31.1034768) * usdInr) / 10.0;
            case "GOLDGUINEA" -> ((10.0 / 31.1034768) * usdInr) * 0.8;
            case "SILVER", "SILVERM", "SILVERMIC" -> (1000.0 / 31.1034768) * usdInr;
            case "COPPER" -> 2.20462 * usdInr;
            case "ALUMINIUM" -> usdInr / 1000.0;
            case "CRUDEOIL", "CRUDEOILM", "NATURALGAS", "NATGASMINI" -> usdInr;
            default -> usdInr;
        };
    }

    private List<Map<String, Object>> fetchCandlesInternal(
            String symbol, String exchange, String timeframe, Long endMs, int limit) {
        List<Map<String, Object>> candles = new ArrayList<>();
        try {
            String rawClean = symbol.trim().toUpperCase()
                    .replace("-EQ", "")
                    .replace(" EQ", "")
                    .replace("NIFTY 50", "NIFTY")
                    .replace("NIFTY-50", "NIFTY")
                    .replace("BANK NIFTY", "BANKNIFTY")
                    .replace(" ", "");
            boolean isMcx = "MCX".equalsIgnoreCase(exchange) || isMcxCommoditySymbol(rawClean);
            String clean = isMcx ? normalizeMcxSymbol(rawClean) : rawClean;
            String growwSym = switch (clean) {
                case "REC" -> "RECLTD";
                case "TATAMOTORS" -> "TMPV";
                case "ZOMATO" -> "ETERNAL";
                default -> clean;
            };
            String ex = isMcx ? "MCX" : ("BSE".equalsIgnoreCase(exchange) || "SENSEX".equals(clean) || "BANKEX".equals(clean) ? "BSE" : "NSE");
            int mins = switch (timeframe.trim()) {
                case "1m" -> 1;
                case "15m" -> 15;
                case "1h", "60m" -> 60;
                case "1D", "1d" -> 1440;
                default -> 5;
            };
            int safeLimit = Math.max(50, Math.min(limit, 2500));
            long effectiveEndMs = (endMs != null && endMs > 0) ? endMs : System.currentTimeMillis();
            long lookbackDays = mins >= 1440 ? 5475L : (mins >= 60 ? 700L : (mins >= 15 ? 58L : (mins >= 5 ? 55L : 18L)));
            long startMs = effectiveEndMs - (lookbackDays * 86_400_000L);

            long nowMs = System.currentTimeMillis();
            if (!"MCX".equals(ex) && nowMs >= growwBlockedUntilMs) {
                String url = "https://groww.in/v1/api/charting_service/v2/chart/delayed/exchange/"
                        + ex + "/segment/CASH/" + URLEncoder.encode(growwSym, StandardCharsets.UTF_8)
                        + "?endTimeInMillis=" + effectiveEndMs
                        + "&intervalInMinutes=" + mins
                        + "&startTimeInMillis=" + startMs;

                HttpRequest req = HttpRequest.newBuilder()
                        .uri(URI.create(url))
                        .header("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36")
                        .header("Accept", "application/json")
                        .timeout(Duration.ofSeconds(5))
                        .GET()
                        .build();
                HttpResponse<String> resp = httpClient.send(req, HttpResponse.BodyHandlers.ofString());
                if (resp.statusCode() == 200 && resp.body() != null) {
                    JSONObject json = new JSONObject(resp.body());
                    JSONArray arr = json.optJSONArray("candles");
                    if (arr != null) {
                        List<Map<String, Object>> filtered = new ArrayList<>();
                        for (int i = 0; i < arr.length(); i++) {
                            JSONArray c = arr.optJSONArray(i);
                            if (c == null || c.length() < 5) continue;
                            long tsSec = c.optLong(0, 0L);
                            long tsMs = tsSec * 1000L;
                            if (tsMs > effectiveEndMs) continue;
                            double o = c.optDouble(1, 0.0);
                            double h = c.optDouble(2, o);
                            double l = c.optDouble(3, o);
                            double cl = c.optDouble(4, o);
                            long vol = (c.length() > 5 && !c.isNull(5)) ? c.optLong(5, 0L) : 0L;
                            if (o <= 0 || cl <= 0) continue;
                            Map<String, Object> item = new LinkedHashMap<>();
                            item.put("ts", tsMs);
                            item.put("open", round2(o));
                            item.put("high", round2(h));
                            item.put("low", round2(l));
                            item.put("close", round2(cl));
                            item.put("volume", vol);
                            filtered.add(item);
                        }
                        int startIdx = Math.max(0, filtered.size() - safeLimit);
                        candles = new ArrayList<>(filtered.subList(startIdx, filtered.size()));
                    }
                }
            }
            if (candles.isEmpty() || (mins >= 1440 && candles.size() < safeLimit)) {
                List<Map<String, Object>> yahooCandles = fetchYahooCandles(clean, ex, timeframe, effectiveEndMs, safeLimit);
                if (yahooCandles.size() > candles.size()) {
                    candles = yahooCandles;
                }
            }
        } catch (Exception e) {
            log.debug("fetchCandlesInternal error for {}: {}", symbol, e.getMessage());
        }
        return candles;
    }

    private List<Map<String, Object>> fetchYahooCandles(String clean, String exchange, String timeframe, long endMs, int safeLimit) {
        List<Map<String, Object>> candles = new ArrayList<>();
        try {
            String yfTicker = toYahooTicker(clean, exchange);
            boolean scaleToMcxInr = ("MCX".equalsIgnoreCase(exchange) || isMcxCommoditySymbol(clean))
                    && (yfTicker.equals("GC=F") || yfTicker.equals("SI=F") || yfTicker.equals("CL=F")
                    || yfTicker.equals("NG=F") || yfTicker.equals("HG=F") || yfTicker.equals("ALI=F"));
            double priceScale = scaleToMcxInr ? resolveMcxInrScale(normalizeMcxSymbol(clean), yfTicker) : 1.0;
            String tf = timeframe.trim().toLowerCase();
            String yfInterval = switch (tf) {
                case "1m" -> "1m";
                case "15m" -> "15m";
                case "1h", "60m" -> "60m";
                case "1d" -> "1d";
                default -> "5m";
            };
            long endSec = Math.max(1L, endMs / 1000L);
            long windowSec = switch (yfInterval) {
                case "1d" -> 5475L * 86400L;
                case "60m" -> 700L * 86400L;
                case "15m", "5m" -> 58L * 86400L;
                default -> 7L * 86400L;
            };
            long startSec = Math.max(0L, endSec - windowSec);
            String url = "https://query1.finance.yahoo.com/v8/finance/chart/"
                    + URLEncoder.encode(yfTicker, StandardCharsets.UTF_8)
                    + "?interval=" + yfInterval + "&period1=" + startSec + "&period2=" + endSec;
            HttpRequest req = HttpRequest.newBuilder()
                    .uri(URI.create(url))
                    .header("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36")
                    .header("Accept", "application/json")
                    .timeout(Duration.ofSeconds(5))
                    .GET()
                    .build();
            HttpResponse<String> resp = httpClient.send(req, HttpResponse.BodyHandlers.ofString());
            if (resp.statusCode() != 200 || resp.body() == null) return candles;
            JSONObject json = new JSONObject(resp.body());
            JSONArray results = json.optJSONObject("chart") != null
                    ? json.getJSONObject("chart").optJSONArray("result") : null;
            if (results == null || results.length() == 0) return candles;
            JSONObject res0 = results.getJSONObject(0);
            JSONArray timestamps = res0.optJSONArray("timestamp");
            JSONObject indicators = res0.optJSONObject("indicators");
            JSONArray quoteArr = indicators != null ? indicators.optJSONArray("quote") : null;
            if (timestamps == null || quoteArr == null || quoteArr.length() == 0) return candles;
            JSONObject q = quoteArr.getJSONObject(0);
            JSONArray opens = q.optJSONArray("open");
            JSONArray highs = q.optJSONArray("high");
            JSONArray lows = q.optJSONArray("low");
            JSONArray closes = q.optJSONArray("close");
            JSONArray vols = q.optJSONArray("volume");
            if (opens == null || closes == null) return candles;

            int len = timestamps.length();
            List<Map<String, Object>> filtered = new ArrayList<>();
            for (int i = 0; i < len; i++) {
                long tsMs = timestamps.optLong(i, 0L) * 1000L;
                if (tsMs <= 0 || tsMs > endMs) continue;
                if (opens.isNull(i) || closes.isNull(i)) continue;
                double o = opens.optDouble(i, 0.0) * priceScale;
                double cl = closes.optDouble(i, 0.0) * priceScale;
                if (o <= 0 || cl <= 0) continue;
                double h = (highs != null && !highs.isNull(i)) ? highs.optDouble(i, Math.max(o / priceScale, cl / priceScale)) * priceScale : Math.max(o, cl);
                double l = (lows != null && !lows.isNull(i)) ? lows.optDouble(i, Math.min(o / priceScale, cl / priceScale)) * priceScale : Math.min(o, cl);
                long vol = (vols != null && !vols.isNull(i)) ? vols.optLong(i, 0L) : 0L;
                Map<String, Object> item = new LinkedHashMap<>();
                item.put("ts", tsMs);
                item.put("open", round2(o));
                item.put("high", round2(h));
                item.put("low", round2(l));
                item.put("close", round2(cl));
                item.put("volume", vol);
                filtered.add(item);
            }
            int startIdx = Math.max(0, filtered.size() - safeLimit);
            candles = new ArrayList<>(filtered.subList(startIdx, filtered.size()));
        } catch (Exception e) {
            log.debug("Yahoo candles skipped for {}: {}", clean, e.getMessage());
        }
        return candles;
    }

    private String toYahooTicker(String sym, String exchange) {
        String s = sym.toUpperCase().trim()
                .replace("MCX:", "")
                .replace("-EQ", "")
                .replace(" EQ", "")
                .replaceAll("\\s+", "");
        if ("MCX".equalsIgnoreCase(exchange) || isMcxCommoditySymbol(s)) {
            String mc = normalizeMcxSymbol(s);
            return switch (mc) {
                case "GOLD", "GOLDM", "GOLDPETAL", "GOLDGUINEA" -> "GC=F";
                case "SILVER", "SILVERM", "SILVERMIC" -> "SI=F";
                case "CRUDEOIL", "CRUDEOILM" -> "CL=F";
                case "NATURALGAS", "NATGASMINI" -> "NG=F";
                case "COPPER" -> "HG=F";
                case "ALUMINIUM" -> "ALI=F";
                case "ZINC", "ZINCMINI" -> "ZNC=F";
                default -> "GC=F";
            };
        }
        return switch (s) {
            case "NIFTY", "NIFTY50", "NIFTY_50" -> "^NSEI";
            case "BANKNIFTY", "NIFTYBANK" -> "^NSEBANK";
            case "SENSEX" -> "^BSESN";
            case "INDIAVIX" -> "^INDIAVIX";
            case "FINNIFTY" -> "NIFTY_FIN_SERVICE.NS";
            case "MIDCPNIFTY" -> "^NSEMDCP50";
            case "NIFTYIT" -> "^CNXIT";
            case "NIFTYAUTO" -> "^CNXAUTO";
            case "NIFTYPHARMA" -> "^CNXPHARMA";
            case "NIFTYMETAL" -> "^CNXMETAL";
            case "NIFTYENERGY" -> "^CNXENERGY";
            case "NIFTYFMCG" -> "^CNXFMCG";
            case "BANKEX" -> "BSE-BANK.BO";
            case "REC" -> "RECLTD.NS";
            case "TATAMOTORS" -> "TATAMOTORS.NS";
            case "ZOMATO" -> "ETERNAL.NS";
            default -> {
                if (s.startsWith("^") || s.endsWith(".NS") || s.endsWith(".BO")) {
                    yield s;
                }
                yield s + ("BSE".equalsIgnoreCase(exchange) ? ".BO" : ".NS");
            }
        };
    }

    private Map<String, Map<String, Object>> fetchAllLiveQuotes(List<String> symbols) {
        Map<String, Map<String, Object>> quotes = new LinkedHashMap<>();
        List<String> equitySymbols = new ArrayList<>();
        for (String sym : symbols) {
            if (isMcxCommoditySymbol(sym)) {
                String cleanComm = normalizeMcxSymbol(sym);
                if (cachedCommodityQuotes.isEmpty()) {
                    Map<String, Map<String, Object>> freshComm = fetchMcxCommoditiesLive();
                    if (freshComm.isEmpty()) freshComm = fetchLiveCommoditiesFromYahoo();
                    if (!freshComm.isEmpty()) {
                        cachedCommodityQuotes = new ConcurrentHashMap<>(freshComm);
                        lastCommodityCacheMs = System.currentTimeMillis();
                    }
                }
                Map<String, Object> commQ = cachedCommodityQuotes.get(cleanComm);
                if (commQ != null) {
                    Map<String, Object> copy = new LinkedHashMap<>(commQ);
                    copy.put("symbol", sym);
                    quotes.put(sym, copy);
                }
            } else {
                equitySymbols.add(sym);
            }
        }
        if (equitySymbols.isEmpty()) {
            return quotes;
        }
        Map<String, Map<String, Object>> angelQuotes = fetchFromAngelOneBatch(equitySymbols);
        if (!angelQuotes.isEmpty()) {
            quotes.putAll(angelQuotes);
            lastSource = "ANGELONE_LIVE_NSE";
        }

        List<String> missing = new ArrayList<>();
        for (String sym : equitySymbols) {
            if (!quotes.containsKey(sym)) {
                missing.add(sym);
            }
        }
        // Query Groww smoothly when <= 24 priority/active symbols need ticks (avoids 100-req burst 429)
        if (!missing.isEmpty() && missing.size() <= 24 && System.currentTimeMillis() >= growwBlockedUntilMs) {
            Map<String, Map<String, Object>> growwQuotes = fetchFromGrowwBatch(missing);
            if (!growwQuotes.isEmpty()) {
                quotes.putAll(growwQuotes);
                if (quotes.size() == growwQuotes.size()) {
                    lastSource = "GROWW_LIVE_NSE";
                }
            } else if (missing.size() >= 2) {
                growwBlockedUntilMs = System.currentTimeMillis() + 12_000L;
            }
        }

        List<String> stillMissing = new ArrayList<>();
        for (String sym : equitySymbols) {
            if (!quotes.containsKey(sym)) {
                stillMissing.add(sym);
            }
        }
        if (!stillMissing.isEmpty()) {
            long nowMs = System.currentTimeMillis();
            boolean shouldFetchYahoo = quotes.isEmpty() || stillMissing.size() <= 20 || (nowMs - lastYahooFallbackMs) >= 1_200L;
            if (shouldFetchYahoo) {
                if (stillMissing.size() > 20) lastYahooFallbackMs = nowMs;
                Map<String, Map<String, Object>> yahooQuotes = fetchFromYahooBatch(stillMissing);
                if (!yahooQuotes.isEmpty()) {
                    boolean hadPrior = !quotes.isEmpty();
                    quotes.putAll(yahooQuotes);
                    if (!hadPrior) {
                        lastSource = "YAHOO_LIVE_NSE";
                    }
                }
            }
        }

        return quotes;
    }

    private Map<String, Map<String, Object>> fetchFromYahooSparkChunk(List<String> chunkSymbols) {
        Map<String, Map<String, Object>> out = new LinkedHashMap<>();
        if (chunkSymbols == null || chunkSymbols.isEmpty()) return out;
        try {
            Map<String, String> yahooToSym = new LinkedHashMap<>();
            List<String> yfTickers = new ArrayList<>(chunkSymbols.size());
            for (String sym : chunkSymbols) {
                String yt = toYahooTicker(sym, BSE_INDICES.contains(sym) ? "BSE" : "NSE");
                yahooToSym.put(yt.toUpperCase(), sym);
                yfTickers.add(URLEncoder.encode(yt, StandardCharsets.UTF_8));
            }
            String url = "https://query1.finance.yahoo.com/v7/finance/spark?symbols="
                    + String.join(",", yfTickers)
                    + "&range=1d&interval=1m";
            HttpRequest req = HttpRequest.newBuilder()
                    .uri(URI.create(url))
                    .header("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36")
                    .header("Accept", "application/json")
                    .timeout(Duration.ofSeconds(4))
                    .GET()
                    .build();
            HttpResponse<String> resp = httpClient.send(req, HttpResponse.BodyHandlers.ofString());
            if (resp.statusCode() != 200 || resp.body() == null || resp.body().isBlank()) {
                return out;
            }
            JSONObject root = new JSONObject(resp.body());
            JSONObject spark = root.optJSONObject("spark");
            JSONArray results = spark != null ? spark.optJSONArray("result") : null;
            if (results == null) return out;

            for (int i = 0; i < results.length(); i++) {
                JSONObject r = results.optJSONObject(i);
                if (r == null) continue;
                String yt = r.optString("symbol", "").toUpperCase();
                String origSym = yahooToSym.get(yt);
                if (origSym == null) continue;
                JSONArray respArr = r.optJSONArray("response");
                if (respArr == null || respArr.length() == 0) continue;
                JSONObject meta = respArr.getJSONObject(0).optJSONObject("meta");
                if (meta == null) continue;

                double ltp = meta.optDouble("regularMarketPrice", 0.0);
                if (ltp <= 0.0) continue;
                double prevClose = meta.optDouble("chartPreviousClose", meta.optDouble("previousClose", ltp));
                double change = meta.has("fulldayChange")
                        ? meta.optDouble("fulldayChange", ltp - prevClose) : (ltp - prevClose);
                double changePct = meta.has("fulldayChangePercent")
                        ? meta.optDouble("fulldayChangePercent", prevClose > 0 ? (change / prevClose) * 100.0 : 0.0)
                        : (prevClose > 0 ? (change / prevClose) * 100.0 : 0.0);
                double high = meta.optDouble("regularMarketDayHigh", Math.max(ltp, prevClose));
                double low = meta.optDouble("regularMarketDayLow", Math.min(ltp, prevClose));
                long volume = meta.optLong("regularMarketVolume", 0L);

                if (isMcxCommoditySymbol(origSym)) {
                    String cleanComm = normalizeMcxSymbol(origSym);
                    double scale = resolveMcxInrScale(cleanComm, yt);
                    ltp *= scale;
                    prevClose *= scale;
                    change *= scale;
                    high *= scale;
                    low *= scale;
                }

                Map<String, Object> q = new LinkedHashMap<>();
                q.put("symbol", origSym);
                q.put("ltp", round2(ltp));
                q.put("prevClose", round2(prevClose));
                q.put("change", round2(change));
                q.put("changePct", round2(changePct));
                q.put("high", round2(high));
                q.put("low", round2(low));
                q.put("volume", volume);
                out.put(origSym, q);
            }
        } catch (Exception e) {
            log.debug("Yahoo spark batch skipped: {}", e.getMessage());
        }
        return out;
    }

    private Map<String, Map<String, Object>> fetchFromYahooBatch(List<String> symbols) {
        Map<String, Map<String, Object>> quotes = new LinkedHashMap<>();
        List<CompletableFuture<Map<String, Map<String, Object>>>> chunkFutures = new ArrayList<>();
        for (int start = 0; start < symbols.size(); start += 20) {
            List<String> sub = symbols.subList(start, Math.min(symbols.size(), start + 20));
            chunkFutures.add(CompletableFuture.supplyAsync(() -> fetchFromYahooSparkChunk(sub), executor));
        }
        for (CompletableFuture<Map<String, Map<String, Object>>> cf : chunkFutures) {
            try {
                Map<String, Map<String, Object>> chunkMap = cf.get(5, TimeUnit.SECONDS);
                if (chunkMap != null) quotes.putAll(chunkMap);
            } catch (Exception ignored) {}
        }

        // Single fallback only for any symbol missed by Spark (and capped to avoid 100-req slowdown)
        List<String> missing = new ArrayList<>();
        for (String s : symbols) {
            if (!quotes.containsKey(s)) missing.add(s);
        }
        if (!missing.isEmpty() && missing.size() <= 15) {
            Map<String, CompletableFuture<Map<String, Object>>> futures = new LinkedHashMap<>();
            for (String sym : missing) {
                futures.put(sym, CompletableFuture.supplyAsync(() -> fetchYahooQuoteSingle(sym), executor));
            }
            for (Map.Entry<String, CompletableFuture<Map<String, Object>>> entry : futures.entrySet()) {
                try {
                    Map<String, Object> q = entry.getValue().get(4, TimeUnit.SECONDS);
                    if (q != null && !q.isEmpty()) {
                        quotes.put(entry.getKey(), q);
                    }
                } catch (Exception ignored) {}
            }
        }
        return quotes;
    }

    private Map<String, Object> fetchYahooQuoteSingle(String symbol) {
        try {
            String yfTicker = toYahooTicker(symbol, BSE_INDICES.contains(symbol) ? "BSE" : "NSE");
            String url = "https://query1.finance.yahoo.com/v8/finance/chart/"
                    + URLEncoder.encode(yfTicker, StandardCharsets.UTF_8)
                    + "?interval=1d&range=2d";
            HttpRequest req = HttpRequest.newBuilder()
                    .uri(URI.create(url))
                    .header("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36")
                    .header("Accept", "application/json")
                    .timeout(Duration.ofSeconds(4))
                    .GET()
                    .build();
            HttpResponse<String> resp = httpClient.send(req, HttpResponse.BodyHandlers.ofString());
            if (resp.statusCode() != 200 || resp.body() == null || resp.body().isBlank()) {
                return null;
            }
            JSONObject json = new JSONObject(resp.body());
            JSONArray results = json.optJSONObject("chart") != null
                    ? json.getJSONObject("chart").optJSONArray("result") : null;
            if (results == null || results.length() == 0) return null;
            JSONObject meta = results.getJSONObject(0).optJSONObject("meta");
            if (meta == null) return null;

            double ltp = meta.optDouble("regularMarketPrice", 0.0);
            if (ltp <= 0.0) return null;
            double prevClose = meta.optDouble("chartPreviousClose", meta.optDouble("previousClose", ltp));
            double change = meta.has("fulldayChange")
                    ? meta.optDouble("fulldayChange", ltp - prevClose) : (ltp - prevClose);
            double changePct = meta.has("fulldayChangePercent")
                    ? meta.optDouble("fulldayChangePercent", prevClose > 0 ? (change / prevClose) * 100.0 : 0.0)
                    : (prevClose > 0 ? (change / prevClose) * 100.0 : 0.0);
            double high = meta.optDouble("regularMarketDayHigh", Math.max(ltp, prevClose));
            double low = meta.optDouble("regularMarketDayLow", Math.min(ltp, prevClose));
            long volume = meta.optLong("regularMarketVolume", 0L);

            Map<String, Object> out = new LinkedHashMap<>();
            out.put("symbol", symbol);
            out.put("ltp", round2(ltp));
            out.put("prevClose", round2(prevClose));
            out.put("change", round2(change));
            out.put("changePct", round2(changePct));
            out.put("high", round2(high));
            out.put("low", round2(low));
            out.put("volume", volume);
            return out;
        } catch (Exception e) {
            log.debug("Yahoo quote fetch skipped for {}: {}", symbol, e.getMessage());
            return null;
        }
    }

    private Map<String, Map<String, Object>> fetchFromAngelOneBatch(List<String> symbols) {
        Map<String, Map<String, Object>> out = new LinkedHashMap<>();
        PyBrokerAccountEntity angelAcc = findActiveAngelOneAccount(null);
        if (angelAcc == null || apiRequestHandler == null || routes == null) {
            return out;
        }
        try {
            String accessToken = getFreshToken(angelAcc);
            if (accessToken == null || accessToken.isBlank()) return out;

            Set<String> requestedSet = new HashSet<>(symbols);
            List<String> nseTokenList = new ArrayList<>();
            for (Map.Entry<String, String> e : ANGEL_NSE_TOKENS.entrySet()) {
                if (requestedSet.contains(e.getValue())) {
                    nseTokenList.add(e.getKey());
                }
            }
            JSONArray bseTokens = new JSONArray();
            if (requestedSet.contains("SENSEX")) {
                bseTokens.put("99919000");
            }
            if (nseTokenList.isEmpty() && bseTokens.length() == 0) {
                return out;
            }

            // Angel One batch limit is 50 tokens per request — fetch chunks in parallel for sub-second updates
            List<CompletableFuture<JSONObject>> batchFutures = new ArrayList<>();
            int maxIter = Math.max(1, nseTokenList.size());
            for (int start = 0; start < maxIter; start += 45) {
                final int chunkStart = start;
                final JSONArray chunk = new JSONArray();
                int end = Math.min(nseTokenList.size(), chunkStart + 45);
                for (int i = chunkStart; i < end; i++) {
                    chunk.put(nseTokenList.get(i));
                }
                batchFutures.add(CompletableFuture.supplyAsync(() -> {
                    try {
                        JSONObject exchangeTokens = new JSONObject();
                        if (chunk.length() > 0) exchangeTokens.put("NSE", chunk);
                        if (chunkStart == 0 && bseTokens.length() > 0) exchangeTokens.put("BSE", bseTokens);
                        JSONObject payload = new JSONObject();
                        payload.put("mode", "OHLC");
                        payload.put("exchangeTokens", exchangeTokens);
                        return apiRequestHandler.postRequest(
                                angelAcc.getSecret().getApiKey(),
                                routes.get("api.market.data"),
                                payload,
                                accessToken);
                    } catch (Throwable exChunk) {
                        return null;
                    }
                }, executor));
            }
            for (CompletableFuture<JSONObject> bf : batchFutures) {
                JSONObject resp = null;
                try {
                    resp = bf.get(4, TimeUnit.SECONDS);
                } catch (Exception ignored) {}

                if (resp == null || !resp.optBoolean("status", false)) {
                    continue;
                }
                JSONObject data = resp.optJSONObject("data");
                JSONArray fetched = data != null ? data.optJSONArray("fetched") : null;
                if (fetched == null) continue;

                for (int i = 0; i < fetched.length(); i++) {
                    JSONObject item = fetched.optJSONObject(i);
                    if (item == null) continue;
                    String token = item.optString("symbolToken", "");
                    String symKey = "99919000".equals(token) ? "SENSEX" : ANGEL_NSE_TOKENS.get(token);
                    if (symKey == null) continue;

                    double ltp = item.optDouble("ltp", 0.0);
                    if (ltp <= 0.0) continue;
                    double close = item.optDouble("close", ltp);
                    double change = ltp - close;
                    double changePct = close > 0 ? (change / close) * 100.0 : 0.0;

                    Map<String, Object> q = new LinkedHashMap<>();
                    q.put("symbol", symKey);
                    q.put("ltp", round2(ltp));
                    q.put("prevClose", round2(close));
                    q.put("change", round2(change));
                    q.put("changePct", round2(changePct));
                    q.put("high", round2(item.optDouble("high", ltp)));
                    q.put("low", round2(item.optDouble("low", ltp)));
                    q.put("volume", item.optLong("tradeVolume", 0L));
                    out.put(symKey, q);
                }
            }
        } catch (Throwable e) {
            log.debug("AngelOne live batch quote skipped: {}", e.getMessage());
        }
        return out;
    }

    private Map<String, Map<String, Object>> fetchFromGrowwBatch(List<String> symbols) {
        Map<String, CompletableFuture<Map<String, Object>>> futures = new LinkedHashMap<>();
        for (String sym : symbols) {
            futures.put(sym, CompletableFuture.supplyAsync(() -> fetchGrowwSingle(sym), executor));
        }

        Map<String, Map<String, Object>> quotes = new LinkedHashMap<>();
        for (Map.Entry<String, CompletableFuture<Map<String, Object>>> entry : futures.entrySet()) {
            try {
                Map<String, Object> q = entry.getValue().get(5, TimeUnit.SECONDS);
                if (q != null && !q.isEmpty()) {
                    quotes.put(entry.getKey(), q);
                }
            } catch (Exception ignored) {
            }
        }
        return quotes;
    }

    private Map<String, Object> fetchGrowwSingle(String symbol) {
        boolean acquired = false;
        try {
            acquired = growwConcurrencyLimiter.tryAcquire(2, TimeUnit.SECONDS);
            if (!acquired) return null;
            String growwSymbol = switch (symbol.toUpperCase().trim()) {
                case "REC" -> "RECLTD";
                case "TATAMOTORS" -> "TMPV";
                case "ZOMATO" -> "ETERNAL";
                default -> symbol;
            };
            String encoded = URLEncoder.encode(growwSymbol, StandardCharsets.UTF_8);
            String url;
            boolean isIndex = false;
            if (NSE_INDICES.contains(symbol)) {
                url = "https://groww.in/v1/api/stocks_data/v1/accord_points/exchange/NSE/segment/CASH/latest_indices_ohlc/" + encoded;
                isIndex = true;
            } else if (BSE_INDICES.contains(symbol)) {
                url = "https://groww.in/v1/api/stocks_data/v1/accord_points/exchange/BSE/segment/CASH/latest_indices_ohlc/" + encoded;
                isIndex = true;
            } else {
                url = "https://groww.in/v1/api/stocks_data/v1/tr_live_prices/exchange/NSE/segment/CASH/" + encoded + "/latest";
            }

            HttpRequest req = HttpRequest.newBuilder()
                    .uri(URI.create(url))
                    .header("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36")
                    .header("Accept", "application/json")
                    .timeout(Duration.ofSeconds(4))
                    .GET()
                    .build();

            HttpResponse<String> resp = httpClient.send(req, HttpResponse.BodyHandlers.ofString());
            if (resp.statusCode() != 200 || resp.body() == null || resp.body().isBlank()) {
                return null;
            }

            JSONObject json = new JSONObject(resp.body());
            double ltp = isIndex ? json.optDouble("value", 0.0) : json.optDouble("ltp", 0.0);
            if (ltp <= 0.0) return null;

            double close = json.optDouble("close", ltp);
            double change = json.has("dayChange") ? json.optDouble("dayChange", ltp - close) : (ltp - close);
            double changePct = json.has("dayChangePerc")
                    ? json.optDouble("dayChangePerc", close > 0 ? (change / close) * 100.0 : 0.0)
                    : (close > 0 ? (change / close) * 100.0 : 0.0);

            Map<String, Object> out = new LinkedHashMap<>();
            out.put("symbol", symbol);
            out.put("ltp", round2(ltp));
            out.put("prevClose", round2(close));
            out.put("change", round2(change));
            out.put("changePct", round2(changePct));
            out.put("high", round2(json.optDouble("high", ltp)));
            out.put("low", round2(json.optDouble("low", ltp)));
            out.put("volume", json.optLong("volume", 0L));
            return out;
        } catch (Exception e) {
            log.debug("Groww quote fetch skipped for {}: {}", symbol, e.getMessage());
            return null;
        } finally {
            if (acquired) {
                growwConcurrencyLimiter.release();
            }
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

    private double round2(double v) {
        return Math.round(v * 100.0) / 100.0;
    }
}
