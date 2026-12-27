import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../constants/api_url_constants.dart';

class LiveQuote {
  final String symbol;
  final String tradingSymbol;
  final double ltp;
  final double prevClose;
  final double change;
  final double changePct;
  final double high;
  final double low;
  final int volume;
  final int oi;

  const LiveQuote({
    required this.symbol,
    this.tradingSymbol = '',
    required this.ltp,
    required this.prevClose,
    required this.change,
    required this.changePct,
    required this.high,
    required this.low,
    required this.volume,
    this.oi = 0,
  });

  factory LiveQuote.fromJson(String key, Map<String, dynamic> json) {
    return LiveQuote(
      symbol: (json['symbol'] ?? key).toString().toUpperCase(),
      tradingSymbol: (json['tradingSymbol'] ?? '').toString(),
      ltp: (json['ltp'] as num?)?.toDouble() ?? 0.0,
      prevClose: (json['prevClose'] as num?)?.toDouble() ?? 0.0,
      change: (json['change'] as num?)?.toDouble() ?? 0.0,
      changePct: (json['changePct'] as num?)?.toDouble() ?? 0.0,
      high: (json['high'] as num?)?.toDouble() ?? 0.0,
      low: (json['low'] as num?)?.toDouble() ?? 0.0,
      volume: (json['volume'] as num?)?.toInt() ?? 0,
      oi: (json['oi'] as num?)?.toInt() ?? 0,
    );
  }
}

class LiveMarketDataService extends ChangeNotifier {
  static final LiveMarketDataService _instance = LiveMarketDataService._internal();
  factory LiveMarketDataService() => _instance;
  LiveMarketDataService._internal();

  final Map<String, LiveQuote> _quotes = {};
  final Map<String, LiveQuote> _commodities = {};
  final Map<String, Map<String, dynamic>> _optionChainCache = {};
  final Map<String, DateTime> _lastOptionChainFetch = {};
  final Set<String> _inFlightOptionChains = {};
  Timer? _pollTimer;
  Timer? _priorityTimer;
  bool _isFetching = false;
  bool _isFetchingPriority = false;
  bool _isFetchingCommodities = false;
  bool _isLiveConnected = false;
  DateTime? _lastUpdated;
  DateTime? _lastQuotesFetch;
  DateTime? _lastPriorityFetch;
  DateTime? _lastCommoditiesFetch;
  DateTime? _backoffUntil;
  int _backoffSeconds = 2;
  String _serverOutboundIp = '200.97.177.140';
  String? _activeWatchSymbol;
  final Set<String> _extraWatchSymbols = {};

  static const List<String> _prioritySymbols = [
    'NIFTY',
    'BANKNIFTY',
    'SENSEX',
    'INDIAVIX',
    'NIFTYBEES',
    'BANKBEES',
    'RELIANCE',
    'HDFCBANK',
    'INFY',
    'TCS',
    'ICICIBANK',
  ];

  static const Duration _priorityPollInterval = Duration(milliseconds: 350);
  static const Duration _quotesPollInterval = Duration(milliseconds: 700);
  static const Duration _minPriorityCooldown = Duration(milliseconds: 250);
  static const Duration _minQuotesCooldown = Duration(milliseconds: 500);
  static const Duration _minCommoditiesCooldown = Duration(milliseconds: 500);
  static const Duration _minOptionChainCooldown = Duration(milliseconds: 900);

  void setExtraWatchSymbols(Iterable<String> symbols) {
    final next = <String>{};
    for (final raw in symbols) {
      final clean = _normalizeSymbolKey(raw);
      if (clean.isNotEmpty) next.add(clean);
    }
    if (next.length != _extraWatchSymbols.length || !next.every(_extraWatchSymbols.contains)) {
      _extraWatchSymbols
        ..clear()
        ..addAll(next);
      fetchPriorityNow(force: true);
      if (_extraWatchSymbols.any(_commodityAliases.contains)) {
        fetchCommoditiesNow(force: true);
      }
    }
  }

  void setActiveWatchSymbol(String? rawSymbol) {
    if (rawSymbol == null || rawSymbol.trim().isEmpty) {
      _activeWatchSymbol = null;
      return;
    }
    var clean = rawSymbol
        .toUpperCase()
        .replaceAll('-EQ', '')
        .replaceAll(' 50', '')
        .replaceAll(' ', '')
        .trim();
    if (clean == 'NIFTY50') clean = 'NIFTY';
    if (clean == 'BANKNIFTY') clean = 'BANKNIFTY';
    if (_activeWatchSymbol != clean) {
      _activeWatchSymbol = clean;
      fetchPriorityNow(force: true);
    }
  }

  bool get isLiveConnected => _isLiveConnected;
  DateTime? get lastUpdated => _lastUpdated;
  String get serverOutboundIp => _serverOutboundIp;
  Map<String, LiveQuote> get allQuotes => Map.unmodifiable(_quotes);
  Map<String, LiveQuote> get allCommodities => Map.unmodifiable(_commodities);

  static const Map<String, String> _indianExchangeHolidays = {
    // 2025
    '2025-02-26': 'Mahashivratri',
    '2025-03-14': 'Holi',
    '2025-03-31': 'Id-Ul-Fitr',
    '2025-04-10': 'Mahavir Jayanti',
    '2025-04-14': 'Ambedkar Jayanti',
    '2025-04-18': 'Good Friday',
    '2025-05-01': 'Maharashtra Day',
    '2025-08-15': 'Independence Day',
    '2025-08-27': 'Ganesh Chaturthi',
    '2025-10-02': 'Gandhi Jayanti / Dussehra',
    '2025-10-21': 'Diwali Laxmi Pujan',
    '2025-10-22': 'Balipratipada',
    '2025-11-05': 'Guru Nanak Jayanti',
    '2025-12-25': 'Christmas',
    // 2026
    '2026-01-26': 'Republic Day',
    '2026-03-03': 'Holi',
    '2026-03-26': 'Ram Navami',
    '2026-03-31': 'Mahavir Jayanti',
    '2026-04-03': 'Good Friday',
    '2026-04-14': 'Ambedkar Jayanti',
    '2026-05-01': 'Maharashtra Day',
    '2026-05-28': 'Bakri Id',
    '2026-06-26': 'Muharram',
    '2026-09-14': 'Ganesh Chaturthi',
    '2026-10-02': 'Gandhi Jayanti',
    '2026-10-20': 'Dussehra',
    '2026-11-10': 'Balipratipada',
    '2026-11-24': 'Guru Nanak Jayanti',
    '2026-12-25': 'Christmas',
    // 2027
    '2027-01-26': 'Republic Day',
    '2027-03-26': 'Good Friday',
    '2027-04-14': 'Ambedkar Jayanti',
    '2027-05-01': 'Maharashtra Day',
    '2027-08-15': 'Independence Day',
    '2027-10-02': 'Gandhi Jayanti',
    '2027-12-25': 'Christmas',
  };

  static DateTime nowIst() =>
      DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));

  static String _istKey(DateTime dt) {
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '${dt.year}-$m-$d';
  }

  static bool isWeekendIst([DateTime? dt]) {
    final t = dt ?? nowIst();
    return t.weekday == DateTime.saturday || t.weekday == DateTime.sunday;
  }

  static String? holidayNameIst([DateTime? dt]) {
    final t = dt ?? nowIst();
    return _indianExchangeHolidays[_istKey(t)];
  }

  static bool isTradingDayIst([DateTime? dt]) {
    final t = dt ?? nowIst();
    return !isWeekendIst(t) && holidayNameIst(t) == null;
  }

  static bool isNseOpenNow([DateTime? dt]) {
    final t = dt ?? nowIst();
    if (!isTradingDayIst(t)) return false;
    final mins = t.hour * 60 + t.minute;
    return mins >= (9 * 60 + 15) && mins <= (15 * 60 + 30);
  }

  static bool isMcxOpenNow([DateTime? dt]) {
    final t = dt ?? nowIst();
    if (!isTradingDayIst(t)) return false;
    final mins = t.hour * 60 + t.minute;
    return mins >= (9 * 60) && mins <= (23 * 60 + 30);
  }

  static bool isAnyIndianMarketOpenNow([DateTime? dt]) {
    final t = dt ?? nowIst();
    return isNseOpenNow(t) || isMcxOpenNow(t);
  }

  static bool isExchangeOpenForSymbol(String rawSymbol, {String exchange = ''}) {
    final ex = exchange.trim().toUpperCase();
    final up = rawSymbol.trim().toUpperCase().replaceAll(' FUT', '').replaceAll('-FUT', '');
    final bool isMcx = ex == 'MCX' ||
        _commodityAliases.any((c) => up == c || up.startsWith(c));
    return isMcx ? isMcxOpenNow() : isNseOpenNow();
  }

  static String marketSessionLabel([DateTime? dt]) {
    final t = dt ?? nowIst();
    if (isWeekendIst(t)) {
      return t.weekday == DateTime.sunday ? 'MARKET CLOSED (SUNDAY)' : 'MARKET CLOSED (SATURDAY)';
    }
    final hol = holidayNameIst(t);
    if (hol != null) {
      return 'HOLIDAY CLOSED ($hol)';
    }
    final nse = isNseOpenNow(t);
    final mcx = isMcxOpenNow(t);
    if (nse && mcx) return 'NSE & MCX LIVE';
    if (mcx) return 'NSE CLOSED • MCX LIVE';
    final mins = t.hour * 60 + t.minute;
    if (mins < 9 * 60) return 'PRE-OPEN • CLOSED';
    return 'AFTER HOURS • CLOSED';
  }

  bool get _isTabHidden {
    try {
      return html.document.hidden == true;
    } catch (_) {
      return false;
    }
  }

  bool get _isBackingOff {
    final until = _backoffUntil;
    return until != null && DateTime.now().isBefore(until);
  }

  void _triggerBackoff({int? overrideSeconds}) {
    final secs = overrideSeconds ?? _backoffSeconds;
    _backoffUntil = DateTime.now().add(Duration(seconds: secs));
    _backoffSeconds = (_backoffSeconds + 1).clamp(1, 3);
  }

  void _resetBackoff() {
    _backoffUntil = null;
    _backoffSeconds = 1;
  }

  /// Non-blocking brief pause, capped to 2 seconds max so UI never appears frozen
  void pauseBriefly([Duration duration = const Duration(seconds: 2)]) {
    final target = DateTime.now().add(duration);
    if (_backoffUntil == null || target.isAfter(_backoffUntil!)) {
      _backoffUntil = target;
    }
  }

  static const Set<String> _commodityAliases = {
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

  String _normalizeSymbolKey(String rawSymbol) {
    var clean = rawSymbol
        .toUpperCase()
        .replaceAll('MCX:', '')
        .replaceAll('NSE:', '')
        .replaceAll('BSE:', '')
        .replaceAll(' 50', '')
        .replaceAll(' ', '')
        .split('-')
        .first
        .trim();
    clean = clean
        .replaceFirst(RegExp(r'\d{1,2}[A-Z]{3}\d{2,4}FUT$'), '')
        .replaceFirst(RegExp(r'FUT$'), '');
    if (clean.length > 3 && clean.endsWith('MCX')) {
      final base = clean.substring(0, clean.length - 3);
      if (_commodityAliases.contains(base)) {
        clean = base;
      }
    }
    return clean;
  }

  LiveQuote? getQuote(String rawSymbol) {
    final clean = _normalizeSymbolKey(rawSymbol);
    if (_commodityAliases.contains(clean)) {
      if (_commodities.containsKey(clean)) return _commodities[clean];
    }
    if (_quotes.containsKey(clean)) return _quotes[clean];
    if (_commodities.containsKey(clean)) return _commodities[clean];
    if (clean == 'NIFTY50' && _quotes.containsKey('NIFTY')) return _quotes['NIFTY'];
    if (clean == 'BANKNIFTY' && _quotes.containsKey('BANKNIFTY')) return _quotes['BANKNIFTY'];
    if (clean == 'MIDCAPNIFTY' && _quotes.containsKey('MIDCPNIFTY')) return _quotes['MIDCPNIFTY'];
    if (clean == 'RECLTD' && _quotes.containsKey('REC')) return _quotes['REC'];
    if (clean == 'REC' && _quotes.containsKey('RECLTD')) return _quotes['RECLTD'];
    if (clean == 'TMPV' && _quotes.containsKey('TATAMOTORS')) return _quotes['TATAMOTORS'];
    if (clean == 'ETERNAL' && _quotes.containsKey('ZOMATO')) return _quotes['ZOMATO'];
    return null;
  }

  LiveQuote? getCommodityQuote(String rawSymbol) {
    final clean = _normalizeSymbolKey(rawSymbol);
    return _commodities[clean];
  }

  void start() {
    if (_pollTimer != null && _pollTimer!.isActive) return;
    _fetchServerModeAndIp();
    fetchPriorityNow(force: true);
    fetchNow(force: true);
    fetchCommoditiesNow();
    // Sub-second priority lane for header indices & active chart stock
    _priorityTimer?.cancel();
    _priorityTimer = Timer.periodic(_priorityPollInterval, (_) {
      if (_isTabHidden || _isBackingOff) return;
      if (!isAnyIndianMarketOpenNow() && _quotes.isNotEmpty) return;
      fetchPriorityNow();
    });
    // Full 100+ stock universe & commodity poll
    _pollTimer = Timer.periodic(_quotesPollInterval, (_) {
      if (_isTabHidden || _isBackingOff) return;
      if (isNseOpenNow() || _quotes.isEmpty) {
        fetchNow();
      }
      if (isMcxOpenNow() || _commodities.isEmpty) {
        fetchCommoditiesNow();
      }
    });
  }

  Future<void> fetchPriorityNow({bool force = false}) async {
    if (_isFetchingPriority) return;
    if (!force && (_isTabHidden || _isBackingOff)) return;
    final now = DateTime.now();
    if (!force &&
        _lastPriorityFetch != null &&
        now.difference(_lastPriorityFetch!) < _minPriorityCooldown) {
      return;
    }
    _isFetchingPriority = true;
    _lastPriorityFetch = now;
    try {
      final syms = <String>[..._prioritySymbols];
      final watch = _activeWatchSymbol;
      if (watch != null && watch.isNotEmpty && !_commodityAliases.contains(watch) && !syms.contains(watch)) {
        syms.add(watch);
      }
      for (final extra in _extraWatchSymbols) {
        if (extra.isNotEmpty && !_commodityAliases.contains(extra) && !syms.contains(extra) && syms.length < 18) {
          syms.add(extra);
        }
      }
      final resp = await http
          .get(Uri.parse('${ApiUrls.baseUrl}/api/v1/market/quotes?symbols=${Uri.encodeComponent(syms.join(','))}'))
          .timeout(const Duration(seconds: 5));

      if (resp.statusCode == 429 || resp.statusCode == 503) {
        _triggerBackoff();
        return;
      }
      if (resp.statusCode == 200) {
        _resetBackoff();
        final decoded = jsonDecode(resp.body);
        if (decoded is Map<String, dynamic> && decoded['data'] is Map) {
          final dataMap = Map<String, dynamic>.from(decoded['data'] as Map);
          bool updated = false;
          dataMap.forEach((k, v) {
            if (v is Map) {
              final symKey = k.toString().toUpperCase();
              final q = LiveQuote.fromJson(k.toString(), Map<String, dynamic>.from(v));
              if (q.ltp > 0) {
                final prev = _quotes[symKey];
                if (prev == null || prev.ltp != q.ltp || prev.volume != q.volume) {
                  updated = true;
                }
                _quotes[symKey] = q;
              }
            }
          });
          _isLiveConnected = true;
          _lastUpdated = DateTime.now();
          if (updated) {
            notifyListeners();
          }
        }
      }
    } catch (_) {
      // Do not trigger heavy backoff on priority fast-lane timeouts
    } finally {
      _isFetchingPriority = false;
    }
  }

  Future<void> _fetchServerModeAndIp() async {
    if (_isBackingOff) return;
    try {
      final resp = await http
          .get(Uri.parse('${ApiUrls.baseUrl}/api/v1/market/mode'))
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode == 429 || resp.statusCode == 503) {
        _triggerBackoff();
        return;
      }
      if (resp.statusCode == 200) {
        _resetBackoff();
        final decoded = jsonDecode(resp.body);
        if (decoded is Map<String, dynamic>) {
          final ip = (decoded['serverOutboundIp'] ?? '').toString().trim();
          if (ip.isNotEmpty && ip.contains('.')) {
            _serverOutboundIp = ip;
            notifyListeners();
          }
        }
      }
    } catch (_) {
      _triggerBackoff();
    }
  }

  Future<void> fetchNow({bool force = false}) async {
    if (_isFetching) return;
    if (!force && (_isTabHidden || _isBackingOff)) return;
    final now = DateTime.now();
    if (!force &&
        _lastQuotesFetch != null &&
        now.difference(_lastQuotesFetch!) < _minQuotesCooldown) {
      return;
    }
    _isFetching = true;
    _lastQuotesFetch = now;
    try {
      final resp = await http
          .get(Uri.parse('${ApiUrls.baseUrl}/api/v1/market/quotes'))
          .timeout(const Duration(seconds: 10));

      if (resp.statusCode == 429 || resp.statusCode == 503) {
        _triggerBackoff();
        return;
      }
      if (resp.statusCode == 200) {
        _resetBackoff();
        final decoded = jsonDecode(resp.body);
        if (decoded is Map<String, dynamic> && decoded['data'] is Map) {
          final dataMap = Map<String, dynamic>.from(decoded['data'] as Map);
          bool updated = false;
          dataMap.forEach((k, v) {
            if (v is Map) {
              final q = LiveQuote.fromJson(k.toString(), Map<String, dynamic>.from(v));
              if (q.ltp > 0) {
                _quotes[k.toString().toUpperCase()] = q;
                updated = true;
              }
            }
          });
          if (updated) {
            _isLiveConnected = true;
            _lastUpdated = DateTime.now();
            notifyListeners();
          }
        }
      }
    } catch (_) {
      _triggerBackoff(overrideSeconds: 1);
    } finally {
      _isFetching = false;
    }
  }

  Future<void> fetchCommoditiesNow({bool force = false}) async {
    if (_isFetchingCommodities) return;
    if (!force && (_isTabHidden || _isBackingOff)) return;
    final now = DateTime.now();
    if (!force &&
        _lastCommoditiesFetch != null &&
        now.difference(_lastCommoditiesFetch!) < _minCommoditiesCooldown) {
      return;
    }
    _isFetchingCommodities = true;
    _lastCommoditiesFetch = now;
    try {
      final resp = await http
          .get(Uri.parse('${ApiUrls.baseUrl}/api/v1/market/commodities'))
          .timeout(const Duration(seconds: 6));

      if (resp.statusCode == 429 || resp.statusCode == 503) {
        _triggerBackoff();
        return;
      }
      if (resp.statusCode == 200) {
        _resetBackoff();
        final decoded = jsonDecode(resp.body);
        if (decoded is Map<String, dynamic> && decoded['data'] is Map) {
          final dataMap = Map<String, dynamic>.from(decoded['data'] as Map);
          bool updated = false;
          dataMap.forEach((k, v) {
            if (v is Map) {
              final symKey = k.toString().toUpperCase();
              final q = LiveQuote.fromJson(k.toString(), Map<String, dynamic>.from(v));
              if (q.ltp > 0) {
                final prev = _commodities[symKey];
                if (prev == null || prev.ltp != q.ltp || prev.volume != q.volume) {
                  updated = true;
                }
                _commodities[symKey] = q;
              }
            }
          });
          if (updated) {
            _isLiveConnected = true;
            _lastUpdated = DateTime.now();
            notifyListeners();
          }
        }
      }
    } catch (_) {
      _triggerBackoff(overrideSeconds: 1);
    } finally {
      _isFetchingCommodities = false;
    }
  }

  Future<Map<String, dynamic>?> fetchOptionChain(String underlying, {bool force = false}) async {
    final key = underlying.toUpperCase().trim();
    if (_inFlightOptionChains.contains(key)) {
      return _optionChainCache[key];
    }
    if (!force && (_isTabHidden || _isBackingOff)) {
      return _optionChainCache[key];
    }
    final now = DateTime.now();
    final lastFetch = _lastOptionChainFetch[key];
    if (!force &&
        lastFetch != null &&
        now.difference(lastFetch) < _minOptionChainCooldown &&
        _optionChainCache.containsKey(key)) {
      return _optionChainCache[key];
    }

    _inFlightOptionChains.add(key);
    _lastOptionChainFetch[key] = now;
    try {
      final resp = await http
          .get(Uri.parse('${ApiUrls.baseUrl}/api/v1/market/option-chain?underlying=${Uri.encodeComponent(key)}'))
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode == 429 || resp.statusCode == 503) {
        _triggerBackoff();
        return _optionChainCache[key];
      }
      if (resp.statusCode == 200) {
        _resetBackoff();
        final decoded = jsonDecode(resp.body);
        if (decoded is Map<String, dynamic> && decoded['status'] == 'SUCCESS') {
          _optionChainCache[key] = decoded;
          return decoded;
        }
      }
    } catch (_) {
      _triggerBackoff();
    } finally {
      _inFlightOptionChains.remove(key);
    }
    return _optionChainCache[key];
  }

  Future<List<Map<String, dynamic>>> fetchCandles({
    required String symbol,
    String exchange = 'NSE',
    String timeframe = '5m',
    int? endMs,
    int limit = 600,
  }) async {
    try {
      final extra = endMs != null ? '&endMs=$endMs' : '';
      final uri = Uri.parse(
        '${ApiUrls.baseUrl}/api/v1/market/candles?symbol=${Uri.encodeComponent(symbol)}&exchange=${Uri.encodeComponent(exchange)}&timeframe=${Uri.encodeComponent(timeframe)}&limit=$limit$extra',
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 10));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map && decoded['status'] == 'SUCCESS' && decoded['candles'] is List) {
          return (decoded['candles'] as List)
              .whereType<Map>()
              .map((m) => Map<String, dynamic>.from(m))
              .toList();
        }
      }
    } catch (_) {}
    return [];
  }

  Future<List<Map<String, dynamic>>> searchInstruments(
    String query, {
    String exchange = 'NSE',
  }) async {
    final clean = query.trim();
    if (clean.length < 2) return [];
    try {
      final uri = Uri.parse(
        '${ApiUrls.baseUrl}/api/v1/market/search?q=${Uri.encodeComponent(clean)}&exchange=${Uri.encodeComponent(exchange)}',
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map && decoded['data'] is List) {
          return (decoded['data'] as List)
              .whereType<Map>()
              .map((m) => Map<String, dynamic>.from(m))
              .toList();
        }
      }
    } catch (_) {}
    return [];
  }

  Future<double?> fetchLiveFunds({String? clientId}) async {
    try {
      final uri = clientId != null && clientId.isNotEmpty
          ? Uri.parse('${ApiUrls.baseUrl}/api/v1/market/funds?clientId=${Uri.encodeComponent(clientId)}')
          : Uri.parse('${ApiUrls.baseUrl}/api/v1/market/funds');
      final resp = await http.get(uri).timeout(const Duration(seconds: 10));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map<String, dynamic> && decoded['status'] == 'SUCCESS') {
          return (decoded['availableCash'] as num?)?.toDouble();
        }
      }
    } catch (_) {}
    return null;
  }
}
