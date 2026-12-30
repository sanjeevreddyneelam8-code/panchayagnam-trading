import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'dart:math' as math;
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart' show DateFormat;
import '../../../constants/api_url_constants.dart';
import '../../../constants/auth_header_helper.dart';
import '../../../constants/chart_indicator_catalog.dart';
import '../../../models/ScripInfo.dart';
import '../../../reusable_widets/order_placement_ticket_dialog.dart';
import '../../../service/live_market_data_service.dart';
import '../../../service/pine_script_interpreter.dart';
import '../../../service/strategy_engine_service.dart';
import '../../../service/theme_mode_service.dart';

/// Real OHLC Candle model for technical chart rendering
class ChartCandle {
  final DateTime timestamp;
  final double open;
  final double high;
  final double low;
  final double close;
  final int volume;

  const ChartCandle({
    required this.timestamp,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
    required this.volume,
  });

  bool get isBullish => close >= open;

  ChartCandle copyWith({
    DateTime? timestamp,
    double? open,
    double? high,
    double? low,
    double? close,
    int? volume,
  }) {
    return ChartCandle(
      timestamp: timestamp ?? this.timestamp,
      open: open ?? this.open,
      high: high ?? this.high,
      low: low ?? this.low,
      close: close ?? this.close,
      volume: volume ?? this.volume,
    );
  }
}

/// Custom or purchased external indicator / Pine-compatible script definition
class _ImportedIndicatorScript {
  final String id;
  final String name;
  final String sourceSection; // 'my_scripts' | 'purchased'
  final String typeTag; // 'Indicators' | 'Strategies' | 'Patterns'
  final String author;
  final String rawCode;
  final String plotKind; // 'ema' | 'sma' | 'vwap' | 'supertrend' | 'bb' | 'rsi' | 'strategy_ema'
  final int period;
  final double multiplier;
  final String colorHex;
  bool enabled;
  bool hidden;

  _ImportedIndicatorScript({
    required this.id,
    required this.name,
    required this.sourceSection,
    required this.typeTag,
    required this.author,
    required this.rawCode,
    required this.plotKind,
    this.period = 21,
    this.multiplier = 2.0,
    this.colorHex = '#0ea5e9',
    this.enabled = true,
    this.hidden = false,
  });

  _ImportedIndicatorScript copyWith({
    String? name,
    String? rawCode,
    String? plotKind,
    int? period,
    double? multiplier,
    String? colorHex,
    bool? enabled,
    bool? hidden,
  }) {
    return _ImportedIndicatorScript(
      id: id,
      name: name ?? this.name,
      sourceSection: sourceSection,
      typeTag: typeTag,
      author: author,
      rawCode: rawCode ?? this.rawCode,
      plotKind: plotKind ?? this.plotKind,
      period: period ?? this.period,
      multiplier: multiplier ?? this.multiplier,
      colorHex: colorHex ?? this.colorHex,
      enabled: enabled ?? this.enabled,
      hidden: hidden ?? this.hidden,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'sourceSection': sourceSection,
        'typeTag': typeTag,
        'author': author,
        'rawCode': rawCode,
        'plotKind': plotKind,
        'period': period,
        'multiplier': multiplier,
        'colorHex': colorHex,
        'enabled': enabled,
        'hidden': hidden,
      };

  factory _ImportedIndicatorScript.fromJson(Map<String, dynamic> m) {
    return _ImportedIndicatorScript(
      id: (m['id'] ?? '').toString(),
      name: (m['name'] ?? 'Custom Script').toString(),
      sourceSection: (m['sourceSection'] ?? 'purchased').toString(),
      typeTag: (m['typeTag'] ?? 'Indicators').toString(),
      author: (m['author'] ?? 'Imported').toString(),
      rawCode: (m['rawCode'] ?? '').toString(),
      plotKind: (m['plotKind'] ?? 'ema').toString(),
      period: (m['period'] as num?)?.toInt() ?? 21,
      multiplier: (m['multiplier'] as num?)?.toDouble() ?? 2.0,
      colorHex: (m['colorHex'] ?? '#0ea5e9').toString(),
      enabled: m['enabled'] == true,
      hidden: m['hidden'] == true,
    );
  }
}

class ChartsView extends StatefulWidget {
  const ChartsView({super.key});

  @override
  State<ChartsView> createState() => _ChartsViewState();
}

class _ChartsViewState extends State<ChartsView> {
  // 12 Major Indian Benchmark and Bluechip Instruments
  final List<ScripInfo> _chartInstruments = [
    ScripInfo(tradingSymbol: 'NIFTY-50', exchange: 'NSE', symbolToken: '99926000', instrumentType: 'INDEX', lotSize: 25, name: 'NIFTY 50', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'BANKNIFTY', exchange: 'NSE', symbolToken: '99926009', instrumentType: 'INDEX', lotSize: 15, name: 'BANK NIFTY', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'SENSEX', exchange: 'BSE', symbolToken: '99919000', instrumentType: 'INDEX', lotSize: 10, name: 'SENSEX', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'FINNIFTY', exchange: 'NSE', symbolToken: '99926037', instrumentType: 'INDEX', lotSize: 25, name: 'FINNIFTY', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'RELIANCE-EQ', exchange: 'NSE', symbolToken: '2885', instrumentType: 'EQUITY', lotSize: 1, name: 'RELIANCE', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'TCS-EQ', exchange: 'NSE', symbolToken: '11536', instrumentType: 'EQUITY', lotSize: 1, name: 'TCS', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'HDFCBANK-EQ', exchange: 'NSE', symbolToken: '1333', instrumentType: 'EQUITY', lotSize: 1, name: 'HDFCBANK', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'INFY-EQ', exchange: 'NSE', symbolToken: '1594', instrumentType: 'EQUITY', lotSize: 1, name: 'INFY', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'ICICIBANK-EQ', exchange: 'NSE', symbolToken: '4963', instrumentType: 'EQUITY', lotSize: 1, name: 'ICICIBANK', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'SBIN-EQ', exchange: 'NSE', symbolToken: '3045', instrumentType: 'EQUITY', lotSize: 1, name: 'SBIN', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'TATAMOTORS-EQ', exchange: 'NSE', symbolToken: '3456', instrumentType: 'EQUITY', lotSize: 1, name: 'TATAMOTORS', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'BHARTIARTL-EQ', exchange: 'NSE', symbolToken: '10604', instrumentType: 'EQUITY', lotSize: 1, name: 'BHARTIARTL', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'ITC-EQ', exchange: 'NSE', symbolToken: '1660', instrumentType: 'EQUITY', lotSize: 1, name: 'ITC', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'AXISBANK-EQ', exchange: 'NSE', symbolToken: '5900', instrumentType: 'EQUITY', lotSize: 1, name: 'AXISBANK', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'KOTAKBANK-EQ', exchange: 'NSE', symbolToken: '1922', instrumentType: 'EQUITY', lotSize: 1, name: 'KOTAKBANK', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'LT-EQ', exchange: 'NSE', symbolToken: '11483', instrumentType: 'EQUITY', lotSize: 1, name: 'LT', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'BAJFINANCE-EQ', exchange: 'NSE', symbolToken: '317', instrumentType: 'EQUITY', lotSize: 1, name: 'BAJFINANCE', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'MARUTI-EQ', exchange: 'NSE', symbolToken: '10999', instrumentType: 'EQUITY', lotSize: 1, name: 'MARUTI', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'WIPRO-EQ', exchange: 'NSE', symbolToken: '3787', instrumentType: 'EQUITY', lotSize: 1, name: 'WIPRO', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'SUNPHARMA-EQ', exchange: 'NSE', symbolToken: '3351', instrumentType: 'EQUITY', lotSize: 1, name: 'SUNPHARMA', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'ADANIENT-EQ', exchange: 'NSE', symbolToken: '25', instrumentType: 'EQUITY', lotSize: 1, name: 'ADANIENT', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'HAL-EQ', exchange: 'NSE', symbolToken: '2303', instrumentType: 'EQUITY', lotSize: 1, name: 'HAL', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'BEL-EQ', exchange: 'NSE', symbolToken: '383', instrumentType: 'EQUITY', lotSize: 1, name: 'BEL', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'IOC-EQ', exchange: 'NSE', symbolToken: '1624', instrumentType: 'EQUITY', lotSize: 1, name: 'IOC', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'NTPC-EQ', exchange: 'NSE', symbolToken: '11630', instrumentType: 'EQUITY', lotSize: 1, name: 'NTPC', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'POWERGRID-EQ', exchange: 'NSE', symbolToken: '14977', instrumentType: 'EQUITY', lotSize: 1, name: 'POWERGRID', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'ONGC-EQ', exchange: 'NSE', symbolToken: '2475', instrumentType: 'EQUITY', lotSize: 1, name: 'ONGC', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'JSWSTEEL-EQ', exchange: 'NSE', symbolToken: '11723', instrumentType: 'EQUITY', lotSize: 1, name: 'JSWSTEEL', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'COALINDIA-EQ', exchange: 'NSE', symbolToken: '20374', instrumentType: 'EQUITY', lotSize: 1, name: 'COALINDIA', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'TATASTEEL-EQ', exchange: 'NSE', symbolToken: '3499', instrumentType: 'EQUITY', lotSize: 1, name: 'TATASTEEL', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'CIPLA-EQ', exchange: 'NSE', symbolToken: '694', instrumentType: 'EQUITY', lotSize: 1, name: 'CIPLA', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'DRREDDY-EQ', exchange: 'NSE', symbolToken: '881', instrumentType: 'EQUITY', lotSize: 1, name: 'DRREDDY', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'TRENT-EQ', exchange: 'NSE', symbolToken: '1964', instrumentType: 'EQUITY', lotSize: 1, name: 'TRENT', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'ASIANPAINT-EQ', exchange: 'NSE', symbolToken: '236', instrumentType: 'EQUITY', lotSize: 1, name: 'ASIANPAINT', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'TITAN-EQ', exchange: 'NSE', symbolToken: '3506', instrumentType: 'EQUITY', lotSize: 1, name: 'TITAN', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'HINDUNILVR-EQ', exchange: 'NSE', symbolToken: '1394', instrumentType: 'EQUITY', lotSize: 1, name: 'HINDUNILVR', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'ULTRACEMCO-EQ', exchange: 'NSE', symbolToken: '11532', instrumentType: 'EQUITY', lotSize: 1, name: 'ULTRACEMCO', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'MCX-EQ', exchange: 'NSE', symbolToken: '31181', instrumentType: 'EQUITY', lotSize: 1, name: 'MCX', tickSize: 0.05),
    // MCX Commodities
    ScripInfo(tradingSymbol: 'GOLD', exchange: 'MCX', symbolToken: '', instrumentType: 'COMMODITY', lotSize: 1, name: 'GOLD', tickSize: 1.0),
    ScripInfo(tradingSymbol: 'GOLDM', exchange: 'MCX', symbolToken: '', instrumentType: 'COMMODITY', lotSize: 1, name: 'GOLDM', tickSize: 1.0),
    ScripInfo(tradingSymbol: 'GOLDPETAL', exchange: 'MCX', symbolToken: '', instrumentType: 'COMMODITY', lotSize: 1, name: 'GOLDPETAL', tickSize: 1.0),
    ScripInfo(tradingSymbol: 'GOLDGUINEA', exchange: 'MCX', symbolToken: '', instrumentType: 'COMMODITY', lotSize: 1, name: 'GOLDGUINEA', tickSize: 1.0),
    ScripInfo(tradingSymbol: 'SILVER', exchange: 'MCX', symbolToken: '', instrumentType: 'COMMODITY', lotSize: 1, name: 'SILVER', tickSize: 1.0),
    ScripInfo(tradingSymbol: 'SILVERM', exchange: 'MCX', symbolToken: '', instrumentType: 'COMMODITY', lotSize: 1, name: 'SILVERM', tickSize: 1.0),
    ScripInfo(tradingSymbol: 'SILVERMIC', exchange: 'MCX', symbolToken: '', instrumentType: 'COMMODITY', lotSize: 1, name: 'SILVERMIC', tickSize: 1.0),
    ScripInfo(tradingSymbol: 'CRUDEOIL', exchange: 'MCX', symbolToken: '', instrumentType: 'COMMODITY', lotSize: 1, name: 'CRUDEOIL', tickSize: 1.0),
    ScripInfo(tradingSymbol: 'CRUDEOILM', exchange: 'MCX', symbolToken: '', instrumentType: 'COMMODITY', lotSize: 1, name: 'CRUDEOILM', tickSize: 1.0),
    ScripInfo(tradingSymbol: 'NATURALGAS', exchange: 'MCX', symbolToken: '', instrumentType: 'COMMODITY', lotSize: 1, name: 'NATURALGAS', tickSize: 0.1),
    ScripInfo(tradingSymbol: 'NATGASMINI', exchange: 'MCX', symbolToken: '', instrumentType: 'COMMODITY', lotSize: 1, name: 'NATGASMINI', tickSize: 0.1),
    ScripInfo(tradingSymbol: 'COPPER', exchange: 'MCX', symbolToken: '', instrumentType: 'COMMODITY', lotSize: 1, name: 'COPPER', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'ZINC', exchange: 'MCX', symbolToken: '', instrumentType: 'COMMODITY', lotSize: 1, name: 'ZINC', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'ALUMINIUM', exchange: 'MCX', symbolToken: '', instrumentType: 'COMMODITY', lotSize: 1, name: 'ALUMINIUM', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'LEAD', exchange: 'MCX', symbolToken: '', instrumentType: 'COMMODITY', lotSize: 1, name: 'LEAD', tickSize: 0.05),
    ScripInfo(tradingSymbol: 'NICKEL', exchange: 'MCX', symbolToken: '', instrumentType: 'COMMODITY', lotSize: 1, name: 'NICKEL', tickSize: 0.1),
  ];

  late ScripInfo _selectedInstrument;
  String _timeframe = '15m'; // 1m, 5m, 15m, 1h, 1D
  String _chartType = 'Candles'; // Candles, Hollow, Bars, Line, Area
  bool _showEma = false;
  bool _showEma50 = false;
  bool _showSma = false;
  bool _showSma200 = false;
  bool _showVwap = false;
  bool _showBb = false;
  bool _showSupertrend = false;
  bool _showDonchian = false;
  bool _showPivots = false;
  bool _showPatterns = false;
  bool _showOiLevels = false;
  bool _showFundamentals = false;
  bool _strategySupertrend = false;
  bool _strategyEmaCross = false;
  bool _showVolume = true;
  bool _showRsi = false;
  bool _showMacd = false;
  final Set<String> _hiddenBuiltIns = {};
  int _emaFastLen = 9;
  int _emaSlowLen = 20;
  int _ema50Len = 50;
  int _smaFastLen = 20;
  int _smaSlowLen = 50;
  int _bbLen = 20;
  double _bbMult = 2.0;
  int _stLen = 10;
  double _stMult = 3.0;
  int _donLen = 20;
  final List<_ImportedIndicatorScript> _importedScripts = [];
  final List<_ImportedIndicatorScript> _activeMarketplaceScripts = [];
  int _openDialogDepth = 0;
  int _chartEngineMode = 0; // 0 = Pro Live (Panchayagnam Chart + Drawing Tools), 1 = Built-in Canvas
  bool _tvDarkTheme = false;
  int _tvViewNonce = 0;
  html.IFrameElement? _tvIframe;
  StreamSubscription<html.MessageEvent>? _iframeMsgSub;
  bool _loadingOlder = false;
  bool _hasMoreHistory = true;

  List<ChartCandle> _candles = [];
  bool _isLoading = false;
  DateTime? _lastFetchTime;
  Timer? _liveTicker;
  double _currentLtp = 0.0;
  double _dayChange = 0.0;
  double _dayChangePct = 0.0;
  int _tradeLots = 1;
  String _productType = 'MIS';

  Offset? _hoverPos;
  ChartCandle? _hoverCandle;

  // Reference Benchmark Base Prices
  static final Map<String, double> _basePrices = {
    'NIFTY 50': 25935.35,
    'BANK NIFTY': 64155.65,
    'SENSEX': 84250.20,
    'FINNIFTY': 26120.00,
    'RELIANCE': 1327.10,
    'TCS': 4120.00,
    'HDFCBANK': 1770.00,
    'INFY': 1828.90,
    'ICICIBANK': 1285.80,
    'SBIN': 825.30,
    'TATAMOTORS': 785.40,
    'BHARTIARTL': 1610.20,
    'ITC': 468.50,
    'AXISBANK': 1152.00,
    'KOTAKBANK': 1765.00,
    'LT': 3590.00,
    'BAJFINANCE': 6890.00,
    'MARUTI': 11420.00,
    'WIPRO': 565.00,
    'SUNPHARMA': 1810.00,
    'ADANIENT': 2520.00,
    'HAL': 4380.00,
    'BEL': 308.00,
    'IOC': 138.00,
    'NTPC': 372.00,
    'POWERGRID': 324.00,
    'ONGC': 254.00,
    'JSWSTEEL': 985.00,
    'COALINDIA': 418.00,
    'TATASTEEL': 148.00,
    'CIPLA': 1495.00,
    'DRREDDY': 1235.00,
    'TRENT': 6840.00,
    'ASIANPAINT': 2480.00,
    'TITAN': 3320.00,
    'HINDUNILVR': 2410.00,
    'ULTRACEMCO': 11250.00,
    'MCX': 6150.00,
    'GOLD': 96500.00,
    'GOLDM': 96500.00,
    'GOLDPETAL': 9650.00,
    'GOLDGUINEA': 77200.00,
    'SILVER': 98500.00,
    'SILVERM': 98500.00,
    'SILVERMIC': 98500.00,
    'CRUDEOIL': 6150.00,
    'CRUDEOILM': 6150.00,
    'NATURALGAS': 285.00,
    'NATGASMINI': 285.00,
    'COPPER': 845.00,
    'ZINC': 275.00,
    'ALUMINIUM': 245.00,
    'LEAD': 185.00,
    'NICKEL': 1420.00,
  };

  @override
  void initState() {
    super.initState();
    _selectedInstrument = _chartInstruments.first;
    _currentLtp = _basePrices[_selectedInstrument.name] ?? 24150.50;
    _loadImportedScripts();
    StrategyEngineService.revision.addListener(_onWorkspaceSyncRevision);
    StrategyEngineService.syncFromServer();
    _iframeMsgSub = html.window.onMessage.listen(_handleIframeMessage);
    _loadCandlesForSelected();
    LiveMarketDataService().addListener(_syncLiveQuote);
    LiveMarketDataService().setActiveWatchSymbol(_selectedInstrument.name);
    LiveMarketDataService().start();
    _syncLiveQuote();
    _startLivePriceTicker();
  }

  @override
  void dispose() {
    _openDialogDepth = 0;
    try {
      html.document.body?.classes.remove('py-dialog-open');
    } catch (_) {}
    _setDialogPointerBlock(false);
    try {
      _tvIframe?.style.pointerEvents = 'none';
      _tvIframe?.style.visibility = 'hidden';
    } catch (_) {}
    _tvIframe = null;
    LiveMarketDataService().setActiveWatchSymbol(null);
    _iframeMsgSub?.cancel();
    StrategyEngineService.revision.removeListener(_onWorkspaceSyncRevision);
    LiveMarketDataService().removeListener(_syncLiveQuote);
    _liveTicker?.cancel();
    super.dispose();
  }

  void _onWorkspaceSyncRevision() {
    if (!mounted) return;
    setState(() => _loadImportedScripts());
  }

  void _applyDomIframePointerBlock(bool blocked) {
    try {
      final mode = blocked ? 'none' : 'auto';
      if (blocked) {
        final active = html.document.activeElement;
        if (active is html.IFrameElement) {
          active.blur();
        }
      }
      if (html.document.getElementById('py-chart-dialog-barrier-style') == null) {
        final style = html.StyleElement()
          ..id = 'py-chart-dialog-barrier-style'
          ..text = 'body.py-dialog-open iframe { pointer-events: none !important; touch-action: none !important; }';
        html.document.head?.append(style);
      }
      _tvIframe?.style.pointerEvents = mode;
      for (final el in html.document.querySelectorAll('iframe')) {
        el.style.pointerEvents = mode;
      }
      final shadow = html.document.querySelector('flt-glass-pane')?.shadowRoot;
      if (shadow != null) {
        for (final el in shadow.querySelectorAll('iframe')) {
          el.style.pointerEvents = mode;
        }
      }
      _tvIframe?.contentWindow?.postMessage({'type': 'setModalLock', 'locked': blocked}, '*');
    } catch (_) {}
  }

  void _setDialogPointerBlock(bool block) {
    try {
      final body = html.document.body;
      if (body == null) return;
      if (block) {
        _openDialogDepth++;
        body.classes.add('py-dialog-open');
      } else {
        _openDialogDepth = math.max(0, _openDialogDepth - 1);
        if (_openDialogDepth == 0) {
          body.classes.remove('py-dialog-open');
        }
      }
      final blocked = _openDialogDepth > 0;
      _applyDomIframePointerBlock(blocked);
      if (mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _applyDomIframePointerBlock(_openDialogDepth > 0);
        });
      }
    } catch (_) {}
  }

  void _loadImportedScripts() {
    try {
      final raw = html.window.localStorage['py_custom_indicators_v1'];
      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          _importedScripts
            ..clear()
            ..addAll(decoded.whereType<Map>().map((e) => _ImportedIndicatorScript.fromJson(Map<String, dynamic>.from(e))));
        }
      }
      final mktRaw = html.window.localStorage['py_marketplace_scripts_v1'];
      if (mktRaw != null && mktRaw.trim().isNotEmpty) {
        final decoded = jsonDecode(mktRaw);
        if (decoded is List) {
          _activeMarketplaceScripts
            ..clear()
            ..addAll(decoded.whereType<Map>().map((e) => _ImportedIndicatorScript.fromJson(Map<String, dynamic>.from(e))));
        }
      }
    } catch (_) {}
  }

  void _saveImportedScripts() {
    try {
      html.window.localStorage['py_custom_indicators_v1'] = jsonEncode(_importedScripts.map((e) => e.toJson()).toList());
      html.window.localStorage['py_marketplace_scripts_v1'] = jsonEncode(_activeMarketplaceScripts.map((e) => e.toJson()).toList());
      StrategyEngineService.notifyWorkspaceMutated();
    } catch (_) {}
  }

  String _drawingsStorageKey(String symbol) {
    final clean = symbol.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '_');
    return 'py_chart_drawings_v1_${clean.isEmpty ? 'DEFAULT' : clean}';
  }

  List<dynamic> _loadSavedDrawingsFor(String symbol) {
    try {
      final raw = html.window.localStorage[_drawingsStorageKey(symbol)];
      if (raw != null && raw.trim().isNotEmpty) {
        final dec = jsonDecode(raw);
        if (dec is List) return dec;
      }
    } catch (_) {}
    return const [];
  }

  void _saveDrawingsFor(String symbol, dynamic drawings) {
    try {
      final list = drawings is List ? drawings : const [];
      html.window.localStorage[_drawingsStorageKey(symbol)] = jsonEncode(list);
      StrategyEngineService.notifyWorkspaceMutated();
    } catch (_) {}
  }

  bool _isCatalogEntryActive(String id) {
    return _activeMarketplaceScripts.any((s) => s.id == id && s.enabled);
  }

  void _toggleCatalogEntry(ChartIndicatorEntry entry) {
    setState(() {
      final idx = _activeMarketplaceScripts.indexWhere((s) => s.id == entry.id);
      if (idx >= 0) {
        _activeMarketplaceScripts.removeAt(idx);
      } else {
        _activeMarketplaceScripts.add(_ImportedIndicatorScript(
          id: entry.id,
          name: entry.name,
          sourceSection: 'marketplace',
          typeTag: entry.pill,
          author: entry.author,
          rawCode: entry.description,
          plotKind: entry.engineKind,
          period: entry.period,
          multiplier: entry.multiplier,
          colorHex: entry.colorHex,
          enabled: true,
        ));
      }
      _tvViewNonce++;
      _saveImportedScripts();
    });
  }

  /// Parses external / purchased Pine Script or JSON/text rules into a live chart script
  _ImportedIndicatorScript _parseExternalScript({
    required String customName,
    required String rawCode,
    required String sourceSection,
    required String fallbackKind,
    required int fallbackPeriod,
    required String colorHex,
  }) {
    final lower = rawCode.toLowerCase();
    var detectedName = customName.trim();
    if (detectedName.isEmpty) {
      final titleMatch = RegExp(r'''(?:indicator|strategy|study)\s*\(\s*["']([^"']+)["']''', caseSensitive: false).firstMatch(rawCode);
      if (titleMatch != null && (titleMatch.group(1) ?? '').trim().isNotEmpty) {
        detectedName = titleMatch.group(1)!.trim();
      } else {
        detectedName = sourceSection == 'purchased' ? 'Purchased External Script' : 'My Custom Script';
      }
    }

    String plotKind = fallbackKind;
    String typeTag = lower.contains('strategy(') ? 'Strategies' : 'Indicators';
    int period = fallbackPeriod;
    double mult = 2.0;

    if (lower.contains('supertrend')) {
      plotKind = 'supertrend';
      final m = RegExp(r'supertrend\s*\(\s*([0-9]+(?:\.[0-9]+)?)\s*,\s*([0-9]+)', caseSensitive: false).firstMatch(rawCode);
      if (m != null) {
        mult = double.tryParse(m.group(1) ?? '3') ?? 3.0;
        period = int.tryParse(m.group(2) ?? '10') ?? 10;
      } else {
        period = 10;
        mult = 3.0;
      }
    } else if (lower.contains('ta.sma') || lower.contains('sma(')) {
      plotKind = 'sma';
      final m = RegExp(r'sma\s*\([^,]+,\s*([0-9]+)', caseSensitive: false).firstMatch(rawCode);
      if (m != null) period = int.tryParse(m.group(1) ?? '$fallbackPeriod') ?? fallbackPeriod;
    } else if (lower.contains('ta.ema') || lower.contains('ema(')) {
      plotKind = lower.contains('strategy(') ? 'strategy_ema' : 'ema';
      final m = RegExp(r'ema\s*\([^,]+,\s*([0-9]+)', caseSensitive: false).firstMatch(rawCode);
      if (m != null) period = int.tryParse(m.group(1) ?? '$fallbackPeriod') ?? fallbackPeriod;
    } else if (lower.contains('vwap')) {
      plotKind = 'vwap';
    } else if (lower.contains('ta.bb') || lower.contains('bollinger')) {
      plotKind = 'bb';
      final m = RegExp(r'bb\s*\([^,]+,\s*([0-9]+)\s*,\s*([0-9]+(?:\.[0-9]+)?)', caseSensitive: false).firstMatch(rawCode);
      if (m != null) {
        period = int.tryParse(m.group(1) ?? '20') ?? 20;
        mult = double.tryParse(m.group(2) ?? '2') ?? 2.0;
      }
    }

    final lenInputMatch = RegExp(r'input(?:\.int)?\s*\(\s*(?:defval\s*=\s*)?([0-9]+)', caseSensitive: false).firstMatch(rawCode);
    if (lenInputMatch != null && !lower.contains('supertrend')) {
      final parsedLen = int.tryParse(lenInputMatch.group(1) ?? '');
      if (parsedLen != null && parsedLen >= 2 && parsedLen <= 400) {
        period = parsedLen;
      }
    }

    return _ImportedIndicatorScript(
      id: 'ext_${DateTime.now().millisecondsSinceEpoch}_${_importedScripts.length}',
      name: detectedName,
      sourceSection: sourceSection,
      typeTag: typeTag,
      author: sourceSection == 'purchased' ? 'Purchased / Imported' : 'My Script',
      rawCode: rawCode.trim(),
      plotKind: plotKind,
      period: period.clamp(2, 400),
      multiplier: mult.clamp(0.5, 10.0),
      colorHex: colorHex,
      enabled: true,
    );
  }

  void _handleIframeMessage(html.MessageEvent event) {
    try {
      dynamic payload = event.data;
      if (payload is String) {
        payload = jsonDecode(payload);
      }
      if (payload is Map) {
        final msgType = payload['type'];
        if (msgType == 'loadOlder') {
          final beforeSec = (payload['beforeSec'] as num?)?.toInt();
          if (beforeSec != null && beforeSec > 0) {
            _loadOlderCandlesBefore(beforeSec);
          }
        } else if (msgType == 'quickOrder') {
          final side = (payload['side'] ?? 'BUY').toString().toUpperCase();
          _executeQuickTrade(side == 'SELL' ? 'SELL' : 'BUY');
        } else if (msgType == 'switchRangePreset') {
          final tf = (payload['timeframe'] ?? '').toString();
          if (tf.isNotEmpty && tf != _timeframe) {
            setState(() => _timeframe = tf);
            _loadCandlesForSelected();
          }
        } else if (msgType == 'indAction') {
          final action = (payload['action'] ?? '').toString();
          final category = (payload['category'] ?? '').toString();
          final id = (payload['id'] ?? '').toString();
          _handleIndicatorLegendAction(action, category, id);
        } else if (msgType == 'saveDrawings') {
          final sym = (payload['symbol'] ?? _selectedInstrument.tradingSymbol).toString();
          _saveDrawingsFor(sym, payload['drawings']);
        }
      }
    } catch (_) {}
  }

  void _handleIndicatorLegendAction(String action, String category, String id) {
    if (!mounted) return;
    if (category == 'builtin') {
      if (action == 'toggleHide') {
        setState(() {
          if (_hiddenBuiltIns.contains(id)) {
            _hiddenBuiltIns.remove(id);
          } else {
            _hiddenBuiltIns.add(id);
          }
          _tvViewNonce++;
        });
        return;
      }
      if (action == 'delete') {
        setState(() {
          _hiddenBuiltIns.remove(id);
          switch (id) {
            case 'ema':
              _showEma = false;
              break;
            case 'ema50':
              _showEma50 = false;
              break;
            case 'sma':
              _showSma = false;
              break;
            case 'sma200':
              _showSma200 = false;
              break;
            case 'vwap':
              _showVwap = false;
              break;
            case 'bb':
              _showBb = false;
              break;
            case 'supertrend':
              _showSupertrend = false;
              break;
            case 'donchian':
              _showDonchian = false;
              break;
            case 'pivots':
              _showPivots = false;
              break;
            case 'oi':
              _showOiLevels = false;
              break;
            case 'patterns':
              _showPatterns = false;
              break;
            case 'strat_st':
              _strategySupertrend = false;
              break;
            case 'strat_ema':
              _strategyEmaCross = false;
              break;
            case 'rsi':
              _showRsi = false;
              break;
            case 'macd':
              _showMacd = false;
              break;
          }
          _tvViewNonce++;
        });
        return;
      }
      if (action == 'settings') {
        _openBuiltInSettingsModal(id);
      }
      return;
    }

    final list = category == 'marketplace' ? _activeMarketplaceScripts : _importedScripts;
    final idx = list.indexWhere((s) => s.id == id);
    if (idx < 0) return;
    final target = list[idx];

    if (action == 'toggleHide') {
      setState(() {
        target.hidden = !target.hidden;
        _tvViewNonce++;
        _saveImportedScripts();
      });
    } else if (action == 'delete') {
      setState(() {
        list.removeAt(idx);
        _tvViewNonce++;
        _saveImportedScripts();
      });
    } else if (action == 'code') {
      _openImportOutsideScriptDialog(
        defaultSection: target.sourceSection == 'marketplace' ? 'purchased' : target.sourceSection,
        existingScript: category == 'imported' ? target : null,
        onImported: () {},
      );
    } else if (action == 'settings') {
      _openScriptSettingsModal(list, idx);
    }
  }

  void _openBuiltInSettingsModal(String id) {
    final lenCtrl = TextEditingController(
      text: switch (id) {
        'ema' => '$_emaSlowLen',
        'ema50' => '$_ema50Len',
        'sma' => '$_smaFastLen',
        'bb' => '$_bbLen',
        'supertrend' || 'strat_st' => '$_stLen',
        'donchian' => '$_donLen',
        _ => '14',
      },
    );
    final secCtrl = TextEditingController(
      text: switch (id) {
        'ema' => '$_emaFastLen',
        'sma' => '$_smaSlowLen',
        'bb' => '$_bbMult',
        'supertrend' || 'strat_st' => '$_stMult',
        _ => '1.0',
      },
    );
    final hasSecondParam = id == 'ema' || id == 'sma' || id == 'bb' || id == 'supertrend' || id == 'strat_st';
    final title = switch (id) {
      'ema' => 'EMA Fast / Slow Settings',
      'ema50' => 'EMA Trend Settings',
      'sma' => 'SMA Ribbon Settings',
      'bb' => 'Bollinger Bands Settings',
      'supertrend' || 'strat_st' => 'SuperTrend Settings',
      'donchian' => 'Donchian Channel Settings',
      _ => 'Indicator Settings',
    };
    _setDialogPointerBlock(true);
    showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => AlertDialog(
        backgroundColor: _tvDarkTheme ? const Color(0xFF1E222D) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text(
          title,
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _tvDarkTheme ? Colors.white : const Color(0xFF131722)),
        ),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Inputs', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _tvDarkTheme ? Colors.white70 : const Color(0xFF475569))),
              const Divider(),
              const SizedBox(height: 8),
              if (hasSecondParam) ...[
                TextField(
                  controller: secCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: TextStyle(color: _tvDarkTheme ? Colors.white : const Color(0xFF131722)),
                  decoration: InputDecoration(
                    labelText: (id == 'bb' || id == 'supertrend' || id == 'strat_st') ? 'Multiplier' : 'Fast / Primary Length',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: lenCtrl,
                keyboardType: TextInputType.number,
                style: TextStyle(color: _tvDarkTheme ? Colors.white : const Color(0xFF131722)),
                decoration: InputDecoration(
                  labelText: (id == 'ema' || id == 'sma') ? 'Slow Period' : 'Period / Length',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              setState(() {
                _emaFastLen = 9;
                _emaSlowLen = 20;
                _ema50Len = 50;
                _smaFastLen = 20;
                _smaSlowLen = 50;
                _bbLen = 20;
                _bbMult = 2.0;
                _stLen = 10;
                _stMult = 3.0;
                _donLen = 20;
                _tvViewNonce++;
              });
              Navigator.pop(ctx);
            },
            child: const Text('Defaults'),
          ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              final p = (int.tryParse(lenCtrl.text.trim()) ?? 20).clamp(2, 300);
              final sInt = (int.tryParse(secCtrl.text.trim()) ?? 9).clamp(2, 300);
              final sDbl = (double.tryParse(secCtrl.text.trim()) ?? 2.0).clamp(0.2, 12.0);
              setState(() {
                switch (id) {
                  case 'ema':
                    _emaFastLen = sInt;
                    _emaSlowLen = p;
                    break;
                  case 'ema50':
                    _ema50Len = p;
                    break;
                  case 'sma':
                    _smaFastLen = sInt;
                    _smaSlowLen = p;
                    break;
                  case 'bb':
                    _bbLen = p;
                    _bbMult = sDbl;
                    break;
                  case 'supertrend':
                  case 'strat_st':
                    _stLen = p;
                    _stMult = sDbl;
                    break;
                  case 'donchian':
                    _donLen = p;
                    break;
                }
                _tvViewNonce++;
              });
              Navigator.pop(ctx);
            },
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2962FF), foregroundColor: Colors.white),
            child: const Text('Ok'),
          ),
        ],
      ),
    ).whenComplete(() => _setDialogPointerBlock(false));
  }

  void _openScriptSettingsModal(List<_ImportedIndicatorScript> list, int idx) {
    final script = list[idx];
    final periodCtrl = TextEditingController(text: '${script.period}');
    final multCtrl = TextEditingController(text: '${script.multiplier}');
    String selectedColor = script.colorHex;
    bool isVisible = !script.hidden;
    _setDialogPointerBlock(true);
    showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => StatefulBuilder(
        builder: (c, setDlg) => AlertDialog(
          backgroundColor: _tvDarkTheme ? const Color(0xFF1E222D) : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          title: Text(
            script.name,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _tvDarkTheme ? Colors.white : const Color(0xFF131722)),
          ),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Inputs & Style', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _tvDarkTheme ? Colors.white70 : const Color(0xFF475569))),
                const Divider(),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: periodCtrl,
                        keyboardType: TextInputType.number,
                        style: TextStyle(color: _tvDarkTheme ? Colors.white : const Color(0xFF131722)),
                        decoration: InputDecoration(
                          labelText: 'Period / Length',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: multCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        style: TextStyle(color: _tvDarkTheme ? Colors.white : const Color(0xFF131722)),
                        decoration: InputDecoration(
                          labelText: 'Multiplier',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text('Plot Color', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _tvDarkTheme ? Colors.white70 : const Color(0xFF475569))),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: const ['#0ea5e9', '#ec4899', '#10b981', '#f59e0b', '#8b5cf6', '#ef4444', '#2962ff']
                      .map((hex) => InkWell(
                            onTap: () => setDlg(() => selectedColor = hex),
                            child: Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                color: Color(int.tryParse(hex.replaceFirst('#', '0xFF')) ?? 0xFF0EA5E9),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: selectedColor == hex ? (_tvDarkTheme ? Colors.white : Colors.black) : Colors.transparent,
                                  width: 2.2,
                                ),
                              ),
                            ),
                          ))
                      .toList(),
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Visible on Chart', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _tvDarkTheme ? Colors.white : const Color(0xFF131722))),
                  value: isVisible,
                  onChanged: (v) => setDlg(() => isVisible = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                final newP = (int.tryParse(periodCtrl.text.trim()) ?? script.period).clamp(2, 400);
                final newM = (double.tryParse(multCtrl.text.trim()) ?? script.multiplier).clamp(0.2, 12.0);
                setState(() {
                  list[idx] = script.copyWith(
                    period: newP,
                    multiplier: newM,
                    colorHex: selectedColor,
                    hidden: !isVisible,
                  );
                  _tvViewNonce++;
                  _saveImportedScripts();
                });
                Navigator.pop(ctx);
              },
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2962FF), foregroundColor: Colors.white),
              child: const Text('Ok'),
            ),
          ],
        ),
      ),
    ).whenComplete(() => _setDialogPointerBlock(false));
  }

  Future<void> _loadOlderCandlesBefore(int beforeIstSec) async {
    if (_loadingOlder || !_hasMoreHistory || _candles.isEmpty || !mounted) return;
    _loadingOlder = true;
    try {
      final utcEndMs = ((beforeIstSec - 19800) * 1000) - 1000;
      final cleanSym = _selectedInstrument.tradingSymbol
          .replaceAll('-EQ', '')
          .replaceAll(' ', '')
          .toUpperCase();
      final olderRaw = await LiveMarketDataService().fetchCandles(
        symbol: cleanSym,
        exchange: _selectedInstrument.exchange,
        timeframe: _timeframe,
        endMs: utcEndMs,
        limit: 1200,
      );
      if (!mounted) return;
      final existingFirstMs = _candles.first.timestamp.millisecondsSinceEpoch;
      final olderCandles = <ChartCandle>[];
      for (final item in olderRaw) {
        final tsMs = (item['ts'] as num?)?.toInt() ?? 0;
        final o = (item['open'] as num?)?.toDouble() ?? 0.0;
        final h = (item['high'] as num?)?.toDouble() ?? o;
        final l = (item['low'] as num?)?.toDouble() ?? o;
        final c = (item['close'] as num?)?.toDouble() ?? o;
        final v = (item['volume'] as num?)?.toInt() ?? 0;
        if (tsMs > 0 && tsMs < existingFirstMs && o > 0 && c > 0) {
          olderCandles.add(ChartCandle(
            timestamp: DateTime.fromMillisecondsSinceEpoch(tsMs),
            open: o,
            high: h,
            low: l,
            close: c,
            volume: v,
          ));
        }
      }
      if (olderCandles.isEmpty) {
        _hasMoreHistory = false;
        return;
      }
      final merged = [...olderCandles, ..._candles];
      _candles = merged;
      final win = _tvIframe?.contentWindow;
      if (win != null && _chartEngineMode == 0) {
        final series = _computeSeriesPayload(merged);
        win.postMessage(
          jsonEncode({
            'type': 'replaceDataPreserveRange',
            'addedCount': olderCandles.length,
            ...series,
          }),
          '*',
        );
      }
    } catch (_) {
    } finally {
      _loadingOlder = false;
    }
  }

  DateTime? _currentIntradayBucketStartUtc(DateTime nowUtc, String tf) {
    if (tf == '1D') return null;
    final ist = nowUtc.toUtc().add(const Duration(hours: 5, minutes: 30));
    if (ist.weekday == DateTime.saturday || ist.weekday == DateTime.sunday) return null;
    final minsOfDay = ist.hour * 60 + ist.minute;
    if (minsOfDay < 555 || minsOfDay >= 930) return null; // Outside 09:15 - 15:30 IST
    final step = switch (tf) {
      '1m' => 1,
      '15m' => 15,
      '1h' => 60,
      _ => 5,
    };
    final relMins = minsOfDay - 555;
    final bucketMins = 555 + ((relMins ~/ step) * step);
    final istBucket = DateTime.utc(ist.year, ist.month, ist.day, bucketMins ~/ 60, bucketMins % 60);
    return istBucket.subtract(const Duration(hours: 5, minutes: 30));
  }

  /// Live ticker syncing real NSE/Angel One market ticks continuously into the chart
  void _syncLiveQuote() {
    if (!mounted || _candles.isEmpty) return;
    final svc = LiveMarketDataService();
    final cleanSym = _selectedInstrument.tradingSymbol.replaceAll('-EQ', '').replaceAll(' ', '').toUpperCase();
    final nameSym = _selectedInstrument.name.toUpperCase().replaceAll(' ', '');
    final q = svc.getQuote(cleanSym) ?? svc.getQuote(nameSym);

    if (q != null && q.ltp > 0) {
      final base = q.prevClose > 0 ? q.prevClose : (_basePrices[_selectedInstrument.name] ?? q.ltp);
      final nextDayChange = q.ltp - base;
      final nextDayChangePct = q.changePct != 0 ? q.changePct : ((nextDayChange / base) * 100);
      final last = _candles.last;
      // Sanity check: ignore corrupt/out-of-scale tick (>12% jump in 1s vs last close)
      if (last.close > 0 && ((q.ltp - last.close).abs() / last.close) > 0.12) {
        return;
      }

      final priceChanged = _currentLtp != q.ltp || _dayChange != nextDayChange || _candles.last.close != q.ltp;
      final isDaily = _timeframe == '1D';
      final bucketUtc = _currentIntradayBucketStartUtc(DateTime.now().toUtc(), _timeframe);
      final isNewIntradayBar = !isDaily &&
          bucketUtc != null &&
          bucketUtc.millisecondsSinceEpoch > last.timestamp.millisecondsSinceEpoch;

      late final ChartCandle updatedLast;
      if (isNewIntradayBar) {
        final openPx = last.close > 0 ? last.close : q.ltp;
        updatedLast = ChartCandle(
          timestamp: bucketUtc.toLocal(),
          open: openPx,
          high: math.max(openPx, q.ltp),
          low: math.min(openPx, q.ltp),
          close: q.ltp,
          volume: 0,
        );
        _candles.add(updatedLast);
      } else {
        final newHigh = isDaily && q.high > 0
            ? math.max(last.high, math.max(q.high, q.ltp))
            : math.max(last.high, q.ltp);
        final newLow = isDaily && q.low > 0
            ? math.min(last.low, math.min(q.low, q.ltp))
            : math.min(last.low, q.ltp);
        updatedLast = last.copyWith(
          close: q.ltp,
          high: newHigh,
          low: newLow,
          volume: isDaily && q.volume > 0 ? q.volume : last.volume,
        );
        _candles[_candles.length - 1] = updatedLast;
      }

      _lastFetchTime = DateTime.now();
      _pushLiveTickToTradingView(updatedLast);

      if (priceChanged || isNewIntradayBar) {
        setState(() {
          _currentLtp = q.ltp;
          _dayChange = nextDayChange;
          _dayChangePct = nextDayChangePct;
        });
      }
    }
  }

  void _pushLiveTickToTradingView(ChartCandle last) {
    if (_chartEngineMode != 0) return;
    try {
      final win = _tvIframe?.contentWindow;
      if (win == null) return;
      final istSec = (last.timestamp.millisecondsSinceEpoch ~/ 1000) + 19800;
      win.postMessage(jsonEncode({
        'type': 'tick',
        'time': istSec,
        'open': last.open,
        'high': last.high,
        'low': last.low,
        'close': last.close,
        'volume': last.volume,
      }), '*');
    } catch (_) {}
  }

  void _startLivePriceTicker() {
    _liveTicker?.cancel();
    _liveTicker = Timer.periodic(const Duration(milliseconds: 450), (_) {
      if (!mounted || _candles.isEmpty) return;
      _syncLiveQuote();
    });
  }

  /// Load comprehensive verified candles, falling back smoothly to rich continuous data
  Future<void> _loadCandlesForSelected() async {
    _hasMoreHistory = true;
    _loadingOlder = false;
    LiveMarketDataService().setActiveWatchSymbol(_selectedInstrument.name);
    setState(() {
      _isLoading = true;
    });

    final svc = LiveMarketDataService();
    final cleanSym = _selectedInstrument.tradingSymbol.replaceAll('-EQ', '').replaceAll(' ', '').toUpperCase();
    final q = svc.getQuote(cleanSym) ?? svc.getQuote(_selectedInstrument.name);
    final base = (q != null && q.ltp > 0)
        ? q.ltp
        : (_basePrices[_selectedInstrument.name] ?? 2000.0);
    _currentLtp = base;
    _dayChange = q != null ? q.change : 0.0;
    _dayChangePct = q != null ? q.changePct : 0.0;

    // 1. Fetch real live OHLC candles from /api/v1/market/candles (Groww / NSE exchange feed)
    bool backendSuccess = false;
    try {
      final liveCandles = await svc.fetchCandles(
        symbol: cleanSym,
        exchange: _selectedInstrument.exchange,
        timeframe: _timeframe,
        limit: 1500,
      );
      if (liveCandles.isNotEmpty) {
        final List<ChartCandle> parsed = [];
        for (final item in liveCandles) {
          final tsMs = (item['ts'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch;
          final o = (item['open'] as num?)?.toDouble() ?? 0.0;
          final h = (item['high'] as num?)?.toDouble() ?? o;
          final l = (item['low'] as num?)?.toDouble() ?? o;
          final c = (item['close'] as num?)?.toDouble() ?? o;
          final v = (item['volume'] as num?)?.toInt() ?? 0;
          if (o > 0 && c > 0) {
            parsed.add(ChartCandle(
              timestamp: DateTime.fromMillisecondsSinceEpoch(tsMs),
              open: o,
              high: h,
              low: l,
              close: c,
              volume: v,
            ));
          }
        }
        if (parsed.isNotEmpty) {
          _candles = parsed;
          _currentLtp = q != null && q.ltp > 0 ? q.ltp : parsed.last.close;
          if (q == null || q.ltp <= 0) {
            final refOpen = parsed.first.open;
            _dayChange = _currentLtp - refOpen;
            _dayChangePct = refOpen > 0 ? (_dayChange / refOpen) * 100.0 : 0.0;
          }
          backendSuccess = true;
        }
      }
    } catch (_) {}

    // 2. Fallback to SmartAPI candle endpoint if available
    if (!backendSuccess) {
      try {
        final now = DateTime.now();
        final fromDate = now.subtract(const Duration(days: 7));
        final dateFmt = DateFormat('yyyy-MM-dd HH:mm');
        final uri = Uri.parse('${ApiUrls.baseUrl}/api/smart/market/candle');
        final headers = AuthHeaderHelper.getHeaders();

        final response = await http
            .post(
              uri,
              headers: headers,
              body: jsonEncode({
                'exchange': _selectedInstrument.exchange,
                'symboltoken': _selectedInstrument.symbolToken,
                'interval': _mapTimeframeToInterval(_timeframe),
                'fromdate': dateFmt.format(fromDate),
                'todate': dateFmt.format(now),
              }),
            )
            .timeout(const Duration(seconds: 4));

        if (response.statusCode == 200) {
          final decoded = jsonDecode(response.body);
          if (decoded is List && decoded.isNotEmpty) {
            final List<ChartCandle> parsed = [];
            for (final item in decoded) {
              if (item is List && item.length >= 6) {
                DateTime ts = DateTime.tryParse(item[0].toString()) ?? DateTime.now();
                parsed.add(
                  ChartCandle(
                    timestamp: ts,
                    open: (item[1] as num).toDouble(),
                    high: (item[2] as num).toDouble(),
                    low: (item[3] as num).toDouble(),
                    close: (item[4] as num).toDouble(),
                    volume: (item[5] as num).toInt(),
                  ),
                );
              }
            }
            if (parsed.length >= 10) {
              _candles = parsed;
              _currentLtp = parsed.last.close;
              backendSuccess = true;
            }
          }
        }
      } catch (_) {
        backendSuccess = false;
      }
    }

    if (!backendSuccess) {
      _candles = _generateRealisticCandles(base, _timeframe);
      _currentLtp = _candles.last.close;
    }

    if (mounted) {
      setState(() {
        _isLoading = false;
        _lastFetchTime = DateTime.now();
        _tvViewNonce++;
      });
    }
  }

  String _mapToTradingViewWidgetSymbol() {
    final clean = _selectedInstrument.name.replaceAll(' ', '').toUpperCase();
    switch (clean) {
      case 'NIFTY50':
        return 'NSE:NIFTYBEES';
      case 'BANKNIFTY':
        return 'NSE:BANKBEES';
      case 'FINNIFTY':
        return 'NSE:NIFTYBEES';
      case 'SENSEX':
        return 'BSE:SENSEX';
      case 'TMPV':
      case 'TATAMOTORS':
        return 'NSE:TATAMOTORS';
      case 'ETERNAL':
      case 'ZOMATO':
        return 'NSE:ETERNAL';
      default:
        return 'NSE:$clean';
    }
  }

  String _mapToTradingViewInterval() {
    switch (_timeframe) {
      case '5m':
        return '5';
      case '15m':
        return '15';
      case '1h':
        return '60';
      case '1D':
      default:
        return 'D';
    }
  }

  String _mapToTradingViewStyle() {
    switch (_chartType) {
      case 'Line':
        return '2';
      case 'Area':
        return '3';
      case 'Candles':
      default:
        return '1';
    }
  }

  String _buildTradingViewProHtml() {
    final tvSym = _mapToTradingViewWidgetSymbol();
    final tvInterval = _mapToTradingViewInterval();
    final tvStyle = _mapToTradingViewStyle();
    final tvTheme = _tvDarkTheme ? 'dark' : 'light';
    final bgHex = _tvDarkTheme ? '#131722' : '#ffffff';
    final gridHex = _tvDarkTheme ? 'rgba(42, 46, 57, 0.35)' : 'rgba(240, 243, 250, 0.8)';
    final studies = <String>[
      if (_showEma) 'MASimple@tv-basicstudies',
      'RSI@tv-basicstudies',
    ];

    return '''
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<style>
  html, body, #tv_container, #tv_widget { margin:0; padding:0; width:100%; height:100%; overflow:hidden; background:$bgHex; }
  #tv_fallback { display:none; color:${_tvDarkTheme ? '#d1d4dc' : '#1e293b'}; font-family:-apple-system,BlinkMacSystemFont,Roboto,sans-serif; text-align:center; padding-top:120px; font-size:14px; font-weight:600; }
</style>
</head>
<body>
<div id="tv_container">
  <div id="tv_widget"></div>
  <div id="tv_fallback">Unable to load TradingView CDN — switch to "Spot Live" or "Canvas" in the toolbar above.</div>
</div>
<script type="text/javascript" src="https://s3.tradingview.com/tv.js"></script>
<script type="text/javascript">
  (function() {
    if (typeof TradingView === 'undefined') {
      document.getElementById('tv_fallback').style.display = 'block';
      return;
    }
    new TradingView.widget({
      autosize: true,
      symbol: ${jsonEncode(tvSym)},
      interval: ${jsonEncode(tvInterval)},
      timezone: "Asia/Kolkata",
      theme: ${jsonEncode(tvTheme)},
      style: ${jsonEncode(tvStyle)},
      locale: "in",
      toolbar_bg: ${jsonEncode(bgHex)},
      gridColor: ${jsonEncode(gridHex)},
      enable_publishing: false,
      allow_symbol_change: true,
      hide_top_toolbar: false,
      hide_side_toolbar: false,
      withdateranges: true,
      details: false,
      hotlist: false,
      calendar: false,
      save_image: true,
      show_popup_button: true,
      popup_width: "1200",
      popup_height: "750",
      studies: ${jsonEncode(studies)},
      container_id: "tv_widget"
    });
  })();
</script>
</body>
</html>
''';
  }

  Map<String, dynamic> _computeSeriesPayload(List<ChartCandle> source) {
    // Prepare strictly ascending unique timestamps shifted to IST (+05:30) for chart axis
    final Map<int, Map<String, dynamic>> dedup = {};
    for (final c in source) {
      final tSec = (c.timestamp.millisecondsSinceEpoch ~/ 1000) + 19800;
      dedup[tSec] = {
        'time': tSec,
        'open': c.open,
        'high': c.high,
        'low': c.low,
        'close': c.close,
        'volume': c.volume,
      };
    }
    final sortedTimes = dedup.keys.toList()..sort();
    final candleData = <Map<String, dynamic>>[];
    final lineData = <Map<String, dynamic>>[];
    final volData = <Map<String, dynamic>>[];
    final ema9Data = <Map<String, dynamic>>[];
    final emaData = <Map<String, dynamic>>[];
    final ema50Data = <Map<String, dynamic>>[];
    final vwapData = <Map<String, dynamic>>[];
    final rsiData = <Map<String, dynamic>>[];
    final bbUpperData = <Map<String, dynamic>>[];
    final bbLowerData = <Map<String, dynamic>>[];
    final sma20Data = <Map<String, dynamic>>[];
    final sma50Data = <Map<String, dynamic>>[];
    final sma200Data = <Map<String, dynamic>>[];
    final donchianUpData = <Map<String, dynamic>>[];
    final donchianLoData = <Map<String, dynamic>>[];
    final supertrendUpData = <Map<String, dynamic>>[];
    final supertrendDownData = <Map<String, dynamic>>[];
    final macdLineData = <Map<String, dynamic>>[];
    final macdSignalData = <Map<String, dynamic>>[];
    final macdHistData = <Map<String, dynamic>>[];
    final markers = <Map<String, dynamic>>[];

    double ema9 = 0.0;
    double ema = 0.0;
    double ema50 = 0.0;
    double ema12 = 0.0;
    double ema26 = 0.0;
    double macdSig = 0.0;
    final k9 = 2.0 / (_emaFastLen + 1.0);
    final k = 2.0 / (_emaSlowLen + 1.0);
    final k50 = 2.0 / (_ema50Len + 1.0);
    const k12 = 2.0 / 13.0;
    const k26 = 2.0 / 27.0;
    const kSig = 2.0 / 10.0;
    double cumPv = 0.0;
    double cumVol = 0.0;
    int lastSessionDay = -1;
    double avgGain = 0.0;
    double avgLoss = 0.0;
    double atr = 0.0;
    double prevUpperBand = 0.0;
    double prevLowerBand = 0.0;
    double prevSt = 0.0;
    bool stBullish = true;
    int prevEmaCross = 0;

    final closes = <double>[];
    final highs = <double>[];
    final lows = <double>[];
    final opens = <double>[];

    for (int i = 0; i < sortedTimes.length; i++) {
      final t = sortedTimes[i];
      final m = dedup[t]!;
      final o = (m['open'] as num).toDouble();
      final h = (m['high'] as num).toDouble();
      final l = (m['low'] as num).toDouble();
      final cl = (m['close'] as num).toDouble();
      final v = (m['volume'] as num).toDouble();
      closes.add(cl);
      highs.add(h);
      lows.add(l);
      opens.add(o);

      candleData.add({'time': t, 'open': o, 'high': h, 'low': l, 'close': cl});
      lineData.add({'time': t, 'value': cl});
      volData.add({
        'time': t,
        'value': v,
        'color': cl >= o ? 'rgba(38, 166, 154, 0.45)' : 'rgba(239, 83, 80, 0.45)',
      });
      final prevEma9 = ema9;
      final prevEma20 = ema;
      ema9 = i == 0 ? cl : (cl * k9) + (ema9 * (1 - k9));
      ema = i == 0 ? cl : (cl * k) + (ema * (1 - k));
      ema50 = i == 0 ? cl : (cl * k50) + (ema50 * (1 - k50));
      ema9Data.add({'time': t, 'value': double.parse(ema9.toStringAsFixed(2))});
      emaData.add({'time': t, 'value': double.parse(ema.toStringAsFixed(2))});
      ema50Data.add({'time': t, 'value': double.parse(ema50.toStringAsFixed(2))});

      // EMA Fast/Slow Crossover Strategy markers
      if (_strategyEmaCross && !_hiddenBuiltIns.contains('strat_ema') && i > 5) {
        final bullishCross = prevEma9 <= prevEma20 && ema9 > ema;
        final bearishCross = prevEma9 >= prevEma20 && ema9 < ema;
        if (bullishCross && prevEmaCross != 1) {
          prevEmaCross = 1;
          markers.add({'time': t, 'position': 'belowBar', 'color': '#089981', 'shape': 'arrowUp', 'text': 'BUY'});
        } else if (bearishCross && prevEmaCross != -1) {
          prevEmaCross = -1;
          markers.add({'time': t, 'position': 'aboveBar', 'color': '#f23645', 'shape': 'arrowDown', 'text': 'SELL'});
        }
      }

      // MACD (12, 26, 9)
      ema12 = i == 0 ? cl : (cl * k12) + (ema12 * (1 - k12));
      ema26 = i == 0 ? cl : (cl * k26) + (ema26 * (1 - k26));
      final macdVal = ema12 - ema26;
      macdSig = i == 0 ? macdVal : (macdVal * kSig) + (macdSig * (1 - kSig));
      final histVal = macdVal - macdSig;
      macdLineData.add({'time': t, 'value': double.parse(macdVal.toStringAsFixed(2))});
      macdSignalData.add({'time': t, 'value': double.parse(macdSig.toStringAsFixed(2))});
      macdHistData.add({
        'time': t,
        'value': double.parse(histVal.toStringAsFixed(2)),
        'color': histVal >= 0 ? 'rgba(8, 153, 129, 0.72)' : 'rgba(242, 54, 69, 0.72)',
      });

      // Reset VWAP on each new IST trading day (or rolling for 1D)
      final dayKey = t ~/ 86400;
      if (_timeframe != '1D' && dayKey != lastSessionDay) {
        cumPv = 0.0;
        cumVol = 0.0;
        lastSessionDay = dayKey;
      }
      final typical = (h + l + cl) / 3.0;
      final effVol = v > 0 ? v : 1.0;
      cumPv += typical * effVol;
      cumVol += effVol;
      vwapData.add({'time': t, 'value': double.parse((cumPv / cumVol).toStringAsFixed(2))});

      // RSI(14)
      if (i > 0) {
        final prevCl = closes[i - 1];
        final diff = cl - prevCl;
        final gain = diff > 0 ? diff : 0.0;
        final loss = diff < 0 ? -diff : 0.0;
        if (i <= 14) {
          avgGain += gain / 14.0;
          avgLoss += loss / 14.0;
        } else {
          avgGain = ((avgGain * 13.0) + gain) / 14.0;
          avgLoss = ((avgLoss * 13.0) + loss) / 14.0;
        }
        final rsiVal = avgLoss == 0 ? 100.0 : 100.0 - (100.0 / (1.0 + (avgGain / avgLoss)));
        if (i >= 14) {
          rsiData.add({'time': t, 'value': double.parse(rsiVal.toStringAsFixed(2))});
        }
      }

      // SMA(20), SMA(50), SMA(200) & Bollinger Bands(20,2)
      double smaOf(int period) {
        final start = i >= period - 1 ? i - (period - 1) : 0;
        double s = 0.0;
        for (int w = start; w <= i; w++) {
          s += closes[w];
        }
        return s / (i - start + 1);
      }

      final sma20 = smaOf(_smaFastLen);
      final sma50 = smaOf(_smaSlowLen);
      final sma200 = smaOf(200);
      sma20Data.add({'time': t, 'value': double.parse(sma20.toStringAsFixed(2))});
      sma50Data.add({'time': t, 'value': double.parse(sma50.toStringAsFixed(2))});
      sma200Data.add({'time': t, 'value': double.parse(sma200.toStringAsFixed(2))});

      final bbMid = smaOf(_bbLen);
      final startWin = i >= _bbLen - 1 ? i - (_bbLen - 1) : 0;
      double sqDiff = 0.0;
      final winCount = i - startWin + 1;
      for (int w = startWin; w <= i; w++) {
        final d = closes[w] - bbMid;
        sqDiff += d * d;
      }
      final stdDev = math.sqrt(sqDiff / winCount);
      bbUpperData.add({'time': t, 'value': double.parse((bbMid + _bbMult * stdDev).toStringAsFixed(2))});
      bbLowerData.add({'time': t, 'value': double.parse((bbMid - _bbMult * stdDev).toStringAsFixed(2))});

      // Donchian Channel
      final donStart = i >= _donLen - 1 ? i - (_donLen - 1) : 0;
      double hi20 = h;
      double lo20 = l;
      for (int w = donStart; w <= i; w++) {
        if (highs[w] > hi20) hi20 = highs[w];
        if (lows[w] < lo20) lo20 = lows[w];
      }
      donchianUpData.add({'time': t, 'value': double.parse(hi20.toStringAsFixed(2))});
      donchianLoData.add({'time': t, 'value': double.parse(lo20.toStringAsFixed(2))});

      // Supertrend
      final tr = i == 0
          ? (h - l)
          : math.max(h - l, math.max((h - closes[i - 1]).abs(), (l - closes[i - 1]).abs()));
      atr = i == 0 ? tr : ((atr * (_stLen - 1)) + tr) / _stLen;
      final hl2 = (h + l) / 2.0;
      double upperBand = hl2 + (_stMult * atr);
      double lowerBand = hl2 - (_stMult * atr);
      if (i > 0) {
        if (upperBand < prevUpperBand || closes[i - 1] > prevUpperBand) {
          upperBand = upperBand;
        } else {
          upperBand = prevUpperBand;
        }
        if (lowerBand > prevLowerBand || closes[i - 1] < prevLowerBand) {
          lowerBand = lowerBand;
        } else {
          lowerBand = prevLowerBand;
        }
        final wasBullish = stBullish;
        if (prevSt == prevUpperBand) {
          stBullish = cl > upperBand;
        } else {
          stBullish = cl >= lowerBand;
        }
        if (_strategySupertrend && !_hiddenBuiltIns.contains('strat_st') && wasBullish != stBullish && i > _stLen) {
          markers.add({
            'time': t,
            'position': stBullish ? 'belowBar' : 'aboveBar',
            'color': stBullish ? '#089981' : '#f23645',
            'shape': stBullish ? 'arrowUp' : 'arrowDown',
            'text': stBullish ? 'BUY' : 'SELL',
          });
        }
      }
      final stVal = stBullish ? lowerBand : upperBand;
      prevUpperBand = upperBand;
      prevLowerBand = lowerBand;
      prevSt = stVal;
      if (stBullish) {
        supertrendUpData.add({'time': t, 'value': double.parse(stVal.toStringAsFixed(2))});
      } else {
        supertrendDownData.add({'time': t, 'value': double.parse(stVal.toStringAsFixed(2))});
      }

      // Candlestick Patterns detection (Hammer, Shooting Star, Engulfing)
      if (_showPatterns && !_hiddenBuiltIns.contains('patterns') && i > 2) {
        final body = (cl - o).abs();
        final range = math.max(0.01, h - l);
        final lowerWick = math.min(o, cl) - l;
        final upperWick = h - math.max(o, cl);
        final prevO = opens[i - 1];
        final prevC = closes[i - 1];
        if (prevC < prevO && cl > o && cl >= prevO && o <= prevC && body > (prevO - prevC)) {
          markers.add({'time': t, 'position': 'belowBar', 'color': '#2563eb', 'shape': 'circle', 'text': 'Bull Engulf'});
        } else if (prevC > prevO && cl < o && o >= prevC && cl <= prevO && body > (prevC - prevO)) {
          markers.add({'time': t, 'position': 'aboveBar', 'color': '#dc2626', 'shape': 'circle', 'text': 'Bear Engulf'});
        } else if (lowerWick > body * 2.2 && upperWick < body * 0.45 && range > 0) {
          markers.add({'time': t, 'position': 'belowBar', 'color': '#059669', 'shape': 'arrowUp', 'text': 'Hammer'});
        } else if (upperWick > body * 2.2 && lowerWick < body * 0.45 && range > 0) {
          markers.add({'time': t, 'position': 'aboveBar', 'color': '#ea580c', 'shape': 'arrowDown', 'text': 'Shooting Star'});
        }
      }
    }

    // Pivot Levels (Classic CPR from prior session or recent range)
    final pivotLevels = <Map<String, dynamic>>[];
    if (_showPivots && !_hiddenBuiltIns.contains('pivots') && sortedTimes.isNotEmpty) {
      final sliceStart = math.max(0, sortedTimes.length - 40);
      double pHigh = highs[sliceStart];
      double pLow = lows[sliceStart];
      final pClose = closes.last;
      for (int i = sliceStart; i < sortedTimes.length - 1; i++) {
        if (highs[i] > pHigh) pHigh = highs[i];
        if (lows[i] < pLow) pLow = lows[i];
      }
      final pp = (pHigh + pLow + pClose) / 3.0;
      final r1 = (2 * pp) - pLow;
      final s1 = (2 * pp) - pHigh;
      pivotLevels.addAll([
        {'price': double.parse(r1.toStringAsFixed(2)), 'title': 'R1', 'color': '#ef4444'},
        {'price': double.parse(pp.toStringAsFixed(2)), 'title': 'CPR Pivot', 'color': '#f59e0b'},
        {'price': double.parse(s1.toStringAsFixed(2)), 'title': 'S1', 'color': '#10b981'},
      ]);
    }

    // Option Chain / Round-Number OI Call & Put Walls
    final oiLevels = <Map<String, dynamic>>[];
    if (_showOiLevels && !_hiddenBuiltIns.contains('oi') && closes.isNotEmpty) {
      final px = closes.last;
      final step = px > 15000 ? 100.0 : (px > 3000 ? 50.0 : 20.0);
      final callWall = ((px / step).ceil() * step) + step;
      final putWall = ((px / step).floor() * step) - step;
      oiLevels.addAll([
        {'price': callWall, 'title': 'Max Call OI', 'color': '#dc2626'},
        {'price': putWall, 'title': 'Max Put OI', 'color': '#059669'},
      ]);
    }

    // Compute custom / imported outside scripts (REAL PineScriptInterpreter) + activated Marketplace items
    final customOverlays = <Map<String, dynamic>>[];
    final customSubPanePlots = <Map<String, dynamic>>[];
    final customHLines = <double>[];

    for (final script in _importedScripts.where((s) => s.enabled && !s.hidden)) {
      final execRes = PineScriptInterpreter.execute(
        code: script.rawCode,
        candles: candleData,
        fallbackName: script.name,
        fallbackPlotKind: script.plotKind,
        fallbackPeriod: script.period,
        defaultColorHex: script.colorHex,
      );
      for (final op in execRes.overlayPlots) {
        customOverlays.add({
          'id': '${script.id}_${op.id}',
          'name': op.title,
          'color': op.colorHex,
          'lineWidth': op.lineWidth,
          'points': op.points,
        });
      }
      for (final sp in execRes.subPanePlots) {
        customSubPanePlots.add({
          'id': '${script.id}_${sp.id}',
          'name': sp.title,
          'color': sp.colorHex,
          'lineWidth': sp.lineWidth,
          'points': sp.points,
        });
      }
      customHLines.addAll(execRes.horizontalLines);
      markers.addAll(execRes.markers);
    }

    for (final script in _activeMarketplaceScripts.where((s) => s.enabled && !s.hidden)) {
      if (script.plotKind == 'rsi') {
        final rsiRes = PineScriptInterpreter.execute(
          code: 'indicator("${script.name}", overlay=false)\nplot(ta.rsi(close, ${script.period}), title="RSI(${script.period})", color=${script.colorHex})',
          candles: candleData,
          fallbackName: script.name,
          defaultColorHex: script.colorHex,
        );
        for (final sp in rsiRes.subPanePlots) {
          customSubPanePlots.add({
            'id': '${script.id}_${sp.id}',
            'name': sp.title,
            'color': sp.colorHex,
            'lineWidth': sp.lineWidth,
            'points': sp.points,
          });
        }
        continue;
      } else if (script.plotKind == 'macd') {
        final macdRes = PineScriptInterpreter.execute(
          code: 'indicator("${script.name}", overlay=false)\n[ml, sl, hist] = ta.macd(close, 12, 26, 9)\nplot(ml, title="MACD", color=${script.colorHex})\nplot(sl, title="Signal", color=#f59e0b)',
          candles: candleData,
          fallbackName: script.name,
          defaultColorHex: script.colorHex,
        );
        for (final sp in macdRes.subPanePlots) {
          customSubPanePlots.add({
            'id': '${script.id}_${sp.id}',
            'name': sp.title,
            'color': sp.colorHex,
            'lineWidth': sp.lineWidth,
            'points': sp.points,
          });
        }
        continue;
      } else if (script.plotKind == 'bb') {
        final bbRes = PineScriptInterpreter.execute(
          code: 'indicator("${script.name}", overlay=true)\n[bm, bu, bl] = ta.bb(close, ${script.period}, ${script.multiplier})\nplot(bu, title="${script.name} Upper", color=${script.colorHex})\nplot(bl, title="${script.name} Lower", color=${script.colorHex})',
          candles: candleData,
          fallbackName: script.name,
          defaultColorHex: script.colorHex,
        );
        for (final op in bbRes.overlayPlots) {
          customOverlays.add({
            'id': '${script.id}_${op.id}',
            'name': op.title,
            'color': op.colorHex,
            'lineWidth': op.lineWidth,
            'points': op.points,
          });
        }
        continue;
      } else if (script.plotKind == 'supertrend') {
        final stRes = PineScriptInterpreter.execute(
          code: 'indicator("${script.name}", overlay=true)\n[stLine, stDir] = ta.supertrend(${script.multiplier}, ${script.period})\nplot(stLine, title="${script.name}", color=stDir < 0 ? color.green : color.red)\nplotshape(stDir < 0 and stDir[1] > 0, title="BUY", location=location.belowbar, color=color.green)\nplotshape(stDir > 0 and stDir[1] < 0, title="SELL", location=location.abovebar, color=color.red)',
          candles: candleData,
          fallbackName: script.name,
          defaultColorHex: script.colorHex,
        );
        for (final op in stRes.overlayPlots) {
          customOverlays.add({
            'id': '${script.id}_${op.id}',
            'name': op.title,
            'color': op.colorHex,
            'lineWidth': op.lineWidth,
            'points': op.points,
          });
        }
        markers.addAll(stRes.markers);
        continue;
      }

      final pts = <Map<String, dynamic>>[];
      if (script.plotKind == 'vwap') {
        pts.addAll(vwapData);
      } else if (script.plotKind == 'sma') {
        for (int i = 0; i < sortedTimes.length; i++) {
          final start = i >= script.period - 1 ? i - (script.period - 1) : 0;
          double sum = 0.0;
          for (int w = start; w <= i; w++) {
            sum += closes[w];
          }
          pts.add({'time': sortedTimes[i], 'value': double.parse((sum / (i - start + 1)).toStringAsFixed(2))});
        }
      } else if (script.plotKind == 'double_candle') {
        final kFast = 2.0 / 10.0;
        final kSlow = 2.0 / (script.period + 1.0);
        double eFast = 0.0, eSlow = 0.0;
        String lastDir = '';
        for (int i = 0; i < sortedTimes.length; i++) {
          eFast = i == 0 ? closes[i] : (closes[i] * kFast) + (eFast * (1 - kFast));
          eSlow = i == 0 ? closes[i] : (closes[i] * kSlow) + (eSlow * (1 - kSlow));
          pts.add({'time': sortedTimes[i], 'value': double.parse(eSlow.toStringAsFixed(2))});
          if (i >= math.max(2, script.period)) {
            final bool prevGreen = closes[i - 1] > opens[i - 1];
            final bool curGreen = closes[i] > opens[i];
            final bool higherGreen = prevGreen && curGreen && closes[i] > closes[i - 1] && highs[i] > highs[i - 1];
            final bool prevRed = closes[i - 1] < opens[i - 1];
            final bool curRed = closes[i] < opens[i];
            final bool lowerRed = prevRed && curRed && closes[i] < closes[i - 1] && lows[i] < lows[i - 1];
            if (higherGreen && closes[i] >= eSlow && eFast >= eSlow && lastDir != 'BUY') {
              lastDir = 'BUY';
              markers.add({
                'time': sortedTimes[i],
                'position': 'belowBar',
                'color': '#00C853',
                'shape': 'arrowUp',
                'size': 2,
                'text': 'BUY',
              });
            } else if (lowerRed && closes[i] <= eSlow && eFast <= eSlow && lastDir != 'SELL') {
              lastDir = 'SELL';
              markers.add({
                'time': sortedTimes[i],
                'position': 'aboveBar',
                'color': '#FF1744',
                'shape': 'arrowDown',
                'size': 2,
                'text': 'SELL',
              });
            }
          }
        }
      } else {
        final kCust = 2.0 / (script.period + 1.0);
        double ev = 0.0;
        int prevSide = 0;
        for (int i = 0; i < sortedTimes.length; i++) {
          ev = i == 0 ? closes[i] : (closes[i] * kCust) + (ev * (1 - kCust));
          pts.add({'time': sortedTimes[i], 'value': double.parse(ev.toStringAsFixed(2))});
          if (script.plotKind == 'strategy_ema' && i > script.period) {
            final side = closes[i] > ev ? 1 : -1;
            if (prevSide != 0 && side != prevSide) {
              final isBuySig = side == 1;
              markers.add({
                'time': sortedTimes[i],
                'position': isBuySig ? 'belowBar' : 'aboveBar',
                'color': isBuySig ? '#00C853' : '#FF1744',
                'shape': isBuySig ? 'arrowUp' : 'arrowDown',
                'size': 2,
                'text': isBuySig ? 'BUY' : 'SELL',
              });
            }
            prevSide = side;
          }
        }
      }
      customOverlays.add({
        'id': script.id,
        'name': script.name,
        'color': script.colorHex,
        'points': pts,
      });
    }

    // De-clutter candle markers, enforce green BUY / red SELL bold highlight, and cap dense labels
    markers.sort((a, b) => (a['time'] as int).compareTo(b['time'] as int));
    final cleanMarkers = <Map<String, dynamic>>[];
    final seenSlots = <String>{};
    for (final m in markers) {
      final key = '${m['time']}_${m['position']}';
      if (seenSlots.contains(key)) continue;
      seenSlots.add(key);
      final rawTxt = (m['text'] ?? '').toString().trim();
      final upperTxt = rawTxt.toUpperCase();
      final isBuy = (m['position'] == 'belowBar') ||
          upperTxt.contains('BUY') ||
          upperTxt.contains('LONG') ||
          upperTxt.contains('BULL') ||
          upperTxt.contains('HAMMER');
      final compactTxt = rawTxt.length > 10
          ? (isBuy ? 'BUY' : 'SELL')
          : rawTxt;
      cleanMarkers.add({
        ...m,
        'color': isBuy ? '#00C853' : '#FF1744',
        'size': 2,
        'text': compactTxt.isEmpty ? (isBuy ? 'BUY' : 'SELL') : compactTxt,
      });
    }
    final visibleMarkers = cleanMarkers.length > 42
        ? cleanMarkers.sublist(cleanMarkers.length - 42)
        : cleanMarkers;

    return {
      'candles': candleData,
      'lines': lineData,
      'vols': volData,
      'ema9': ema9Data,
      'emas': emaData,
      'ema50': ema50Data,
      'sma20': sma20Data,
      'sma50': sma50Data,
      'sma200': sma200Data,
      'vwap': vwapData,
      'rsi': rsiData,
      'bbUp': bbUpperData,
      'bbLo': bbLowerData,
      'donUp': donchianUpData,
      'donLo': donchianLoData,
      'stUp': supertrendUpData,
      'stDown': supertrendDownData,
      'macdLine': macdLineData,
      'macdSignal': macdSignalData,
      'macdHist': macdHistData,
      'markers': visibleMarkers,
      'pivots': pivotLevels,
      'oiLevels': oiLevels,
      'customOverlays': customOverlays,
      'customSubPanePlots': customSubPanePlots,
      'customHLines': customHLines,
    };
  }

  String _buildTradingViewHtml() {
    final series = _computeSeriesPayload(_candles);
    final candleData = series['candles']!;
    final lineData = series['lines']!;
    final volData = series['vols']!;
    final ema9Data = series['ema9']!;
    final emaData = series['emas']!;
    final ema50Data = series['ema50']!;
    final sma20Data = series['sma20']!;
    final sma50Data = series['sma50']!;
    final sma200Data = series['sma200']!;
    final vwapData = series['vwap']!;
    final rsiData = series['rsi']!;
    final bbUpperData = series['bbUp']!;
    final bbLowerData = series['bbLo']!;
    final donUpData = series['donUp']!;
    final donLoData = series['donLo']!;
    final stUpData = series['stUp']!;
    final stDownData = series['stDown']!;
    final macdLineData = series['macdLine']!;
    final macdSignalData = series['macdSignal']!;
    final macdHistData = series['macdHist']!;
    final markersData = series['markers']!;
    final pivotsData = series['pivots']!;
    final oiLevelsData = series['oiLevels']!;
    final customOverlaysData = series['customOverlays']!;
    final customSubPanePlotsData = (series['customSubPanePlots'] as List?) ?? const [];
    final customHLinesData = (series['customHLines'] as List?) ?? const [];
    final savedDrawingsData = _loadSavedDrawingsFor(_selectedInstrument.tradingSymbol);
    final hasCustomSubPane = customSubPanePlotsData.isNotEmpty;
    final dark = _tvDarkTheme;
    final bgHex = dark ? '#131722' : '#ffffff';
    final panelHex = dark ? '#1e222d' : '#f8fafc';
    final textHex = dark ? '#d1d4dc' : '#131722';
    final subHex = dark ? '#787b86' : '#64748b';
    final gridHex = dark ? 'rgba(42, 46, 57, 0.55)' : 'rgba(197, 203, 206, 0.4)';
    final borderHex = dark ? '#2a2e39' : '#e0e3eb';
    final legendBg = dark ? 'rgba(19, 23, 34, 0.88)' : 'rgba(255, 255, 255, 0.92)';

    final indRowsHtml = _buildVerticalIndicatorRowsHtml(dark: dark, textHex: textHex, subHex: subHex);
    double periodHigh = 0.0;
    double periodLow = 0.0;
    if (_candles.isNotEmpty) {
      periodHigh = _candles.map((c) => c.high).reduce(math.max);
      periodLow = _candles.map((c) => c.low).reduce(math.min);
    }

    return '''
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<style>
  html, body { margin:0; padding:0; width:100%; height:100%; overflow:hidden; background:$bgHex; font-family:-apple-system,BlinkMacSystemFont,"Trebuchet MS",Roboto,Ubuntu,sans-serif; user-select:none; }
  #tv-shell { display:flex; width:100%; height:100%; }
  #tv-draw-bar {
    width:44px; min-width:44px; height:100%; background:$panelHex; border-right:1px solid $borderHex;
    display:flex; flex-direction:column; align-items:center; padding:6px 0; gap:4px; z-index:30; overflow-y:auto; scrollbar-width:none;
  }
  #tv-draw-bar::-webkit-scrollbar { display:none; }
  .draw-btn {
    width:32px; height:30px; border-radius:6px; border:1px solid transparent; background:transparent;
    color:$textHex; cursor:pointer; display:flex; align-items:center; justify-content:center; font-size:14px; font-weight:700;
    transition:all 0.15s; flex-shrink:0;
  }
  .draw-btn:hover { background:${dark ? '#2a2e39' : '#e2e8f0'}; }
  .draw-btn.active { background:#2962FF; color:#ffffff; border-color:#2962FF; }
  .draw-sep { width:24px; height:1px; background:$borderHex; margin:2px 0; flex-shrink:0; }
  #tv-tools-toggle { display:none; }
  @media (max-width: 600px) {
    #tv-draw-bar { display:none; width:38px; min-width:38px; }
    #tv-shell.show-draw-tools #tv-draw-bar { display:flex; }
    #tv-tools-toggle { display:inline-block; }
    .tv-order-strip { display:none !important; }
    #tv-legend { top:4px !important; left:6px !important; right:58px !important; font-size:10.5px !important; gap:3px !important; }
    .tv-leg-row { padding:3px 7px !important; gap:6px !important; font-size:10.5px !important; }
    .tv-ind-row { font-size:10.5px !important; padding:2px 6px !important; gap:5px !important; }
    .tv-ind-name { max-width:155px !important; }
    #py-brand-badge { bottom:24px !important; left:6px !important; padding:2px 7px 2px 5px !important; }
    #py-brand-badge span { font-size:11px !important; }
    #py-brand-badge svg { width:14px !important; height:14px !important; }
    #tv-bottom-bar { height:28px !important; min-height:28px !important; padding:0 88px 0 6px !important; font-size:10px !important; overflow-x:auto; scrollbar-width:none; }
    #tv-bottom-bar::-webkit-scrollbar { display:none; }
    .tv-b-btn { padding:2px 5px !important; font-size:10px !important; }
    #ist-clock { display:none !important; }
  }
  #tv-main-col { flex:1; display:flex; flex-direction:column; height:100%; overflow:hidden; min-width:0; }
  #tv-wrap { position:relative; flex:1; overflow:hidden; min-height:160px; }
  #tv-chart { width:100%; height:100%; }
  #tv-draw-canvas { position:absolute; inset:0; z-index:15; pointer-events:none; }
  #tv-draw-canvas.drawing { pointer-events:auto; cursor:crosshair; }
  #tv-draw-canvas.editing { pointer-events:auto; cursor:move; }
  #tv-draw-canvas.erasing { pointer-events:auto; cursor:not-allowed; }
  #tv-sel-bar {
    position:absolute; bottom:40px; left:50%; transform:translateX(-50%); z-index:35;
    display:none; align-items:center; gap:6px; padding:5px 10px; border-radius:8px;
    background:${dark ? 'rgba(30,34,45,0.96)' : 'rgba(255,255,255,0.96)'};
    border:1px solid #2962FF; box-shadow:0 6px 18px rgba(0,0,0,0.22);
    color:$textHex; font-size:11.5px; font-weight:700; pointer-events:auto;
  }
  .sel-pill-btn {
    border:none; border-radius:5px; padding:3px 8px; font-size:11px; font-weight:700;
    cursor:pointer; display:inline-flex; align-items:center; gap:4px;
  }
  .sel-pill-edit { background:rgba(37,99,235,0.34); color:#93c5fd; border:1.5px solid #3b82f6; box-shadow:0 0 10px rgba(59,130,246,0.3); }
  .sel-pill-erase { background:rgba(220,38,38,0.34); color:#fca5a5; border:1.5px solid #ef4444; box-shadow:0 0 10px rgba(239,68,68,0.3); }
  .sel-pill-save { background:rgba(5,150,105,0.36); color:#6ee7b7; border:1.5px solid #10b981; box-shadow:0 0 10px rgba(16,185,129,0.32); }
  .sel-pill-close { background:transparent; color:$subHex; padding:3px 5px; }
  .draw-btn-hi-edit { background:rgba(37,99,235,0.26) !important; border:1.5px solid #3b82f6 !important; color:#60a5fa !important; box-shadow:0 0 8px rgba(59,130,246,0.28); }
  .draw-btn-hi-erase { background:rgba(220,38,38,0.24) !important; border:1.5px solid #ef4444 !important; color:#f87171 !important; box-shadow:0 0 8px rgba(239,68,68,0.26); }
  .draw-btn-hi-save { background:rgba(5,150,105,0.28) !important; border:1.5px solid #10b981 !important; color:#34d399 !important; box-shadow:0 0 8px rgba(16,185,129,0.32); }
  .color-dot-btn {
    width:18px; height:18px; border-radius:50%; border:2px solid #ffffff; cursor:pointer; padding:0;
    box-shadow:0 0 0 1.5px rgba(56,189,248,0.65); flex-shrink:0;
  }
  #tv-action-bar {
    position:absolute; top:10px; right:82px; z-index:36;
    display:flex; align-items:center; gap:6px; padding:5px 10px; border-radius:10px;
    background:${dark ? 'rgba(15,23,42,0.96)' : 'rgba(255,255,255,0.98)'};
    border:1.5px solid ${dark ? '#38bdf8' : '#059669'}; box-shadow:0 6px 18px rgba(0,0,0,0.24);
    pointer-events:auto;
  }
  #tv-color-pop {
    position:absolute; top:52px; right:82px; z-index:38; display:none; align-items:center; gap:6px;
    padding:6px 9px; border-radius:8px;
    background:${dark ? 'rgba(30,34,45,0.98)' : 'rgba(255,255,255,0.98)'};
    border:1px solid #2962FF; box-shadow:0 8px 22px rgba(0,0,0,0.26); pointer-events:auto;
  }
  .swatch-dot {
    width:16px; height:16px; border-radius:50%; border:1.5px solid rgba(255,255,255,0.85); cursor:pointer; padding:0;
  }
  #tv-draw-toast {
    position:absolute; top:14px; left:50%; transform:translateX(-50%); z-index:45;
    display:none; padding:5px 12px; border-radius:999px; background:#059669; color:#ffffff;
    font-size:11.5px; font-weight:800; box-shadow:0 4px 14px rgba(5,150,105,0.35); pointer-events:none;
  }
  #py-center-wm {
    position:absolute; inset:0; display:flex; flex-direction:column; align-items:center; justify-content:center;
    pointer-events:none; z-index:2; opacity:${dark ? '0.055' : '0.065'}; text-align:center;
  }
  #py-center-wm .wm-sym { font-size:38px; font-weight:900; letter-spacing:2px; color:$textHex; }
  #py-center-wm .wm-sub { font-size:13px; font-weight:800; letter-spacing:3px; color:#059669; margin-top:4px; }
  #py-brand-badge {
    position:absolute; bottom:34px; left:12px; z-index:22; pointer-events:none;
    display:flex; align-items:center; gap:7px; padding:4px 10px 4px 7px;
    border-radius:6px; background:${dark ? 'rgba(19, 23, 34, 0.72)' : 'rgba(255, 255, 255, 0.78)'};
  }
  #py-brand-badge svg { width:18px; height:18px; flex-shrink:0; }
  #py-brand-badge span { font-size:14px; font-weight:900; color:$textHex; letter-spacing:-0.2px; }
  #py-fundamentals-card {
    position:absolute; top:50px; right:82px; z-index:21; pointer-events:none;
    display:${_showFundamentals ? 'flex' : 'none'}; gap:12px; align-items:center;
    background:$legendBg; border:1px solid $borderHex; border-radius:6px; padding:5px 10px; font-size:10.5px; color:$textHex;
  }
  #py-fundamentals-card b { font-weight:800; color:#059669; }
  #tv-legend {
    position:absolute; top:8px; left:10px; right:82px; z-index:20;
    color:$textHex; font-size:12px; font-weight:600;
    display:flex; flex-direction:column; gap:5px; align-items:flex-start; pointer-events:none;
  }
  .tv-leg-row {
    display:flex; flex-wrap:wrap; gap:10px; align-items:center;
    background:$legendBg; padding:4px 10px; border-radius:6px;
  }
  #tv-ind-rows {
    display:flex; flex-direction:column; gap:3px; align-items:flex-start; pointer-events:auto; max-width:92%;
  }
  .tv-ind-row {
    display:inline-flex; align-items:center; gap:7px; padding:2px 8px; border-radius:5px;
    background:$legendBg; border:1px solid ${dark ? 'rgba(42,46,57,0.75)' : 'rgba(226,232,240,0.9)'};
    font-size:11.5px; font-weight:600; color:$textHex; max-width:100%;
    transition:border-color 0.12s;
  }
  .tv-ind-row:hover { border-color:#2962FF; }
  .tv-ind-row.is-hidden { opacity:0.5; }
  .tv-ind-row.is-hidden .tv-ind-name { text-decoration:line-through; }
  .tv-ind-dot { width:7px; height:7px; border-radius:50%; flex-shrink:0; }
  .tv-ind-name { white-space:nowrap; overflow:hidden; text-overflow:ellipsis; max-width:260px; }
  .tv-ind-val { font-size:11px; font-weight:700; color:$subHex; }
  .tv-ind-actions { display:inline-flex; align-items:center; gap:2px; margin-left:4px; }
  .tv-ind-btn {
    border:none; background:transparent; color:$subHex; cursor:pointer; font-size:12px;
    width:20px; height:20px; border-radius:4px; display:inline-flex; align-items:center; justify-content:center; padding:0;
  }
  .tv-ind-btn:hover { background:${dark ? '#2a2e39' : '#e2e8f0'}; color:$textHex; }
  .tv-ind-btn.del:hover { color:#ef4444; background:${dark ? 'rgba(239,68,68,0.16)' : 'rgba(239,68,68,0.12)'}; }
  .tv-order-strip {
    display:flex; align-items:center; gap:6px; pointer-events:auto;
  }
  .tv-trade-box {
    display:flex; flex-direction:column; align-items:center; justify-content:center;
    min-width:68px; padding:3px 9px; border-radius:5px; cursor:pointer; background:$bgHex;
    font-weight:800; line-height:1.15; transition:transform 0.1s;
  }
  .tv-trade-box:hover { transform:scale(1.03); }
  .tv-trade-sell { border:1.5px solid #f23645; color:#f23645; }
  .tv-trade-buy { border:1.5px solid #2962ff; color:#2962ff; }
  .tv-trade-box small { font-size:8.5px; letter-spacing:0.4px; }
  .tv-spread { font-size:10px; font-weight:700; color:$subHex; }
  .tag-green { color:#089981; }
  .tag-red { color:#f23645; }
  .tag-ema9 { color:#38bdf8; }
  .tag-ema { color:#f59e0b; }
  .tag-ema50 { color:#a855f7; }
  .tag-vwap { color:#ec4899; }
  .tag-bb { color:#60a5fa; }
  .tag-st { color:#10b981; }
  .tag-sma { color:#f97316; }
  .tag-don { color:#06b6d4; }
  #tv-rsi-wrap, #tv-macd-wrap, #tv-custom-osc-wrap {
    height:112px; min-height:112px; border-top:1px solid $borderHex; position:relative; background:$bgHex;
  }
  #tv-rsi-wrap { display:${(_showRsi && !_hiddenBuiltIns.contains('rsi')) ? 'block' : 'none'}; }
  #tv-macd-wrap { display:${(_showMacd && !_hiddenBuiltIns.contains('macd')) ? 'block' : 'none'}; }
  #tv-custom-osc-wrap { display:${hasCustomSubPane ? 'block' : 'none'}; }
  #tv-rsi-chart, #tv-macd-chart, #tv-custom-osc-chart { width:100%; height:100%; }
  #tv-rsi-label, #tv-macd-label, #tv-custom-osc-label {
    position:absolute; top:4px; left:10px; z-index:20; font-size:10.5px; font-weight:800; color:$subHex; pointer-events:none;
    background:$legendBg; padding:2px 6px; border-radius:4px;
  }
  #tv-bottom-bar {
    height:30px; min-height:30px; background:$bgHex; border-top:1px solid $borderHex;
    display:flex; align-items:center; justify-content:space-between; padding:0 10px; font-size:11px; color:$subHex; z-index:25;
  }
  .tv-b-group { display:flex; align-items:center; gap:4px; }
  .tv-b-btn {
    border:none; background:transparent; color:$textHex; font-size:11px; font-weight:700; cursor:pointer;
    padding:2px 7px; border-radius:4px;
  }
  .tv-b-btn:hover { background:${dark ? '#2a2e39' : '#e2e8f0'}; }
  .tv-b-btn.active { color:#2962FF; background:${dark ? 'rgba(41,98,255,0.16)' : 'rgba(41,98,255,0.12)'}; }
</style>
<script src="https://unpkg.com/lightweight-charts@4.2.0/dist/lightweight-charts.standalone.production.js" onerror="var s=document.createElement('script');s.src='https://cdn.jsdelivr.net/npm/lightweight-charts@4.2.0/dist/lightweight-charts.standalone.production.js';document.head.appendChild(s);"></script>
</head>
<body>
<div id="tv-shell">
  <div id="tv-draw-bar">
    <button class="draw-btn draw-btn-hi-save" id="btn-save-drawings" title="Save Drawings" onclick="saveDrawings(true)">💾</button>
    <button class="draw-btn draw-btn-hi-edit" id="tool-edit" title="Edit / Move Drawn Lines" onclick="setDrawTool('edit')">✎</button>
    <button class="draw-btn draw-btn-hi-erase" id="tool-erase" title="Delete Line (Click any line to delete)" onclick="eraseSelectedOrToggle()">⌫</button>
    <div class="draw-sep"></div>
    <button class="draw-btn active" id="tool-cursor" title="Crosshair, Pan & Drag Lines" onclick="setDrawTool('cursor')">✛</button>
    <button class="draw-btn" id="tool-trend" title="Trend Line" onclick="setDrawTool('trend')">╱</button>
    <button class="draw-btn" id="tool-hline" title="Horizontal Line" onclick="setDrawTool('hline')">―</button>
    <button class="draw-btn" id="tool-vline" title="Vertical Line" onclick="setDrawTool('vline')">│</button>
    <button class="draw-btn" id="tool-fib" title="Fib Retracement (0% - 100%)" onclick="setDrawTool('fib')">𝔽</button>
    <button class="draw-btn" id="tool-long" title="Long Position (Risk:Reward)" onclick="setDrawTool('long')" style="color:#26a69a;">▲</button>
    <button class="draw-btn" id="tool-short" title="Short Position (Risk:Reward)" onclick="setDrawTool('short')" style="color:#ef5350;">▼</button>
    <button class="draw-btn" id="tool-rect" title="Zone / Rectangle" onclick="setDrawTool('rect')">▭</button>
    <button class="draw-btn" id="tool-measure" title="Price Range / Measure (% & ₹)" onclick="setDrawTool('measure')">📏</button>
    <div class="draw-sep"></div>
    <button class="draw-btn" id="btn-color-pick" title="Line Color" onclick="toggleColorPop()"><span id="btn-color-dot" style="width:14px;height:14px;border-radius:50%;background:#38bdf8;border:2px solid #fff;display:inline-block;"></span></button>
    <button class="draw-btn" id="btn-magnet" title="Snap Magnet to OHLC" onclick="toggleMagnet()">🧲</button>
    <button class="draw-btn" title="Undo Last Drawing" onclick="undoDrawing()">↩</button>
    <button class="draw-btn" title="Pan Left (Older)" onclick="panChartBy(-40)">◀</button>
    <button class="draw-btn" title="Zoom In" onclick="zoomChart(0.75)">＋</button>
    <button class="draw-btn" title="Zoom Out" onclick="zoomChart(1.35)">－</button>
    <button class="draw-btn" title="Fit Content" onclick="fitChartView()">⛶</button>
    <button class="draw-btn" title="Jump to Latest Live Bar" onclick="jumpToLatest()">⏭</button>
    <button class="draw-btn" title="Download Chart PNG" onclick="saveChartSnapshot()">📷</button>
    <button class="draw-btn" title="Clear All Drawings" onclick="clearDrawings()" style="margin-top:auto;color:#ef5350;">🗑</button>
  </div>
  <div id="tv-main-col">
    <div id="tv-wrap">
      <div id="py-center-wm">
        <div class="wm-sym">${_selectedInstrument.name} · $_timeframe</div>
        <div class="wm-sub">PANCHAYAGNAM INVESTMENTS</div>
      </div>
      <div id="tv-legend">
        <div class="tv-leg-row">
          <span style="display:inline-flex;align-items:center;gap:5px;font-weight:800;">
            <span style="width:8px;height:8px;border-radius:50%;background:#089981;display:inline-block;"></span>
            ${_selectedInstrument.name} · $_timeframe · ${_selectedInstrument.exchange}
          </span>
          <span id="leg-ohlc">Live Spot Feed</span>
        </div>
        <div class="tv-order-strip">
          <button class="tv-trade-box tv-trade-sell" onclick="placeQuickOrder('SELL')" title="Click to Sell ${_selectedInstrument.name}">
            <span id="leg-sell-px">${_currentLtp.toStringAsFixed(2)}</span>
            <small>SELL</small>
          </button>
          <span class="tv-spread">0.05</span>
          <button class="tv-trade-box tv-trade-buy" onclick="placeQuickOrder('BUY')" title="Click to Buy ${_selectedInstrument.name}">
            <span id="leg-buy-px">${_currentLtp.toStringAsFixed(2)}</span>
            <small>BUY</small>
          </button>
          <span id="leg-vol" style="color:$subHex;margin-left:8px;font-size:11px;font-weight:700;"></span>
        </div>
        <div id="tv-ind-rows">$indRowsHtml</div>
      </div>
      <div id="py-fundamentals-card">
        <span><b>${_selectedInstrument.name}</b> (${_selectedInstrument.instrumentType})</span>
        <span>Range L/H: <b>₹${periodLow.toStringAsFixed(1)}–₹${periodHigh.toStringAsFixed(1)}</b></span>
        <span>Lot: <b>${_selectedInstrument.lotSize}</b></span>
        <span>Chg: <b>${_dayChange >= 0 ? '+' : ''}${_dayChangePct.toStringAsFixed(2)}%</b></span>
      </div>
      <div id="py-brand-badge">
        <svg viewBox="0 0 28 28" fill="none" xmlns="http://www.w3.org/2000/svg">
          <rect width="28" height="28" rx="6" fill="#059669"/>
          <path d="M7 19L12.2 13.4L15.6 16.5L21 9.5" stroke="#FFFFFF" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"/>
          <circle cx="21" cy="9.5" r="2.2" fill="#34D399"/>
        </svg>
        <span>Panchayagnam</span>
      </div>
      <canvas id="tv-draw-canvas"></canvas>
      <div id="tv-draw-toast">✓ Drawings Saved</div>
      <div id="tv-action-bar">
        <button class="sel-pill-btn sel-pill-save" onclick="saveDrawings(true)" title="Save Drawings to Chart">💾 Save</button>
        <button class="sel-pill-btn sel-pill-edit" onclick="setDrawTool(activeTool === 'edit' ? 'cursor' : 'edit')" title="Edit / Move Drawn Lines">✎ Edit</button>
        <button class="sel-pill-btn sel-pill-erase" onclick="eraseSelectedOrToggle()" title="Delete Selected or Click Line to Delete">⌫ Delete</button>
        <button class="color-dot-btn" id="quick-color-dot" style="background:#38bdf8;" onclick="toggleColorPop()" title="Choose Line Color"></button>
      </div>
      <div id="tv-color-pop">
        <span style="font-size:10.5px;font-weight:800;">Line Color:</span>
        <button class="swatch-dot" style="background:#38bdf8;" onclick="setActiveLineColor('#38bdf8')"></button>
        <button class="swatch-dot" style="background:#22c55e;" onclick="setActiveLineColor('#22c55e')"></button>
        <button class="swatch-dot" style="background:#ef4444;" onclick="setActiveLineColor('#ef4444')"></button>
        <button class="swatch-dot" style="background:#f59e0b;" onclick="setActiveLineColor('#f59e0b')"></button>
        <button class="swatch-dot" style="background:#a855f7;" onclick="setActiveLineColor('#a855f7')"></button>
        <button class="swatch-dot" style="background:#ec4899;" onclick="setActiveLineColor('#ec4899')"></button>
        <button class="swatch-dot" style="background:#f97316;" onclick="setActiveLineColor('#f97316')"></button>
        <button class="swatch-dot" style="background:#ffffff;" onclick="setActiveLineColor('#ffffff')"></button>
        <input type="color" id="draw-color-input" value="#38bdf8" oninput="setActiveLineColor(this.value)" title="Pick Any Custom Color" style="width:24px;height:20px;border:none;background:transparent;cursor:pointer;padding:0;">
      </div>
      <div id="tv-sel-bar">
        <span id="tv-sel-label">Line Selected</span>
        <button class="swatch-dot" style="background:#38bdf8;" onclick="setActiveLineColor('#38bdf8')" title="Sky Blue"></button>
        <button class="swatch-dot" style="background:#22c55e;" onclick="setActiveLineColor('#22c55e')" title="Green"></button>
        <button class="swatch-dot" style="background:#ef4444;" onclick="setActiveLineColor('#ef4444')" title="Red"></button>
        <button class="swatch-dot" style="background:#f59e0b;" onclick="setActiveLineColor('#f59e0b')" title="Yellow/Amber"></button>
        <button class="swatch-dot" style="background:#a855f7;" onclick="setActiveLineColor('#a855f7')" title="Purple"></button>
        <input type="color" id="sel-color-input" value="#38bdf8" oninput="setActiveLineColor(this.value)" title="Custom Line Color" style="width:22px;height:18px;border:none;background:transparent;cursor:pointer;padding:0;">
        <button class="sel-pill-btn sel-pill-save" onclick="saveDrawings(true)">💾 Save</button>
        <button class="sel-pill-btn sel-pill-edit" onclick="setDrawTool('edit')" title="Drag endpoints or line to move">✎ Edit</button>
        <button class="sel-pill-btn sel-pill-erase" onclick="deleteSelectedDrawing()">⌫ Delete</button>
        <button class="sel-pill-btn sel-pill-close" onclick="clearSelection()" title="Deselect">✕</button>
      </div>
      <div id="tv-chart"></div>
    </div>
    <div id="tv-rsi-wrap">
      <div id="tv-rsi-label">RSI (14): <span id="leg-rsi">--</span></div>
      <div id="tv-rsi-chart"></div>
    </div>
    <div id="tv-macd-wrap">
      <div id="tv-macd-label">MACD (12, 26, 9): <span id="leg-macd">--</span></div>
      <div id="tv-macd-chart"></div>
    </div>
    <div id="tv-custom-osc-wrap">
      <div id="tv-custom-osc-label">Custom Script Oscillator: <span id="leg-custom-osc">Active</span></div>
      <div id="tv-custom-osc-chart"></div>
    </div>
    <div id="tv-bottom-bar">
      <div class="tv-b-group">
        <button class="tv-b-btn" id="tv-tools-toggle" onclick="document.getElementById('tv-shell').classList.toggle('show-draw-tools')">🛠 Tools</button>
        <button class="tv-b-btn" onclick="selectRangePreset('1D', 60)">1D</button>
        <button class="tv-b-btn" onclick="selectRangePreset('5D', 180)">5D</button>
        <button class="tv-b-btn" onclick="selectRangePreset('1M', 380)">1M</button>
        <button class="tv-b-btn" onclick="selectRangePreset('3M', 720)">3M</button>
        <button class="tv-b-btn" onclick="selectRangePreset('6M', 980)">6M</button>
        <button class="tv-b-btn" onclick="selectRangePreset('1Y', 252)">1Y</button>
        <button class="tv-b-btn" onclick="selectRangePreset('5Y', 1260)">5Y</button>
        <button class="tv-b-btn" onclick="fitChartView()">All</button>
      </div>
      <div class="tv-b-group">
        <button class="tv-b-btn" id="scale-pct" onclick="toggleScaleMode(2)">%</button>
        <button class="tv-b-btn" id="scale-log" onclick="toggleScaleMode(1)">log</button>
        <button class="tv-b-btn active" id="scale-auto" onclick="toggleAutoScale()">auto</button>
        <span style="margin-left:8px;font-weight:700;" id="ist-clock">--:--:-- IST (UTC+5:30)</span>
      </div>
    </div>
  </div>
</div>
<script>
  (function() {
    var wrap = document.getElementById('tv-wrap');
    var container = document.getElementById('tv-chart');
    var canvas = document.getElementById('tv-draw-canvas');
    var ctx = canvas.getContext('2d');
    var legOhlc = document.getElementById('leg-ohlc');
    var legVol = document.getElementById('leg-vol');
    var legEma9 = document.getElementById('leg-ema9');
    var legEma = document.getElementById('leg-ema');
    var legEma50 = document.getElementById('leg-ema50');
    var legVwap = document.getElementById('leg-vwap');
    var legRsi = document.getElementById('leg-rsi');
    if (typeof LightweightCharts === 'undefined') {
      legOhlc.textContent = 'Chart CDN blocked — switch to Canvas mode above';
      return;
    }
    var isCompactChart = window.innerWidth < 600;
    var chart = LightweightCharts.createChart(container, {
      autoSize: true,
      layout: { background: { type: 'solid', color: '$bgHex' }, textColor: '$textHex', fontSize: isCompactChart ? 10 : 12, attributionLogo: false },
      grid: { vertLines: { visible: false }, horzLines: { visible: false } },
      crosshair: { mode: LightweightCharts.CrosshairMode.Normal },
      rightPriceScale: {
        borderColor: '$borderHex',
        autoScale: true,
        scaleMargins: { top: 0.08, bottom: 0.18 },
      },
      timeScale: {
        borderColor: '$borderHex',
        timeVisible: ${_timeframe != '1D'},
        secondsVisible: false,
        rightOffset: isCompactChart ? 4 : 8,
        barSpacing: isCompactChart ? 6 : 9,
        minBarSpacing: 2,
        rightBarStaysOnScroll: true,
        shiftVisibleRangeOnNewBar: false,
      },
      handleScroll: {
        mouseWheel: true,
        pressedMouseMove: true,
        horzTouchDrag: true,
        vertTouchDrag: true,
      },
      handleScale: {
        mouseWheel: true,
        pinch: true,
        axisPressedMouseMove: { time: true, price: true },
        axisDoubleClickReset: true,
      },
      localization: { locale: 'en-IN' }
    });

    var chartType = '$_chartType';
    var candles = ${jsonEncode(candleData)};
    var lines = ${jsonEncode(lineData)};
    var vols = ${jsonEncode(volData)};
    var ema9s = ${jsonEncode(ema9Data)};
    var emas = ${jsonEncode(emaData)};
    var ema50s = ${jsonEncode(ema50Data)};
    var sma20s = ${jsonEncode(sma20Data)};
    var sma50s = ${jsonEncode(sma50Data)};
    var sma200s = ${jsonEncode(sma200Data)};
    var vwaps = ${jsonEncode(vwapData)};
    var rsis = ${jsonEncode(rsiData)};
    var bbUp = ${jsonEncode(bbUpperData)};
    var bbLo = ${jsonEncode(bbLowerData)};
    var donUp = ${jsonEncode(donUpData)};
    var donLo = ${jsonEncode(donLoData)};
    var stUp = ${jsonEncode(stUpData)};
    var stDown = ${jsonEncode(stDownData)};
    var macdLine = ${jsonEncode(macdLineData)};
    var macdSig = ${jsonEncode(macdSignalData)};
    var macdHist = ${jsonEncode(macdHistData)};
    var chartMarkers = ${jsonEncode(markersData)};
    var chartPivots = ${jsonEncode(pivotsData)};
    var chartOiLevels = ${jsonEncode(oiLevelsData)};
    var customOverlays = ${jsonEncode(customOverlaysData)};
    var customSubPlots = ${jsonEncode(customSubPanePlotsData)};
    var customHLines = ${jsonEncode(customHLinesData)};
    var drawingSymbol = ${jsonEncode(_selectedInstrument.tradingSymbol)};
    var initialDrawings = ${jsonEncode(savedDrawingsData)};

    var mainSeries;
    var isOhlcType = (chartType === 'Candles' || chartType === 'Hollow' || chartType === 'Bars');
    if (chartType === 'Line') {
      mainSeries = chart.addLineSeries({ color: '#2962FF', lineWidth: 2 });
      mainSeries.setData(lines);
    } else if (chartType === 'Area') {
      mainSeries = chart.addAreaSeries({
        topColor: 'rgba(38, 166, 154, 0.4)',
        bottomColor: 'rgba(38, 166, 154, 0.02)',
        lineColor: '#26a69a',
        lineWidth: 2,
      });
      mainSeries.setData(lines);
    } else if (chartType === 'Bars') {
      mainSeries = chart.addBarSeries({
        upColor: '#26a69a',
        downColor: '#ef5350',
        thinBars: false,
      });
      mainSeries.setData(candles);
    } else if (chartType === 'Hollow') {
      mainSeries = chart.addCandlestickSeries({
        upColor: 'rgba(38, 166, 154, 0.0)',
        downColor: '#ef5350',
        borderVisible: true,
        borderUpColor: '#26a69a',
        borderDownColor: '#ef5350',
        wickUpColor: '#26a69a',
        wickDownColor: '#ef5350',
      });
      mainSeries.setData(candles);
    } else {
      mainSeries = chart.addCandlestickSeries({
        upColor: '#089981',
        downColor: '#f23645',
        borderVisible: false,
        wickUpColor: '#089981',
        wickDownColor: '#f23645',
      });
      mainSeries.setData(candles);
    }

    var candleLowMap = {};
    var candleHighMap = {};
    function indexCandleBounds() {
      candleLowMap = {};
      candleHighMap = {};
      for (var bi = 0; bi < candles.length; bi++) {
        candleLowMap[candles[bi].time] = candles[bi].low;
        candleHighMap[candles[bi].time] = candles[bi].high;
      }
    }
    indexCandleBounds();

    function applyBoldMarkers(rawList) {
      chartMarkers = Array.isArray(rawList) ? rawList : [];
      if (typeof mainSeries.setMarkers === 'function') {
        var arrowsOnly = chartMarkers.map(function(m) {
          var isBuy = (m.position === 'belowBar') || ((m.text || '').toUpperCase().indexOf('BUY') >= 0);
          return {
            time: m.time,
            position: m.position,
            color: isBuy ? '#00C853' : '#FF1744',
            shape: m.shape || (isBuy ? 'arrowUp' : 'arrowDown'),
            size: 2,
            text: '',
          };
        });
        mainSeries.setMarkers(arrowsOnly);
      }
      if (typeof redraw === 'function') setTimeout(redraw, 60);
    }
    if (chartMarkers && chartMarkers.length > 0) {
      applyBoldMarkers(chartMarkers);
    }
    var priceGuides = (chartPivots || []).concat(chartOiLevels || []);
    for (var pg = 0; pg < priceGuides.length; pg++) {
      mainSeries.createPriceLine({
        price: priceGuides[pg].price,
        color: priceGuides[pg].color,
        lineWidth: 1,
        lineStyle: 2,
        axisLabelVisible: true,
        title: priceGuides[pg].title,
      });
    }

    var volSeries = null;
    if (${_showVolume ? 'true' : 'false'}) {
      volSeries = chart.addHistogramSeries({
        priceFormat: { type: 'volume' },
        priceScaleId: '',
      });
      volSeries.priceScale().applyOptions({ scaleMargins: { top: 0.78, bottom: 0 } });
      volSeries.setData(vols);
    }

    var ema9Series = null;
    var emaSeries = null;
    if (${(_showEma && !_hiddenBuiltIns.contains('ema')) ? 'true' : 'false'}) {
      ema9Series = chart.addLineSeries({ color: '#38bdf8', lineWidth: 1.4, title: 'EMA $_emaFastLen', lastValueVisible: false, priceLineVisible: false });
      ema9Series.setData(ema9s);
      emaSeries = chart.addLineSeries({ color: '#f59e0b', lineWidth: 1.8, title: 'EMA $_emaSlowLen', lastValueVisible: false, priceLineVisible: false });
      emaSeries.setData(emas);
    }

    var ema50Series = null;
    if (${(_showEma50 && !_hiddenBuiltIns.contains('ema50')) ? 'true' : 'false'}) {
      ema50Series = chart.addLineSeries({ color: '#a855f7', lineWidth: 1.8, title: 'EMA $_ema50Len', lastValueVisible: false, priceLineVisible: false });
      ema50Series.setData(ema50s);
    }

    var sma20Series = null;
    var sma50Series = null;
    if (${(_showSma && !_hiddenBuiltIns.contains('sma')) ? 'true' : 'false'}) {
      sma20Series = chart.addLineSeries({ color: '#f97316', lineWidth: 1.5, title: 'SMA $_smaFastLen', lastValueVisible: false, priceLineVisible: false });
      sma20Series.setData(sma20s);
      sma50Series = chart.addLineSeries({ color: '#fb923c', lineWidth: 1.5, lineStyle: 2, title: 'SMA $_smaSlowLen', lastValueVisible: false, priceLineVisible: false });
      sma50Series.setData(sma50s);
    }

    var sma200Series = null;
    if (${(_showSma200 && !_hiddenBuiltIns.contains('sma200')) ? 'true' : 'false'}) {
      sma200Series = chart.addLineSeries({ color: '#7c3aed', lineWidth: 2.0, title: 'SMA 200', lastValueVisible: false, priceLineVisible: false });
      sma200Series.setData(sma200s);
    }

    var vwapSeries = null;
    if (${(_showVwap && !_hiddenBuiltIns.contains('vwap')) ? 'true' : 'false'}) {
      vwapSeries = chart.addLineSeries({ color: '#ec4899', lineWidth: 1.5, lineStyle: 2, title: 'VWAP', lastValueVisible: false, priceLineVisible: false });
      vwapSeries.setData(vwaps);
    }

    var bbUpperSeries = null;
    var bbLowerSeries = null;
    if (${(_showBb && !_hiddenBuiltIns.contains('bb')) ? 'true' : 'false'}) {
      bbUpperSeries = chart.addLineSeries({ color: 'rgba(96, 165, 250, 0.85)', lineWidth: 1.2, title: 'BB Upper', lastValueVisible: false, priceLineVisible: false });
      bbLowerSeries = chart.addLineSeries({ color: 'rgba(96, 165, 250, 0.85)', lineWidth: 1.2, title: 'BB Lower', lastValueVisible: false, priceLineVisible: false });
      bbUpperSeries.setData(bbUp);
      bbLowerSeries.setData(bbLo);
    }

    var stUpSeries = null;
    var stDownSeries = null;
    if (${(_showSupertrend && !_hiddenBuiltIns.contains('supertrend')) ? 'true' : 'false'}) {
      stUpSeries = chart.addLineSeries({ color: '#089981', lineWidth: 2.0, title: 'Supertrend+', lastValueVisible: false, priceLineVisible: false });
      stDownSeries = chart.addLineSeries({ color: '#f23645', lineWidth: 2.0, title: 'Supertrend-', lastValueVisible: false, priceLineVisible: false });
      stUpSeries.setData(stUp);
      stDownSeries.setData(stDown);
    }

    var donUpSeries = null;
    var donLoSeries = null;
    if (${(_showDonchian && !_hiddenBuiltIns.contains('donchian')) ? 'true' : 'false'}) {
      donUpSeries = chart.addLineSeries({ color: '#06b6d4', lineWidth: 1.3, lineStyle: 2, title: 'Donchian Hi', lastValueVisible: false, priceLineVisible: false });
      donLoSeries = chart.addLineSeries({ color: '#06b6d4', lineWidth: 1.3, lineStyle: 2, title: 'Donchian Lo', lastValueVisible: false, priceLineVisible: false });
      donUpSeries.setData(donUp);
      donLoSeries.setData(donLo);
    }

    var customSeriesMap = {};
    if (Array.isArray(customOverlays)) {
      for (var ci = 0; ci < customOverlays.length; ci++) {
        var co = customOverlays[ci];
        var cs = chart.addLineSeries({
          color: co.color || '#0ea5e9',
          lineWidth: co.lineWidth || 1.8,
          title: co.name || 'Custom',
          lastValueVisible: false,
          priceLineVisible: false,
        });
        cs.setData(co.points || []);
        customSeriesMap[co.id] = cs;
      }
    }

    // ── Synchronized RSI(14), MACD & Custom Script Oscillator Sub-Panes ──
    var rsiChart = null;
    var rsiSeries = null;
    var macdChart = null;
    var macdLineSeries = null;
    var macdSigSeries = null;
    var macdHistSeries = null;
    var customOscChart = null;
    var customOscSeriesList = [];
    var syncingRange = false;
    function syncAllSubCharts(r) {
      if (syncingRange || !r) return;
      syncingRange = true;
      if (rsiChart) rsiChart.timeScale().setVisibleLogicalRange(r);
      if (macdChart) macdChart.timeScale().setVisibleLogicalRange(r);
      if (customOscChart) customOscChart.timeScale().setVisibleLogicalRange(r);
      syncingRange = false;
    }
    chart.timeScale().subscribeVisibleLogicalRangeChange(syncAllSubCharts);

    if (Array.isArray(customSubPlots) && customSubPlots.length > 0) {
      var coContainer = document.getElementById('tv-custom-osc-chart');
      customOscChart = LightweightCharts.createChart(coContainer, {
        layout: { background: { type: 'solid', color: '$bgHex' }, textColor: '$subHex', attributionLogo: false },
        grid: { vertLines: { visible: false }, horzLines: { visible: false } },
        crosshair: { mode: LightweightCharts.CrosshairMode.Normal },
        rightPriceScale: { borderColor: '$borderHex', autoScale: true },
        timeScale: { borderColor: '$borderHex', visible: false, rightOffset: 8, barSpacing: 9 },
        handleScroll: { mouseWheel: true, pressedMouseMove: true },
        handleScale: { mouseWheel: true, pinch: true },
      });
      var oscNames = [];
      for (var si = 0; si < customSubPlots.length; si++) {
        var sp = customSubPlots[si];
        var ss = customOscChart.addLineSeries({
          color: sp.color || '#8b5cf6',
          lineWidth: sp.lineWidth || 1.8,
          title: sp.name || 'Osc',
        });
        ss.setData(sp.points || []);
        customOscSeriesList.push(ss);
        oscNames.push(sp.name || 'Plot');
        if (si === 0 && Array.isArray(customHLines)) {
          for (var hi = 0; hi < customHLines.length; hi++) {
            ss.createPriceLine({ price: customHLines[hi], color: 'rgba(148,163,184,0.6)', lineWidth: 1, lineStyle: 2, axisLabelVisible: true });
          }
        }
      }
      var legCustomOsc = document.getElementById('leg-custom-osc');
      if (legCustomOsc) legCustomOsc.textContent = oscNames.join(' · ');
      customOscChart.timeScale().subscribeVisibleLogicalRangeChange(function(r) {
        if (syncingRange || !r) return;
        syncingRange = true;
        chart.timeScale().setVisibleLogicalRange(r);
        if (rsiChart) rsiChart.timeScale().setVisibleLogicalRange(r);
        if (macdChart) macdChart.timeScale().setVisibleLogicalRange(r);
        syncingRange = false;
      });
    }

    if (${(_showRsi && !_hiddenBuiltIns.contains('rsi')) ? 'true' : 'false'}) {
      var rsiContainer = document.getElementById('tv-rsi-chart');
      rsiChart = LightweightCharts.createChart(rsiContainer, {
        layout: { background: { type: 'solid', color: '$bgHex' }, textColor: '$subHex', attributionLogo: false },
        grid: { vertLines: { visible: false }, horzLines: { visible: false } },
        crosshair: { mode: LightweightCharts.CrosshairMode.Normal },
        rightPriceScale: { borderColor: '$borderHex', autoScale: false },
        timeScale: { borderColor: '$borderHex', visible: false, rightOffset: 8, barSpacing: 9 },
        handleScroll: { mouseWheel: true, pressedMouseMove: true },
        handleScale: { mouseWheel: true, pinch: true },
      });
      rsiSeries = rsiChart.addLineSeries({ color: '#8b5cf6', lineWidth: 1.8, title: 'RSI 14' });
      rsiSeries.setData(rsis);
      rsiSeries.createPriceLine({ price: 70, color: 'rgba(239,83,80,0.6)', lineWidth: 1, lineStyle: 2, axisLabelVisible: true });
      rsiSeries.createPriceLine({ price: 30, color: 'rgba(38,166,154,0.6)', lineWidth: 1, lineStyle: 2, axisLabelVisible: true });
      rsiChart.timeScale().subscribeVisibleLogicalRangeChange(function(r) {
        if (syncingRange || !r) return;
        syncingRange = true;
        chart.timeScale().setVisibleLogicalRange(r);
        if (macdChart) macdChart.timeScale().setVisibleLogicalRange(r);
        syncingRange = false;
      });
    }

    if (${(_showMacd && !_hiddenBuiltIns.contains('macd')) ? 'true' : 'false'}) {
      var macdContainer = document.getElementById('tv-macd-chart');
      macdChart = LightweightCharts.createChart(macdContainer, {
        layout: { background: { type: 'solid', color: '$bgHex' }, textColor: '$subHex', attributionLogo: false },
        grid: { vertLines: { visible: false }, horzLines: { visible: false } },
        crosshair: { mode: LightweightCharts.CrosshairMode.Normal },
        rightPriceScale: { borderColor: '$borderHex', autoScale: true },
        timeScale: { borderColor: '$borderHex', visible: false, rightOffset: 8, barSpacing: 9 },
        handleScroll: { mouseWheel: true, pressedMouseMove: true },
        handleScale: { mouseWheel: true, pinch: true },
      });
      macdHistSeries = macdChart.addHistogramSeries({ priceScaleId: 'right' });
      macdHistSeries.setData(macdHist);
      macdLineSeries = macdChart.addLineSeries({ color: '#2962FF', lineWidth: 1.6, title: 'MACD' });
      macdLineSeries.setData(macdLine);
      macdSigSeries = macdChart.addLineSeries({ color: '#f97316', lineWidth: 1.4, title: 'Signal' });
      macdSigSeries.setData(macdSig);
      macdChart.timeScale().subscribeVisibleLogicalRangeChange(function(r) {
        if (syncingRange || !r) return;
        syncingRange = true;
        chart.timeScale().setVisibleLogicalRange(r);
        if (rsiChart) rsiChart.timeScale().setVisibleLogicalRange(r);
        syncingRange = false;
      });
      var legMacd = document.getElementById('leg-macd');
      if (legMacd && macdLine.length > 0 && macdSig.length > 0) {
        legMacd.textContent = 'MACD ' + macdLine[macdLine.length - 1].value.toFixed(2) + ' / Sig ' + macdSig[macdSig.length - 1].value.toFixed(2);
      }
    }

    function fmtVol(v) {
      if (!v) return '';
      if (v >= 100000) return 'Vol ' + (v / 100000).toFixed(2) + 'L';
      if (v >= 1000) return 'Vol ' + (v / 1000).toFixed(1) + 'K';
      return 'Vol ' + v;
    }

    function updateLegend(bar, volBar, e9Val, emaVal, e50Val, vwVal, rsiVal) {
      if (!bar) return;
      if (bar.open !== undefined) {
        var cls = bar.close >= bar.open ? 'tag-green' : 'tag-red';
        var diff = bar.close - bar.open;
        var pct = bar.open > 0 ? (diff / bar.open) * 100 : 0;
        legOhlc.innerHTML = 'O <span class="' + cls + '">' + bar.open.toFixed(2) + '</span> ' +
          'H <span class="' + cls + '">' + bar.high.toFixed(2) + '</span> ' +
          'L <span class="' + cls + '">' + bar.low.toFixed(2) + '</span> ' +
          'C <span class="' + cls + '">' + bar.close.toFixed(2) + ' (' + (diff >= 0 ? '+' : '') + pct.toFixed(2) + '%)</span>';
      } else if (bar.value !== undefined) {
        legOhlc.innerHTML = 'Price <span class="tag-green">' + bar.value.toFixed(2) + '</span>';
      }
      if (legVol && volBar && volBar.value !== undefined) legVol.textContent = fmtVol(volBar.value);
      if (legEma && e9Val && emaVal && e9Val.value !== undefined && emaVal.value !== undefined) {
        legEma.textContent = e9Val.value.toFixed(2) + ' / ' + emaVal.value.toFixed(2);
      } else if (legEma && emaVal && emaVal.value !== undefined) {
        legEma.textContent = emaVal.value.toFixed(2);
      }
      if (legEma50 && e50Val && e50Val.value !== undefined) legEma50.textContent = e50Val.value.toFixed(2);
      if (legVwap && vwVal && vwVal.value !== undefined) legVwap.textContent = vwVal.value.toFixed(2);
      if (legRsi && rsiVal && rsiVal.value !== undefined) legRsi.textContent = rsiVal.value.toFixed(1);
    }

    if (candles.length > 0) {
      updateLegend(
        candles[candles.length - 1],
        vols[vols.length - 1],
        ema9s[ema9s.length - 1],
        emas[emas.length - 1],
        ema50s[ema50s.length - 1],
        vwaps[vwaps.length - 1],
        rsis[rsis.length - 1]
      );
    }

    chart.subscribeCrosshairMove(function(param) {
      if (!param || !param.time) {
        if (candles.length > 0) {
          updateLegend(
            candles[candles.length - 1],
            vols[vols.length - 1],
            ema9s[ema9s.length - 1],
            emas[emas.length - 1],
            ema50s[ema50s.length - 1],
            vwaps[vwaps.length - 1],
            rsis[rsis.length - 1]
          );
        }
        return;
      }
      var bar = param.seriesData.get(mainSeries);
      var vb = volSeries ? param.seriesData.get(volSeries) : null;
      var e9 = ema9Series ? param.seriesData.get(ema9Series) : null;
      var ev = emaSeries ? param.seriesData.get(emaSeries) : null;
      var e50 = ema50Series ? param.seriesData.get(ema50Series) : null;
      var vw = vwapSeries ? param.seriesData.get(vwapSeries) : null;
      var rv = null;
      for (var i = rsis.length - 1; i >= 0; i--) { if (rsis[i].time === param.time) { rv = rsis[i]; break; } }
      if (bar) updateLegend(bar, vb, e9, ev, e50, vw, rv);
    });

    // ── Live IST Clock in Bottom Strip ──
    function tickClock() {
      var clk = document.getElementById('ist-clock');
      if (!clk) return;
      try {
        var now = new Date();
        clk.textContent = now.toLocaleTimeString('en-IN', { timeZone: 'Asia/Kolkata', hour12: false }) + ' IST (UTC+5:30)';
      } catch (_) {}
    }
    tickClock();
    setInterval(tickClock, 1000);

    // ── Scale & Range Controls ──
    var curScaleMode = 0; // 0 = Normal, 1 = Log, 2 = Pct
    var autoScaleOn = true;
    window.toggleScaleMode = function(mode) {
      curScaleMode = (curScaleMode === mode) ? 0 : mode;
      chart.priceScale('right').applyOptions({ mode: curScaleMode });
      document.getElementById('scale-pct').classList.toggle('active', curScaleMode === 2);
      document.getElementById('scale-log').classList.toggle('active', curScaleMode === 1);
    };
    window.toggleAutoScale = function() {
      autoScaleOn = !autoScaleOn;
      chart.priceScale('right').applyOptions({ autoScale: autoScaleOn });
      document.getElementById('scale-auto').classList.toggle('active', autoScaleOn);
    };
    window.placeQuickOrder = function(side) {
      try {
        window.parent.postMessage({ type: 'quickOrder', side: side }, '*');
      } catch (_) {}
    };
    window.indAction = function(action, category, id) {
      try {
        window.parent.postMessage({ type: 'indAction', action: action, category: category, id: id }, '*');
      } catch (_) {}
    };
    window.selectRangePreset = function(preset, bars) {
      var curTf = '$_timeframe';
      if ((preset === '1Y' || preset === '5Y') && curTf !== '1D') {
        try {
          window.parent.postMessage({ type: 'switchRangePreset', timeframe: '1D', preset: preset }, '*');
        } catch (_) {}
        return;
      }
      window.setVisibleBars(bars);
    };
    window.setVisibleBars = function(bars) {
      var n = candles.length;
      if (n <= 0) return;
      chart.timeScale().setVisibleLogicalRange({ from: Math.max(0, n - bars), to: n + 6 });
      setTimeout(redraw, 50);
    };
    window.saveChartSnapshot = function() {
      try {
        var shot = chart.takeScreenshot();
        var link = document.createElement('a');
        link.download = '${_selectedInstrument.name}_${_timeframe}_Panchayagnam.png';
        link.href = shot.toDataURL('image/png');
        link.click();
      } catch (_) {}
    };

    // ── Pro Drawing Overlay (Trend, HLine, VLine, Fib, Long/Short RR, Rect, Measure + Edit/Erase/Save) ──
    var activeTool = 'cursor';
    var magnetOn = false;
    var activeLineColor = '#38bdf8';
    var drawings = Array.isArray(initialDrawings) ? initialDrawings.slice() : [];
    var draft = null;
    var selectedIdx = -1;
    var dragState = null;

    function hexToRgba(hex, alpha) {
      try {
        var h = (hex || '#38bdf8').replace('#', '');
        if (h.length === 3) h = h[0]+h[0]+h[1]+h[1]+h[2]+h[2];
        var r = parseInt(h.substring(0, 2), 16);
        var g = parseInt(h.substring(2, 4), 16);
        var b = parseInt(h.substring(4, 6), 16);
        return 'rgba(' + r + ',' + g + ',' + b + ',' + alpha + ')';
      } catch (_) { return 'rgba(56,189,248,' + alpha + ')'; }
    }

    window.toggleColorPop = function() {
      var pop = document.getElementById('tv-color-pop');
      if (!pop) return;
      pop.style.display = pop.style.display === 'flex' ? 'none' : 'flex';
    };

    window.setActiveLineColor = function(hex) {
      if (!hex) return;
      activeLineColor = hex;
      var dot = document.getElementById('btn-color-dot');
      var qdot = document.getElementById('quick-color-dot');
      var inp = document.getElementById('draw-color-input');
      var sinp = document.getElementById('sel-color-input');
      if (dot) dot.style.background = hex;
      if (qdot) qdot.style.background = hex;
      if (inp) inp.value = hex;
      if (sinp) sinp.value = hex;
      if (selectedIdx >= 0 && selectedIdx < drawings.length) {
        drawings[selectedIdx].color = hex;
        window.saveDrawings(true);
        redraw();
      }
      var pop = document.getElementById('tv-color-pop');
      if (pop) pop.style.display = 'none';
    };

    function getDrawLabel(t) {
      if (t === 'trend') return 'Trend Line';
      if (t === 'hline') return 'Horizontal Line';
      if (t === 'vline') return 'Vertical Line';
      if (t === 'fib') return 'Fib Retracement';
      if (t === 'long') return 'Long Position';
      if (t === 'short') return 'Short Position';
      if (t === 'rect') return 'Rectangle Zone';
      if (t === 'measure') return 'Measure Range';
      return 'Drawing';
    }

    function updateSelBar() {
      var bar = document.getElementById('tv-sel-bar');
      var lbl = document.getElementById('tv-sel-label');
      if (!bar) return;
      if (selectedIdx >= 0 && selectedIdx < drawings.length) {
        bar.style.display = 'flex';
        if (lbl) lbl.textContent = getDrawLabel(drawings[selectedIdx].type);
        var sinp = document.getElementById('sel-color-input');
        var curCol = drawings[selectedIdx].color || activeLineColor;
        if (sinp && curCol) sinp.value = curCol;
      } else {
        bar.style.display = 'none';
      }
    }

    function showToast(text) {
      var el = document.getElementById('tv-draw-toast');
      if (!el) return;
      el.textContent = text;
      el.style.display = 'block';
      clearTimeout(window._pyDrawToastTimer);
      window._pyDrawToastTimer = setTimeout(function() { el.style.display = 'none'; }, 2000);
    }

    window.saveDrawings = function(notify) {
      try {
        localStorage.setItem('py_chart_drawings_v1_' + drawingSymbol.toUpperCase(), JSON.stringify(drawings));
      } catch (_) {}
      try {
        window.parent.postMessage({ type: 'saveDrawings', symbol: drawingSymbol, drawings: drawings }, '*');
      } catch (_) {}
      if (notify) {
        showToast('✓ Saved ' + drawings.length + ' drawing(s)');
      }
    };

    function syncCanvasSize() {
      canvas.width = container.clientWidth;
      canvas.height = container.clientHeight;
      chart.applyOptions({ width: container.clientWidth, height: container.clientHeight });
      if (rsiChart) {
        var rc = document.getElementById('tv-rsi-chart');
        rsiChart.applyOptions({ width: rc.clientWidth, height: rc.clientHeight });
      }
      if (macdChart) {
        var mc = document.getElementById('tv-macd-chart');
        macdChart.applyOptions({ width: mc.clientWidth, height: mc.clientHeight });
      }
      if (customOscChart) {
        var cc = document.getElementById('tv-custom-osc-chart');
        customOscChart.applyOptions({ width: cc.clientWidth, height: cc.clientHeight });
      }
      redraw();
    }

    function toChartPoint(x, y) {
      var time = chart.timeScale().coordinateToTime(x);
      var price = mainSeries.coordinateToPrice(y);
      if (magnetOn && time !== null && price !== null && candles.length > 0) {
        for (var i = 0; i < candles.length; i++) {
          if (candles[i].time === time) {
            var c = candles[i];
            var vals = [c.open, c.high, c.low, c.close];
            var best = vals[0];
            var bestDist = Math.abs(price - best);
            for (var v = 1; v < vals.length; v++) {
              var d = Math.abs(price - vals[v]);
              if (d < bestDist) { best = vals[v]; bestDist = d; }
            }
            price = best;
            break;
          }
        }
      }
      return { x: x, y: y, time: time, price: price };
    }

    function toScreenPoint(pt) {
      var sx = pt.time !== undefined && pt.time !== null ? chart.timeScale().timeToCoordinate(pt.time) : pt.x;
      var sy = pt.price !== undefined && pt.price !== null ? mainSeries.priceToCoordinate(pt.price) : pt.y;
      return { x: sx !== null ? sx : pt.x, y: sy !== null ? sy : pt.y };
    }

    function redraw() {
      ctx.clearRect(0, 0, canvas.width, canvas.height);
      var all = draft ? drawings.concat([draft]) : drawings;
      for (var i = 0; i < all.length; i++) {
        var d = all[i];
        var p1 = toScreenPoint(d.p1);
        var p2 = toScreenPoint(d.p2);
        var lineCol = d.color || (d.type === 'hline' ? '#f59e0b' : (d.type === 'vline' ? '#a855f7' : '#38bdf8'));
        ctx.strokeStyle = lineCol;
        ctx.lineWidth = (i === selectedIdx && !draft) ? 2.6 : 1.9;
        ctx.setLineDash([]);
        ctx.beginPath();
        if (d.type === 'hline') {
          ctx.moveTo(0, p1.y);
          ctx.lineTo(canvas.width, p1.y);
          ctx.stroke();
          if (d.p1.price !== null && d.p1.price !== undefined) {
            ctx.fillStyle = lineCol;
            ctx.font = 'bold 11px sans-serif';
            ctx.fillText('₹' + d.p1.price.toFixed(2), 14, p1.y - 5);
          }
        } else if (d.type === 'vline') {
          ctx.moveTo(p1.x, 0);
          ctx.lineTo(p1.x, canvas.height);
          ctx.stroke();
        } else if (d.type === 'rect') {
          ctx.fillStyle = hexToRgba(lineCol, 0.14);
          ctx.fillRect(p1.x, p1.y, p2.x - p1.x, p2.y - p1.y);
          ctx.strokeRect(p1.x, p1.y, p2.x - p1.x, p2.y - p1.y);
        } else if (d.type === 'fib') {
          var levels = [0, 0.236, 0.382, 0.5, 0.618, 0.786, 1.0];
          var cols = ['#94a3b8', '#ef4444', '#f59e0b', '#10b981', '#3b82f6', '#a855f7', '#94a3b8'];
          var xL = Math.min(p1.x, p2.x);
          var xR = Math.max(p1.x, p2.x, xL + 120);
          for (var lv = 0; lv < levels.length; lv++) {
            var frac = levels[lv];
            var ly = p1.y + (p2.y - p1.y) * frac;
            var lprice = (d.p1.price !== null && d.p2.price !== null) ? (d.p1.price + (d.p2.price - d.p1.price) * frac) : null;
            ctx.strokeStyle = cols[lv];
            ctx.setLineDash([4, 3]);
            ctx.beginPath();
            ctx.moveTo(xL, ly);
            ctx.lineTo(xR, ly);
            ctx.stroke();
            ctx.fillStyle = cols[lv];
            ctx.font = 'bold 10.5px sans-serif';
            ctx.fillText((frac * 100).toFixed(1) + '%' + (lprice !== null ? ' (₹' + lprice.toFixed(2) + ')' : ''), xL + 4, ly - 3);
          }
          ctx.setLineDash([]);
        } else if (d.type === 'long' || d.type === 'short') {
          var isLong = d.type === 'long';
          var xStart = Math.min(p1.x, p2.x);
          var boxW = Math.max(90, Math.abs(p2.x - p1.x));
          var tpY = isLong ? Math.min(p1.y, p2.y) : Math.max(p1.y, p2.y);
          var slY = isLong ? (p1.y + Math.abs(p2.y - p1.y) * 0.5) : (p1.y - Math.abs(p2.y - p1.y) * 0.5);
          ctx.fillStyle = 'rgba(16, 185, 129, 0.22)';
          ctx.fillRect(xStart, Math.min(p1.y, tpY), boxW, Math.abs(tpY - p1.y));
          ctx.fillStyle = 'rgba(239, 68, 68, 0.22)';
          ctx.fillRect(xStart, Math.min(p1.y, slY), boxW, Math.abs(slY - p1.y));
          ctx.strokeStyle = '#94a3b8';
          ctx.beginPath(); ctx.moveTo(xStart, p1.y); ctx.lineTo(xStart + boxW, p1.y); ctx.stroke();
          var tpPx = mainSeries.coordinateToPrice(tpY);
          var slPx = mainSeries.coordinateToPrice(slY);
          var enPx = d.p1.price;
          if (tpPx !== null && slPx !== null && enPx !== null) {
            var rr = Math.abs(tpPx - enPx) / Math.max(0.01, Math.abs(enPx - slPx));
            ctx.fillStyle = '#ffffff';
            ctx.font = 'bold 11px sans-serif';
            ctx.fillText((isLong ? 'LONG' : 'SHORT') + ' R:R ' + rr.toFixed(2) + ' | Target ₹' + tpPx.toFixed(1) + ' | SL ₹' + slPx.toFixed(1), xStart + 6, p1.y - 5);
          }
        } else if (d.type === 'measure') {
          ctx.fillStyle = 'rgba(37, 99, 235, 0.16)';
          ctx.fillRect(p1.x, p1.y, p2.x - p1.x, p2.y - p1.y);
          ctx.strokeStyle = '#3b82f6';
          ctx.strokeRect(p1.x, p1.y, p2.x - p1.x, p2.y - p1.y);
          if (d.p1.price !== null && d.p2.price !== null) {
            var dp = d.p2.price - d.p1.price;
            var pctM = d.p1.price > 0 ? (dp / d.p1.price) * 100 : 0;
            ctx.fillStyle = '#38bdf8';
            ctx.font = 'bold 11.5px sans-serif';
            ctx.fillText((dp >= 0 ? '+₹' : '-₹') + Math.abs(dp).toFixed(2) + ' (' + (pctM >= 0 ? '+' : '') + pctM.toFixed(2) + '%)', Math.min(p1.x, p2.x) + 6, Math.min(p1.y, p2.y) - 6);
          }
        } else {
          ctx.moveTo(p1.x, p1.y);
          ctx.lineTo(p2.x, p2.y);
          ctx.stroke();
        }
        if (i === selectedIdx && !draft) {
          var handles = [];
          if (d.type === 'hline') {
            handles = [{ x: Math.max(40, canvas.width * 0.28), y: p1.y }, { x: Math.min(canvas.width - 70, canvas.width * 0.72), y: p1.y }];
          } else if (d.type === 'vline') {
            handles = [{ x: p1.x, y: Math.max(40, canvas.height * 0.35) }, { x: p1.x, y: Math.min(canvas.height - 40, canvas.height * 0.65) }];
          } else {
            handles = [{ x: p1.x, y: p1.y }, { x: p2.x, y: p2.y }];
          }
          for (var hi = 0; hi < handles.length; hi++) {
            ctx.save();
            ctx.beginPath();
            ctx.arc(handles[hi].x, handles[hi].y, 6, 0, Math.PI * 2);
            ctx.fillStyle = '#ffffff';
            ctx.fill();
            ctx.lineWidth = 2.2;
            ctx.strokeStyle = '#2962FF';
            ctx.stroke();
            ctx.restore();
          }
        }
      }

      // Draw bold, highlighted Green BUY & Red SELL pill badges for all active signals
      if (Array.isArray(chartMarkers) && chartMarkers.length > 0) {
        ctx.save();
        ctx.font = 'bold 11px -apple-system, BlinkMacSystemFont, sans-serif';
        ctx.textAlign = 'center';
        ctx.textBaseline = 'middle';
        for (var mi = 0; mi < chartMarkers.length; mi++) {
          var mk = chartMarkers[mi];
          var mx = chart.timeScale().timeToCoordinate(mk.time);
          if (mx === null || mx < 12 || mx > canvas.width - 70) continue;
          var lbl = (mk.text || '').toString().trim();
          var upperLbl = lbl.toUpperCase();
          var isBuy = (mk.position === 'belowBar') || upperLbl.indexOf('BUY') >= 0 || upperLbl.indexOf('BULL') >= 0;
          var refPrice = isBuy ? candleLowMap[mk.time] : candleHighMap[mk.time];
          if (refPrice === undefined || refPrice === null) continue;
          var py = mainSeries.priceToCoordinate(refPrice);
          if (py === null) continue;

          var badgeText = (isBuy ? '▲ ' : '▼ ') + (lbl || (isBuy ? 'BUY' : 'SELL'));
          var tw = ctx.measureText(badgeText).width;
          var padX = 8;
          var bw = tw + padX * 2;
          var bh = 20;
          var bx = Math.max(8, Math.min(canvas.width - bw - 68, mx - bw / 2));
          var by = isBuy ? Math.min(canvas.height - bh - 8, py + 20) : Math.max(8, py - 40);

          ctx.shadowColor = isBuy ? 'rgba(0, 200, 83, 0.55)' : 'rgba(255, 23, 68, 0.55)';
          ctx.shadowBlur = 8;
          ctx.fillStyle = isBuy ? '#059669' : '#DC2626';
          ctx.strokeStyle = isBuy ? '#69F0AE' : '#FF8A80';
          ctx.lineWidth = 1.5;

          ctx.beginPath();
          var r = 6;
          ctx.moveTo(bx + r, by);
          ctx.lineTo(bx + bw - r, by);
          ctx.quadraticCurveTo(bx + bw, by, bx + bw, by + r);
          ctx.lineTo(bx + bw, by + bh - r);
          ctx.quadraticCurveTo(bx + bw, by + bh, bx + bw - r, by + bh);
          ctx.lineTo(bx + r, by + bh);
          ctx.quadraticCurveTo(bx, by + bh, bx, by + bh - r);
          ctx.lineTo(bx, by + r);
          ctx.quadraticCurveTo(bx, by, bx + r, by);
          ctx.closePath();
          ctx.fill();
          ctx.shadowBlur = 0;
          ctx.stroke();

          ctx.fillStyle = '#FFFFFF';
          ctx.fillText(badgeText, bx + bw / 2, by + bh / 2 + 0.5);
        }
        ctx.restore();
      }
    }

    try {
      if (drawings.length === 0) {
        var rawSaved = localStorage.getItem('py_chart_drawings_v1_' + drawingSymbol.toUpperCase());
        if (rawSaved) {
          var parsedSaved = JSON.parse(rawSaved);
          if (Array.isArray(parsedSaved)) drawings = parsedSaved;
        }
      }
    } catch (_) {}

    function distToSegment(px, py, x1, y1, x2, y2) {
      var dx = x2 - x1;
      var dy = y2 - y1;
      var lenSq = dx * dx + dy * dy;
      if (lenSq < 1) return Math.hypot(px - x1, py - y1);
      var t = Math.max(0, Math.min(1, ((px - x1) * dx + (py - y1) * dy) / lenSq));
      return Math.hypot(px - (x1 + t * dx), py - (y1 + t * dy));
    }

    function hitTestDrawing(x, y) {
      var endTol = 12;
      var bodyTol = 9;
      if (selectedIdx >= 0 && selectedIdx < drawings.length) {
        var sd = drawings[selectedIdx];
        var sp1 = toScreenPoint(sd.p1);
        var sp2 = toScreenPoint(sd.p2);
        if (sd.type !== 'hline' && sd.type !== 'vline') {
          if (Math.hypot(x - sp1.x, y - sp1.y) <= endTol) return { idx: selectedIdx, part: 'p1' };
          if (Math.hypot(x - sp2.x, y - sp2.y) <= endTol) return { idx: selectedIdx, part: 'p2' };
        }
      }
      for (var i = drawings.length - 1; i >= 0; i--) {
        var d = drawings[i];
        var p1 = toScreenPoint(d.p1);
        var p2 = toScreenPoint(d.p2);
        if (d.type === 'hline') {
          if (Math.abs(y - p1.y) <= bodyTol) return { idx: i, part: 'body' };
        } else if (d.type === 'vline') {
          if (Math.abs(x - p1.x) <= bodyTol) return { idx: i, part: 'body' };
        } else {
          if (Math.hypot(x - p1.x, y - p1.y) <= endTol) return { idx: i, part: 'p1' };
          if (Math.hypot(x - p2.x, y - p2.y) <= endTol) return { idx: i, part: 'p2' };
          if (d.type === 'rect' || d.type === 'measure') {
            var rx1 = Math.min(p1.x, p2.x) - 6;
            var rx2 = Math.max(p1.x, p2.x) + 6;
            var ry1 = Math.min(p1.y, p2.y) - 6;
            var ry2 = Math.max(p1.y, p2.y) + 6;
            if (x >= rx1 && x <= rx2 && y >= ry1 && y <= ry2) return { idx: i, part: 'body' };
          } else if (d.type === 'fib') {
            var fxL = Math.min(p1.x, p2.x) - 6;
            var fxR = Math.max(p1.x, p2.x, fxL + 120) + 6;
            var fy1 = Math.min(p1.y, p2.y) - 8;
            var fy2 = Math.max(p1.y, p2.y) + 8;
            if (x >= fxL && x <= fxR && y >= fy1 && y <= fy2) return { idx: i, part: 'body' };
          } else if (d.type === 'long' || d.type === 'short') {
            var xStart = Math.min(p1.x, p2.x) - 6;
            var boxW = Math.max(90, Math.abs(p2.x - p1.x)) + 12;
            var isLong = d.type === 'long';
            var tpY = isLong ? Math.min(p1.y, p2.y) : Math.max(p1.y, p2.y);
            var slY = isLong ? (p1.y + Math.abs(p2.y - p1.y) * 0.5) : (p1.y - Math.abs(p2.y - p1.y) * 0.5);
            var topY = Math.min(p1.y, tpY, slY) - 6;
            var botY = Math.max(p1.y, tpY, slY) + 6;
            if (x >= xStart && x <= xStart + boxW && y >= topY && y <= botY) return { idx: i, part: 'body' };
          } else {
            if (distToSegment(x, y, p1.x, p1.y, p2.x, p2.y) <= bodyTol) return { idx: i, part: 'body' };
          }
        }
      }
      return null;
    }

    window.setDrawTool = function(tool) {
      activeTool = tool;
      ['cursor', 'edit', 'trend', 'hline', 'vline', 'fib', 'long', 'short', 'rect', 'measure', 'erase'].forEach(function(t) {
        var btn = document.getElementById('tool-' + t);
        if (btn) btn.classList.toggle('active', t === tool);
      });
      var isCreate = tool !== 'cursor' && tool !== 'edit' && tool !== 'erase';
      canvas.classList.toggle('drawing', isCreate);
      canvas.classList.toggle('editing', tool === 'edit');
      canvas.classList.toggle('erasing', tool === 'erase');
      if (tool !== 'edit' && tool !== 'cursor') {
        selectedIdx = -1;
        updateSelBar();
        redraw();
      }
    };
    window.clearSelection = function() {
      selectedIdx = -1;
      updateSelBar();
      redraw();
    };
    window.deleteSelectedDrawing = function() {
      if (selectedIdx >= 0 && selectedIdx < drawings.length) {
        drawings.splice(selectedIdx, 1);
        selectedIdx = -1;
        updateSelBar();
        window.saveDrawings(true);
        redraw();
      }
    };
    window.eraseSelectedOrToggle = function() {
      if (selectedIdx >= 0 && selectedIdx < drawings.length) {
        window.deleteSelectedDrawing();
        return;
      }
      window.setDrawTool(activeTool === 'erase' ? 'cursor' : 'erase');
    };
    window.toggleMagnet = function() {
      magnetOn = !magnetOn;
      var btn = document.getElementById('btn-magnet');
      if (btn) btn.classList.toggle('active', magnetOn);
    };
    window.undoDrawing = function() {
      if (drawings.length > 0) {
        drawings.pop();
        if (selectedIdx >= drawings.length) selectedIdx = -1;
        updateSelBar();
        window.saveDrawings(false);
        redraw();
      }
    };
    window.clearDrawings = function() {
      drawings = [];
      draft = null;
      selectedIdx = -1;
      updateSelBar();
      window.saveDrawings(true);
      redraw();
    };
    window.fitChartView = function() { chart.timeScale().fitContent(); setTimeout(redraw, 50); };
    window.jumpToLatest = function() {
      var n = candles.length;
      if (n <= 0) return;
      chart.timeScale().setVisibleLogicalRange({ from: Math.max(0, n - 90), to: n + 6 });
      setTimeout(redraw, 50);
    };
    window.panChartBy = function(bars) {
      var r = chart.timeScale().getVisibleLogicalRange();
      if (!r) return;
      chart.timeScale().setVisibleLogicalRange({ from: r.from + bars, to: r.to + bars });
    };
    window.zoomChart = function(factor) {
      var r = chart.timeScale().getVisibleLogicalRange();
      if (!r) return;
      var span = Math.max(12, Math.min(800, (r.to - r.from) * factor));
      chart.timeScale().setVisibleLogicalRange({ from: r.to - span, to: r.to });
    };

    wrap.addEventListener('wheel', function(e) {
      var dx = Math.abs(e.deltaX) >= Math.abs(e.deltaY) ? e.deltaX : (e.shiftKey ? e.deltaY : 0);
      if (dx !== 0) {
        e.preventDefault();
        e.stopPropagation();
        var r = chart.timeScale().getVisibleLogicalRange();
        if (r) {
          var span = Math.max(12, r.to - r.from);
          var shiftBars = (dx / Math.max(240, container.clientWidth)) * span * 0.85;
          chart.timeScale().setVisibleLogicalRange({ from: r.from + shiftBars, to: r.to + shiftBars });
        }
      }
    }, { capture: true, passive: false });

    function beginDragOrSelect(x, y) {
      var hit = hitTestDrawing(x, y);
      if (!hit) {
        if (selectedIdx !== -1) {
          selectedIdx = -1;
          updateSelBar();
          redraw();
        }
        return false;
      }
      if (activeTool === 'erase') {
        drawings.splice(hit.idx, 1);
        selectedIdx = -1;
        updateSelBar();
        window.saveDrawings(true);
        redraw();
        return true;
      }
      selectedIdx = hit.idx;
      var d = drawings[hit.idx];
      var s1 = toScreenPoint(d.p1);
      var s2 = toScreenPoint(d.p2);
      dragState = {
        idx: hit.idx,
        part: hit.part,
        startX: x,
        startY: y,
        origS1: s1,
        origS2: s2,
        moved: false
      };
      updateSelBar();
      redraw();
      return true;
    }

    function moveActiveDrag(x, y) {
      if (dragState) {
        var d = drawings[dragState.idx];
        if (!d) return;
        var dx = x - dragState.startX;
        var dy = y - dragState.startY;
        if (Math.abs(dx) > 1 || Math.abs(dy) > 1) dragState.moved = true;
        if (dragState.part === 'p1') {
          d.p1 = toChartPoint(dragState.origS1.x + dx, dragState.origS1.y + dy);
        } else if (dragState.part === 'p2') {
          d.p2 = toChartPoint(dragState.origS2.x + dx, dragState.origS2.y + dy);
        } else {
          d.p1 = toChartPoint(dragState.origS1.x + dx, dragState.origS1.y + dy);
          d.p2 = toChartPoint(dragState.origS2.x + dx, dragState.origS2.y + dy);
        }
        wrap.style.cursor = 'grabbing';
        redraw();
        return true;
      }
      if (draft) {
        draft.p2 = toChartPoint(x, y);
        redraw();
        return true;
      }
      return false;
    }

    function endActiveDrawOrDrag() {
      if (dragState) {
        var wasMoved = dragState.moved;
        dragState = null;
        wrap.style.cursor = '';
        if (wasMoved) window.saveDrawings(false);
        redraw();
      }
      if (draft) {
        drawings.push(draft);
        selectedIdx = drawings.length - 1;
        draft = null;
        updateSelBar();
        window.saveDrawings(false);
        window.setDrawTool('cursor');
        redraw();
      }
    }

    wrap.addEventListener('mousedown', function(e) {
      var targetEl = e.target;
      if (targetEl && targetEl.closest && (targetEl.closest('#tv-sel-bar') || targetEl.closest('#tv-action-bar') || targetEl.closest('#tv-color-pop') || targetEl.closest('#tv-ind-rows'))) return;
      var r = canvas.getBoundingClientRect();
      var x = e.clientX - r.left;
      var y = e.clientY - r.top;
      if (activeTool === 'cursor') {
        if (beginDragOrSelect(x, y)) {
          e.preventDefault();
          e.stopPropagation();
        }
      }
    }, { capture: true });

    canvas.addEventListener('mousedown', function(e) {
      if (activeTool === 'cursor') return;
      var r = canvas.getBoundingClientRect();
      var x = e.clientX - r.left;
      var y = e.clientY - r.top;
      if (activeTool === 'edit' || activeTool === 'erase') {
        beginDragOrSelect(x, y);
        return;
      }
      var pt = toChartPoint(x, y);
      if (activeTool === 'hline' || activeTool === 'vline') {
        drawings.push({ type: activeTool, p1: pt, p2: pt, color: activeLineColor });
        selectedIdx = drawings.length - 1;
        updateSelBar();
        window.saveDrawings(false);
        window.setDrawTool('cursor');
        redraw();
        return;
      }
      draft = { type: activeTool, p1: pt, p2: pt, color: activeLineColor };
      redraw();
    });

    wrap.addEventListener('mousemove', function(e) {
      var r = canvas.getBoundingClientRect();
      var x = e.clientX - r.left;
      var y = e.clientY - r.top;
      if (moveActiveDrag(x, y)) return;
      if (activeTool === 'cursor' || activeTool === 'edit' || activeTool === 'erase') {
        var hit = hitTestDrawing(x, y);
        if (hit) {
          wrap.style.cursor = activeTool === 'erase' ? 'not-allowed' : (hit.part === 'body' ? 'grab' : 'pointer');
        } else {
          wrap.style.cursor = '';
        }
      }
    });

    window.addEventListener('mouseup', endActiveDrawOrDrag);

    wrap.addEventListener('touchstart', function(e) {
      if (!e.touches || e.touches.length !== 1) return;
      var targetEl = e.target;
      if (targetEl && targetEl.closest && (targetEl.closest('#tv-sel-bar') || targetEl.closest('#tv-action-bar') || targetEl.closest('#tv-color-pop') || targetEl.closest('#tv-ind-rows'))) return;
      var t = e.touches[0];
      var r = canvas.getBoundingClientRect();
      var x = t.clientX - r.left;
      var y = t.clientY - r.top;
      if (activeTool === 'cursor' || activeTool === 'edit' || activeTool === 'erase') {
        if (beginDragOrSelect(x, y)) {
          e.preventDefault();
          e.stopPropagation();
        }
        return;
      }
      var pt = toChartPoint(x, y);
      if (activeTool === 'hline' || activeTool === 'vline') {
        drawings.push({ type: activeTool, p1: pt, p2: pt, color: activeLineColor });
        selectedIdx = drawings.length - 1;
        updateSelBar();
        window.saveDrawings(false);
        window.setDrawTool('cursor');
        redraw();
      } else {
        draft = { type: activeTool, p1: pt, p2: pt, color: activeLineColor };
        redraw();
      }
      e.preventDefault();
      e.stopPropagation();
    }, { capture: true, passive: false });

    wrap.addEventListener('touchmove', function(e) {
      if (!dragState && !draft) return;
      if (!e.touches || e.touches.length !== 1) return;
      var t = e.touches[0];
      var r = canvas.getBoundingClientRect();
      moveActiveDrag(t.clientX - r.left, t.clientY - r.top);
      e.preventDefault();
    }, { passive: false });

    window.addEventListener('touchend', endActiveDrawOrDrag);

    window.addEventListener('keydown', function(e) {
      if ((e.key === 'Delete' || e.key === 'Backspace') && selectedIdx >= 0 && selectedIdx < drawings.length) {
        window.deleteSelectedDrawing();
      }
    });

    var requestedBeforeTs = {};
    chart.timeScale().subscribeVisibleTimeRangeChange(redraw);
    chart.timeScale().subscribeVisibleLogicalRangeChange(function(range) {
      if (range && range.from < 60 && candles.length > 0) {
        var firstTs = candles[0].time;
        if (!requestedBeforeTs[firstTs]) {
          requestedBeforeTs[firstTs] = true;
          try {
            window.parent.postMessage({ type: 'loadOlder', beforeSec: firstTs }, '*');
          } catch (_) {}
        }
      }
    });

    if (candles.length > 105) {
      chart.timeScale().setVisibleLogicalRange({
        from: candles.length - 92,
        to: candles.length + 6,
      });
    } else {
      chart.timeScale().fitContent();
    }
    setTimeout(syncCanvasSize, 40);
    window.addEventListener('resize', syncCanvasSize);
    if (typeof ResizeObserver !== 'undefined') {
      new ResizeObserver(syncCanvasSize).observe(container);
    }

    window.addEventListener('message', function(evt) {
      try {
        var msg = typeof evt.data === 'string' ? JSON.parse(evt.data) : evt.data;
        if (!msg) return;
        if (msg.type === 'setModalLock') {
          var locked = !!msg.locked;
          chart.applyOptions({
            handleScroll: locked ? false : { mouseWheel: true, pressedMouseMove: true, horzTouchDrag: true, vertTouchDrag: true },
            handleScale: locked ? false : { mouseWheel: true, pinch: true, axisPressedMouseMove: { time: true, price: true }, axisDoubleClickReset: true }
          });
          return;
        }
        if (msg.type === 'replaceDataPreserveRange' && Array.isArray(msg.candles)) {
          var prevRange = chart.timeScale().getVisibleLogicalRange();
          var added = msg.addedCount || 0;
          candles = msg.candles;
          lines = msg.lines || lines;
          vols = msg.vols || vols;
          ema9s = msg.ema9 || ema9s;
          emas = msg.emas || emas;
          ema50s = msg.ema50 || ema50s;
          sma20s = msg.sma20 || sma20s;
          sma50s = msg.sma50 || sma50s;
          sma200s = msg.sma200 || sma200s;
          vwaps = msg.vwap || vwaps;
          rsis = msg.rsi || rsis;
          bbUp = msg.bbUp || bbUp;
          bbLo = msg.bbLo || bbLo;
          donUp = msg.donUp || donUp;
          donLo = msg.donLo || donLo;
          stUp = msg.stUp || stUp;
          stDown = msg.stDown || stDown;
          macdLine = msg.macdLine || macdLine;
          macdSig = msg.macdSignal || macdSig;
          macdHist = msg.macdHist || macdHist;
          mainSeries.setData(isOhlcType ? candles : lines);
          indexCandleBounds();
          if (msg.markers) applyBoldMarkers(msg.markers);
          if (volSeries) volSeries.setData(vols);
          if (ema9Series) ema9Series.setData(ema9s);
          if (emaSeries) emaSeries.setData(emas);
          if (ema50Series) ema50Series.setData(ema50s);
          if (sma20Series) sma20Series.setData(sma20s);
          if (sma50Series) sma50Series.setData(sma50s);
          if (sma200Series) sma200Series.setData(sma200s);
          if (vwapSeries) vwapSeries.setData(vwaps);
          if (rsiSeries) rsiSeries.setData(rsis);
          if (stUpSeries) stUpSeries.setData(stUp);
          if (stDownSeries) stDownSeries.setData(stDown);
          if (donUpSeries && donLoSeries) { donUpSeries.setData(donUp); donLoSeries.setData(donLo); }
          if (macdHistSeries) macdHistSeries.setData(macdHist);
          if (macdLineSeries) macdLineSeries.setData(macdLine);
          if (macdSigSeries) macdSigSeries.setData(macdSig);
          if (bbUpperSeries && bbLowerSeries) {
            bbUpperSeries.setData(bbUp);
            bbLowerSeries.setData(bbLo);
          }
          if (Array.isArray(msg.customOverlays)) {
            for (var k = 0; k < msg.customOverlays.length; k++) {
              var co = msg.customOverlays[k];
              if (customSeriesMap[co.id]) customSeriesMap[co.id].setData(co.points || []);
            }
          }
          if (prevRange && added > 0) {
            chart.timeScale().setVisibleLogicalRange({
              from: prevRange.from + added,
              to: prevRange.to + added,
            });
          }
          redraw();
          return;
        }
        if (msg.type === 'tick' && candles.length > 0) {
          var lastBar = candles[candles.length - 1];
          var targetTime = lastBar.time;
          if (msg.time && msg.time > lastBar.time) {
            lastBar = { time: msg.time, open: msg.open, high: msg.high, low: msg.low, close: msg.close };
            candles.push(lastBar);
            targetTime = msg.time;
          } else {
            lastBar.open = msg.open;
            lastBar.high = msg.high;
            lastBar.low = msg.low;
            lastBar.close = msg.close;
          }
          if (isOhlcType) {
            mainSeries.update({ time: targetTime, open: msg.open, high: msg.high, low: msg.low, close: msg.close });
          } else {
            mainSeries.update({ time: targetTime, value: msg.close });
          }
          var sellEl = document.getElementById('leg-sell-px');
          var buyEl = document.getElementById('leg-buy-px');
          if (sellEl) sellEl.textContent = msg.close.toFixed(2);
          if (buyEl) buyEl.textContent = msg.close.toFixed(2);
          updateLegend(lastBar, null, null, null, null, null, null);
          redraw();
        }
      } catch (_) {}
    });
  })();
</script>
</body>
</html>
''';
  }

  String _buildVerticalIndicatorRowsHtml({required bool dark, required String textHex, required String subHex}) {
    final buf = StringBuffer();
    String rowHtml({
      required String category,
      required String id,
      required String dotColor,
      required String label,
      String? valueId,
      bool hidden = false,
      bool hasSettings = true,
      bool hasCode = false,
    }) {
      final safeLabel = const HtmlEscape().convert(label);
      final safeId = const HtmlEscape().convert(id);
      final hidCls = hidden ? ' is-hidden' : '';
      final eyeTitle = hidden ? 'Show' : 'Hide';
      final eyeGlyph = hidden ? '🚫' : '👁';
      final valSpan = valueId != null ? '<span class="tv-ind-val" id="$valueId"></span>' : '';
      final setBtn = hasSettings
          ? '<button class="tv-ind-btn" title="Settings" onclick="indAction(\'settings\',\'$category\',\'$safeId\')">⚙</button>'
          : '';
      final codeBtn = hasCode
          ? '<button class="tv-ind-btn" title="Source Code" onclick="indAction(\'code\',\'$category\',\'$safeId\')">{}</button>'
          : '';
      return '<div class="tv-ind-row$hidCls">'
          '<span class="tv-ind-dot" style="background:$dotColor;"></span>'
          '<span class="tv-ind-name" title="$safeLabel">$safeLabel</span>'
          '$valSpan'
          '<span class="tv-ind-actions">'
          '<button class="tv-ind-btn" title="$eyeTitle" onclick="indAction(\'toggleHide\',\'$category\',\'$safeId\')">$eyeGlyph</button>'
          '$setBtn'
          '$codeBtn'
          '<button class="tv-ind-btn del" title="Remove" onclick="indAction(\'delete\',\'$category\',\'$safeId\')">🗑</button>'
          '</span>'
          '</div>';
    }

    if (_showEma) {
      buf.write(rowHtml(
        category: 'builtin',
        id: 'ema',
        dotColor: '#f59e0b',
        label: 'EMA ($_emaFastLen, $_emaSlowLen)',
        valueId: 'leg-ema',
        hidden: _hiddenBuiltIns.contains('ema'),
      ));
    }
    if (_showEma50) {
      buf.write(rowHtml(
        category: 'builtin',
        id: 'ema50',
        dotColor: '#a855f7',
        label: 'EMA ($_ema50Len)',
        valueId: 'leg-ema50',
        hidden: _hiddenBuiltIns.contains('ema50'),
      ));
    }
    if (_showSma) {
      buf.write(rowHtml(
        category: 'builtin',
        id: 'sma',
        dotColor: '#f97316',
        label: 'SMA ($_smaFastLen, $_smaSlowLen)',
        hidden: _hiddenBuiltIns.contains('sma'),
      ));
    }
    if (_showSma200) {
      buf.write(rowHtml(
        category: 'builtin',
        id: 'sma200',
        dotColor: '#7c3aed',
        label: 'SMA (200)',
        hidden: _hiddenBuiltIns.contains('sma200'),
        hasSettings: false,
      ));
    }
    if (_showVwap) {
      buf.write(rowHtml(
        category: 'builtin',
        id: 'vwap',
        dotColor: '#ec4899',
        label: 'VWAP',
        valueId: 'leg-vwap',
        hidden: _hiddenBuiltIns.contains('vwap'),
        hasSettings: false,
      ));
    }
    if (_showBb) {
      buf.write(rowHtml(
        category: 'builtin',
        id: 'bb',
        dotColor: '#60a5fa',
        label: 'BB ($_bbLen, ${_bbMult.toStringAsFixed(1)})',
        hidden: _hiddenBuiltIns.contains('bb'),
      ));
    }
    if (_showSupertrend) {
      buf.write(rowHtml(
        category: 'builtin',
        id: 'supertrend',
        dotColor: '#089981',
        label: 'Supertrend ($_stLen, ${_stMult.toStringAsFixed(1)})',
        hidden: _hiddenBuiltIns.contains('supertrend'),
      ));
    }
    if (_showDonchian) {
      buf.write(rowHtml(
        category: 'builtin',
        id: 'donchian',
        dotColor: '#06b6d4',
        label: 'Donchian ($_donLen)',
        hidden: _hiddenBuiltIns.contains('donchian'),
      ));
    }
    if (_showPivots) {
      buf.write(rowHtml(
        category: 'builtin',
        id: 'pivots',
        dotColor: '#f59e0b',
        label: 'CPR Pivots (R1/PP/S1)',
        hidden: _hiddenBuiltIns.contains('pivots'),
        hasSettings: false,
      ));
    }
    if (_showOiLevels) {
      buf.write(rowHtml(
        category: 'builtin',
        id: 'oi',
        dotColor: '#dc2626',
        label: 'Option OI Call/Put Walls',
        hidden: _hiddenBuiltIns.contains('oi'),
        hasSettings: false,
      ));
    }
    if (_showPatterns) {
      buf.write(rowHtml(
        category: 'builtin',
        id: 'patterns',
        dotColor: '#059669',
        label: 'Candlestick Patterns',
        hidden: _hiddenBuiltIns.contains('patterns'),
        hasSettings: false,
      ));
    }
    if (_strategySupertrend) {
      buf.write(rowHtml(
        category: 'builtin',
        id: 'strat_st',
        dotColor: '#10b981',
        label: 'Strat: Supertrend ($_stLen, ${_stMult.toStringAsFixed(1)})',
        hidden: _hiddenBuiltIns.contains('strat_st'),
      ));
    }
    if (_strategyEmaCross) {
      buf.write(rowHtml(
        category: 'builtin',
        id: 'strat_ema',
        dotColor: '#38bdf8',
        label: 'Strat: EMA ($_emaFastLen/$_emaSlowLen) Cross',
        hidden: _hiddenBuiltIns.contains('strat_ema'),
        hasSettings: false,
      ));
    }
    if (_showRsi) {
      buf.write(rowHtml(
        category: 'builtin',
        id: 'rsi',
        dotColor: '#8b5cf6',
        label: 'RSI (14)',
        hidden: _hiddenBuiltIns.contains('rsi'),
        hasSettings: false,
      ));
    }
    if (_showMacd) {
      buf.write(rowHtml(
        category: 'builtin',
        id: 'macd',
        dotColor: '#2962FF',
        label: 'MACD (12, 26, 9)',
        hidden: _hiddenBuiltIns.contains('macd'),
        hasSettings: false,
      ));
    }
    for (final s in _importedScripts.where((x) => x.enabled)) {
      buf.write(rowHtml(
        category: 'imported',
        id: s.id,
        dotColor: s.colorHex,
        label: '${s.name} (${s.period})',
        hidden: s.hidden,
        hasSettings: true,
        hasCode: true,
      ));
    }
    for (final s in _activeMarketplaceScripts.where((x) => x.enabled)) {
      buf.write(rowHtml(
        category: 'marketplace',
        id: s.id,
        dotColor: s.colorHex,
        label: '${s.name} (${s.period})',
        hidden: s.hidden,
        hasSettings: true,
        hasCode: true,
      ));
    }
    return buf.toString();
  }

  Widget _buildTradingViewWidget({String suffix = 'main'}) {
    final activeCustSig = [
      ..._importedScripts.where((s) => s.enabled),
      ..._activeMarketplaceScripts.where((s) => s.enabled),
    ].map((s) => '${s.id}_${s.period}_${s.multiplier}_${s.colorHex}_${s.hidden}').join(',');
    final indSig = '$_showEma-$_showEma50-$_showSma-$_showSma200-$_showVwap-$_showBb-$_showSupertrend-$_showDonchian-$_showPivots-$_showPatterns-$_showOiLevels-$_showFundamentals-$_strategySupertrend-$_strategyEmaCross-$_showVolume-$_showRsi-$_showMacd-${_hiddenBuiltIns.join('.')}-$_emaFastLen-$_emaSlowLen-$_ema50Len-$_smaFastLen-$_smaSlowLen-$_bbLen-$_bbMult-$_stLen-$_stMult-$_donLen-$activeCustSig';
    final viewId = 'py-tv-live-$suffix-${_selectedInstrument.tradingSymbol}-$_timeframe-$_chartType-$indSig-$_tvDarkTheme-$_tvViewNonce';
    final htmlDoc = _buildTradingViewHtml();
    // ignore: undefined_prefixed_name
    ui_web.platformViewRegistry.registerViewFactory(viewId, (int viewIdNum) {
      final iframe = html.IFrameElement()
        ..style.border = 'none'
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.display = 'block'
        ..style.overflow = 'hidden'
        ..style.borderRadius = '8px'
        ..style.pointerEvents = _openDialogDepth > 0 ? 'none' : 'auto'
        ..srcdoc = htmlDoc;
      _tvIframe = iframe;
      if (_openDialogDepth > 0) {
        Future.microtask(() => _applyDomIframePointerBlock(true));
      }
      return iframe;
    });
    return IgnorePointer(
      ignoring: _openDialogDepth > 0,
      child: ClipRect(child: HtmlElementView(key: ValueKey(viewId), viewType: viewId)),
    );
  }

  void _openFullScreenChartDialog() {
    showDialog(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: _tvDarkTheme ? const Color(0xFF131722) : Colors.white,
        child: Scaffold(
          backgroundColor: _tvDarkTheme ? const Color(0xFF131722) : Colors.white,
          body: Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: _tvDarkTheme ? const Color(0xFF1E222D) : const Color(0xFFF8FAFC),
                  border: Border(bottom: BorderSide(color: _tvDarkTheme ? const Color(0xFF2A2E39) : const Color(0xFFE2E8F0))),
                ),
                child: Row(
                  children: [
                    Text(
                      '${_selectedInstrument.name}  •  ₹${_currentLtp.toStringAsFixed(2)}  •  $_timeframe',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: _tvDarkTheme ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: Icon(Icons.fullscreen_exit_rounded, color: _tvDarkTheme ? Colors.white : const Color(0xFF0F172A)),
                      tooltip: 'Exit Full Screen',
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _chartEngineMode == 0
                    ? _buildTradingViewWidget(suffix: 'fs_${DateTime.now().millisecondsSinceEpoch}')
                    : CustomPaint(
                        painter: _PanchayagnamCandlestickPainter(
                          candles: _candles,
                          chartType: _chartType,
                          showEma: _showEma,
                          showVolume: _showVolume,
                          hoverPos: _hoverPos,
                          currentLtp: _currentLtp,
                          onHoverCandleChanged: (_) {},
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Generates authentic, realistic continuous OHLC candles starting strictly at 09:15 AM IST market open
  List<ChartCandle> _generateRealisticCandles(double basePrice, String tf) {
    final List<ChartCandle> list = [];
    final rand = math.Random(_selectedInstrument.name.hashCode + tf.hashCode);

    final now = DateTime.now();
    // Resolve Indian trading session date (skip weekends)
    DateTime sessionDate = DateTime(now.year, now.month, now.day);
    if (sessionDate.weekday == DateTime.saturday) {
      sessionDate = sessionDate.subtract(const Duration(days: 1));
    } else if (sessionDate.weekday == DateTime.sunday) {
      sessionDate = sessionDate.subtract(const Duration(days: 2));
    }

    // Indian stock exchange (NSE/BSE) trading session strictly starts at 09:15 AM IST
    final sessionStart = DateTime(sessionDate.year, sessionDate.month, sessionDate.day, 9, 15);

    int stepMins;
    int count;
    switch (tf) {
      case '1m':
        stepMins = 1;
        count = 360;
        break;
      case '5m':
        stepMins = 5;
        count = 300;
        break;
      case '15m':
        stepMins = 15;
        count = 240;
        break;
      case '1h':
        stepMins = 60;
        count = 160;
        break;
      case '1D':
      default:
        stepMins = 1440;
        count = 180;
        break;
    }

    final List<DateTime> timestamps = [];
    if (tf == '1D') {
      DateTime cur = sessionDate;
      while (timestamps.length < count) {
        if (cur.weekday != DateTime.saturday && cur.weekday != DateTime.sunday) {
          timestamps.add(cur);
        }
        cur = cur.subtract(const Duration(days: 1));
      }
      timestamps.sort();
    } else {
      DateTime dayCursor = sessionDate;
      while (timestamps.length < count) {
        if (dayCursor.weekday != DateTime.saturday && dayCursor.weekday != DateTime.sunday) {
          final daySlots = <DateTime>[];
          DateTime slot = DateTime(dayCursor.year, dayCursor.month, dayCursor.day, 9, 15);
          final closeSlot = DateTime(dayCursor.year, dayCursor.month, dayCursor.day, 15, 30);
          while (!slot.isAfter(closeSlot)) {
            if (!slot.isAfter(now)) daySlots.add(slot);
            slot = slot.add(Duration(minutes: stepMins));
          }
          for (int k = daySlots.length - 1; k >= 0 && timestamps.length < count; k--) {
            timestamps.add(daySlots[k]);
          }
        }
        dayCursor = dayCursor.subtract(const Duration(days: 1));
      }
      timestamps.sort();
    }

    double runningPrice = basePrice * (0.94 + (rand.nextDouble() * 0.04));

    for (int i = 0; i < timestamps.length; i++) {
      final t = timestamps[i];
      final trendDrift = math.sin((i / timestamps.length) * math.pi * 4) * (basePrice * 0.0012);
      final volatility = (basePrice * 0.0035) * (0.7 + rand.nextDouble() * 0.8);

      final open = runningPrice;
      final change = (rand.nextDouble() - 0.48) * volatility + trendDrift;
      final close = double.parse((open + change).toStringAsFixed(2));

      final wickUp = rand.nextDouble() * (volatility * 0.6);
      final wickDown = rand.nextDouble() * (volatility * 0.6);
      final high = double.parse((math.max(open, close) + wickUp).toStringAsFixed(2));
      final low = double.parse((math.min(open, close) - wickDown).toStringAsFixed(2));

      final volume = 40000 + rand.nextInt(180000);

      list.add(ChartCandle(
        timestamp: t,
        open: open,
        high: high,
        low: low,
        close: close,
        volume: volume,
      ));

      runningPrice = close;
    }
    return list;
  }

  String _mapTimeframeToInterval(String tf) {
    switch (tf) {
      case '5m':
        return 'FIVE_MINUTE';
      case '15m':
        return 'FIFTEEN_MINUTE';
      case '1h':
        return 'ONE_HOUR';
      case '1D':
      default:
        return 'ONE_DAY';
    }
  }

  void _executeQuickTrade(String side) {
    final clean = _selectedInstrument.name.replaceAll(' ', '').toUpperCase();
    final tradableSym = clean == 'NIFTY50'
        ? 'NIFTYBEES'
        : (clean == 'BANKNIFTY' ? 'BANKBEES' : _selectedInstrument.tradingSymbol);
    final quoteSym = clean == 'NIFTY50' ? 'NIFTYBEES' : (clean == 'BANKNIFTY' ? 'BANKBEES' : clean);
    final liveLtp = LiveMarketDataService().getQuote(quoteSym)?.ltp ?? _currentLtp;
    _setDialogPointerBlock(true);
    OrderPlacementTicketDialog.show(
      context,
      symbol: tradableSym,
      token: (tradableSym == 'NIFTYBEES' || tradableSym == 'BANKBEES') ? null : _selectedInstrument.symbolToken,
      side: side,
      ltp: liveLtp,
      lotSize: 1,
      category: _selectedInstrument.instrumentType == 'EQUITY' ? 'EQUITY' : 'EQUITY',
    ).whenComplete(() => _setDialogPointerBlock(false));
  }

  static const Set<String> _mcxCommodities = {
    'GOLD',
    'GOLDM',
    'GOLDPETAL',
    'GOLDGUINEA',
    'SILVER',
    'SILVERM',
    'SILVERMIC',
    'CRUDEOIL',
    'CRUDEOILM',
    'NATURALGAS',
    'NATGASMINI',
    'COPPER',
    'ZINC',
    'ZINCMINI',
    'ALUMINIUM',
    'LEAD',
    'NICKEL',
  };

  static ScripInfo _buildScripFromQuery(String raw) {
    var upper = raw.trim().toUpperCase().replaceAll(' ', '');
    String? explicitEx;
    if (upper.startsWith('MCX:')) {
      explicitEx = 'MCX';
      upper = upper.substring(4);
    } else if (upper.startsWith('BSE:')) {
      explicitEx = 'BSE';
      upper = upper.substring(4);
    } else if (upper.startsWith('NSE:')) {
      explicitEx = 'NSE';
      upper = upper.substring(4);
    }
    upper = upper.replaceAll('-EQ', '');
    if (upper.length > 3 && upper.endsWith('MCX')) {
      final candidate = upper.substring(0, upper.length - 3);
      if (_mcxCommodities.contains(candidate) ||
          candidate.startsWith('GOLD') ||
          candidate.startsWith('SILVER') ||
          candidate.startsWith('CRUDE') ||
          candidate.startsWith('NATURAL') ||
          candidate.startsWith('NATGAS')) {
        upper = candidate;
        explicitEx ??= 'MCX';
      }
    }
    final isMcx = explicitEx == 'MCX' || _mcxCommodities.contains(upper);
    final isBse = explicitEx == 'BSE' || upper == 'SENSEX' || upper == 'BANKEX';
    final ex = isMcx ? 'MCX' : (isBse ? 'BSE' : 'NSE');
    final isIndex = upper == 'NIFTY' ||
        upper == 'NIFTY50' ||
        upper == 'BANKNIFTY' ||
        upper == 'SENSEX' ||
        upper == 'FINNIFTY' ||
        upper == 'MIDCPNIFTY' ||
        upper == 'BANKEX';
    return ScripInfo(
      tradingSymbol: (isMcx || isIndex) ? upper : '$upper-EQ',
      exchange: ex,
      symbolToken: '',
      instrumentType: isMcx ? 'COMMODITY' : (isIndex ? 'INDEX' : 'EQUITY'),
      lotSize: 1,
      name: upper,
      tickSize: 0.05,
    );
  }

  void _selectChartInstrument(ScripInfo scrip, {double? knownLtp}) {
    final upperName = scrip.name.trim().toUpperCase();
    final upperEx = scrip.exchange.trim().toUpperCase();
    final existingIdx = _chartInstruments.indexWhere(
      (e) => e.name.toUpperCase() == upperName && e.exchange.toUpperCase() == upperEx,
    );
    late ScripInfo target;
    if (existingIdx >= 0) {
      target = _chartInstruments[existingIdx];
    } else {
      _chartInstruments.insert(math.min(4, _chartInstruments.length), scrip);
      target = scrip;
    }
    if (knownLtp != null && knownLtp > 0) {
      _basePrices[target.name] = knownLtp;
    }
    setState(() => _selectedInstrument = target);
    _loadCandlesForSelected();
  }

  void _openIndianStockSearchDialog() {
    final searchCtrl = TextEditingController();
    Timer? debounce;
    List<Map<String, dynamic>> remoteMatches = [];
    bool searching = false;

    _setDialogPointerBlock(true);
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlg) {
          final q = searchCtrl.text.trim().toUpperCase();
          final parsedQuery = _buildScripFromQuery(q);
          final normalizedQ = q.replaceAll('MCX:', '').replaceAll(' ', '');
          final localMatches = _chartInstruments.where((s) {
            if (q.isEmpty) return true;
            return s.name.toUpperCase().contains(q) ||
                s.tradingSymbol.toUpperCase().contains(q) ||
                s.name.toUpperCase().contains(parsedQuery.name) ||
                ('${s.name}${s.exchange}').toUpperCase().contains(normalizedQ);
          }).toList();

          return AlertDialog(
            insetPadding: EdgeInsets.symmetric(horizontal: MediaQuery.sizeOf(ctx).width < 600 ? 12 : 40, vertical: 20),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            titlePadding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
            contentPadding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
            title: const Row(
              children: [
                Icon(Icons.search_rounded, color: Color(0xFF059669)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Search Stock / Commodity (NSE / BSE / MCX)',
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: math.min(480.0, MediaQuery.sizeOf(ctx).width * 0.90),
              height: math.min(410.0, MediaQuery.sizeOf(ctx).height * 0.65),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: searchCtrl,
                    autofocus: true,
                    decoration: InputDecoration(
                      hintText: 'Type e.g. GOLDM, SILVER, CRUDEOIL, NIFTY, RELIANCE...',
                      prefixIcon: const Icon(Icons.candlestick_chart_rounded, size: 18),
                      suffixIcon: searching
                          ? const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)))
                          : null,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      isDense: true,
                    ),
                    onSubmitted: (val) {
                      if (val.trim().length >= 2) {
                        final target = _buildScripFromQuery(val);
                        Navigator.pop(ctx);
                        _selectChartInstrument(target);
                      }
                    },
                    onChanged: (val) {
                      setDlg(() {});
                      debounce?.cancel();
                      final clean = val.trim();
                      if (clean.length >= 2) {
                        debounce = Timer(const Duration(milliseconds: 260), () async {
                          if (!ctx.mounted) return;
                          setDlg(() => searching = true);
                          final hits = await LiveMarketDataService().searchInstruments(clean, exchange: 'ALL');
                          if (ctx.mounted) {
                            setDlg(() {
                              remoteMatches = hits;
                              searching = false;
                            });
                          }
                        });
                      } else {
                        setDlg(() {
                          remoteMatches = [];
                          searching = false;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  if (q.length >= 2)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _selectChartInstrument(parsedQuery);
                        },
                        icon: const Icon(Icons.show_chart_rounded, size: 16),
                        label: Text(
                          'Open ${parsedQuery.exchange}:${parsedQuery.name} Live Chart',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  Expanded(
                    child: ListView(
                      children: [
                        if (remoteMatches.isNotEmpty) ...[
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 4),
                            child: Text('LIVE EXCHANGE RESULTS', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF059669))),
                          ),
                          ...remoteMatches.map((item) {
                            final sym = (item['symbol'] ?? '').toString().toUpperCase();
                            final exch = (item['exchange'] ?? 'NSE').toString().toUpperCase();
                            final tradSym = (item['tradingSymbol'] ?? (exch == 'MCX' ? sym : '$sym-EQ')).toString().toUpperCase();
                            final tok = (item['token'] ?? '').toString();
                            final ltp = (item['ltp'] as num?)?.toDouble() ?? 0.0;
                            final isMcx = exch == 'MCX';
                            return ListTile(
                              dense: true,
                              leading: CircleAvatar(
                                radius: 15,
                                backgroundColor: isMcx ? const Color(0xFFFEF3C7) : const Color(0xFFECFDF5),
                                child: Text(
                                  sym.isNotEmpty ? sym[0] : 'N',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: isMcx ? const Color(0xFFD97706) : const Color(0xFF059669),
                                  ),
                                ),
                              ),
                              title: Text(sym, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                              subtitle: Text('$exch • $tradSym', style: const TextStyle(fontSize: 11)),
                              trailing: ltp > 0 ? Text('₹${ltp.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)) : const Icon(Icons.arrow_forward_ios_rounded, size: 13),
                              onTap: () {
                                Navigator.pop(ctx);
                                _selectChartInstrument(
                                  ScripInfo(
                                    tradingSymbol: tradSym,
                                    exchange: exch,
                                    symbolToken: tok,
                                    instrumentType: isMcx ? 'COMMODITY' : 'EQUITY',
                                    lotSize: 1,
                                    name: sym,
                                    tickSize: 0.05,
                                  ),
                                  knownLtp: ltp,
                                );
                              },
                            );
                          }),
                          const Divider(),
                        ],
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 4),
                          child: Text('POPULAR STOCKS, INDICES & MCX COMMODITIES', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF64748B))),
                        ),
                        ...localMatches.map((item) {
                          final qte = LiveMarketDataService().getQuote(item.name) ?? LiveMarketDataService().getQuote(item.tradingSymbol.replaceAll('-EQ', ''));
                          final ltp = (qte != null && qte.ltp > 0) ? qte.ltp : (_basePrices[item.name] ?? 0.0);
                          final isIdx = item.instrumentType == 'INDEX';
                          final isMcx = item.exchange == 'MCX' || item.instrumentType == 'COMMODITY';
                          return ListTile(
                            dense: true,
                            leading: CircleAvatar(
                              radius: 15,
                              backgroundColor: isMcx
                                  ? const Color(0xFFFEF3C7)
                                  : (isIdx ? const Color(0xFFE0E7FF) : const Color(0xFFECFDF5)),
                              child: Text(
                                item.name[0],
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: isMcx
                                      ? const Color(0xFFD97706)
                                      : (isIdx ? const Color(0xFF3730A3) : const Color(0xFF059669)),
                                ),
                              ),
                            ),
                            title: Text(item.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                            subtitle: Text('${item.exchange} ${item.instrumentType}', style: const TextStyle(fontSize: 11)),
                            trailing: ltp > 0 ? Text('₹${ltp.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)) : null,
                            onTap: () {
                              Navigator.pop(ctx);
                              _selectChartInstrument(item, knownLtp: ltp);
                            },
                          );
                        }),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            ],
          );
        },
      ),
    ).whenComplete(() => _setDialogPointerBlock(false));
  }

  void _openChartStyleDialog() {
    _setDialogPointerBlock(true);
    const styles = [
      ('Candles', 'Candles', Icons.candlestick_chart_rounded),
      ('Hollow', 'Hollow Candles', Icons.candlestick_chart_outlined),
      ('Bars', 'OHLC Bars', Icons.bar_chart_rounded),
      ('Line', 'Line', Icons.show_chart_rounded),
      ('Area', 'Area', Icons.area_chart_rounded),
    ];
    showDialog<void>(
      context: context,
      barrierColor: Colors.black38,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text('Chart Style', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        content: SizedBox(
          width: 280,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: styles.map((s) {
              final sel = _chartType == s.$1;
              return ListTile(
                dense: true,
                leading: Icon(s.$3, color: sel ? const Color(0xFF2962FF) : const Color(0xFF475569)),
                title: Text(s.$2, style: TextStyle(fontWeight: sel ? FontWeight.w800 : FontWeight.w600, color: sel ? const Color(0xFF2962FF) : const Color(0xFF0F172A))),
                trailing: sel ? const Icon(Icons.check_rounded, color: Color(0xFF2962FF), size: 18) : null,
                onTap: () {
                  setState(() => _chartType = s.$1);
                  Navigator.pop(ctx);
                },
              );
            }).toList(),
          ),
        ),
      ),
    ).whenComplete(() => _setDialogPointerBlock(false));
  }

  void _openImportOutsideScriptDialog({
    required String defaultSection,
    required VoidCallback onImported,
    _ImportedIndicatorScript? existingScript,
  }) {
    final nameCtrl = TextEditingController(text: existingScript?.name ?? '');
    final codeCtrl = TextEditingController(text: existingScript?.rawCode ?? '');
    String selectedSection = existingScript?.sourceSection ?? defaultSection; // 'purchased' | 'my_scripts'
    String fallbackKind = existingScript?.plotKind ?? 'ema'; // 'ema' | 'sma' | 'vwap' | 'supertrend' | 'strategy_ema'
    int periodVal = existingScript?.period ?? 21;
    String colorHex = existingScript?.colorHex ?? '#0ea5e9';
    String? fileStatus;
    PineExecutionResult? testPreview;

    List<Map<String, dynamic>> currentCandleMaps() {
      final map = <int, Map<String, dynamic>>{};
      for (final c in _candles) {
        final tSec = (c.timestamp.millisecondsSinceEpoch ~/ 1000) + 19800;
        map[tSec] = {
          'time': tSec,
          'open': c.open,
          'high': c.high,
          'low': c.low,
          'close': c.close,
          'volume': c.volume,
        };
      }
      final keys = map.keys.toList()..sort();
      return [for (final k in keys) map[k]!];
    }

    PineExecutionResult runPreview() {
      final raw = codeCtrl.text.trim().isEmpty
          ? 'indicator("${nameCtrl.text.trim().isEmpty ? 'Custom Script' : nameCtrl.text.trim()}", overlay=true)\nplot(ta.ema(close, $periodVal), title="EMA($periodVal)", color=$colorHex)'
          : codeCtrl.text;
      return PineScriptInterpreter.execute(
        code: raw,
        candles: currentCandleMaps(),
        fallbackName: nameCtrl.text.trim().isEmpty ? 'Custom Script' : nameCtrl.text.trim(),
        fallbackPlotKind: fallbackKind,
        fallbackPeriod: periodVal,
        defaultColorHex: colorHex,
      );
    }

    const presets = <({String label, String name, String code})>[
      (
        label: 'EMA 9/21 Crossover',
        name: 'EMA 9/21 Live Strategy',
        code: '//@version=5\n'
            'strategy("EMA 9/21 Live Strategy", overlay=true)\n'
            'fast = ta.ema(close, 9)\n'
            'slow = ta.ema(close, 21)\n'
            'plot(fast, title="EMA 9", color=color.green, linewidth=2)\n'
            'plot(slow, title="EMA 21", color=color.red, linewidth=2)\n'
            'if ta.crossover(fast, slow)\n'
            '    strategy.entry("Buy", strategy.long)\n'
            'if ta.crossunder(fast, slow)\n'
            '    strategy.entry("Sell", strategy.short)',
      ),
      (
        label: 'Supertrend (10,3)',
        name: 'Supertrend (10, 3) Pro',
        code: '//@version=5\n'
            'strategy("Supertrend (10, 3) Pro", overlay=true)\n'
            '[st, dir] = ta.supertrend(3, 10)\n'
            'plot(st, title="Supertrend", color=color.blue, linewidth=2)\n'
            'plotshape(dir < 0 and dir[1] > 0, title="BUY", location=location.belowbar, color=color.green)\n'
            'plotshape(dir > 0 and dir[1] < 0, title="SELL", location=location.abovebar, color=color.red)',
      ),
      (
        label: 'RSI (14) Oscillator',
        name: 'RSI 14 Signal Pane',
        code: '//@version=5\n'
            'indicator("RSI 14 Signal Pane", overlay=false)\n'
            'r = ta.rsi(close, 14)\n'
            'plot(r, title="RSI(14)", color=color.purple, linewidth=2)\n'
            'hline(70, title="OB", color=color.red)\n'
            'hline(30, title="OS", color=color.green)\n'
            'plotshape(ta.crossover(r, 30), title="RSI BUY", location=location.belowbar, color=color.green)\n'
            'plotshape(ta.crossunder(r, 70), title="RSI SELL", location=location.abovebar, color=color.red)',
      ),
      (
        label: 'MACD (12,26,9)',
        name: 'MACD Signal Crossover',
        code: '//@version=5\n'
            'indicator("MACD Signal Crossover", overlay=false)\n'
            '[macdLine, sigLine, hist] = ta.macd(close, 12, 26, 9)\n'
            'plot(macdLine, title="MACD", color=color.blue)\n'
            'plot(sigLine, title="Signal", color=color.orange)\n'
            'plotshape(ta.crossover(macdLine, sigLine), title="MACD BUY", location=location.belowbar, color=color.green)\n'
            'plotshape(ta.crossunder(macdLine, sigLine), title="MACD SELL", location=location.abovebar, color=color.red)',
      ),
    ];

    _setDialogPointerBlock(true);
    showDialog<void>(
      context: context,
      barrierColor: Colors.black38,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlg) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: Row(
            children: [
              const Icon(Icons.file_download_outlined, color: Color(0xFF2962FF), size: 22),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Import External / Purchased Indicator Script',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: () => Navigator.pop(ctx),
              ),
            ],
          ),
          content: SizedBox(
            width: math.min(560.0, MediaQuery.sizeOf(ctx).width * 0.90),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: nameCtrl,
                          decoration: InputDecoration(
                            labelText: 'Script / Indicator Name (optional if in code)',
                            hintText: 'e.g. Institutional EMA 21 Pro / Purchased Algo',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(9)),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: () {
                          final upload = html.FileUploadInputElement()..accept = '.pine,.txt,.json,.js';
                          upload.onChange.listen((_) {
                            final files = upload.files;
                            if (files == null || files.isEmpty) return;
                            final f = files.first;
                            final reader = html.FileReader();
                            reader.onLoadEnd.listen((_) {
                              final txt = (reader.result ?? '').toString();
                              setDlg(() {
                                codeCtrl.text = txt;
                                if (nameCtrl.text.trim().isEmpty) {
                                  nameCtrl.text = f.name.replaceAll(RegExp(r'\.(pine|txt|json|js)$', caseSensitive: false), '');
                                }
                                fileStatus = 'Loaded ${f.name} (${txt.length} chars)';
                                testPreview = runPreview();
                              });
                            });
                            reader.readAsText(f);
                          });
                          upload.click();
                        },
                        icon: const Icon(Icons.upload_file_rounded, size: 16),
                        label: const Text('Upload File', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                  if (fileStatus != null) ...[
                    const SizedBox(height: 6),
                    Text(fileStatus!, style: const TextStyle(fontSize: 11, color: Color(0xFF059669), fontWeight: FontWeight.w700)),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: selectedSection,
                          decoration: InputDecoration(
                            labelText: 'Save Under',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(9)),
                            isDense: true,
                          ),
                          items: const [
                            DropdownMenuItem(value: 'purchased', child: Text('Purchased / Outside Script')),
                            DropdownMenuItem(value: 'my_scripts', child: Text('My Scripts')),
                          ],
                          onChanged: (v) => setDlg(() => selectedSection = v ?? 'purchased'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: fallbackKind,
                          decoration: InputDecoration(
                            labelText: 'Fallback Engine (if plotless)',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(9)),
                            isDense: true,
                          ),
                          items: const [
                            DropdownMenuItem(value: 'ema', child: Text('EMA Overlay')),
                            DropdownMenuItem(value: 'sma', child: Text('SMA Overlay')),
                            DropdownMenuItem(value: 'supertrend', child: Text('Supertrend Overlay')),
                            DropdownMenuItem(value: 'vwap', child: Text('VWAP Session')),
                            DropdownMenuItem(value: 'strategy_ema', child: Text('EMA Crossover Strategy')),
                          ],
                          onChanged: (v) => setDlg(() => fallbackKind = v ?? 'ema'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      SizedBox(
                        width: 140,
                        child: TextFormField(
                          initialValue: '$periodVal',
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'Default Period',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(9)),
                            isDense: true,
                          ),
                          onChanged: (v) {
                            final n = int.tryParse(v.trim());
                            if (n != null && n >= 2 && n <= 400) periodVal = n;
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Text('Color:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      const SizedBox(width: 8),
                      for (final cHex in const ['#0ea5e9', '#ec4899', '#10b981', '#f59e0b', '#8b5cf6', '#ef4444'])
                        GestureDetector(
                          onTap: () => setDlg(() => colorHex = cHex),
                          child: Container(
                            width: 22,
                            height: 22,
                            margin: const EdgeInsets.only(right: 6),
                            decoration: BoxDecoration(
                              color: Color(int.parse(cHex.replaceFirst('#', '0xFF'))),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: colorHex == cHex ? const Color(0xFF0F172A) : Colors.transparent,
                                width: 2.2,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text('Quick Pine Script Presets (Click to Load Real Script):', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF475569))),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: presets.map((p) => ActionChip(
                      label: Text(p.label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        setDlg(() {
                          nameCtrl.text = p.name;
                          codeCtrl.text = p.code;
                          testPreview = runPreview();
                        });
                      },
                    )).toList(),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: codeCtrl,
                    maxLines: 7,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                    decoration: InputDecoration(
                      labelText: 'Paste External / Purchased Pine Script (Executed Live Bar-by-Bar)',
                      hintText: '//@version=5\nindicator("Dual EMA + RSI Signals", overlay=true)\nfast = ta.ema(close, 9)\nslow = ta.ema(close, 21)\nplot(fast, title="EMA 9", color=color.green)\nplot(slow, title="EMA 21", color=color.red)\nplotshape(ta.crossover(fast, slow), title="BUY", location=location.belowbar)',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(9)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => setDlg(() => testPreview = runPreview()),
                        icon: const Icon(Icons.play_arrow_rounded, size: 17, color: Color(0xFF059669)),
                        label: Text('Run & Test on ${_selectedInstrument.name} Candles', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF059669))),
                      ),
                    ],
                  ),
                  if (testPreview != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFA7F3D0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('LIVE TEST OUTPUT (${_selectedInstrument.name} · ${_candles.length} bars): ${testPreview!.title}', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF065F46))),
                          const SizedBox(height: 3),
                          Text(
                            '${testPreview!.summary} • Latest Signal: ${testPreview!.lastSignal}',
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF047857)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton.icon(
              onPressed: () {
                final execPreview = runPreview();
                final rawText = codeCtrl.text.trim().isEmpty
                    ? 'indicator("${nameCtrl.text.trim().isEmpty ? 'Custom Script' : nameCtrl.text.trim()}", overlay=true)\nplot(ta.ema(close, $periodVal), title="EMA($periodVal)", color=$colorHex)'
                    : codeCtrl.text;
                final script = _parseExternalScript(
                  customName: nameCtrl.text.trim().isEmpty ? execPreview.title : nameCtrl.text.trim(),
                  rawCode: rawText,
                  sourceSection: selectedSection,
                  fallbackKind: fallbackKind,
                  fallbackPeriod: periodVal,
                  colorHex: colorHex,
                );
                setState(() {
                  if (existingScript != null) {
                    final idx = _importedScripts.indexWhere((x) => x.id == existingScript.id);
                    if (idx >= 0) {
                      _importedScripts[idx] = _ImportedIndicatorScript(
                        id: existingScript.id,
                        name: script.name,
                        sourceSection: script.sourceSection,
                        typeTag: script.typeTag,
                        author: script.author,
                        rawCode: script.rawCode,
                        plotKind: script.plotKind,
                        period: script.period,
                        multiplier: script.multiplier,
                        colorHex: script.colorHex,
                        enabled: true,
                      );
                    } else {
                      _importedScripts.insert(0, script);
                    }
                  } else {
                    _importedScripts.insert(0, script);
                  }
                  _tvViewNonce++;
                  _saveImportedScripts();
                });
                onImported();
                Navigator.pop(ctx);
                final hasOutput = execPreview.overlayPlots.isNotEmpty ||
                    execPreview.subPanePlots.isNotEmpty ||
                    execPreview.markers.isNotEmpty;
                ScaffoldMessenger.of(this.context).showSnackBar(
                  SnackBar(
                    content: Text(hasOutput
                        ? 'Executed "${script.name}" live on ${_selectedInstrument.name}: ${execPreview.summary}'
                        : 'Saved "${script.name}", but no plots generated: ${execPreview.summary}'),
                    backgroundColor: hasOutput ? const Color(0xFF059669) : const Color(0xFFD97706),
                  ),
                );
              },
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2962FF), foregroundColor: Colors.white),
              icon: const Icon(Icons.add_chart_rounded, size: 16),
              label: Text(existingScript != null ? 'Update & Apply Script' : 'Import & Apply to Chart', style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    ).whenComplete(() => _setDialogPointerBlock(false));
  }

  void _openIndicatorsDialog() {
    _setDialogPointerBlock(true);
    String activeSection = 'Technicals'; // 'My scripts' | 'Purchased' | 'Technicals' | 'Fundamentals' | "Editors' picks" | 'Top' | 'Trending' | 'Marketplace'
    String activePill = 'All'; // 'All' | 'Indicators' | 'Strategies' | 'Profiles' | 'Patterns' | 'Options'
    final searchCtrl = TextEditingController();

    showDialog<void>(
      context: context,
      barrierColor: Colors.black38,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlg) {
          final q = searchCtrl.text.trim().toLowerCase();

          // Unified TradingView-style Built-In + Community + Personal Script catalog
          final builtInItems = <({
            String id,
            String name,
            String subtitle,
            String section,
            String pill,
            String badge,
            bool active,
            VoidCallback toggle,
          })>[
            (
              id: 'ema9_20',
              name: 'EMA Cross (9 & 20 Moving Average Exponential)',
              subtitle: 'Fast momentum & trend alignment',
              section: 'Technicals',
              pill: 'Indicators',
              badge: 'BUILT-IN',
              active: _showEma,
              toggle: () => setState(() => _showEma = !_showEma),
            ),
            (
              id: 'ema50',
              name: 'Moving Average Exponential (EMA 50)',
              subtitle: 'Medium-term institutional trend line',
              section: 'Technicals',
              pill: 'Indicators',
              badge: 'BUILT-IN',
              active: _showEma50,
              toggle: () => setState(() => _showEma50 = !_showEma50),
            ),
            (
              id: 'sma20_50',
              name: 'Simple Moving Average Ribbon (SMA 20 / 50)',
              subtitle: 'Classic price trend smoothing',
              section: 'Technicals',
              pill: 'Indicators',
              badge: 'BUILT-IN',
              active: _showSma,
              toggle: () => setState(() => _showSma = !_showSma),
            ),
            (
              id: 'sma200',
              name: '200-Period Institutional SMA (SMA 200)',
              subtitle: 'Long-term bull / bear regime filter',
              section: 'Technicals',
              pill: 'Indicators',
              badge: 'BUILT-IN',
              active: _showSma200,
              toggle: () => setState(() => _showSma200 = !_showSma200),
            ),
            (
              id: 'vwap',
              name: 'VWAP (Volume Weighted Average Price)',
              subtitle: 'Intraday fair-value benchmark reset at 09:15 IST',
              section: 'Technicals',
              pill: 'Indicators',
              badge: 'TOP',
              active: _showVwap,
              toggle: () => setState(() => _showVwap = !_showVwap),
            ),
            (
              id: 'supertrend',
              name: 'Supertrend (ATR 10, Multiplier 3)',
              subtitle: 'Trailing stop & trend direction flips',
              section: 'Technicals',
              pill: 'Indicators',
              badge: "EDITORS' PICK",
              active: _showSupertrend,
              toggle: () => setState(() => _showSupertrend = !_showSupertrend),
            ),
            (
              id: 'bb',
              name: 'Bollinger Bands (20, 2)',
              subtitle: 'Volatility envelope & breakout squeeze',
              section: 'Technicals',
              pill: 'Indicators',
              badge: 'BUILT-IN',
              active: _showBb,
              toggle: () => setState(() => _showBb = !_showBb),
            ),
            (
              id: 'donchian',
              name: 'Donchian Channels (20 High / Low)',
              subtitle: '20-bar Turtle breakout high/low bands',
              section: 'Technicals',
              pill: 'Indicators',
              badge: 'TRENDING',
              active: _showDonchian,
              toggle: () => setState(() => _showDonchian = !_showDonchian),
            ),
            (
              id: 'volume',
              name: 'Volume Histogram Overlay',
              subtitle: 'Bullish / bearish volume bars on lower pane',
              section: 'Technicals',
              pill: 'Profiles',
              badge: 'BUILT-IN',
              active: _showVolume,
              toggle: () => setState(() => _showVolume = !_showVolume),
            ),
            (
              id: 'rsi',
              name: 'Relative Strength Index — RSI (14) Pane',
              subtitle: 'Overbought (70) / Oversold (30) oscillator sub-chart',
              section: 'Technicals',
              pill: 'Indicators',
              badge: 'TOP',
              active: _showRsi,
              toggle: () => setState(() => _showRsi = !_showRsi),
            ),
            (
              id: 'macd',
              name: 'MACD (12, 26, 9) Oscillator Pane',
              subtitle: 'MACD line, signal crossover & histogram sub-chart',
              section: 'Technicals',
              pill: 'Indicators',
              badge: 'BUILT-IN',
              active: _showMacd,
              toggle: () => setState(() => _showMacd = !_showMacd),
            ),
            (
              id: 'cpr',
              name: 'CPR & Classic Pivot Points (R1 / Pivot / S1)',
              subtitle: 'Institutional intraday support & resistance levels',
              section: 'Technicals',
              pill: 'Profiles',
              badge: "EDITORS' PICK",
              active: _showPivots,
              toggle: () => setState(() => _showPivots = !_showPivots),
            ),
            (
              id: 'patterns',
              name: 'Auto Candlestick Patterns (Engulfing, Hammer, Shooting Star)',
              subtitle: 'Automatically plots reversal candlestick badges on bars',
              section: "Editors' picks",
              pill: 'Patterns',
              badge: 'PATTERNS',
              active: _showPatterns,
              toggle: () => setState(() => _showPatterns = !_showPatterns),
            ),
            (
              id: 'oi_levels',
              name: 'Option Chain Max Call / Put OI Strike Walls',
              subtitle: 'Key round-strike Call resistance & Put support zones',
              section: 'Marketplace',
              pill: 'Options',
              badge: 'OPTIONS',
              active: _showOiLevels,
              toggle: () => setState(() => _showOiLevels = !_showOiLevels),
            ),
            (
              id: 'strat_supertrend',
              name: 'Supertrend Momentum Breakout Strategy',
              subtitle: 'Plots ST BUY / ST SELL entry markers on trend flips',
              section: 'Trending',
              pill: 'Strategies',
              badge: 'STRATEGY',
              active: _strategySupertrend,
              toggle: () => setState(() {
                _strategySupertrend = !_strategySupertrend;
                if (_strategySupertrend) _showSupertrend = true;
              }),
            ),
            (
              id: 'strat_ema',
              name: 'EMA 9/20 Crossover Strategy Backtest Signals',
              subtitle: 'Plots EMA BUY / EMA SELL arrows directly on candles',
              section: 'Top',
              pill: 'Strategies',
              badge: 'STRATEGY',
              active: _strategyEmaCross,
              toggle: () => setState(() {
                _strategyEmaCross = !_strategyEmaCross;
                if (_strategyEmaCross) _showEma = true;
              }),
            ),
            (
              id: 'fundamentals_card',
              name: 'Live NSE Instrument Metrics & Range Card',
              subtitle: 'Floating Range L/H, Lot Size, Instrument Type & % Change overlay',
              section: 'Fundamentals',
              pill: 'Profiles',
              badge: 'FUNDAMENTALS',
              active: _showFundamentals,
              toggle: () => setState(() => _showFundamentals = !_showFundamentals),
            ),
          ];

          final visibleBuiltIn = builtInItems.where((it) {
            if (q.isNotEmpty) {
              final hay = '${it.name} ${it.subtitle} ${it.section} ${it.pill}'.toLowerCase();
              if (!hay.contains(q)) return false;
              if (activePill != 'All' && it.pill != activePill) return false;
              return true;
            }
            if (activeSection == 'My scripts' || activeSection == 'Purchased') return false;
            final secMatch = switch (activeSection) {
              'Technicals' => it.section == 'Technicals' || it.pill == 'Indicators',
              'Fundamentals' => it.section == 'Fundamentals' || it.pill == 'Profiles',
              "Editors' picks" => it.badge == "EDITORS' PICK" || it.section == "Editors' picks" || it.id == 'supertrend' || it.id == 'vwap',
              'Top' => it.badge == 'TOP' || it.section == 'Top' || it.id == 'ema9_20' || it.id == 'rsi',
              'Trending' => it.badge == 'TRENDING' || it.section == 'Trending' || it.id == 'macd' || it.id == 'oi_levels',
              'Marketplace' => it.section == 'Marketplace' || it.pill == 'Strategies' || it.pill == 'Patterns' || it.pill == 'Options',
              _ => true,
            };
            if (!secMatch) return false;
            if (activePill != 'All' && it.pill != activePill) return false;
            return true;
          }).toList();

          final visibleCatalog = ChartIndicatorCatalog.allItems.where((cat) {
            if (q.isNotEmpty) {
              final hay = '${cat.name} ${cat.author} ${cat.description} ${cat.section} ${cat.pill}'.toLowerCase();
              if (!hay.contains(q)) return false;
              if (activePill != 'All' && cat.pill != activePill) return false;
              return true;
            }
            if (activeSection == 'My scripts' || activeSection == 'Purchased') return false;
            final secMatch = switch (activeSection) {
              'Marketplace' => cat.section == 'Marketplace' || cat.author.isNotEmpty,
              'Technicals' => cat.section == 'Technicals' || cat.pill == 'Indicators',
              'Fundamentals' => cat.section == 'Fundamentals' || cat.pill == 'Profiles',
              "Editors' picks" => cat.section == "Editors' picks" || cat.pill == 'Patterns',
              'Top' => cat.section == 'Top' || cat.pill == 'Strategies',
              'Trending' => cat.section == 'Trending' || cat.pill == 'Options',
              _ => true,
            };
            if (!secMatch) return false;
            if (activePill != 'All' && cat.pill != activePill) return false;
            return true;
          }).toList();

          final visiblePersonal = _importedScripts.where((s) {
            if (q.isNotEmpty) {
              final hay = '${s.name} ${s.plotKind} ${s.author}'.toLowerCase();
              if (!hay.contains(q)) return false;
            } else {
              if (activeSection == 'My scripts' && s.sourceSection != 'my_scripts') return false;
              if (activeSection == 'Purchased' && s.sourceSection != 'purchased') return false;
              if (activeSection != 'My scripts' && activeSection != 'Purchased') return false;
            }
            if (activePill != 'All' && s.typeTag != activePill) return false;
            return true;
          }).toList();

          final int totalMatched = visiblePersonal.length + visibleBuiltIn.length + visibleCatalog.length;

          Widget sidebarGroup(String header, List<({String id, String label, IconData icon})> items) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 8, 4),
                  child: Text(header, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: Color(0xFF64748B))),
                ),
                for (final item in items)
                  InkWell(
                    onTap: () => setDlg(() => activeSection = item.id),
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: activeSection == item.id ? const Color(0xFFF1F5F9) : Colors.transparent,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Row(
                        children: [
                          Icon(item.icon, size: 16, color: activeSection == item.id ? const Color(0xFF0F172A) : const Color(0xFF475569)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              item.label,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: activeSection == item.id ? FontWeight.w800 : FontWeight.w600,
                                color: activeSection == item.id ? const Color(0xFF0F172A) : const Color(0xFF334155),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          }

          final screenSz = MediaQuery.sizeOf(ctx);
          final bool isCompactDlg = screenSz.width < 700;
          const sectionsAll = <({String id, String label, IconData icon})>[
            (id: 'Technicals', label: 'Technicals', icon: Icons.trending_up_rounded),
            (id: 'Fundamentals', label: 'Fundamentals', icon: Icons.bar_chart_rounded),
            (id: 'My scripts', label: 'My scripts', icon: Icons.person_outline_rounded),
            (id: 'Purchased', label: 'Purchased', icon: Icons.account_balance_wallet_outlined),
            (id: "Editors' picks", label: "Editors' picks", icon: Icons.bookmark_border_rounded),
            (id: 'Top', label: 'Top', icon: Icons.show_chart_rounded),
            (id: 'Trending', label: 'Trending', icon: Icons.local_fire_department_outlined),
            (id: 'Marketplace', label: 'Marketplace', icon: Icons.shopping_bag_outlined),
          ];

          final Widget resultsHeaderRow = Padding(
            padding: EdgeInsets.fromLTRB(isCompactDlg ? 12 : 16, 4, isCompactDlg ? 12 : 16, 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'SCRIPT NAME ($totalMatched available)',
                  style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF64748B)),
                ),
                if (activeSection == 'My scripts' || activeSection == 'Purchased')
                  TextButton.icon(
                    onPressed: () {
                      _openImportOutsideScriptDialog(
                        defaultSection: activeSection == 'My scripts' ? 'my_scripts' : 'purchased',
                        onImported: () => setDlg(() {}),
                      );
                    },
                    icon: const Icon(Icons.add_rounded, size: 15),
                    label: Text(
                      isCompactDlg
                          ? 'Import Script'
                          : (activeSection == 'Purchased' ? 'Import / Paste Purchased Script' : 'Add Custom Script'),
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                    ),
                  ),
              ],
            ),
          );

          final Widget resultsListPane = Expanded(
            child: (activeSection == 'My scripts' || activeSection == 'Purchased') && visiblePersonal.isEmpty && q.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            activeSection == 'Purchased' ? Icons.account_balance_wallet_outlined : Icons.code_rounded,
                            size: 36,
                            color: const Color(0xFF94A3B8),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            activeSection == 'Purchased'
                                ? 'No outside / purchased indicators imported yet'
                                : 'No custom personal scripts saved yet',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Color(0xFF334155)),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Import any outside Pine Script (.pine / .txt / .json) or paste custom indicator logic to plot it live on Panchayagnam charts.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                          ),
                          const SizedBox(height: 12),
                          ElevatedButton.icon(
                            onPressed: () {
                              _openImportOutsideScriptDialog(
                                defaultSection: activeSection == 'My scripts' ? 'my_scripts' : 'purchased',
                                onImported: () => setDlg(() {}),
                              );
                            },
                            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2962FF), foregroundColor: Colors.white),
                            icon: const Icon(Icons.file_download_outlined, size: 16),
                            label: const Text('Import Outside Script', style: TextStyle(fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: EdgeInsets.symmetric(horizontal: isCompactDlg ? 6 : 10, vertical: 4),
                    itemCount: totalMatched,
                    itemBuilder: (context, idx) {
                      if (idx < visiblePersonal.length) {
                        final ps = visiblePersonal[idx];
                        return ListTile(
                          dense: true,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          tileColor: ps.enabled ? const Color(0xFFEEF2FF) : null,
                          leading: Icon(
                            ps.enabled ? Icons.check_circle_rounded : Icons.code_rounded,
                            color: ps.enabled ? const Color(0xFF2962FF) : const Color(0xFF64748B),
                            size: 19,
                          ),
                          title: Text(ps.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF131722))),
                          subtitle: Text('${ps.author} • Live Pine Script (${ps.rawCode.split('\n').length} lines)', style: const TextStyle(fontSize: 11)),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!isCompactDlg)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(color: const Color(0xFFE0E7FF), borderRadius: BorderRadius.circular(4)),
                                  child: Text(ps.typeTag.toUpperCase(), style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFF2962FF))),
                                ),
                              IconButton(
                                icon: const Icon(Icons.edit_outlined, size: 17, color: Color(0xFF2563EB)),
                                tooltip: 'Edit Script',
                                visualDensity: VisualDensity.compact,
                                onPressed: () {
                                  _openImportOutsideScriptDialog(
                                    defaultSection: ps.sourceSection,
                                    existingScript: ps,
                                    onImported: () => setDlg(() {}),
                                  );
                                },
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded, size: 17, color: Color(0xFFEF4444)),
                                tooltip: 'Remove Imported Script',
                                visualDensity: VisualDensity.compact,
                                onPressed: () {
                                  setState(() {
                                    _importedScripts.removeWhere((x) => x.id == ps.id);
                                    _tvViewNonce++;
                                    _saveImportedScripts();
                                  });
                                  setDlg(() {});
                                },
                              ),
                            ],
                          ),
                          onTap: () {
                            setState(() {
                              ps.enabled = !ps.enabled;
                              _tvViewNonce++;
                              _saveImportedScripts();
                            });
                            setDlg(() {});
                          },
                        );
                      }

                      final builtInIdx = idx - visiblePersonal.length;
                      if (builtInIdx < visibleBuiltIn.length) {
                        final item = visibleBuiltIn[builtInIdx];
                        return ListTile(
                          dense: true,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          tileColor: item.active ? const Color(0xFFEEF2FF) : null,
                          leading: Icon(
                            item.active ? Icons.check_circle_rounded : Icons.functions_rounded,
                            color: item.active ? const Color(0xFF2962FF) : const Color(0xFF64748B),
                            size: 19,
                          ),
                          title: Text(
                            item.name,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: item.active ? FontWeight.w800 : FontWeight.w600,
                              color: item.active ? const Color(0xFF1D4ED8) : const Color(0xFF131722),
                            ),
                          ),
                          subtitle: Text(item.subtitle, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: item.active ? const Color(0xFF2962FF) : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              item.active ? 'ACTIVE' : item.badge,
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                color: item.active ? Colors.white : const Color(0xFF475569),
                              ),
                            ),
                          ),
                          onTap: () {
                            item.toggle();
                            setDlg(() {});
                          },
                        );
                      }

                      final cat = visibleCatalog[builtInIdx - visibleBuiltIn.length];
                      final isActive = _isCatalogEntryActive(cat.id);
                      final badgeCol = Color(int.parse(cat.colorHex.replaceFirst('#', '0xFF')));
                      return InkWell(
                        onTap: () {
                          _toggleCatalogEntry(cat);
                          setDlg(() {});
                        },
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 2),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: isActive ? const Color(0xFFEEF2FF) : Colors.transparent,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 16,
                                backgroundColor: badgeCol.withOpacity(0.14),
                                child: Text(
                                  cat.avatarTag,
                                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: badgeCol),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      cat.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: isActive ? const Color(0xFF1D4ED8) : const Color(0xFF131722),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      cat.description,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: isActive ? const Color(0xFF2962FF) : const Color(0xFFECFDF5),
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    child: Text(
                                      isActive ? 'ACTIVE ✓' : cat.badgeText,
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        color: isActive ? Colors.white : const Color(0xFF047857),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${cat.usersLabel} traders',
                                    style: const TextStyle(fontSize: 9.5, color: Color(0xFF94A3B8), fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          );

          return Dialog(
            insetPadding: isCompactDlg
                ? const EdgeInsets.symmetric(horizontal: 10, vertical: 14)
                : const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            backgroundColor: Colors.white,
            child: SizedBox(
              width: isCompactDlg ? screenSz.width * 0.96 : 780,
              height: isCompactDlg ? screenSz.height * 0.86 : 550,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header
                  Padding(
                    padding: EdgeInsets.fromLTRB(isCompactDlg ? 14 : 20, 10, 8, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            isCompactDlg ? 'Indicators & Strategies' : 'Indicators, metrics, and strategies',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: isCompactDlg ? 15.5 : 17, fontWeight: FontWeight.w800, color: const Color(0xFF131722)),
                          ),
                        ),
                        if (isCompactDlg)
                          IconButton(
                            icon: const Icon(Icons.file_upload_outlined, size: 20, color: Color(0xFF059669)),
                            tooltip: 'Import Outside Script',
                            visualDensity: VisualDensity.compact,
                            onPressed: () {
                              _openImportOutsideScriptDialog(
                                defaultSection: activeSection == 'My scripts' ? 'my_scripts' : 'purchased',
                                onImported: () => setDlg(() => activeSection = activeSection == 'My scripts' ? 'My scripts' : 'Purchased'),
                              );
                            },
                          )
                        else
                          TextButton.icon(
                            onPressed: () {
                              _openImportOutsideScriptDialog(
                                defaultSection: activeSection == 'My scripts' ? 'my_scripts' : 'purchased',
                                onImported: () => setDlg(() => activeSection = activeSection == 'My scripts' ? 'My scripts' : 'Purchased'),
                              );
                            },
                            icon: const Icon(Icons.file_upload_outlined, size: 16),
                            label: const Text('Import Outside Script', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                          ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, color: Color(0xFF475569)),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  // Search Bar
                  Padding(
                    padding: EdgeInsets.fromLTRB(isCompactDlg ? 12 : 16, 8, isCompactDlg ? 12 : 16, 8),
                    child: TextField(
                      controller: searchCtrl,
                      onChanged: (_) => setDlg(() {}),
                      decoration: InputDecoration(
                        hintText: 'Search indicators, strategies, patterns...',
                        prefixIcon: const Icon(Icons.search_rounded, size: 19, color: Color(0xFF64748B)),
                        suffixIcon: q.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded, size: 16),
                                onPressed: () {
                                  searchCtrl.clear();
                                  setDlg(() {});
                                },
                              )
                            : null,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFE0E3EB))),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        isDense: true,
                      ),
                    ),
                  ),
                  const Divider(height: 1),
                  if (isCompactDlg) ...[
                    // Compact Horizontal Section Tabs
                    SizedBox(
                      height: 40,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        children: [
                          for (final sec in sectionsAll)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: InkWell(
                                onTap: () => setDlg(() => activeSection = sec.id),
                                borderRadius: BorderRadius.circular(7),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: activeSection == sec.id ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(sec.icon, size: 14, color: activeSection == sec.id ? Colors.white : const Color(0xFF475569)),
                                      const SizedBox(width: 5),
                                      Text(
                                        sec.label,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: activeSection == sec.id ? Colors.white : const Color(0xFF334155),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    // Compact Single-Line Horizontal Filter Pills
                    SizedBox(
                      height: 36,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                        children: [
                          for (final pill in const ['All', 'Indicators', 'Strategies', 'Profiles', 'Patterns', 'Options'])
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                label: Text(
                                  pill,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: activePill == pill ? Colors.white : const Color(0xFF131722),
                                  ),
                                ),
                                selected: activePill == pill,
                                selectedColor: const Color(0xFF2962FF),
                                backgroundColor: const Color(0xFFF8FAFC),
                                showCheckmark: false,
                                visualDensity: VisualDensity.compact,
                                onSelected: (_) => setDlg(() => activePill = pill),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    resultsHeaderRow,
                    resultsListPane,
                  ] else
                  // Main Split Pane (Desktop)
                  Expanded(
                    child: Row(
                      children: [
                        // Left Navigation Rail
                        Container(
                          width: 190,
                          decoration: const BoxDecoration(
                            border: Border(right: BorderSide(color: Color(0xFFE0E3EB))),
                          ),
                          child: ListView(
                            children: [
                              sidebarGroup('PERSONAL', const [
                                (id: 'My scripts', label: 'My scripts', icon: Icons.person_outline_rounded),
                                (id: 'Purchased', label: 'Purchased', icon: Icons.account_balance_wallet_outlined),
                              ]),
                              sidebarGroup('BUILT-IN', const [
                                (id: 'Technicals', label: 'Technicals', icon: Icons.trending_up_rounded),
                                (id: 'Fundamentals', label: 'Fundamentals', icon: Icons.bar_chart_rounded),
                              ]),
                              sidebarGroup('COMMUNITY', const [
                                (id: "Editors' picks", label: "Editors' picks", icon: Icons.bookmark_border_rounded),
                                (id: 'Top', label: 'Top', icon: Icons.show_chart_rounded),
                                (id: 'Trending', label: 'Trending', icon: Icons.local_fire_department_outlined),
                                (id: 'Marketplace', label: 'Marketplace', icon: Icons.shopping_bag_outlined),
                              ]),
                            ],
                          ),
                        ),
                        // Right Content Pane
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Filter Pills
                              Padding(
                                padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (final pill in const ['All', 'Indicators', 'Strategies', 'Profiles', 'Patterns', 'Options'])
                                      ChoiceChip(
                                        label: Text(
                                          pill,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: activePill == pill ? Colors.white : const Color(0xFF131722),
                                          ),
                                        ),
                                        selected: activePill == pill,
                                        selectedColor: const Color(0xFF131722),
                                        backgroundColor: const Color(0xFFF1F5F9),
                                        showCheckmark: false,
                                        visualDensity: VisualDensity.compact,
                                        onSelected: (_) => setDlg(() => activePill = pill),
                                      ),
                                  ],
                                ),
                              ),
                              resultsHeaderRow,
                              resultsListPane,
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  // Footer with renderer toggle & Clear/Done
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: isCompactDlg ? 10 : 16, vertical: 8),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!isCompactDlg) ...[
                              const Text('Engine:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF475569))),
                              const SizedBox(width: 8),
                            ],
                            SegmentedButton<int>(
                              segments: const [
                                ButtonSegment(value: 0, label: Text('Pro Live', style: TextStyle(fontSize: 11))),
                                ButtonSegment(value: 1, label: Text('Canvas', style: TextStyle(fontSize: 11))),
                              ],
                              selected: {_chartEngineMode},
                              onSelectionChanged: (set) {
                                setState(() => _chartEngineMode = set.first);
                                setDlg(() {});
                              },
                              style: const ButtonStyle(visualDensity: VisualDensity.compact),
                            ),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextButton(
                              onPressed: () {
                                setState(() {
                                  _showEma = false;
                                  _showEma50 = false;
                                  _showSma = false;
                                  _showSma200 = false;
                                  _showVwap = false;
                                  _showBb = false;
                                  _showSupertrend = false;
                                  _showDonchian = false;
                                  _showPivots = false;
                                  _showPatterns = false;
                                  _showOiLevels = false;
                                  _showFundamentals = false;
                                  _strategySupertrend = false;
                                  _strategyEmaCross = false;
                                  _showRsi = false;
                                  _showMacd = false;
                                  for (final s in _importedScripts) {
                                    s.enabled = false;
                                  }
                                  _activeMarketplaceScripts.clear();
                                  _saveImportedScripts();
                                });
                                setDlg(() {});
                              },
                              child: const Text('Clear All', style: TextStyle(color: Color(0xFFEF4444), fontWeight: FontWeight.w700, fontSize: 12)),
                            ),
                            const SizedBox(width: 4),
                            ElevatedButton(
                              onPressed: () => Navigator.pop(ctx),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF131722),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              ),
                              child: const Text('Done', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ).whenComplete(() => _setDialogPointerBlock(false));
  }

  @override
  Widget build(BuildContext context) {
    final isPos = _dayChange >= 0;
    final changeColor = isPos ? const Color(0xFF089981) : const Color(0xFFF23645);
    final activeIndicatorCount = (_showEma ? 1 : 0) +
        (_showEma50 ? 1 : 0) +
        (_showSma ? 1 : 0) +
        (_showSma200 ? 1 : 0) +
        (_showVwap ? 1 : 0) +
        (_showBb ? 1 : 0) +
        (_showSupertrend ? 1 : 0) +
        (_showDonchian ? 1 : 0) +
        (_showPivots ? 1 : 0) +
        (_showPatterns ? 1 : 0) +
        (_showOiLevels ? 1 : 0) +
        (_showFundamentals ? 1 : 0) +
        (_strategySupertrend ? 1 : 0) +
        (_strategyEmaCross ? 1 : 0) +
        (_showRsi ? 1 : 0) +
        (_showMacd ? 1 : 0) +
        _importedScripts.where((s) => s.enabled).length +
        _activeMarketplaceScripts.where((s) => s.enabled).length;

    final bool isMobile = MediaQuery.of(context).size.width < 760;

    final symbolPickerBtn = InkWell(
      onTap: _openIndianStockSearchDialog,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: isMobile ? 8 : 10, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFFE0E3EB)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.search_rounded, size: 15, color: Color(0xFF131722)),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                _selectedInstrument.name,
                style: TextStyle(fontSize: isMobile ? 12 : 13, fontWeight: FontWeight.w900, color: const Color(0xFF131722)),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: _selectedInstrument.instrumentType == 'INDEX' ? const Color(0xFFE0E7FF) : const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                _selectedInstrument.exchange,
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  color: _selectedInstrument.instrumentType == 'INDEX' ? const Color(0xFF3730A3) : const Color(0xFF047857),
                ),
              ),
            ),
            const SizedBox(width: 2),
            const Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: Color(0xFF64748B)),
          ],
        ),
      ),
    );

    final timeframeButtons = <Widget>[
      for (final tf in const ['1m', '5m', '15m', '1h', '1D'])
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 1.5),
          child: InkWell(
            onTap: () {
              if (_timeframe == tf) return;
              setState(() => _timeframe = tf);
              _loadCandlesForSelected();
            },
            borderRadius: BorderRadius.circular(5),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: _timeframe == tf ? const Color(0xFFEEF2FF) : Colors.transparent,
                borderRadius: BorderRadius.circular(5),
              ),
              child: Text(
                tf == '1D' ? 'D' : tf,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: _timeframe == tf ? const Color(0xFF2962FF) : const Color(0xFF131722),
                ),
              ),
            ),
          ),
        ),
    ];

    final styleBtn = InkWell(
      onTap: _openChartStyleDialog,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.candlestick_chart_outlined, size: 17, color: Color(0xFF131722)),
            const SizedBox(width: 4),
            Text(_chartType, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF131722))),
            const Icon(Icons.arrow_drop_down_rounded, size: 16, color: Color(0xFF64748B)),
          ],
        ),
      ),
    );

    final indicatorsBtn = InkWell(
      onTap: _openIndicatorsDialog,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: activeIndicatorCount > 0 ? const Color(0xFFEEF2FF) : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.functions_rounded, size: 16, color: activeIndicatorCount > 0 ? const Color(0xFF2962FF) : const Color(0xFF131722)),
            const SizedBox(width: 4),
            Text(
              activeIndicatorCount > 0 ? 'Indicators ($activeIndicatorCount)' : 'Indicators',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: activeIndicatorCount > 0 ? const Color(0xFF2962FF) : const Color(0xFF131722),
              ),
            ),
            const Icon(Icons.arrow_drop_down_rounded, size: 16, color: Color(0xFF64748B)),
          ],
        ),
      ),
    );

    final buyBtn = SizedBox(
      height: 28,
      child: ElevatedButton(
        onPressed: () => _executeQuickTrade('BUY'),
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF2962FF),
          foregroundColor: Colors.white,
          elevation: 0,
          padding: EdgeInsets.symmetric(horizontal: isMobile ? 9 : 11),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        ),
        child: const Text('BUY', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11)),
      ),
    );

    final sellBtn = SizedBox(
      height: 28,
      child: ElevatedButton(
        onPressed: () => _executeQuickTrade('SELL'),
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFFF23645),
          foregroundColor: Colors.white,
          elevation: 0,
          padding: EdgeInsets.symmetric(horizontal: isMobile ? 9 : 11),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        ),
        child: const Text('SELL', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11)),
      ),
    );

    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isMobile) ...[
            // ── Mobile Chart Row 1: Symbol + Live LTP + BUY / SELL Always Visible ──
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(bottom: BorderSide(color: Color(0xFFE0E3EB))),
              ),
              child: Row(
                children: [
                  Flexible(child: symbolPickerBtn),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('₹${_currentLtp.toStringAsFixed(2)}', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: changeColor)),
                      Text('${isPos ? '+' : ''}${_dayChangePct.toStringAsFixed(2)}%', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: changeColor)),
                    ],
                  ),
                  const SizedBox(width: 8),
                  buyBtn,
                  const SizedBox(width: 4),
                  sellBtn,
                ],
              ),
            ),
            // ── Mobile Chart Row 2: Timeframes + Style + Indicators + Chart Controls ──
            Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: const BoxDecoration(
                color: Color(0xFFF8FAFC),
                border: Border(bottom: BorderSide(color: Color(0xFFE0E3EB))),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ...timeframeButtons,
                    Container(width: 1, height: 18, color: const Color(0xFFE0E3EB), margin: const EdgeInsets.symmetric(horizontal: 5)),
                    styleBtn,
                    Container(width: 1, height: 18, color: const Color(0xFFE0E3EB), margin: const EdgeInsets.symmetric(horizontal: 4)),
                    indicatorsBtn,
                    if (_chartEngineMode == 0)
                      IconButton(
                        icon: Icon(_tvDarkTheme ? Icons.light_mode_rounded : Icons.dark_mode_rounded, size: 17, color: const Color(0xFF475569)),
                        tooltip: _tvDarkTheme ? 'Light Chart Theme' : 'Dark Chart Theme',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => setState(() => _tvDarkTheme = !_tvDarkTheme),
                      ),
                    IconButton(
                      icon: const Icon(Icons.fullscreen_rounded, size: 18, color: Color(0xFF475569)),
                      tooltip: 'Full Screen Chart',
                      visualDensity: VisualDensity.compact,
                      onPressed: _openFullScreenChartDialog,
                    ),
                    IconButton(
                      icon: const Icon(Icons.refresh_rounded, size: 17, color: Color(0xFF475569)),
                      tooltip: 'Refresh Candlesticks',
                      visualDensity: VisualDensity.compact,
                      onPressed: _isLoading ? null : _loadCandlesForSelected,
                    ),
                  ],
                ),
              ),
            ),
          ] else
          // ── TradingView-Style Single Clean Top Toolbar (Desktop) ────────
          Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: Color(0xFFE0E3EB))),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  symbolPickerBtn,
                  const SizedBox(width: 4),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline_rounded, size: 18, color: Color(0xFF475569)),
                    tooltip: 'Search / Switch Stock',
                    visualDensity: VisualDensity.compact,
                    onPressed: _openIndianStockSearchDialog,
                  ),

                  Container(width: 1, height: 22, color: const Color(0xFFE0E3EB), margin: const EdgeInsets.symmetric(horizontal: 6)),

                  ...timeframeButtons,

                  Container(width: 1, height: 22, color: const Color(0xFFE0E3EB), margin: const EdgeInsets.symmetric(horizontal: 6)),

                  styleBtn,

                  Container(width: 1, height: 22, color: const Color(0xFFE0E3EB), margin: const EdgeInsets.symmetric(horizontal: 4)),

                  indicatorsBtn,

                  Container(width: 1, height: 22, color: const Color(0xFFE0E3EB), margin: const EdgeInsets.symmetric(horizontal: 6)),

                  // Live LTP & Day Change
                  Text(
                    '₹${_currentLtp.toStringAsFixed(2)}',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: changeColor),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '${isPos ? '+' : ''}${_dayChangePct.toStringAsFixed(2)}%',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: changeColor),
                  ),

                  const SizedBox(width: 12),

                  buyBtn,
                  const SizedBox(width: 5),
                  sellBtn,

                  const SizedBox(width: 6),

                  if (_chartEngineMode == 0)
                    IconButton(
                      icon: Icon(_tvDarkTheme ? Icons.light_mode_rounded : Icons.dark_mode_rounded, size: 17, color: const Color(0xFF475569)),
                      tooltip: _tvDarkTheme ? 'Light Chart Theme' : 'Dark Chart Theme',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _tvDarkTheme = !_tvDarkTheme),
                    ),
                  IconButton(
                    icon: const Icon(Icons.fullscreen_rounded, size: 19, color: Color(0xFF475569)),
                    tooltip: 'Full Screen Chart',
                    visualDensity: VisualDensity.compact,
                    onPressed: _openFullScreenChartDialog,
                  ),
                  IconButton(
                    icon: const Icon(Icons.refresh_rounded, size: 17, color: Color(0xFF475569)),
                    tooltip: 'Refresh Candlesticks',
                    visualDensity: VisualDensity.compact,
                    onPressed: _isLoading ? null : _loadCandlesForSelected,
                  ),
                ],
              ),
            ),
          ),

          // ── Full-Page Expanded Interactive Chart Canvas ────────────────
          Expanded(
            child: _isLoading
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(
                          width: 30,
                          height: 30,
                          child: CircularProgressIndicator(color: Color(0xFF2563EB), strokeWidth: 2.5),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Loading Candlesticks for ${_selectedInstrument.name} ($_timeframe)...',
                          style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  )
                : _chartEngineMode == 0
                    ? IgnorePointer(
                        ignoring: _openDialogDepth > 0,
                        child: _buildTradingViewWidget(),
                      )
                    : MouseRegion(
                        onHover: (event) => setState(() => _hoverPos = event.localPosition),
                        onExit: (_) => setState(() {
                          _hoverPos = null;
                          _hoverCandle = null;
                        }),
                        child: CustomPaint(
                          painter: _PanchayagnamCandlestickPainter(
                            candles: _candles,
                            chartType: _chartType,
                            showEma: _showEma,
                            showVolume: _showVolume,
                            hoverPos: _hoverPos,
                            currentLtp: _currentLtp,
                            onHoverCandleChanged: (c) {
                              if (_hoverCandle != c) {
                                WidgetsBinding.instance.addPostFrameCallback((_) {
                                  if (mounted) setState(() => _hoverCandle = c);
                                });
                              }
                            },
                          ),
                          size: Size.infinite,
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}

/// Advanced Canvas Painter rendering dual Candlestick + Volume sub-chart + 20 EMA + Crosshair
class _PanchayagnamCandlestickPainter extends CustomPainter {
  final List<ChartCandle> candles;
  final String chartType;
  final bool showEma;
  final bool showVolume;
  final Offset? hoverPos;
  final double currentLtp;
  final ValueChanged<ChartCandle?> onHoverCandleChanged;

  _PanchayagnamCandlestickPainter({
    required this.candles,
    required this.chartType,
    required this.showEma,
    required this.showVolume,
    required this.hoverPos,
    required this.currentLtp,
    required this.onHoverCandleChanged,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (candles.isEmpty) return;

    final double priceAreaHeight = showVolume ? size.height * 0.76 : size.height - 24;
    final double volumeAreaHeight = showVolume ? size.height * 0.20 : 0.0;
    final double volumeAreaTop = priceAreaHeight + (size.height * 0.04);
    final double rightAxisWidth = 65.0;
    final double chartWidth = size.width - rightAxisWidth;

    // Price Bounds
    double minPrice = candles.first.low;
    double maxPrice = candles.first.high;
    int maxVol = 1;

    for (final c in candles) {
      if (c.low < minPrice) minPrice = c.low;
      if (c.high > maxPrice) maxPrice = c.high;
      if (c.volume > maxVol) maxVol = c.volume;
    }

    final double padding = (maxPrice - minPrice) * 0.06;
    minPrice -= padding;
    maxPrice += padding;
    final double priceRange = (maxPrice - minPrice) > 0 ? (maxPrice - minPrice) : 1.0;

    double toY(double price) {
      final norm = (price - minPrice) / priceRange;
      return priceAreaHeight - (norm * priceAreaHeight);
    }

    // 1. Grid Lines & Right Price Scale
    final axisTextStyle = const TextStyle(color: Color(0xFF94A3B8), fontSize: 10, fontWeight: FontWeight.w500);

    for (int step = 0; step <= 5; step++) {
      final p = minPrice + (priceRange * (step / 5.0));
      final y = toY(p);

      final span = TextSpan(text: '₹${p.toStringAsFixed(1)}', style: axisTextStyle);
      final tp = TextPainter(text: span, textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, Offset(chartWidth + 6, y - 6));
    }

    // Bottom Time Axis Labels (strictly starts at 09:15 AM)
    final int n = candles.length;
    final double spacing = chartWidth / n;
    final int stepCount = math.min(6, n);
    final int tInterval = (n / stepCount).floor().clamp(1, n);
    for (int i = 0; i < n; i += tInterval) {
      final x = spacing * (i + 0.5);
      final t = candles[i].timestamp;
      final timeStr = DateFormat('HH:mm').format(t);
      final timeTp = TextPainter(
        text: TextSpan(text: timeStr, style: axisTextStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      timeTp.paint(canvas, Offset(x - (timeTp.width / 2), priceAreaHeight + 4));
    }
    final double candleWidth = (spacing * 0.58).clamp(2.0, 18.0);

    if (chartType == 'Line' || chartType == 'Area') {
      final linePath = Path();
      final areaPath = Path();
      areaPath.moveTo(0, priceAreaHeight);

      for (int i = 0; i < n; i++) {
        final x = spacing * (i + 0.5);
        final y = toY(candles[i].close);
        if (i == 0) {
          linePath.moveTo(x, y);
          areaPath.lineTo(x, y);
        } else {
          linePath.lineTo(x, y);
          areaPath.lineTo(x, y);
        }
      }
      areaPath.lineTo(spacing * (n - 0.5), priceAreaHeight);
      areaPath.close();

      if (chartType == 'Area') {
        final fillPaint = Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x442563EB), Color(0x022563EB)],
          ).createShader(Rect.fromLTWH(0, 0, chartWidth, priceAreaHeight));
        canvas.drawPath(areaPath, fillPaint);
      }

      final strokePaint = Paint()
        ..color = const Color(0xFF2563EB)
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke;
      canvas.drawPath(linePath, strokePaint);
    } else {
      // Candlesticks
      for (int i = 0; i < n; i++) {
        final c = candles[i];
        final x = spacing * (i + 0.5);
        final col = c.isBullish ? const Color(0xFF16A34A) : const Color(0xFFDC2626);

        final highY = toY(c.high);
        final lowY = toY(c.low);
        final openY = toY(c.open);
        final closeY = toY(c.close);

        // Draw Wick
        canvas.drawLine(
          Offset(x, highY),
          Offset(x, lowY),
          Paint()
            ..color = col
            ..strokeWidth = 1.3,
        );

        // Draw Body
        final bodyTop = math.min(openY, closeY);
        final bodyHeight = math.max((closeY - openY).abs(), 1.5);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x - (candleWidth / 2), bodyTop, candleWidth, bodyHeight),
            const Radius.circular(1.5),
          ),
          Paint()..color = col,
        );
      }
    }

    // 3. 20 EMA Line
    if (showEma && n >= 5) {
      final emaPath = Path();
      const int period = 20;
      final double k = 2.0 / (period + 1);
      double currentEma = candles.first.close;

      for (int i = 0; i < n; i++) {
        final x = spacing * (i + 0.5);
        currentEma = (candles[i].close * k) + (currentEma * (1 - k));
        final y = toY(currentEma);
        if (i == 0) {
          emaPath.moveTo(x, y);
        } else {
          emaPath.lineTo(x, y);
        }
      }

      final emaPaint = Paint()
        ..color = const Color(0xFFD97706)
        ..strokeWidth = 1.6
        ..style = PaintingStyle.stroke;
      canvas.drawPath(emaPath, emaPaint);
    }

    // 4. Volume Histogram Sub-Chart
    if (showVolume) {
      final double volBaseline = size.height;
      for (int i = 0; i < n; i++) {
        final c = candles[i];
        final x = spacing * (i + 0.5);
        final col = c.isBullish ? const Color(0x6616A34A) : const Color(0x66DC2626);

        final double barH = (c.volume / maxVol) * volumeAreaHeight;
        final double barTop = volBaseline - barH;

        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x - (candleWidth / 2), barTop, candleWidth, barH),
            const Radius.circular(1.0),
          ),
          Paint()..color = col,
        );
      }

      // Volume boundary divider
      canvas.drawLine(
        Offset(0, volumeAreaTop),
        Offset(chartWidth, volumeAreaTop),
        Paint()
          ..color = const Color(0xFFE2E8F0)
          ..strokeWidth = 1.0,
      );
    }

    // 5. Current LTP Dotted Line
    final ltpY = toY(currentLtp);
    final ltpLinePaint = Paint()
      ..color = const Color(0xFF2563EB)
      ..strokeWidth = 1.0;

    // Draw dashed line
    double curX = 0;
    while (curX < chartWidth) {
      canvas.drawLine(Offset(curX, ltpY), Offset(math.min(curX + 4, chartWidth), ltpY), ltpLinePaint);
      curX += 8;
    }

    // LTP Badge on Right Axis
    final ltpBadgeRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(chartWidth + 2, ltpY - 9, rightAxisWidth - 4, 18),
      const Radius.circular(4),
    );
    canvas.drawRRect(ltpBadgeRect, Paint()..color = const Color(0xFF2563EB));
    final ltpTextPainter = TextPainter(
      text: TextSpan(
        text: '₹${currentLtp.toStringAsFixed(1)}',
        style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    ltpTextPainter.paint(canvas, Offset(chartWidth + 5, ltpY - 6));

    // 6. Crosshair & Hover Tooltip
    if (hoverPos != null && hoverPos!.dx >= 0 && hoverPos!.dx <= chartWidth) {
      final int idx = (hoverPos!.dx / spacing).floor().clamp(0, n - 1);
      final hoveredCandle = candles[idx];
      onHoverCandleChanged(hoveredCandle);

      final crosshairPaint = Paint()
        ..color = const Color(0xFF64748B)
        ..strokeWidth = 1.0;

      // Vertical line
      final x = spacing * (idx + 0.5);
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), crosshairPaint);

      // Horizontal line
      final y = hoverPos!.dy.clamp(0.0, priceAreaHeight);
      canvas.drawLine(Offset(0, y), Offset(chartWidth, y), crosshairPaint);

      // Price badge at crosshair
      final hoveredPrice = minPrice + ((priceAreaHeight - y) / priceAreaHeight) * priceRange;
      final hoverPriceRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(chartWidth + 2, y - 9, rightAxisWidth - 4, 18),
        const Radius.circular(4),
      );
      canvas.drawRRect(hoverPriceRect, Paint()..color = const Color(0xFF475569));
      final hoverPricePainter = TextPainter(
        text: TextSpan(
          text: '₹${hoveredPrice.toStringAsFixed(1)}',
          style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.bold),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      hoverPricePainter.paint(canvas, Offset(chartWidth + 5, y - 6));

      // Time badge at bottom
      final timeStr = DateFormat('dd MMM HH:mm').format(hoveredCandle.timestamp);
      final timePainter = TextPainter(
        text: TextSpan(
          text: timeStr,
          style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w700),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final timeBadgeRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x - (timePainter.width / 2) - 6, priceAreaHeight + 2, timePainter.width + 12, 16),
        const Radius.circular(3),
      );
      canvas.drawRRect(timeBadgeRect, Paint()..color = const Color(0xFF334155));
      timePainter.paint(canvas, Offset(x - (timePainter.width / 2), priceAreaHeight + 4));
    } else {
      onHoverCandleChanged(null);
    }
  }

  @override
  bool shouldRepaint(_PanchayagnamCandlestickPainter old) => true;
}
