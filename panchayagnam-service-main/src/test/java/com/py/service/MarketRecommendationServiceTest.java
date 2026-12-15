package com.py.service;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

import java.util.*;

import static org.junit.jupiter.api.Assertions.*;

public class MarketRecommendationServiceTest {

    private final MarketRecommendationService service = new MarketRecommendationService();

    private Map<String, Object> quote(double ltp, double prevClose, double high, double low, long volume) {
        Map<String, Object> q = new LinkedHashMap<>();
        q.put("ltp", ltp);
        q.put("prevClose", prevClose);
        q.put("high", high);
        q.put("low", low);
        q.put("changePct", ((ltp - prevClose) / prevClose) * 100.0);
        q.put("volume", volume);
        return q;
    }

    private List<Map<String, Object>> trendingCandles(int count, double start, double step, double lastVolMultiplier) {
        List<Map<String, Object>> list = new ArrayList<>();
        double price = start;
        for (int i = 0; i < count; i++) {
            double o = price;
            double c = price + step;
            double h = Math.max(o, c) + Math.abs(step) * 0.4;
            double l = Math.min(o, c) - Math.abs(step) * 0.4;
            long vol = (i == count - 1) ? (long) (100_000L * lastVolMultiplier) : 100_000L;
            Map<String, Object> bar = new LinkedHashMap<>();
            bar.put("open", o);
            bar.put("high", h);
            bar.put("low", l);
            bar.put("close", c);
            bar.put("volume", vol);
            list.add(bar);
            price = c;
        }
        return list;
    }

    @Test
    @DisplayName("Dynamic candidate selection adapts completely when market leaders rotate from IT/Defence to Metals/Auto")
    void testDynamicRotationAcrossMarketSessions() {
        Map<String, Map<String, Object>> day1Quotes = new LinkedHashMap<>();
        day1Quotes.put("NIFTY", quote(25850, 25600, 25900, 25580, 0));
        day1Quotes.put("BANKNIFTY", quote(54200, 53900, 54300, 53800, 0));
        day1Quotes.put("HAL", quote(4550, 4350, 4560, 4340, 3_500_000L));
        day1Quotes.put("COFORGE", quote(7600, 7250, 7620, 7230, 2_200_000L));
        day1Quotes.put("TRENT", quote(6800, 6500, 6820, 6480, 2_900_000L));
        day1Quotes.put("RELIANCE", quote(1300, 1299, 1305, 1294, 500_000L));
        day1Quotes.put("HDFCBANK", quote(1720, 1720, 1725, 1714, 400_000L));

        var regime1 = service.computeMarketRegime(day1Quotes);
        assertTrue(regime1.regime().contains("BULLISH"));
        List<String> picksDay1 = service.selectDynamicCandidates(day1Quotes, regime1, 3);
        assertEquals(3, picksDay1.size());
        assertEquals("COFORGE", picksDay1.get(0));
        assertTrue(picksDay1.containsAll(List.of("HAL", "COFORGE", "TRENT")));

        // Next session: market turns bearish and rotates to Metals/Bank breakdown
        Map<String, Map<String, Object>> day2Quotes = new LinkedHashMap<>();
        day2Quotes.put("NIFTY", quote(25350, 25700, 25710, 25320, 0));
        day2Quotes.put("BANKNIFTY", quote(53100, 54000, 54020, 53050, 0));
        day2Quotes.put("VEDL", quote(440, 468, 469, 438, 9_500_000L));
        day2Quotes.put("INDUSINDBK", quote(1010, 1080, 1082, 1005, 6_400_000L));
        day2Quotes.put("HAL", quote(4550, 4550, 4560, 4540, 150_000L));

        var regime2 = service.computeMarketRegime(day2Quotes);
        assertTrue(regime2.regime().contains("BEARISH"));
        List<String> picksDay2 = service.selectDynamicCandidates(day2Quotes, regime2, 2);
        assertTrue(picksDay2.contains("VEDL") || picksDay2.contains("INDUSINDBK"));
        assertFalse(picksDay2.equals(picksDay1));
    }

    @Test
    @DisplayName("Multi-factor scorer produces STRONG BUY on uptrend+VWAP+vol surge and STRONG SELL on breakdown with consistent levels")
    void testSignalLevelsAndRanking() {
        var bullRegime = new MarketRecommendationService.MarketRegime(
                "STRONG BULLISH", 25800, 0.9, 54100, 0.8, 13.2, 68, 22, 90, 0.75, List.of());

        List<Map<String, Object>> bull15m = trendingCandles(35, 1000.0, 4.0, 2.3);
        List<Map<String, Object>> bull1d = trendingCandles(35, 920.0, 6.0, 1.8);
        double bullLtp = ((Number) bull15m.get(bull15m.size() - 1).get("close")).doubleValue();
        Map<String, Object> bullQ = quote(bullLtp, bullLtp - 28.0, bullLtp + 2.0, bullLtp - 35.0, 4_200_000L);

        Map<String, Object> bullOut = service.analyzeCandidate("TRENT", "TRENT", bullQ, bull15m, bull1d, bullRegime, "Intraday");
        assertNotNull(bullOut);
        assertTrue(String.valueOf(bullOut.get("signal")).contains("BUY"));
        assertTrue(((Number) bullOut.get("confidence")).intValue() >= 76);
        assertTrue(((Number) bullOut.get("stopLoss")).doubleValue() < ((Number) bullOut.get("entryLow")).doubleValue());
        assertTrue(((Number) bullOut.get("target1")).doubleValue() > ((Number) bullOut.get("entryHigh")).doubleValue());
        assertTrue(((Number) bullOut.get("target2")).doubleValue() > ((Number) bullOut.get("target1")).doubleValue());

        var bearRegime = new MarketRecommendationService.MarketRegime(
                "STRONG BEARISH", 25200, -1.1, 52900, -1.2, 17.5, 18, 72, 90, 0.20, List.of());
        List<Map<String, Object>> bear15m = trendingCandles(35, 1000.0, -4.0, 2.2);
        List<Map<String, Object>> bear1d = trendingCandles(35, 1100.0, -5.0, 1.9);
        double bearLtp = ((Number) bear15m.get(bear15m.size() - 1).get("close")).doubleValue();
        Map<String, Object> bearQ = quote(bearLtp, bearLtp + 26.0, bearLtp + 30.0, bearLtp - 1.5, 5_100_000L);

        Map<String, Object> bearOut = service.analyzeCandidate("VEDL", "VEDL", bearQ, bear15m, bear1d, bearRegime, "Intraday");
        assertNotNull(bearOut);
        assertTrue(String.valueOf(bearOut.get("signal")).contains("SELL"));
        assertTrue(((Number) bearOut.get("stopLoss")).doubleValue() > ((Number) bearOut.get("entryHigh")).doubleValue());
        assertTrue(((Number) bearOut.get("target1")).doubleValue() < ((Number) bearOut.get("entryLow")).doubleValue());
        assertTrue(((Number) bearOut.get("target2")).doubleValue() < ((Number) bearOut.get("target1")).doubleValue());

        // Weak HOLD item gets filtered out when high-conviction directional setups exist
        Map<String, Object> weakHold = new LinkedHashMap<>(bullOut);
        weakHold.put("symbol", "FLAT");
        weakHold.put("signal", "HOLD");
        weakHold.put("confidence", 52);

        List<Map<String, Object>> best = service.rankAndSelectBest(List.of(weakHold, bullOut, bearOut), 10);
        assertEquals(2, best.size());
        assertFalse(best.stream().anyMatch(m -> "FLAT".equals(m.get("symbol"))));
    }

    @Test
    @DisplayName("Intraday, Swing, and Positional categories produce distinct horizons, product types, and scaled targets")
    void testIntradaySwingPositionalScaling() {
        var bullRegime = new MarketRecommendationService.MarketRegime(
                "STRONG BULLISH", 25800, 0.9, 54100, 0.8, 13.2, 68, 22, 90, 0.75, List.of());

        List<Map<String, Object>> bull15m = trendingCandles(35, 1000.0, 3.0, 2.1);
        List<Map<String, Object>> bull1d = trendingCandles(40, 880.0, 8.0, 1.9);
        double ltp = ((Number) bull15m.get(bull15m.size() - 1).get("close")).doubleValue();
        Map<String, Object> q = quote(ltp, ltp - 18.0, ltp + 3.0, ltp - 20.0, 3_200_000L);

        Map<String, Object> intra = service.analyzeCandidate("HAL", "HAL", q, bull15m, bull1d, bullRegime, "Intraday", "INTRADAY");
        Map<String, Object> swing = service.analyzeCandidate("HAL", "HAL", q, bull15m, bull1d, bullRegime, "Swing", "SWING");
        Map<String, Object> pos = service.analyzeCandidate("HAL", "HAL", q, bull15m, bull1d, bullRegime, "Positional", "POSITIONAL");

        assertNotNull(intra);
        assertNotNull(swing);
        assertNotNull(pos);
        assertEquals("INTRADAY", intra.get("category"));
        assertEquals("MIS", intra.get("productType"));
        assertEquals("SWING", swing.get("category"));
        assertEquals("CNC", swing.get("productType"));
        assertEquals("POSITIONAL", pos.get("category"));
        assertEquals("CNC", pos.get("productType"));

        double intraT1 = ((Number) intra.get("target1")).doubleValue();
        double swingT1 = ((Number) swing.get("target1")).doubleValue();
        double posT1 = ((Number) pos.get("target1")).doubleValue();
        assertTrue(swingT1 > intraT1, "Swing target should exceed intraday target");
        assertTrue(posT1 > swingT1, "Positional target should exceed swing target");
    }
}
