package com.py.service;

import org.springframework.stereotype.Service;

import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.*;

/**
 * Dynamic multi-factor NSE market screener & predictor.
 * Computes morning BUY/SELL/SL/Target levels once per IST trading day anchored
 * strictly to yesterday's completed market close, daily ATR, daily EMAs, daily RSI,
 * yesterday's floor pivot, and 20-day volume/breakout structure.
 */
@Service
public class MarketRecommendationService {

    private static final ZoneId IST = ZoneId.of("Asia/Kolkata");

    private static final Set<String> INDEX_SYMBOLS = Set.of(
            "NIFTY", "BANKNIFTY", "SENSEX", "INDIAVIX", "FINNIFTY", "MIDCPNIFTY",
            "NIFTYIT", "NIFTYAUTO", "NIFTYPHARMA", "NIFTYMETAL", "NIFTYENERGY", "NIFTYFMCG", "BANKEX"
    );

    private static final List<String> SECTOR_SYMBOLS = List.of(
            "NIFTYIT", "NIFTYAUTO", "NIFTYPHARMA", "NIFTYMETAL", "NIFTYENERGY", "NIFTYFMCG"
    );

    public record MarketRegime(
            String regime,
            double niftyLtp,
            double niftyPct,
            double bankNiftyLtp,
            double bankNiftyPct,
            double vix,
            int advancers,
            int decliners,
            int totalStocks,
            double breadthRatio,
            List<Map<String, Object>> topSectors
    ) {
        public Map<String, Object> toMap() {
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("regime", regime);
            m.put("niftyLtp", round2(niftyLtp));
            m.put("niftyPct", round2(niftyPct));
            m.put("bankNiftyLtp", round2(bankNiftyLtp));
            m.put("bankNiftyPct", round2(bankNiftyPct));
            m.put("vix", round2(vix));
            m.put("advancers", advancers);
            m.put("decliners", decliners);
            m.put("totalStocks", totalStocks);
            m.put("breadthPct", Math.round(breadthRatio * 100.0));
            m.put("topSectors", topSectors);
            return m;
        }
    }

    public MarketRegime computeMarketRegime(Map<String, Map<String, Object>> liveQuotes) {
        if (liveQuotes == null || liveQuotes.isEmpty()) {
            return new MarketRegime("NEUTRAL", 0, 0, 0, 0, 0, 0, 0, 0, 0.5, List.of());
        }

        double niftyLtp = dbl(liveQuotes.get("NIFTY"), "ltp");
        double niftyPct = computePct(liveQuotes.get("NIFTY"));
        double bankLtp = dbl(liveQuotes.get("BANKNIFTY"), "ltp");
        double bankPct = computePct(liveQuotes.get("BANKNIFTY"));
        double vix = dbl(liveQuotes.get("INDIAVIX"), "ltp");

        int adv = 0, dec = 0, total = 0;
        for (Map.Entry<String, Map<String, Object>> entry : liveQuotes.entrySet()) {
            String sym = entry.getKey() != null ? entry.getKey().toUpperCase() : "";
            if (INDEX_SYMBOLS.contains(sym)) continue;
            Map<String, Object> q = entry.getValue();
            double ltp = dbl(q, "ltp");
            if (ltp <= 0) continue;
            total++;
            double pct = computePct(q);
            if (pct > 0.05) adv++;
            else if (pct < -0.05) dec++;
        }

        double ratio = total > 0 ? (double) adv / total : 0.5;
        String regime;
        if (ratio >= 0.65 || (niftyPct >= 0.65 && adv > dec)) {
            regime = "STRONG BULLISH";
        } else if (ratio >= 0.53 && niftyPct >= 0.10) {
            regime = "BULLISH";
        } else if (ratio <= 0.35 || (niftyPct <= -0.65 && dec > adv)) {
            regime = "STRONG BEARISH";
        } else if (ratio <= 0.47 && niftyPct <= -0.10) {
            regime = "BEARISH";
        } else if (vix >= 18.0) {
            regime = "HIGH VOLATILITY";
        } else {
            regime = "SELECTIVE / RANGEBOUND";
        }

        List<Map<String, Object>> sectors = new ArrayList<>();
        for (String sec : SECTOR_SYMBOLS) {
            Map<String, Object> sq = liveQuotes.get(sec);
            double ltp = dbl(sq, "ltp");
            if (ltp <= 0) continue;
            double pct = computePct(sq);
            Map<String, Object> item = new LinkedHashMap<>();
            item.put("symbol", sec);
            item.put("label", sec.replace("NIFTY", "NIFTY "));
            item.put("ltp", round2(ltp));
            item.put("changePct", round2(pct));
            sectors.add(item);
        }
        sectors.sort((a, b) -> Double.compare(
                Math.abs(dbl(b, "changePct")),
                Math.abs(dbl(a, "changePct"))));

        return new MarketRegime(regime, niftyLtp, niftyPct, bankLtp, bankPct, vix, adv, dec, total, ratio, sectors);
    }

    public List<String> selectDynamicCandidates(
            Map<String, Map<String, Object>> liveQuotes,
            MarketRegime regime,
            int maxEquities) {
        return selectDynamicCandidates(liveQuotes, regime, maxEquities, "ALL");
    }

    public List<String> selectDynamicCandidates(
            Map<String, Map<String, Object>> liveQuotes,
            MarketRegime regime,
            int maxEquities,
            String category) {
        if (liveQuotes == null || liveQuotes.isEmpty() || maxEquities <= 0) {
            return List.of();
        }
        String normCat = normalizeCategory(category);

        record ScoredSym(String sym, double bullRank, double bearRank, double rangeActivity, double trendQuality) {}
        List<ScoredSym> pool = new ArrayList<>();

        for (Map.Entry<String, Map<String, Object>> entry : liveQuotes.entrySet()) {
            String sym = entry.getKey() != null ? entry.getKey().trim().toUpperCase() : "";
            if (sym.isEmpty() || INDEX_SYMBOLS.contains(sym)) continue;
            Map<String, Object> q = entry.getValue();
            double ltp = dbl(q, "ltp");
            if (ltp <= 0) continue;

            double high = dbl(q, "high");
            double low = dbl(q, "low");
            double pct = computePct(q);
            double vol = dbl(q, "volume");
            double range = (high > low && ltp > 0) ? ((high - low) / ltp) * 100.0 : Math.abs(pct);
            double clv = (high > low) ? clamp((ltp - low) / (high - low), 0.0, 1.0) : 0.5;
            double volFactor = vol > 0 ? Math.min(2.5, Math.log10(vol + 10.0) / 3.0) : 1.0;

            double bullRank = (pct > 0 ? (pct * 2.0 + clv * 1.5) : (pct + clv * 0.5)) * volFactor + (range * 0.35);
            double bearRank = (pct < 0 ? ((-pct) * 2.0 + (1.0 - clv) * 1.5) : (-pct + (1.0 - clv) * 0.5)) * volFactor + (range * 0.35);
            double activity = (Math.abs(pct) * 1.8 + range * 1.2) * volFactor;

            // Swing/Positional prefers clean trend continuation with healthy close near high/low & high liquidity,
            // rather than noisy one-candle whipsaws.
            double directionalEdge = pct >= 0 ? (clv * 2.2 + Math.min(4.0, pct)) : ((1.0 - clv) * 2.2 + Math.min(4.0, -pct));
            double trendQuality = "POSITIONAL".equals(normCat)
                    ? (directionalEdge * 1.4 + volFactor * 1.6 - Math.max(0.0, range - 5.5) * 0.4)
                    : ("SWING".equals(normCat)
                        ? (directionalEdge * 1.3 + activity * 0.75 + volFactor)
                        : (activity * 1.15 + Math.max(bullRank, bearRank) * 0.6));

            pool.add(new ScoredSym(sym, bullRank, bearRank, activity, trendQuality));
        }

        List<ScoredSym> byBull = pool.stream()
                .sorted((a, b) -> Double.compare(b.bullRank(), a.bullRank()))
                .toList();
        List<ScoredSym> byBear = pool.stream()
                .sorted((a, b) -> Double.compare(b.bearRank(), a.bearRank()))
                .toList();
        List<ScoredSym> byActivity = pool.stream()
                .sorted((a, b) -> Double.compare(b.rangeActivity(), a.rangeActivity()))
                .toList();
        List<ScoredSym> byTrend = pool.stream()
                .sorted((a, b) -> Double.compare(b.trendQuality(), a.trendQuality()))
                .toList();

        boolean bearBias = regime != null && regime.regime().contains("BEARISH");
        LinkedHashSet<String> chosen = new LinkedHashSet<>();

        if ("SWING".equals(normCat) || "POSITIONAL".equals(normCat)) {
            int trendQuota = (maxEquities * 2) / 3;
            for (ScoredSym s : byTrend) {
                if (chosen.size() >= trendQuota) break;
                chosen.add(s.sym());
            }
            List<ScoredSym> secondary = bearBias ? byBear : byBull;
            for (ScoredSym s : secondary) {
                if (chosen.size() >= maxEquities) break;
                chosen.add(s.sym());
            }
            for (ScoredSym s : byActivity) {
                if (chosen.size() >= maxEquities) break;
                chosen.add(s.sym());
            }
            return new ArrayList<>(chosen);
        }

        int primaryQuota = bearBias ? (maxEquities / 4) : (maxEquities / 2);
        int secondaryQuota = bearBias ? (maxEquities / 2) : (maxEquities / 4);

        for (ScoredSym s : byBull) {
            if (chosen.size() >= primaryQuota) break;
            chosen.add(s.sym());
        }
        for (ScoredSym s : byBear) {
            if (chosen.size() >= primaryQuota + secondaryQuota) break;
            chosen.add(s.sym());
        }
        for (ScoredSym s : byActivity) {
            if (chosen.size() >= maxEquities) break;
            chosen.add(s.sym());
        }
        return new ArrayList<>(chosen);
    }

    public static String normalizeCategory(String raw) {
        if (raw == null || raw.isBlank()) return "ALL";
        String u = raw.trim().toUpperCase(Locale.ROOT);
        if (u.contains("INTRA") || u.contains("INTER")) return "INTRADAY";
        if (u.contains("POS")) return "POSITIONAL";
        if (u.contains("SWING")) return "SWING";
        return "ALL";
    }

    public Map<String, Object> analyzeCandidate(
            String symbol,
            String displayName,
            Map<String, Object> quote,
            List<Map<String, Object>> intraday15m,
            List<Map<String, Object>> daily1d,
            MarketRegime regime,
            String defaultHorizon) {
        return analyzeCandidate(symbol, displayName, quote, intraday15m, daily1d, regime, defaultHorizon, "ALL");
    }

    public Map<String, Object> analyzeCandidate(
            String symbol,
            String displayName,
            Map<String, Object> quote,
            List<Map<String, Object>> intraday15m,
            List<Map<String, Object>> daily1d,
            MarketRegime regime,
            String defaultHorizon,
            String requestedCategory) {

        String normCat = normalizeCategory(requestedCategory);
        double ltp = dbl(quote, "ltp");
        double rawPrevClose = dbl(quote, "prevClose");
        double prevClose = rawPrevClose;
        if (ltp <= 0 && intraday15m != null && !intraday15m.isEmpty()) {
            ltp = dbl(intraday15m.get(intraday15m.size() - 1), "close");
        }
        if (ltp <= 0 && daily1d != null && !daily1d.isEmpty()) {
            ltp = dbl(daily1d.get(daily1d.size() - 1), "close");
        }
        if (ltp <= 0) return null;
        if (prevClose <= 0) prevClose = ltp;
        double changePct = quote != null ? computePct(quote) : (((ltp - prevClose) / prevClose) * 100.0);

        // Trim today's still-forming daily bar so all signals & BUY/SELL/SL/Target levels
        // lock strictly to YESTERDAY'S completed daily market structure (once per morning).
        List<Map<String, Object>> yestDaily = trimToYesterdayCompletedCandles(daily1d);
        double anchorPrice = rawPrevClose > 0 ? rawPrevClose : prevClose;
        double yestHigh = anchorPrice * 1.01;
        double yestLow = anchorPrice * 0.99;
        if (!yestDaily.isEmpty()) {
            Map<String, Object> lastY = yestDaily.get(yestDaily.size() - 1);
            double yc = dbl(lastY, "close");
            double yh = dbl(lastY, "high");
            double yl = dbl(lastY, "low");
            if (rawPrevClose <= 0 && yc > 0) anchorPrice = yc;
            if (yh > 0) yestHigh = yh;
            if (yl > 0) yestLow = yl;
        }
        if (anchorPrice <= 0) anchorPrice = ltp;

        double ema9 = anchorPrice;
        double ema21 = anchorPrice;
        double ema20D = anchorPrice;
        double ema50D = anchorPrice;
        double rsi1D = 50.0;
        double dailyAtr = Math.max(yestHigh > yestLow ? (yestHigh - yestLow) : anchorPrice * 0.018, anchorPrice * 0.014);
        double intraAtr = Math.max(Math.min(dailyAtr * 0.72, anchorPrice * 0.032), anchorPrice * 0.009);
        double yestPivot = (yestHigh + yestLow + anchorPrice) / 3.0;
        double volSurge = 1.0;
        double macdHist = 0.0;
        boolean dailyBreakoutUp = false;
        boolean dailyBreakdownDown = false;
        double yestChangePct = 0.0;

        List<Map<String, Object>> eodSource = yestDaily.size() >= 10
                ? yestDaily
                : (daily1d != null && daily1d.size() >= 10 ? daily1d : (intraday15m != null ? intraday15m : List.of()));

        if (eodSource.size() >= 10) {
            List<Double> dCloses = extract(eodSource, "close");
            List<Double> dHighs = extract(eodSource, "high");
            List<Double> dLows = extract(eodSource, "low");
            List<Double> dVols = extract(eodSource, "volume");

            ema9 = calcEma(dCloses, 9);
            ema21 = calcEma(dCloses, Math.min(21, dCloses.size()));
            ema20D = calcEma(dCloses, Math.min(20, dCloses.size()));
            ema50D = calcEma(dCloses, Math.min(50, dCloses.size()));
            rsi1D = calcRsi(dCloses, Math.min(14, Math.max(5, dCloses.size() - 1)));
            double dAtr = calcAtr(dHighs, dLows, dCloses, Math.min(14, Math.max(5, dCloses.size() - 1)));
            if (dAtr > 0) {
                dailyAtr = dAtr;
                intraAtr = clamp(dAtr * 0.72, anchorPrice * 0.009, anchorPrice * 0.035);
            }
            volSurge = calcVolumeSurge(dVols);
            macdHist = calcMacdHistogram(dCloses);
            if (dCloses.size() >= 2 && dCloses.get(dCloses.size() - 2) > 0) {
                yestChangePct = ((anchorPrice - dCloses.get(dCloses.size() - 2)) / dCloses.get(dCloses.size() - 2)) * 100.0;
            }

            int dStart = Math.max(0, dHighs.size() - 21);
            int dEnd = dHighs.size() - 1;
            if (dEnd > dStart) {
                double prev20H = Double.MIN_VALUE;
                double prev20L = Double.MAX_VALUE;
                for (int i = dStart; i < dEnd; i++) {
                    prev20H = Math.max(prev20H, dHighs.get(i));
                    prev20L = Math.min(prev20L, dLows.get(i));
                }
                dailyBreakoutUp = anchorPrice >= prev20H * 0.996;
                dailyBreakdownDown = anchorPrice <= prev20L * 1.004;
            }
        }

        double yestClv = (yestHigh > yestLow) ? clamp((anchorPrice - yestLow) / (yestHigh - yestLow), 0.0, 1.0) : 0.5;

        int bullPts = 0;
        int bearPts = 0;
        int intraStrength = 0;
        int dailyStrength = 0;
        List<String> bullReasons = new ArrayList<>();
        List<String> bearReasons = new ArrayList<>();

        // 1. Yesterday EOD EMA9 vs EMA21 momentum
        if (ema9 > ema21 && anchorPrice >= ema9 * 0.993) {
            int w = "POSITIONAL".equals(normCat) ? 14 : 20;
            bullPts += w;
            intraStrength += 16;
            bullReasons.add("Prev Close ₹" + round2(anchorPrice) + " > EMA9/21");
        } else if (ema9 < ema21 && anchorPrice <= ema9 * 1.007) {
            int w = "POSITIONAL".equals(normCat) ? 14 : 20;
            bearPts += w;
            intraStrength += 16;
            bearReasons.add("Prev Close ₹" + round2(anchorPrice) + " < EMA9/21");
        }

        // 2. Daily EMA20 vs EMA50 structural trend (as of yesterday close)
        if (ema20D > ema50D && anchorPrice >= ema20D * 0.990) {
            int w = ("POSITIONAL".equals(normCat) || "SWING".equals(normCat)) ? 28 : 18;
            bullPts += w;
            dailyStrength += 24;
            bullReasons.add("Daily EMA20 > EMA50 uptrend");
        } else if (ema20D < ema50D && anchorPrice <= ema20D * 1.010) {
            int w = ("POSITIONAL".equals(normCat) || "SWING".equals(normCat)) ? 28 : 18;
            bearPts += w;
            dailyStrength += 24;
            bearReasons.add("Daily EMA20 < EMA50 downtrend");
        }

        // 3. Yesterday Floor Pivot positioning ((PrevH + PrevL + PrevC) / 3)
        if (anchorPrice >= yestPivot * 1.001) {
            int w = "INTRADAY".equals(normCat) ? 18 : 12;
            bullPts += w;
            intraStrength += 12;
            bullReasons.add("Above Yest Pivot ₹" + round2(yestPivot));
        } else if (anchorPrice <= yestPivot * 0.999) {
            int w = "INTRADAY".equals(normCat) ? 18 : 12;
            bearPts += w;
            intraStrength += 12;
            bearReasons.add("Below Yest Pivot ₹" + round2(yestPivot));
        }

        // 4. Daily RSI(14) momentum band (as of yesterday's completed bar)
        double activeRsi = rsi1D;
        if (activeRsi >= 53 && activeRsi <= 73) {
            bullPts += 20;
            bullReasons.add("Daily RSI " + Math.round(activeRsi));
        } else if (activeRsi > 73 && activeRsi <= 82) {
            bullPts += 10;
            bullReasons.add("Strong Daily RSI " + Math.round(activeRsi));
        } else if (activeRsi <= 47 && activeRsi >= 27) {
            bearPts += 20;
            bearReasons.add("Bearish Daily RSI " + Math.round(activeRsi));
        } else if (activeRsi < 27 && activeRsi >= 18) {
            bearPts += 10;
            bearReasons.add("Oversold Daily RSI " + Math.round(activeRsi));
        }

        // 5. Daily MACD momentum confirmation
        if (macdHist > 0) {
            bullPts += 10;
            dailyStrength += 10;
        } else if (macdHist < 0) {
            bearPts += 10;
            dailyStrength += 10;
        }

        // 6. Yesterday's EOD volume surge & 20-day range close quality
        String setupTag = "Morning EOD Plan";
        if (volSurge >= 1.50) {
            if (yestChangePct >= 0) {
                bullPts += 14;
                bullReasons.add(round2(volSurge) + "x prev-day volume");
            } else {
                bearPts += 14;
                bearReasons.add(round2(volSurge) + "x prev-day sell vol");
            }
            intraStrength += 10;
            setupTag = "Volume Breakout";
        } else if (volSurge >= 1.15) {
            if (yestChangePct >= 0) bullPts += 8;
            else bearPts += 8;
        }

        if (dailyBreakoutUp || (yestClv >= 0.72 && yestChangePct >= 0.4)) {
            bullPts += 16;
            dailyStrength += 14;
            bullReasons.add(dailyBreakoutUp ? "20-Day high breakout" : "Strong prev close near high");
            setupTag = dailyBreakoutUp ? "20D EOD Breakout" : "Prev High Strength";
        } else if (dailyBreakdownDown || (yestClv <= 0.28 && yestChangePct <= -0.4)) {
            bearPts += 16;
            dailyStrength += 14;
            bearReasons.add(dailyBreakdownDown ? "20-Day low breakdown" : "Weak prev close near low");
            setupTag = dailyBreakdownDown ? "20D EOD Breakdown" : "Prev Low Weakness";
        }

        // 7. Broad market regime alignment (only applied once in morning build)
        boolean regimeBull = regime != null && regime.regime().contains("BULLISH");
        boolean regimeBear = regime != null && regime.regime().contains("BEARISH");
        if (regimeBull) {
            bullPts += 6;
        } else if (regimeBear) {
            bearPts += 6;
        }

        String assignedCategory;
        if (!"ALL".equals(normCat)) {
            assignedCategory = normCat;
        } else if ("Intraday Index".equalsIgnoreCase(defaultHorizon)) {
            assignedCategory = "INTRADAY";
        } else if (dailyStrength >= intraStrength + 10 && Math.abs(yestChangePct) < 2.2) {
            assignedCategory = Math.abs(ema20D - ema50D) / anchorPrice > 0.025 ? "POSITIONAL" : "SWING";
        } else if (dailyStrength >= intraStrength && (setupTag.contains("20D") || volSurge < 1.35)) {
            assignedCategory = "SWING";
        } else {
            assignedCategory = "INTRADAY";
        }

        double effAtr = switch (assignedCategory) {
            case "POSITIONAL" -> Math.max(dailyAtr * 1.9, anchorPrice * 0.032);
            case "SWING" -> Math.max(dailyAtr * 1.25, anchorPrice * 0.020);
            default -> intraAtr;
        };
        String horizon = switch (assignedCategory) {
            case "POSITIONAL" -> "Positional (2-8 Weeks)";
            case "SWING" -> "Swing (3-10 Days)";
            default -> "Intraday (Today)";
        };
        if ("Intraday Index".equalsIgnoreCase(defaultHorizon)) {
            horizon = defaultHorizon;
        }
        String productType = "INTRADAY".equals(assignedCategory) ? "MIS" : "CNC";

        String signal;
        int confidence;
        double entryLow, entryHigh, stopLoss, target1, target2;
        List<String> finalReasons;

        // Lock Entry, SL, Target 1 & Target 2 strictly around YESTERDAY'S close/pivot (anchorPrice)
        if (bullPts >= 66 && bullPts - bearPts >= 20) {
            signal = "STRONG BUY";
            confidence = (int) clamp(64 + (bullPts - bearPts) * 0.44, 76, 95);
            entryLow = round2(Math.max(anchorPrice - (effAtr * 0.25), anchorPrice * 0.985));
            entryHigh = round2(anchorPrice + (effAtr * 0.12));
            stopLoss = round2(anchorPrice - (effAtr * 1.10));
            target1 = round2(anchorPrice + (effAtr * 2.15));
            target2 = round2(anchorPrice + (effAtr * 3.35));
            finalReasons = bullReasons;
        } else if (bullPts > bearPts && bullPts >= 46 && bullPts - bearPts >= 10) {
            signal = "BUY";
            confidence = (int) clamp(58 + (bullPts - bearPts) * 0.44, 65, 86);
            entryLow = round2(Math.max(anchorPrice - (effAtr * 0.30), anchorPrice * 0.98));
            entryHigh = round2(anchorPrice + (effAtr * 0.10));
            stopLoss = round2(anchorPrice - (effAtr * 1.05));
            target1 = round2(anchorPrice + (effAtr * 1.95));
            target2 = round2(anchorPrice + (effAtr * 2.95));
            finalReasons = bullReasons;
        } else if (bearPts >= 66 && bearPts - bullPts >= 20) {
            signal = "STRONG SELL";
            confidence = (int) clamp(64 + (bearPts - bullPts) * 0.44, 76, 95);
            entryLow = round2(anchorPrice - (effAtr * 0.12));
            entryHigh = round2(Math.min(anchorPrice + (effAtr * 0.25), anchorPrice * 1.015));
            stopLoss = round2(anchorPrice + (effAtr * 1.10));
            target1 = round2(anchorPrice - (effAtr * 2.15));
            target2 = round2(anchorPrice - (effAtr * 3.35));
            finalReasons = bearReasons;
        } else if (bearPts > bullPts && bearPts >= 46 && bearPts - bullPts >= 10) {
            signal = "SELL";
            confidence = (int) clamp(58 + (bearPts - bullPts) * 0.44, 65, 86);
            entryLow = round2(anchorPrice - (effAtr * 0.10));
            entryHigh = round2(Math.min(anchorPrice + (effAtr * 0.30), anchorPrice * 1.02));
            stopLoss = round2(anchorPrice + (effAtr * 1.05));
            target1 = round2(anchorPrice - (effAtr * 1.95));
            target2 = round2(anchorPrice - (effAtr * 2.95));
            finalReasons = bearReasons;
        } else {
            signal = "HOLD";
            confidence = (int) clamp(48 + Math.abs(bullPts - bearPts), 48, 60);
            entryLow = round2(anchorPrice - (effAtr * 0.30));
            entryHigh = round2(anchorPrice + (effAtr * 0.20));
            stopLoss = round2(anchorPrice - (effAtr * 1.00));
            target1 = round2(anchorPrice + (effAtr * 1.55));
            target2 = round2(anchorPrice + (effAtr * 2.30));
            finalReasons = bullPts >= bearPts ? bullReasons : bearReasons;
        }

        double anchorMid = (entryLow + entryHigh) / 2.0;
        if (anchorMid <= 0) anchorMid = anchorPrice;
        double risk = Math.abs(anchorMid - stopLoss);
        double reward = Math.abs(target1 - anchorMid);
        double riskReward = risk > 0 ? round2(reward / risk) : 1.8;
        double expectedGainPct = anchorMid > 0 ? round2((Math.abs(target1 - anchorMid) / anchorMid) * 100.0) : 0.0;

        Map<String, Object> item = new LinkedHashMap<>();
        item.put("symbol", symbol);
        item.put("displayName", displayName);
        item.put("category", assignedCategory);
        item.put("productType", productType);
        item.put("signal", signal);
        item.put("confidence", confidence);
        item.put("setupType", setupTag);
        item.put("horizon", horizon);
        item.put("ltp", round2(ltp));
        item.put("changePct", round2(changePct));
        item.put("anchorPrice", round2(anchorPrice));
        item.put("lockedDateIst", LocalDate.now(IST).toString());
        item.put("expectedGainPct", expectedGainPct);
        item.put("entryLow", Math.min(entryLow, entryHigh));
        item.put("entryHigh", Math.max(entryLow, entryHigh));
        item.put("stopLoss", stopLoss);
        item.put("target1", target1);
        item.put("target2", target2);
        item.put("riskReward", riskReward);
        item.put("rsi", round2(activeRsi));
        item.put("dailyRsi", round2(rsi1D));
        item.put("ema9", round2(ema9));
        item.put("ema21", round2(ema21));
        item.put("ema20D", round2(ema20D));
        item.put("ema50D", round2(ema50D));
        item.put("vwap", round2(yestPivot));
        item.put("atr", round2(effAtr));
        item.put("volumeSurge", round2(volSurge));
        item.put("macdSignal", macdHist > 0 ? "BULLISH" : (macdHist < 0 ? "BEARISH" : "NEUTRAL"));
        item.put("reason", finalReasons.isEmpty()
                ? ("Locked Morning Plan · Prev Close ₹" + round2(anchorPrice))
                : String.join(" · ", finalReasons.subList(0, Math.min(3, finalReasons.size()))));
        return item;
    }

    private List<Map<String, Object>> trimToYesterdayCompletedCandles(List<Map<String, Object>> daily1d) {
        if (daily1d == null || daily1d.isEmpty()) return List.of();
        LocalDate todayIst = LocalDate.now(IST);
        List<Map<String, Object>> completed = new ArrayList<>(daily1d.size());
        for (Map<String, Object> c : daily1d) {
            if (c == null) continue;
            LocalDate barDate = parseCandleIstDate(c);
            if (barDate != null && !barDate.isBefore(todayIst)) {
                continue;
            }
            completed.add(c);
        }
        return completed.isEmpty() ? daily1d : completed;
    }

    private LocalDate parseCandleIstDate(Map<String, Object> candle) {
        if (candle == null) return null;
        Object raw = candle.containsKey("time") ? candle.get("time")
                : (candle.containsKey("timestamp") ? candle.get("timestamp") : candle.get("date"));
        if (raw == null) return null;
        if (raw instanceof Number num) {
            long val = num.longValue();
            if (val <= 0) return null;
            Instant inst = val > 10_000_000_000L ? Instant.ofEpochMilli(val) : Instant.ofEpochSecond(val);
            return inst.atZone(IST).toLocalDate();
        }
        String s = raw.toString().trim();
        if (s.isEmpty()) return null;
        try {
            long val = Long.parseLong(s);
            Instant inst = val > 10_000_000_000L ? Instant.ofEpochMilli(val) : Instant.ofEpochSecond(val);
            return inst.atZone(IST).toLocalDate();
        } catch (NumberFormatException ignored) {}
        try {
            if (s.length() >= 10) {
                return LocalDate.parse(s.substring(0, 10));
            }
        } catch (Exception ignored) {}
        return null;
    }

    public List<Map<String, Object>> rankAndSelectBest(List<Map<String, Object>> items, int limit) {
        if (items == null || items.isEmpty()) return List.of();
        List<Map<String, Object>> directional = items.stream()
                .filter(m -> !"HOLD".equalsIgnoreCase(String.valueOf(m.get("signal"))))
                .sorted(recommendationComparator())
                .toList();
        List<Map<String, Object>> result = new ArrayList<>();
        for (Map<String, Object> item : directional) {
            if (result.size() >= limit) break;
            result.add(item);
        }
        if (result.isEmpty()) {
            items.stream()
                    .filter(m -> "HOLD".equalsIgnoreCase(String.valueOf(m.get("signal"))))
                    .sorted(recommendationComparator())
                    .limit(limit)
                    .forEach(result::add);
        }
        return result;
    }

    private Comparator<Map<String, Object>> recommendationComparator() {
        return (a, b) -> {
            int tierDiff = Integer.compare(signalTier(String.valueOf(b.get("signal"))),
                    signalTier(String.valueOf(a.get("signal"))));
            if (tierDiff != 0) return tierDiff;
            int confDiff = Integer.compare(
                    ((Number) b.getOrDefault("confidence", 0)).intValue(),
                    ((Number) a.getOrDefault("confidence", 0)).intValue());
            if (confDiff != 0) return confDiff;
            return Double.compare(dbl(b, "volumeSurge"), dbl(a, "volumeSurge"));
        };
    }

    private int signalTier(String sig) {
        if ("STRONG BUY".equalsIgnoreCase(sig) || "STRONG SELL".equalsIgnoreCase(sig)) return 3;
        if ("BUY".equalsIgnoreCase(sig) || "SELL".equalsIgnoreCase(sig)) return 2;
        return 1;
    }

    private double computePct(Map<String, Object> q) {
        if (q == null) return 0.0;
        double ltp = dbl(q, "ltp");
        double prev = dbl(q, "prevClose");
        double rawPct = dbl(q, "changePct");
        if (prev > 0 && ltp > 0) {
            return ((ltp - prev) / prev) * 100.0;
        }
        return rawPct;
    }

    private double dbl(Map<String, Object> m, String k) {
        if (m == null) return 0.0;
        Object v = m.get(k);
        return v instanceof Number n ? n.doubleValue() : 0.0;
    }

    private List<Double> extract(List<Map<String, Object>> candles, String key) {
        List<Double> out = new ArrayList<>(candles.size());
        for (Map<String, Object> c : candles) {
            out.add(dbl(c, key));
        }
        return out;
    }

    private double calcEma(List<Double> prices, int period) {
        if (prices.isEmpty()) return 0.0;
        double k = 2.0 / (period + 1);
        double ema = prices.get(0);
        for (int i = 1; i < prices.size(); i++) {
            ema = (prices.get(i) * k) + (ema * (1.0 - k));
        }
        return ema;
    }

    private double calcMacdHistogram(List<Double> prices) {
        if (prices == null || prices.size() < 26) return 0.0;
        double k12 = 2.0 / 13.0;
        double k26 = 2.0 / 27.0;
        double k9 = 2.0 / 10.0;
        double ema12 = prices.get(0);
        double ema26 = prices.get(0);
        double signal = 0.0;
        double macd = 0.0;
        for (int i = 1; i < prices.size(); i++) {
            double p = prices.get(i);
            ema12 = (p * k12) + (ema12 * (1.0 - k12));
            ema26 = (p * k26) + (ema26 * (1.0 - k26));
            macd = ema12 - ema26;
            signal = i == 1 ? macd : (macd * k9) + (signal * (1.0 - k9));
        }
        return macd - signal;
    }

    private double calcRsi(List<Double> prices, int period) {
        if (prices.size() <= period) return 50.0;
        double gains = 0.0, losses = 0.0;
        int start = prices.size() - period;
        for (int i = start; i < prices.size(); i++) {
            double diff = prices.get(i) - prices.get(i - 1);
            if (diff >= 0) gains += diff;
            else losses += Math.abs(diff);
        }
        if (losses == 0.0) return 100.0;
        double rs = (gains / period) / (losses / period);
        return 100.0 - (100.0 / (1.0 + rs));
    }

    private double calcAtr(List<Double> highs, List<Double> lows, List<Double> closes, int period) {
        if (closes.size() < 2) return 0.0;
        int start = Math.max(1, closes.size() - period);
        double sum = 0.0;
        int count = 0;
        for (int i = start; i < closes.size(); i++) {
            double tr1 = highs.get(i) - lows.get(i);
            double tr2 = Math.abs(highs.get(i) - closes.get(i - 1));
            double tr3 = Math.abs(lows.get(i) - closes.get(i - 1));
            sum += Math.max(tr1, Math.max(tr2, tr3));
            count++;
        }
        return count > 0 ? sum / count : 0.0;
    }

    private double calcVwap(List<Double> closes, List<Double> highs, List<Double> lows, List<Double> vols) {
        double pv = 0.0, totalV = 0.0;
        int start = Math.max(0, closes.size() - 20);
        for (int i = start; i < closes.size(); i++) {
            double typical = (highs.get(i) + lows.get(i) + closes.get(i)) / 3.0;
            double v = vols.get(i) > 0 ? vols.get(i) : 1.0;
            pv += typical * v;
            totalV += v;
        }
        return totalV > 0 ? pv / totalV : closes.get(closes.size() - 1);
    }

    private double calcVolumeSurge(List<Double> vols) {
        if (vols.size() < 5) return 1.0;
        int start = Math.max(0, vols.size() - 21);
        double sum = 0.0;
        int cnt = 0;
        for (int i = start; i < vols.size() - 1; i++) {
            if (vols.get(i) > 0) {
                sum += vols.get(i);
                cnt++;
            }
        }
        double avg = cnt > 0 ? sum / cnt : 0.0;
        double latest = vols.get(vols.size() - 1);
        if (avg <= 0 || latest <= 0) return 1.0;
        return clamp(latest / avg, 0.2, 6.0);
    }

    private static double clamp(double val, double min, double max) {
        return Math.max(min, Math.min(max, val));
    }

    private static double round2(double v) {
        return Math.round(v * 100.0) / 100.0;
    }
}
