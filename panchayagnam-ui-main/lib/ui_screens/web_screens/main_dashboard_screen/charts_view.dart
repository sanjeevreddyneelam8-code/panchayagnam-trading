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
  String _timeframe = '15m'; // 1m, 5m, 15m, 1h, 1D
  String _chartType = 'Candles'; // Candles, Hollow, Bars, Line, Area
  bool _showEma = false;
  bool _showEma50 = false;
  bool _showVwap = false;
  bool _showBb = false;
  bool _showVolume = true;
  bool _showRsi = false;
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
        // Sanity check: ignore corrupt/out-of-scale tick (>12% jump in 1s vs last close)
        if (last.close > 0 && ((_currentLtp - last.close).abs() / last.close) > 0.12) {
          return;
        }
        // Only apply day High/Low/Volume to Daily ('1D') bars; intraday bars must ONLY use live LTP
        // so day-wide High/Low/Volume never creates one giant oversized candle on the right edge!
        final isDaily = _timeframe == '1D';
        final newHigh = isDaily && q.high > 0
            ? math.max(last.high, math.max(q.high, _currentLtp))
            : math.max(last.high, _currentLtp);
        final newLow = isDaily && q.low > 0
            ? math.min(last.low, math.min(q.low, _currentLtp))
            : math.min(last.low, _currentLtp);

        final updatedLast = last.copyWith(
          close: _currentLtp,
          high: newHigh,
          low: newLow,
          volume: isDaily && q.volume > 0 ? q.volume : last.volume,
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

    double ema9 = 0.0;
    double ema = 0.0;
    double ema50 = 0.0;
    const k9 = 2.0 / 10.0;
    const k = 2.0 / 21.0;
    const k50 = 2.0 / 51.0;
    double cumPv = 0.0;
    double cumVol = 0.0;
    int lastSessionDay = -1;
    double avgGain = 0.0;
    double avgLoss = 0.0;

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
      ema9 = i == 0 ? cl : (cl * k9) + (ema9 * (1 - k9));
      ema = i == 0 ? cl : (cl * k) + (ema * (1 - k));
      ema50 = i == 0 ? cl : (cl * k50) + (ema50 * (1 - k50));
      ema9Data.add({'time': t, 'value': double.parse(ema9.toStringAsFixed(2))});
      emaData.add({'time': t, 'value': double.parse(ema.toStringAsFixed(2))});
      ema50Data.add({'time': t, 'value': double.parse(ema50.toStringAsFixed(2))});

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
        final prevCl = (dedup[sortedTimes[i - 1]]!['close'] as num).toDouble();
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
      'ema9': ema9Data,
      'emas': emaData,
      'ema50': ema50Data,
      'vwap': vwapData,
      'rsi': rsiData,
      'bbUp': bbUpperData,
      'bbLo': bbLowerData,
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
    final vwapData = series['vwap']!;
    final rsiData = series['rsi']!;
    final bbUpperData = series['bbUp']!;
    final bbLowerData = series['bbLo']!;

    final dark = _tvDarkTheme;
    final bgHex = dark ? '#131722' : '#ffffff';
    final panelHex = dark ? '#1e222d' : '#f8fafc';
    final textHex = dark ? '#d1d4dc' : '#131722';
    final subHex = dark ? '#787b86' : '#64748b';
    final gridHex = dark ? 'rgba(42, 46, 57, 0.55)' : 'rgba(197, 203, 206, 0.4)';
    final borderHex = dark ? '#2a2e39' : '#e0e3eb';
    final legendBg = dark ? 'rgba(19, 23, 34, 0.88)' : 'rgba(255, 255, 255, 0.92)';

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
  #tv-main-col { flex:1; display:flex; flex-direction:column; height:100%; overflow:hidden; min-width:0; }
  #tv-wrap { position:relative; flex:1; overflow:hidden; min-height:160px; }
  #tv-chart { width:100%; height:100%; }
  #tv-draw-canvas { position:absolute; inset:0; z-index:15; pointer-events:none; }
  #tv-draw-canvas.drawing { pointer-events:auto; cursor:crosshair; }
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
  #tv-legend {
    position:absolute; top:8px; left:10px; right:82px; z-index:20;
    color:$textHex; font-size:12px; font-weight:600;
    display:flex; flex-direction:column; gap:5px; align-items:flex-start; pointer-events:none;
  }
  .tv-leg-row {
    display:flex; flex-wrap:wrap; gap:10px; align-items:center;
    background:$legendBg; padding:4px 10px; border-radius:6px;
  }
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
  #tv-rsi-wrap {
    height:118px; min-height:118px; border-top:1px solid $borderHex; position:relative; background:$bgHex;
    display:${_showRsi ? 'block' : 'none'};
  }
  #tv-rsi-chart { width:100%; height:100%; }
  #tv-rsi-label {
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
<script src="https://unpkg.com/lightweight-charts@4.2.0/dist/lightweight-charts.standalone.production.js"></script>
</head>
<body>
<div id="tv-shell">
  <div id="tv-draw-bar">
    <button class="draw-btn active" id="tool-cursor" title="Crosshair & Pan" onclick="setDrawTool('cursor')">✛</button>
    <button class="draw-btn" id="tool-trend" title="Trend Line" onclick="setDrawTool('trend')">╱</button>
    <button class="draw-btn" id="tool-hline" title="Horizontal Line" onclick="setDrawTool('hline')">―</button>
    <button class="draw-btn" id="tool-vline" title="Vertical Line" onclick="setDrawTool('vline')">│</button>
    <button class="draw-btn" id="tool-fib" title="Fib Retracement (0% - 100%)" onclick="setDrawTool('fib')">𝔽</button>
    <button class="draw-btn" id="tool-long" title="Long Position (Risk:Reward)" onclick="setDrawTool('long')" style="color:#26a69a;">▲</button>
    <button class="draw-btn" id="tool-short" title="Short Position (Risk:Reward)" onclick="setDrawTool('short')" style="color:#ef5350;">▼</button>
    <button class="draw-btn" id="tool-rect" title="Zone / Rectangle" onclick="setDrawTool('rect')">▭</button>
    <button class="draw-btn" id="tool-measure" title="Price Range / Measure (% & ₹)" onclick="setDrawTool('measure')">📏</button>
    <div class="draw-sep"></div>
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
          ${_showEma ? '<span class="tag-ema9" id="leg-ema9">EMA(9)</span><span class="tag-ema" id="leg-ema">EMA(20)</span>' : ''}
          ${_showEma50 ? '<span class="tag-ema50" id="leg-ema50">EMA(50)</span>' : ''}
          ${_showVwap ? '<span class="tag-vwap" id="leg-vwap">VWAP</span>' : ''}
          ${_showBb ? '<span class="tag-bb">BB(20,2)</span>' : ''}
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
      <div id="tv-chart"></div>
    </div>
    <div id="tv-rsi-wrap">
      <div id="tv-rsi-label">RSI (14): <span id="leg-rsi">--</span></div>
      <div id="tv-rsi-chart"></div>
    </div>
    <div id="tv-bottom-bar">
      <div class="tv-b-group">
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
    var chart = LightweightCharts.createChart(container, {
      layout: { background: { type: 'solid', color: '$bgHex' }, textColor: '$textHex', attributionLogo: false },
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
    var ema9s = ${jsonEncode(ema9Data)};
    var emas = ${jsonEncode(emaData)};
    var ema50s = ${jsonEncode(ema50Data)};
    var vwaps = ${jsonEncode(vwapData)};
    var rsis = ${jsonEncode(rsiData)};
    var bbUp = ${jsonEncode(bbUpperData)};
    var bbLo = ${jsonEncode(bbLowerData)};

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
    if (${_showEma ? 'true' : 'false'}) {
      ema9Series = chart.addLineSeries({ color: '#38bdf8', lineWidth: 1.4, title: 'EMA 9', lastValueVisible: false, priceLineVisible: false });
      ema9Series.setData(ema9s);
      emaSeries = chart.addLineSeries({ color: '#f59e0b', lineWidth: 1.8, title: 'EMA 20', lastValueVisible: false, priceLineVisible: false });
      emaSeries.setData(emas);
    }

    var ema50Series = null;
    if (${_showEma50 ? 'true' : 'false'}) {
      ema50Series = chart.addLineSeries({ color: '#a855f7', lineWidth: 1.8, title: 'EMA 50', lastValueVisible: false, priceLineVisible: false });
      ema50Series.setData(ema50s);
    }

    var vwapSeries = null;
    if (${_showVwap ? 'true' : 'false'}) {
      vwapSeries = chart.addLineSeries({ color: '#ec4899', lineWidth: 1.5, lineStyle: 2, title: 'VWAP', lastValueVisible: false, priceLineVisible: false });
      vwapSeries.setData(vwaps);
    }

    var bbUpperSeries = null;
    var bbLowerSeries = null;
    if (${_showBb ? 'true' : 'false'}) {
      bbUpperSeries = chart.addLineSeries({ color: 'rgba(96, 165, 250, 0.85)', lineWidth: 1.2, title: 'BB Upper', lastValueVisible: false, priceLineVisible: false });
      bbLowerSeries = chart.addLineSeries({ color: 'rgba(96, 165, 250, 0.85)', lineWidth: 1.2, title: 'BB Lower', lastValueVisible: false, priceLineVisible: false });
      bbUpperSeries.setData(bbUp);
      bbLowerSeries.setData(bbLo);
    }

    // ── Synchronized RSI(14) Sub-Pane ──
    var rsiChart = null;
    var rsiSeries = null;
    if (${_showRsi ? 'true' : 'false'}) {
      var rsiContainer = document.getElementById('tv-rsi-chart');
      rsiChart = LightweightCharts.createChart(rsiContainer, {
        layout: { background: { type: 'solid', color: '$bgHex' }, textColor: '$subHex', attributionLogo: false },
        grid: { vertLines: { color: '$gridHex' }, horzLines: { color: '$gridHex' } },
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
      var syncingRange = false;
      chart.timeScale().subscribeVisibleLogicalRangeChange(function(r) {
        if (syncingRange || !r) return;
        syncingRange = true;
        rsiChart.timeScale().setVisibleLogicalRange(r);
        syncingRange = false;
      });
      rsiChart.timeScale().subscribeVisibleLogicalRangeChange(function(r) {
        if (syncingRange || !r) return;
        syncingRange = true;
        chart.timeScale().setVisibleLogicalRange(r);
        syncingRange = false;
      });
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
      if (legEma9 && e9Val && e9Val.value !== undefined) legEma9.textContent = 'EMA9: ' + e9Val.value.toFixed(2);
      if (legEma && emaVal && emaVal.value !== undefined) legEma.textContent = 'EMA20: ' + emaVal.value.toFixed(2);
      if (legEma50 && e50Val && e50Val.value !== undefined) legEma50.textContent = 'EMA50: ' + e50Val.value.toFixed(2);
      if (legVwap && vwVal && vwVal.value !== undefined) legVwap.textContent = 'VWAP: ' + vwVal.value.toFixed(2);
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

    // ── Pro Drawing Overlay (Trend, HLine, VLine, Fib, Long/Short RR, Rect, Measure + Magnet) ──
    var activeTool = 'cursor';
    var magnetOn = false;
    var drawings = [];
    var draft = null;

    function syncCanvasSize() {
      canvas.width = container.clientWidth;
      canvas.height = container.clientHeight;
      chart.applyOptions({ width: container.clientWidth, height: container.clientHeight });
      if (rsiChart) {
        var rc = document.getElementById('tv-rsi-chart');
        rsiChart.applyOptions({ width: rc.clientWidth, height: rc.clientHeight });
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
        ctx.strokeStyle = d.type === 'hline' ? '#f59e0b' : (d.type === 'vline' ? '#a855f7' : '#38bdf8');
        ctx.lineWidth = 1.8;
        ctx.setLineDash([]);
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
        } else if (d.type === 'vline') {
          ctx.moveTo(p1.x, 0);
          ctx.lineTo(p1.x, canvas.height);
          ctx.stroke();
        } else if (d.type === 'rect') {
          ctx.fillStyle = 'rgba(56, 189, 248, 0.14)';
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
      }
    }

    window.setDrawTool = function(tool) {
      activeTool = tool;
      ['cursor', 'trend', 'hline', 'vline', 'fib', 'long', 'short', 'rect', 'measure'].forEach(function(t) {
        var btn = document.getElementById('tool-' + t);
        if (btn) btn.classList.toggle('active', t === tool);
      });
      canvas.classList.toggle('drawing', tool !== 'cursor');
    };
    window.toggleMagnet = function() {
      magnetOn = !magnetOn;
      var btn = document.getElementById('btn-magnet');
      if (btn) btn.classList.toggle('active', magnetOn);
    };
    window.undoDrawing = function() { if (drawings.length > 0) { drawings.pop(); redraw(); } };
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
      if (activeTool === 'hline' || activeTool === 'vline') {
        drawings.push({ type: activeTool, p1: pt, p2: pt });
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
        if (msg.type === 'replaceDataPreserveRange' && Array.isArray(msg.candles)) {
          var prevRange = chart.timeScale().getVisibleLogicalRange();
          var added = msg.addedCount || 0;
          candles = msg.candles;
          lines = msg.lines || lines;
          vols = msg.vols || vols;
          ema9s = msg.ema9 || ema9s;
          emas = msg.emas || emas;
          ema50s = msg.ema50 || ema50s;
          vwaps = msg.vwap || vwaps;
          rsis = msg.rsi || rsis;
          bbUp = msg.bbUp || bbUp;
          bbLo = msg.bbLo || bbLo;
          mainSeries.setData(isOhlcType ? candles : lines);
          if (volSeries) volSeries.setData(vols);
          if (ema9Series) ema9Series.setData(ema9s);
          if (emaSeries) emaSeries.setData(emas);
          if (ema50Series) ema50Series.setData(ema50s);
          if (vwapSeries) vwapSeries.setData(vwaps);
          if (rsiSeries) rsiSeries.setData(rsis);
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
          var lastBar = candles[candles.length - 1];
          var lastTime = lastBar.time;
          lastBar.open = msg.open;
          lastBar.high = msg.high;
          lastBar.low = msg.low;
          lastBar.close = msg.close;
          if (isOhlcType) {
            mainSeries.update({ time: lastTime, open: msg.open, high: msg.high, low: msg.low, close: msg.close });
          } else {
            mainSeries.update({ time: lastTime, value: msg.close });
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

  Widget _buildTradingViewWidget({String suffix = 'main'}) {
    final viewId = 'py-tv-live-$suffix-${_selectedInstrument.tradingSymbol}-$_timeframe-$_chartType-$_showEma-$_showEma50-$_showVwap-$_showBb-$_showVolume-$_showRsi-$_tvDarkTheme-$_tvViewNonce';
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

  void _openIndicatorsDialog() {
    _setDialogPointerBlock(true);
    showDialog<void>(
      context: context,
      barrierColor: Colors.black38,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlg) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: const Row(
            children: [
              Icon(Icons.functions_rounded, color: Color(0xFF2962FF), size: 20),
              SizedBox(width: 8),
              Text('Indicators & Display', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
            ],
          ),
          content: SizedBox(
            width: 340,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CheckboxListTile(
                  dense: true,
                  title: const Text('EMA (9 & 20)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  subtitle: const Text('Fast & Medium Moving Averages', style: TextStyle(fontSize: 11)),
                  value: _showEma,
                  onChanged: (v) {
                    setState(() => _showEma = v ?? false);
                    setDlg(() {});
                  },
                ),
                CheckboxListTile(
                  dense: true,
                  title: const Text('EMA (50)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  subtitle: const Text('Medium-Term Trend Line', style: TextStyle(fontSize: 11)),
                  value: _showEma50,
                  onChanged: (v) {
                    setState(() => _showEma50 = v ?? false);
                    setDlg(() {});
                  },
                ),
                CheckboxListTile(
                  dense: true,
                  title: const Text('VWAP', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  subtitle: const Text('Volume Weighted Average Price', style: TextStyle(fontSize: 11)),
                  value: _showVwap,
                  onChanged: (v) {
                    setState(() => _showVwap = v ?? false);
                    setDlg(() {});
                  },
                ),
                CheckboxListTile(
                  dense: true,
                  title: const Text('Bollinger Bands (20, 2)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  value: _showBb,
                  onChanged: (v) {
                    setState(() => _showBb = v ?? false);
                    setDlg(() {});
                  },
                ),
                CheckboxListTile(
                  dense: true,
                  title: const Text('Volume Overlay', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  value: _showVolume,
                  onChanged: (v) {
                    setState(() => _showVolume = v ?? true);
                    setDlg(() {});
                  },
                ),
                CheckboxListTile(
                  dense: true,
                  title: const Text('RSI (14) Oscillator Pane', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  value: _showRsi,
                  onChanged: (v) {
                    setState(() => _showRsi = v ?? false);
                    setDlg(() {});
                  },
                ),
                const Divider(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Renderer Mode', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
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
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
          ],
        ),
      ),
    ).whenComplete(() => _setDialogPointerBlock(false));
  }

  @override
  Widget build(BuildContext context) {
    final isPos = _dayChange >= 0;
    final changeColor = isPos ? const Color(0xFF089981) : const Color(0xFFF23645);
    final activeIndicatorCount = (_showEma ? 1 : 0) + (_showEma50 ? 1 : 0) + (_showVwap ? 1 : 0) + (_showBb ? 1 : 0) + (_showRsi ? 1 : 0);

    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── TradingView-Style Single Clean Top Toolbar ─────────────────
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
                  // Clickable Symbol Picker (Modal dialog blocks iframe click bleed cleanly)
                  InkWell(
                    onTap: _openIndianStockSearchDialog,
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFFE0E3EB)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.search_rounded, size: 15, color: Color(0xFF131722)),
                          const SizedBox(width: 6),
                          Text(_selectedInstrument.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFF131722))),
                          const SizedBox(width: 5),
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
                          const SizedBox(width: 4),
                          const Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: Color(0xFF64748B)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline_rounded, size: 18, color: Color(0xFF475569)),
                    tooltip: 'Search / Switch Stock',
                    visualDensity: VisualDensity.compact,
                    onPressed: _openIndianStockSearchDialog,
                  ),

                  Container(width: 1, height: 22, color: const Color(0xFFE0E3EB), margin: const EdgeInsets.symmetric(horizontal: 6)),

                  // Timeframe Buttons (1m 5m 15m 1h D)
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

                  Container(width: 1, height: 22, color: const Color(0xFFE0E3EB), margin: const EdgeInsets.symmetric(horizontal: 6)),

                  // Candle Style Button (Modal blocks iframe bleed cleanly)
                  InkWell(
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
                  ),

                  Container(width: 1, height: 22, color: const Color(0xFFE0E3EB), margin: const EdgeInsets.symmetric(horizontal: 4)),

                  // TradingView-Style Indicators Button ("fx Indicators")
                  InkWell(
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
                  ),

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

                  // Quick Trade BUY / SELL
                  SizedBox(
                    height: 28,
                    child: ElevatedButton(
                      onPressed: () => _executeQuickTrade('BUY'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2962FF),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
                      ),
                      child: const Text('BUY', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11)),
                    ),
                  ),
                  const SizedBox(width: 5),
                  SizedBox(
                    height: 28,
                    child: ElevatedButton(
                      onPressed: () => _executeQuickTrade('SELL'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFF23645),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
                      ),
                      child: const Text('SELL', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11)),
                    ),
                  ),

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
