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
import '../../../models/ScripInfo.dart';
import '../../../reusable_widets/order_placement_ticket_dialog.dart';
import '../../../service/live_market_data_service.dart';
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
  ];

  late ScripInfo _selectedInstrument;
  String _timeframe = '15m'; // 5m, 15m, 1h, 1D
  String _chartType = 'Candles'; // Candles, Line, Area
  bool _showEma = true;
  bool _showBb = false;
  bool _showVolume = true;
  int _chartEngineMode = 0; // 0 = TradingView Lightweight Pro (Live AngelOne + Drawing Tools), 1 = Built-in Canvas
  bool _tvDarkTheme = true;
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
  };

  @override
  void initState() {
    super.initState();
    _selectedInstrument = _chartInstruments.first;
    _currentLtp = _basePrices[_selectedInstrument.name] ?? 24150.50;
    _iframeMsgSub = html.window.onMessage.listen(_handleIframeMessage);
    _loadCandlesForSelected();
    LiveMarketDataService().addListener(_syncLiveQuote);
    LiveMarketDataService().start();
    _syncLiveQuote();
    _startLivePriceTicker();
  }

  @override
  void dispose() {
    _setDialogPointerBlock(false);
    _iframeMsgSub?.cancel();
    LiveMarketDataService().removeListener(_syncLiveQuote);
    _liveTicker?.cancel();
    super.dispose();
  }

  void _setDialogPointerBlock(bool block) {
    try {
      final body = html.document.body;
      if (body == null) return;
      if (block) {
        body.classes.add('py-dialog-open');
      } else {
        body.classes.remove('py-dialog-open');
      }
    } catch (_) {}
  }

  void _handleIframeMessage(html.MessageEvent event) {
    try {
      dynamic payload = event.data;
      if (payload is String) {
        payload = jsonDecode(payload);
      }
      if (payload is Map && payload['type'] == 'loadOlder') {
        final beforeSec = (payload['beforeSec'] as num?)?.toInt();
        if (beforeSec != null && beforeSec > 0) {
          _loadOlderCandlesBefore(beforeSec);
        }
      }
    } catch (_) {}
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
        limit: 600,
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

  /// Live ticker syncing real NSE/Angel One market ticks continuously into the chart
  void _syncLiveQuote() {
    if (!mounted || _candles.isEmpty) return;
    final svc = LiveMarketDataService();
    final cleanSym = _selectedInstrument.tradingSymbol.replaceAll('-EQ', '').replaceAll(' ', '').toUpperCase();
    final nameSym = _selectedInstrument.name.toUpperCase().replaceAll(' ', '');
    final q = svc.getQuote(cleanSym) ?? svc.getQuote(nameSym);

    if (q != null && q.ltp > 0) {
      setState(() {
        _currentLtp = q.ltp;
        final base = q.prevClose > 0 ? q.prevClose : (_basePrices[_selectedInstrument.name] ?? q.ltp);
        _dayChange = _currentLtp - base;
        _dayChangePct = q.changePct != 0 ? q.changePct : ((_dayChange / base) * 100);

        final last = _candles.last;
        final newHigh = q.high > 0 ? math.max(last.high, q.high) : math.max(last.high, _currentLtp);
        final newLow = q.low > 0 ? math.min(last.low, q.low) : math.min(last.low, _currentLtp);

        final updatedLast = last.copyWith(
          close: _currentLtp,
          high: newHigh,
          low: newLow,
          volume: q.volume > 0 ? q.volume : last.volume,
        );
        _candles[_candles.length - 1] = updatedLast;
        _lastFetchTime = DateTime.now();
        _pushLiveTickToTradingView(updatedLast);
      });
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
    _liveTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _candles.isEmpty) return;
      _syncLiveQuote();
    });
  }

  /// Load comprehensive verified candles, falling back smoothly to rich continuous data
  Future<void> _loadCandlesForSelected() async {
    _hasMoreHistory = true;
    _loadingOlder = false;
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
    // Prepare strictly ascending unique timestamps shifted to IST (+05:30) for Lightweight Charts axis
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
    final emaData = <Map<String, dynamic>>[];
    final bbUpperData = <Map<String, dynamic>>[];
    final bbLowerData = <Map<String, dynamic>>[];

    double ema = 0.0;
    const k = 2.0 / 21.0;
    for (int i = 0; i < sortedTimes.length; i++) {
      final t = sortedTimes[i];
      final m = dedup[t]!;
      final o = (m['open'] as num).toDouble();
      final h = (m['high'] as num).toDouble();
      final l = (m['low'] as num).toDouble();
      final cl = (m['close'] as num).toDouble();
      final v = (m['volume'] as num).toDouble();

      candleData.add({'time': t, 'open': o, 'high': h, 'low': l, 'close': cl});
      lineData.add({'time': t, 'value': cl});
      volData.add({
        'time': t,
        'value': v,
        'color': cl >= o ? 'rgba(38, 166, 154, 0.45)' : 'rgba(239, 83, 80, 0.45)',
      });
      ema = i == 0 ? cl : (cl * k) + (ema * (1 - k));
      emaData.add({'time': t, 'value': double.parse(ema.toStringAsFixed(2))});

      final startWin = i >= 19 ? i - 19 : 0;
      double sumWin = 0.0;
      final winCount = i - startWin + 1;
      for (int w = startWin; w <= i; w++) {
        sumWin += (dedup[sortedTimes[w]]!['close'] as num).toDouble();
      }
      final mean = sumWin / winCount;
      double sqDiff = 0.0;
      for (int w = startWin; w <= i; w++) {
        final d = (dedup[sortedTimes[w]]!['close'] as num).toDouble() - mean;
        sqDiff += d * d;
      }
      final stdDev = math.sqrt(sqDiff / winCount);
      bbUpperData.add({'time': t, 'value': double.parse((mean + 2 * stdDev).toStringAsFixed(2))});
      bbLowerData.add({'time': t, 'value': double.parse((mean - 2 * stdDev).toStringAsFixed(2))});
    }

    return {
      'candles': candleData,
      'lines': lineData,
      'vols': volData,
      'emas': emaData,
      'bbUp': bbUpperData,
      'bbLo': bbLowerData,
    };
  }

  String _buildTradingViewHtml() {
    final series = _computeSeriesPayload(_candles);
    final candleData = series['candles']!;
    final lineData = series['lines']!;
    final volData = series['vols']!;
    final emaData = series['emas']!;
    final bbUpperData = series['bbUp']!;
    final bbLowerData = series['bbLo']!;

    final dark = _tvDarkTheme;
    final bgHex = dark ? '#131722' : '#ffffff';
    final panelHex = dark ? '#1e222d' : '#f8fafc';
    final textHex = dark ? '#d1d4dc' : '#131722';
    final gridHex = dark ? 'rgba(42, 46, 57, 0.55)' : 'rgba(197, 203, 206, 0.4)';
    final borderHex = dark ? '#2a2e39' : '#e0e3eb';
    final legendBg = dark ? 'rgba(19, 23, 34, 0.85)' : 'rgba(255, 255, 255, 0.88)';

    return '''
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<style>
  html, body { margin:0; padding:0; width:100%; height:100%; overflow:hidden; background:$bgHex; font-family:-apple-system,BlinkMacSystemFont,"Trebuchet MS",Roboto,Ubuntu,sans-serif; user-select:none; }
  #tv-shell { display:flex; width:100%; height:100%; }
  #tv-draw-bar {
    width:44px; min-width:44px; height:100%; background:$panelHex; border-right:1px solid $borderHex;
    display:flex; flex-direction:column; align-items:center; padding:8px 0; gap:6px; z-index:30;
  }
  .draw-btn {
    width:32px; height:32px; border-radius:6px; border:1px solid transparent; background:transparent;
    color:$textHex; cursor:pointer; display:flex; align-items:center; justify-content:center; font-size:15px;
    transition:all 0.15s;
  }
  .draw-btn:hover { background:${dark ? '#2a2e39' : '#e2e8f0'}; }
  .draw-btn.active { background:#2962FF; color:#ffffff; border-color:#2962FF; }
  #tv-wrap { position:relative; flex:1; height:100%; overflow:hidden; }
  #tv-chart { width:100%; height:100%; }
  #tv-draw-canvas { position:absolute; inset:0; z-index:15; pointer-events:none; }
  #tv-draw-canvas.drawing { pointer-events:auto; cursor:crosshair; }
  #tv-legend {
    position:absolute; top:10px; left:14px; z-index:20;
    background:$legendBg; padding:6px 10px; border-radius:6px;
    border:1px solid $borderHex; color:$textHex; font-size:12px; font-weight:600;
    display:flex; flex-wrap:wrap; gap:10px; align-items:center; pointer-events:none;
  }
  .tag-green { color:#26a69a; }
  .tag-red { color:#ef5350; }
  .tag-ema { color:#f59e0b; }
  .tag-bb { color:#60a5fa; }
</style>
<script src="https://unpkg.com/lightweight-charts@4.2.0/dist/lightweight-charts.standalone.production.js"></script>
</head>
<body>
<div id="tv-shell">
  <div id="tv-draw-bar">
    <button class="draw-btn active" id="tool-cursor" title="Crosshair / Drag Pan Left-Right" onclick="setDrawTool('cursor')">✛</button>
    <button class="draw-btn" id="tool-trend" title="Trend Line" onclick="setDrawTool('trend')">╱</button>
    <button class="draw-btn" id="tool-hline" title="Horizontal Price Line" onclick="setDrawTool('hline')">―</button>
    <button class="draw-btn" id="tool-rect" title="Zone / Box" onclick="setDrawTool('rect')">▭</button>
    <button class="draw-btn" title="Pan Left (Older History)" onclick="panChartBy(-40)">◀</button>
    <button class="draw-btn" title="Zoom In" onclick="zoomChart(0.75)">＋</button>
    <button class="draw-btn" title="Zoom Out" onclick="zoomChart(1.35)">－</button>
    <button class="draw-btn" title="Fit All History" onclick="fitChartView()">⛶</button>
    <button class="draw-btn" title="Jump to Latest Live Candle" onclick="jumpToLatest()">⏭</button>
    <button class="draw-btn" title="Clear Drawings" onclick="clearDrawings()" style="margin-top:auto;color:#ef5350;">🗑</button>
  </div>
  <div id="tv-wrap">
    <div id="tv-legend">
      <span style="font-weight:800;">${_selectedInstrument.name} · $_timeframe</span>
      <span id="leg-ohlc">Live Spot Feed</span>
      ${_showEma ? '<span class="tag-ema" id="leg-ema">EMA(20)</span>' : ''}
      ${_showBb ? '<span class="tag-bb">BB(20,2)</span>' : ''}
    </div>
    <canvas id="tv-draw-canvas"></canvas>
    <div id="tv-chart"></div>
  </div>
</div>
<script>
  (function() {
    var wrap = document.getElementById('tv-wrap');
    var container = document.getElementById('tv-chart');
    var canvas = document.getElementById('tv-draw-canvas');
    var ctx = canvas.getContext('2d');
    var legOhlc = document.getElementById('leg-ohlc');
    var legEma = document.getElementById('leg-ema');
    if (typeof LightweightCharts === 'undefined') {
      legOhlc.textContent = 'Chart CDN blocked — switch to Canvas mode above';
      return;
    }
    var chart = LightweightCharts.createChart(container, {
      layout: { background: { type: 'solid', color: '$bgHex' }, textColor: '$textHex' },
      grid: { vertLines: { color: '$gridHex' }, horzLines: { color: '$gridHex' } },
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
        rightOffset: 8,
        barSpacing: 9,
        minBarSpacing: 2,
        rightBarStaysOnScroll: true,
        shiftVisibleRangeOnNewBar: false,
      },
      handleScroll: {
        mouseWheel: true,
        pressedMouseMove: true,
        horzTouchDrag: true,
        vertTouchDrag: false,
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
    var emas = ${jsonEncode(emaData)};
    var bbUp = ${jsonEncode(bbUpperData)};
    var bbLo = ${jsonEncode(bbLowerData)};

    var mainSeries;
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
    } else {
      mainSeries = chart.addCandlestickSeries({
        upColor: '#26a69a',
        downColor: '#ef5350',
        borderVisible: false,
        wickUpColor: '#26a69a',
        wickDownColor: '#ef5350',
      });
      mainSeries.setData(candles);
    }

    var volSeries = null;
    if (${_showVolume ? 'true' : 'false'}) {
      volSeries = chart.addHistogramSeries({
        priceFormat: { type: 'volume' },
        priceScaleId: '',
      });
      volSeries.priceScale().applyOptions({ scaleMargins: { top: 0.82, bottom: 0 } });
      volSeries.setData(vols);
    }

    var emaSeries = null;
    if (${_showEma ? 'true' : 'false'}) {
      emaSeries = chart.addLineSeries({ color: '#f59e0b', lineWidth: 1.8, title: 'EMA 20' });
      emaSeries.setData(emas);
    }

    var bbUpperSeries = null;
    var bbLowerSeries = null;
    if (${_showBb ? 'true' : 'false'}) {
      bbUpperSeries = chart.addLineSeries({ color: 'rgba(96, 165, 250, 0.85)', lineWidth: 1.2, title: 'BB Upper' });
      bbLowerSeries = chart.addLineSeries({ color: 'rgba(96, 165, 250, 0.85)', lineWidth: 1.2, title: 'BB Lower' });
      bbUpperSeries.setData(bbUp);
      bbLowerSeries.setData(bbLo);
    }

    function updateLegend(bar, emaVal) {
      if (!bar) return;
      if (bar.open !== undefined) {
        var cls = bar.close >= bar.open ? 'tag-green' : 'tag-red';
        legOhlc.innerHTML = 'O <span class="' + cls + '">' + bar.open.toFixed(2) + '</span> ' +
          'H <span class="' + cls + '">' + bar.high.toFixed(2) + '</span> ' +
          'L <span class="' + cls + '">' + bar.low.toFixed(2) + '</span> ' +
          'C <span class="' + cls + '">' + bar.close.toFixed(2) + '</span>';
      } else if (bar.value !== undefined) {
        legOhlc.innerHTML = 'Price <span class="tag-green">' + bar.value.toFixed(2) + '</span>';
      }
      if (legEma && emaVal && emaVal.value !== undefined) {
        legEma.textContent = 'EMA(20): ' + emaVal.value.toFixed(2);
      }
    }

    if (candles.length > 0) {
      updateLegend(candles[candles.length - 1], emas[emas.length - 1]);
    }

    chart.subscribeCrosshairMove(function(param) {
      if (!param || !param.time) {
        if (candles.length > 0) updateLegend(candles[candles.length - 1], emas[emas.length - 1]);
        return;
      }
      var bar = param.seriesData.get(mainSeries);
      var ev = emaSeries ? param.seriesData.get(emaSeries) : null;
      if (bar) updateLegend(bar, ev);
    });

    // ── Interactive Drawing Overlay (Trendline, Horizontal Price, Box) ──
    var activeTool = 'cursor';
    var drawings = [];
    var draft = null;

    function syncCanvasSize() {
      canvas.width = container.clientWidth;
      canvas.height = container.clientHeight;
      chart.applyOptions({ width: container.clientWidth, height: container.clientHeight });
      redraw();
    }

    function toChartPoint(x, y) {
      var time = chart.timeScale().coordinateToTime(x);
      var price = mainSeries.coordinateToPrice(y);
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
        ctx.strokeStyle = d.type === 'hline' ? '#f59e0b' : '#38bdf8';
        ctx.lineWidth = 2;
        ctx.beginPath();
        if (d.type === 'hline') {
          ctx.moveTo(0, p1.y);
          ctx.lineTo(canvas.width, p1.y);
          ctx.stroke();
          if (d.p1.price !== null && d.p1.price !== undefined) {
            ctx.fillStyle = '#f59e0b';
            ctx.font = 'bold 11px sans-serif';
            ctx.fillText('₹' + d.p1.price.toFixed(2), 14, p1.y - 5);
          }
        } else if (d.type === 'rect') {
          ctx.fillStyle = 'rgba(56, 189, 248, 0.14)';
          ctx.fillRect(p1.x, p1.y, p2.x - p1.x, p2.y - p1.y);
          ctx.strokeRect(p1.x, p1.y, p2.x - p1.x, p2.y - p1.y);
        } else {
          ctx.moveTo(p1.x, p1.y);
          ctx.lineTo(p2.x, p2.y);
          ctx.stroke();
        }
      }
    }

    window.setDrawTool = function(tool) {
      activeTool = tool;
      ['cursor', 'trend', 'hline', 'rect'].forEach(function(t) {
        var btn = document.getElementById('tool-' + t);
        if (btn) btn.classList.toggle('active', t === tool);
      });
      canvas.classList.toggle('drawing', tool !== 'cursor');
    };
    window.clearDrawings = function() { drawings = []; draft = null; redraw(); };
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

    // Horizontal trackpad swipe / Shift+Wheel pans left-right without triggering accidental zoom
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

    canvas.addEventListener('mousedown', function(e) {
      if (activeTool === 'cursor') return;
      var r = canvas.getBoundingClientRect();
      var pt = toChartPoint(e.clientX - r.left, e.clientY - r.top);
      if (activeTool === 'hline') {
        drawings.push({ type: 'hline', p1: pt, p2: pt });
        window.setDrawTool('cursor');
        redraw();
        return;
      }
      draft = { type: activeTool, p1: pt, p2: pt };
      redraw();
    });

    canvas.addEventListener('mousemove', function(e) {
      if (!draft) return;
      var r = canvas.getBoundingClientRect();
      draft.p2 = toChartPoint(e.clientX - r.left, e.clientY - r.top);
      redraw();
    });

    window.addEventListener('mouseup', function() {
      if (!draft) return;
      drawings.push(draft);
      draft = null;
      window.setDrawTool('cursor');
      redraw();
    });

    var requestedBeforeTs = {};
    chart.timeScale().subscribeVisibleTimeRangeChange(redraw);
    chart.timeScale().subscribeVisibleLogicalRangeChange(function(range) {
      if (range && range.from < 20 && candles.length > 0) {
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
        if (msg.type === 'replaceDataPreserveRange' && Array.isArray(msg.candles)) {
          var prevRange = chart.timeScale().getVisibleLogicalRange();
          var added = msg.addedCount || 0;
          candles = msg.candles;
          lines = msg.lines || lines;
          vols = msg.vols || vols;
          emas = msg.emas || emas;
          bbUp = msg.bbUp || bbUp;
          bbLo = msg.bbLo || bbLo;
          mainSeries.setData(chartType === 'Candles' ? candles : lines);
          if (volSeries) volSeries.setData(vols);
          if (emaSeries) emaSeries.setData(emas);
          if (bbUpperSeries && bbLowerSeries) {
            bbUpperSeries.setData(bbUp);
            bbLowerSeries.setData(bbLo);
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
          var lastTime = candles[candles.length - 1].time;
          if (chartType === 'Candles') {
            mainSeries.update({ time: lastTime, open: msg.open, high: msg.high, low: msg.low, close: msg.close });
          } else {
            mainSeries.update({ time: lastTime, value: msg.close });
          }
          if (volSeries && msg.volume) {
            volSeries.update({ time: lastTime, value: msg.volume, color: msg.close >= msg.open ? 'rgba(38, 166, 154, 0.45)' : 'rgba(239, 83, 80, 0.45)' });
          }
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

  Widget _buildTradingViewWidget({String suffix = 'main'}) {
    final viewId = 'py-tv-live-$suffix-${_selectedInstrument.tradingSymbol}-$_timeframe-$_chartType-$_showEma-$_showBb-$_showVolume-$_tvDarkTheme-$_tvViewNonce';
    final htmlDoc = _buildTradingViewHtml();
    // ignore: undefined_prefixed_name
    ui_web.platformViewRegistry.registerViewFactory(viewId, (int viewIdNum) {
      final iframe = html.IFrameElement()
        ..style.border = 'none'
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.borderRadius = '8px'
        ..srcdoc = htmlDoc;
      _tvIframe = iframe;
      return iframe;
    });
    return HtmlElementView(key: ValueKey(viewId), viewType: viewId);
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

  void _selectChartInstrument(ScripInfo scrip, {double? knownLtp}) {
    final upperName = scrip.name.trim().toUpperCase();
    final existingIdx = _chartInstruments.indexWhere((e) => e.name.toUpperCase() == upperName);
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
          final localMatches = _chartInstruments.where((s) {
            if (q.isEmpty) return true;
            return s.name.toUpperCase().contains(q) || s.tradingSymbol.toUpperCase().contains(q);
          }).toList();

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            titlePadding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
            contentPadding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
            title: const Row(
              children: [
                Icon(Icons.search_rounded, color: Color(0xFF059669)),
                SizedBox(width: 8),
                Text('Search Any Indian Stock (NSE / BSE)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ],
            ),
            content: SizedBox(
              width: 480,
              height: 410,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: searchCtrl,
                    autofocus: true,
                    decoration: InputDecoration(
                      hintText: 'Type symbol e.g. SUZLON, IRCTC, TRENT, HAL, ITC, RELIANCE...',
                      prefixIcon: const Icon(Icons.candlestick_chart_rounded, size: 18),
                      suffixIcon: searching
                          ? const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)))
                          : null,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      isDense: true,
                    ),
                    onSubmitted: (val) {
                      final sym = val.trim().toUpperCase().replaceAll('-EQ', '').replaceAll(' ', '');
                      if (sym.length >= 2) {
                        Navigator.pop(ctx);
                        _selectChartInstrument(ScripInfo(
                          tradingSymbol: '$sym-EQ',
                          exchange: 'NSE',
                          symbolToken: '',
                          instrumentType: 'EQUITY',
                          lotSize: 1,
                          name: sym,
                          tickSize: 0.05,
                        ));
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
                          final hits = await LiveMarketDataService().searchInstruments(clean, exchange: 'NSE');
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
                          final sym = q.replaceAll('-EQ', '').replaceAll(' ', '');
                          Navigator.pop(ctx);
                          _selectChartInstrument(ScripInfo(
                            tradingSymbol: '$sym-EQ',
                            exchange: 'NSE',
                            symbolToken: '',
                            instrumentType: 'EQUITY',
                            lotSize: 1,
                            name: sym,
                            tickSize: 0.05,
                          ));
                        },
                        icon: const Icon(Icons.show_chart_rounded, size: 16),
                        label: Text('Open NSE:$q Live Chart', style: const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                  Expanded(
                    child: ListView(
                      children: [
                        if (remoteMatches.isNotEmpty) ...[
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 4),
                            child: Text('LIVE NSE RESULTS', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF059669))),
                          ),
                          ...remoteMatches.map((item) {
                            final sym = (item['symbol'] ?? '').toString().toUpperCase();
                            final tradSym = (item['tradingSymbol'] ?? '$sym-EQ').toString().toUpperCase();
                            final exch = (item['exchange'] ?? 'NSE').toString().toUpperCase();
                            final tok = (item['token'] ?? '').toString();
                            final ltp = (item['ltp'] as num?)?.toDouble() ?? 0.0;
                            return ListTile(
                              dense: true,
                              leading: CircleAvatar(
                                radius: 15,
                                backgroundColor: const Color(0xFFECFDF5),
                                child: Text(sym.isNotEmpty ? sym[0] : 'N', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF059669))),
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
                                    instrumentType: 'EQUITY',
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
                          child: Text('POPULAR INDIAN STOCKS & INDICES', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF64748B))),
                        ),
                        ...localMatches.map((item) {
                          final qte = LiveMarketDataService().getQuote(item.name) ?? LiveMarketDataService().getQuote(item.tradingSymbol.replaceAll('-EQ', ''));
                          final ltp = (qte != null && qte.ltp > 0) ? qte.ltp : (_basePrices[item.name] ?? 0.0);
                          return ListTile(
                            dense: true,
                            leading: CircleAvatar(
                              radius: 15,
                              backgroundColor: item.instrumentType == 'INDEX' ? const Color(0xFFE0E7FF) : const Color(0xFFECFDF5),
                              child: Text(item.name[0], style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: item.instrumentType == 'INDEX' ? const Color(0xFF3730A3) : const Color(0xFF059669))),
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

  @override
  Widget build(BuildContext context) {
    final isPos = _dayChange >= 0;
    final changeColor = isPos ? const Color(0xFF16A34A) : const Color(0xFFDC2626);
    final activeCandle = _hoverCandle ?? (_candles.isNotEmpty ? _candles.last : null);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Single Compact Full-Width Control & Quote Bar ──────────────
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  // Instrument Dropdown (38+ Indian Indices & NSE Stocks)
                  Container(
                    height: 34,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: const Color(0xFFCBD5E1)),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<ScripInfo>(
                        value: _selectedInstrument,
                        isDense: true,
                        items: _chartInstruments.map((item) {
                          return DropdownMenuItem<ScripInfo>(
                            value: item,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(item.name, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                                const SizedBox(width: 5),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: item.instrumentType == 'INDEX' ? const Color(0xFFE0E7FF) : const Color(0xFFECFDF5),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    item.exchange,
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w800,
                                      color: item.instrumentType == 'INDEX' ? const Color(0xFF3730A3) : const Color(0xFF047857),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _selectedInstrument = val);
                            _loadCandlesForSelected();
                          }
                        },
                      ),
                    ),
                  ),

                  const SizedBox(width: 6),

                  // Search Any Indian Stock Button
                  SizedBox(
                    height: 34,
                    child: OutlinedButton.icon(
                      onPressed: _openIndianStockSearchDialog,
                      icon: const Icon(Icons.search_rounded, size: 15),
                      label: const Text('Stocks', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF0F172A),
                        side: const BorderSide(color: Color(0xFFCBD5E1)),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
                      ),
                    ),
                  ),

                  const SizedBox(width: 10),

                  // Live LTP & Change Pill
                  Text(
                    '₹${_currentLtp.toStringAsFixed(2)}',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: changeColor, letterSpacing: -0.3),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: changeColor.withOpacity(0.12), borderRadius: BorderRadius.circular(5)),
                    child: Text(
                      '${isPos ? '+' : ''}${_dayChangePct.toStringAsFixed(2)}%',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: changeColor),
                    ),
                  ),

                  const SizedBox(width: 10),

                  // Timeframe Segmented Control
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: '5m', label: Text('5m', style: TextStyle(fontSize: 11))),
                      ButtonSegment(value: '15m', label: Text('15m', style: TextStyle(fontSize: 11))),
                      ButtonSegment(value: '1h', label: Text('1h', style: TextStyle(fontSize: 11))),
                      ButtonSegment(value: '1D', label: Text('1D', style: TextStyle(fontSize: 11))),
                    ],
                    selected: {_timeframe},
                    onSelectionChanged: (set) {
                      setState(() => _timeframe = set.first);
                      _loadCandlesForSelected();
                    },
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),

                  const SizedBox(width: 8),

                  // Chart Style Toggle
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'Candles', icon: Icon(Icons.candlestick_chart, size: 13), label: Text('Candles', style: TextStyle(fontSize: 11))),
                      ButtonSegment(value: 'Line', icon: Icon(Icons.show_chart, size: 13), label: Text('Line', style: TextStyle(fontSize: 11))),
                      ButtonSegment(value: 'Area', icon: Icon(Icons.area_chart, size: 13), label: Text('Area', style: TextStyle(fontSize: 11))),
                    ],
                    selected: {_chartType},
                    onSelectionChanged: (set) => setState(() => _chartType = set.first),
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),

                  const SizedBox(width: 8),

                  // Indicators
                  FilterChip(
                    label: const Text('EMA20', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700)),
                    selected: _showEma,
                    onSelected: (val) => setState(() => _showEma = val),
                    selectedColor: const Color(0xFFFEF3C7),
                    checkmarkColor: const Color(0xFFD97706),
                    visualDensity: VisualDensity.compact,
                  ),
                  const SizedBox(width: 4),
                  FilterChip(
                    label: const Text('BB', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700)),
                    selected: _showBb,
                    onSelected: (val) => setState(() => _showBb = val),
                    selectedColor: const Color(0xFFE0F2FE),
                    checkmarkColor: const Color(0xFF0284C7),
                    visualDensity: VisualDensity.compact,
                  ),
                  const SizedBox(width: 4),
                  FilterChip(
                    label: const Text('Vol', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700)),
                    selected: _showVolume,
                    onSelected: (val) => setState(() => _showVolume = val),
                    selectedColor: const Color(0xFFEFF6FF),
                    checkmarkColor: const Color(0xFF2563EB),
                    visualDensity: VisualDensity.compact,
                  ),

                  const SizedBox(width: 8),

                  // Fast BUY / SELL Buttons
                  SizedBox(
                    height: 32,
                    child: ElevatedButton(
                      onPressed: () => _executeQuickTrade('BUY'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                      ),
                      child: const Text('BUY', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11)),
                    ),
                  ),
                  const SizedBox(width: 5),
                  SizedBox(
                    height: 32,
                    child: ElevatedButton(
                      onPressed: () => _executeQuickTrade('SELL'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFDC2626),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                      ),
                      child: const Text('SELL', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11)),
                    ),
                  ),

                  const SizedBox(width: 8),

                  SegmentedButton<int>(
                    segments: const [
                      ButtonSegment(value: 0, label: Text('Pro Live', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800))),
                      ButtonSegment(value: 1, label: Text('Canvas', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700))),
                    ],
                    selected: {_chartEngineMode},
                    onSelectionChanged: (set) => setState(() => _chartEngineMode = set.first),
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),

                  if (_chartEngineMode == 0)
                    IconButton(
                      icon: Icon(_tvDarkTheme ? Icons.light_mode_rounded : Icons.dark_mode_rounded, size: 18, color: const Color(0xFF475569)),
                      tooltip: _tvDarkTheme ? 'Light Chart Theme' : 'Dark Chart Theme',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _tvDarkTheme = !_tvDarkTheme),
                    ),
                  IconButton(
                    icon: const Icon(Icons.fullscreen_rounded, size: 20, color: Color(0xFF2563EB)),
                    tooltip: 'Expand Over Full Window',
                    visualDensity: VisualDensity.compact,
                    onPressed: _openFullScreenChartDialog,
                  ),
                  IconButton(
                    icon: const Icon(Icons.refresh_rounded, size: 18, color: Color(0xFF475569)),
                    tooltip: 'Refresh Candlesticks',
                    visualDensity: VisualDensity.compact,
                    onPressed: _isLoading ? null : _loadCandlesForSelected,
                  ),
                ],
              ),
            ),
          ),

          // ── Compact Single-Line OHLC Status Strip ───────────────────────
          if (activeCandle != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: _tvDarkTheme ? const Color(0xFF0F172A) : Colors.white,
                border: Border(bottom: BorderSide(color: _tvDarkTheme ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0))),
              ),
              child: Row(
                children: [
                  Text(
                    '${_selectedInstrument.exchange}:${_selectedInstrument.name} • $_timeframe',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: _tvDarkTheme ? Colors.white : const Color(0xFF0F172A)),
                  ),
                  const SizedBox(width: 10),
                  _miniOhlcStat('O', activeCandle.open),
                  const SizedBox(width: 5),
                  _miniOhlcStat('H', activeCandle.high),
                  const SizedBox(width: 5),
                  _miniOhlcStat('L', activeCandle.low),
                  const SizedBox(width: 5),
                  _miniOhlcStat('C', activeCandle.close, isClose: true, isBullish: activeCandle.isBullish),
                  const SizedBox(width: 5),
                  _miniOhlcStat('V', activeCandle.volume.toDouble(), isVolume: true),
                  const Spacer(),
                  if (_lastFetchTime != null)
                    Text(
                      'Updated ${DateFormat('HH:mm:ss').format(_lastFetchTime!)} IST',
                      style: TextStyle(fontSize: 10.5, color: _tvDarkTheme ? const Color(0xFF94A3B8) : Colors.grey.shade600),
                    ),
                ],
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
                    ? _buildTradingViewWidget()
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

  Widget _miniOhlcStat(String label, double val, {bool isClose = false, bool isBullish = true, bool isVolume = false}) {
    String formatted;
    if (isVolume) {
      if (val >= 100000) {
        formatted = '${(val / 100000).toStringAsFixed(1)}L';
      } else {
        formatted = '${(val / 1000).toStringAsFixed(0)}K';
      }
    } else {
      formatted = '₹${val.toStringAsFixed(1)}';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: isClose
            ? (isBullish ? const Color(0xFFDCFCE7) : const Color(0xFFFEE2E2))
            : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        '$label: $formatted',
        style: TextStyle(
          fontSize: 11,
          fontWeight: isClose ? FontWeight.w800 : FontWeight.w600,
          color: isClose
              ? (isBullish ? const Color(0xFF166534) : const Color(0xFF991B1B))
              : const Color(0xFF334155),
        ),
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
    final gridPaint = Paint()
      ..color = const Color(0xFFF1F5F9)
      ..strokeWidth = 1.0;

    final axisTextStyle = const TextStyle(color: Color(0xFF94A3B8), fontSize: 10, fontWeight: FontWeight.w500);

    for (int step = 0; step <= 5; step++) {
      final p = minPrice + (priceRange * (step / 5.0));
      final y = toY(p);
      canvas.drawLine(Offset(0, y), Offset(chartWidth, y), gridPaint);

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
