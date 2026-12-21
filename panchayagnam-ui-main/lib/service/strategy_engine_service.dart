import 'dart:convert';
import 'dart:html' as html;
import 'dart:math' as math;
import 'package:http/http.dart' as http;
import '../constants/api_url_constants.dart';
import 'copy_trading_engine.dart';
import 'live_market_data_service.dart';

class BacktestSummary {
  final String symbol;
  final String timeframe;
  final int candlesTested;
  final String dateRange;
  final int totalTrades;
  final int wins;
  final double winRatePct;
  final double netReturnPct;
  final double maxDrawdownPct;
  final double profitFactor;
  final double sharpeEstimate;
  final bool usedLiveCandles;

  const BacktestSummary({
    required this.symbol,
    required this.timeframe,
    required this.candlesTested,
    required this.dateRange,
    required this.totalTrades,
    required this.wins,
    required this.winRatePct,
    required this.netReturnPct,
    required this.maxDrawdownPct,
    required this.profitFactor,
    required this.sharpeEstimate,
    required this.usedLiveCandles,
  });
}

class CompiledStrategySpec {
  final String name;
  final String underlying;
  final String tradableSymbol;
  final String exchange;
  final String side; // BUY or SELL
  final String timeframe;
  final String ruleSummary;
  final String productType; // INTRADAY, DELIVERY, CARRYFORWARD
  final double stopLossPct;
  final double targetPct;
  final double liveLtp;
  final int lotSize;
  final BacktestSummary backtest;

  const CompiledStrategySpec({
    required this.name,
    required this.underlying,
    required this.tradableSymbol,
    required this.exchange,
    required this.side,
    required this.timeframe,
    required this.ruleSummary,
    required this.productType,
    required this.stopLossPct,
    required this.targetPct,
    required this.liveLtp,
    required this.lotSize,
    required this.backtest,
  });
}

class SavedAlgoStrategyRecord {
  final String id;
  final String name;
  final String instrument;
  final String timeframe;
  final String strategyType;
  final String indicatorRule;
  final String programCode;
  final int qty;
  final String exchange;
  final double stopLossPct;
  final double targetPct;
  final String status;
  final double winRate;
  final String capitalRequired;
  final String createdAt;

  const SavedAlgoStrategyRecord({
    required this.id,
    required this.name,
    required this.instrument,
    required this.timeframe,
    required this.strategyType,
    required this.indicatorRule,
    this.programCode = '',
    this.qty = 1,
    this.exchange = 'NSE',
    required this.stopLossPct,
    required this.targetPct,
    required this.status,
    required this.winRate,
    required this.capitalRequired,
    required this.createdAt,
  });

  SavedAlgoStrategyRecord copyWith({
    String? status,
    String? programCode,
    int? qty,
    String? exchange,
  }) =>
      SavedAlgoStrategyRecord(
        id: id,
        name: name,
        instrument: instrument,
        timeframe: timeframe,
        strategyType: strategyType,
        indicatorRule: indicatorRule,
        programCode: programCode ?? this.programCode,
        qty: qty ?? this.qty,
        exchange: exchange ?? this.exchange,
        stopLossPct: stopLossPct,
        targetPct: targetPct,
        status: status ?? this.status,
        winRate: winRate,
        capitalRequired: capitalRequired,
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'instrument': instrument,
        'timeframe': timeframe,
        'strategyType': strategyType,
        'indicatorRule': indicatorRule,
        'programCode': programCode,
        'qty': qty,
        'exchange': exchange,
        'stopLossPct': stopLossPct,
        'targetPct': targetPct,
        'status': status,
        'winRate': winRate,
        'capitalRequired': capitalRequired,
        'createdAt': createdAt,
      };

  factory SavedAlgoStrategyRecord.fromJson(Map<String, dynamic> j) => SavedAlgoStrategyRecord(
        id: (j['id'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        instrument: (j['instrument'] ?? 'RELIANCE-EQ').toString(),
        timeframe: (j['timeframe'] ?? '5m').toString(),
        strategyType: (j['strategyType'] ?? 'Custom Strategy').toString(),
        indicatorRule: (j['indicatorRule'] ?? '').toString(),
        programCode: (j['programCode'] ?? '').toString(),
        qty: (j['qty'] as num?)?.toInt() ?? 1,
        exchange: (j['exchange'] ?? 'NSE').toString(),
        stopLossPct: (j['stopLossPct'] as num?)?.toDouble() ?? 1.0,
        targetPct: (j['targetPct'] as num?)?.toDouble() ?? 2.0,
        status: (j['status'] ?? 'RUNNING').toString(),
        winRate: (j['winRate'] as num?)?.toDouble() ?? 0.0,
        capitalRequired: (j['capitalRequired'] ?? '₹25,000').toString(),
        createdAt: (j['createdAt'] ?? '').toString(),
      );
}

class StrategyEngineService {
  static String get _storageKey {
    final uid = CopyTradingEngine.currentPyUserId();
    return 'py_user_algo_strategies_v2_${uid > 0 ? uid : 0}';
  }

  static String get _armedKey {
    final uid = CopyTradingEngine.currentPyUserId();
    return 'py_auto_exec_armed_${uid > 0 ? uid : 0}';
  }

  static bool isAutoExecuteArmed() {
    try {
      return html.window.sessionStorage[_armedKey] == 'true';
    } catch (_) {
      return false;
    }
  }

  static void setAutoExecuteArmed(bool armed) {
    try {
      if (armed) {
        html.window.sessionStorage[_armedKey] = 'true';
      } else {
        html.window.sessionStorage.remove(_armedKey);
      }
    } catch (_) {}
  }

  static List<SavedAlgoStrategyRecord> loadSavedStrategies() {
    try {
      final raw = html.window.localStorage[_storageKey];
      if (raw == null || raw.isEmpty) return [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map>()
          .map((m) => SavedAlgoStrategyRecord.fromJson(Map<String, dynamic>.from(m)))
          .where((s) => s.id.isNotEmpty && s.name.isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }

  static void saveStrategy(SavedAlgoStrategyRecord record) {
    final existing = loadSavedStrategies()
      ..removeWhere((s) => s.id == record.id || s.name.toLowerCase() == record.name.toLowerCase());
    existing.insert(0, record);
    html.window.localStorage[_storageKey] = jsonEncode(existing.map((e) => e.toJson()).toList());
  }

  static void updateStrategyStatus(String id, String status) {
    final existing = loadSavedStrategies();
    bool changed = false;
    for (int i = 0; i < existing.length; i++) {
      if (existing[i].id == id) {
        existing[i] = existing[i].copyWith(status: status);
        changed = true;
      }
    }
    if (changed) {
      html.window.localStorage[_storageKey] = jsonEncode(existing.map((e) => e.toJson()).toList());
    }
  }

  static void removeStrategy(String id) {
    final existing = loadSavedStrategies()..removeWhere((s) => s.id == id);
    html.window.localStorage[_storageKey] = jsonEncode(existing.map((e) => e.toJson()).toList());
  }

  static String _detectTimeframe(String text) {
    final up = text.toUpperCase();
    if (up.contains('1M ') || up.contains(' 1M') || up.contains('1 MIN')) return '1m';
    if (up.contains('15M') || up.contains('15 MIN')) return '15m';
    if (up.contains('1H') || up.contains('60M') || up.contains('HOURLY')) return '1h';
    if (up.contains('DAILY') || up.contains('POSITIONAL') || up.contains('SWING') || up.contains('1D')) return '1D';
    return '5m';
  }

  static String _detectUnderlying(String text) {
    final up = text.toUpperCase();
    if (up.contains('BANKNIFTY') || up.contains('BANK NIFTY')) return 'BANKNIFTY';
    if (up.contains('FINNIFTY') || up.contains('FIN NIFTY')) return 'FINNIFTY';
    if (up.contains('MIDCPNIFTY') || up.contains('MIDCAP')) return 'MIDCPNIFTY';
    if (up.contains('SENSEX')) return 'SENSEX';
    if (up.contains('NIFTY')) return 'NIFTY';
    if (up.contains('CRUDE')) return 'CRUDEOIL';
    if (up.contains('GOLD')) return 'GOLD';
    if (up.contains('SILVER')) return 'SILVER';

    const commonEquities = [
      'RELIANCE', 'HDFCBANK', 'INFY', 'TCS', 'SBIN', 'ICICIBANK', 'BHARTIARTL',
      'ITC', 'LT', 'KOTAKBANK', 'AXISBANK', 'BAJFINANCE', 'TATAMOTORS', 'MARUTI',
      'SUNPHARMA', 'ADANIENT', 'WIPRO', 'HCLTECH', 'TITAN', 'TATASTEEL', 'NHPC',
      'HAL', 'BEL', 'NTPC', 'ONGC', 'POWERGRID', 'COALINDIA', 'BPCL', 'TRENT',
      'GOLDM', 'SILVERM', 'NATURALGAS',
    ];
    for (final sym in commonEquities) {
      if (up.contains(sym)) return sym;
    }
    final svc = LiveMarketDataService();
    final tokens = up.split(RegExp(r'[^A-Z0-9]+')).where((t) => t.length >= 2);
    for (final tok in tokens) {
      final cleanTok = tok.replaceAll(RegExp(r'-(EQ|INDEX|OPT|FUT)$'), '');
      if (svc.getQuote(cleanTok) != null) return cleanTok;
    }
    return 'RELIANCE';
  }

  static Future<(String tradableSymbol, String exchange, double liveLtp, int lotSize)> _resolveLiveTarget(
      String underlying, String promptUpper) async {
    final svc = LiveMarketDataService();
    await svc.fetchNow();
    final isOptIntent = promptUpper.contains('STRADDLE') ||
        promptUpper.contains('STRANGLE') ||
        promptUpper.contains('CONDOR') ||
        promptUpper.contains('CALL') ||
        promptUpper.contains('PUT') ||
        promptUpper.contains('CE') ||
        promptUpper.contains('PE') ||
        promptUpper.contains('-OPT');

    if (isOptIntent &&
        (underlying == 'NIFTY' || underlying == 'BANKNIFTY' || underlying == 'FINNIFTY' || underlying == 'SENSEX')) {
      try {
        final uri = Uri.parse('${ApiUrls.baseUrl}/api/v1/market/option-chain?underlying=$underlying');
        final resp = await http.get(uri).timeout(const Duration(seconds: 6));
        if (resp.statusCode == 200) {
          final dec = jsonDecode(resp.body);
          if (dec is Map && dec['strikes'] is List && (dec['strikes'] as List).isNotEmpty) {
            final strikes = dec['strikes'] as List;
            final lotSize = (dec['lotSize'] as num?)?.toInt() ?? (underlying == 'NIFTY' ? 65 : 30);
            final atmRow = strikes.cast<Map>().firstWhere(
                  (r) => r['isAtm'] == true,
                  orElse: () => strikes[strikes.length ~/ 2] as Map,
                );
            final wantPut = (promptUpper.contains('PUT') || promptUpper.contains(' PE')) && !promptUpper.contains('CALL');
            final sym = (wantPut ? atmRow['putSymbol'] : atmRow['callSymbol'])?.toString() ?? '';
            final ltp = ((wantPut ? atmRow['putLtp'] : atmRow['callLtp']) as num?)?.toDouble() ?? 0.0;
            final ex = (dec['exchange'] ?? (underlying == 'SENSEX' ? 'BFO' : 'NFO')).toString();
            if (sym.isNotEmpty && ltp > 0) {
              return (sym, ex, ltp, lotSize);
            }
          }
        }
      } catch (_) {}
    }

    if (underlying == 'NIFTY' || underlying == 'NIFTY50') {
      final q = svc.getQuote('NIFTYBEES') ?? svc.getQuote('NIFTY');
      return ('NIFTYBEES-EQ', 'NSE', q?.ltp ?? 275.0, 1);
    }
    if (underlying == 'BANKNIFTY') {
      final q = svc.getQuote('BANKBEES') ?? svc.getQuote('BANKNIFTY');
      return ('BANKBEES-EQ', 'NSE', q?.ltp ?? 550.0, 1);
    }
    if (underlying == 'FINNIFTY' || underlying == 'MIDCPNIFTY' || underlying == 'SENSEX') {
      final q = svc.getQuote('NIFTYBEES') ?? svc.getQuote(underlying);
      return ('NIFTYBEES-EQ', 'NSE', q?.ltp ?? 275.0, 1);
    }
    if (underlying == 'CRUDEOIL' || underlying == 'GOLD' || underlying == 'SILVER') {
      final q = svc.getCommodityQuote(underlying) ?? svc.getQuote(underlying);
      return ('$underlying FUT', 'MCX', q?.ltp ?? 0.0, 1);
    }

    final q = svc.getQuote(underlying);
    return ('$underlying-EQ', 'NSE', q?.ltp ?? 0.0, 1);
  }

  static Future<BacktestSummary> runBacktestOnCandles({
    required String underlying,
    required String timeframe,
    required String ruleText,
    required double stopLossPct,
    required double targetPct,
    String sidePreference = 'AUTO',
  }) async {
    final candles = await LiveMarketDataService().fetchCandles(
      symbol: underlying,
      exchange: underlying == 'SENSEX' ? 'BSE' : 'NSE',
      timeframe: timeframe,
      limit: 600,
    );

    if (candles.length < 30) {
      return BacktestSummary(
        symbol: underlying,
        timeframe: timeframe,
        candlesTested: candles.length,
        dateRange: candles.isEmpty ? 'No live candles' : '${candles.length} bars',
        totalTrades: 0,
        wins: 0,
        winRatePct: 0.0,
        netReturnPct: 0.0,
        maxDrawdownPct: 0.0,
        profitFactor: 0.0,
        sharpeEstimate: 0.0,
        usedLiveCandles: candles.isNotEmpty,
      );
    }

    final closes = candles.map((c) => (c['close'] as num).toDouble()).toList();
    final highs = candles.map((c) => (c['high'] as num).toDouble()).toList();
    final lows = candles.map((c) => (c['low'] as num).toDouble()).toList();
    final upRule = ruleText.toUpperCase();
    final useRsi = upRule.contains('RSI');

    double ema9 = closes.first;
    double ema21 = closes.first;
    const k9 = 2.0 / 10.0;
    const k21 = 2.0 / 22.0;

    final List<double> tradeReturns = [];
    bool inPosition = false;
    bool isLong = true;
    double entryPrice = 0.0;
    double prevEma9 = ema9;
    double prevEma21 = ema21;

    for (int i = 1; i < closes.length; i++) {
      final c = closes[i];
      final h = highs[i];
      final l = lows[i];
      ema9 = (c * k9) + (ema9 * (1.0 - k9));
      ema21 = (c * k21) + (ema21 * (1.0 - k21));

      if (inPosition && entryPrice > 0) {
        final slMove = stopLossPct / 100.0;
        final tgMove = targetPct / 100.0;
        if (isLong) {
          if (l <= entryPrice * (1.0 - slMove)) {
            tradeReturns.add(-stopLossPct);
            inPosition = false;
          } else if (h >= entryPrice * (1.0 + tgMove)) {
            tradeReturns.add(targetPct);
            inPosition = false;
          } else if (ema9 < ema21) {
            tradeReturns.add(((c - entryPrice) / entryPrice) * 100.0);
            inPosition = false;
          }
        } else {
          if (h >= entryPrice * (1.0 + slMove)) {
            tradeReturns.add(-stopLossPct);
            inPosition = false;
          } else if (l <= entryPrice * (1.0 - tgMove)) {
            tradeReturns.add(targetPct);
            inPosition = false;
          } else if (ema9 > ema21) {
            tradeReturns.add(((entryPrice - c) / entryPrice) * 100.0);
            inPosition = false;
          }
        }
      } else if (i >= 22) {
        final crossedUp = prevEma9 <= prevEma21 && ema9 > ema21;
        final crossedDn = prevEma9 >= prevEma21 && ema9 < ema21;
        double rsi = 50.0;
        if (useRsi && i >= 15) {
          double gains = 0.0, losses = 0.0;
          for (int k = i - 13; k <= i; k++) {
            final d = closes[k] - closes[k - 1];
            if (d > 0) gains += d;
            if (d < 0) losses += -d;
          }
          rsi = losses == 0 ? 100.0 : 100.0 - (100.0 / (1.0 + (gains / losses)));
        }
        if ((sidePreference == 'AUTO' || sidePreference == 'BUY') && crossedUp && (!useRsi || rsi >= 50.0)) {
          inPosition = true;
          isLong = true;
          entryPrice = c;
        } else if ((sidePreference == 'AUTO' || sidePreference == 'SELL') && crossedDn && (!useRsi || rsi <= 50.0)) {
          inPosition = true;
          isLong = false;
          entryPrice = c;
        }
      }
      prevEma9 = ema9;
      prevEma21 = ema21;
    }

    if (inPosition && entryPrice > 0) {
      final lastClose = closes.last;
      final pnlPct = isLong ? ((lastClose - entryPrice) / entryPrice) * 100.0 : ((entryPrice - lastClose) / entryPrice) * 100.0;
      tradeReturns.add(pnlPct);
    }

    int wins = 0;
    double equity = 100.0;
    double peak = 100.0;
    double maxDd = 0.0;
    double grossWin = 0.0;
    double grossLoss = 0.0;

    for (final r in tradeReturns) {
      if (r > 0) {
        wins++;
        grossWin += r;
      } else {
        grossLoss += r.abs();
      }
      equity = equity * (1.0 + (r / 100.0));
      if (equity > peak) peak = equity;
      final dd = peak > 0 ? ((peak - equity) / peak) * 100.0 : 0.0;
      if (dd > maxDd) maxDd = dd;
    }

    final totalTrades = tradeReturns.length;
    final netRet = equity - 100.0;
    final winRate = totalTrades > 0 ? (wins / totalTrades) * 100.0 : 0.0;
    final pf = grossLoss > 0 ? (grossWin / grossLoss) : (grossWin > 0 ? 3.0 : 0.0);

    double sharpe = 0.0;
    if (tradeReturns.length >= 2) {
      final mean = tradeReturns.reduce((a, b) => a + b) / tradeReturns.length;
      final variance = tradeReturns.map((r) => math.pow(r - mean, 2)).reduce((a, b) => a + b) / tradeReturns.length;
      final std = math.sqrt(variance);
      if (std > 0) {
        sharpe = (mean / std) * math.sqrt(tradeReturns.length.toDouble());
      }
    }

    final firstTs = DateTime.fromMillisecondsSinceEpoch((candles.first['ts'] as num).toInt());
    final lastTs = DateTime.fromMillisecondsSinceEpoch((candles.last['ts'] as num).toInt());
    final rangeStr = '${firstTs.day}/${firstTs.month}/${firstTs.year} – ${lastTs.day}/${lastTs.month}/${lastTs.year}';

    return BacktestSummary(
      symbol: underlying,
      timeframe: timeframe,
      candlesTested: candles.length,
      dateRange: rangeStr,
      totalTrades: totalTrades,
      wins: wins,
      winRatePct: double.parse(winRate.toStringAsFixed(1)),
      netReturnPct: double.parse(netRet.toStringAsFixed(2)),
      maxDrawdownPct: double.parse(maxDd.toStringAsFixed(2)),
      profitFactor: double.parse(pf.toStringAsFixed(2)),
      sharpeEstimate: double.parse(sharpe.clamp(-5.0, 6.0).toStringAsFixed(2)),
      usedLiveCandles: true,
    );
  }

  static Future<CompiledStrategySpec> compileAndBacktestPrompt(String prompt) async {
    final clean = prompt.trim();
    final up = clean.toUpperCase();
    final underlying = _detectUnderlying(up);
    final timeframe = _detectTimeframe(up);
    final side = (up.contains('SELL') || up.contains('SHORT')) ? 'SELL' : 'BUY';

    double sl = 1.0;
    double target = 2.0;
    final slMatch = RegExp(r'(\d+(?:\.\d+)?)\s*%?\s*(?:SL|STOP\s*LOSS)').firstMatch(up) ??
        RegExp(r'(?:SL|STOP\s*LOSS)\s*[:=]?\s*(\d+(?:\.\d+)?)').firstMatch(up);
    if (slMatch != null) {
      sl = (double.tryParse(slMatch.group(1)!) ?? 1.0).clamp(0.2, 50.0);
    }
    final tgMatch = RegExp(r'(\d+(?:\.\d+)?)\s*%?\s*(?:TARGET|TG|PROFIT)').firstMatch(up) ??
        RegExp(r'(?:TARGET|TG)\s*[:=]?\s*(\d+(?:\.\d+)?)').firstMatch(up);
    if (tgMatch != null) {
      target = (double.tryParse(tgMatch.group(1)!) ?? sl * 2.0).clamp(0.4, 100.0);
    } else {
      target = double.parse((sl * 2.0).clamp(0.5, 100.0).toStringAsFixed(1));
    }

    final resolved = await _resolveLiveTarget(underlying, up);
    final productType = (up.contains('POSITIONAL') || up.contains('SWING') || timeframe == '1D')
        ? (resolved.$2 == 'NFO' || resolved.$2 == 'BFO' || resolved.$2 == 'MCX' ? 'CARRYFORWARD' : 'DELIVERY')
        : (resolved.$2 == 'NFO' || resolved.$2 == 'BFO' || resolved.$2 == 'MCX' ? 'INTRADAY' : 'INTRADAY');

    final bt = await runBacktestOnCandles(
      underlying: underlying,
      timeframe: timeframe,
      ruleText: clean,
      stopLossPct: sl,
      targetPct: target,
      sidePreference: side,
    );

    final shortName = clean.length > 42 ? '${clean.substring(0, 42).trim()}…' : (clean.isEmpty ? '$underlying $timeframe Strategy' : clean);

    return CompiledStrategySpec(
      name: shortName,
      underlying: underlying,
      tradableSymbol: resolved.$1,
      exchange: resolved.$2,
      side: side,
      timeframe: timeframe,
      ruleSummary: clean.isEmpty ? 'EMA(9/21) + RSI(14) Live Crossover ($timeframe)' : clean,
      productType: productType,
      stopLossPct: sl,
      targetPct: target,
      liveLtp: resolved.$3,
      lotSize: resolved.$4,
      backtest: bt,
    );
  }
}
