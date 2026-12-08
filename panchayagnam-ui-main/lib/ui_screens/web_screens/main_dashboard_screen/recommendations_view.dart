import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../reusable_widets/order_placement_ticket_dialog.dart';
import '../../../service/live_market_data_service.dart';
import '../../../service/theme_mode_service.dart';

class RecommendationsView extends StatefulWidget {
  const RecommendationsView({super.key});

  @override
  State<RecommendationsView> createState() => _RecommendationsViewState();
}

class _AiStockRecommendation {
  final String symbol;
  final String displayName;
  final String signal; // STRONG BUY, BUY, SELL, HOLD
  final int confidence;
  final double ltp;
  final double changePct;
  final double entryLow;
  final double entryHigh;
  final double stopLoss;
  final double target1;
  final double target2;
  final double rsi;
  final double ema9;
  final double ema21;
  final double atr;
  final String reason;
  final String horizon;

  const _AiStockRecommendation({
    required this.symbol,
    required this.displayName,
    required this.signal,
    required this.confidence,
    required this.ltp,
    required this.changePct,
    required this.entryLow,
    required this.entryHigh,
    required this.stopLoss,
    required this.target1,
    required this.target2,
    required this.rsi,
    required this.ema9,
    required this.ema21,
    required this.atr,
    required this.reason,
    required this.horizon,
  });
}

class _RecommendationsViewState extends State<RecommendationsView> {
  static const List<String> _watchSymbols = [
    'RELIANCE',
    'HDFCBANK',
    'ICICIBANK',
    'INFY',
    'TCS',
    'SBIN',
    'BHARTIARTL',
    'LT',
    'ITC',
    'KOTAKBANK',
    'AXISBANK',
    'BAJFINANCE',
    'TATASTEEL',
    'MARUTI',
    'SUNPHARMA',
    'BEL',
    'HAL',
    'TATAPOWER',
  ];

  bool _isScanning = true;
  String _filterMode = 'ALL'; // ALL, BUY, SELL, HIGH
  String _searchQuery = '';
  DateTime? _lastUpdatedAt;
  final List<_AiStockRecommendation> _items = [];
  _AiStockRecommendation? _niftyPlan;
  _AiStockRecommendation? _bankNiftyPlan;
  Timer? _autoRefreshTimer;

  @override
  void initState() {
    super.initState();
    LiveMarketDataService().addListener(_onQuotesUpdated);
    LiveMarketDataService().start();
    _runAiDailyScan();
    _autoRefreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) _runAiDailyScan(silent: true);
    });
  }

  @override
  void dispose() {
    LiveMarketDataService().removeListener(_onQuotesUpdated);
    _autoRefreshTimer?.cancel();
    super.dispose();
  }

  void _onQuotesUpdated() {
    if (!mounted) return;
    if (_items.isEmpty && !_isScanning) {
      _runAiDailyScan(silent: true);
    }
  }

  Future<void> _runAiDailyScan({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() => _isScanning = true);
    }
    final svc = LiveMarketDataService();
    await svc.fetchNow(force: true);

    final nifty = await _analyzeSymbol('NIFTY', 'NIFTY 50 Index', svc, defaultHorizon: 'Intraday Index');
    final bankNifty = await _analyzeSymbol('BANKNIFTY', 'BANK NIFTY Index', svc, defaultHorizon: 'Intraday Index');

    final analyzed = await Future.wait(
      _watchSymbols.map((s) => _analyzeSymbol(s, s, svc)),
    );

    final valid = analyzed.whereType<_AiStockRecommendation>().toList()
      ..sort((a, b) => b.confidence.compareTo(a.confidence));

    if (!mounted) return;
    setState(() {
      _niftyPlan = nifty;
      _bankNiftyPlan = bankNifty;
      _items
        ..clear()
        ..addAll(valid);
      _lastUpdatedAt = DateTime.now();
      _isScanning = false;
    });
  }

  Future<_AiStockRecommendation?> _analyzeSymbol(
    String symbol,
    String displayName,
    LiveMarketDataService svc, {
    String defaultHorizon = 'Intraday / 1-3 Days',
  }) async {
    final q = svc.getQuote(symbol);
    double ltp = q?.ltp ?? 0.0;
    final prevClose = q != null && q.prevClose > 0 ? q.prevClose : ltp;
    double changePct = (q != null && prevClose > 0) ? ((ltp - prevClose) / prevClose) * 100.0 : (q?.changePct ?? 0.0);

    List<Map<String, dynamic>> candles = [];
    try {
      candles = await svc.fetchCandles(symbol: symbol, timeframe: '1D');
      if (candles.length < 15) {
        candles = await svc.fetchCandles(symbol: symbol, timeframe: '15m');
      }
    } catch (_) {}

    double ema9 = ltp;
    double ema21 = prevClose > 0 ? prevClose : ltp;
    double rsi = 50.0;
    double atr = ltp * 0.015;
    double vwap = ltp;

    if (candles.length >= 15) {
      final closes = candles.map((c) => (c['close'] as num).toDouble()).toList();
      final highs = candles.map((c) => (c['high'] as num).toDouble()).toList();
      final lows = candles.map((c) => (c['low'] as num).toDouble()).toList();
      final vols = candles.map((c) => (c['volume'] as num).toDouble()).toList();

      if (ltp <= 0) {
        ltp = closes.last;
      }
      ema9 = _calcEma(closes, 9);
      ema21 = _calcEma(closes, 21);
      rsi = _calcRsi(closes, 14);
      atr = _calcAtr(highs, lows, closes, 14);
      vwap = _calcVwap(closes, highs, lows, vols);
    } else if (q != null && q.ltp > 0) {
      final dayRange = (q.high > 0 && q.low > 0 && q.high > q.low) ? (q.high - q.low) : (ltp * 0.015);
      atr = math.max(dayRange, ltp * 0.008);
      vwap = (q.high > 0 && q.low > 0) ? ((q.high + q.low + ltp) / 3.0) : ltp;
      rsi = (50.0 + changePct * 9.0).clamp(18.0, 84.0);
    } else {
      return null;
    }

    if (ltp <= 0) return null;
    if (atr <= 0) atr = ltp * 0.015;

    // Quantitative daily prediction score
    int bullPts = 0;
    int bearPts = 0;
    final List<String> reasons = [];

    if (ema9 > ema21) {
      bullPts += 28;
      reasons.add('EMA9 above EMA21 trend');
    } else {
      bearPts += 28;
      reasons.add('EMA9 below EMA21');
    }

    if (ltp >= vwap) {
      bullPts += 22;
      reasons.add('Trading above VWAP (₹${vwap.toStringAsFixed(1)})');
    } else {
      bearPts += 22;
      reasons.add('Below VWAP (₹${vwap.toStringAsFixed(1)})');
    }

    if (rsi >= 55 && rsi <= 72) {
      bullPts += 25;
      reasons.add('Bullish RSI ${rsi.toStringAsFixed(0)}');
    } else if (rsi > 72) {
      bullPts += 12;
      reasons.add('Strong momentum RSI ${rsi.toStringAsFixed(0)} (watch pullback)');
    } else if (rsi <= 45 && rsi >= 28) {
      bearPts += 25;
      reasons.add('Bearish RSI ${rsi.toStringAsFixed(0)}');
    } else if (rsi < 28) {
      bearPts += 12;
      reasons.add('Oversold RSI ${rsi.toStringAsFixed(0)}');
    }

    if (changePct >= 0.4) {
      bullPts += 15;
    } else if (changePct <= -0.4) {
      bearPts += 15;
    }

    String signal;
    int confidence;
    double entryLow;
    double entryHigh;
    double stopLoss;
    double target1;
    double target2;

    if (bullPts >= 68) {
      signal = 'STRONG BUY';
      confidence = (55 + (bullPts - bearPts)).clamp(68, 94);
      entryLow = _round2(math.max(ltp - (atr * 0.25), ltp * 0.992));
      entryHigh = _round2(ltp + (atr * 0.10));
      stopLoss = _round2(ltp - (atr * 1.15));
      target1 = _round2(ltp + (atr * 1.6));
      target2 = _round2(ltp + (atr * 2.7));
    } else if (bullPts > bearPts && bullPts >= 48) {
      signal = 'BUY';
      confidence = (52 + (bullPts - bearPts)).clamp(60, 86);
      entryLow = _round2(math.max(ltp - (atr * 0.30), ltp * 0.99));
      entryHigh = _round2(ltp + (atr * 0.10));
      stopLoss = _round2(ltp - (atr * 1.10));
      target1 = _round2(ltp + (atr * 1.4));
      target2 = _round2(ltp + (atr * 2.4));
    } else if (bearPts > bullPts && bearPts >= 50) {
      signal = 'SELL';
      confidence = (54 + (bearPts - bullPts)).clamp(60, 90);
      entryLow = _round2(ltp - (atr * 0.10));
      entryHigh = _round2(ltp + (atr * 0.25));
      stopLoss = _round2(ltp + (atr * 1.15));
      target1 = _round2(ltp - (atr * 1.5));
      target2 = _round2(ltp - (atr * 2.5));
    } else {
      signal = 'HOLD';
      confidence = 55;
      entryLow = _round2(ltp - (atr * 0.35));
      entryHigh = _round2(ltp + (atr * 0.20));
      stopLoss = _round2(ltp - (atr * 1.0));
      target1 = _round2(ltp + (atr * 1.2));
      target2 = _round2(ltp + (atr * 2.0));
    }

    return _AiStockRecommendation(
      symbol: symbol,
      displayName: displayName,
      signal: signal,
      confidence: confidence,
      ltp: _round2(ltp),
      changePct: _round2(changePct),
      entryLow: entryLow,
      entryHigh: entryHigh,
      stopLoss: stopLoss,
      target1: target1,
      target2: target2,
      rsi: rsi,
      ema9: ema9,
      ema21: ema21,
      atr: atr,
      reason: reasons.take(3).join(' • '),
      horizon: defaultHorizon,
    );
  }

  double _round2(double v) => double.parse(v.toStringAsFixed(2));

  double _calcEma(List<double> prices, int period) {
    if (prices.isEmpty) return 0.0;
    final k = 2.0 / (period + 1);
    double ema = prices.first;
    for (int i = 1; i < prices.length; i++) {
      ema = (prices[i] * k) + (ema * (1 - k));
    }
    return ema;
  }

  double _calcRsi(List<double> prices, int period) {
    if (prices.length <= period) return 50.0;
    double gains = 0.0, losses = 0.0;
    final start = prices.length - period;
    for (int i = start; i < prices.length; i++) {
      final diff = prices[i] - prices[i - 1];
      if (diff >= 0) {
        gains += diff;
      } else {
        losses += diff.abs();
      }
    }
    if (losses == 0) return 100.0;
    final rs = (gains / period) / (losses / period);
    return 100.0 - (100.0 / (1.0 + rs));
  }

  double _calcAtr(List<double> highs, List<double> lows, List<double> closes, int period) {
    if (closes.length < 2) return 0.0;
    final start = math.max(1, closes.length - period);
    double sum = 0.0;
    int count = 0;
    for (int i = start; i < closes.length; i++) {
      final tr1 = highs[i] - lows[i];
      final tr2 = (highs[i] - closes[i - 1]).abs();
      final tr3 = (lows[i] - closes[i - 1]).abs();
      sum += math.max(tr1, math.max(tr2, tr3));
      count++;
    }
    return count > 0 ? sum / count : 0.0;
  }

  double _calcVwap(List<double> closes, List<double> highs, List<double> lows, List<double> vols) {
    double pv = 0.0, totalV = 0.0;
    final start = closes.length > 20 ? closes.length - 20 : 0;
    for (int i = start; i < closes.length; i++) {
      final typical = (highs[i] + lows[i] + closes[i]) / 3.0;
      final v = vols[i] > 0 ? vols[i] : 1.0;
      pv += typical * v;
      totalV += v;
    }
    return totalV > 0 ? pv / totalV : closes.last;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = ThemeModeService.isDark;
    final bg = isDark ? const Color(0xFF0B1120) : const Color(0xFFF8FAFC);
    final cardBg = isDark ? const Color(0xFF111827) : Colors.white;
    final borderCol = isDark ? const Color(0xFF1F2937) : const Color(0xFFE2E8F0);
    final textMain = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSub = isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);

    final filtered = _items.where((r) {
      if (_filterMode == 'BUY' && !r.signal.contains('BUY')) return false;
      if (_filterMode == 'SELL' && r.signal != 'SELL') return false;
      if (_filterMode == 'HIGH' && r.confidence < 75) return false;
      if (_searchQuery.trim().isNotEmpty &&
          !r.symbol.toLowerCase().contains(_searchQuery.trim().toLowerCase())) {
        return false;
      }
      return true;
    }).toList();

    final buyCount = _items.where((e) => e.signal.contains('BUY')).length;
    final sellCount = _items.where((e) => e.signal == 'SELL').length;

    return Scaffold(
      backgroundColor: bg,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(colors: [Color(0xFF059669), Color(0xFF0D9488)]),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.tips_and_updates_rounded, color: Colors.white, size: 22),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    'AI Daily Recommendations',
                                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: textMain),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF059669).withOpacity(0.14),
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    child: const Text(
                                      'LIVE ENTRY · STOP LOSS · TARGETS',
                                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF059669)),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Live quantitative AI daily predictor computing where to buy, exact ATR stop-loss levels, and target zones from real NSE quotes & candles.',
                                style: TextStyle(fontSize: 12, color: textSub),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    ElevatedButton.icon(
                      onPressed: _isScanning ? null : () => _runAiDailyScan(),
                      icon: _isScanning
                          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.auto_awesome_rounded, size: 16),
                      label: Text(_isScanning ? 'Scanning Live Data...' : 'Refresh AI Daily Scan'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    if (_lastUpdatedAt != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Updated ${DateFormat('hh:mm:ss a').format(_lastUpdatedAt!)} · $buyCount Buy / $sellCount Sell Setups',
                        style: TextStyle(fontSize: 10.5, color: textSub, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ],
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Index Daily Plans (NIFTY 50 & BANK NIFTY)
            if (_niftyPlan != null || _bankNiftyPlan != null) ...[
              LayoutBuilder(
                builder: (ctx, c) {
                  final wide = c.maxWidth > 760;
                  final cards = [
                    if (_niftyPlan != null) _buildIndexPlanCard(_niftyPlan!, isDark, cardBg, borderCol, textMain, textSub),
                    if (_bankNiftyPlan != null) _buildIndexPlanCard(_bankNiftyPlan!, isDark, cardBg, borderCol, textMain, textSub),
                  ];
                  if (wide && cards.length == 2) {
                    return Row(
                      children: [
                        Expanded(child: cards[0]),
                        const SizedBox(width: 14),
                        Expanded(child: cards[1]),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      for (int i = 0; i < cards.length; i++) ...[
                        if (i > 0) const SizedBox(height: 12),
                        cards[i],
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: 18),
            ],

            // Filter & Search Bar
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: borderCol),
              ),
              child: Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Wrap(
                    spacing: 8,
                    children: [
                      _filterChip('ALL', 'All Setups (${_items.length})', const Color(0xFF0F172A)),
                      _filterChip('BUY', 'Buy Setups ($buyCount)', const Color(0xFF059669)),
                      _filterChip('SELL', 'Sell Setups ($sellCount)', const Color(0xFFDC2626)),
                      _filterChip('HIGH', 'High Confidence (75%+)', const Color(0xFF2563EB)),
                    ],
                  ),
                  SizedBox(
                    width: 240,
                    child: TextField(
                      onChanged: (v) => setState(() => _searchQuery = v),
                      style: TextStyle(fontSize: 12.5, color: textMain),
                      decoration: InputDecoration(
                        hintText: 'Search stock (e.g. RELIANCE)...',
                        hintStyle: TextStyle(fontSize: 12, color: textSub),
                        prefixIcon: const Icon(Icons.search_rounded, size: 17),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            if (_isScanning && _items.isEmpty)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 60),
                alignment: Alignment.center,
                child: Column(
                  children: [
                    const CircularProgressIndicator(color: Color(0xFF059669)),
                    const SizedBox(height: 14),
                    Text(
                      'Analyzing live NSE candles, EMA(9/21), RSI(14), VWAP & ATR levels...',
                      style: TextStyle(fontSize: 13, color: textSub, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              )
            else if (filtered.isEmpty)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 40),
                alignment: Alignment.center,
                child: Text(
                  'No recommendations match the current filter.',
                  style: TextStyle(fontSize: 13, color: textSub),
                ),
              )
            else
              LayoutBuilder(
                builder: (ctx, c) {
                  final cols = c.maxWidth > 1180 ? 3 : (c.maxWidth > 760 ? 2 : 1);
                  final gap = 14.0;
                  final itemW = (c.maxWidth - gap * (cols - 1)) / cols;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: filtered
                        .map((rec) => SizedBox(
                              width: itemW,
                              child: _buildRecommendationCard(rec, isDark, cardBg, borderCol, textMain, textSub),
                            ))
                        .toList(),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _filterChip(String code, String label, Color activeCol) {
    final sel = _filterMode == code;
    return ChoiceChip(
      label: Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: sel ? Colors.white : activeCol)),
      selected: sel,
      selectedColor: activeCol,
      onSelected: (_) => setState(() => _filterMode = code),
    );
  }

  Widget _buildIndexPlanCard(_AiStockRecommendation plan, bool isDark, Color cardBg, Color borderCol, Color textMain, Color textSub) {
    final isBuy = plan.signal.contains('BUY');
    final isSell = plan.signal == 'SELL';
    final sigCol = isBuy ? const Color(0xFF059669) : (isSell ? const Color(0xFFDC2626) : const Color(0xFFD97706));
    final tradeSym = plan.symbol == 'NIFTY' ? 'NIFTYBEES' : 'BANKBEES';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: sigCol.withOpacity(0.4), width: 1.3),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Text(plan.displayName, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: textMain)),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(color: sigCol, borderRadius: BorderRadius.circular(5)),
                    child: Text('${plan.signal} · ${plan.confidence}%', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900)),
                  ),
                ],
              ),
              Text(
                '₹${NumberFormat('#,##,##0.00').format(plan.ltp)} (${plan.changePct >= 0 ? '+' : ''}${plan.changePct.toStringAsFixed(2)}%)',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: plan.changePct >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _levelBox(isSell ? 'SELL ZONE' : 'BUY ZONE', '₹${plan.entryLow.toStringAsFixed(0)} - ₹${plan.entryHigh.toStringAsFixed(0)}', const Color(0xFF2563EB), isDark),
              const SizedBox(width: 8),
              _levelBox('STOP LOSS', '₹${plan.stopLoss.toStringAsFixed(0)}', const Color(0xFFDC2626), isDark),
              const SizedBox(width: 8),
              _levelBox('TARGET 1 / 2', '₹${plan.target1.toStringAsFixed(0)} / ₹${plan.target2.toStringAsFixed(0)}', const Color(0xFF059669), isDark),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(child: Text(plan.reason, style: TextStyle(fontSize: 11, color: textSub, fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis)),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () {
                  final etfLtp = LiveMarketDataService().getQuote(tradeSym)?.ltp ?? 0.0;
                  OrderPlacementTicketDialog.show(
                    context,
                    symbol: tradeSym,
                    side: isSell ? 'SELL' : 'BUY',
                    ltp: etfLtp,
                    lotSize: 1,
                    category: 'EQUITY',
                  );
                },
                icon: const Icon(Icons.bolt_rounded, size: 14),
                label: Text('Trade $tradeSym', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: sigCol,
                  side: BorderSide(color: sigCol),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRecommendationCard(_AiStockRecommendation r, bool isDark, Color cardBg, Color borderCol, Color textMain, Color textSub) {
    final isBuy = r.signal.contains('BUY');
    final isSell = r.signal == 'SELL';
    final sigCol = isBuy ? const Color(0xFF059669) : (isSell ? const Color(0xFFDC2626) : const Color(0xFFD97706));
    final riskPerShare = (r.ltp - r.stopLoss).abs();
    final rewardPerShare = (r.target1 - r.ltp).abs();
    final rr = riskPerShare > 0 ? (rewardPerShare / riskPerShare) : 1.5;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderCol),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Text(r.symbol, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900, color: textMain)),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                    decoration: BoxDecoration(color: sigCol.withOpacity(0.14), borderRadius: BorderRadius.circular(5)),
                    child: Text(r.signal, style: TextStyle(color: sigCol, fontSize: 10, fontWeight: FontWeight.w900)),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                decoration: BoxDecoration(color: const Color(0xFF0F172A), borderRadius: BorderRadius.circular(5)),
                child: Text('AI ${r.confidence}%', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'CMP ₹${r.ltp.toStringAsFixed(2)}',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: textMain),
              ),
              Text(
                '${r.changePct >= 0 ? '+' : ''}${r.changePct.toStringAsFixed(2)}% Today · R:R 1:${rr.toStringAsFixed(1)}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: r.changePct >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _levelBox(isSell ? 'SELL ENTRY' : 'WHERE TO BUY', '₹${r.entryLow.toStringAsFixed(1)} - ₹${r.entryHigh.toStringAsFixed(1)}', const Color(0xFF2563EB), isDark),
              const SizedBox(width: 8),
              _levelBox('WHERE TO STOP (SL)', '₹${r.stopLoss.toStringAsFixed(1)}', const Color(0xFFDC2626), isDark),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _levelBox('TARGET 1', '₹${r.target1.toStringAsFixed(1)}', const Color(0xFF059669), isDark),
              const SizedBox(width: 8),
              _levelBox('TARGET 2', '₹${r.target2.toStringAsFixed(1)}', const Color(0xFF047857), isDark),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            r.reason,
            style: TextStyle(fontSize: 11, color: textSub, height: 1.35),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () {
                OrderPlacementTicketDialog.show(
                  context,
                  symbol: '${r.symbol}-EQ',
                  side: isSell ? 'SELL' : 'BUY',
                  ltp: r.ltp,
                  lotSize: 1,
                  category: 'EQUITY',
                );
              },
              icon: const Icon(Icons.bolt_rounded, size: 15, color: Colors.white),
              label: Text(
                isSell ? 'Place SELL Order Ticket' : 'Place BUY Order Ticket',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: Colors.white),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: isSell ? const Color(0xFFDC2626) : const Color(0xFF059669),
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _levelBox(String label, String val, Color col, bool isDark) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: col.withOpacity(isDark ? 0.14 : 0.08),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: col.withOpacity(0.30)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: col)),
            const SizedBox(height: 2),
            Text(val, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: isDark ? Colors.white : const Color(0xFF0F172A)), overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }
}
