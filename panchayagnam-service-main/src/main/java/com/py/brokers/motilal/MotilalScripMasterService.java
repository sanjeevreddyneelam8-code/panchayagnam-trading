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
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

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
    private final Map<String, Instant> cacheTimestamps = new ConcurrentHashMap<>();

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
            String canonical = LiveMarketDataController.getNormalizedEquityTicker(rawUpper);

            String[] candidates = new String[] {
                canonical + "|EQ",
                rawUpper + "|EQ",
                canonical,
                rawUpper,
                rawUpper.replaceAll("-EQ$", "").replaceAll("\\s+", "")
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
        }
        return fallbackToken;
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

                indexSymbol(map, shortSym, fullSym, inst, code);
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
                indexSymbol(map, shortSym, fullSym, inst, code);
            }
        } catch (Exception e) {
            log.warn("Motilal JSON scrip master fetch failed for {}: {}", moExch, e.getMessage());
        }
        return map;
    }

    private void indexSymbol(Map<String, Integer> map, String shortSym, String fullSym, String inst, int code) {
        if ("EQ".equals(inst)) {
            if (!shortSym.isEmpty()) {
                map.putIfAbsent(shortSym + "|EQ", code);
                map.putIfAbsent(shortSym, code);
            }
            if (!fullSym.isEmpty()) {
                map.putIfAbsent(fullSym + "|EQ", code);
            }
            return;
        }
        if ("BE".equals(inst) || "SM".equals(inst)) {
            if (!shortSym.isEmpty()) map.putIfAbsent(shortSym, code);
            return;
        }
        if (!fullSym.isEmpty()) {
            map.putIfAbsent(fullSym, code);
        }
        if (!shortSym.isEmpty() && inst.isEmpty()) {
            map.putIfAbsent(shortSym, code);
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
