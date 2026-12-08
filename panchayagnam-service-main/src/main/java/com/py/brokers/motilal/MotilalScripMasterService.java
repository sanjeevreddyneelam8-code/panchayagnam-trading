package com.py.brokers.motilal;

import com.py.controller.LiveMarketDataController;
import org.json.JSONArray;
import org.json.JSONObject;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpEntity;
import org.springframework.http.ResponseEntity;
import org.springframework.stereotype.Service;
import org.springframework.web.client.RestTemplate;

import java.time.Instant;
import java.time.LocalDate;
import java.time.format.DateTimeFormatter;
import java.time.format.DateTimeFormatterBuilder;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Resolves official Motilal Oswal scrip codes from Motilal's exchange master
 * (public CSV endpoint with authenticated getscripsbyexchangename fallback).
 */
@Service
public class MotilalScripMasterService {

    private static final Logger log = LoggerFactory.getLogger(MotilalScripMasterService.class);

    private static final String CSV_URL = "https://openapi.motilaloswal.com/getscripmastercsv?name=";
    private static final String JSON_URL = "https://openapi.motilaloswal.com/rest/report/v3/getscripsbyexchangename";
    private static final long CACHE_TTL_MS = 12L * 60 * 60 * 1000;

    @Autowired
    private RestTemplate restTemplate;

    @Autowired
    private MotilalLoginService motilalLoginService;

    private final Map<String, Map<String, Integer>> exchangeCaches = new ConcurrentHashMap<>();
    private final Map<String, Map<String, LocalDate>> nearestExpiryDates = new ConcurrentHashMap<>();
    private final Map<String, Integer> lotSizeCache = new ConcurrentHashMap<>();
    private final Map<String, Instant> cacheTimestamps = new ConcurrentHashMap<>();

    private static final Pattern COMPACT_OPT_PATTERN = Pattern.compile(
            "^([A-Z0-9&_-]+?)(\\d{2}(?:JAN|FEB|MAR|APR|MAY|JUN|JUL|AUG|SEP|OCT|NOV|DEC)\\d{0,4}|\\d{2}[A-Z]{3})?(\\d+(?:\\.\\d+)?)(CE|PE)$");
    private static final Pattern SPACED_OPT_PATTERN = Pattern.compile(
            "^([A-Z0-9&_-]+?)\\s+(?:(\\d{1,2}[A-Z]{3}\\d{2,4})\\s+)?(?:(CE|PE)\\s+)?(\\d+(?:\\.\\d+)?)(?:\\s+(CE|PE))?$");
    private static final DateTimeFormatter[] EXPIRY_FORMATS = new DateTimeFormatter[] {
            new DateTimeFormatterBuilder().parseCaseInsensitive().appendPattern("dd-MMM-yyyy").toFormatter(Locale.ENGLISH),
            new DateTimeFormatterBuilder().parseCaseInsensitive().appendPattern("ddMMMyyyy").toFormatter(Locale.ENGLISH),
            new DateTimeFormatterBuilder().parseCaseInsensitive().appendPattern("dd-MMM-yy").toFormatter(Locale.ENGLISH),
            new DateTimeFormatterBuilder().parseCaseInsensitive().appendPattern("ddMMMyy").toFormatter(Locale.ENGLISH),
            new DateTimeFormatterBuilder().parseCaseInsensitive().appendPattern("yyyy-MM-dd").toFormatter(Locale.ENGLISH),
            new DateTimeFormatterBuilder().parseCaseInsensitive().appendPattern("dd/MM/yyyy").toFormatter(Locale.ENGLISH),
    };
    private static final DateTimeFormatter FMT_DDMMMYY = DateTimeFormatter.ofPattern("ddMMMyy", Locale.ENGLISH);
    private static final DateTimeFormatter FMT_YYMMM = DateTimeFormatter.ofPattern("yyMMM", Locale.ENGLISH);
    private static final DateTimeFormatter FMT_DDMMM = DateTimeFormatter.ofPattern("ddMMM", Locale.ENGLISH);

    public Integer resolveLotSize(String exchange, Integer scripCode) {
        if (scripCode == null || scripCode <= 0) return 1;
        String moExch = toMotilalExchange(exchange);
        return lotSizeCache.getOrDefault(moExch + "|" + scripCode, 1);
    }

    public String toMotilalExchange(String exchange) {
        if (exchange == null || exchange.isBlank()) return "NSE";
        return switch (exchange.trim().toUpperCase()) {
            case "NFO", "NSEFO" -> "NSEFO";
            case "BFO", "BSEFO" -> "BSEFO";
            case "BSE" -> "BSE";
            case "MCX" -> "MCX";
            default -> "NSE";
        };
    }

    public Integer resolveScripCode(
            String exchange,
            String tradingSymbol,
            Integer fallbackToken,
            String apiKey,
            String apiSecret,
            String vendorInfo,
            String authToken,
            String accessToken,
            boolean forceRefresh) {

        String moExch = toMotilalExchange(exchange);
        Map<String, Integer> map = getOrLoadExchangeMap(
                moExch, apiKey, apiSecret, vendorInfo, authToken, accessToken, forceRefresh);

        if (map != null && !map.isEmpty() && tradingSymbol != null && !tradingSymbol.isBlank()) {
            String rawUpper = tradingSymbol.trim().toUpperCase();
            String compact = rawUpper.replaceAll("[^A-Z0-9]", "");
            String canonical = LiveMarketDataController.getNormalizedEquityTicker(rawUpper);

            String[] candidates = new String[] {
                canonical + "|EQ",
                rawUpper + "|EQ",
                canonical,
                rawUpper,
                rawUpper.replaceAll("-EQ$", "").replaceAll("\\s+", ""),
                compact
            };
            for (String key : candidates) {
                Integer code = map.get(key);
                if (code != null && code > 0) {
                    if (fallbackToken == null || !code.equals(fallbackToken)) {
                        log.info("MotilalScripMaster resolved {} [{}] -> scripcode={} (input token={})",
                                tradingSymbol, moExch, code, fallbackToken);
                    }
                    return code;
                }
            }

            // Try option/future canonical matching for NSEFO / BSEFO / MCX
            String[] optKeys = buildDerivativeLookupCandidates(rawUpper);
            for (String ok : optKeys) {
                Integer code = map.get(ok);
                if (code != null && code > 0) {
                    log.info("MotilalScripMaster derivative match {} [{}] key={} -> scripcode={}",
                            tradingSymbol, moExch, ok, code);
                    return code;
                }
            }
        }
        return fallbackToken;
    }

    private String[] buildDerivativeLookupCandidates(String rawUpper) {
        java.util.List<String> out = new java.util.ArrayList<>();
        String noEq = rawUpper.replaceAll("\\s+", " ").trim();
        Matcher spaced = SPACED_OPT_PATTERN.matcher(noEq);
        String compact = noEq.replaceAll("[^A-Z0-9.]", "");
        Matcher comp = COMPACT_OPT_PATTERN.matcher(compact);

        String underlying = null;
        String expPart = null;
        String strike = null;
        String optType = null;

        if (spaced.matches() && (spaced.group(3) != null || spaced.group(5) != null)) {
            underlying = spaced.group(1);
            expPart = spaced.group(2);
            strike = cleanStrike(spaced.group(4));
            optType = spaced.group(3) != null ? spaced.group(3) : spaced.group(5);
        } else if (comp.matches()) {
            underlying = comp.group(1);
            expPart = comp.group(2);
            strike = cleanStrike(comp.group(3));
            optType = comp.group(4);
        }

        if (underlying != null && strike != null && optType != null) {
            if ("NIFTY50".equals(underlying)) underlying = "NIFTY";
            if ("BANKNIFTY".equals(underlying) || "NIFTYBANK".equals(underlying)) underlying = "BANKNIFTY";
            if (expPart != null && !expPart.isBlank()) {
                String e = expPart.toUpperCase();
                out.add("OPT|" + underlying + "|" + e + "|" + strike + "|" + optType);
                if (e.length() == 9) { // ddMMMyyyy -> ddMMMyy
                    out.add("OPT|" + underlying + "|" + e.substring(0, 5) + e.substring(7) + "|" + strike + "|" + optType);
                }
            }
            out.add("OPT|" + underlying + "|NEAREST|" + strike + "|" + optType);
        } else if (noEq.contains("FUT")) {
            String base = noEq.replaceAll("(\\d{2}[A-Z]{3}\\d{0,4}|FUT|\\s)+$", "").trim();
            if (!base.isEmpty()) {
                out.add("FUT|" + base + "|NEAREST");
            }
        }
        return out.toArray(new String[0]);
    }

    private synchronized Map<String, Integer> getOrLoadExchangeMap(
            String moExch,
            String apiKey,
            String apiSecret,
            String vendorInfo,
            String authToken,
            String accessToken,
            boolean forceRefresh) {

        Instant last = cacheTimestamps.get(moExch);
        Map<String, Integer> existing = exchangeCaches.get(moExch);
        if (!forceRefresh && existing != null && !existing.isEmpty()
                && last != null && Instant.now().toEpochMilli() - last.toEpochMilli() < CACHE_TTL_MS) {
            return existing;
        }

        Map<String, Integer> loaded = loadFromCsv(moExch);
        if (loaded.isEmpty() && apiKey != null && accessToken != null && !accessToken.isBlank()) {
            loaded = loadFromJsonApi(moExch, apiKey, apiSecret, vendorInfo, authToken, accessToken);
        }

        if (!loaded.isEmpty()) {
            exchangeCaches.put(moExch, loaded);
            cacheTimestamps.put(moExch, Instant.now());
            log.info("MotilalScripMaster loaded {} entries for {}", loaded.size(), moExch);
            return loaded;
        }
        return existing != null ? existing : Map.of();
    }

    private Map<String, Integer> loadFromCsv(String moExch) {
        Map<String, Integer> map = new ConcurrentHashMap<>();
        Map<String, LocalDate> nearestMap = nearestExpiryDates.computeIfAbsent(moExch, k -> new ConcurrentHashMap<>());
        try {
            String csv = restTemplate.getForObject(CSV_URL + moExch, String.class);
            if (csv == null || csv.isBlank()) return map;
            String[] lines = csv.split("\\r?\\n");
            if (lines.length < 2) return map;

            String[] headers = splitCsvLine(lines[0]);
            int idxCode = findColumn(headers, "scripcode", "symboltoken", "token");
            int idxShort = findColumn(headers, "scripshortname", "symbol", "tradingsymbol");
            int idxName = findColumn(headers, "scripname", "scripfullname");
            int idxInst = findColumn(headers, "instrumentname", "series", "instrument");
            int idxSusp = findColumn(headers, "issuspended", "suspended");
            int idxExp = findColumn(headers, "expirydate", "expiry", "expdate");
            int idxStrike = findColumn(headers, "strikeprice", "strike");
            int idxOpt = findColumn(headers, "optiontype", "opttype", "callput");
            int idxLot = findColumn(headers, "marketlot", "lotsize", "boardlot", "minlotqty");
            if (idxCode < 0 || (idxShort < 0 && idxName < 0)) return map;

            for (int i = 1; i < lines.length; i++) {
                if (lines[i].isBlank()) continue;
                String[] cols = splitCsvLine(lines[i]);
                if (cols.length <= idxCode) continue;
                if (idxSusp >= 0 && cols.length > idxSusp && "Y".equalsIgnoreCase(cols[idxSusp])) continue;

                int code;
                try {
                    code = Integer.parseInt(cols[idxCode].trim());
                } catch (NumberFormatException nfe) {
                    continue;
                }
                if (code <= 0) continue;

                String shortSym = (idxShort >= 0 && cols.length > idxShort) ? cols[idxShort].trim().toUpperCase() : "";
                String fullSym = (idxName >= 0 && cols.length > idxName) ? cols[idxName].trim().toUpperCase() : "";
                String inst = (idxInst >= 0 && cols.length > idxInst) ? cols[idxInst].trim().toUpperCase() : "";
                String expStr = (idxExp >= 0 && cols.length > idxExp) ? cols[idxExp].trim() : "";
                String strikeStr = (idxStrike >= 0 && cols.length > idxStrike) ? cols[idxStrike].trim() : "";
                String optType = (idxOpt >= 0 && cols.length > idxOpt) ? cols[idxOpt].trim().toUpperCase() : "";
                int lot = 1;
                if (idxLot >= 0 && cols.length > idxLot && !cols[idxLot].isBlank()) {
                    try {
                        lot = Math.max(1, (int) Math.round(Double.parseDouble(cols[idxLot].trim())));
                    } catch (Exception ignored) {}
                }
                lotSizeCache.put(moExch + "|" + code, lot);

                indexSymbol(moExch, map, nearestMap, shortSym, fullSym, inst, expStr, strikeStr, optType, code);
            }
        } catch (Exception e) {
            log.warn("Motilal CSV scrip master fetch failed for {}: {}", moExch, e.getMessage());
        }
        return map;
    }

    private Map<String, Integer> loadFromJsonApi(
            String moExch,
            String apiKey,
            String apiSecret,
            String vendorInfo,
            String authToken,
            String accessToken) {

        Map<String, Integer> map = new ConcurrentHashMap<>();
        Map<String, LocalDate> nearestMap = nearestExpiryDates.computeIfAbsent(moExch, k -> new ConcurrentHashMap<>());
        try {
            JSONObject body = new JSONObject();
            body.put("clientcode", "");
            body.put("exchangename", moExch);
            body.put("scripcode", "");

            HttpEntity<String> entity = new HttpEntity<>(
                    body.toString(),
                    motilalLoginService.buildHeaders(apiKey, apiSecret, vendorInfo, authToken, accessToken));
            ResponseEntity<String> resp = restTemplate.postForEntity(JSON_URL, entity, String.class);
            if (resp.getBody() == null || resp.getBody().isBlank()) return map;

            JSONObject json = new JSONObject(resp.getBody());
            JSONArray data = json.optJSONArray("data");
            if (data == null) return map;

            for (int i = 0; i < data.length(); i++) {
                JSONObject item = data.optJSONObject(i);
                if (item == null) continue;
                if ("Y".equalsIgnoreCase(item.optString("issuspended", "N"))) continue;
                int code = item.optInt("scripcode", 0);
                if (code <= 0) continue;

                String shortSym = item.optString("scripshortname", "").trim().toUpperCase();
                String fullSym = item.optString("scripname", "").trim().toUpperCase();
                String inst = item.optString("instrumentname", "").trim().toUpperCase();
                String expStr = item.optString("expirydate", "").trim();
                String strikeStr = item.optString("strikeprice", "").trim();
                String optType = item.optString("optiontype", "").trim().toUpperCase();
                int lot = Math.max(1, item.optInt("marketlot", item.optInt("lotsize", 1)));
                lotSizeCache.put(moExch + "|" + code, lot);

                indexSymbol(moExch, map, nearestMap, shortSym, fullSym, inst, expStr, strikeStr, optType, code);
            }
        } catch (Exception e) {
            log.warn("Motilal JSON scrip master fetch failed for {}: {}", moExch, e.getMessage());
        }
        return map;
    }

    private void indexSymbol(
            String moExch,
            Map<String, Integer> map,
            Map<String, LocalDate> nearestMap,
            String shortSym,
            String fullSym,
            String inst,
            String expStr,
            String strikeStr,
            String optType,
            int code) {
        if ("NSE".equals(moExch) || "BSE".equals(moExch)) {
            if ("EQ".equals(inst)) {
                if (!shortSym.isEmpty()) {
                    map.put(shortSym + "|EQ", code);
                    map.put(shortSym, code);
                }
                if (!fullSym.isEmpty()) {
                    map.putIfAbsent(fullSym + "|EQ", code);
                }
                return;
            }
            if (!shortSym.isEmpty() && ("ETF".equals(inst) || "BE".equals(inst) || "SM".equals(inst)
                    || "BZ".equals(inst) || "IV".equals(inst) || "MF".equals(inst) || "E1".equals(inst) || inst.isEmpty())) {
                map.putIfAbsent(shortSym, code);
                map.putIfAbsent(shortSym + "|" + inst, code);
            }
            if (!fullSym.isEmpty()) {
                map.putIfAbsent(fullSym, code);
            }
            return;
        }

        // Derivatives (NSEFO / BSEFO / MCX)
        if (!fullSym.isEmpty()) {
            map.putIfAbsent(fullSym, code);
            map.putIfAbsent(fullSym.replaceAll("[^A-Z0-9]", ""), code);
        }
        String cleanOpt = ("CE".equals(optType) || "PE".equals(optType)) ? optType : "";
        String underlying = !shortSym.isEmpty() ? shortSym : (!fullSym.isEmpty() ? fullSym.split("\\s+")[0] : "");
        LocalDate expDate = parseDate(expStr);
        String cleanSt = cleanStrike(strikeStr);

        if (!underlying.isEmpty() && !cleanOpt.isEmpty() && !cleanSt.isEmpty()) {
            if (expDate != null) {
                map.putIfAbsent("OPT|" + underlying + "|" + expDate.format(FMT_DDMMMYY).toUpperCase() + "|" + cleanSt + "|" + cleanOpt, code);
                map.putIfAbsent("OPT|" + underlying + "|" + expDate.format(FMT_YYMMM).toUpperCase() + "|" + cleanSt + "|" + cleanOpt, code);
                map.putIfAbsent("OPT|" + underlying + "|" + expDate.format(FMT_DDMMM).toUpperCase() + "|" + cleanSt + "|" + cleanOpt, code);
                LocalDate today = LocalDate.now();
                if (!expDate.isBefore(today)) {
                    String nKey = "OPT|" + underlying + "|NEAREST|" + cleanSt + "|" + cleanOpt;
                    LocalDate prevBest = nearestMap.get(nKey);
                    if (prevBest == null || expDate.isBefore(prevBest)) {
                        nearestMap.put(nKey, expDate);
                        map.put(nKey, code);
                    }
                }
            } else {
                map.putIfAbsent("OPT|" + underlying + "|NEAREST|" + cleanSt + "|" + cleanOpt, code);
            }
        } else if (!underlying.isEmpty() && inst.startsWith("FUT")) {
            LocalDate today = LocalDate.now();
            if (expDate != null && !expDate.isBefore(today)) {
                String fKey = "FUT|" + underlying + "|NEAREST";
                LocalDate prevBest = nearestMap.get(fKey);
                if (prevBest == null || expDate.isBefore(prevBest)) {
                    nearestMap.put(fKey, expDate);
                    map.put(fKey, code);
                }
            } else if (expDate == null) {
                map.putIfAbsent("FUT|" + underlying + "|NEAREST", code);
            }
        }
    }

    private static LocalDate parseDate(String raw) {
        if (raw == null || raw.isBlank()) return null;
        String clean = raw.trim().split("\\s+")[0];
        for (DateTimeFormatter fmt : EXPIRY_FORMATS) {
            try {
                return LocalDate.parse(clean, fmt);
            } catch (Exception ignored) {}
        }
        return null;
    }

    private static String cleanStrike(String raw) {
        if (raw == null || raw.isBlank()) return "";
        try {
            double d = Double.parseDouble(raw.trim());
            if (d <= 0) return "";
            if (Math.abs(d - Math.rint(d)) < 1e-6) {
                return String.valueOf((long) Math.rint(d));
            }
            return java.math.BigDecimal.valueOf(d).stripTrailingZeros().toPlainString();
        } catch (Exception e) {
            return raw.trim().toUpperCase();
        }
    }

    private int findColumn(String[] headers, String... aliases) {
        for (int i = 0; i < headers.length; i++) {
            String h = headers[i].trim().toLowerCase().replaceAll("[^a-z0-9]", "");
            for (String a : aliases) {
                if (h.equals(a)) return i;
            }
        }
        return -1;
    }

    private String[] splitCsvLine(String line) {
        String[] parts = line.split(",(?=(?:[^\"]*\"[^\"]*\")*[^\"]*$)", -1);
        for (int i = 0; i < parts.length; i++) {
            parts[i] = parts[i].trim().replaceAll("^\"|\"$", "");
        }
        return parts;
    }
}
