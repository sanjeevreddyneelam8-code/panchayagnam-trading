import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import '../constants/api_url_constants.dart';
import '../constants/auth_header_helper.dart';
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
  final int lotMultiplier; // Client-selected scale: 1x, 2x, 3x, 5x, etc.
  final String exchange;
  final double stopLossPct;
  final double targetPct;
  final double dailyTargetInr;
  final double dailyMaxLossInr;
  final String status; // 'RUNNING' | 'PAUSED'
  final String lastTradeDate; // IST YYYY-MM-DD
  final String dailyCycleState; // 'IDLE' | 'IN_TRADE' | 'DONE_TODAY'
  final String dailyExitReason;
  final String activeSymbol;
  final String entrySide;
  final String entryAtIso;
  final double realizedTodayPnl;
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
    this.lotMultiplier = 1,
    this.exchange = 'NSE',
    this.stopLossPct = 1.0,
    this.targetPct = 2.0,
    this.dailyTargetInr = 0.0,
    this.dailyMaxLossInr = 0.0,
    required this.status,
    this.lastTradeDate = '',
    this.dailyCycleState = 'IDLE',
    this.dailyExitReason = '',
    this.activeSymbol = '',
    this.entrySide = '',
    this.entryAtIso = '',
    this.realizedTodayPnl = 0.0,
    required this.winRate,
    required this.capitalRequired,
    required this.createdAt,
  });

  SavedAlgoStrategyRecord copyWith({
    String? name,
    String? indicatorRule,
    String? status,
    String? programCode,
    int? qty,
    int? lotMultiplier,
    String? exchange,
    double? stopLossPct,
    double? targetPct,
    double? dailyTargetInr,
    double? dailyMaxLossInr,
    String? lastTradeDate,
    String? dailyCycleState,
    String? dailyExitReason,
    String? activeSymbol,
    String? entrySide,
    String? entryAtIso,
    double? realizedTodayPnl,
  }) =>
      SavedAlgoStrategyRecord(
        id: id,
        name: name ?? this.name,
        instrument: instrument,
        timeframe: timeframe,
        strategyType: strategyType,
        indicatorRule: indicatorRule ?? this.indicatorRule,
        programCode: programCode ?? this.programCode,
        qty: qty ?? this.qty,
        lotMultiplier: lotMultiplier ?? this.lotMultiplier,
        exchange: exchange ?? this.exchange,
        stopLossPct: stopLossPct ?? this.stopLossPct,
        targetPct: targetPct ?? this.targetPct,
        dailyTargetInr: dailyTargetInr ?? this.dailyTargetInr,
        dailyMaxLossInr: dailyMaxLossInr ?? this.dailyMaxLossInr,
        status: status ?? this.status,
        lastTradeDate: lastTradeDate ?? this.lastTradeDate,
        dailyCycleState: dailyCycleState ?? this.dailyCycleState,
        dailyExitReason: dailyExitReason ?? this.dailyExitReason,
        activeSymbol: activeSymbol ?? this.activeSymbol,
        entrySide: entrySide ?? this.entrySide,
        entryAtIso: entryAtIso ?? this.entryAtIso,
        realizedTodayPnl: realizedTodayPnl ?? this.realizedTodayPnl,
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
        'lotMultiplier': lotMultiplier,
        'exchange': exchange,
        'stopLossPct': stopLossPct,
        'targetPct': targetPct,
        'dailyTargetInr': dailyTargetInr,
        'dailyMaxLossInr': dailyMaxLossInr,
        'status': status,
        'lastTradeDate': lastTradeDate,
        'dailyCycleState': dailyCycleState,
        'dailyExitReason': dailyExitReason,
        'activeSymbol': activeSymbol,
        'entrySide': entrySide,
        'entryAtIso': entryAtIso,
        'realizedTodayPnl': realizedTodayPnl,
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
        lotMultiplier: ((j['lotMultiplier'] as num?)?.toInt() ?? 1).clamp(1, 25),
        exchange: (j['exchange'] ?? 'NSE').toString(),
        stopLossPct: (j['stopLossPct'] as num?)?.toDouble() ?? 1.0,
        targetPct: (j['targetPct'] as num?)?.toDouble() ?? 2.0,
        dailyTargetInr: (j['dailyTargetInr'] as num?)?.toDouble() ?? 0.0,
        dailyMaxLossInr: (j['dailyMaxLossInr'] as num?)?.toDouble() ?? 0.0,
        status: ((j['status'] ?? 'PAUSED').toString().toUpperCase() == 'RUNNING') ? 'RUNNING' : 'PAUSED',
        lastTradeDate: (j['lastTradeDate'] ?? '').toString(),
        dailyCycleState: (j['dailyCycleState'] ?? 'IDLE').toString(),
        dailyExitReason: (j['dailyExitReason'] ?? '').toString(),
        activeSymbol: (j['activeSymbol'] ?? '').toString(),
        entrySide: (j['entrySide'] ?? '').toString(),
        entryAtIso: (j['entryAtIso'] ?? '').toString(),
        realizedTodayPnl: (j['realizedTodayPnl'] as num?)?.toDouble() ?? 0.0,
        winRate: (j['winRate'] as num?)?.toDouble() ?? 0.0,
        capitalRequired: (j['capitalRequired'] ?? '₹25,000').toString(),
        createdAt: (j['createdAt'] ?? '').toString(),
      );
}

class DailyPaperPnlSummary {
  final String date;
  final int totalOrders;
  final int closedTrades;
  final int wins;
  final int losses;
  final double realizedPnl;
  final double unrealizedPnl;
  final String bestStrategy;

  double get netPnl => realizedPnl + unrealizedPnl;
  double get winRatePct => closedTrades > 0 ? (wins / closedTrades) * 100.0 : 0.0;

  const DailyPaperPnlSummary({
    required this.date,
    required this.totalOrders,
    required this.closedTrades,
    required this.wins,
    required this.losses,
    required this.realizedPnl,
    required this.unrealizedPnl,
    required this.bestStrategy,
  });
}

class PaperStrategyPerformance {
  final String strategyId;
  final String strategyName;
  final String instrument;
  final double todayPnl;
  final double totalRealizedPnl;
  final double openM2mPnl;
  final int totalTrades;
  final int closedTrades;
  final int wins;
  final int losses;
  final String status;
  final bool isInTrade;
  final bool isDeployedInReal;
  final SavedAlgoStrategyRecord? paperRecord;

  double get totalPnl => totalRealizedPnl + openM2mPnl;
  double get winRatePct => closedTrades > 0 ? (wins / closedTrades) * 100.0 : (paperRecord?.winRate ?? 0.0);

  const PaperStrategyPerformance({
    required this.strategyId,
    required this.strategyName,
    required this.instrument,
    required this.todayPnl,
    required this.totalRealizedPnl,
    required this.openM2mPnl,
    required this.totalTrades,
    required this.closedTrades,
    required this.wins,
    required this.losses,
    required this.status,
    required this.isInTrade,
    required this.isDeployedInReal,
    this.paperRecord,
  });
}

class StrategyEngineService {
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);
  static final ValueNotifier<int> orderRevision = ValueNotifier<int>(0);
  static final ValueNotifier<String?> lastAutoExitAlert = ValueNotifier<String?>(null);
  static Timer? _pnlMonitorTimer;
  static bool _pnlMonitorBusy = false;
  static bool _quoteListenerAttached = false;
  static bool _liveLegsSyncBusy = false;
  static DateTime? _lastLiveLegsSyncAt;
  static DateTime? _lastMtmRevisionAt;
  static List<Map<String, dynamic>> _cachedLiveLegs = [];
  static final Set<String> _inFlightStrategyIds = <String>{};
  static final Set<String> _inFlightExitStrategyIds = <String>{};
  static final Map<String, DateTime> _recentAutoExitAt = <String, DateTime>{};

  static Timer? _syncPushTimer;
  static DateTime? _lastServerSyncAt;
  static bool _syncFetchInFlight = false;
  static bool _syncPushInFlight = false;
  static bool _pushQueued = false;
  static bool _queuedForceReset = false;
  static bool _hasPendingLocalSync = false;
  static int _mutationSeq = 0;
  static bool _isApplyingServerState = false;
  static final Set<String> _dirtyLiveUpserts = <String>{};
  static final Set<String> _dirtyLiveDeletes = <String>{};
  static final Set<String> _dirtyPaperUpserts = <String>{};
  static final Set<String> _dirtyPaperDeletes = <String>{};
  static bool _dirtyPaperPositions = false;
  static bool _dirtyLiveOrders = false;
  static bool _dirtyPaperOrders = false;

  static String get _syncTsKey {
    final uid = CopyTradingEngine.currentPyUserId();
    return 'py_algo_sync_ts_v1_${uid > 0 ? uid : 0}';
  }

  static String get _liveClearedAtKey {
    final uid = CopyTradingEngine.currentPyUserId();
    return 'py_live_cleared_ts_v1_${uid > 0 ? uid : 0}';
  }

  static String get _deletedLiveTombstonesKey {
    final uid = CopyTradingEngine.currentPyUserId();
    return 'py_deleted_live_ids_v1_${uid > 0 ? uid : 0}';
  }

  static String get _deletedPaperTombstonesKey {
    final uid = CopyTradingEngine.currentPyUserId();
    return 'py_deleted_paper_ids_v1_${uid > 0 ? uid : 0}';
  }

  static String get _armedLiveTsKey {
    final uid = CopyTradingEngine.currentPyUserId();
    return 'py_armed_live_ts_v1_${uid > 0 ? uid : 0}';
  }

  static String get _armedPaperTsKey {
    final uid = CopyTradingEngine.currentPyUserId();
    return 'py_armed_paper_ts_v1_${uid > 0 ? uid : 0}';
  }

  static int _lastKnownServerTs = 0;
  static int _lastKnownServerArmedLiveTs = 0;
  static int _lastKnownServerArmedPaperTs = 0;
  static bool? _lastKnownServerArmedLive;
  static bool? _lastKnownServerArmedPaper;

  static String get _storageKey {
    final uid = CopyTradingEngine.currentPyUserId();
    return 'py_user_algo_strategies_v3_${uid > 0 ? uid : 0}';
  }

  static String get _legacyStorageKey {
    final uid = CopyTradingEngine.currentPyUserId();
    return 'py_user_algo_strategies_v2_${uid > 0 ? uid : 0}';
  }

  static String get _paperStrategiesKey {
    final uid = CopyTradingEngine.currentPyUserId();
    return 'py_user_paper_strategies_v1_${uid > 0 ? uid : 0}';
  }

  static String get _armedKey {
    final uid = CopyTradingEngine.currentPyUserId();
    return 'py_auto_exec_armed_v2_${uid > 0 ? uid : 0}';
  }

  static String get _paperArmedKey {
    final uid = CopyTradingEngine.currentPyUserId();
    return 'py_paper_exec_armed_v1_${uid > 0 ? uid : 0}';
  }

  static String get _paperModeKey {
    final uid = CopyTradingEngine.currentPyUserId();
    return 'py_auto_paper_mode_v1_${uid > 0 ? uid : 0}';
  }

  static String get _paperPositionsKey {
    final uid = CopyTradingEngine.currentPyUserId();
    return 'py_auto_paper_positions_v1_${uid > 0 ? uid : 0}';
  }

  static String get _paperOrdersKey {
    final uid = CopyTradingEngine.currentPyUserId();
    return 'py_auto_paper_orders_v1_${uid > 0 ? uid : 0}';
  }

  static String get _liveOrdersKey {
    final uid = CopyTradingEngine.currentPyUserId();
    return 'py_auto_live_orders_v1_${uid > 0 ? uid : 0}';
  }

  static String get _paperSanitizedKey {
    final uid = CopyTradingEngine.currentPyUserId();
    return 'py_paper_sanitized_v5_${uid > 0 ? uid : 0}';
  }

  static String get _liveSanitizedKey {
    final uid = CopyTradingEngine.currentPyUserId();
    return 'py_live_sanitized_v2_${uid > 0 ? uid : 0}';
  }

  static double? _parseInrFromReason(String reason) {
    final m = RegExp(r'([+-])?\s*₹\s*([0-9][0-9,]*(?:\.[0-9]+)?)').firstMatch(reason);
    if (m == null) return null;
    final val = double.tryParse((m.group(2) ?? '').replaceAll(',', ''));
    if (val == null) return null;
    return m.group(1) == '-' ? -val : val;
  }

  static List<Map<String, dynamic>> loadPaperOrders() {
    final items = _loadOrderList(_paperOrdersKey);
    if (html.window.localStorage[_paperSanitizedKey] == '1') {
      return items;
    }
    try {
      final paperStrats = loadSavedStrategies(isPaper: true);
      final stratMap = {for (final s in paperStrats) s.id: s};
      bool ordersChanged = false;
      bool stratsChanged = false;
      final today = todayIstDate();

      // 1. Ensure DONE_TODAY strategies have consistent P&L sign matching dailyExitReason
      for (int i = 0; i < paperStrats.length; i++) {
        final s = paperStrats[i];
        if (s.dailyCycleState != 'DONE_TODAY') continue;
        final reasonUpper = s.dailyExitReason.toUpperCase();
        final bool isSl = reasonUpper.contains('STOP LOSS') || reasonUpper.contains('SL HIT') || reasonUpper.contains('(-₹');
        final bool isTgt = !isSl && (reasonUpper.contains('TARGET') || reasonUpper.contains('PROFIT-LOCK'));
        if (isSl && s.realizedTodayPnl >= 0) {
          final parsed = _parseInrFromReason(s.dailyExitReason);
          final double fixedSl = (parsed != null && parsed < 0)
              ? parsed
              : -(s.dailyMaxLossInr > 0 ? s.dailyMaxLossInr : 750.0);
          paperStrats[i] = s.copyWith(realizedTodayPnl: fixedSl);
          stratsChanged = true;
        } else if (isTgt && s.realizedTodayPnl <= 0) {
          final parsed = _parseInrFromReason(s.dailyExitReason);
          final double fixedTgt = (parsed != null && parsed > 0)
              ? parsed
              : (s.dailyTargetInr > 0 ? s.dailyTargetInr : 1500.0);
          paperStrats[i] = s.copyWith(realizedTodayPnl: fixedTgt);
          stratsChanged = true;
        }
      }

      // 2. Clamp corrupted lakhs glitch orders AND align today's latest SL-exited order sign
      final updatedStratMap = {for (final s in paperStrats) s.id: s};
      for (int i = 0; i < items.length; i++) {
        final o = items[i];
        final rawPnl = (o['pnl'] as num?)?.toDouble();
        if (rawPnl == null) continue;
        final sid = (o['strategyId'] ?? '').toString();
        final s = updatedStratMap[sid];
        final double capTgt = (s != null && s.dailyTargetInr > 0) ? s.dailyTargetInr : 2000.0;
        final double capSl = (s != null && s.dailyMaxLossInr > 0) ? s.dailyMaxLossInr : 1000.0;
        final bool stratDoneSlToday = s != null &&
            s.dailyCycleState == 'DONE_TODAY' &&
            s.lastTradeDate == today &&
            (o['date'] ?? '').toString() == today &&
            (s.dailyExitReason.toUpperCase().contains('STOP LOSS') || s.dailyExitReason.toUpperCase().contains('SL'));

        if (stratDoneSlToday && rawPnl > 0 && s.realizedTodayPnl < 0) {
          o['pnl'] = s.realizedTodayPnl;
          o['remarks'] = '${s.dailyExitReason} • Normalized';
          ordersChanged = true;
        } else if (rawPnl > capTgt * 2.5 || rawPnl < -capSl * 2.5 || rawPnl.abs() > 15000.0) {
          final double clamped = rawPnl >= 0 ? capTgt : -capSl;
          o['pnl'] = clamped;
          o['remarks'] = '${rawPnl >= 0 ? "Target Reached" : "Stop Loss Reached"} (${clamped >= 0 ? "+" : "-"}₹${clamped.abs().toStringAsFixed(0)}) • Bracket Normalized';
          ordersChanged = true;
        }
      }

      if (ordersChanged) {
        _writeOrderList(_paperOrdersKey, items);
      }
      if (stratsChanged) {
        _writeStrategiesRaw(paperStrats, isPaper: true);
      }
      html.window.localStorage[_paperSanitizedKey] = '1';
    } catch (_) {}
    return items;
  }

  static List<Map<String, dynamic>> loadLiveOrders() {
    final items = _loadOrderList(_liveOrdersKey);
    if (html.window.localStorage[_liveSanitizedKey] == '1') {
      return items;
    }
    try {
      final seenKeys = <String>{};
      final cleaned = <Map<String, dynamic>>[];
      for (final o in items) {
        final d = _extractOrderIstDate(o);
        if (d.isEmpty) continue; // Drop legacy un-dated orders so they cannot leak onto today
        final oid = (o['orderId'] ?? '').toString().trim();
        final st = (o['status'] ?? '').toString().toUpperCase();
        final pnl = (o['pnl'] as num?)?.toDouble();
        // Drop bogus phantom lakhs glitch exits lacking real broker sync remarks
        if (st.contains('EXIT') && pnl != null && pnl.abs() > 25000.0 && !(o['remarks'] ?? '').toString().contains('Broker')) {
          continue;
        }
        final dedupKey = oid.isNotEmpty
            ? '$oid|${o['symbol'] ?? ""}|$st'
            : '${o['strategyId'] ?? ""}|${o['symbol'] ?? ""}|$st|${o['time'] ?? ""}|$pnl';
        if (seenKeys.add(dedupKey)) {
          cleaned.add(o);
        }
      }
      if (cleaned.length != items.length) {
        _writeOrderList(_liveOrdersKey, cleaned);
      }
      html.window.localStorage[_liveSanitizedKey] = '1';
      return cleaned;
    } catch (_) {
      return items;
    }
  }

  static List<Map<String, dynamic>> _loadOrderList(String key) {
    try {
      final raw = html.window.localStorage[key];
      if (raw == null || raw.isEmpty) return [];
      final dec = jsonDecode(raw);
      if (dec is! List) return [];
      return dec.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (_) {
      return [];
    }
  }

  static void _writeOrderList(String key, List<Map<String, dynamic>> items) {
    try {
      html.window.localStorage[key] = jsonEncode(items.take(500).toList());
      if (key == _liveOrdersKey) {
        _dirtyLiveOrders = true;
      } else if (key == _paperOrdersKey) {
        _dirtyPaperOrders = true;
      }
      _scheduleServerPush(immediate: true);
    } catch (_) {}
  }

  static void recordPaperOrder({
    required String strategyId,
    required String strategyName,
    required String symbol,
    required String side,
    required int qty,
    required double price,
    required String status,
    String remarks = '',
    double? pnl,
  }) {
    _appendOrderRecord(
      key: _paperOrdersKey,
      idPrefix: 'PAPER',
      product: 'INTRADAY (PAPER)',
      clientId: 'PAPER-SANDBOX',
      broker: 'PAPER SANDBOX',
      source: 'PAPER ($strategyName)',
      isPaper: true,
      strategyId: strategyId,
      strategyName: strategyName,
      symbol: symbol,
      side: side,
      qty: qty,
      price: price,
      status: status,
      remarks: remarks,
      pnl: pnl,
    );
  }

  static void recordLiveOrder({
    required String strategyId,
    required String strategyName,
    required String symbol,
    required String side,
    required int qty,
    required double price,
    required String status,
    String broker = 'BROKER',
    String remarks = '',
    double? pnl,
    String? orderId,
  }) {
    _appendOrderRecord(
      key: _liveOrdersKey,
      idPrefix: 'LIVE',
      product: 'INTRADAY',
      clientId: broker,
      broker: broker,
      source: 'AUTO ($strategyName)',
      isPaper: false,
      strategyId: strategyId,
      strategyName: strategyName,
      symbol: symbol,
      side: side,
      qty: qty,
      price: price,
      status: status,
      remarks: remarks,
      pnl: pnl,
      explicitOrderId: orderId,
    );
  }

  static void _appendOrderRecord({
    required String key,
    required String idPrefix,
    required String product,
    required String clientId,
    required String broker,
    required String source,
    required bool isPaper,
    required String strategyId,
    required String strategyName,
    required String symbol,
    required String side,
    required int qty,
    required double price,
    required String status,
    String remarks = '',
    double? pnl,
    String? explicitOrderId,
  }) {
    final now = DateTime.now();
    final orders = _loadOrderList(key);
    orders.insert(0, {
      'orderId': (explicitOrderId != null && explicitOrderId.isNotEmpty)
          ? explicitOrderId
          : '$idPrefix-${now.millisecondsSinceEpoch % 1000000}',
      'date': todayIstDate(),
      'time': DateFormat('dd-MMM-yyyy HH:mm:ss').format(now),
      'displayTime': DateFormat('hh:mm:ss a').format(now),
      'sortTs': now.millisecondsSinceEpoch,
      'strategyId': strategyId,
      'strategyName': strategyName,
      'symbol': symbol,
      'side': side.toUpperCase(),
      'type': 'MARKET',
      'product': product,
      'qty': '$qty / $qty',
      'qtyNum': qty,
      'price': price,
      'status': status,
      'clientId': clientId,
      'broker': broker,
      'source': source,
      'remarks': remarks,
      'pnl': pnl,
      'latency': isPaper ? '4ms' : '12ms',
      'isPaper': isPaper,
    });
    _writeOrderList(key, orders);
    _bumpOrderRevision();
    _bumpRevision();
  }

  static void clearPaperOrders() {
    _writeOrderList(_paperOrdersKey, []);
    _scheduleServerPush(forceReset: true, immediate: true);
    _bumpOrderRevision();
    _bumpRevision();
  }

  static void resetAllPaperTradingData() {
    _writePaperPositions([]);
    _writeOrderList(_paperOrdersKey, []);
    final paperStrats = loadSavedStrategies(isPaper: true);
    final resetList = paperStrats
        .map((s) => s.copyWith(
              lastTradeDate: '',
              dailyCycleState: 'IDLE',
              dailyExitReason: '',
              activeSymbol: '',
              entrySide: '',
              entryAtIso: '',
              realizedTodayPnl: 0.0,
            ))
        .toList();
    _writeStrategiesRaw(resetList, isPaper: true);
    _inFlightStrategyIds.clear();
    _scheduleServerPush(forceReset: true, immediate: true);
    _bumpOrderRevision();
    _bumpRevision();
  }

  static void clearLiveOrders() {
    try {
      html.window.localStorage[_liveClearedAtKey] = DateTime.now().millisecondsSinceEpoch.toString();
    } catch (_) {}
    _writeOrderList(_liveOrdersKey, []);
    _scheduleServerPush(forceReset: true, immediate: true);
    _bumpOrderRevision();
    _bumpRevision();
  }

  static void resetAllLiveTradingData() {
    try {
      final nowMs = math.max(DateTime.now().millisecondsSinceEpoch, _lastKnownServerTs + 25);
      html.window.localStorage[_armedKey] = 'false';
      html.window.localStorage[_armedLiveTsKey] = nowMs.toString();
      html.window.localStorage[_liveClearedAtKey] = nowMs.toString();
      _lastKnownServerArmedLive = false;
      _lastKnownServerArmedLiveTs = nowMs;
      html.window.localStorage[_liveOrdersKey] = '[]';
      final liveStrats = loadSavedStrategies(isPaper: false);
      final resetList = liveStrats
          .map((s) => s.copyWith(
                status: 'PAUSED',
                lastTradeDate: '',
                dailyCycleState: 'IDLE',
                dailyExitReason: '',
                activeSymbol: '',
                entrySide: '',
                entryAtIso: '',
                realizedTodayPnl: 0.0,
              ))
          .toList();
      _writeStrategiesRaw(resetList, isPaper: false);
      _inFlightStrategyIds.clear();
      _inFlightExitStrategyIds.clear();
      _scheduleServerPush(forceReset: true, immediate: true);
      _bumpOrderRevision();
      _bumpRevision();
    } catch (_) {}
  }

  static bool isAutoPaperMode() {
    try {
      return html.window.localStorage[_paperModeKey] == 'true';
    } catch (_) {
      return false;
    }
  }

  static void setAutoPaperMode(bool enabled) {
    try {
      html.window.localStorage[_paperModeKey] = enabled ? 'true' : 'false';
      if (enabled) ensurePnlMonitorRunning();
      _bumpRevision();
    } catch (_) {}
  }

  static List<Map<String, dynamic>> loadPaperPositions() {
    try {
      final raw = html.window.localStorage[_paperPositionsKey];
      if (raw == null || raw.isEmpty) return [];
      final dec = jsonDecode(raw);
      if (dec is! List) return [];
      return dec.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (_) {
      return [];
    }
  }

  static void _writePaperPositions(List<Map<String, dynamic>> items) {
    try {
      html.window.localStorage[_paperPositionsKey] = jsonEncode(items);
      _dirtyPaperPositions = true;
      _hasPendingLocalSync = true;
      _mutationSeq++;
      _scheduleServerPush(immediate: true);
    } catch (_) {}
  }

  static bool openPaperPosition({
    required String strategyId,
    required String strategyName,
    required String symbol,
    required String side,
    required int qty,
    required double entryPrice,
  }) {
    final today = todayIstDate();
    final existingPaperStrats = loadSavedStrategies(isPaper: true);
    final matchedStrat = existingPaperStrats.where((s) => s.id == strategyId).firstOrNull;
    if (matchedStrat != null &&
        matchedStrat.lastTradeDate == today &&
        matchedStrat.dailyCycleState != 'IDLE') {
      return false; // Strictly 1 entry per day! Wait until tomorrow.
    }
    final canon = canonicalSymbol(symbol);
    final items = loadPaperPositions()
      ..removeWhere((p) => p['strategyId'] == strategyId);
    items.insert(0, {
      'strategyId': strategyId,
      'strategyName': strategyName,
      'symbol': symbol,
      'canonSymbol': canon,
      'side': side.toUpperCase(),
      'qty': qty,
      'entryPrice': entryPrice,
      'ltp': entryPrice,
      'pnl': 0.0,
      'openedAt': DateTime.now().toIso8601String(),
    });
    _writePaperPositions(items);
    markStrategyInTrade(strategyId, symbol: symbol, side: side, isPaper: true);
    ensurePnlMonitorRunning();
    recordPaperOrder(
      strategyId: strategyId,
      strategyName: strategyName,
      symbol: symbol,
      side: side,
      qty: qty,
      price: entryPrice,
      status: 'PAPER FILLED',
      remarks: 'Simulated Entry (${side.toUpperCase()} $qty @ ₹${entryPrice.toStringAsFixed(2)})',
    );
    _bumpRevision();
    return true;
  }

  static void upgradeUndersizedPaperPosition(String strategyId, int targetQty) {
    if (targetQty <= 1) return;
    final items = loadPaperPositions();
    bool changed = false;
    for (int i = 0; i < items.length; i++) {
      final p = items[i];
      if (p['strategyId'] == strategyId) {
        final curQty = (p['qty'] as num?)?.toInt() ?? 1;
        if (curQty <= 1) {
          final entry = (p['entryPrice'] as num?)?.toDouble() ?? 0.0;
          final ltp = (p['ltp'] as num?)?.toDouble() ?? entry;
          final isBuy = (p['side'] ?? 'BUY').toString().toUpperCase() == 'BUY';
          p['qty'] = targetQty;
          if (entry > 0 && ltp > 0) {
            p['pnl'] = (isBuy ? (ltp - entry) : (entry - ltp)) * targetQty;
          }
          changed = true;
        }
      }
    }
    if (changed) {
      _writePaperPositions(items);
    }
  }

  static void closePaperPosition(String strategyId, {String reason = 'MANUAL_PAPER_CLOSE', double? overridePnl}) {
    final items = loadPaperPositions();
    final idx = items.indexWhere((p) => p['strategyId'] == strategyId);
    double pnl = overridePnl ?? 0.0;
    if (idx >= 0) {
      final p = items[idx];
      pnl = overridePnl ?? ((p['pnl'] as num?)?.toDouble() ?? 0.0);
      final exitSide = (p['side'] ?? 'BUY').toString().toUpperCase() == 'BUY' ? 'SELL' : 'BUY';
      final exitPx = (p['ltp'] as num?)?.toDouble() ?? ((p['entryPrice'] as num?)?.toDouble() ?? 0.0);
      final qty = (p['qty'] as num?)?.toInt() ?? 1;
      items.removeAt(idx);
      _writePaperPositions(items);
      recordPaperOrder(
        strategyId: strategyId,
        strategyName: (p['strategyName'] ?? strategyId).toString(),
        symbol: (p['symbol'] ?? '').toString(),
        side: exitSide,
        qty: qty,
        price: exitPx,
        status: 'PAPER EXITED',
        remarks: '$reason • P&L ${pnl >= 0 ? "+" : "-"}₹${pnl.abs().toStringAsFixed(2)}',
        pnl: pnl,
      );
    }
    markStrategyDoneToday(strategyId, reason: reason, pnl: pnl, isPaper: true);
    _bumpRevision();
  }

  static void resetStrategyCycleForPaperRetest(String id) {
    final existing = loadSavedStrategies(isPaper: true);
    bool changed = false;
    for (int i = 0; i < existing.length; i++) {
      if (existing[i].id == id) {
        existing[i] = existing[i].copyWith(
          lastTradeDate: '',
          dailyCycleState: 'IDLE',
          dailyExitReason: '',
          activeSymbol: '',
          entrySide: '',
          entryAtIso: '',
          realizedTodayPnl: 0.0,
        );
        changed = true;
      }
    }
    if (changed) {
      _writeStrategiesRaw(existing, isPaper: true);
    }
    final pList = loadPaperPositions()..removeWhere((p) => p['strategyId'] == id);
    _writePaperPositions(pList);
    _bumpRevision();
  }

  static String todayIstDate() {
    final ist = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    final mm = ist.month.toString().padLeft(2, '0');
    final dd = ist.day.toString().padLeft(2, '0');
    return '${ist.year}-$mm-$dd';
  }

  static String canonicalSymbol(String raw) {
    var clean = raw
        .toUpperCase()
        .replaceAll('MCX:', '')
        .replaceAll('NSE:', '')
        .replaceAll('BSE:', '')
        .replaceAll(' (ETF)', '')
        .trim();
    clean = clean.replaceAll(RegExp(r'\s+'), '');
    clean = clean
        .replaceFirst(RegExp(r'-(EQ|BE|FUT|OPT|INDEX)$'), '')
        .replaceFirst(RegExp(r'\d{1,2}[A-Z]{3}\d{2,4}FUT$'), '')
        .replaceFirst(RegExp(r'FUT$'), '');
    if (clean == 'NIFTY50' || clean == 'NIFTY') return 'NIFTY';
    if (clean == 'BANKNIFTY') return 'BANKNIFTY';
    return clean.trim();
  }

  static void _bumpRevision() {
    revision.value = revision.value + 1;
  }

  static void _bumpOrderRevision() {
    orderRevision.value = orderRevision.value + 1;
  }

  static void _bumpMtmRevisionThrottled() {
    final now = DateTime.now();
    if (_lastMtmRevisionAt != null && now.difference(_lastMtmRevisionAt!).inMilliseconds < 2000) {
      return;
    }
    _lastMtmRevisionAt = now;
    revision.value = revision.value + 1;
  }

  static bool isAutoExecuteArmed({bool isPaper = false}) {
    try {
      return html.window.localStorage[isPaper ? _paperArmedKey : _armedKey] == 'true';
    } catch (_) {
      return false;
    }
  }

  static void setAutoExecuteArmed(bool armed, {bool isPaper = false}) {
    try {
      final k = isPaper ? _paperArmedKey : _armedKey;
      final tsKey = isPaper ? _armedPaperTsKey : _armedLiveTsKey;
      final int localTs = int.tryParse(html.window.localStorage[_syncTsKey] ?? '') ?? 0;
      final int toggleTs = math.max(
        DateTime.now().millisecondsSinceEpoch,
        math.max(_lastKnownServerTs, localTs) + 10,
      );
      html.window.localStorage[k] = armed ? 'true' : 'false';
      html.window.localStorage[tsKey] = toggleTs.toString();
      if (isPaper) {
        _lastKnownServerArmedPaper = armed;
        _lastKnownServerArmedPaperTs = toggleTs;
      } else {
        _lastKnownServerArmedLive = armed;
        _lastKnownServerArmedLiveTs = toggleTs;
      }
      if (armed) {
        ensurePnlMonitorRunning();
      }
      _syncPushTimer?.cancel();
      _bumpRevision();
      unawaited(_pushArmedToggleNow(isPaper: isPaper, armed: armed, toggleTs: toggleTs));
    } catch (_) {}
  }

  static Future<void> _pushArmedToggleNow({
    required bool isPaper,
    required bool armed,
    required int toggleTs,
  }) async {
    try {
      final token = (html.window.sessionStorage['auth_token'] ?? '').trim();
      if (token.isEmpty) return;

      // Read current server workspace first so toggling ON/OFF on this laptop never overwrites
      // strategies/orders changed on another laptop, and wins cleanly over clock skew.
      Map<String, dynamic> merged = {
        'liveStrategies': html.window.localStorage[_storageKey] ?? '[]',
        'paperStrategies': html.window.localStorage[_paperStrategiesKey] ?? '[]',
        'paperPositions': html.window.localStorage[_paperPositionsKey] ?? '[]',
        'paperOrders': html.window.localStorage[_paperOrdersKey] ?? '[]',
        'liveOrders': html.window.localStorage[_liveOrdersKey] ?? '[]',
        'armedLive': html.window.localStorage[_armedKey] == 'true',
        'armedPaper': html.window.localStorage[_paperArmedKey] == 'true',
        'paperMode': html.window.localStorage[_paperModeKey] == 'true',
      };
      int srvTs = 0;
      try {
        final getResp = await http
            .get(Uri.parse('${ApiUrls.baseUrl}/api/v1/user/algo-state'), headers: AuthHeaderHelper.getHeaders())
            .timeout(const Duration(seconds: 6));
        if (getResp.statusCode == 200) {
          final dec = jsonDecode(getResp.body);
          if (dec is Map && dec['status'] == 'SUCCESS') {
            srvTs = (dec['updatedAtMs'] as num?)?.toInt() ?? 0;
            if (dec['state'] is Map) {
              merged.addAll(Map<String, dynamic>.from(dec['state'] as Map));
            }
          }
        }
      } catch (_) {}

      final int effectiveTs = math.max(toggleTs, srvTs + 10);
      final tsKey = isPaper ? _armedPaperTsKey : _armedLiveTsKey;
      html.window.localStorage[tsKey] = effectiveTs.toString();
      merged['updatedAtMs'] = effectiveTs;
      if (isPaper) {
        merged['armedPaper'] = armed;
        merged['armedPaperUpdatedAtMs'] = effectiveTs;
        _lastKnownServerArmedPaper = armed;
        _lastKnownServerArmedPaperTs = effectiveTs;
      } else {
        merged['armedLive'] = armed;
        merged['armedLiveUpdatedAtMs'] = effectiveTs;
        _lastKnownServerArmedLive = armed;
        _lastKnownServerArmedLiveTs = effectiveTs;
      }

      final putResp = await http
          .put(
            Uri.parse('${ApiUrls.baseUrl}/api/v1/user/algo-state'),
            headers: AuthHeaderHelper.getHeaders(),
            body: jsonEncode(merged),
          )
          .timeout(const Duration(seconds: 8));
      if (putResp.statusCode == 200) {
        final pDec = jsonDecode(putResp.body);
        if (pDec is Map && pDec['ignoredStale'] == true) {
          final int serverTopTs = (pDec['updatedAtMs'] as num?)?.toInt() ?? effectiveTs;
          final int retryTs = serverTopTs + 15;
          merged['updatedAtMs'] = retryTs;
          if (isPaper) {
            merged['armedPaperUpdatedAtMs'] = retryTs;
            _lastKnownServerArmedPaperTs = retryTs;
          } else {
            merged['armedLiveUpdatedAtMs'] = retryTs;
            _lastKnownServerArmedLiveTs = retryTs;
          }
          html.window.localStorage[tsKey] = retryTs.toString();
          final retryResp = await http
              .put(
                Uri.parse('${ApiUrls.baseUrl}/api/v1/user/algo-state'),
                headers: AuthHeaderHelper.getHeaders(),
                body: jsonEncode(merged),
              )
              .timeout(const Duration(seconds: 8));
          if (retryResp.statusCode == 200) {
            _lastKnownServerTs = retryTs;
            html.window.localStorage[_syncTsKey] = retryTs.toString();
          }
        } else {
          _lastKnownServerTs = effectiveTs;
          html.window.localStorage[_syncTsKey] = effectiveTs.toString();
        }
      }
    } catch (_) {}
  }

  static Future<void> syncForCurrentUser() async {
    _syncPushTimer?.cancel();
    _lastServerSyncAt = null;
    _syncFetchInFlight = false;
    _syncPushInFlight = false;
    _pushQueued = false;
    _hasPendingLocalSync = false;
    _dirtyLiveUpserts.clear();
    _dirtyLiveDeletes.clear();
    _dirtyPaperUpserts.clear();
    _dirtyPaperDeletes.clear();
    _dirtyPaperPositions = false;
    _dirtyLiveOrders = false;
    _dirtyPaperOrders = false;
    _lastKnownServerTs = 0;
    _lastKnownServerArmedLiveTs = 0;
    _lastKnownServerArmedPaperTs = 0;
    _lastKnownServerArmedLive = null;
    _lastKnownServerArmedPaper = null;
    await syncFromServer(force: true);
  }

  static void resetForLogout() {
    _syncPushTimer?.cancel();
    _lastServerSyncAt = null;
    _syncFetchInFlight = false;
    _syncPushInFlight = false;
    _pushQueued = false;
    _hasPendingLocalSync = false;
    _dirtyLiveUpserts.clear();
    _dirtyLiveDeletes.clear();
    _dirtyPaperUpserts.clear();
    _dirtyPaperDeletes.clear();
    _dirtyPaperPositions = false;
    _dirtyLiveOrders = false;
    _dirtyPaperOrders = false;
    _lastKnownServerTs = 0;
    _lastKnownServerArmedLiveTs = 0;
    _lastKnownServerArmedPaperTs = 0;
    _lastKnownServerArmedLive = null;
    _lastKnownServerArmedPaper = null;
    _inFlightStrategyIds.clear();
    _inFlightExitStrategyIds.clear();
    _bumpRevision();
  }

  static void _markDirtyUpserts(Iterable<String> ids, {required bool isPaper, bool immediate = false}) {
    if (_isApplyingServerState) return;
    final ups = isPaper ? _dirtyPaperUpserts : _dirtyLiveUpserts;
    final dels = isPaper ? _dirtyPaperDeletes : _dirtyLiveDeletes;
    final tombs = _loadDeletedTombstones(isPaper: isPaper);
    bool tombsChanged = false;
    for (final id in ids) {
      if (id.isNotEmpty) {
        ups.add(id);
        dels.remove(id);
        if (tombs.remove(id) != null) tombsChanged = true;
      }
    }
    if (tombsChanged) {
      _saveDeletedTombstones(tombs, isPaper: isPaper);
    }
    _hasPendingLocalSync = true;
    _mutationSeq++;
    _scheduleServerPush(immediate: immediate);
  }

  static Map<String, int> _loadDeletedTombstones({required bool isPaper}) {
    try {
      final raw = html.window.localStorage[isPaper ? _deletedPaperTombstonesKey : _deletedLiveTombstonesKey];
      if (raw == null || raw.isEmpty) return {};
      final dec = jsonDecode(raw);
      if (dec is! Map) return {};
      final cutoff = DateTime.now().millisecondsSinceEpoch - const Duration(hours: 24).inMilliseconds;
      final out = <String, int>{};
      dec.forEach((k, v) {
        final ts = (v as num?)?.toInt() ?? 0;
        if (k != null && ts >= cutoff) out[k.toString()] = ts;
      });
      return out;
    } catch (_) {
      return {};
    }
  }

  static void _saveDeletedTombstones(Map<String, int> map, {required bool isPaper}) {
    try {
      html.window.localStorage[isPaper ? _deletedPaperTombstonesKey : _deletedLiveTombstonesKey] = jsonEncode(map);
    } catch (_) {}
  }

  static void _markDirtyDelete(String id, {required bool isPaper}) {
    if (_isApplyingServerState || id.isEmpty) return;
    final ups = isPaper ? _dirtyPaperUpserts : _dirtyLiveUpserts;
    final dels = isPaper ? _dirtyPaperDeletes : _dirtyLiveDeletes;
    ups.remove(id);
    dels.add(id);
    final tombs = _loadDeletedTombstones(isPaper: isPaper);
    tombs[id] = DateTime.now().millisecondsSinceEpoch;
    _saveDeletedTombstones(tombs, isPaper: isPaper);
    _hasPendingLocalSync = true;
    _mutationSeq++;
    _scheduleServerPush(immediate: true);
  }

  static void notifyWorkspaceMutated({bool immediate = false}) {
    _hasPendingLocalSync = true;
    _mutationSeq++;
    _scheduleServerPush(immediate: immediate);
  }

  static void _scheduleServerPush({bool forceReset = false, bool immediate = false}) {
    if (_isApplyingServerState) return;
    try {
      final token = (html.window.sessionStorage['auth_token'] ?? '').trim();
      if (token.isEmpty) return;
      _hasPendingLocalSync = true;
      if (forceReset) _queuedForceReset = true;
      final nowMs = math.max(DateTime.now().millisecondsSinceEpoch, _lastKnownServerTs + 15);
      _syncPushTimer?.cancel();
      if (immediate) {
        unawaited(pushStateToServer(updatedAtMs: nowMs, forceReset: forceReset));
      } else {
        _syncPushTimer = Timer(const Duration(milliseconds: 500), () {
          unawaited(pushStateToServer(updatedAtMs: nowMs, forceReset: forceReset));
        });
      }
    } catch (_) {}
  }

  static String _mergeStrategyJsonStrings(
    String localRaw,
    dynamic serverRawVal,
    Set<String> upserts,
    Set<String> deletes,
  ) {
    final List<Map<String, dynamic>> localList = [];
    final List<Map<String, dynamic>> serverList = [];
    try {
      final dec = jsonDecode(localRaw);
      if (dec is List) {
        for (final e in dec) {
          if (e is Map) localList.add(Map<String, dynamic>.from(e));
        }
      }
    } catch (_) {}
    if (serverRawVal is String && serverRawVal.isNotEmpty) {
      try {
        final dec = jsonDecode(serverRawVal);
        if (dec is List) {
          for (final e in dec) {
            if (e is Map) serverList.add(Map<String, dynamic>.from(e));
          }
        }
      } catch (_) {}
    }

    final Map<String, Map<String, dynamic>> localById = {
      for (final m in localList)
        if ((m['id'] ?? '').toString().isNotEmpty) (m['id'] ?? '').toString(): m,
    };

    // Start from server list, removing explicit local deletes and applying dirty local updates
    final Map<String, Map<String, dynamic>> mergedById = {};
    final List<String> orderIds = [];
    void putItem(Map<String, dynamic> m, {bool prepend = false}) {
      final id = (m['id'] ?? '').toString();
      if (id.isEmpty || deletes.contains(id)) return;
      final isNew = !mergedById.containsKey(id);
      mergedById[id] = m;
      if (isNew) {
        if (prepend) {
          orderIds.insert(0, id);
        } else {
          orderIds.add(id);
        }
      }
    }

    // Put newly created/updated dirty items first so deploys appear at the top cleanly
    for (final m in localList) {
      final id = (m['id'] ?? '').toString();
      if (upserts.contains(id)) {
        putItem(m, prepend: true);
      }
    }
    // Keep server items that aren't deleted or overridden by dirty upserts
    for (final m in serverList) {
      final id = (m['id'] ?? '').toString();
      if (!mergedById.containsKey(id)) {
        putItem(m);
      }
    }
    // Also preserve any remaining local items when server had empty list
    if (serverList.isEmpty) {
      for (final m in localList) {
        final id = (m['id'] ?? '').toString();
        if (!mergedById.containsKey(id)) {
          putItem(m);
        }
      }
    }
    final result = [for (final id in orderIds) mergedById[id]!];
    return jsonEncode(result);
  }

  static String _mergeOrderJsonStrings(String localRaw, dynamic serverRawVal) {
    final List<Map<String, dynamic>> merged = [];
    final Set<String> seen = {};
    void addFromRaw(dynamic raw) {
      if (raw is! String || raw.isEmpty) return;
      try {
        final dec = jsonDecode(raw);
        if (dec is! List) return;
        for (final e in dec) {
          if (e is! Map) continue;
          final m = Map<String, dynamic>.from(e);
          final key = '${m['id'] ?? ''}|${m['orderId'] ?? ''}|${m['timestamp'] ?? ''}|${m['symbol'] ?? ''}|${m['status'] ?? ''}';
          if (seen.add(key)) merged.add(m);
        }
      } catch (_) {}
    }

    addFromRaw(localRaw);
    addFromRaw(serverRawVal);
    return jsonEncode(merged.take(500).toList());
  }

  static Future<void> pushStateToServer({int? updatedAtMs, bool forceReset = false}) async {
    if (_syncPushInFlight) {
      _pushQueued = true;
      if (forceReset) _queuedForceReset = true;
      return;
    }
    _syncPushInFlight = true;
    try {
      final token = (html.window.sessionStorage['auth_token'] ?? '').trim();
      if (token.isEmpty) return;

      for (int attempt = 0; attempt < 3; attempt++) {
        final int startSeq = _mutationSeq;
        final snapLiveUps = Set<String>.from(_dirtyLiveUpserts);
        final snapLiveDels = Set<String>.from(_dirtyLiveDeletes)
          ..addAll(_loadDeletedTombstones(isPaper: false).keys);
        snapLiveDels.removeAll(snapLiveUps);
        final snapPaperUps = Set<String>.from(_dirtyPaperUpserts);
        final snapPaperDels = Set<String>.from(_dirtyPaperDeletes)
          ..addAll(_loadDeletedTombstones(isPaper: true).keys);
        snapPaperDels.removeAll(snapPaperUps);
        final snapPaperPos = _dirtyPaperPositions;
        final snapLiveOrd = _dirtyLiveOrders;
        final snapPaperOrd = _dirtyPaperOrders;

        Map<String, dynamic> srvState = {};
        int srvTs = _lastKnownServerTs;
        if (!forceReset) {
          try {
            final getResp = await http
                .get(
                  Uri.parse('${ApiUrls.baseUrl}/api/v1/user/algo-state'),
                  headers: AuthHeaderHelper.getHeaders(),
                )
                .timeout(const Duration(seconds: 8));
            if (getResp.statusCode == 200) {
              final gDec = jsonDecode(getResp.body);
              if (gDec is Map && gDec['status'] == 'SUCCESS') {
                srvTs = (gDec['updatedAtMs'] as num?)?.toInt() ?? srvTs;
                if (srvTs > _lastKnownServerTs) _lastKnownServerTs = srvTs;
                if (gDec['state'] is Map) {
                  srvState = Map<String, dynamic>.from(gDec['state'] as Map);
                }
              }
            }
          } catch (_) {}
        }

        final String localLiveStr = html.window.localStorage[_storageKey] ?? '[]';
        final String localPaperStr = html.window.localStorage[_paperStrategiesKey] ?? '[]';
        final String localPaperPosStr = html.window.localStorage[_paperPositionsKey] ?? '[]';
        final String localPaperOrdStr = html.window.localStorage[_paperOrdersKey] ?? '[]';
        final String localLiveOrdStr = html.window.localStorage[_liveOrdersKey] ?? '[]';
        final int localClearedAt = int.tryParse(html.window.localStorage[_liveClearedAtKey] ?? '') ?? 0;
        final int srvClearedAt = (srvState['liveClearedAtMs'] as num?)?.toInt() ?? 0;
        final int effClearedAt = math.max(localClearedAt, srvClearedAt);
        final bool resetLiveOrdFromClear = forceReset || (localClearedAt > srvClearedAt && srvTs < localClearedAt);

        final String mergedLiveStr = forceReset
            ? localLiveStr
            : _mergeStrategyJsonStrings(localLiveStr, srvState['liveStrategies'], snapLiveUps, snapLiveDels);
        final String mergedPaperStr = forceReset
            ? localPaperStr
            : _mergeStrategyJsonStrings(localPaperStr, srvState['paperStrategies'], snapPaperUps, snapPaperDels);
        final String mergedLiveOrdStr = resetLiveOrdFromClear
            ? localLiveOrdStr
            : _mergeOrderJsonStrings(localLiveOrdStr, srvState['liveOrders']);
        final String mergedPaperOrdStr = forceReset
            ? localPaperOrdStr
            : _mergeOrderJsonStrings(localPaperOrdStr, srvState['paperOrders']);
        final String mergedPaperPosStr = (forceReset || snapPaperPos || srvState['paperPositions'] is! String)
            ? localPaperPosStr
            : (srvState['paperPositions'] as String);

        final int ts = math.max(
          DateTime.now().millisecondsSinceEpoch,
          math.max(updatedAtMs ?? 0, math.max(_lastKnownServerTs, srvTs)) + 25,
        );
        final int localArmedLiveTs = int.tryParse(html.window.localStorage[_armedLiveTsKey] ?? '') ?? 0;
        final int localArmedPaperTs = int.tryParse(html.window.localStorage[_armedPaperTsKey] ?? '') ?? 0;
        final int srvArmedLiveTs = (srvState['armedLiveUpdatedAtMs'] as num?)?.toInt() ?? srvTs;
        final int srvArmedPaperTs = (srvState['armedPaperUpdatedAtMs'] as num?)?.toInt() ?? srvTs;
        final bool useServerLiveArmed = !forceReset && srvState['armedLive'] is bool && srvArmedLiveTs > localArmedLiveTs;
        final bool useServerPaperArmed = !forceReset && srvState['armedPaper'] is bool && srvArmedPaperTs > localArmedPaperTs;
        final bool hasAnyLiveStrats = mergedLiveStr.trim() != '[]' && mergedLiveStr.trim().length > 4;
        final bool finalArmedLive = hasAnyLiveStrats
            ? (useServerLiveArmed ? (srvState['armedLive'] as bool) : (html.window.localStorage[_armedKey] == 'true'))
            : false;

        final payload = <String, dynamic>{
          'updatedAtMs': ts,
          if (forceReset) 'forceReset': true,
          if (effClearedAt > 0) 'liveClearedAtMs': effClearedAt,
          'liveStrategies': mergedLiveStr,
          'paperStrategies': mergedPaperStr,
          'paperPositions': mergedPaperPosStr,
          'paperOrders': mergedPaperOrdStr,
          'liveOrders': mergedLiveOrdStr,
          'armedLive': finalArmedLive,
          'armedPaper': useServerPaperArmed ? (srvState['armedPaper'] as bool) : (html.window.localStorage[_paperArmedKey] == 'true'),
          'armedLiveUpdatedAtMs': useServerLiveArmed ? srvArmedLiveTs : localArmedLiveTs,
          'armedPaperUpdatedAtMs': useServerPaperArmed ? srvArmedPaperTs : localArmedPaperTs,
          'paperMode': html.window.localStorage[_paperModeKey] == 'true',
          if ((html.window.localStorage['py_custom_indicators_v1'] ?? '').isNotEmpty)
            'chartCustomIndicators': html.window.localStorage['py_custom_indicators_v1'],
          if ((html.window.localStorage['py_marketplace_scripts_v1'] ?? '').isNotEmpty)
            'chartMarketplaceScripts': html.window.localStorage['py_marketplace_scripts_v1'],
        };

        final resp = await http
            .put(
              Uri.parse('${ApiUrls.baseUrl}/api/v1/user/algo-state'),
              headers: AuthHeaderHelper.getHeaders(),
              body: jsonEncode(payload),
            )
            .timeout(const Duration(seconds: 8));
        if (resp.statusCode == 200) {
          final dec = jsonDecode(resp.body);
          if (dec is Map && dec['ignoredStale'] == true) {
            final int serverTopTs = (dec['updatedAtMs'] as num?)?.toInt() ?? ts;
            _lastKnownServerTs = math.max(_lastKnownServerTs, serverTopTs);
            updatedAtMs = serverTopTs + 30;
            continue;
          }
          _lastKnownServerTs = ts;
          html.window.localStorage[_syncTsKey] = ts.toString();

          if (!forceReset && _mutationSeq == startSeq) {
            final bool mergedChanged = mergedLiveStr != localLiveStr ||
                mergedPaperStr != localPaperStr ||
                (snapLiveOrd && mergedLiveOrdStr != localLiveOrdStr) ||
                (snapPaperOrd && mergedPaperOrdStr != localPaperOrdStr) ||
                (!snapPaperPos && mergedPaperPosStr != localPaperPosStr);
            if (mergedChanged) {
              _isApplyingServerState = true;
              try {
                html.window.localStorage[_storageKey] = mergedLiveStr;
                html.window.localStorage[_paperStrategiesKey] = mergedPaperStr;
                html.window.localStorage[_liveOrdersKey] = mergedLiveOrdStr;
                html.window.localStorage[_paperOrdersKey] = mergedPaperOrdStr;
                html.window.localStorage[_paperPositionsKey] = mergedPaperPosStr;
                if (!hasAnyLiveStrats) {
                  html.window.localStorage[_armedKey] = 'false';
                }
              } finally {
                _isApplyingServerState = false;
              }
              _bumpRevision();
            }
            _dirtyLiveUpserts.removeAll(snapLiveUps);
            _dirtyLiveDeletes.removeAll(snapLiveDels);
            _dirtyPaperUpserts.removeAll(snapPaperUps);
            _dirtyPaperDeletes.removeAll(snapPaperDels);
            if (snapPaperPos) _dirtyPaperPositions = false;
            if (snapLiveOrd) _dirtyLiveOrders = false;
            if (snapPaperOrd) _dirtyPaperOrders = false;
            _hasPendingLocalSync = _dirtyLiveUpserts.isNotEmpty ||
                _dirtyLiveDeletes.isNotEmpty ||
                _dirtyPaperUpserts.isNotEmpty ||
                _dirtyPaperDeletes.isNotEmpty ||
                _dirtyPaperPositions;
          } else if (_mutationSeq != startSeq) {
            _pushQueued = true;
          } else {
            _dirtyLiveOrders = false;
            _dirtyPaperOrders = false;
            _dirtyPaperPositions = false;
            _hasPendingLocalSync = false;
          }
          break;
        }
      }
    } catch (_) {
    } finally {
      _syncPushInFlight = false;
      if (_pushQueued) {
        final bool replayForce = _queuedForceReset;
        _pushQueued = false;
        _queuedForceReset = false;
        unawaited(pushStateToServer(forceReset: replayForce));
      }
    }
  }

  static Future<void> syncFromServer({bool force = false}) async {
    if (_syncFetchInFlight || _syncPushInFlight || _hasPendingLocalSync) return;
    try {
      final token = (html.window.sessionStorage['auth_token'] ?? '').trim();
      if (token.isEmpty) return;
      final now = DateTime.now();
      if (!force && _lastServerSyncAt != null && now.difference(_lastServerSyncAt!).inMilliseconds < 2000) {
        return;
      }
      _syncFetchInFlight = true;
      _lastServerSyncAt = now;
      final resp = await http
          .get(
            Uri.parse('${ApiUrls.baseUrl}/api/v1/user/algo-state'),
            headers: AuthHeaderHelper.getHeaders(),
          )
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode != 200) return;
      final dec = jsonDecode(resp.body);
      if (dec is! Map || dec['status'] != 'SUCCESS') return;
      final int serverTs = (dec['updatedAtMs'] as num?)?.toInt() ?? 0;
      if (serverTs > _lastKnownServerTs) _lastKnownServerTs = serverTs;
      final state = dec['state'];
      final int localTs = int.tryParse(html.window.localStorage[_syncTsKey] ?? '') ?? 0;
      final int localArmedLiveTs = int.tryParse(html.window.localStorage[_armedLiveTsKey] ?? '') ?? 0;
      final int localArmedPaperTs = int.tryParse(html.window.localStorage[_armedPaperTsKey] ?? '') ?? 0;
      final bool hasLocalData = loadSavedStrategies(isPaper: true).isNotEmpty ||
          loadSavedStrategies(isPaper: false).isNotEmpty ||
          loadPaperOrders().isNotEmpty ||
          loadLiveOrders().isNotEmpty ||
          loadPaperPositions().isNotEmpty;

      if (state is Map && state.isNotEmpty) {
        final int srvArmedLiveTs = (state['armedLiveUpdatedAtMs'] as num?)?.toInt() ?? serverTs;
        final int srvArmedPaperTs = (state['armedPaperUpdatedAtMs'] as num?)?.toInt() ?? serverTs;
        if (state['armedLive'] is bool && srvArmedLiveTs >= _lastKnownServerArmedLiveTs) {
          _lastKnownServerArmedLive = state['armedLive'] as bool;
          _lastKnownServerArmedLiveTs = srvArmedLiveTs;
        }
        if (state['armedPaper'] is bool && srvArmedPaperTs >= _lastKnownServerArmedPaperTs) {
          _lastKnownServerArmedPaper = state['armedPaper'] as bool;
          _lastKnownServerArmedPaperTs = srvArmedPaperTs;
        }

        final bool applyFullState = serverTs > 0 && (serverTs > localTs || (!hasLocalData && localTs == 0));
        final bool applyArmedLive = state['armedLive'] is bool &&
            srvArmedLiveTs > 0 &&
            (srvArmedLiveTs > localArmedLiveTs || (applyFullState && localArmedLiveTs == 0));
        final bool applyArmedPaper = state['armedPaper'] is bool &&
            srvArmedPaperTs > 0 &&
            (srvArmedPaperTs > localArmedPaperTs || (applyFullState && localArmedPaperTs == 0));

        if (applyFullState || applyArmedLive || applyArmedPaper) {
          bool changedAnything = applyFullState;
          _isApplyingServerState = true;
          try {
            if (applyFullState) {
              if (state['liveStrategies'] is String) {
                final liveTombs = _loadDeletedTombstones(isPaper: false).keys.toSet();
                html.window.localStorage[_storageKey] = _mergeStrategyJsonStrings(
                  '[]',
                  state['liveStrategies'],
                  const <String>{},
                  liveTombs,
                );
              }
              if (state['paperStrategies'] is String) {
                final paperTombs = _loadDeletedTombstones(isPaper: true).keys.toSet();
                html.window.localStorage[_paperStrategiesKey] = _mergeStrategyJsonStrings(
                  '[]',
                  state['paperStrategies'],
                  const <String>{},
                  paperTombs,
                );
              }
              if (state['paperPositions'] is String) {
                html.window.localStorage[_paperPositionsKey] = state['paperPositions'] as String;
              }
              if (state['paperOrders'] is String) {
                html.window.localStorage[_paperOrdersKey] = state['paperOrders'] as String;
              }
              final int localClearedAt = int.tryParse(html.window.localStorage[_liveClearedAtKey] ?? '') ?? 0;
              final int srvClearedAt = (state['liveClearedAtMs'] as num?)?.toInt() ?? 0;
              if (state['liveOrders'] is String && (localClearedAt <= srvClearedAt || serverTs > localClearedAt)) {
                html.window.localStorage[_liveOrdersKey] = state['liveOrders'] as String;
              }
              if (state['paperMode'] is bool) {
                html.window.localStorage[_paperModeKey] = (state['paperMode'] as bool) ? 'true' : 'false';
              }
              if (state['chartCustomIndicators'] is String) {
                html.window.localStorage['py_custom_indicators_v1'] = state['chartCustomIndicators'] as String;
              }
              if (state['chartMarketplaceScripts'] is String) {
                html.window.localStorage['py_marketplace_scripts_v1'] = state['chartMarketplaceScripts'] as String;
              }
              html.window.localStorage[_syncTsKey] = serverTs.toString();
            }
            if (applyArmedLive) {
              final hasLiveStratsNow = loadSavedStrategies(isPaper: false).isNotEmpty;
              final nextVal = (hasLiveStratsNow && (state['armedLive'] as bool)) ? 'true' : 'false';
              if (html.window.localStorage[_armedKey] != nextVal) {
                changedAnything = true;
              }
              html.window.localStorage[_armedKey] = nextVal;
              html.window.localStorage[_armedLiveTsKey] = srvArmedLiveTs.toString();
            }
            if (applyArmedPaper) {
              final nextVal = (state['armedPaper'] as bool) ? 'true' : 'false';
              if (html.window.localStorage[_paperArmedKey] != nextVal) {
                changedAnything = true;
              }
              html.window.localStorage[_paperArmedKey] = nextVal;
              html.window.localStorage[_armedPaperTsKey] = srvArmedPaperTs.toString();
            }
          } finally {
            _isApplyingServerState = false;
          }
          if (changedAnything) {
            if ((html.window.localStorage[_armedKey] == 'true') ||
                (html.window.localStorage[_paperArmedKey] == 'true')) {
              ensurePnlMonitorRunning();
            }
            _bumpRevision();
          }
          return;
        }
      }
      if (hasLocalData && (serverTs == 0 || localTs == 0 || localTs > serverTs)) {
        await pushStateToServer(updatedAtMs: localTs > 0 ? localTs : math.max(DateTime.now().millisecondsSinceEpoch, serverTs + 5));
      }
    } catch (_) {
    } finally {
      _syncFetchInFlight = false;
    }
  }

  static DateTime? _lastPeriodicServerSyncAt;

  static void ensurePnlMonitorRunning() {
    CopyTradingEngine.onEmergencyKillSwitchHook = () {
      pauseAllRunningStrategies(reason: 'KILL_SWITCH');
    };
    CopyTradingEngine.onSymbolSquaredOffHook = (String symbol, String reason) {
      markSymbolClosedManuallyToday(symbol, reason: reason);
    };
    if (!_quoteListenerAttached) {
      _quoteListenerAttached = true;
      LiveMarketDataService().addListener(_onLiveMarketTickEvaluateTargets);
    }
    if (_pnlMonitorTimer != null && _pnlMonitorTimer!.isActive) return;
    _pnlMonitorTimer = Timer.periodic(const Duration(milliseconds: 350), (_) {
      checkOpenStrategyTargetsAndManualCloses();
      final now = DateTime.now();
      if (_lastPeriodicServerSyncAt == null || now.difference(_lastPeriodicServerSyncAt!).inMilliseconds >= 2500) {
        _lastPeriodicServerSyncAt = now;
        syncFromServer();
      }
    });
  }

  static void _onLiveMarketTickEvaluateTargets() {
    checkOpenStrategyTargetsAndManualCloses();
  }

  static List<SavedAlgoStrategyRecord> loadSavedStrategies({bool isPaper = false}) {
    try {
      final key = isPaper ? _paperStrategiesKey : _storageKey;
      String? raw = html.window.localStorage[key];
      if (raw == null && !isPaper) {
        final legacy = html.window.localStorage[_legacyStorageKey];
        if (legacy != null && legacy.isNotEmpty) {
          html.window.localStorage[_storageKey] = legacy;
          raw = legacy;
        } else {
          return [];
        }
      }
      if (raw == null || raw.isEmpty) return [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      final seenKeys = <String>{};
      final list = decoded
          .whereType<Map>()
          .map((m) => SavedAlgoStrategyRecord.fromJson(Map<String, dynamic>.from(m)))
          .where((s) {
            if (s.id.isEmpty || s.name.isEmpty) return false;
            final nameKey = s.name.trim().toLowerCase();
            if (seenKeys.contains(s.id) || seenKeys.contains(nameKey)) return false;
            seenKeys.add(s.id);
            seenKeys.add(nameKey);
            return true;
          })
          .toList();
      return normalizeStrategiesForToday(list, persist: true, isPaper: isPaper);
    } catch (_) {
      return [];
    }
  }

  /// Extracts the first investment capital figure from strings like '₹35,000–₹50,000 MIS' -> 35000.0.
  static double parseInvestmentCapital(String capitalReq) {
    final m = RegExp(r'[0-9][0-9,]*(?:\.[0-9]+)?').firstMatch(capitalReq);
    if (m == null) return 25000.0;
    final parsed = double.tryParse((m.group(0) ?? '').replaceAll(',', ''));
    return (parsed != null && parsed > 0) ? parsed : 25000.0;
  }

  /// Returns true when the strategy/symbol is MCX Gold Mini (GOLDM) or MCX Silver Mini (SILVERM).
  static bool isGoldOrSilverMini(String symbolOrName) {
    final up = symbolOrName.toUpperCase();
    return up.contains('GOLDM') ||
        up.contains('GOLD MINI') ||
        up.contains('CMD-AU01') ||
        up.contains('PRO-HP-GOLD') ||
        up.contains('SILVERM') ||
        up.contains('SILVER MINI') ||
        up.contains('CMD-AG01');
  }

  /// Computes scaled investment capital and strategy Target (₹1,500–₹2,500) / Stop Loss (₹750–₹1,500).
  /// For GOLDM & SILVERM: standard 1x Capital = ₹1,20,000 MIS, Target = +₹2,400 (2.0%), SL = -₹1,500 (1.25%).
  static ({double capital, double targetInr, double slInr}) capitalTargets(
    String capitalReq, {
    int multiplier = 1,
    double targetPct = 2.0,
    double stopLossPct = 1.0,
    String instrument = '',
    String strategyId = '',
    String strategyName = '',
  }) {
    final int safeMult = multiplier.clamp(1, 25);
    final bool isBullionMini = isGoldOrSilverMini('$instrument $strategyId $strategyName');
    double baseCap = parseInvestmentCapital(capitalReq);
    if (isBullionMini && baseCap < 100000.0) {
      baseCap = 120000.0;
    }
    // Sanity-clamp 1x margin capital to [15k, 2L] so notional values (ltp * lotSize) NEVER inflate Target/SL to ₹1,00,000+!
    baseCap = baseCap.clamp(15000.0, 200000.0);
    final double cap = baseCap * safeMult;
    final double tgtPct = targetPct > 0 ? targetPct.clamp(0.5, 10.0) : 2.0;
    final double slPct = stopLossPct > 0 ? stopLossPct.clamp(0.5, 5.0) : (isBullionMini ? 1.25 : 1.0);

    if (isBullionMini) {
      final double rawTgt = cap * (tgtPct / 100.0);
      final double rawSl = cap * (slPct / 100.0);
      final double minTgt = 2400.0 * safeMult;
      final double minSl = 1500.0 * safeMult;
      return (
        capital: cap,
        targetInr: double.parse(math.max(rawTgt, minTgt).toStringAsFixed(2)),
        slInr: double.parse(math.max(rawSl, minSl).toStringAsFixed(2)),
      );
    }

    final double tierTarget1x;
    final double tierSl1x;
    if (baseCap <= 28000.0) {
      tierTarget1x = 1500.0;
      tierSl1x = 750.0;
    } else if (baseCap <= 45000.0) {
      tierTarget1x = 1800.0;
      tierSl1x = 900.0;
    } else if (baseCap <= 95000.0) {
      tierTarget1x = 2000.0;
      tierSl1x = 1000.0;
    } else {
      tierTarget1x = 2500.0;
      tierSl1x = 1000.0;
    }
    final double rawTgt = cap * (tgtPct / 100.0);
    final double rawSl = cap * (slPct / 100.0);
    return (
      capital: cap,
      targetInr: double.parse(math.max(rawTgt, tierTarget1x * safeMult).toStringAsFixed(2)),
      slInr: double.parse(math.max(rawSl, tierSl1x * safeMult).toStringAsFixed(2)),
    );
  }

  /// Updates a deployed strategy's client interest multiplier (1x, 2x, 3x, 5x...) and scales qty + ₹ caps.
  static void updateStrategyMultiplier(String strategyId, int newMultiplier, {bool isPaper = false}) {
    final int safeMult = newMultiplier.clamp(1, 25);
    final list = loadSavedStrategies(isPaper: isPaper);
    bool updated = false;
    for (int i = 0; i < list.length; i++) {
      final s = list[i];
      if (s.id == strategyId) {
        final int oldMult = s.lotMultiplier > 0 ? s.lotMultiplier : 1;
        final int baseQty = math.max(1, (s.qty / oldMult).round());
        final int scaledQty = baseQty * safeMult;
        final bool isMini = isGoldOrSilverMini('${s.instrument} ${s.id} ${s.name}');
        final double tgtPct = s.targetPct > 0 ? s.targetPct : 2.0;
        final double slPct = s.stopLossPct > 0 ? s.stopLossPct : (isMini ? 1.25 : 1.0);
        final caps = capitalTargets(
          s.capitalRequired,
          multiplier: safeMult,
          targetPct: tgtPct,
          stopLossPct: slPct,
          instrument: s.instrument,
          strategyId: s.id,
          strategyName: s.name,
        );
        list[i] = s.copyWith(
          qty: scaledQty,
          lotMultiplier: safeMult,
          dailyTargetInr: caps.targetInr,
          dailyMaxLossInr: caps.slInr,
        );
        updated = true;
        break;
      }
    }
    if (updated) {
      _markDirtyUpserts([strategyId], isPaper: isPaper, immediate: true);
      _writeStrategiesRaw(list, isPaper: isPaper, immediate: true);
      _bumpRevision();
    }
  }

  static List<SavedAlgoStrategyRecord> normalizeStrategiesForToday(
    List<SavedAlgoStrategyRecord> list, {
    bool persist = false,
    bool isPaper = false,
  }) {
    final today = todayIstDate();
    bool changed = false;
    final out = <SavedAlgoStrategyRecord>[];
    for (final rawS in list) {
      var s = rawS;
      final int mult = s.lotMultiplier > 0 ? s.lotMultiplier : 1;
      final bool isMini = isGoldOrSilverMini('${s.instrument} ${s.id} ${s.name}');
      // Enforce 10 mini lot base for CRUDEOILM if still on legacy 20 qty, and 10 (1 lot of 100g @ ₹10/pt) for GOLDM if still on legacy 1 qty
      if (s.instrument.toUpperCase().contains('CRUDEOILM') && s.qty == 20 && mult == 1) {
        s = s.copyWith(qty: 10);
        changed = true;
      } else if (s.instrument.toUpperCase().contains('GOLDM') && s.qty <= mult) {
        s = s.copyWith(qty: 10 * mult);
        changed = true;
      }
      final cleanedRule = sanitizeIndicatorRuleText(s.indicatorRule);
      if (cleanedRule != s.indicatorRule) {
        s = s.copyWith(indicatorRule: cleanedRule);
        changed = true;
      }
      final double effTgtPct = s.targetPct > 0 ? s.targetPct : 2.0;
      final double effSlPct = (isMini && (s.stopLossPct <= 0 || s.stopLossPct == 1.0))
          ? 1.25
          : (s.stopLossPct > 0 ? s.stopLossPct : 1.0);
      final caps = capitalTargets(
        s.capitalRequired,
        multiplier: mult,
        targetPct: effTgtPct,
        stopLossPct: effSlPct,
        instrument: s.instrument,
        strategyId: s.id,
        strategyName: s.name,
      );
      if (s.targetPct <= 0 ||
          s.stopLossPct <= 0 ||
          s.dailyTargetInr < (caps.targetInr - 0.5) ||
          s.dailyMaxLossInr < (caps.slInr - 0.5) ||
          s.dailyTargetInr > (caps.targetInr * 1.5 + 1.0) ||
          s.dailyMaxLossInr > (caps.slInr * 1.5 + 1.0) ||
          (isMini && (s.stopLossPct < 1.25 || (s.dailyTargetInr - caps.targetInr).abs() >= 1.0 || (s.dailyMaxLossInr - caps.slInr).abs() >= 1.0))) {
        s = s.copyWith(
          targetPct: effTgtPct,
          stopLossPct: effSlPct,
          dailyTargetInr: caps.targetInr,
          dailyMaxLossInr: caps.slInr,
        );
        if (isMini && parseInvestmentCapital(s.capitalRequired) < 100000.0) {
          s = SavedAlgoStrategyRecord(
            id: s.id,
            name: s.name,
            instrument: s.instrument,
            timeframe: s.timeframe,
            strategyType: s.strategyType,
            indicatorRule: s.indicatorRule,
            programCode: s.programCode,
            qty: s.qty,
            lotMultiplier: s.lotMultiplier,
            exchange: s.exchange,
            stopLossPct: s.stopLossPct,
            targetPct: s.targetPct,
            dailyTargetInr: s.dailyTargetInr,
            dailyMaxLossInr: s.dailyMaxLossInr,
            status: s.status,
            lastTradeDate: s.lastTradeDate,
            dailyCycleState: s.dailyCycleState,
            dailyExitReason: s.dailyExitReason,
            activeSymbol: s.activeSymbol,
            entrySide: s.entrySide,
            entryAtIso: s.entryAtIso,
            realizedTodayPnl: s.realizedTodayPnl,
            winRate: s.winRate,
            capitalRequired: '₹1,20,000 MIS',
            createdAt: s.createdAt,
          );
        }
        changed = true;
      }
      if (s.lastTradeDate.isNotEmpty && s.lastTradeDate != today) {
        // New trading day! Repeat ONLY if human left status == 'RUNNING'; if 'PAUSED', stay PAUSED & IDLE.
        out.add(s.copyWith(
          lastTradeDate: '',
          dailyCycleState: 'IDLE',
          dailyExitReason: s.status == 'PAUSED' ? 'PAUSED' : '',
          activeSymbol: '',
          entrySide: '',
          entryAtIso: '',
          realizedTodayPnl: 0.0,
        ));
        changed = true;
      } else if (!isPaper &&
          s.dailyCycleState == 'DONE_TODAY' &&
          s.lastTradeDate == today &&
          s.realizedTodayPnl.abs() < 0.01 &&
          (s.dailyExitReason.toUpperCase().contains('MANUAL_CLOSE') || s.dailyExitReason.toUpperCase().contains('BROKER +₹0'))) {
        // Auto-heal stale ₹0 MANUAL_CLOSE stuck from older builds back to IDLE so no ghost +₹0.00 card stays on screen
        out.add(s.copyWith(
          lastTradeDate: '',
          dailyCycleState: 'IDLE',
          dailyExitReason: s.status == 'PAUSED' ? 'PAUSED' : '',
          activeSymbol: '',
          entrySide: '',
          entryAtIso: '',
          realizedTodayPnl: 0.0,
        ));
        changed = true;
      } else {
        out.add(s);
      }
    }
    if (changed && persist) {
      _writeStrategiesRaw(out, isPaper: isPaper);
    }
    return out;
  }

  static String sanitizeIndicatorRuleText(String rawRule) {
    // Collapse any accidentally repeated trailing Target/SL segments cleanly
    final dupPat = RegExp(r'(?:\s*[•·]\s*2\.0%\s*Target\s*\(\+₹\d+\)\s*[•·]\s*1\.0%\s*SL\s*\(-₹\d+\))+', caseSensitive: false);
    final m = dupPat.firstMatch(rawRule);
    if (m != null) {
      final before = rawRule.substring(0, m.start).trim();
      final after = rawRule.substring(m.end).trim();
      final clean = '$before${after.isNotEmpty ? " $after" : ""}'.trim();
      return clean.isNotEmpty ? clean : rawRule;
    }
    return rawRule;
  }

  static void _writeStrategiesRaw(List<SavedAlgoStrategyRecord> list, {bool isPaper = false, bool immediate = false}) {
    try {
      html.window.localStorage[isPaper ? _paperStrategiesKey : _storageKey] =
          jsonEncode(list.map((e) => e.toJson()).toList());
      _scheduleServerPush(immediate: immediate);
    } catch (_) {}
  }

  /// Persists background UI schema migrations quietly without bumping revision (prevents listener recursion).
  static void persistMigratedStrategies(List<SavedAlgoStrategyRecord> updates, {bool isPaper = false}) {
    if (updates.isEmpty) return;
    final byId = {for (final u in updates) u.id: u};
    final existing = loadSavedStrategies(isPaper: isPaper);
    bool changed = false;
    final List<String> updatedIds = [];
    for (int i = 0; i < existing.length; i++) {
      final repl = byId[existing[i].id];
      if (repl != null && jsonEncode(repl.toJson()) != jsonEncode(existing[i].toJson())) {
        existing[i] = repl;
        updatedIds.add(repl.id);
        changed = true;
      }
    }
    if (changed) {
      _markDirtyUpserts(updatedIds, isPaper: isPaper, immediate: false);
      _writeStrategiesRaw(existing, isPaper: isPaper, immediate: false);
    }
  }

  static void saveStrategy(SavedAlgoStrategyRecord record, {bool isPaper = false}) {
    final existing = loadSavedStrategies(isPaper: isPaper)
      ..removeWhere((s) => s.id == record.id || s.name.toLowerCase() == record.name.toLowerCase());
    existing.insert(0, record);
    _markDirtyUpserts([record.id], isPaper: isPaper, immediate: true);
    _writeStrategiesRaw(existing, isPaper: isPaper, immediate: true);
    ensurePnlMonitorRunning();
    _bumpRevision();
  }

  static bool isDeployedInReal(String name, String instrument) {
    final normName = name.trim().toLowerCase();
    final canonInst = canonicalSymbol(instrument);
    return loadSavedStrategies(isPaper: false).any((s) {
      if (s.name.trim().toLowerCase() == normName) return true;
      return normName.isNotEmpty && s.name.trim().toLowerCase() == normName && canonicalSymbol(s.instrument) == canonInst;
    });
  }

  static SavedAlgoStrategyRecord deployPaperStrategyToReal(SavedAlgoStrategyRecord paperRecord) {
    final existingReal = loadSavedStrategies(isPaper: false);
    final normName = paperRecord.name.trim().toLowerCase();
    final dup = existingReal.where((s) => s.name.trim().toLowerCase() == normName).firstOrNull;
    if (dup != null) {
      return dup;
    }
    final realId = 'REAL-${DateTime.now().millisecondsSinceEpoch % 100000}';
    final realRecord = SavedAlgoStrategyRecord(
      id: realId,
      name: paperRecord.name,
      instrument: paperRecord.instrument,
      timeframe: paperRecord.timeframe,
      strategyType: paperRecord.strategyType,
      indicatorRule: paperRecord.indicatorRule,
      programCode: paperRecord.programCode,
      qty: paperRecord.qty,
      lotMultiplier: paperRecord.lotMultiplier,
      exchange: paperRecord.exchange,
      stopLossPct: paperRecord.stopLossPct,
      targetPct: paperRecord.targetPct,
      dailyTargetInr: paperRecord.dailyTargetInr,
      dailyMaxLossInr: paperRecord.dailyMaxLossInr,
      status: 'RUNNING',
      lastTradeDate: '',
      dailyCycleState: 'IDLE',
      dailyExitReason: '',
      activeSymbol: '',
      entrySide: '',
      entryAtIso: '',
      realizedTodayPnl: 0.0,
      winRate: paperRecord.winRate,
      capitalRequired: paperRecord.capitalRequired,
      createdAt: todayIstDate(),
    );
    saveStrategy(realRecord, isPaper: false);
    return realRecord;
  }

  static void updateStrategyStatus(String id, String status, {bool isPaper = false}) {
    final normStatus = status.toUpperCase() == 'RUNNING' ? 'RUNNING' : 'PAUSED';
    final existing = loadSavedStrategies(isPaper: isPaper);
    bool changed = false;
    for (int i = 0; i < existing.length; i++) {
      if (existing[i].id == id) {
        existing[i] = existing[i].copyWith(
          status: normStatus,
          dailyExitReason: normStatus == 'PAUSED' ? 'PAUSED BY USER' : (existing[i].dailyCycleState == 'IDLE' ? '' : existing[i].dailyExitReason),
        );
        changed = true;
      }
    }
    if (changed) {
      _markDirtyUpserts([id], isPaper: isPaper, immediate: true);
      _writeStrategiesRaw(existing, isPaper: isPaper, immediate: true);
      _bumpRevision();
    }
  }

  static void updatePercentLimits(String id, double targetPct, double stopLossPct, {bool isPaper = false}) {
    final existing = loadSavedStrategies(isPaper: isPaper);
    bool changed = false;
    for (int i = 0; i < existing.length; i++) {
      if (existing[i].id == id) {
        existing[i] = existing[i].copyWith(
          targetPct: targetPct.clamp(0.1, 25.0),
          stopLossPct: stopLossPct.clamp(0.1, 25.0),
        );
        changed = true;
      }
    }
    if (changed) {
      _markDirtyUpserts([id], isPaper: isPaper, immediate: true);
      _writeStrategiesRaw(existing, isPaper: isPaper, immediate: true);
      _bumpRevision();
    }
  }

  static bool tryAcquireInFlight(String id) => _inFlightStrategyIds.add(id);
  static void releaseInFlight(String id) => _inFlightStrategyIds.remove(id);

  static void markStrategyInTrade(String id, {required String symbol, required String side, bool isPaper = false}) {
    final today = todayIstDate();
    final existing = loadSavedStrategies(isPaper: isPaper);
    bool changed = false;
    for (int i = 0; i < existing.length; i++) {
      if (existing[i].id == id) {
        existing[i] = existing[i].copyWith(
          lastTradeDate: today,
          dailyCycleState: 'IN_TRADE',
          dailyExitReason: '',
          activeSymbol: canonicalSymbol(symbol),
          entrySide: side.toUpperCase(),
          entryAtIso: DateTime.now().toIso8601String(),
          realizedTodayPnl: 0.0,
        );
        changed = true;
      }
    }
    if (changed) {
      _markDirtyUpserts([id], isPaper: isPaper, immediate: true);
      _writeStrategiesRaw(existing, isPaper: isPaper, immediate: true);
      ensurePnlMonitorRunning();
      _bumpRevision();
    }
  }

  static void markStrategyDoneToday(
    String id, {
    required String reason,
    double? pnl,
    bool alsoPause = false,
    bool isPaper = false,
  }) {
    final today = todayIstDate();
    final existing = loadSavedStrategies(isPaper: isPaper);
    bool changed = false;
    for (int i = 0; i < existing.length; i++) {
      if (existing[i].id == id) {
        double effPnl = pnl ?? existing[i].realizedTodayPnl;
        final reasonUp = reason.toUpperCase();
        final bool isSlReason = reasonUp.contains('STOP LOSS') || reasonUp.contains('SL HIT');
        final bool isTgtReason = !isSlReason && (reasonUp.contains('TARGET') || reasonUp.contains('PROFIT-LOCK'));
        if (isSlReason && effPnl >= 0) {
          final parsed = _parseInrFromReason(reason);
          final slCap = existing[i].dailyMaxLossInr > 0 ? existing[i].dailyMaxLossInr : 750.0;
          effPnl = (parsed != null && parsed < 0) ? parsed : -slCap;
        } else if (isTgtReason && effPnl <= 0) {
          final parsed = _parseInrFromReason(reason);
          final tgtCap = existing[i].dailyTargetInr > 0 ? existing[i].dailyTargetInr : 1500.0;
          effPnl = (parsed != null && parsed > 0) ? parsed : tgtCap;
        }
        existing[i] = existing[i].copyWith(
          status: alsoPause ? 'PAUSED' : existing[i].status,
          lastTradeDate: today,
          dailyCycleState: 'DONE_TODAY',
          dailyExitReason: reason,
          activeSymbol: '',
          realizedTodayPnl: effPnl,
        );
        changed = true;
      }
    }
    if (changed) {
      _markDirtyUpserts([id], isPaper: isPaper, immediate: true);
      _writeStrategiesRaw(existing, isPaper: isPaper, immediate: true);
      _bumpRevision();
    }
  }

  static void markSymbolClosedManuallyToday(String symbol, {String reason = 'MANUAL_SQUARE_OFF', double? pnl, bool isPaper = false}) {
    final canon = canonicalSymbol(symbol);
    if (canon.isEmpty) return;
    final today = todayIstDate();
    final existing = loadSavedStrategies(isPaper: isPaper);
    final List<String> changedIds = [];
    for (int i = 0; i < existing.length; i++) {
      final s = existing[i];
      final sCanon = canonicalSymbol(s.activeSymbol.isNotEmpty ? s.activeSymbol : s.instrument);
      if (sCanon == canon && s.dailyCycleState == 'IN_TRADE') {
        existing[i] = s.copyWith(
          lastTradeDate: today,
          dailyCycleState: 'DONE_TODAY',
          dailyExitReason: reason,
          activeSymbol: '',
          realizedTodayPnl: pnl ?? s.realizedTodayPnl,
        );
        changedIds.add(s.id);
      }
    }
    if (changedIds.isNotEmpty) {
      _markDirtyUpserts(changedIds, isPaper: isPaper, immediate: true);
      _writeStrategiesRaw(existing, isPaper: isPaper, immediate: true);
      _bumpRevision();
    }
  }

  static void pauseAllRunningStrategies({String reason = 'KILL_SWITCH', bool isPaper = false}) {
    try {
      html.window.localStorage[isPaper ? _paperArmedKey : _armedKey] = 'false';
    } catch (_) {}
    final today = todayIstDate();
    final existing = loadSavedStrategies(isPaper: isPaper);
    final List<String> changedIds = [];
    for (int i = 0; i < existing.length; i++) {
      final s = existing[i];
      if (s.status == 'RUNNING' || s.dailyCycleState == 'IN_TRADE') {
        existing[i] = s.copyWith(
          status: 'PAUSED',
          lastTradeDate: s.dailyCycleState == 'IN_TRADE' ? today : s.lastTradeDate,
          dailyCycleState: s.dailyCycleState == 'IN_TRADE' ? 'DONE_TODAY' : s.dailyCycleState,
          dailyExitReason: reason,
          activeSymbol: '',
        );
        changedIds.add(s.id);
      }
    }
    if (changedIds.isNotEmpty) {
      _markDirtyUpserts(changedIds, isPaper: isPaper, immediate: true);
      _writeStrategiesRaw(existing, isPaper: isPaper, immediate: true);
    }
    if (isPaper) {
      _writePaperPositions([]);
    }
    _bumpRevision();
  }

  static void removeStrategy(String id, {bool isPaper = false}) {
    final existing = loadSavedStrategies(isPaper: isPaper)..removeWhere((s) => s.id == id);
    _markDirtyDelete(id, isPaper: isPaper);
    _writeStrategiesRaw(existing, isPaper: isPaper, immediate: true);
    if (isPaper) {
      final papers = loadPaperPositions()..removeWhere((p) => p['strategyId'] == id);
      _dirtyPaperPositions = true;
      _writePaperPositions(papers);
    }
    _inFlightStrategyIds.remove(id);
    _bumpRevision();
  }

  /// Background P&L monitor for all open trades (sub-second tick-driven + 600ms poll):
  /// 1) Exits automatically the millisecond P&L >= dailyTargetInr or <= -dailyMaxLossInr
  /// 2) Handles BOTH saved strategy positions AND standalone Desk Paper positions cleanly
  /// 3) Syncs live broker legs & settled broker P&L in the background so Website matches Broker to the rupee
  static final Map<String, int> _emptyLegMissCounts = {};
  static final Set<String> _blockedWatchCanons = <String>{};

  static bool isMultiLegStrategy(SavedAlgoStrategyRecord s) {
    final up = '${s.name} ${s.strategyType}'.toUpperCase();
    return s.id.endsWith('-HDG') ||
        up.contains('HEDGE') ||
        up.contains('STRADDLE') ||
        up.contains('STRANGLE') ||
        up.contains('SPREAD') ||
        up.contains('CONDOR') ||
        up.contains('IRON');
  }

  static String? _extractOptionStrikeCp(String canon) {
    return RegExp(r'(\d+(?:\.\d+)?(CE|PE))$').firstMatch(canon)?.group(1);
  }

  static String _extractBaseUnderlying(String canon) {
    return canon.replaceFirst(RegExp(r'\d.*$'), '');
  }

  static bool matchesStrategyBrokerLeg(String legCanon, String targetCanon, {bool isMultiOrHedge = false}) {
    if (legCanon.isEmpty || targetCanon.isEmpty) return false;
    if (legCanon == targetCanon) return true;
    // Exact strike+CE/PE match across Angel One expiry formatting (e.g. NIFTY25200CE <-> NIFTY05JAN2725200CE)
    final targetStrikeCp = _extractOptionStrikeCp(targetCanon);
    if (targetStrikeCp != null) {
      final legStrikeCp = _extractOptionStrikeCp(legCanon);
      if (legStrikeCp == targetStrikeCp) {
        return _extractBaseUnderlying(legCanon) == _extractBaseUnderlying(targetCanon);
      }
      if (!isMultiOrHedge) return false;
    }
    return isMultiOrHedge &&
        legCanon.startsWith(targetCanon) &&
        legCanon.length > targetCanon.length &&
        RegExp(r'^\d').hasMatch(legCanon.substring(targetCanon.length));
  }

  static bool _matchesCanonSymbol(String legCanon, String targetCanon, {bool isMultiOrHedge = false}) =>
      matchesStrategyBrokerLeg(legCanon, targetCanon, isMultiOrHedge: isMultiOrHedge);

  /// Extracts actual broker-settled P&L and fill price from [allLegs] (including closed netQty == 0 rows).
  static ({double totalPnl, double closedOnlyPnl, double fillPrice, bool foundClosed, bool foundAny}) extractBrokerPnlForSymbol(
    List<Map<String, dynamic>> allLegs,
    String targetCanon, {
    required bool isExitBuySide,
    bool isMultiOrHedge = false,
  }) {
    double totalPnl = 0.0;
    double closedOnlyPnl = 0.0;
    double fillPrice = 0.0;
    bool foundClosed = false;
    bool foundAny = false;
    for (final leg in allLegs) {
      final legCanon = canonicalSymbol((leg['symbol'] ?? '').toString());
      if (!_matchesCanonSymbol(legCanon, targetCanon, isMultiOrHedge: isMultiOrHedge)) continue;
      foundAny = true;
      final bool isClosed = leg['isClosed'] == true || ((leg['netQty'] as num?)?.toInt() ?? 0) == 0;
      final double symPnl = (leg['totalSymbolPnl'] as num?)?.toDouble() ?? (leg['pnl'] as num?)?.toDouble() ?? 0.0;
      final double realised = (leg['realised'] as num?)?.toDouble() ?? (isClosed ? symPnl : 0.0);
      totalPnl += symPnl;
      if (isClosed) {
        foundClosed = true;
        closedOnlyPnl += symPnl;
        final double exitPx = isExitBuySide
            ? ((leg['buyAvg'] as num?)?.toDouble() ?? 0.0)
            : ((leg['sellAvg'] as num?)?.toDouble() ?? 0.0);
        final double ltp = (leg['ltp'] as num?)?.toDouble() ?? 0.0;
        if (exitPx > 0) {
          fillPrice = exitPx;
        } else if (fillPrice <= 0 && ltp > 0) {
          fillPrice = ltp;
        }
      } else if (realised != 0.0) {
        closedOnlyPnl += realised;
      }
    }
    return (
      totalPnl: totalPnl,
      closedOnlyPnl: closedOnlyPnl,
      fillPrice: fillPrice,
      foundClosed: foundClosed,
      foundAny: foundAny,
    );
  }

  /// Reconciles today's recorded LIVE EXITED order P&L & DONE_TODAY strategies with the broker's
  /// actual closed/realised position P&L so Website Today Live P&L matches Angel One to the exact rupee.
  static bool reconcileTodayLivePnlWithBroker(
    List<Map<String, dynamic>> allBrokerLegs, {
    bool cleanSuccess = false,
  }) {
    if (allBrokerLegs.isEmpty && !cleanSuccess) return false;
    final today = todayIstDate();
    // Aggregate broker closed/realised P&L per canonical symbol ONLY for symbols traded today
    final Map<String, ({double realised, bool hasClosed, double fillPrice})> brokerByCanon = {};
    for (final leg in allBrokerLegs) {
      final int buyQty = (leg['buyQty'] as num?)?.toInt() ?? 0;
      final int sellQty = (leg['sellQty'] as num?)?.toInt() ?? 0;
      final int netQty = (leg['netQty'] as num?)?.toInt() ?? 0;
      final bool isClosed = leg['isClosed'] == true || netQty == 0;
      if (buyQty == 0 && sellQty == 0 && netQty == 0) continue;
      final canon = canonicalSymbol((leg['symbol'] ?? '').toString());
      if (canon.isEmpty) continue;
      final double rowClosedPnl = isClosed
          ? ((leg['totalSymbolPnl'] as num?)?.toDouble() ?? (leg['pnl'] as num?)?.toDouble() ?? 0.0)
          : ((leg['realised'] as num?)?.toDouble() ?? 0.0);
      final double sellAvg = (leg['sellAvg'] as num?)?.toDouble() ?? 0.0;
      final double buyAvg = (leg['buyAvg'] as num?)?.toDouble() ?? 0.0;
      final double ltp = (leg['ltp'] as num?)?.toDouble() ?? 0.0;
      final double bestPx = sellAvg > 0 ? sellAvg : (buyAvg > 0 ? buyAvg : ltp);
      final prev = brokerByCanon[canon];
      brokerByCanon[canon] = (
        realised: (prev?.realised ?? 0.0) + rowClosedPnl,
        hasClosed: (prev?.hasClosed ?? false) || (isClosed && buyQty > 0 && sellQty > 0),
        fillPrice: (prev?.fillPrice ?? 0.0) > 0 ? prev!.fillPrice : bestPx,
      );
    }

    final orders = _loadOrderList(_liveOrdersKey);
    final strats = loadSavedStrategies(isPaper: false);
    bool ordersChanged = false;
    bool stratsChanged = false;
    final List<String> updatedStratIds = [];
    final List<Map<String, dynamic>> pendingSyncOrders = [];

    // When broker API responded cleanly (200 OK), prune ANY phantom/duplicate today EXIT orders
    // whose symbol was NOT actually closed on Angel One today — fixes bogus +₹23,411 / 15W/9L inflation!
    if (cleanSuccess) {
      final Set<String> closedCanons = {
        for (final e in brokerByCanon.entries)
          if (e.value.hasClosed || e.value.realised != 0.0) e.key,
      };
      final Set<String> seenClosedExitCanon = <String>{};
      final List<Map<String, dynamic>> filteredOrders = [];
      for (final o in orders) {
        final d = _extractOrderIstDate(o);
        final st = (o['status'] ?? '').toString().toUpperCase();
        if (d == today && st.contains('EXIT')) {
          final oCanon = canonicalSymbol((o['symbol'] ?? '').toString());
          final matchingClosed = closedCanons
              .where((c) => _matchesCanonSymbol(c, oCanon, isMultiOrHedge: false))
              .firstOrNull;
          if (matchingClosed == null || !seenClosedExitCanon.add(matchingClosed)) {
            ordersChanged = true;
            continue; // Prune phantom/duplicate today EXIT order
          }
          if (oCanon != matchingClosed) {
            o['symbol'] = matchingClosed;
            ordersChanged = true;
          }
        }
        filteredOrders.add(o);
      }
      if (filteredOrders.length != orders.length) {
        orders
          ..clear()
          ..addAll(filteredOrders);
      }
    }
    if (brokerByCanon.isEmpty) {
      if (ordersChanged) {
        _writeOrderList(_liveOrdersKey, orders);
        _bumpOrderRevision();
        _bumpRevision();
      }
      return ordersChanged;
    }

    for (final entry in brokerByCanon.entries) {
      final canon = entry.key;
      final info = entry.value;
      if (!info.hasClosed && info.realised == 0.0) continue;

      // Find all today LIVE EXITED orders matching this exact canonical symbol
      final List<int> exitIndices = [];
      double recordedSum = 0.0;
      for (int i = 0; i < orders.length; i++) {
        final o = orders[i];
        if (_extractOrderIstDate(o) != today) continue;
        final st = (o['status'] ?? '').toString().toUpperCase();
        if (!st.contains('EXIT')) continue;
        final oCanon = canonicalSymbol((o['symbol'] ?? '').toString());
        if (_matchesCanonSymbol(canon, oCanon, isMultiOrHedge: false)) {
          exitIndices.add(i);
          recordedSum += (o['pnl'] as num?)?.toDouble() ?? 0.0;
        }
      }

      if (exitIndices.isNotEmpty) {
        final double delta = info.realised - recordedSum;
        if (delta.abs() >= 0.50) {
          final latestIdx = exitIndices.first; // newest inserted at index 0
          final double oldOrderPnl = (orders[latestIdx]['pnl'] as num?)?.toDouble() ?? 0.0;
          final double correctedOrderPnl = double.parse((oldOrderPnl + delta).toStringAsFixed(2));
          orders[latestIdx]['pnl'] = correctedOrderPnl;
          orders[latestIdx]['remarks'] =
              'Broker Synced Exit (${correctedOrderPnl >= 0 ? "+" : "-"}₹${correctedOrderPnl.abs().toStringAsFixed(2)})';
          ordersChanged = true;

          final sid = (orders[latestIdx]['strategyId'] ?? '').toString();
          for (int si = 0; si < strats.length; si++) {
            final s = strats[si];
            final sCanon = canonicalSymbol(s.activeSymbol.isNotEmpty ? s.activeSymbol : s.instrument);
            if (s.id == sid || (s.dailyCycleState == 'DONE_TODAY' && s.lastTradeDate == today && sCanon == canon)) {
              strats[si] = s.copyWith(realizedTodayPnl: correctedOrderPnl);
              updatedStratIds.add(s.id);
              stratsChanged = true;
              break;
            }
          }
        }
      } else if (info.hasClosed) {
        // Check if a strategy for this symbol marked DONE_TODAY (e.g. MANUAL_CLOSE) has no exit order yet or wrong P&L
        bool matchedStrat = false;
        for (int si = 0; si < strats.length; si++) {
          final s = strats[si];
          final sCanon = canonicalSymbol(s.activeSymbol.isNotEmpty ? s.activeSymbol : s.instrument);
          final bool sMulti = isMultiLegStrategy(s);
          final bool symLinked = sCanon == canon ||
              _matchesCanonSymbol(canon, sCanon, isMultiOrHedge: sMulti) ||
              orders.any((o) =>
                  o['strategyId'] == s.id &&
                  _extractOrderIstDate(o) == today &&
                  _matchesCanonSymbol(canon, canonicalSymbol((o['symbol'] ?? '').toString()), isMultiOrHedge: false));
          if (s.dailyCycleState == 'DONE_TODAY' && s.lastTradeDate == today && symLinked) {
            matchedStrat = true;
            if ((s.realizedTodayPnl - info.realised).abs() >= 0.50 ||
                !orders.any((o) => o['strategyId'] == s.id && _extractOrderIstDate(o) == today && (o['status'] ?? '').toString().toUpperCase().contains('EXIT'))) {
              strats[si] = s.copyWith(
                realizedTodayPnl: double.parse(info.realised.toStringAsFixed(2)),
                dailyExitReason: (s.dailyExitReason.contains('TARGET') || s.dailyExitReason.contains('STOP LOSS'))
                    ? s.dailyExitReason
                    : 'Broker Exited (${info.realised >= 0 ? "+" : "-"}₹${info.realised.abs().toStringAsFixed(2)})',
              );
              updatedStratIds.add(s.id);
              stratsChanged = true;
              pendingSyncOrders.add({
                'strategyId': s.id,
                'strategyName': s.name,
                'symbol': canon,
                'side': s.entrySide.toUpperCase() == 'SELL' ? 'BUY' : 'SELL',
                'qty': s.qty,
                'price': info.fillPrice,
                'remarks': 'Broker Settled P&L (${info.realised >= 0 ? "+" : "-"}₹${info.realised.abs().toStringAsFixed(2)})',
                'pnl': double.parse(info.realised.toStringAsFixed(2)),
              });
            }
            break;
          }
        }
        // Only create BROKER-SYNC order rows when user actually has deployed live strategies
        // (prevents manual Angel One holdings/trades from injecting phantom P&L when 0 strategies are deployed)
        if (!matchedStrat &&
            strats.isNotEmpty &&
            info.realised != 0.0 &&
            !orders.any((o) =>
                _extractOrderIstDate(o) == today &&
                (o['status'] ?? '').toString().toUpperCase().contains('EXIT') &&
                _matchesCanonSymbol(canon, canonicalSymbol((o['symbol'] ?? '').toString()), isMultiOrHedge: false))) {
          pendingSyncOrders.add({
            'strategyId': 'BROKER-SYNC-$canon',
            'strategyName': '$canon (Broker Trade)',
            'symbol': canon,
            'side': 'EXIT',
            'qty': 1,
            'price': info.fillPrice,
            'remarks': 'Broker Settled P&L (${info.realised >= 0 ? "+" : "-"}₹${info.realised.abs().toStringAsFixed(2)})',
            'pnl': double.parse(info.realised.toStringAsFixed(2)),
          });
        }
      }
    }

    if (ordersChanged) {
      _writeOrderList(_liveOrdersKey, orders);
      _bumpOrderRevision();
    }
    for (final po in pendingSyncOrders) {
      recordLiveOrder(
        strategyId: po['strategyId'] as String,
        strategyName: po['strategyName'] as String,
        symbol: po['symbol'] as String,
        side: po['side'] as String,
        qty: po['qty'] as int,
        price: po['price'] as double,
        status: 'LIVE EXITED',
        broker: 'BROKER SYNC',
        remarks: po['remarks'] as String,
        pnl: po['pnl'] as double,
      );
      ordersChanged = true;
    }
    if (stratsChanged) {
      _markDirtyUpserts(updatedStratIds, isPaper: false, immediate: true);
      _writeStrategiesRaw(strats, isPaper: false, immediate: true);
      _bumpRevision();
    }
    return ordersChanged || stratsChanged;
  }

  static Future<void> _refreshLiveLegsInBackground(CopyTradingEngine engine) async {
    if (_liveLegsSyncBusy) return;
    _liveLegsSyncBusy = true;
    try {
      final fetched = await engine.fetchAllPositionLegs(includeClosed: true);
      final openOnly = fetched.where((leg) => ((leg['netQty'] as num?)?.toInt() ?? 0) != 0).toList();
      if (!(engine.lastAnyAccountFailed && fetched.isEmpty && _cachedLiveLegs.isNotEmpty)) {
        _cachedLiveLegs = openOnly;
      }
      if (!engine.lastAnyAccountFailed) {
        reconcileTodayLivePnlWithBroker(fetched, cleanSuccess: true);
      }
      _lastLiveLegsSyncAt = DateTime.now();
    } catch (_) {
    } finally {
      _liveLegsSyncBusy = false;
    }
  }

  static bool isAnomalousQuote(String canonSym, double curLtp, double refPrice, {double prevLtp = 0.0}) {
    if (curLtp <= 0 || refPrice <= 0) return false;
    final up = canonSym.toUpperCase();
    final isMcx = up.startsWith('CRUDEOIL') ||
        up.startsWith('GOLD') ||
        up.startsWith('SILVER') ||
        up.startsWith('NATURALGAS') ||
        up.startsWith('NATGAS') ||
        up.startsWith('COPPER') ||
        up.startsWith('ZINC') ||
        up.startsWith('ALUMINIUM') ||
        up.startsWith('LEAD') ||
        up.startsWith('NICKEL');
    if (isMcx && refPrice > 500 && curLtp < 250 && (curLtp / refPrice) < 0.15) {
      return true;
    }
    // Block sudden cross-feed scale switches (e.g. Yahoo spot vs MCX Mini future jumping > 6% in one poll tick)
    if (prevLtp > 0 && ((curLtp - prevLtp).abs() / prevLtp) > 0.06) {
      return true;
    }
    if (refPrice > 0 && ((curLtp - refPrice).abs() / refPrice) > 0.08) {
      return true;
    }
    return false;
  }

  /// Shared authoritative per-position Target / Stop-Loss limits used by BOTH the Live Trade Watch UI
  /// and the background Auto-Exit monitor so displayed caps and actual exit triggers match to the rupee.
  static ({double capital, double targetInr, double slInr, double targetPct, double slPct}) watchPositionLimits(
    String symbol, {
    int netQty = 0,
    double avgPrice = 0.0,
    String exchange = 'NSE',
    SavedAlgoStrategyRecord? ownerStrategy,
  }) {
    if (ownerStrategy != null) {
      final double tgtPct = (ownerStrategy.targetPct > 0 && ownerStrategy.targetPct <= 25.0) ? ownerStrategy.targetPct : 2.0;
      final double slPct = (ownerStrategy.stopLossPct > 0 && ownerStrategy.stopLossPct <= 25.0) ? ownerStrategy.stopLossPct : 1.0;
      final caps = capitalTargets(
        ownerStrategy.capitalRequired,
        multiplier: math.max(1, ownerStrategy.lotMultiplier),
        targetPct: tgtPct,
        stopLossPct: slPct,
        instrument: ownerStrategy.instrument,
        strategyId: ownerStrategy.id,
        strategyName: ownerStrategy.name,
      );
      final double tgtInr = ownerStrategy.dailyTargetInr > 0 ? ownerStrategy.dailyTargetInr : caps.targetInr;
      final double slInr = ownerStrategy.dailyMaxLossInr > 0 ? ownerStrategy.dailyMaxLossInr : caps.slInr;
      return (capital: caps.capital, targetInr: tgtInr, slInr: slInr, targetPct: tgtPct, slPct: slPct);
    }
    final up = symbol.toUpperCase().replaceAll(' ', '');
    final bool isMini = isGoldOrSilverMini(symbol);
    final bool isOpt = RegExp(r'(?:^|\s|\d)(CE|PE)$').hasMatch(up);
    final double notional = avgPrice > 0 && netQty != 0 ? (avgPrice * netQty.abs()) : 0.0;
    double estCap;
    if (isMini) {
      estCap = 120000.0;
    } else if (isOpt) {
      estCap = netQty < 0 ? math.max(notional, 90000.0) : math.max(notional, 25000.0);
    } else {
      // Intraday Equity / Futures 5x MIS margin estimate
      final double margin = notional > 0 ? (notional / 5.0) : 25000.0;
      estCap = math.max(margin, 25000.0);
    }
    final double tgtPct = 2.0;
    final double slPct = isMini ? 1.25 : 1.0;
    final caps = capitalTargets(
      '₹${estCap.round()} MIS',
      multiplier: 1,
      targetPct: tgtPct,
      stopLossPct: slPct,
      instrument: symbol,
    );
    return (capital: caps.capital, targetInr: caps.targetInr, slInr: caps.slInr, targetPct: tgtPct, slPct: slPct);
  }

  static Future<void> checkOpenStrategyTargetsAndManualCloses() async {
    if (_pnlMonitorBusy) return;
    final today = todayIstDate();
    final liveStrategies = loadSavedStrategies(isPaper: false);
    final paperStrategies = loadSavedStrategies(isPaper: true);
    final hasLiveToCheck = liveStrategies.any((s) =>
        (s.dailyCycleState == 'IN_TRADE' && s.lastTradeDate == today) ||
        (s.status == 'RUNNING' && s.dailyCycleState == 'IDLE'));
    final engineCheck = CopyTradingEngine()..syncWithStorage();
    final paperList = loadPaperPositions();
    if (!hasLiveToCheck && paperList.isEmpty && _cachedLiveLegs.isEmpty && !engineCheck.hasConnectedAccount) return;

    _pnlMonitorBusy = true;
    try {
      final quoteSvc = LiveMarketDataService();
      final watchSyms = <String>{};
      for (final s in liveStrategies) {
        if ((s.dailyCycleState == 'IN_TRADE' && s.lastTradeDate == today) ||
            (s.status == 'RUNNING' && s.dailyCycleState == 'IDLE')) {
          watchSyms.add(canonicalSymbol(s.activeSymbol.isNotEmpty ? s.activeSymbol : s.instrument));
        }
      }
      for (final p in paperList) {
        watchSyms.add(canonicalSymbol((p['symbol'] ?? '').toString()));
      }
      if (watchSyms.isNotEmpty) {
        quoteSvc.setExtraWatchSymbols(watchSyms);
      }

      final Map<String, SavedAlgoStrategyRecord> paperStratById = {
        for (final s in paperStrategies) s.id: s
      };
      bool anyUpdated = false;
      bool paperChanged = false;

      // 1) Evaluate ALL open Paper Sandbox positions immediately on every quote tick (strategy + DESK)
      final remainingPaper = <Map<String, dynamic>>[];
      final List<({String id, String label, double pnl})> exitedPaperStrategies = [];
      for (final p in paperList) {
        final sid = (p['strategyId'] ?? '').toString();
        final s = paperStratById[sid];
        final targetCanon = canonicalSymbol((p['symbol'] ?? s?.activeSymbol ?? s?.instrument ?? '').toString());
        final q = quoteSvc.getQuote(targetCanon);
        final entryPx = (p['entryPrice'] as num?)?.toDouble() ?? 0.0;
        final prevLtp = (p['ltp'] as num?)?.toDouble() ?? entryPx;
        double curLtp = (q != null && q.ltp > 0) ? q.ltp : prevLtp;
        if (isAnomalousQuote(targetCanon, curLtp, entryPx, prevLtp: prevLtp)) {
          curLtp = prevLtp;
        }
        final qty = (p['qty'] as num?)?.toInt() ?? 1;
        final isBuy = (p['side'] ?? 'BUY').toString().toUpperCase() == 'BUY';
        final prevPnl = (p['pnl'] as num?)?.toDouble() ?? 0.0;
        final paperPnl = (curLtp > 0 && entryPx > 0)
            ? ((isBuy ? (curLtp - entryPx) : (entryPx - curLtp)) * qty)
            : prevPnl;

        final double paperNotional = entryPx * qty;
        final double paperPnlPct = paperNotional > 0 ? (paperPnl / paperNotional) * 100.0 : 0.0;
        final double tgtPct = (s != null && s.targetPct > 0 && s.targetPct <= 25.0) ? s.targetPct : 2.0;
        final double slPct = (s != null && s.stopLossPct > 0 && s.stopLossPct <= 25.0) ? s.stopLossPct : 1.0;
        final caps = capitalTargets(
          s?.capitalRequired ?? '₹25,000 MIS',
          multiplier: math.max(1, s?.lotMultiplier ?? 1),
          targetPct: tgtPct,
          stopLossPct: slPct,
          instrument: s?.instrument ?? targetCanon,
          strategyId: s?.id ?? sid,
          strategyName: s?.name ?? '',
        );
        final double effCap = caps.capital > 0 ? caps.capital : paperNotional;
        final double tgtInr = (s != null && s.dailyTargetInr > 0) ? s.dailyTargetInr : caps.targetInr;
        final double slInr = (s != null && s.dailyMaxLossInr > 0) ? s.dailyMaxLossInr : caps.slInr;
        // Trigger strictly ONLY when authoritative ₹ Target or ₹ SL is actually hit (never exit winners early at 80%)
        final bool targetHit = tgtInr > 0 ? paperPnl >= tgtInr : (tgtPct > 0 && paperPnlPct >= tgtPct);
        final bool slHit = !targetHit && (slInr > 0 ? paperPnl <= -slInr : (slPct > 0 && paperPnlPct <= -slPct));
        if (targetHit || slHit) {
          final double bookedPnl = targetHit ? (tgtInr > 0 ? tgtInr : paperPnl) : (slInr > 0 ? -slInr : paperPnl);
          final double fillLtp = (qty > 0 && entryPx > 0)
              ? (isBuy ? (entryPx + (bookedPnl / qty)) : (entryPx - (bookedPnl / qty)))
              : curLtp;
          final label = targetHit
              ? 'Today Target Reached (+${tgtPct.toStringAsFixed(2)}% / +₹${bookedPnl.toStringAsFixed(0)}) • Auto-Exited (Next day will work)'
              : 'Today Stop Loss Reached (-${slPct.toStringAsFixed(2)}% / -₹${bookedPnl.abs().toStringAsFixed(0)}) • Auto-Exited (Next day will work)';
          final exitSide = isBuy ? 'SELL' : 'BUY';
          recordPaperOrder(
            strategyId: sid,
            strategyName: s?.name ?? (p['strategyName'] ?? sid).toString(),
            symbol: (p['symbol'] ?? s?.instrument ?? targetCanon).toString(),
            side: exitSide,
            qty: qty,
            price: fillLtp,
            status: 'PAPER EXITED',
            remarks: '$label @ ₹${fillLtp.toStringAsFixed(2)}',
            pnl: bookedPnl,
          );
          if (s != null) {
            exitedPaperStrategies.add((id: s.id, label: label, pnl: bookedPnl));
          }
          lastAutoExitAlert.value = targetHit
              ? '🎯 ${s?.name ?? targetCanon}: Today Target Reached (+₹${bookedPnl.toStringAsFixed(0)}) & Auto-Exited! Tomorrow it will work automatically.'
              : '🛑 ${s?.name ?? targetCanon}: Today Stop Loss Reached (-₹${bookedPnl.abs().toStringAsFixed(0)}) & Auto-Exited! Tomorrow it will work automatically.';
          paperChanged = true;
          anyUpdated = true;
          continue;
        }

        if ((curLtp - prevLtp).abs() >= 0.01 || (paperPnl - prevPnl).abs() >= 0.05) {
          p['ltp'] = curLtp;
          p['pnl'] = paperPnl;
          paperChanged = true;
          if (s != null) {
            final curList = loadSavedStrategies(isPaper: true);
            for (int i = 0; i < curList.length; i++) {
              if (curList[i].id == s.id) curList[i] = curList[i].copyWith(realizedTodayPnl: paperPnl);
            }
            _writeStrategiesRaw(curList, isPaper: true);
            anyUpdated = true;
          }
        }
        remainingPaper.add(p);
      }
      if (paperChanged) {
        _writePaperPositions(remainingPaper);
      }
      for (final ex in exitedPaperStrategies) {
        markStrategyDoneToday(ex.id, reason: ex.label, pnl: ex.pnl, isPaper: true);
      }

      // 2) Evaluate ALL open Live Broker positions strictly for Live Auto-Trading + Individual Watch Target/SL
      final liveCandidates = liveStrategies.where((s) {
        if (s.dailyCycleState == 'IN_TRADE' && s.lastTradeDate == today) return true;
        return s.status == 'RUNNING' && s.dailyCycleState == 'IDLE';
      }).toList();
      final engine = CopyTradingEngine()..syncWithStorage();
      if (liveCandidates.isEmpty && _cachedLiveLegs.isEmpty && !engine.hasConnectedAccount) {
        if (exitedPaperStrategies.isNotEmpty) {
          _bumpRevision();
        } else if (anyUpdated) {
          _bumpMtmRevisionThrottled();
        }
        return;
      }

      final now = DateTime.now();
      final bool hasInTradeLive = liveCandidates.any((s) => s.dailyCycleState == 'IN_TRADE') || _cachedLiveLegs.isNotEmpty;
      final int syncIntervalMs = hasInTradeLive ? 600 : 2000;
      if (_lastLiveLegsSyncAt == null) {
        await _refreshLiveLegsInBackground(engine);
      } else if (now.difference(_lastLiveLegsSyncAt!).inMilliseconds >= syncIntervalMs) {
        _refreshLiveLegsInBackground(engine); // Fast 600ms poll when open so SL/Target never overshoots!
      }
      final openLegs = _cachedLiveLegs
          .where((leg) => (leg['productType'] ?? '').toString().toUpperCase() != 'DELIVERY')
          .toList();
      final todayLiveOrders = loadLiveOrders().where((o) => _extractOrderIstDate(o) == today).toList();
      final Set<String> coveredWatchCanons = <String>{};

      for (final s in liveCandidates) {
        final bool isMultiOrHedge = isMultiLegStrategy(s);
        final entryOrder = todayLiveOrders.where((o) {
          final st = (o['status'] ?? '').toString().toUpperCase();
          return (o['strategyId'] ?? '').toString() == s.id &&
              !st.contains('EXIT') &&
              !st.contains('REJECT') &&
              (st.contains('FILL') || st.contains('OPEN'));
        }).firstOrNull;
        // CRITICAL: Never hijack external/manual Angel One positions into an IDLE strategy unless THIS strategy actually placed a FILLED entry order today!
        if (s.dailyCycleState == 'IDLE' && entryOrder == null) {
          continue;
        }
        String rawTargetSym = s.activeSymbol.isNotEmpty ? s.activeSymbol : s.instrument;
        if (entryOrder != null) {
          final ordSym = (entryOrder['symbol'] ?? '').toString().trim();
          if (ordSym.isNotEmpty) {
            rawTargetSym = ordSym;
          }
        }
        final targetCanon = canonicalSymbol(rawTargetSym);
        final matchingLegs = openLegs.where((leg) {
          final legCanon = canonicalSymbol((leg['symbol'] ?? '').toString());
          if (((leg['netQty'] as num?)?.toInt() ?? 0) == 0) return false;
          return matchesStrategyBrokerLeg(legCanon, targetCanon, isMultiOrHedge: isMultiOrHedge);
        }).toList();

        if (matchingLegs.isEmpty) {
          if (s.dailyCycleState != 'IN_TRADE') continue;
          if (engine.lastAnyAccountFailed) continue;
          DateTime? enteredAt;
          try {
            if (s.entryAtIso.isNotEmpty) enteredAt = DateTime.parse(s.entryAtIso);
          } catch (_) {}
          if (enteredAt != null && now.difference(enteredAt).inSeconds < 18) {
            if (now.difference(_lastLiveLegsSyncAt ?? DateTime(2000)).inMilliseconds >= 1500) {
              _refreshLiveLegsInBackground(engine);
            }
            continue;
          }
          // Only mark manually closed after 3 consecutive clean 200 OK broker polls confirm 0 open legs
          if (_lastLiveLegsSyncAt != null &&
              (enteredAt == null || _lastLiveLegsSyncAt!.isAfter(enteredAt.add(const Duration(seconds: 12))))) {
            final int misses = (_emptyLegMissCounts[s.id] ?? 0) + 1;
            _emptyLegMissCounts[s.id] = misses;
            if (misses >= 3) {
              _emptyLegMissCounts.remove(s.id);
        for (final leg in matchingLegs) {
          final lc = canonicalSymbol((leg['symbol'] ?? '').toString());
          if (lc.isNotEmpty) coveredWatchCanons.add(lc);
        }
              // Fetch closed broker positions so manual/broker exits record the exact broker rupee P&L
              double manualPnl = s.realizedTodayPnl;
              double manualExitPx = 0.0;
              bool matchedClosedBroker = false;
              try {
                final freshAll = await engine.fetchAllPositionLegs(includeClosed: true);
                final bool exitBuySide = s.entrySide.toUpperCase() == 'SELL';
                final settled = extractBrokerPnlForSymbol(
                  freshAll,
                  targetCanon,
                  isExitBuySide: exitBuySide,
                  isMultiOrHedge: isMultiOrHedge,
                );
                if (settled.foundClosed || settled.foundAny) {
                  matchedClosedBroker = true;
                  final double priorExited = todayLiveOrders
                      .where((o) =>
                          (o['status'] ?? '').toString().toUpperCase().contains('EXIT') &&
                          matchesStrategyBrokerLeg(canonicalSymbol((o['symbol'] ?? '').toString()), targetCanon, isMultiOrHedge: isMultiOrHedge))
                      .fold<double>(0.0, (a, o) => a + ((o['pnl'] as num?)?.toDouble() ?? 0.0));
                  manualPnl = double.parse((settled.closedOnlyPnl - priorExited).toStringAsFixed(2));
                  manualExitPx = settled.fillPrice;
                }
              } catch (_) {}
              if (entryOrder == null && !matchedClosedBroker) {
                // Legacy/orphan IN_TRADE state with no matching Angel One order or closed leg -> safely reset to IDLE instead of showing fake ₹0 MANUAL_CLOSE!
                final curList = loadSavedStrategies(isPaper: false);
                for (int i = 0; i < curList.length; i++) {
                  if (curList[i].id == s.id) {
                    curList[i] = curList[i].copyWith(dailyCycleState: 'IDLE', activeSymbol: '', realizedTodayPnl: 0.0);
                  }
                }
                _markDirtyUpserts([s.id], isPaper: false, immediate: true);
                _writeStrategiesRaw(curList, isPaper: false, immediate: true);
                anyUpdated = true;
                continue;
              }
              final mReason = 'MANUAL_CLOSE (Broker ${manualPnl >= 0 ? "+" : "-"}₹${manualPnl.abs().toStringAsFixed(2)})';
              markStrategyDoneToday(s.id, reason: mReason, pnl: manualPnl, isPaper: false);
              recordLiveOrder(
                strategyId: s.id,
                strategyName: s.name,
                symbol: targetCanon,
                side: s.entrySide.toUpperCase() == 'SELL' ? 'BUY' : 'SELL',
                qty: s.qty,
                price: manualExitPx,
                status: 'LIVE EXITED',
                broker: 'BROKER EXIT',
                remarks: mReason,
                pnl: manualPnl,
              );
              anyUpdated = true;
            }
          }
          continue;
        }
        _emptyLegMissCounts.remove(s.id);
        for (final leg in matchingLegs) {
          final lc = canonicalSymbol((leg['symbol'] ?? '').toString());
          if (lc.isNotEmpty) coveredWatchCanons.add(lc);
        }

        // Promote matching strategy to IN_TRADE using its exact placed broker symbol (never bare index name)
        if (s.dailyCycleState == 'IDLE') {
          final firstNet = (matchingLegs.first['netQty'] as num?)?.toInt() ?? 0;
          final exactLegSym = (matchingLegs.first['symbol'] ?? rawTargetSym).toString();
          if (firstNet != 0) {
            markStrategyInTrade(s.id, symbol: exactLegSym, side: firstNet > 0 ? 'BUY' : 'SELL', isPaper: false);
            anyUpdated = true;
          }
        }

        double livePnl = 0.0;
        double liveNotional = 0.0;
        final q = quoteSvc.getQuote(targetCanon);
        for (final leg in matchingLegs) {
          final netQty = (leg['netQty'] as num).toInt();
          final avgPrice = (leg['avgPrice'] as num).toDouble();
          final brokerLtp = (leg['ltp'] as num).toDouble();
          final bool hasBrokerPnl = leg['hasBrokerPnl'] == true;
          final double brokerPnl = (leg['pnl'] as num?)?.toDouble() ?? 0.0;
          if (avgPrice > 0) {
            liveNotional += avgPrice * netQty.abs();
          }
          // Prefer authoritative broker M2M, plus sub-second live tick delta between broker polls so SL/Target fires immediately
          if (hasBrokerPnl || brokerPnl != 0.0) {
            double projPnl = brokerPnl;
            if (!isMultiOrHedge &&
                q != null &&
                q.ltp > 0 &&
                brokerLtp > 0 &&
                avgPrice > 0 &&
                (brokerLtp - avgPrice).abs() >= 1.0 &&
                (q.ltp - brokerLtp).abs() > 0.05 &&
                !isAnomalousQuote(targetCanon, q.ltp, brokerLtp, prevLtp: brokerLtp) &&
                ((q.ltp - brokerLtp).abs() / brokerLtp) <= 0.015) {
              final double inferredScale = brokerPnl / (brokerLtp - avgPrice);
              if ((inferredScale * netQty) > 0 && inferredScale.abs() <= math.max(5000.0, netQty.abs() * 25.0)) {
                projPnl = brokerPnl + ((q.ltp - brokerLtp) * inferredScale);
              }
            }
            livePnl += projPnl;
          } else {
            double useLtp = brokerLtp > 0
                ? brokerLtp
                : ((q != null && q.ltp > 0) ? q.ltp : avgPrice);
            if (isAnomalousQuote(targetCanon, useLtp, avgPrice, prevLtp: brokerLtp)) {
              useLtp = brokerLtp > 0 ? brokerLtp : avgPrice;
            }
            if (useLtp > 0 && avgPrice > 0) {
              livePnl += (useLtp - avgPrice) * netQty;
            } else {
              livePnl += brokerPnl;
            }
          }
        }
        final double livePnlPct = liveNotional > 0 ? (livePnl / liveNotional) * 100.0 : 0.0;

        if ((livePnl - s.realizedTodayPnl).abs() >= 0.05) {
          final curList = loadSavedStrategies(isPaper: false);
          for (int i = 0; i < curList.length; i++) {
            if (curList[i].id == s.id) {
              curList[i] = curList[i].copyWith(realizedTodayPnl: livePnl);
            }
          }
          _writeStrategiesRaw(curList, isPaper: false);
          anyUpdated = true;
        }

        final double tgtPct = (s.targetPct > 0 && s.targetPct <= 25.0) ? s.targetPct : 2.0;
        final double slPct = (s.stopLossPct > 0 && s.stopLossPct <= 25.0) ? s.stopLossPct : 1.0;
        final caps = capitalTargets(
          s.capitalRequired,
          multiplier: math.max(1, s.lotMultiplier),
          targetPct: tgtPct,
          stopLossPct: slPct,
          instrument: s.instrument,
          strategyId: s.id,
          strategyName: s.name,
        );
        final double tgtInr = s.dailyTargetInr > 0 ? s.dailyTargetInr : caps.targetInr;
        final double slInr = s.dailyMaxLossInr > 0 ? s.dailyMaxLossInr : caps.slInr;
        // Strictly exit ONLY when Target OR Stop Loss is actually hit (never cut winning positions early)
        final bool targetHit = tgtInr > 0 ? livePnl >= tgtInr : (tgtPct > 0 && livePnlPct >= tgtPct);
        final bool slHit = !targetHit && (slInr > 0 ? livePnl <= -slInr : (slPct > 0 && livePnlPct <= -slPct));
        final DateTime? recentExit = _recentAutoExitAt[targetCanon];
        final bool onCooldown = recentExit != null && now.difference(recentExit).inSeconds < 25;
        if ((targetHit || slHit) && !onCooldown && !_inFlightExitStrategyIds.contains(s.id)) {
          _inFlightExitStrategyIds.add(s.id);
          _recentAutoExitAt[targetCanon] = DateTime.now();
          try {
            final exitRes = await engine.squareOffPositionLegs(matchingLegs);
            if (exitRes.$2.isEmpty) {
              _cachedLiveLegs.removeWhere((leg) {
                final lc = canonicalSymbol((leg['symbol'] ?? '').toString());
                return matchesStrategyBrokerLeg(lc, targetCanon, isMultiOrHedge: isMultiOrHedge);
              });
              final int netQtySum = matchingLegs.fold<int>(0, (acc, l) => acc + ((l['netQty'] as num?)?.toInt() ?? 0).abs());
              final int firstQty = matchingLegs.isNotEmpty ? ((matchingLegs.first['netQty'] as num?)?.toInt() ?? 1) : 1;
              final bool exitBuySide = firstQty < 0;
              double settledPnl = livePnl;
              double lastPx = matchingLegs.isNotEmpty && ((matchingLegs.first['ltp'] as num?)?.toDouble() ?? 0.0) > 0
                  ? ((matchingLegs.first['ltp'] as num).toDouble())
                  : ((q != null && q.ltp > 0) ? q.ltp : 0.0);
              // Wait briefly for broker RMS fill & pull the EXACT settled rupee P&L from Angel One / Broker
              try {
                await Future.delayed(const Duration(milliseconds: 900));
                final postExitAll = await engine.fetchAllPositionLegs(includeClosed: true);
                final settled = extractBrokerPnlForSymbol(
                  postExitAll,
                  targetCanon,
                  isExitBuySide: exitBuySide,
                  isMultiOrHedge: isMultiOrHedge,
                );
                if (settled.foundClosed || settled.foundAny) {
                  final double priorExited = todayLiveOrders
                      .where((o) =>
                          (o['status'] ?? '').toString().toUpperCase().contains('EXIT') &&
                          matchesStrategyBrokerLeg(canonicalSymbol((o['symbol'] ?? '').toString()), targetCanon, isMultiOrHedge: isMultiOrHedge))
                      .fold<double>(0.0, (a, o) => a + ((o['pnl'] as num?)?.toDouble() ?? 0.0));
                  final double netSettled = settled.closedOnlyPnl - priorExited;
                  if (netSettled != 0.0 || settled.closedOnlyPnl != 0.0) {
                    settledPnl = double.parse(netSettled.toStringAsFixed(2));
                  }
                  if (settled.fillPrice > 0) lastPx = settled.fillPrice;
                }
              } catch (_) {}
              final double settledPct = liveNotional > 0 ? (settledPnl / liveNotional) * 100.0 : livePnlPct;
              final label = targetHit
                  ? 'Today Target Reached (+${settledPct.toStringAsFixed(2)}% / +₹${settledPnl.toStringAsFixed(0)}) • Auto-Exited (Next day will work)'
                  : 'Today Stop Loss Reached (-${settledPct.abs().toStringAsFixed(2)}% / -₹${settledPnl.abs().toStringAsFixed(0)}) • Auto-Exited (Next day will work)';
              markStrategyDoneToday(s.id, reason: label, pnl: settledPnl, isPaper: false);
              recordLiveOrder(
                strategyId: s.id,
                strategyName: s.name,
                symbol: targetCanon,
                side: exitBuySide ? 'BUY' : 'SELL',
                qty: netQtySum > 0 ? netQtySum : s.qty,
                price: lastPx,
                status: 'LIVE EXITED',
                broker: '${exitRes.$1} Broker(s)',
                remarks: '$label @ ₹${lastPx.toStringAsFixed(2)}',
                pnl: settledPnl,
              );
              lastAutoExitAlert.value = targetHit
                  ? '🎯 ${s.name}: Today Target Reached (+₹${settledPnl.toStringAsFixed(0)}) & Auto-Exited! Tomorrow it will work automatically.'
                  : '🛑 ${s.name}: Today Stop Loss Reached (-₹${settledPnl.abs().toStringAsFixed(0)}) & Auto-Exited! Tomorrow it will work automatically.';
              anyUpdated = true;
            } else {
              // At least one broker leg failed to square off -> refresh open legs immediately and retry next cycle!
              _lastLiveLegsSyncAt = DateTime.now().subtract(const Duration(seconds: 5));
              lastAutoExitAlert.value = '⚠️ Auto-Exit Retry Needed for ${s.name}: ${exitRes.$2.join(" | ")}';
            }
          } finally {
            _inFlightExitStrategyIds.remove(s.id);
          }
        }
      }

      // 3) Evaluate remaining open Angel One / Watch positions INDIVIDUALLY ONLY when user has
      //    at least 1 deployed strategy OR Auto Execution explicitly armed (never auto-place orders when 0 strategies & OFF!)
      if (liveStrategies.isNotEmpty || isAutoExecuteArmed(isPaper: false)) {
        final Map<String, List<Map<String, dynamic>>> uncoveredByCanon = {};
        for (final leg in openLegs) {
          final int nq = (leg['netQty'] as num?)?.toInt() ?? 0;
          if (nq == 0) continue;
          final String prod = (leg['productType'] ?? '').toString().toUpperCase();
          if (prod == 'DELIVERY') continue; // Never auto-square off CNC/Demat Delivery holdings
          final lc = canonicalSymbol((leg['symbol'] ?? '').toString());
          if (lc.isEmpty || coveredWatchCanons.contains(lc) || _blockedWatchCanons.contains(lc)) continue;
          uncoveredByCanon.putIfAbsent(lc, () => []).add(leg);
        }
        for (final entry in uncoveredByCanon.entries) {
          final watchCanon = entry.key;
          final legs = entry.value;
          final watchKey = 'WATCH-$watchCanon';
          final DateTime? recentWatchExit = _recentAutoExitAt[watchCanon];
          if (_inFlightExitStrategyIds.contains(watchKey) ||
              (recentWatchExit != null && now.difference(recentWatchExit).inSeconds < 25)) {
            continue;
          }

          double watchPnl = 0.0;
          double watchNotional = 0.0;
          int sumNetQty = 0;
          double weightedCost = 0.0;
          int absQtySum = 0;
          final qWatch = quoteSvc.getQuote(watchCanon);
          for (final leg in legs) {
            final netQty = (leg['netQty'] as num).toInt();
            final avgPrice = (leg['avgPrice'] as num).toDouble();
            final brokerLtp = (leg['ltp'] as num).toDouble();
            final bool hasBrokerPnl = leg['hasBrokerPnl'] == true;
            final double brokerPnl = (leg['pnl'] as num?)?.toDouble() ?? 0.0;
            sumNetQty += netQty;
            absQtySum += netQty.abs();
            if (avgPrice > 0) {
              watchNotional += avgPrice * netQty.abs();
              weightedCost += avgPrice * netQty.abs();
            }
            if (hasBrokerPnl || brokerPnl != 0.0) {
              double projPnl = brokerPnl;
              if (qWatch != null &&
                  qWatch.ltp > 0 &&
                  brokerLtp > 0 &&
                  avgPrice > 0 &&
                  (brokerLtp - avgPrice).abs() >= 1.0 &&
                  (qWatch.ltp - brokerLtp).abs() > 0.05 &&
                  !isAnomalousQuote(watchCanon, qWatch.ltp, brokerLtp, prevLtp: brokerLtp) &&
                  ((qWatch.ltp - brokerLtp).abs() / brokerLtp) <= 0.015) {
                final double inferredScale = brokerPnl / (brokerLtp - avgPrice);
                if ((inferredScale * netQty) > 0 && inferredScale.abs() <= math.max(5000.0, netQty.abs() * 25.0)) {
                  projPnl = brokerPnl + ((qWatch.ltp - brokerLtp) * inferredScale);
                }
              }
              watchPnl += projPnl;
            } else {
              double useLtp = brokerLtp > 0
                  ? brokerLtp
                  : ((qWatch != null && qWatch.ltp > 0) ? qWatch.ltp : avgPrice);
              if (isAnomalousQuote(watchCanon, useLtp, avgPrice, prevLtp: brokerLtp)) {
                useLtp = brokerLtp > 0 ? brokerLtp : avgPrice;
              }
              if (useLtp > 0 && avgPrice > 0) {
                watchPnl += (useLtp - avgPrice) * netQty;
              } else {
                watchPnl += brokerPnl;
              }
            }
          }
          final double avgPx = absQtySum > 0 ? (weightedCost / absQtySum) : 0.0;
          final String displaySym = (legs.first['symbol'] ?? watchCanon).toString();
          final String exch = (legs.first['exchange'] ?? 'NSE').toString();
          final limits = watchPositionLimits(displaySym, netQty: sumNetQty, avgPrice: avgPx, exchange: exch);
          final bool watchTgtHit = watchPnl >= limits.targetInr;
          final bool watchSlHit = !watchTgtHit && watchPnl <= -limits.slInr;
          if (watchTgtHit || watchSlHit) {
            _inFlightExitStrategyIds.add(watchKey);
            _recentAutoExitAt[watchCanon] = DateTime.now();
            try {
              final exitRes = await engine.squareOffPositionLegs(legs);
              if (exitRes.$2.isEmpty) {
                _cachedLiveLegs.removeWhere((leg) => canonicalSymbol((leg['symbol'] ?? '').toString()) == watchCanon);
                final bool exitBuySide = sumNetQty < 0;
                double settledPnl = watchPnl;
                double lastPx = ((legs.first['ltp'] as num?)?.toDouble() ?? 0.0) > 0
                    ? ((legs.first['ltp'] as num).toDouble())
                    : ((qWatch != null && qWatch.ltp > 0) ? qWatch.ltp : avgPx);
                try {
                  await Future.delayed(const Duration(milliseconds: 900));
                  final postExitAll = await engine.fetchAllPositionLegs(includeClosed: true);
                  final settled = extractBrokerPnlForSymbol(
                    postExitAll,
                    watchCanon,
                    isExitBuySide: exitBuySide,
                    isMultiOrHedge: false,
                  );
                  if (settled.foundClosed || settled.foundAny) {
                    final double priorExited = todayLiveOrders
                        .where((o) =>
                            (o['status'] ?? '').toString().toUpperCase().contains('EXIT') &&
                            matchesStrategyBrokerLeg(canonicalSymbol((o['symbol'] ?? '').toString()), watchCanon, isMultiOrHedge: false))
                        .fold<double>(0.0, (a, o) => a + ((o['pnl'] as num?)?.toDouble() ?? 0.0));
                    final double netSettled = settled.closedOnlyPnl - priorExited;
                    if (netSettled != 0.0 || settled.closedOnlyPnl != 0.0) {
                      settledPnl = double.parse(netSettled.toStringAsFixed(2));
                    }
                    if (settled.fillPrice > 0) lastPx = settled.fillPrice;
                  }
                } catch (_) {}
                final double settledPct = watchNotional > 0 ? (settledPnl / watchNotional) * 100.0 : 0.0;
                final label = watchTgtHit
                    ? 'Target Reached (+${settledPct.toStringAsFixed(2)}% / +₹${settledPnl.toStringAsFixed(0)}) • Auto-Exited'
                    : 'Stop Loss Hit (-${settledPct.abs().toStringAsFixed(2)}% / -₹${settledPnl.abs().toStringAsFixed(0)}) • Auto-Exited';
                recordLiveOrder(
                  strategyId: watchKey,
                  strategyName: displaySym,
                  symbol: watchCanon,
                  side: exitBuySide ? 'BUY' : 'SELL',
                  qty: absQtySum > 0 ? absQtySum : 1,
                  price: lastPx,
                  status: 'LIVE EXITED',
                  broker: '${exitRes.$1} Broker(s)',
                  remarks: '$label @ ₹${lastPx.toStringAsFixed(2)}',
                  pnl: settledPnl,
                );
                lastAutoExitAlert.value = watchTgtHit
                    ? '🎯 $displaySym: Target Reached (+₹${settledPnl.toStringAsFixed(0)}) & Auto-Exited!'
                    : '🛑 $displaySym: Stop Loss Hit (-₹${settledPnl.abs().toStringAsFixed(0)}) & Auto-Exited!';
                anyUpdated = true;
              } else {
                final errJoined = exitRes.$2.join(' | ');
                final lowerErr = errJoined.toLowerCase();
                if (lowerErr.contains('ab4036') ||
                    lowerErr.contains('cautionary') ||
                    lowerErr.contains('cannot create fresh') ||
                    lowerErr.contains('risk policy')) {
                  _blockedWatchCanons.add(watchCanon);
                  lastAutoExitAlert.value = '⚠️ $displaySym restricted by Angel One ($errJoined) — Please manage directly in Angel One app.';
                } else {
                  _lastLiveLegsSyncAt = DateTime.now().subtract(const Duration(seconds: 5));
                  lastAutoExitAlert.value = '⚠️ Auto-Exit Retry Needed for $displaySym: $errJoined';
                }
              }
            } finally {
              _inFlightExitStrategyIds.remove(watchKey);
            }
          }
        }
      }

      if (exitedPaperStrategies.isNotEmpty) {
        _bumpRevision();
      } else if (anyUpdated) {
        _bumpMtmRevisionThrottled();
      }
    } catch (_) {
    } finally {
      _pnlMonitorBusy = false;
    }
  }

  static String _extractOrderIstDate(Map<String, dynamic> po) {
    final explicit = (po['date'] ?? '').toString().trim();
    if (explicit.length >= 10 && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(explicit)) {
      return explicit;
    }
    final rawTime = (po['time'] ?? '').toString().trim();
    if (rawTime.isNotEmpty) {
      try {
        final parsed = DateFormat('dd-MMM-yyyy HH:mm:ss').parseStrict(rawTime);
        return DateFormat('yyyy-MM-dd').format(parsed);
      } catch (_) {}
      final isoMatch = RegExp(r'^(\d{4}-\d{2}-\d{2})').firstMatch(rawTime);
      if (isoMatch != null) return isoMatch.group(1)!;
    }
    final sortTs = (po['sortTs'] as num?)?.toInt();
    if (sortTs != null && sortTs > 0) {
      final ist = DateTime.fromMillisecondsSinceEpoch(sortTs).toUtc().add(const Duration(hours: 5, minutes: 30));
      return DateFormat('yyyy-MM-dd').format(ist);
    }
    return '';
  }

  static List<DailyPaperPnlSummary> computePeriodPnlBreakdown(
    String periodMode, {
    required bool isPaper,
    List<Map<String, dynamic>> liveBrokerPositions = const [],
  }) {
    final daily = isPaper
        ? computePaperDailyPnlBreakdown()
        : computeLiveDailyPnlBreakdown(liveBrokerPositions);
    if (periodMode == 'DAILY') return daily;

    final Map<String, List<DailyPaperPnlSummary>> grouped = {};
    for (final row in daily) {
      final key = periodMode == 'YEARLY'
          ? (row.date.length >= 4 ? row.date.substring(0, 4) : row.date)
          : (row.date.length >= 7 ? row.date.substring(0, 7) : row.date);
      grouped.putIfAbsent(key, () => []).add(row);
    }

    final keys = grouped.keys.toList()..sort((a, b) => b.compareTo(a));
    final List<DailyPaperPnlSummary> out = [];
    for (final k in keys) {
      final rows = grouped[k]!;
      int totalOrd = 0;
      int closed = 0;
      int wins = 0;
      int losses = 0;
      double realized = 0.0;
      double unreal = 0.0;
      String best = '—';
      double bestAbs = -1e18;
      for (final r in rows) {
        totalOrd += r.totalOrders;
        closed += r.closedTrades;
        wins += r.wins;
        losses += r.losses;
        realized += r.realizedPnl;
        unreal += r.unrealizedPnl;
        if (r.bestStrategy != '—' && r.netPnl >= bestAbs) {
          bestAbs = r.netPnl;
          best = r.bestStrategy;
        }
      }
      String label = k;
      if (periodMode == 'MONTHLY' && k.length == 7) {
        try {
          final dt = DateFormat('yyyy-MM').parseStrict(k);
          label = DateFormat('MMM yyyy').format(dt);
        } catch (_) {}
      } else if (periodMode == 'YEARLY') {
        label = 'FY / Year $k';
      }
      out.add(DailyPaperPnlSummary(
        date: label,
        totalOrders: totalOrd,
        closedTrades: closed,
        wins: wins,
        losses: losses,
        realizedPnl: realized,
        unrealizedPnl: unreal,
        bestStrategy: best,
      ));
    }
    return out;
  }

  static double _sanitizePaperOrderPnl(
    Map<String, dynamic> po,
    Map<String, SavedAlgoStrategyRecord> stratMap,
  ) {
    final raw = (po['pnl'] as num?)?.toDouble();
    if (raw == null) return 0.0;
    final sid = (po['strategyId'] ?? '').toString();
    final s = stratMap[sid];
    final double capTgt = (s != null && s.dailyTargetInr > 0) ? s.dailyTargetInr : 2500.0;
    final double capSl = (s != null && s.dailyMaxLossInr > 0) ? s.dailyMaxLossInr : 1000.0;
    if (raw > capTgt * 2.5 || raw < -capSl * 2.5 || raw.abs() > 15000.0) {
      return raw >= 0 ? capTgt : -capSl;
    }
    return raw;
  }

  static double _computeSafeOpenPaperPnl(
    Map<String, dynamic> p,
    Map<String, SavedAlgoStrategyRecord> stratMap,
    LiveMarketDataService quoteSvc,
  ) {
    final sid = (p['strategyId'] ?? '').toString();
    final s = stratMap[sid];
    final canon = canonicalSymbol((p['symbol'] ?? '').toString());
    final q = quoteSvc.getQuote(canon);
    final entry = (p['entryPrice'] as num?)?.toDouble() ?? 0.0;
    final prevLtp = (p['ltp'] as num?)?.toDouble() ?? entry;
    double ltp = (q != null && q.ltp > 0) ? q.ltp : prevLtp;
    if (isAnomalousQuote(canon, ltp, entry, prevLtp: prevLtp)) {
      ltp = isAnomalousQuote(canon, prevLtp, entry) ? entry : prevLtp;
    }
    final qty = (p['qty'] as num?)?.toInt() ?? 1;
    final isBuy = (p['side'] ?? 'BUY').toString().toUpperCase() == 'BUY';
    double pnl = (ltp > 0 && entry > 0)
        ? ((isBuy ? (ltp - entry) : (entry - ltp)) * qty)
        : ((p['pnl'] as num?)?.toDouble() ?? 0.0);
    final double capTgt = (s != null && s.dailyTargetInr > 0) ? s.dailyTargetInr : 2500.0;
    final double capSl = (s != null && s.dailyMaxLossInr > 0) ? s.dailyMaxLossInr : 1000.0;
    if (pnl > capTgt * 1.25) pnl = capTgt;
    if (pnl < -capSl * 1.25) pnl = -capSl;
    return pnl;
  }

  static List<DailyPaperPnlSummary> computePaperDailyPnlBreakdown() {
    final paperStrats = loadSavedStrategies(isPaper: true);
    final stratMap = {for (final s in paperStrats) s.id: s};
    final orders = loadPaperOrders().map((po) {
      final copy = Map<String, dynamic>.from(po);
      if (copy['pnl'] != null) {
        copy['pnl'] = _sanitizePaperOrderPnl(copy, stratMap);
      }
      return copy;
    }).toList();
    final openPos = loadPaperPositions();
    final quoteSvc = LiveMarketDataService();
    double todayOpenM2m = 0.0;
    for (final p in openPos) {
      todayOpenM2m += _computeSafeOpenPaperPnl(p, stratMap, quoteSvc);
    }
    return _computeDailyPnlBreakdownFromOrders(
      orders,
      todayOpenM2m,
      hasOpenPositions: openPos.isNotEmpty,
      fallbackLabel: 'Paper',
    );
  }

  static List<DailyPaperPnlSummary> computeLiveDailyPnlBreakdown(List<Map<String, dynamic>> liveBrokerPositions) {
    final liveStrats = loadSavedStrategies(isPaper: false);
    // When 0 Live strategies are deployed, keep Auto Trading P&L strictly ₹0.00
    // (never show stale/old order totals or tick M2M from unrelated manual broker holdings)
    if (liveStrats.isEmpty) {
      return [];
    }
    final orders = loadLiveOrders();
    final quoteSvc = LiveMarketDataService();
    double todayOpenM2m = 0.0;
    if (liveStrats.isNotEmpty) {
      for (final g in liveBrokerPositions) {
        final bool hasBrokerPnl = g['hasBrokerPnl'] == true;
        final double brokerPnl = (g['livePnl'] as num?)?.toDouble() ?? 0.0;
        if (hasBrokerPnl || brokerPnl != 0.0) {
          todayOpenM2m += brokerPnl;
        } else {
          final canon = (g['canon'] ?? '').toString();
          final q = quoteSvc.getQuote(canon);
          final avg = (g['avgPrice'] as num?)?.toDouble() ?? 0.0;
          final totalQty = (g['totalQty'] as num?)?.toInt() ?? 0;
          final prevLtp = (g['ltp'] as num?)?.toDouble() ?? avg;
          double ltp = prevLtp > 0 ? prevLtp : ((q != null && q.ltp > 0) ? q.ltp : avg);
          if (isAnomalousQuote(canon, ltp, avg, prevLtp: prevLtp)) {
            ltp = prevLtp;
          }
          todayOpenM2m += (ltp > 0 && avg > 0) ? ((ltp - avg) * totalQty) : brokerPnl;
        }
      }
    }
    return _computeDailyPnlBreakdownFromOrders(
      orders,
      todayOpenM2m,
      hasOpenPositions: liveStrats.isNotEmpty && liveBrokerPositions.isNotEmpty,
      fallbackLabel: 'Live',
    );
  }

  static List<DailyPaperPnlSummary> _computeDailyPnlBreakdownFromOrders(
    List<Map<String, dynamic>> orders,
    double todayOpenM2m, {
    required bool hasOpenPositions,
    required String fallbackLabel,
  }) {
    final today = todayIstDate();
    final Map<String, List<Map<String, dynamic>>> ordersByDate = {};
    final Set<String> seenOrderKeys = <String>{};
    for (final po in orders) {
      final d = _extractOrderIstDate(po);
      if (d.isEmpty) continue;
      final oid = (po['orderId'] ?? '').toString().trim();
      final dedup = oid.isNotEmpty
          ? '$d|$oid|${po['status'] ?? ""}|${po['symbol'] ?? ""}'
          : '$d|${po['strategyId'] ?? ""}|${po['symbol'] ?? ""}|${po['status'] ?? ""}|${po['time'] ?? ""}|${po['pnl'] ?? ""}';
      if (!seenOrderKeys.add(dedup)) continue;
      ordersByDate.putIfAbsent(d, () => []).add(po);
    }
    if (hasOpenPositions) {
      ordersByDate.putIfAbsent(today, () => []);
    }

    final dates = ordersByDate.keys.toList()..sort((a, b) => b.compareTo(a));
    final List<DailyPaperPnlSummary> out = [];
    for (final d in dates) {
      final dayOrders = ordersByDate[d] ?? const [];
      int closedTrades = 0;
      int wins = 0;
      int losses = 0;
      double realized = 0.0;
      final Map<String, double> stratDayPnl = {};

      for (final po in dayOrders) {
        final st = (po['status'] ?? '').toString().toUpperCase();
        final sName = (po['strategyName'] ?? po['symbol'] ?? fallbackLabel).toString();
        final pnlVal = (po['pnl'] as num?)?.toDouble();
        if (st.contains('EXIT') && pnlVal != null) {
          closedTrades++;
          realized += pnlVal;
          if (pnlVal >= 0) {
            wins++;
          } else {
            losses++;
          }
          stratDayPnl[sName] = (stratDayPnl[sName] ?? 0.0) + pnlVal;
        }
      }
      String bestStrat = '—';
      if (stratDayPnl.isNotEmpty) {
        final bestEntry = stratDayPnl.entries.reduce((a, b) => a.value >= b.value ? a : b);
        bestStrat = '${bestEntry.key} (${bestEntry.value >= 0 ? "+" : "-"}₹${bestEntry.value.abs().toStringAsFixed(0)})';
      }
      out.add(DailyPaperPnlSummary(
        date: d,
        totalOrders: dayOrders.length,
        closedTrades: closedTrades,
        wins: wins,
        losses: losses,
        realizedPnl: realized,
        unrealizedPnl: d == today ? todayOpenM2m : 0.0,
        bestStrategy: bestStrat,
      ));
    }
    return out;
  }

  static List<PaperStrategyPerformance> computeLiveStrategyLeaderboard(List<Map<String, dynamic>> liveBrokerPositions) {
    final liveStrats = loadSavedStrategies(isPaper: false);
    final orders = loadLiveOrders();
    final quoteSvc = LiveMarketDataService();
    final Map<String, ({double openPnl, bool inTrade, String sym, String name})> openById = {};
    for (final s in liveStrats) {
      final canon = canonicalSymbol(s.activeSymbol.isNotEmpty ? s.activeSymbol : s.instrument);
      final match = liveBrokerPositions.where((g) => (g['canon'] ?? '').toString() == canon).firstOrNull;
      if (match != null) {
        final bool hasBrokerPnl = match['hasBrokerPnl'] == true;
        final double brokerPnl = (match['livePnl'] as num?)?.toDouble() ?? 0.0;
        final double pnl;
        if (hasBrokerPnl || brokerPnl != 0.0) {
          pnl = brokerPnl;
        } else {
          final q = quoteSvc.getQuote(canon);
          final avg = (match['avgPrice'] as num?)?.toDouble() ?? 0.0;
          final totalQty = (match['totalQty'] as num?)?.toInt() ?? 0;
          final brokerLtp = (match['ltp'] as num?)?.toDouble() ?? 0.0;
          double ltp = brokerLtp > 0 ? brokerLtp : ((q != null && q.ltp > 0) ? q.ltp : avg);
          if (avg > 0 && ltp > 0 && (ltp / avg < 0.55 || ltp / avg > 1.8)) {
            ltp = brokerLtp > 0 ? brokerLtp : avg;
          }
          pnl = (ltp > 0 && avg > 0) ? ((ltp - avg) * totalQty) : brokerPnl;
        }
        openById[s.id] = (openPnl: pnl, inTrade: true, sym: canon, name: s.name);
      } else if (s.dailyCycleState == 'DONE_TODAY' && orders.where((o) => o['strategyId'] == s.id).isEmpty) {
        // Reflect today's completed live strategy P&L if exited before live order logger
        if (s.realizedTodayPnl != 0.0) {
          openById[s.id] = (openPnl: s.realizedTodayPnl, inTrade: false, sym: canon, name: s.name);
        }
      }
    }
    return _buildLeaderboardFromInputs(liveStrats, orders, openById);
  }

  static List<PaperStrategyPerformance> computePaperStrategyLeaderboard() {
    final paperStrats = loadSavedStrategies(isPaper: true);
    final stratMap = {for (final s in paperStrats) s.id: s};
    final orders = loadPaperOrders().map((po) {
      final copy = Map<String, dynamic>.from(po);
      if (copy['pnl'] != null) {
        copy['pnl'] = _sanitizePaperOrderPnl(copy, stratMap);
      }
      return copy;
    }).toList();
    final openPos = loadPaperPositions();
    final quoteSvc = LiveMarketDataService();
    final Map<String, ({double openPnl, bool inTrade, String sym, String name})> openById = {};
    for (final p in openPos) {
      final sid = (p['strategyId'] ?? '').toString();
      final canon = canonicalSymbol((p['symbol'] ?? '').toString());
      final pnl = _computeSafeOpenPaperPnl(p, stratMap, quoteSvc);
      openById[sid] = (
        openPnl: pnl,
        inTrade: true,
        sym: (p['symbol'] ?? canon).toString(),
        name: (p['strategyName'] ?? sid).toString(),
      );
    }
    return _buildLeaderboardFromInputs(paperStrats, orders, openById);
  }

  static List<PaperStrategyPerformance> _buildLeaderboardFromInputs(
    List<SavedAlgoStrategyRecord> strategies,
    List<Map<String, dynamic>> orders,
    Map<String, ({double openPnl, bool inTrade, String sym, String name})> openById,
  ) {
    final today = todayIstDate();
    final Map<String, SavedAlgoStrategyRecord> stratById = {
      for (final s in strategies) s.id: s,
    };

    final Map<String, List<Map<String, dynamic>>> ordersByStrat = {};
    for (final po in orders) {
      final sid = (po['strategyId'] ?? '').toString();
      if (sid.isEmpty) continue;
      ordersByStrat.putIfAbsent(sid, () => []).add(po);
    }

    final allIds = <String>{
      ...stratById.keys,
      ...openById.keys,
      ...ordersByStrat.keys,
    };

    final List<PaperStrategyPerformance> out = [];
    for (final sid in allIds) {
      final s = stratById[sid];
      final ordList = ordersByStrat[sid] ?? const [];
      final open = openById[sid];
      final name = s?.name ?? open?.name ?? (ordList.isNotEmpty ? (ordList.first['strategyName'] ?? sid).toString() : sid);
      final inst = s?.instrument ?? open?.sym ?? (ordList.isNotEmpty ? (ordList.first['symbol'] ?? '').toString() : '');

      int closedTrades = 0;
      int wins = 0;
      int losses = 0;
      double totalRealized = 0.0;
      double todayRealized = 0.0;
      for (final po in ordList) {
        final st = (po['status'] ?? '').toString().toUpperCase();
        final pnlVal = (po['pnl'] as num?)?.toDouble();
        if (st.contains('EXIT') && pnlVal != null) {
          closedTrades++;
          totalRealized += pnlVal;
          if (_extractOrderIstDate(po) == today) {
            todayRealized += pnlVal;
          }
          if (pnlVal >= 0) {
            wins++;
          } else {
            losses++;
          }
        }
      }
      final openM2m = open?.openPnl ?? 0.0;
      out.add(PaperStrategyPerformance(
        strategyId: sid,
        strategyName: name,
        instrument: inst,
        todayPnl: todayRealized + openM2m,
        totalRealizedPnl: totalRealized,
        openM2mPnl: openM2m,
        totalTrades: ordList.where((o) => (o['status'] ?? '').toString().toUpperCase().contains('FILLED')).length,
        closedTrades: closedTrades,
        wins: wins,
        losses: losses,
        status: s?.status ?? 'TEST',
        isInTrade: open?.inTrade ?? false,
        isDeployedInReal: isDeployedInReal(name, inst),
        paperRecord: s,
      ));
    }

    out.sort((a, b) {
      final cmp = b.totalPnl.compareTo(a.totalPnl);
      if (cmp != 0) return cmp;
      return b.winRatePct.compareTo(a.winRatePct);
    });
    return out;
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
