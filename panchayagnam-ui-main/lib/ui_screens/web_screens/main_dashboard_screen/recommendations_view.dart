import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import '../../../constants/api_url_constants.dart';
import '../../../constants/auth_header_helper.dart';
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
  final String category; // INTRADAY, SWING, POSITIONAL
  final String productType; // MIS, CNC
  final String signal; // STRONG BUY, BUY, SELL, STRONG SELL, HOLD
  final int confidence;
  final String setupType;
  final double ltp;
  final double changePct;
  final double expectedGainPct;
  final double entryLow;
  final double entryHigh;
  final double stopLoss;
  final double target1;
  final double target2;
  final double riskReward;
  final double rsi;
  final double ema9;
  final double ema21;
  final double atr;
  final double volumeSurge;
  final String macdSignal;
  final String reason;
  final String horizon;

  const _AiStockRecommendation({
    required this.symbol,
    required this.displayName,
    this.category = 'INTRADAY',
    this.productType = 'MIS',
    required this.signal,
    required this.confidence,
    this.setupType = 'Live Momentum',
    required this.ltp,
    required this.changePct,
    this.expectedGainPct = 2.0,
    required this.entryLow,
    required this.entryHigh,
    required this.stopLoss,
    required this.target1,
    required this.target2,
    this.riskReward = 1.8,
    required this.rsi,
    required this.ema9,
    required this.ema21,
    required this.atr,
    this.volumeSurge = 1.0,
    this.macdSignal = 'NEUTRAL',
    required this.reason,
    required this.horizon,
  });

  factory _AiStockRecommendation.fromJson(Map<String, dynamic> j) {
    final ltpVal = (j['ltp'] as num?)?.toDouble() ?? 0.0;
    final t1Val = (j['target1'] as num?)?.toDouble() ?? 0.0;
    final rawCat = (j['category'] ?? '').toString().toUpperCase();
    final hz = (j['horizon'] ?? 'Intraday (Today)').toString();
    final resolvedCat = rawCat.isNotEmpty
        ? rawCat
        : (hz.toUpperCase().contains('POSITIONAL')
            ? 'POSITIONAL'
            : (hz.toUpperCase().contains('SWING') ? 'SWING' : 'INTRADAY'));
    final rawExpGain = (j['expectedGainPct'] as num?)?.toDouble();
    final expGain = rawExpGain ??
        (ltpVal > 0 && t1Val > 0 ? ((t1Val - ltpVal).abs() / ltpVal) * 100.0 : 2.0);

    return _AiStockRecommendation(
      symbol: (j['symbol'] ?? '').toString().toUpperCase(),
      displayName: (j['displayName'] ?? j['symbol'] ?? '').toString(),
      category: resolvedCat,
      productType: (j['productType'] ?? (resolvedCat == 'INTRADAY' ? 'MIS' : 'CNC')).toString().toUpperCase(),
      signal: (j['signal'] ?? 'HOLD').toString().toUpperCase(),
      confidence: (j['confidence'] as num?)?.toInt() ?? 60,
      setupType: (j['setupType'] ?? 'Live Setup').toString(),
      ltp: ltpVal,
      changePct: (j['changePct'] as num?)?.toDouble() ?? 0.0,
      expectedGainPct: expGain,
      entryLow: (j['entryLow'] as num?)?.toDouble() ?? 0.0,
      entryHigh: (j['entryHigh'] as num?)?.toDouble() ?? 0.0,
      stopLoss: (j['stopLoss'] as num?)?.toDouble() ?? 0.0,
      target1: t1Val,
      target2: (j['target2'] as num?)?.toDouble() ?? 0.0,
      riskReward: (j['riskReward'] as num?)?.toDouble() ?? 1.8,
      rsi: (j['rsi'] as num?)?.toDouble() ?? 50.0,
      ema9: (j['ema9'] as num?)?.toDouble() ?? 0.0,
      ema21: (j['ema21'] as num?)?.toDouble() ?? 0.0,
      atr: (j['atr'] as num?)?.toDouble() ?? 0.0,
      volumeSurge: (j['volumeSurge'] as num?)?.toDouble() ?? 1.0,
      macdSignal: (j['macdSignal'] ?? 'NEUTRAL').toString().toUpperCase(),
      reason: (j['reason'] ?? 'Multi-timeframe momentum & VWAP setup').toString(),
      horizon: hz,
    );
  }
}

class _RecommendationsViewState extends State<RecommendationsView> {
  static const Set<String> _indexSymbols = {
    'NIFTY',
    'BANKNIFTY',
    'SENSEX',
    'INDIAVIX',
    'FINNIFTY',
    'MIDCPNIFTY',
    'NIFTYIT',
    'NIFTYAUTO',
    'NIFTYPHARMA',
    'NIFTYMETAL',
    'NIFTYENERGY',
    'NIFTYFMCG',
    'BANKEX',
  };

  bool _isScanning = true;
  String _selectedCategory = 'ALL'; // ALL, INTRADAY, SWING, POSITIONAL
  String _filterMode = 'ALL'; // ALL, STRONG_BUY, BUY, SELL, HIGH
  String _searchQuery = '';
  DateTime? _lastUpdatedAt;
  String? _lockedAtIst;
  int _scannedUniverseCount = 0;
  Map<String, dynamic>? _regime;
  final List<_AiStockRecommendation> _items = [];
  _AiStockRecommendation? _niftyPlan;
  _AiStockRecommendation? _bankNiftyPlan;
  Timer? _autoRefreshTimer;

  static final Map<String, Map<String, dynamic>> _dailyFallbackCache = {};

  static String _todayIstKey() {
    final ist = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    final mm = ist.month.toString().padLeft(2, '0');
    final dd = ist.day.toString().padLeft(2, '0');
    return '${ist.year}-$mm-$dd';
  }

  _AiStockRecommendation _withLiveQuote(_AiStockRecommendation rec, LiveMarketDataService svc) {
    final q = svc.getQuote(rec.symbol);
    if (q == null || q.ltp <= 0) return rec;
    final prev = q.prevClose > 0 ? q.prevClose : rec.ltp;
    final pct = prev > 0 ? ((q.ltp - prev) / prev) * 100.0 : q.changePct;
    return _AiStockRecommendation(
      symbol: rec.symbol,
      displayName: rec.displayName,
      category: rec.category,
      productType: rec.productType,
      signal: rec.signal,
      confidence: rec.confidence,
      setupType: rec.setupType,
      ltp: _round2(q.ltp),
      changePct: _round2(pct),
      expectedGainPct: rec.expectedGainPct,
      entryLow: rec.entryLow,
      entryHigh: rec.entryHigh,
      stopLoss: rec.stopLoss,
      target1: rec.target1,
      target2: rec.target2,
      riskReward: rec.riskReward,
      rsi: rec.rsi,
      ema9: rec.ema9,
      ema21: rec.ema21,
      atr: rec.atr,
      volumeSurge: rec.volumeSurge,
      macdSignal: rec.macdSignal,
      reason: rec.reason,
      horizon: rec.horizon,
    );
  }

  @override
  void initState() {
    super.initState();
    LiveMarketDataService().addListener(_onQuotesUpdated);
    LiveMarketDataService().start();
    _runAiDailyScan(forceRefresh: false);
    _autoRefreshTimer = Timer.periodic(const Duration(seconds: 25), (_) {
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
    } else if (_items.isNotEmpty) {
      setState(() {});
    }
  }

  Future<void> _runAiDailyScan({bool silent = false, bool forceRefresh = false}) async {
    if (!silent && mounted) {
      setState(() => _isScanning = true);
    }
    final svc = LiveMarketDataService();
    await svc.fetchNow(force: forceRefresh);

    // 1. Primary: Server-side Once-Per-Day Morning Screener (locked to yesterday's close & EOD levels; live CMP overlaid)
    try {
      final url = Uri.parse(
          '${ApiUrls.baseUrl}/api/v1/market/recommendations?limit=18&category=$_selectedCategory&refresh=$forceRefresh');
      final resp = await http
          .get(url, headers: AuthHeaderHelper.getHeaders())
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map && decoded['status'] == 'SUCCESS') {
          final rawItems = decoded['items'] is List ? (decoded['items'] as List) : const [];
          final parsedItems = rawItems
              .whereType<Map>()
              .map((m) => _AiStockRecommendation.fromJson(Map<String, dynamic>.from(m)))
              .where((r) => r.ltp > 0)
              .toList();

          if (parsedItems.isNotEmpty) {
            final niftyMap = decoded['niftyPlan'] is Map
                ? Map<String, dynamic>.from(decoded['niftyPlan'] as Map)
                : null;
            final bankMap = decoded['bankNiftyPlan'] is Map
                ? Map<String, dynamic>.from(decoded['bankNiftyPlan'] as Map)
                : null;
            final regimeMap = decoded['regime'] is Map
                ? Map<String, dynamic>.from(decoded['regime'] as Map)
                : null;
            final lockedIstStr = decoded['lockedAtIst']?.toString();

            if (!mounted) return;
            setState(() {
              _regime = regimeMap;
              _lockedAtIst = lockedIstStr;
              _scannedUniverseCount = (decoded['scannedUniverseCount'] as num?)?.toInt() ??
                  svc.allQuotes.length;
              _niftyPlan = niftyMap != null ? _AiStockRecommendation.fromJson(niftyMap) : null;
              _bankNiftyPlan = bankMap != null ? _AiStockRecommendation.fromJson(bankMap) : null;
              _items
                ..clear()
                ..addAll(parsedItems);
              _lastUpdatedAt = DateTime.now();
              _isScanning = false;
            });
            return;
          }
        }
      }
    } catch (_) {}

    // 2. Fallback: Lock daily fallback picks by today's IST date & only overlay live CMP afterwards
    final cacheKey = '${_todayIstKey()}_$_selectedCategory';
    final cachedFallback = !forceRefresh ? _dailyFallbackCache[cacheKey] : null;
    if (cachedFallback != null) {
      final lockedItems = (cachedFallback['items'] as List<_AiStockRecommendation>)
          .map((e) => _withLiveQuote(e, svc))
          .toList();
      final lockedNifty = cachedFallback['nifty'] is _AiStockRecommendation
          ? _withLiveQuote(cachedFallback['nifty'] as _AiStockRecommendation, svc)
          : null;
      final lockedBank = cachedFallback['bankNifty'] is _AiStockRecommendation
          ? _withLiveQuote(cachedFallback['bankNifty'] as _AiStockRecommendation, svc)
          : null;
      if (!mounted) return;
      setState(() {
        _scannedUniverseCount = svc.allQuotes.length;
        _lockedAtIst ??= '${_todayIstKey()} Morning Plan (Locked)';
        _niftyPlan = lockedNifty;
        _bankNiftyPlan = lockedBank;
        _items
          ..clear()
          ..addAll(lockedItems);
        _lastUpdatedAt = DateTime.now();
        _isScanning = false;
      });
      return;
    }

    final dynamicQuotes = svc.allQuotes.values
        .where((q) => !_indexSymbols.contains(q.symbol.toUpperCase()) && q.ltp > 0)
        .toList()
      ..sort((a, b) => b.changePct.abs().compareTo(a.changePct.abs()));

    final topSymbols = dynamicQuotes.take(24).map((q) => q.symbol).toList();
    final nifty = await _analyzeSymbolLocal('NIFTY', 'NIFTY 50 Index', svc, defaultHorizon: 'Intraday Index', category: 'INTRADAY');
    final bankNifty = await _analyzeSymbolLocal('BANKNIFTY', 'BANK NIFTY Index', svc, defaultHorizon: 'Intraday Index', category: 'INTRADAY');

    final analyzed = await Future.wait(
      topSymbols.map((s) => _analyzeSymbolLocal(s, s, svc, category: _selectedCategory)),
    );
    final valid = analyzed.whereType<_AiStockRecommendation>().toList()
      ..sort((a, b) => b.confidence.compareTo(a.confidence));
    final top18 = valid.take(18).toList();
    if (top18.isNotEmpty) {
      _dailyFallbackCache[cacheKey] = {
        'items': top18,
        'nifty': nifty,
        'bankNifty': bankNifty,
      };
    }

    if (!mounted) return;
    setState(() {
      _scannedUniverseCount = svc.allQuotes.length;
      _lockedAtIst = '${_todayIstKey()} Morning Plan (Locked)';
      _niftyPlan = nifty;
      _bankNiftyPlan = bankNifty;
      _items
        ..clear()
        ..addAll(top18);
      _lastUpdatedAt = DateTime.now();
      _isScanning = false;
    });
  }

  Future<_AiStockRecommendation?> _analyzeSymbolLocal(
    String symbol,
    String displayName,
    LiveMarketDataService svc, {
    String defaultHorizon = 'Intraday / Swing',
    String category = 'ALL',
  }) async {
    final q = svc.getQuote(symbol);
    double ltp = q?.ltp ?? 0.0;
    final double rawPrevClose = q != null && q.prevClose > 0 ? q.prevClose : 0.0;
    final prevClose = rawPrevClose > 0 ? rawPrevClose : ltp;
    double changePct = (q != null && prevClose > 0) ? ((ltp - prevClose) / prevClose) * 100.0 : (q?.changePct ?? 0.0);

    List<Map<String, dynamic>> dailyCandles = [];
    try {
      dailyCandles = await svc.fetchCandles(symbol: symbol, timeframe: '1D');
    } catch (_) {}

    // Trim today's forming bar so BUY/SELL/SL/Target anchor strictly to yesterday's completed market
    final todayKey = _todayIstKey();
    final completedDaily = dailyCandles.where((c) {
      final rawT = c['time'] ?? c['timestamp'] ?? c['date'];
      if (rawT == null) return true;
      DateTime? dt;
      if (rawT is num) {
        final v = rawT.toInt();
        dt = (v > 10000000000 ? DateTime.fromMillisecondsSinceEpoch(v, isUtc: true) : DateTime.fromMillisecondsSinceEpoch(v * 1000, isUtc: true))
            .add(const Duration(hours: 5, minutes: 30));
      } else {
        final s = rawT.toString().trim();
        final parsedNum = int.tryParse(s);
        if (parsedNum != null) {
          dt = (parsedNum > 10000000000 ? DateTime.fromMillisecondsSinceEpoch(parsedNum, isUtc: true) : DateTime.fromMillisecondsSinceEpoch(parsedNum * 1000, isUtc: true))
              .add(const Duration(hours: 5, minutes: 30));
        } else {
          dt = DateTime.tryParse(s)?.toUtc().add(const Duration(hours: 5, minutes: 30));
        }
      }
      if (dt == null) return true;
      final k = '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
      return k.compareTo(todayKey) < 0;
    }).toList();
    final eodBars = completedDaily.length >= 10 ? completedDaily : dailyCandles;

    double anchorPrice = rawPrevClose > 0 ? rawPrevClose : prevClose;
    double ema9 = anchorPrice;
    double ema21 = anchorPrice;
    double rsi = 50.0;
    double dailyAtr = anchorPrice * 0.018;
    double yestPivot = anchorPrice;
    double yestPct = 0.0;

    if (eodBars.length >= 10) {
      final closes = eodBars.map((c) => (c['close'] as num).toDouble()).toList();
      final highs = eodBars.map((c) => (c['high'] as num).toDouble()).toList();
      final lows = eodBars.map((c) => (c['low'] as num).toDouble()).toList();
      if (rawPrevClose <= 0 && closes.isNotEmpty) anchorPrice = closes.last;
      if (ltp <= 0) ltp = anchorPrice;
      ema9 = _calcEma(closes, 9);
      ema21 = _calcEma(closes, math.min(21, closes.length));
      rsi = _calcRsi(closes, math.min(14, closes.length - 1));
      dailyAtr = _calcAtr(highs, lows, closes, math.min(14, closes.length - 1));
      yestPivot = (highs.last + lows.last + anchorPrice) / 3.0;
      if (closes.length >= 2 && closes[closes.length - 2] > 0) {
        yestPct = ((anchorPrice - closes[closes.length - 2]) / closes[closes.length - 2]) * 100.0;
      }
    } else if (q != null && q.ltp > 0) {
      if (anchorPrice <= 0) anchorPrice = q.ltp;
      dailyAtr = anchorPrice * 0.018;
      yestPivot = anchorPrice;
      rsi = 52.0;
    } else {
      return null;
    }

    if (ltp <= 0 || anchorPrice <= 0) return null;
    if (dailyAtr <= 0) dailyAtr = anchorPrice * 0.018;
    final intraAtr = (dailyAtr * 0.72).clamp(anchorPrice * 0.009, anchorPrice * 0.035);
    final resolvedCat = category == 'ALL'
        ? (yestPct.abs() >= 1.5 ? 'INTRADAY' : (yestPct.abs() >= 0.6 ? 'SWING' : 'POSITIONAL'))
        : category;
    final effAtr = resolvedCat == 'POSITIONAL'
        ? math.max(dailyAtr * 1.9, anchorPrice * 0.032)
        : (resolvedCat == 'SWING' ? math.max(dailyAtr * 1.25, anchorPrice * 0.020) : intraAtr);
    final resolvedHorizon = resolvedCat == 'POSITIONAL'
        ? 'Positional (2-8 Weeks)'
        : (resolvedCat == 'SWING' ? 'Swing (3-10 Days)' : 'Intraday (Today)');

    int bullPts = 0, bearPts = 0;
    final List<String> reasons = [];
    if (ema9 > ema21) {
      bullPts += 28;
      reasons.add('Daily EMA9 > EMA21');
    } else {
      bearPts += 28;
      reasons.add('Daily EMA9 < EMA21');
    }
    if (anchorPrice >= yestPivot) {
      bullPts += 22;
      reasons.add('Prev Close > Yest Pivot ₹${yestPivot.toStringAsFixed(1)}');
    } else {
      bearPts += 22;
      reasons.add('Prev Close < Yest Pivot ₹${yestPivot.toStringAsFixed(1)}');
    }
    if (rsi >= 53 && rsi <= 73) {
      bullPts += 25;
      reasons.add('Daily RSI ${rsi.toStringAsFixed(0)}');
    } else if (rsi <= 47 && rsi >= 27) {
      bearPts += 25;
      reasons.add('Daily RSI ${rsi.toStringAsFixed(0)}');
    }
    if (yestPct >= 0.4) bullPts += 15;
    if (yestPct <= -0.4) bearPts += 15;

    final isBull = bullPts >= bearPts;
    final String signal = (bullPts >= 66)
        ? 'STRONG BUY'
        : (isBull && bullPts >= 48)
            ? 'BUY'
            : (bearPts >= 66)
                ? 'STRONG SELL'
                : (!isBull && bearPts >= 48)
                    ? 'SELL'
                    : 'HOLD';
    final int confidence = (55 + (bullPts - bearPts).abs()).clamp(55, 94);
    final isSellSig = signal.contains('SELL');
    final entryLow = _round2(isSellSig ? anchorPrice - (effAtr * 0.12) : math.max(anchorPrice - (effAtr * 0.25), anchorPrice * 0.985));
    final entryHigh = _round2(isSellSig ? anchorPrice + (effAtr * 0.25) : anchorPrice + (effAtr * 0.12));
    final sl = _round2(isSellSig ? anchorPrice + (effAtr * 1.10) : anchorPrice - (effAtr * 1.10));
    final t1 = _round2(isSellSig ? anchorPrice - (effAtr * 2.10) : anchorPrice + (effAtr * 2.10));
    final t2 = _round2(isSellSig ? anchorPrice - (effAtr * 3.25) : anchorPrice + (effAtr * 3.25));

    return _AiStockRecommendation(
      symbol: symbol,
      displayName: displayName,
      category: resolvedCat,
      productType: resolvedCat == 'INTRADAY' ? 'MIS' : 'CNC',
      signal: signal,
      confidence: confidence,
      setupType: 'Morning EOD Plan',
      ltp: _round2(ltp),
      changePct: _round2(changePct),
      expectedGainPct: _round2((t1 - anchorPrice).abs() / anchorPrice * 100.0),
      entryLow: math.min(entryLow, entryHigh),
      entryHigh: math.max(entryLow, entryHigh),
      stopLoss: sl,
      target1: t1,
      target2: t2,
      riskReward: 1.9,
      rsi: rsi,
      ema9: ema9,
      ema21: ema21,
      atr: effAtr,
      reason: reasons.take(3).join(' · '),
      horizon: defaultHorizon == 'Intraday Index' ? defaultHorizon : resolvedHorizon,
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
      if (_filterMode == 'STRONG_BUY' && r.signal != 'STRONG BUY') return false;
      if (_filterMode == 'BUY' && !r.signal.contains('BUY')) return false;
      if (_filterMode == 'SELL' && !r.signal.contains('SELL')) return false;
      if (_filterMode == 'HIGH' && r.confidence < 80) return false;
      if (_searchQuery.trim().isNotEmpty &&
          !r.symbol.toLowerCase().contains(_searchQuery.trim().toLowerCase())) {
        return false;
      }
      return true;
    }).toList();

    final strongBuyCount = _items.where((e) => e.signal == 'STRONG BUY').length;
    final buyCount = _items.where((e) => e.signal.contains('BUY')).length;
    final sellCount = _items.where((e) => e.signal.contains('SELL')).length;

    final bool isMobileW = MediaQuery.of(context).size.width < 760;

    return Scaffold(
      backgroundColor: bg,
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(isMobileW ? 14 : 22, isMobileW ? 14 : 22, isMobileW ? 14 : 22, isMobileW ? 76 : 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 12,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: isMobileW ? double.infinity : 760),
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
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      'AI Live Market Predictor',
                                      style: TextStyle(fontSize: isMobileW ? 17.5 : 20, fontWeight: FontWeight.w900, color: textMain),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF059669).withOpacity(0.14),
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                      child: const Text(
                                        'MORNING PLAN · LOCKED DAILY (YEST. EOD)',
                                        style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Color(0xFF059669)),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Locked once every morning based on yesterday’s completed market across ${_scannedUniverseCount > 0 ? _scannedUniverseCount : 95}+ NSE stocks (live CMP updates in real time).',
                                  style: TextStyle(fontSize: 12, color: textSub),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: isMobileW ? CrossAxisAlignment.start : CrossAxisAlignment.end,
                  children: [
                    ElevatedButton.icon(
                      onPressed: _isScanning ? null : () => _runAiDailyScan(forceRefresh: false),
                      icon: _isScanning
                          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.sync_rounded, size: 16),
                      label: Text(_isScanning ? 'Loading Plan...' : 'Refresh Live CMP'),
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
                        '${_lockedAtIst != null && _lockedAtIst!.isNotEmpty ? 'Plan Locked $_lockedAtIst · ' : ''}CMP ${DateFormat('hh:mm:ss a').format(_lastUpdatedAt!)} · $buyCount Buy / $sellCount Sell',
                        style: TextStyle(fontSize: 10.5, color: textSub, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),

            if (_regime != null) ...[
              _buildMarketRegimeBanner(_regime!, isDark, cardBg, borderCol, textMain, textSub),
              const SizedBox(height: 16),
            ],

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

            // Trade Style Horizon Tabs (ALL / INTRADAY / SWING / POSITIONAL)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: borderCol, width: 1.2),
              ),
              child: LayoutBuilder(
                builder: (ctx, constraints) {
                  final wide = constraints.maxWidth >= 680;
                  final tabs = [
                    _categoryTab('ALL', 'ALL PICKS', 'Top Combined Setups', Icons.auto_awesome_rounded, const Color(0xFF059669), isDark),
                    _categoryTab('INTRADAY', 'INTRADAY', 'MIS · Same Day', Icons.flash_on_rounded, const Color(0xFFEA580C), isDark),
                    _categoryTab('SWING', 'SWING', '3–10 Days · CNC', Icons.trending_up_rounded, const Color(0xFF2563EB), isDark),
                    _categoryTab('POSITIONAL', 'POSITIONAL', '2–8 Weeks · CNC', Icons.timeline_rounded, const Color(0xFF7C3AED), isDark),
                  ];
                  if (wide) {
                    return Row(
                      children: [
                        for (int i = 0; i < tabs.length; i++) ...[
                          if (i > 0) const SizedBox(width: 10),
                          Expanded(child: tabs[i]),
                        ],
                      ],
                    );
                  }
                  final double halfW = (constraints.maxWidth - 8) / 2;
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: tabs
                        .map((tab) => SizedBox(width: halfW, height: 64, child: tab))
                        .toList(),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),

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
                    runSpacing: 6,
                    children: [
                      _filterChip('ALL', 'Best Picks (${_items.length})', const Color(0xFF0F172A)),
                      _filterChip('STRONG_BUY', 'Strong Buy ($strongBuyCount)', const Color(0xFF047857)),
                      _filterChip('BUY', 'All Buy ($buyCount)', const Color(0xFF059669)),
                      _filterChip('SELL', 'Sell / Short ($sellCount)', const Color(0xFFDC2626)),
                      _filterChip('HIGH', 'Top 80%+ AI', const Color(0xFF2563EB)),
                    ],
                  ),
                  SizedBox(
                    width: MediaQuery.sizeOf(context).width < 680 ? double.infinity : 240,
                    child: TextField(
                      onChanged: (v) => setState(() => _searchQuery = v),
                      style: TextStyle(fontSize: 12.5, color: textMain),
                      decoration: InputDecoration(
                        hintText: 'Filter top picks...',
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
                      'Scanning live NSE movers, 15m+1D trend, VWAP, RSI(14), volume surge & breakouts...',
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
                  'No active high-conviction setups match this filter right now.',
                  style: TextStyle(fontSize: 13, color: textSub),
                ),
              )
            else
              LayoutBuilder(
                builder: (ctx, c) {
                  final cols = c.maxWidth > 1180 ? 3 : (c.maxWidth > 760 ? 2 : 1);
                  const gap = 14.0;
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

  Widget _buildMarketRegimeBanner(
      Map<String, dynamic> reg, bool isDark, Color cardBg, Color borderCol, Color textMain, Color textSub) {
    final regimeLabel = (reg['regime'] ?? 'SELECTIVE').toString();
    final isBull = regimeLabel.contains('BULL');
    final isBear = regimeLabel.contains('BEAR');
    final col = isBull ? const Color(0xFF059669) : (isBear ? const Color(0xFFDC2626) : const Color(0xFFD97706));
    final adv = (reg['advancers'] as num?)?.toInt() ?? 0;
    final dec = (reg['decliners'] as num?)?.toInt() ?? 0;
    final vix = (reg['vix'] as num?)?.toDouble() ?? 0.0;
    final topSectors = reg['topSectors'] is List ? (reg['topSectors'] as List).whereType<Map>().take(4).toList() : const <Map>[];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: col.withOpacity(0.35)),
      ),
      child: Wrap(
        spacing: 16,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: col.withOpacity(0.14), borderRadius: BorderRadius.circular(6)),
                child: Text('MARKET REGIME: $regimeLabel',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: col)),
              ),
              Text('Breadth: $adv Adv / $dec Dec', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: textMain)),
              if (vix > 0)
                Text('INDIA VIX ${vix.toStringAsFixed(2)}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: textSub)),
            ],
          ),
          if (topSectors.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: topSectors.map((s) {
                final pct = (s['changePct'] as num?)?.toDouble() ?? 0.0;
                final sCol = pct >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626);
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: sCol.withOpacity(0.10),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    '${s['label'] ?? s['symbol']} ${pct >= 0 ? '+' : ''}${pct.toStringAsFixed(2)}%',
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: sCol),
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  Widget _categoryTab(String code, String title, String subtitle, IconData icon, Color accent, bool isDark) {
    final sel = _selectedCategory == code;
    final bool isNarrowPhone = MediaQuery.sizeOf(context).width < 680;
    return InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: () {
        if (_selectedCategory == code) return;
        setState(() => _selectedCategory = code);
        _runAiDailyScan(forceRefresh: false);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: EdgeInsets.symmetric(
          horizontal: isNarrowPhone ? 10 : 16,
          vertical: isNarrowPhone ? 8 : 12,
        ),
        decoration: BoxDecoration(
          color: sel ? accent : (isDark ? const Color(0xFF1F2937) : const Color(0xFFF8FAFC)),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: sel ? accent : accent.withOpacity(0.42),
            width: sel ? 2.0 : 1.3,
          ),
          boxShadow: sel
              ? [
                  BoxShadow(
                    color: accent.withOpacity(0.28),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: isNarrowPhone ? MainAxisAlignment.start : MainAxisAlignment.center,
          mainAxisSize: isNarrowPhone ? MainAxisSize.max : MainAxisSize.min,
          children: [
            Container(
              padding: EdgeInsets.all(isNarrowPhone ? 5 : 6),
              decoration: BoxDecoration(
                color: sel ? Colors.white.withOpacity(0.22) : accent.withOpacity(0.14),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: isNarrowPhone ? 16 : 19, color: sel ? Colors.white : accent),
            ),
            SizedBox(width: isNarrowPhone ? 8 : 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      title,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: isNarrowPhone ? 13 : 14.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.3,
                        color: sel ? Colors.white : (isDark ? Colors.white : const Color(0xFF0F172A)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 1),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      subtitle,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: isNarrowPhone ? 10 : 11,
                        fontWeight: FontWeight.w700,
                        color: sel ? Colors.white.withOpacity(0.92) : (isDark ? const Color(0xFFCBD5E1) : accent),
                      ),
                    ),
                  ),
                ],
              ),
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
    final liveQ = LiveMarketDataService().getQuote(plan.symbol);
    final liveLtp = (liveQ != null && liveQ.ltp > 0) ? liveQ.ltp : plan.ltp;
    final livePct = (liveQ != null && liveQ.ltp > 0) ? liveQ.changePct : plan.changePct;

    final isBuy = plan.signal.contains('BUY');
    final isSell = plan.signal.contains('SELL');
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
                '₹${NumberFormat('#,##,##0.00').format(liveLtp)} (${livePct >= 0 ? '+' : ''}${livePct.toStringAsFixed(2)}%)',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: livePct >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Builder(
            builder: (_) {
              final hits = _evaluateLevelHits(plan, liveLtp, isSell);
              return Row(
                children: [
                  _levelBox(
                    isSell ? 'SELL ZONE' : 'BUY ZONE',
                    '₹${plan.entryLow.toStringAsFixed(0)} - ₹${plan.entryHigh.toStringAsFixed(0)}',
                    const Color(0xFF2563EB),
                    isDark,
                    activeBgColor: hits.entryHit ? const Color(0xFF16A34A) : null,
                    activeBorderColor: hits.entryHit ? const Color(0xFF15803D) : null,
                    activeTextColor: hits.entryHit ? Colors.white : null,
                    borderWidth: hits.entryHit ? 1.8 : 1.0,
                    hitBadge: hits.entryHit ? 'ACTIVE' : null,
                  ),
                  const SizedBox(width: 8),
                  _levelBox(
                    'STOP LOSS',
                    '₹${plan.stopLoss.toStringAsFixed(0)}',
                    const Color(0xFFDC2626),
                    isDark,
                    activeBgColor: hits.slHit ? const Color(0xFFDC2626) : null,
                    activeBorderColor: hits.slHit ? const Color(0xFF991B1B) : null,
                    activeTextColor: hits.slHit ? Colors.white : null,
                    borderWidth: hits.slHit ? 1.8 : 1.0,
                    hitBadge: hits.slHit ? 'SL HIT' : null,
                  ),
                  const SizedBox(width: 8),
                  _levelBox(
                    'TARGET 1 / 2',
                    '₹${plan.target1.toStringAsFixed(0)} / ₹${plan.target2.toStringAsFixed(0)}',
                    const Color(0xFF059669),
                    isDark,
                    activeBgColor: hits.t2Hit
                        ? const Color(0xFF065F46)
                        : (hits.t1Hit ? const Color(0xFF86EFAC) : null),
                    activeBorderColor: hits.t2Hit
                        ? const Color(0xFF064E3B)
                        : (hits.t1Hit ? const Color(0xFF22C55E) : null),
                    activeTextColor: hits.t2Hit
                        ? Colors.white
                        : (hits.t1Hit ? const Color(0xFF052E16) : null),
                    borderWidth: hits.t2Hit ? 2.2 : (hits.t1Hit ? 1.5 : 1.0),
                    hitBadge: hits.t2Hit ? 'T2 HIT' : (hits.t1Hit ? 'T1 HIT' : null),
                  ),
                ],
              );
            },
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
    final liveQ = LiveMarketDataService().getQuote(r.symbol);
    final liveLtp = (liveQ != null && liveQ.ltp > 0) ? liveQ.ltp : r.ltp;
    final livePct = (liveQ != null && liveQ.ltp > 0) ? liveQ.changePct : r.changePct;

    final isBuy = r.signal.contains('BUY');
    final isSell = r.signal.contains('SELL');
    final sigCol = isBuy ? const Color(0xFF059669) : (isSell ? const Color(0xFFDC2626) : const Color(0xFFD97706));
    final riskPerShare = (liveLtp - r.stopLoss).abs();
    final rewardPerShare = (r.target1 - liveLtp).abs();
    final rr = riskPerShare > 0 ? (rewardPerShare / riskPerShare) : r.riskReward;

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
                'CMP ₹${liveLtp.toStringAsFixed(2)}',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: textMain),
              ),
              Text(
                '${livePct >= 0 ? '+' : ''}${livePct.toStringAsFixed(2)}% · R:R 1:${rr.toStringAsFixed(1)}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: livePct >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: (r.category == 'INTRADAY'
                          ? const Color(0xFFEA580C)
                          : (r.category == 'SWING' ? const Color(0xFF2563EB) : const Color(0xFF7C3AED)))
                      .withOpacity(0.16),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: (r.category == 'INTRADAY'
                            ? const Color(0xFFEA580C)
                            : (r.category == 'SWING' ? const Color(0xFF2563EB) : const Color(0xFF7C3AED)))
                        .withOpacity(0.45),
                  ),
                ),
                child: Text(
                  '${r.category} · ${r.productType}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.3,
                    color: r.category == 'INTRADAY'
                        ? const Color(0xFFEA580C)
                        : (r.category == 'SWING' ? const Color(0xFF2563EB) : const Color(0xFF7C3AED)),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF2563EB).withOpacity(0.10),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(r.setupType, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFF2563EB))),
              ),
              Text(
                'RSI ${r.rsi.toStringAsFixed(0)}${r.volumeSurge >= 1.2 ? ' · ${r.volumeSurge.toStringAsFixed(1)}x Vol' : ''} · T1 ${r.expectedGainPct.toStringAsFixed(1)}%',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: textSub),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Horizon: ${r.horizon} · MACD: ${r.macdSignal}',
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: textSub),
          ),
          const SizedBox(height: 10),
          Builder(
            builder: (_) {
              final hits = _evaluateLevelHits(r, liveLtp, isSell);
              return Column(
                children: [
                  Row(
                    children: [
                      _levelBox(
                        isSell ? 'SELL ENTRY' : 'WHERE TO BUY',
                        '₹${r.entryLow.toStringAsFixed(1)} - ₹${r.entryHigh.toStringAsFixed(1)}',
                        const Color(0xFF2563EB),
                        isDark,
                        activeBgColor: hits.entryHit ? const Color(0xFF16A34A) : null,
                        activeBorderColor: hits.entryHit ? const Color(0xFF15803D) : null,
                        activeTextColor: hits.entryHit ? Colors.white : null,
                        borderWidth: hits.entryHit ? 1.8 : 1.0,
                        hitBadge: hits.entryHit ? 'IN ZONE' : null,
                      ),
                      const SizedBox(width: 8),
                      _levelBox(
                        'WHERE TO STOP (SL)',
                        '₹${r.stopLoss.toStringAsFixed(1)}',
                        const Color(0xFFDC2626),
                        isDark,
                        activeBgColor: hits.slHit ? const Color(0xFFDC2626) : null,
                        activeBorderColor: hits.slHit ? const Color(0xFF991B1B) : null,
                        activeTextColor: hits.slHit ? Colors.white : null,
                        borderWidth: hits.slHit ? 1.8 : 1.0,
                        hitBadge: hits.slHit ? 'SL HIT' : null,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _levelBox(
                        'TARGET 1',
                        '₹${r.target1.toStringAsFixed(1)}',
                        const Color(0xFF059669),
                        isDark,
                        activeBgColor: hits.t1Hit ? const Color(0xFF86EFAC) : null,
                        activeBorderColor: hits.t1Hit ? const Color(0xFF22C55E) : null,
                        activeTextColor: hits.t1Hit ? const Color(0xFF052E16) : null,
                        borderWidth: hits.t1Hit ? 1.6 : 1.0,
                        hitBadge: hits.t1Hit ? 'T1 HIT' : null,
                      ),
                      const SizedBox(width: 8),
                      _levelBox(
                        'TARGET 2',
                        '₹${r.target2.toStringAsFixed(1)}',
                        const Color(0xFF047857),
                        isDark,
                        activeBgColor: hits.t2Hit ? const Color(0xFF065F46) : null,
                        activeBorderColor: hits.t2Hit ? const Color(0xFF064E3B) : null,
                        activeTextColor: hits.t2Hit ? Colors.white : null,
                        borderWidth: hits.t2Hit ? 2.2 : 1.0,
                        hitBadge: hits.t2Hit ? 'T2 HIT' : null,
                      ),
                    ],
                  ),
                ],
              );
            },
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
                  ltp: liveLtp,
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

  ({bool entryHit, bool slHit, bool t1Hit, bool t2Hit}) _evaluateLevelHits(
    _AiStockRecommendation r,
    double liveLtp,
    bool isSell,
  ) {
    if (liveLtp <= 0) {
      return (entryHit: false, slHit: false, t1Hit: false, t2Hit: false);
    }
    final lowEntry = math.min(r.entryLow, r.entryHigh);
    final highEntry = math.max(r.entryLow, r.entryHigh);
    final entryHit = highEntry > 0 && liveLtp >= lowEntry && liveLtp <= highEntry;
    final slHit = r.stopLoss > 0 && (isSell ? liveLtp >= r.stopLoss : liveLtp <= r.stopLoss);
    final t1Hit = r.target1 > 0 && (isSell ? liveLtp <= r.target1 : liveLtp >= r.target1);
    final t2Hit = r.target2 > 0 && (isSell ? liveLtp <= r.target2 : liveLtp >= r.target2);
    return (entryHit: entryHit, slHit: slHit, t1Hit: t1Hit, t2Hit: t2Hit);
  }

  Widget _levelBox(
    String label,
    String val,
    Color col,
    bool isDark, {
    Color? activeBgColor,
    Color? activeBorderColor,
    Color? activeTextColor,
    double borderWidth = 1.0,
    String? hitBadge,
  }) {
    final hasHit = activeBgColor != null;
    final bgColor = activeBgColor ?? col.withOpacity(isDark ? 0.14 : 0.08);
    final borderColor = activeBorderColor ?? col.withOpacity(0.30);
    final labelColor = activeTextColor ?? col;
    final valColor = activeTextColor ?? (isDark ? Colors.white : const Color(0xFF0F172A));

    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: borderColor, width: borderWidth),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: labelColor),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (hasHit && hitBadge != null) ...[
                  const SizedBox(width: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: (activeTextColor == Colors.white ? Colors.white : const Color(0xFF052E16)).withOpacity(0.20),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      hitBadge,
                      style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w900, color: labelColor),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 2),
            Text(
              val,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: valColor),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
