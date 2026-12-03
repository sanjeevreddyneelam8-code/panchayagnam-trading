import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../reusable_widets/order_placement_ticket_dialog.dart';
import '../../../service/copy_trading_engine.dart';
import '../../../service/live_market_data_service.dart';
import '../../../service/theme_mode_service.dart';

/// TradeMarketStockGroView
/// Panchayagnam Trade Market • Institutional Alpha Hub & Quantitative Trading Floor
///
/// Upgraded for maximum client clarity & visual impact:
/// - Real-time 1.1s live tick engine across Benchmark Indices, SEBI Alpha Calls, Movers & Paper Portfolio
/// - Live Index Sparkline Strip (NIFTY 50, BANK NIFTY, FINNIFTY, SENSEX, INDIA VIX, MIDCAP NIFTY)
/// - Clickable Sector Performance Treemap + Visual Strike OI Wall & Smart Money Flow
/// - Price Ladder Progress Trackers (SL -> Entry -> Live LTP -> Target 1 -> Target 2)
/// - Multi-mode Movers (Gainers, Volume Shockers, Losers, 52W Breakouts) with live sparklines
/// - Interactive Virtual Practice Composer (₹10,00,000 Paper Capital) with live MTM P&L
class TradeMarketStockGroView extends StatefulWidget {
  final int initialTabIndex;
  const TradeMarketStockGroView({super.key, this.initialTabIndex = 0});

  @override
  State<TradeMarketStockGroView> createState() => _TradeMarketStockGroViewState();
}

class _TradeMarketStockGroViewState extends State<TradeMarketStockGroView>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final math.Random _rand = math.Random();
  Timer? _tickTimer;
  DateTime _now = DateTime.now();

  // Filters
  String _selectedTradeCategory = 'ALL';
  String _tradeSearchQuery = '';
  String _selectedMoverTab = 'GAINERS';
  String _moverSearchQuery = '';

  // Live Index Cards State
  late List<Map<String, dynamic>> _liveIndices;

  // Live Alpha Calls State
  late List<Map<String, dynamic>> _alphaCalls;

  // Live Market Movers State
  late List<Map<String, dynamic>> _allMovers;

  // Virtual Wallet & Paper Composer State
  double _virtualCapital = 1000000.0;
  String _paperSymbol = 'NIFTY 24250 CE';
  int _paperQty = 50;
  final List<Map<String, dynamic>> _virtualPositions = [
    {
      'symbol': 'NIFTY 24200 CE',
      'type': 'OPT NFO',
      'qty': 100,
      'avg': 210.00,
      'ltp': 228.40,
      'isUp': true,
    },
    {
      'symbol': 'TATASTEEL',
      'type': 'EQ NSE',
      'qty': 500,
      'avg': 186.40,
      'ltp': 194.50,
      'isUp': true,
    },
    {
      'symbol': 'BANKNIFTY 51800 PE',
      'type': 'OPT NFO',
      'qty': 60,
      'avg': 378.10,
      'ltp': 395.20,
      'isUp': true,
    },
    {
      'symbol': 'RELIANCE',
      'type': 'EQ NSE',
      'qty': 100,
      'avg': 2920.00,
      'ltp': 2948.50,
      'isUp': true,
    },
    {
      'symbol': 'PERSISTENT',
      'type': 'EQ NSE',
      'qty': 40,
      'avg': 5410.00,
      'ltp': 5490.00,
      'isUp': true,
    },
  ];

  // AI Copilot Chat State
  final TextEditingController _aiQueryController = TextEditingController();
  final ScrollController _aiChatScrollController = ScrollController();
  bool _isAiThinking = false;
  late List<Map<String, dynamic>> _aiChatHistory;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 7,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 6),
    );
    _initMarketData();
    _initAiChat();
    LiveMarketDataService().addListener(_syncLiveQuotes);
    LiveMarketDataService().start();
    LiveMarketDataService().fetchNow(force: true);
    _syncLiveQuotes();
    _startLiveTickEngine();
  }

  @override
  void didUpdateWidget(covariant TradeMarketStockGroView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTabIndex != oldWidget.initialTabIndex) {
      final target = widget.initialTabIndex.clamp(0, 6);
      if (_tabController.index != target) {
        _tabController.animateTo(target);
      }
    }
  }

  void _initAiChat() {
    _aiChatHistory = [
      {
        'isUser': false,
        'time': DateFormat('HH:mm').format(DateTime.now()),
        'symbol': 'NIFTY 24200 CE',
        'action': 'BULL CALL SPREAD',
        'confidence': 0.94,
        'ltp': 228.40,
        'lot': 25,
        'pivot': '24,180',
        'r1': '24,280',
        'r2': '24,350',
        'support': '24,100',
        'text':
            'Hello Trader! I am **Panchayagnam AI Copilot**. Ask me about NIFTY / BANKNIFTY options, stocks (Reliance, Tata Steel, Trent), MCX commodities (Crude Oil, Gold, Silver, Nickel, Zinc), Parent-Child copy trading, or risk management.',
      },
    ];
  }

  void _initMarketData() {
    _liveIndices = [
      // Major Benchmark Indices
      {'name': 'NIFTY 50', 'price': 24218.65, 'prev': 24092.40, 'pcr': '1.18', 'spark': [0.72, 0.68, 0.61, 0.64, 0.52, 0.46, 0.49, 0.35, 0.28, 0.22], 'lot': 25},
      {'name': 'BANK NIFTY', 'price': 51842.30, 'prev': 51510.15, 'pcr': '1.12', 'spark': [0.76, 0.70, 0.72, 0.58, 0.50, 0.53, 0.41, 0.36, 0.29, 0.24], 'lot': 15},
      {'name': 'FINNIFTY', 'price': 23945.80, 'prev': 23812.00, 'pcr': '1.09', 'spark': [0.68, 0.65, 0.58, 0.55, 0.48, 0.44, 0.39, 0.35, 0.30, 0.25], 'lot': 25},
      {'name': 'SENSEX', 'price': 79845.10, 'prev': 79412.50, 'pcr': '1.15', 'spark': [0.74, 0.69, 0.63, 0.59, 0.54, 0.47, 0.42, 0.34, 0.31, 0.20], 'lot': 10},
      {'name': 'MIDCAP NIFTY', 'price': 12684.45, 'prev': 12540.90, 'pcr': '1.24', 'spark': [0.80, 0.71, 0.64, 0.60, 0.49, 0.43, 0.37, 0.30, 0.22, 0.16], 'lot': 50},
      {'name': 'BANKEX', 'price': 58920.40, 'prev': 58510.00, 'pcr': '1.08', 'spark': [0.70, 0.66, 0.60, 0.55, 0.49, 0.45, 0.38, 0.32, 0.28, 0.21], 'lot': 15},
      {'name': 'NIFTY IT', 'price': 42890.30, 'prev': 42450.00, 'pcr': '1.14', 'spark': [0.75, 0.68, 0.62, 0.58, 0.50, 0.44, 0.38, 0.31, 0.25, 0.18], 'lot': 25},
      {'name': 'NIFTY AUTO', 'price': 24150.80, 'prev': 23920.00, 'pcr': '1.10', 'spark': [0.71, 0.65, 0.59, 0.54, 0.48, 0.42, 0.36, 0.30, 0.24, 0.19], 'lot': 25},
      {'name': 'NIFTY PHARMA', 'price': 22680.50, 'prev': 22490.00, 'pcr': '1.06', 'spark': [0.65, 0.60, 0.56, 0.51, 0.47, 0.43, 0.39, 0.35, 0.30, 0.26], 'lot': 25},
      {'name': 'NIFTY METAL', 'price': 9450.20, 'prev': 9310.00, 'pcr': '1.21', 'spark': [0.78, 0.72, 0.65, 0.59, 0.51, 0.45, 0.39, 0.32, 0.25, 0.17], 'lot': 25},
      {'name': 'NIFTY ENERGY', 'price': 39120.60, 'prev': 38780.00, 'pcr': '1.11', 'spark': [0.69, 0.64, 0.58, 0.52, 0.46, 0.41, 0.35, 0.29, 0.23, 0.18], 'lot': 25},
      {'name': 'NIFTY FMCG', 'price': 58240.10, 'prev': 58010.00, 'pcr': '1.04', 'spark': [0.62, 0.58, 0.55, 0.51, 0.48, 0.45, 0.41, 0.37, 0.33, 0.29], 'lot': 25},
      {'name': 'INDIA VIX', 'price': 14.22, 'prev': 14.40, 'pcr': 'COOL', 'spark': [0.25, 0.30, 0.35, 0.33, 0.44, 0.48, 0.52, 0.58, 0.63, 0.68], 'lot': 1},

      // Top 45 NIFTY Bluechips with Streaming Quotes
      {'name': 'RELIANCE', 'price': 1351.00, 'prev': 1377.50, 'pcr': '1.08', 'spark': [0.70, 0.65, 0.60, 0.54, 0.48, 0.42, 0.35, 0.28, 0.22, 0.18], 'lot': 1},
      {'name': 'TCS', 'price': 4180.00, 'prev': 4153.00, 'pcr': '1.15', 'spark': [0.68, 0.62, 0.58, 0.53, 0.47, 0.41, 0.36, 0.30, 0.25, 0.20], 'lot': 1},
      {'name': 'HDFCBANK', 'price': 817.80, 'prev': 846.00, 'pcr': '0.94', 'spark': [0.75, 0.69, 0.63, 0.57, 0.50, 0.44, 0.37, 0.31, 0.24, 0.17], 'lot': 1},
      {'name': 'INFY', 'price': 1105.20, 'prev': 1099.80, 'pcr': '1.18', 'spark': [0.65, 0.60, 0.55, 0.50, 0.45, 0.40, 0.35, 0.30, 0.25, 0.21], 'lot': 1},
      {'name': 'ICICIBANK', 'price': 1264.00, 'prev': 1253.00, 'pcr': '1.12', 'spark': [0.72, 0.66, 0.61, 0.55, 0.49, 0.43, 0.36, 0.30, 0.24, 0.19], 'lot': 1},
      {'name': 'BHARTIARTL', 'price': 1610.20, 'prev': 1595.00, 'pcr': '1.20', 'spark': [0.74, 0.68, 0.62, 0.56, 0.50, 0.44, 0.38, 0.32, 0.26, 0.20], 'lot': 1},
      {'name': 'SBIN', 'price': 815.30, 'prev': 821.00, 'pcr': '1.05', 'spark': [0.68, 0.63, 0.58, 0.52, 0.46, 0.41, 0.35, 0.29, 0.23, 0.18], 'lot': 1},
      {'name': 'ITC', 'price': 472.50, 'prev': 469.80, 'pcr': '1.10', 'spark': [0.60, 0.56, 0.52, 0.48, 0.44, 0.40, 0.36, 0.32, 0.28, 0.24], 'lot': 1},
      {'name': 'LT', 'price': 3680.00, 'prev': 3632.00, 'pcr': '1.22', 'spark': [0.76, 0.70, 0.64, 0.58, 0.51, 0.45, 0.38, 0.31, 0.25, 0.18], 'lot': 1},
      {'name': 'KOTAKBANK', 'price': 1745.00, 'prev': 1762.00, 'pcr': '0.98', 'spark': [0.66, 0.61, 0.56, 0.51, 0.46, 0.40, 0.35, 0.29, 0.24, 0.19], 'lot': 1},
      {'name': 'HINDUNILVR', 'price': 2380.00, 'prev': 2395.00, 'pcr': '1.02', 'spark': [0.64, 0.60, 0.56, 0.52, 0.48, 0.43, 0.39, 0.34, 0.30, 0.25], 'lot': 1},
      {'name': 'AXISBANK', 'price': 1145.00, 'prev': 1138.00, 'pcr': '1.14', 'spark': [0.71, 0.65, 0.60, 0.54, 0.48, 0.42, 0.36, 0.30, 0.24, 0.19], 'lot': 1},
      {'name': 'TATAMOTORS', 'price': 965.40, 'prev': 952.00, 'pcr': '1.25', 'spark': [0.78, 0.71, 0.65, 0.58, 0.52, 0.45, 0.39, 0.32, 0.26, 0.19], 'lot': 1},
      {'name': 'MARUTI', 'price': 12450.00, 'prev': 12380.00, 'pcr': '1.11', 'spark': [0.69, 0.63, 0.58, 0.53, 0.47, 0.41, 0.36, 0.30, 0.25, 0.20], 'lot': 1},
      {'name': 'SUNPHARMA', 'price': 1820.00, 'prev': 1805.00, 'pcr': '1.16', 'spark': [0.73, 0.67, 0.61, 0.55, 0.49, 0.43, 0.37, 0.31, 0.25, 0.19], 'lot': 1},
      {'name': 'BAJFINANCE', 'price': 6890.00, 'prev': 6825.00, 'pcr': '1.19', 'spark': [0.75, 0.69, 0.62, 0.56, 0.50, 0.43, 0.37, 0.30, 0.24, 0.18], 'lot': 1},
      {'name': 'NTPC', 'price': 374.80, 'prev': 370.20, 'pcr': '1.24', 'spark': [0.77, 0.70, 0.63, 0.57, 0.51, 0.44, 0.38, 0.31, 0.25, 0.18], 'lot': 1},
      {'name': 'ONGC', 'price': 265.40, 'prev': 262.90, 'pcr': '1.13', 'spark': [0.70, 0.64, 0.59, 0.53, 0.47, 0.41, 0.35, 0.29, 0.24, 0.19], 'lot': 1},
      {'name': 'POWERGRID', 'price': 324.50, 'prev': 320.80, 'pcr': '1.20', 'spark': [0.74, 0.68, 0.61, 0.55, 0.49, 0.43, 0.36, 0.30, 0.24, 0.18], 'lot': 1},
      {'name': 'ADANIENT', 'price': 2677.90, 'prev': 2709.00, 'pcr': '0.96', 'spark': [0.65, 0.60, 0.55, 0.49, 0.44, 0.39, 0.34, 0.28, 0.23, 0.18], 'lot': 1},
      {'name': 'COALINDIA', 'price': 445.00, 'prev': 441.50, 'pcr': '1.15', 'spark': [0.71, 0.65, 0.59, 0.53, 0.47, 0.41, 0.35, 0.29, 0.24, 0.19], 'lot': 1},
      {'name': 'TATASTEEL', 'price': 148.50, 'prev': 146.20, 'pcr': '1.22', 'spark': [0.76, 0.69, 0.63, 0.57, 0.50, 0.44, 0.37, 0.31, 0.24, 0.18], 'lot': 1},
      {'name': 'JSWSTEEL', 'price': 985.00, 'prev': 972.00, 'pcr': '1.18', 'spark': [0.73, 0.67, 0.61, 0.55, 0.48, 0.42, 0.36, 0.30, 0.24, 0.19], 'lot': 1},
      {'name': 'TITAN', 'price': 3420.00, 'prev': 3402.00, 'pcr': '1.09', 'spark': [0.68, 0.62, 0.57, 0.51, 0.46, 0.40, 0.35, 0.29, 0.24, 0.19], 'lot': 1},
      {'name': 'M&M', 'price': 2940.00, 'prev': 2895.00, 'pcr': '1.26', 'spark': [0.79, 0.72, 0.66, 0.59, 0.53, 0.46, 0.39, 0.32, 0.26, 0.19], 'lot': 1},
      {'name': 'ULTRACEMCO', 'price': 11250.00, 'prev': 11180.00, 'pcr': '1.12', 'spark': [0.70, 0.64, 0.59, 0.53, 0.47, 0.41, 0.36, 0.30, 0.25, 0.20], 'lot': 1},
      {'name': 'ASIANPAINT', 'price': 2840.00, 'prev': 2865.00, 'pcr': '0.99', 'spark': [0.63, 0.59, 0.54, 0.49, 0.45, 0.40, 0.35, 0.30, 0.25, 0.21], 'lot': 1},
      {'name': 'BAJAJFINSV', 'price': 1720.00, 'prev': 1705.00, 'pcr': '1.14', 'spark': [0.72, 0.66, 0.60, 0.54, 0.48, 0.42, 0.36, 0.30, 0.24, 0.19], 'lot': 1},
      {'name': 'NESTLEIND', 'price': 2280.00, 'prev': 2292.00, 'pcr': '1.01', 'spark': [0.61, 0.57, 0.53, 0.49, 0.45, 0.41, 0.37, 0.33, 0.29, 0.25], 'lot': 1},
      {'name': 'TECHM', 'price': 1680.00, 'prev': 1665.00, 'pcr': '1.17', 'spark': [0.74, 0.68, 0.62, 0.56, 0.50, 0.43, 0.37, 0.31, 0.25, 0.19], 'lot': 1},
      {'name': 'HCLTECH', 'price': 1840.00, 'prev': 1825.00, 'pcr': '1.16', 'spark': [0.73, 0.67, 0.61, 0.55, 0.49, 0.43, 0.37, 0.31, 0.25, 0.19], 'lot': 1},
      {'name': 'WIPRO', 'price': 565.00, 'prev': 558.00, 'pcr': '1.12', 'spark': [0.69, 0.63, 0.58, 0.52, 0.47, 0.41, 0.36, 0.30, 0.25, 0.20], 'lot': 1},
      {'name': 'ADANIPORTS', 'price': 1185.00, 'prev': 1172.00, 'pcr': '1.19', 'spark': [0.75, 0.68, 0.62, 0.56, 0.49, 0.43, 0.37, 0.30, 0.24, 0.18], 'lot': 1},
      {'name': 'GRASIM', 'price': 2640.00, 'prev': 2615.00, 'pcr': '1.13', 'spark': [0.70, 0.64, 0.59, 0.53, 0.47, 0.41, 0.35, 0.30, 0.24, 0.19], 'lot': 1},
      {'name': 'CIPLA', 'price': 1520.00, 'prev': 1508.00, 'pcr': '1.15', 'spark': [0.72, 0.66, 0.60, 0.54, 0.48, 0.42, 0.36, 0.30, 0.25, 0.20], 'lot': 1},
      {'name': 'DRREDDY', 'price': 6750.00, 'prev': 6710.00, 'pcr': '1.10', 'spark': [0.68, 0.62, 0.57, 0.52, 0.46, 0.41, 0.36, 0.30, 0.25, 0.20], 'lot': 1},
      {'name': 'HEROMOTOCO', 'price': 4890.00, 'prev': 4840.00, 'pcr': '1.16', 'spark': [0.73, 0.67, 0.61, 0.55, 0.49, 0.43, 0.37, 0.31, 0.25, 0.19], 'lot': 1},
      {'name': 'EICHERMOT', 'price': 4720.00, 'prev': 4680.00, 'pcr': '1.14', 'spark': [0.71, 0.65, 0.59, 0.53, 0.47, 0.42, 0.36, 0.30, 0.25, 0.20], 'lot': 1},
      {'name': 'SBILIFE', 'price': 1610.00, 'prev': 1598.00, 'pcr': '1.08', 'spark': [0.66, 0.61, 0.56, 0.51, 0.46, 0.41, 0.36, 0.31, 0.26, 0.21], 'lot': 1},
      {'name': 'HDFCLIFE', 'price': 725.00, 'prev': 719.00, 'pcr': '1.11', 'spark': [0.69, 0.63, 0.58, 0.53, 0.47, 0.42, 0.37, 0.31, 0.26, 0.21], 'lot': 1},
      {'name': 'BRITANNIA', 'price': 4980.00, 'prev': 4950.00, 'pcr': '1.05', 'spark': [0.64, 0.59, 0.55, 0.50, 0.46, 0.41, 0.37, 0.32, 0.27, 0.22], 'lot': 1},
      {'name': 'DIVISLAB', 'price': 5820.00, 'prev': 5760.00, 'pcr': '1.18', 'spark': [0.75, 0.68, 0.62, 0.56, 0.49, 0.43, 0.37, 0.30, 0.24, 0.18], 'lot': 1},
      {'name': 'BPCL', 'price': 312.00, 'prev': 308.50, 'pcr': '1.14', 'spark': [0.71, 0.65, 0.59, 0.54, 0.48, 0.42, 0.36, 0.31, 0.25, 0.20], 'lot': 1},
      {'name': 'HINDALCO', 'price': 655.00, 'prev': 648.00, 'pcr': '1.20', 'spark': [0.76, 0.69, 0.63, 0.57, 0.50, 0.44, 0.38, 0.31, 0.25, 0.19], 'lot': 1},
      {'name': 'APOLLOHOSP', 'price': 7120.00, 'prev': 7040.00, 'pcr': '1.17', 'spark': [0.74, 0.67, 0.61, 0.55, 0.49, 0.43, 0.37, 0.31, 0.25, 0.19], 'lot': 1},
      {'name': 'TRENT', 'price': 7120.00, 'prev': 6980.00, 'pcr': '1.28', 'spark': [0.81, 0.74, 0.67, 0.60, 0.53, 0.46, 0.39, 0.32, 0.25, 0.18], 'lot': 1},
      {'name': 'BEL', 'price': 298.50, 'prev': 292.00, 'pcr': '1.24', 'spark': [0.78, 0.71, 0.64, 0.58, 0.51, 0.45, 0.38, 0.31, 0.25, 0.18], 'lot': 1},
      {'name': 'TATAPOWER', 'price': 418.00, 'prev': 412.00, 'pcr': '1.21', 'spark': [0.75, 0.69, 0.62, 0.56, 0.50, 0.43, 0.37, 0.30, 0.24, 0.18], 'lot': 1},
      {'name': 'BHEL', 'price': 238.00, 'prev': 232.00, 'pcr': '1.25', 'spark': [0.79, 0.72, 0.65, 0.59, 0.52, 0.45, 0.39, 0.32, 0.25, 0.18], 'lot': 1},
      {'name': 'HAL', 'price': 4380.00, 'prev': 4290.00, 'pcr': '1.27', 'spark': [0.80, 0.73, 0.66, 0.59, 0.53, 0.46, 0.39, 0.32, 0.25, 0.18], 'lot': 1},
      {'name': 'MAZDOCK', 'price': 4380.00, 'prev': 4260.00, 'pcr': '1.30', 'spark': [0.82, 0.75, 0.68, 0.61, 0.54, 0.47, 0.40, 0.33, 0.26, 0.18], 'lot': 1},
    ];

    _alphaCalls = [
      {
        'symbol': 'NIFTY 24DEC 24200 CE',
        'type': 'EXPIRY GAMMA BLAST',
        'category': 'OPTIONS',
        'entry': 214.65,
        'tgt1': 245.0,
        'tgt2': 280.0,
        'sl': 175.0,
        'ltp': 228.40,
        'rr': '1 : 2.4',
        'score': '94% QUANT SCORE',
        'analyst': 'Panchayagnam Institutional Desk (SEBI Regd. INH000012891)',
        'rationale': 'Heavy call unwinding at 24,200 strike + 3.5x metal sector momentum. 2.8M contracts covered.',
        'lot': 65,
      },
      {
        'symbol': 'TATASTEEL',
        'type': 'SWING BREAKOUT',
        'category': 'EQUITY',
        'entry': 190.20,
        'tgt1': 202.0,
        'tgt2': 215.0,
        'sl': 181.0,
        'ltp': 194.50,
        'rr': '1 : 2.7',
        'score': '91% QUANT SCORE',
        'analyst': 'Panchayagnam Research Desk (SEBI Regd. INH000008432)',
        'rationale': 'Multi-week consolidation breakout above 188 on 3.2x 20-DMA volume surge. Fresh buyer buildup.',
        'lot': 1,
      },
      {
        'symbol': 'BANKNIFTY 51800 PE',
        'type': 'MEAN REVERSION HEDGE',
        'category': 'OPTIONS',
        'entry': 378.10,
        'tgt1': 420.0,
        'tgt2': 475.0,
        'sl': 310.0,
        'ltp': 395.20,
        'rr': '1 : 2.5',
        'score': '88% QUANT SCORE',
        'analyst': 'Derivatives Alpha Desk (SEBI Regd. INH000015674)',
        'rationale': 'Rejection at 52,000 round number resistance + high put IV spike. Risk hedged.',
        'lot': 30,
      },
      {
        'symbol': 'PERSISTENT',
        'type': 'TECH MOMENTUM',
        'category': 'EQUITY',
        'entry': 5410.0,
        'tgt1': 5680.0,
        'tgt2': 5950.0,
        'sl': 5220.0,
        'ltp': 5490.0,
        'rr': '1 : 2.8',
        'score': '92% QUANT SCORE',
        'analyst': 'Panchayagnam Institutional Desk (SEBI Regd. INH000012891)',
        'rationale': 'Fresh all-time high continuation after strong Q2 guidance and heavy FII block accumulation.',
        'lot': 1,
      },
      {
        'symbol': 'NIFTY DEC FUT',
        'type': 'VWAP TREND CONTINUATION',
        'category': 'FUTURES',
        'entry': 24180.0,
        'tgt1': 24340.0,
        'tgt2': 24520.0,
        'sl': 24060.0,
        'ltp': 24255.0,
        'rr': '1 : 2.8',
        'score': '93% QUANT SCORE',
        'analyst': 'Panchayagnam Institutional Desk (SEBI Regd. INH000012891)',
        'rationale': 'Sustained institutional VWAP reclaim with positive FII index futures net long rollover (+68.4%).',
        'lot': 65,
      },
      {
        'symbol': 'HDFCBANK 1740 CE',
        'type': 'BULL CALL SPREAD',
        'category': 'OPTIONS',
        'entry': 26.50,
        'tgt1': 34.0,
        'tgt2': 42.0,
        'sl': 19.5,
        'ltp': 29.10,
        'rr': '1 : 2.2',
        'score': '89% QUANT SCORE',
        'analyst': 'Derivatives Alpha Desk (SEBI Regd. INH000015674)',
        'rationale': 'Heavy put writing at 1,720 support floor with positive MACD golden crossover.',
        'lot': 550,
      },
      {
        'symbol': 'DIXON',
        'type': 'SUPERTREND BREAKOUT',
        'category': 'EQUITY',
        'entry': 14850.0,
        'tgt1': 15600.0,
        'tgt2': 16400.0,
        'sl': 14300.0,
        'ltp': 15120.0,
        'rr': '1 : 2.8',
        'score': '90% QUANT SCORE',
        'analyst': 'Panchayagnam Research Desk (SEBI Regd. INH000008432)',
        'rationale': 'Bullish Supertrend flip on daily timeframe with sustained institutional delivery > 62%.',
        'lot': 1,
      },
    ];

    _allMovers = [
      {'symbol': 'ZOMATO', 'sector': 'New Age Tech', 'ltp': 268.20, 'prev': 255.80, 'vol': '4.8x 20-DMA', 'delivery': '58.9%', 'vwap': 262.40, 'low': 256.10, 'high': 271.40, 'tag': 'SHOCKER', '52w': true, 'spark': [0.85, 0.78, 0.72, 0.65, 0.54, 0.42, 0.35, 0.24, 0.18]},
      {'symbol': 'COFORGE', 'sector': 'IT Services', 'ltp': 7820.00, 'prev': 7508.40, 'vol': '4.2x 20-DMA', 'delivery': '62.0%', 'vwap': 7740.00, 'low': 7520.00, 'high': 7865.00, 'tag': 'SHOCKER', '52w': true, 'spark': [0.82, 0.74, 0.69, 0.55, 0.48, 0.41, 0.32, 0.21, 0.15]},
      {'symbol': 'TRENT', 'sector': 'Retail', 'ltp': 7120.00, 'prev': 6859.30, 'vol': '3.4x 20-DMA', 'delivery': '66.1%', 'vwap': 7040.00, 'low': 6890.00, 'high': 7165.00, 'tag': 'SHOCKER', '52w': true, 'spark': [0.78, 0.70, 0.62, 0.58, 0.46, 0.38, 0.29, 0.24, 0.16]},
      {'symbol': 'PERSISTENT', 'sector': 'IT & Software', 'ltp': 5490.00, 'prev': 5323.90, 'vol': '2.9x 20-DMA', 'delivery': '71.4%', 'vwap': 5430.00, 'low': 5340.00, 'high': 5518.00, 'tag': 'GAINER', '52w': true, 'spark': [0.76, 0.66, 0.59, 0.51, 0.44, 0.36, 0.28, 0.22, 0.14]},
      {'symbol': 'DIXON', 'sector': 'EMS / Electronics', 'ltp': 15120.00, 'prev': 14765.60, 'vol': '3.1x 20-DMA', 'delivery': '59.3%', 'vwap': 14980.00, 'low': 14805.00, 'high': 15190.00, 'tag': 'GAINER', '52w': true, 'spark': [0.80, 0.72, 0.64, 0.55, 0.47, 0.40, 0.30, 0.25, 0.18]},
      {'symbol': 'TATASTEEL', 'sector': 'Metals', 'ltp': 194.50, 'prev': 190.20, 'vol': '3.8x 20-DMA', 'delivery': '64.2%', 'vwap': 192.10, 'low': 189.80, 'high': 195.60, 'tag': 'SHOCKER', '52w': false, 'spark': [0.75, 0.68, 0.60, 0.53, 0.49, 0.40, 0.34, 0.27, 0.21]},
      {'symbol': 'RELIANCE', 'sector': 'Energy / Telecom', 'ltp': 1355.80, 'prev': 1342.10, 'vol': '1.8x 20-DMA', 'delivery': '68.5%', 'vwap': 1350.00, 'low': 1340.00, 'high': 1362.00, 'tag': 'GAINER', '52w': false, 'spark': [0.72, 0.66, 0.61, 0.54, 0.48, 0.44, 0.38, 0.30, 0.26]},
      {'symbol': 'HDFCBANK', 'sector': 'Private Banks', 'ltp': 1745.20, 'prev': 1730.50, 'vol': '2.1x 20-DMA', 'delivery': '72.1%', 'vwap': 1738.00, 'low': 1728.00, 'high': 1752.00, 'tag': 'GAINER', '52w': true, 'spark': [0.70, 0.64, 0.58, 0.52, 0.45, 0.40, 0.35, 0.28, 0.22]},
      {'symbol': 'INFY', 'sector': 'IT Services', 'ltp': 1860.50, 'prev': 1845.00, 'vol': '1.9x 20-DMA', 'delivery': '65.4%', 'vwap': 1852.00, 'low': 1840.00, 'high': 1868.00, 'tag': 'GAINER', '52w': true, 'spark': [0.73, 0.67, 0.60, 0.55, 0.48, 0.42, 0.36, 0.29, 0.24]},
      {'symbol': 'TCS', 'sector': 'IT Services', 'ltp': 4150.00, 'prev': 4125.00, 'vol': '1.6x 20-DMA', 'delivery': '69.0%', 'vwap': 4138.00, 'low': 4118.00, 'high': 4165.00, 'tag': 'GAINER', '52w': false, 'spark': [0.68, 0.62, 0.57, 0.50, 0.45, 0.39, 0.33, 0.27, 0.20]},
      {'symbol': 'SBIN', 'sector': 'PSU Banks', 'ltp': 825.40, 'prev': 816.00, 'vol': '2.5x 20-DMA', 'delivery': '55.2%', 'vwap': 821.00, 'low': 814.00, 'high': 829.00, 'tag': 'GAINER', '52w': true, 'spark': [0.75, 0.69, 0.63, 0.56, 0.50, 0.43, 0.37, 0.31, 0.25]},
      {'symbol': 'ICICIBANK', 'sector': 'Private Banks', 'ltp': 1260.00, 'prev': 1248.00, 'vol': '2.0x 20-DMA', 'delivery': '67.8%', 'vwap': 1254.00, 'low': 1245.00, 'high': 1265.00, 'tag': 'GAINER', '52w': true, 'spark': [0.71, 0.65, 0.59, 0.53, 0.47, 0.41, 0.34, 0.28, 0.21]},
      {'symbol': 'BHARTIARTL', 'sector': 'Telecom', 'ltp': 1610.00, 'prev': 1592.00, 'vol': '2.2x 20-DMA', 'delivery': '64.5%', 'vwap': 1602.00, 'low': 1588.00, 'high': 1618.00, 'tag': 'GAINER', '52w': true, 'spark': [0.77, 0.70, 0.64, 0.58, 0.51, 0.45, 0.38, 0.32, 0.26]},
      {'symbol': 'LT', 'sector': 'Infrastructure', 'ltp': 3680.00, 'prev': 3640.00, 'vol': '1.7x 20-DMA', 'delivery': '60.3%', 'vwap': 3662.00, 'low': 3635.00, 'high': 3695.00, 'tag': 'GAINER', '52w': false, 'spark': [0.69, 0.63, 0.58, 0.51, 0.46, 0.40, 0.33, 0.28, 0.22]},
      {'symbol': 'KOTAKBANK', 'sector': 'Private Banks', 'ltp': 1780.00, 'prev': 1795.00, 'vol': '1.4x 20-DMA', 'delivery': '51.2%', 'vwap': 1788.00, 'low': 1775.00, 'high': 1802.00, 'tag': 'LOSER', '52w': false, 'spark': [0.25, 0.30, 0.38, 0.45, 0.52, 0.60, 0.68, 0.74, 0.82]},
      {'symbol': 'AXISBANK', 'sector': 'Private Banks', 'ltp': 1180.00, 'prev': 1165.00, 'vol': '2.3x 20-DMA', 'delivery': '59.0%', 'vwap': 1172.00, 'low': 1162.00, 'high': 1188.00, 'tag': 'GAINER', '52w': false, 'spark': [0.74, 0.68, 0.62, 0.55, 0.49, 0.42, 0.36, 0.29, 0.23]},
      {'symbol': 'BAJFINANCE', 'sector': 'NBFC', 'ltp': 6920.00, 'prev': 6840.00, 'vol': '1.8x 20-DMA', 'delivery': '57.4%', 'vwap': 6885.00, 'low': 6825.00, 'high': 6945.00, 'tag': 'GAINER', '52w': false, 'spark': [0.70, 0.64, 0.58, 0.52, 0.46, 0.40, 0.34, 0.28, 0.21]},
      {'symbol': 'TATAMOTORS', 'sector': 'Automotive', 'ltp': 815.00, 'prev': 828.00, 'vol': '2.6x 20-DMA', 'delivery': '48.9%', 'vwap': 820.00, 'low': 812.00, 'high': 832.00, 'tag': 'LOSER', '52w': false, 'spark': [0.22, 0.28, 0.36, 0.44, 0.53, 0.61, 0.69, 0.76, 0.85]},
      {'symbol': 'MARUTI', 'sector': 'Automotive', 'ltp': 11250.00, 'prev': 11120.00, 'vol': '1.5x 20-DMA', 'delivery': '63.2%', 'vwap': 11190.00, 'low': 11090.00, 'high': 11280.00, 'tag': 'GAINER', '52w': true, 'spark': [0.72, 0.66, 0.60, 0.54, 0.48, 0.41, 0.35, 0.29, 0.23]},
      {'symbol': 'SUNPHARMA', 'sector': 'Pharma', 'ltp': 1840.00, 'prev': 1815.00, 'vol': '2.1x 20-DMA', 'delivery': '66.7%', 'vwap': 1828.00, 'low': 1810.00, 'high': 1848.00, 'tag': 'GAINER', '52w': true, 'spark': [0.76, 0.70, 0.64, 0.57, 0.51, 0.44, 0.38, 0.32, 0.25]},
      {'symbol': 'ADANIENT', 'sector': 'Diversified', 'ltp': 2480.00, 'prev': 2520.00, 'vol': '3.2x 20-DMA', 'delivery': '42.1%', 'vwap': 2495.00, 'low': 2465.00, 'high': 2535.00, 'tag': 'LOSER', '52w': false, 'spark': [0.20, 0.27, 0.35, 0.43, 0.52, 0.60, 0.68, 0.77, 0.86]},
      {'symbol': 'WIPRO', 'sector': 'IT Services', 'ltp': 565.00, 'prev': 558.00, 'vol': '2.0x 20-DMA', 'delivery': '61.8%', 'vwap': 562.00, 'low': 555.00, 'high': 569.00, 'tag': 'GAINER', '52w': false, 'spark': [0.71, 0.65, 0.59, 0.53, 0.47, 0.41, 0.35, 0.28, 0.22]},
      {'symbol': 'HCLTECH', 'sector': 'IT Services', 'ltp': 1880.00, 'prev': 1855.00, 'vol': '2.4x 20-DMA', 'delivery': '68.0%', 'vwap': 1868.00, 'low': 1850.00, 'high': 1890.00, 'tag': 'GAINER', '52w': true, 'spark': [0.78, 0.72, 0.66, 0.59, 0.53, 0.46, 0.40, 0.33, 0.27]},
      {'symbol': 'TITAN', 'sector': 'Consumer', 'ltp': 3240.00, 'prev': 3275.00, 'vol': '1.3x 20-DMA', 'delivery': '53.4%', 'vwap': 3255.00, 'low': 3230.00, 'high': 3290.00, 'tag': 'LOSER', '52w': false, 'spark': [0.24, 0.31, 0.39, 0.47, 0.55, 0.63, 0.71, 0.79, 0.87]},
      {'symbol': 'NTPC', 'sector': 'Power / Energy', 'ltp': 374.80, 'prev': 370.20, 'vol': '3.5x 20-DMA', 'delivery': '65.2%', 'vwap': 372.50, 'low': 371.00, 'high': 378.50, 'tag': 'SHOCKER', '52w': true, 'spark': [0.81, 0.74, 0.67, 0.60, 0.52, 0.45, 0.38, 0.30, 0.24]},
      {'symbol': 'ONGC', 'sector': 'Oil & Gas', 'ltp': 265.40, 'prev': 262.90, 'vol': '2.7x 20-DMA', 'delivery': '62.8%', 'vwap': 264.20, 'low': 263.10, 'high': 268.80, 'tag': 'GAINER', '52w': false, 'spark': [0.73, 0.67, 0.61, 0.55, 0.48, 0.42, 0.36, 0.29, 0.23]},
      {'symbol': 'POWERGRID', 'sector': 'Power Transmission', 'ltp': 324.50, 'prev': 320.80, 'vol': '2.3x 20-DMA', 'delivery': '70.1%', 'vwap': 322.80, 'low': 321.00, 'high': 329.00, 'tag': 'GAINER', '52w': true, 'spark': [0.75, 0.69, 0.63, 0.57, 0.50, 0.44, 0.37, 0.31, 0.25]},
      {'symbol': 'ADANIPORTS', 'sector': 'Ports & Logistics', 'ltp': 1285.00, 'prev': 1268.00, 'vol': '2.8x 20-DMA', 'delivery': '58.4%', 'vwap': 1276.00, 'low': 1265.00, 'high': 1295.00, 'tag': 'GAINER', '52w': false, 'spark': [0.74, 0.68, 0.62, 0.56, 0.49, 0.43, 0.37, 0.30, 0.24]},
      {'symbol': 'TATAPOWER', 'sector': 'Power / EV', 'ltp': 418.50, 'prev': 412.00, 'vol': '3.9x 20-DMA', 'delivery': '67.0%', 'vwap': 415.20, 'low': 408.00, 'high': 422.00, 'tag': 'SHOCKER', '52w': true, 'spark': [0.83, 0.76, 0.70, 0.63, 0.55, 0.48, 0.41, 0.33, 0.26]},
      {'symbol': 'COALINDIA', 'sector': 'Mining', 'ltp': 442.90, 'prev': 438.50, 'vol': '2.1x 20-DMA', 'delivery': '64.9%', 'vwap': 440.80, 'low': 434.00, 'high': 445.00, 'tag': 'GAINER', '52w': false, 'spark': [0.72, 0.66, 0.60, 0.54, 0.48, 0.41, 0.35, 0.28, 0.22]},
      {'symbol': 'BPCL', 'sector': 'Oil Refining', 'ltp': 308.20, 'prev': 304.50, 'vol': '2.4x 20-DMA', 'delivery': '63.0%', 'vwap': 306.40, 'low': 302.00, 'high': 311.50, 'tag': 'GAINER', '52w': false, 'spark': [0.74, 0.68, 0.62, 0.56, 0.49, 0.43, 0.37, 0.30, 0.24]},
      {'symbol': 'GAIL', 'sector': 'Natural Gas', 'ltp': 202.40, 'prev': 199.60, 'vol': '2.6x 20-DMA', 'delivery': '66.3%', 'vwap': 201.00, 'low': 198.50, 'high': 204.00, 'tag': 'GAINER', '52w': false, 'spark': [0.75, 0.69, 0.63, 0.57, 0.50, 0.44, 0.38, 0.31, 0.25]},
      {'symbol': 'PFC', 'sector': 'Power Finance', 'ltp': 495.00, 'prev': 488.00, 'vol': '3.0x 20-DMA', 'delivery': '61.5%', 'vwap': 491.50, 'low': 485.00, 'high': 499.00, 'tag': 'SHOCKER', '52w': true, 'spark': [0.79, 0.73, 0.67, 0.60, 0.53, 0.46, 0.39, 0.32, 0.26]},
      {'symbol': 'REC', 'sector': 'Power Finance', 'ltp': 528.00, 'prev': 520.50, 'vol': '3.2x 20-DMA', 'delivery': '63.8%', 'vwap': 524.20, 'low': 517.00, 'high': 532.00, 'tag': 'SHOCKER', '52w': true, 'spark': [0.80, 0.74, 0.68, 0.61, 0.54, 0.47, 0.40, 0.33, 0.27]},
      {'symbol': 'BHEL', 'sector': 'Capital Goods', 'ltp': 245.00, 'prev': 240.20, 'vol': '4.1x 20-DMA', 'delivery': '59.0%', 'vwap': 242.80, 'low': 238.50, 'high': 248.00, 'tag': 'SHOCKER', '52w': true, 'spark': [0.82, 0.75, 0.69, 0.62, 0.55, 0.48, 0.41, 0.34, 0.27]},
      {'symbol': 'BEL', 'sector': 'Defense EMS', 'ltp': 305.00, 'prev': 298.50, 'vol': '3.6x 20-DMA', 'delivery': '68.4%', 'vwap': 301.80, 'low': 296.00, 'high': 308.00, 'tag': 'SHOCKER', '52w': true, 'spark': [0.84, 0.77, 0.71, 0.64, 0.57, 0.50, 0.43, 0.35, 0.28]},
      {'symbol': 'HAL', 'sector': 'Aerospace & Defense', 'ltp': 4420.00, 'prev': 4345.00, 'vol': '3.4x 20-DMA', 'delivery': '65.7%', 'vwap': 4385.00, 'low': 4320.00, 'high': 4460.00, 'tag': 'SHOCKER', '52w': true, 'spark': [0.83, 0.76, 0.70, 0.63, 0.56, 0.49, 0.42, 0.35, 0.28]},
      {'symbol': 'MAZDOCK', 'sector': 'Shipbuilding Defense', 'ltp': 4280.00, 'prev': 4180.00, 'vol': '4.5x 20-DMA', 'delivery': '56.8%', 'vwap': 4230.00, 'low': 4150.00, 'high': 4325.00, 'tag': 'SHOCKER', '52w': true, 'spark': [0.86, 0.79, 0.73, 0.66, 0.58, 0.51, 0.44, 0.36, 0.29]},
      {'symbol': 'BANKBARODA', 'sector': 'PSU Banks', 'ltp': 255.00, 'prev': 251.20, 'vol': '2.2x 20-DMA', 'delivery': '58.2%', 'vwap': 253.10, 'low': 250.00, 'high': 257.50, 'tag': 'GAINER', '52w': false, 'spark': [0.73, 0.67, 0.61, 0.55, 0.48, 0.42, 0.36, 0.29, 0.23]},
      {'symbol': 'CANBK', 'sector': 'PSU Banks', 'ltp': 105.80, 'prev': 104.20, 'vol': '2.5x 20-DMA', 'delivery': '60.1%', 'vwap': 105.00, 'low': 103.80, 'high': 107.00, 'tag': 'GAINER', '52w': false, 'spark': [0.74, 0.68, 0.62, 0.56, 0.49, 0.43, 0.37, 0.30, 0.24]},
      {'symbol': 'IDFCFIRSTB', 'sector': 'Private Banks', 'ltp': 68.40, 'prev': 69.80, 'vol': '1.8x 20-DMA', 'delivery': '44.5%', 'vwap': 69.00, 'low': 68.00, 'high': 70.40, 'tag': 'LOSER', '52w': false, 'spark': [0.22, 0.29, 0.37, 0.45, 0.54, 0.62, 0.70, 0.78, 0.86]},
      {'symbol': 'BAJAJFINSV', 'sector': 'Financial Services', 'ltp': 1630.00, 'prev': 1612.00, 'vol': '1.9x 20-DMA', 'delivery': '62.4%', 'vwap': 1621.00, 'low': 1608.00, 'high': 1642.00, 'tag': 'GAINER', '52w': false, 'spark': [0.73, 0.67, 0.61, 0.55, 0.48, 0.42, 0.36, 0.29, 0.23]},
      {'symbol': 'SHRIRAMFIN', 'sector': 'NBFC', 'ltp': 3180.00, 'prev': 3130.00, 'vol': '2.2x 20-DMA', 'delivery': '65.0%', 'vwap': 3155.00, 'low': 3120.00, 'high': 3205.00, 'tag': 'GAINER', '52w': true, 'spark': [0.76, 0.70, 0.64, 0.58, 0.51, 0.45, 0.38, 0.32, 0.25]},
      {'symbol': 'SBILIFE', 'sector': 'Life Insurance', 'ltp': 1520.00, 'prev': 1505.00, 'vol': '1.7x 20-DMA', 'delivery': '71.2%', 'vwap': 1512.00, 'low': 1500.00, 'high': 1532.00, 'tag': 'GAINER', '52w': false, 'spark': [0.71, 0.65, 0.59, 0.53, 0.47, 0.41, 0.35, 0.28, 0.22]},
      {'symbol': 'HDFCLIFE', 'sector': 'Life Insurance', 'ltp': 685.00, 'prev': 678.00, 'vol': '1.8x 20-DMA', 'delivery': '69.5%', 'vwap': 681.50, 'low': 675.00, 'high': 691.00, 'tag': 'GAINER', '52w': false, 'spark': [0.72, 0.66, 0.60, 0.54, 0.48, 0.42, 0.36, 0.29, 0.23]},
      {'symbol': 'CHOLAFIN', 'sector': 'NBFC Auto Finance', 'ltp': 1360.00, 'prev': 1335.00, 'vol': '2.6x 20-DMA', 'delivery': '64.1%', 'vwap': 1348.00, 'low': 1330.00, 'high': 1372.00, 'tag': 'GAINER', '52w': true, 'spark': [0.77, 0.71, 0.65, 0.59, 0.52, 0.46, 0.39, 0.33, 0.26]},
      {'symbol': 'TECHM', 'sector': 'IT Services', 'ltp': 1710.00, 'prev': 1690.00, 'vol': '2.0x 20-DMA', 'delivery': '63.8%', 'vwap': 1700.00, 'low': 1685.00, 'high': 1722.00, 'tag': 'GAINER', '52w': true, 'spark': [0.74, 0.68, 0.62, 0.56, 0.49, 0.43, 0.37, 0.30, 0.24]},
      {'symbol': 'LTIM', 'sector': 'IT Services', 'ltp': 6050.00, 'prev': 5980.00, 'vol': '1.9x 20-DMA', 'delivery': '66.2%', 'vwap': 6015.00, 'low': 5960.00, 'high': 6090.00, 'tag': 'GAINER', '52w': false, 'spark': [0.73, 0.67, 0.61, 0.55, 0.48, 0.42, 0.36, 0.29, 0.23]},
      {'symbol': 'M&M', 'sector': 'Automotive / Tractors', 'ltp': 2980.00, 'prev': 2940.00, 'vol': '2.5x 20-DMA', 'delivery': '67.4%', 'vwap': 2960.00, 'low': 2935.00, 'high': 2998.00, 'tag': 'GAINER', '52w': true, 'spark': [0.78, 0.72, 0.66, 0.59, 0.53, 0.46, 0.40, 0.33, 0.27]},
      {'symbol': 'BAJAJ-AUTO', 'sector': 'Two-Wheelers', 'ltp': 9850.00, 'prev': 9720.00, 'vol': '1.8x 20-DMA', 'delivery': '64.8%', 'vwap': 9785.00, 'low': 9700.00, 'high': 9910.00, 'tag': 'GAINER', '52w': true, 'spark': [0.76, 0.70, 0.64, 0.58, 0.51, 0.45, 0.38, 0.32, 0.25]},
      {'symbol': 'HEROMOTOCO', 'sector': 'Two-Wheelers', 'ltp': 4850.00, 'prev': 4790.00, 'vol': '1.7x 20-DMA', 'delivery': '62.0%', 'vwap': 4820.00, 'low': 4780.00, 'high': 4880.00, 'tag': 'GAINER', '52w': false, 'spark': [0.72, 0.66, 0.60, 0.54, 0.48, 0.41, 0.35, 0.28, 0.22]},
      {'symbol': 'TVSMOTOR', 'sector': 'Two-Wheelers EV', 'ltp': 2480.00, 'prev': 2435.00, 'vol': '2.6x 20-DMA', 'delivery': '65.9%', 'vwap': 2458.00, 'low': 2425.00, 'high': 2498.00, 'tag': 'GAINER', '52w': true, 'spark': [0.77, 0.71, 0.65, 0.58, 0.52, 0.45, 0.39, 0.32, 0.26]},
      {'symbol': 'JINDALSTEL', 'sector': 'Metals & Mining', 'ltp': 965.00, 'prev': 948.00, 'vol': '2.8x 20-DMA', 'delivery': '63.5%', 'vwap': 956.50, 'low': 945.00, 'high': 974.00, 'tag': 'GAINER', '52w': false, 'spark': [0.75, 0.69, 0.63, 0.57, 0.50, 0.44, 0.37, 0.31, 0.25]},
      {'symbol': 'HINDALCO', 'sector': 'Metals Aluminium', 'ltp': 655.00, 'prev': 644.00, 'vol': '2.7x 20-DMA', 'delivery': '61.8%', 'vwap': 649.50, 'low': 642.00, 'high': 661.00, 'tag': 'GAINER', '52w': false, 'spark': [0.74, 0.68, 0.62, 0.56, 0.49, 0.43, 0.37, 0.30, 0.24]},
      {'symbol': 'JSWSTEEL', 'sector': 'Metals Steel', 'ltp': 980.00, 'prev': 968.00, 'vol': '2.3x 20-DMA', 'delivery': '64.0%', 'vwap': 974.00, 'low': 965.00, 'high': 988.00, 'tag': 'GAINER', '52w': false, 'spark': [0.73, 0.67, 0.61, 0.55, 0.48, 0.42, 0.36, 0.29, 0.23]},
      {'symbol': 'VEDL', 'sector': 'Metals & Mining', 'ltp': 468.00, 'prev': 460.50, 'vol': '3.1x 20-DMA', 'delivery': '58.7%', 'vwap': 464.20, 'low': 458.00, 'high': 472.00, 'tag': 'GAINER', '52w': false, 'spark': [0.76, 0.70, 0.64, 0.57, 0.51, 0.44, 0.38, 0.31, 0.25]},
      {'symbol': 'ULTRACEMCO', 'sector': 'Cement', 'ltp': 11450.00, 'prev': 11320.00, 'vol': '1.6x 20-DMA', 'delivery': '68.9%', 'vwap': 11385.00, 'low': 11290.00, 'high': 11520.00, 'tag': 'GAINER', '52w': true, 'spark': [0.75, 0.69, 0.63, 0.57, 0.50, 0.44, 0.37, 0.31, 0.25]},
      {'symbol': 'GRASIM', 'sector': 'Cement & Chemicals', 'ltp': 2680.00, 'prev': 2650.00, 'vol': '1.9x 20-DMA', 'delivery': '62.7%', 'vwap': 2665.00, 'low': 2640.00, 'high': 2695.00, 'tag': 'GAINER', '52w': true, 'spark': [0.74, 0.68, 0.62, 0.56, 0.49, 0.43, 0.37, 0.30, 0.24]},
      {'symbol': 'CIPLA', 'sector': 'Pharma', 'ltp': 1520.00, 'prev': 1505.00, 'vol': '1.8x 20-DMA', 'delivery': '65.3%', 'vwap': 1512.50, 'low': 1500.00, 'high': 1530.00, 'tag': 'GAINER', '52w': false, 'spark': [0.72, 0.66, 0.60, 0.54, 0.48, 0.41, 0.35, 0.28, 0.22]},
      {'symbol': 'DRREDDY', 'sector': 'Pharma', 'ltp': 1240.00, 'prev': 1228.00, 'vol': '1.7x 20-DMA', 'delivery': '67.0%', 'vwap': 1234.00, 'low': 1224.00, 'high': 1248.00, 'tag': 'GAINER', '52w': false, 'spark': [0.73, 0.67, 0.61, 0.55, 0.48, 0.42, 0.36, 0.29, 0.23]},
      {'symbol': 'MCX', 'sector': 'Exchange Platform', 'ltp': 6350.00, 'prev': 6180.00, 'vol': '4.3x 20-DMA', 'delivery': '71.5%', 'vwap': 6265.00, 'low': 6150.00, 'high': 6420.00, 'tag': 'SHOCKER', '52w': true, 'spark': [0.87, 0.80, 0.74, 0.67, 0.60, 0.52, 0.45, 0.37, 0.30]},
      {'symbol': 'CGPOWER', 'sector': 'Capital Goods EV', 'ltp': 745.00, 'prev': 728.00, 'vol': '3.8x 20-DMA', 'delivery': '64.9%', 'vwap': 736.50, 'low': 725.00, 'high': 752.00, 'tag': 'SHOCKER', '52w': true, 'spark': [0.82, 0.75, 0.69, 0.62, 0.55, 0.48, 0.41, 0.34, 0.27]},
    ];
  }

  void _syncLiveQuotes() {
    if (!mounted) return;
    final svc = LiveMarketDataService();
    bool updated = false;

    const indexKeyMap = {
      'NIFTY 50': 'NIFTY',
      'BANK NIFTY': 'BANKNIFTY',
      'FINNIFTY': 'FINNIFTY',
      'SENSEX': 'SENSEX',
      'MIDCAP NIFTY': 'MIDCPNIFTY',
      'INDIA VIX': 'INDIAVIX',
      'BANKEX': 'BANKEX',
      'NIFTY IT': 'NIFTYIT',
      'NIFTY AUTO': 'NIFTYAUTO',
      'NIFTY PHARMA': 'NIFTYPHARMA',
      'NIFTY METAL': 'NIFTYMETAL',
      'NIFTY ENERGY': 'NIFTYENERGY',
      'NIFTY FMCG': 'NIFTYFMCG',
    };

    for (final idx in _liveIndices) {
      final nameStr = idx['name']?.toString() ?? '';
      final key = indexKeyMap[nameStr] ?? nameStr.replaceAll(' ', '').toUpperCase();
      final q = svc.getQuote(key);
      if (q != null && q.ltp > 0) {
        idx['price'] = q.ltp;
        idx['prev'] = q.prevClose > 0 ? q.prevClose : q.ltp;
        updated = true;
      }
    }

    for (final m in _allMovers) {
      final sym = (m['symbol'] ?? '').toString().toUpperCase();
      final q = svc.getQuote(sym);
      if (q != null && q.ltp > 0) {
        m['ltp'] = q.ltp;
        m['prev'] = q.prevClose > 0 ? q.prevClose : q.ltp;
        if (q.high > 0) m['high'] = q.high;
        if (q.low > 0) m['low'] = q.low;
        m['tag'] = q.changePct >= 0 ? 'GAINER' : 'LOSER';
        updated = true;
      }
    }

    for (final call in _alphaCalls) {
      final sym = (call['symbol'] ?? '').toString().toUpperCase();
      final q = svc.getQuote(sym);
      if (q != null && q.ltp > 0) {
        final oldLtp = (call['ltp'] as num?)?.toDouble() ?? q.ltp;
        call['ltp'] = q.ltp;
        if (oldLtp > 0 && (q.ltp - oldLtp).abs() / oldLtp > 0.15) {
          call['entry'] = double.parse((q.ltp * 0.99).toStringAsFixed(2));
          call['tgt1'] = double.parse((q.ltp * 1.04).toStringAsFixed(2));
          call['tgt2'] = double.parse((q.ltp * 1.08).toStringAsFixed(2));
          call['sl'] = double.parse((q.ltp * 0.96).toStringAsFixed(2));
        }
        updated = true;
      } else if (sym.startsWith('NIFTY ') && sym.contains('CE')) {
        final nq = svc.getQuote('NIFTY');
        if (nq != null && nq.ltp > 0) {
          final atm = ((nq.ltp / 50.0).round() * 50);
          call['symbol'] = 'NIFTY $atm CE';
          call['lot'] = 65;
          updated = true;
        }
      } else if (sym.startsWith('BANKNIFTY ') && sym.contains('PE')) {
        final bq = svc.getQuote('BANKNIFTY');
        if (bq != null && bq.ltp > 0) {
          final atm = ((bq.ltp / 100.0).round() * 100);
          call['symbol'] = 'BANKNIFTY $atm PE';
          call['lot'] = 30;
          updated = true;
        }
      } else if (sym.contains('NIFTY') && sym.contains('FUT')) {
        final nq = svc.getQuote('NIFTY');
        if (nq != null && nq.ltp > 0) {
          call['ltp'] = nq.ltp;
          call['entry'] = double.parse((nq.ltp - 25).toStringAsFixed(2));
          call['tgt1'] = double.parse((nq.ltp + 120).toStringAsFixed(2));
          call['tgt2'] = double.parse((nq.ltp + 250).toStringAsFixed(2));
          call['sl'] = double.parse((nq.ltp - 120).toStringAsFixed(2));
          call['lot'] = 65;
          updated = true;
        }
      }
    }

    for (final pos in _virtualPositions) {
      final sym = (pos['symbol'] ?? '').toString().toUpperCase();
      final q = svc.getQuote(sym);
      if (q != null && q.ltp > 0) {
        pos['ltp'] = q.ltp;
        final avg = (pos['avg'] as num).toDouble();
        pos['isUp'] = q.ltp >= avg;
        updated = true;
      }
    }

    if (updated && mounted) {
      setState(() {
        _now = DateTime.now();
      });
    }
  }

  void _startLiveTickEngine() {
    _tickTimer?.cancel();
    _tickTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted) return;
      _syncLiveQuotes();
      LiveMarketDataService().fetchNow();
      setState(() {
        _now = DateTime.now();
      });
    });
  }

  @override
  void dispose() {
    LiveMarketDataService().removeListener(_syncLiveQuotes);
    _tickTimer?.cancel();
    _tabController.dispose();
    _aiQueryController.dispose();
    _aiChatScrollController.dispose();
    super.dispose();
  }

  int _activeBrokerCount(CopyTradingEngine engine) {
    final active = engine.childAccounts.where((a) => a.isActive).length;
    return active > 0 ? active : engine.totalAccountsCount;
  }

  String _formatIndian(double val) {
    final absStr = val.abs().toStringAsFixed(2).split('.');
    final intPart = absStr[0];
    final decPart = absStr[1];
    String formatted;
    if (intPart.length <= 3) {
      formatted = '$intPart.$decPart';
    } else {
      final last3 = intPart.substring(intPart.length - 3);
      final rest = intPart.substring(0, intPart.length - 3);
      formatted = '${rest.replaceAll(RegExp(r'\B(?=(\d{2})+(?!\d))'), ',')},$last3.$decPart';
    }
    return val < 0 ? '-$formatted' : formatted;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: ThemeModeService.isDarkModeNotifier,
      builder: (context, isDark, _) {
        final bg = isDark ? const Color(0xFF090D16) : const Color(0xFFF8FAFC);
        final cardBg = isDark ? const Color(0xFF111827) : Colors.white;
        final borderCol = isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
        final textMain = isDark ? Colors.white : const Color(0xFF0F172A);
        final textSub = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

        return Scaffold(
          backgroundColor: bg,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Institutional Top Header (Dynamic 35-Broker Count)
              _buildInstitutionalHeader(isDark, borderCol),

              // 2. Real-Time Telemetry Bar (Breadth, FII/DII, PCR, VIX, Clock)
              _buildMarketTelemetryStrip(isDark, borderCol),

              // 3. Navigation Tab Bar
              Container(
                color: isDark ? const Color(0xFF0F172A) : Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                child: TabBar(
                  controller: _tabController,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  labelColor: const Color(0xFF10B981),
                  unselectedLabelColor: textSub,
                  indicatorColor: const Color(0xFF10B981),
                  indicatorWeight: 3,
                  labelStyle: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13),
                  tabs: const [
                    Tab(icon: Icon(Icons.dashboard_customize_rounded, size: 17), text: 'Market Overview & Radar'),
                    Tab(icon: Icon(Icons.local_fire_department_rounded, size: 17), text: 'Alpha Trade Ideas (SEBI)'),
                    Tab(icon: Icon(Icons.query_stats_rounded, size: 17), text: 'Market Movers & Shockers'),
                    Tab(icon: Icon(Icons.manage_search_rounded, size: 17), text: 'Quant Scanners (Breakouts)'),
                    Tab(icon: Icon(Icons.smart_toy_rounded, size: 17), text: 'Panchayagnam AI Copilot'),
                    Tab(icon: Icon(Icons.emoji_events_rounded, size: 17), text: 'Alpha Leagues & Star Traders'),
                    Tab(icon: Icon(Icons.account_balance_wallet_rounded, size: 17), text: 'Virtual Practice (₹10L)'),
                  ],
                ),
              ),
              Divider(height: 1, color: borderCol),

              // 4. Expanded Tab Body (smooth single-scroll inside every tab!)
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildMarketOverviewTab(isDark, cardBg, borderCol, textMain, textSub),
                    _buildTradeIdeasTab(isDark, cardBg, borderCol, textMain, textSub),
                    _buildMarketMoversTab(isDark, cardBg, borderCol, textMain, textSub),
                    _buildQuantScannersTab(isDark, cardBg, borderCol, textMain, textSub),
                    _buildAICopilotTab(isDark, cardBg, borderCol, textMain, textSub),
                    _buildLeaguesAndTradersTab(isDark, cardBg, borderCol, textMain, textSub),
                    _buildVirtualPracticeTab(isDark, cardBg, borderCol, textMain, textSub),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ── 1. Institutional Top Header ──
  Widget _buildInstitutionalHeader(bool isDark, Color borderCol) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0B132B) : const Color(0xFF1E293B),
        border: Border(bottom: BorderSide(color: borderCol)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 10,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF10B981), Color(0xFF059669)]),
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(color: const Color(0xFF10B981).withOpacity(0.32), blurRadius: 10, offset: const Offset(0, 3)),
                  ],
                ),
                child: const Icon(Icons.show_chart_rounded, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 14),
              AnimatedBuilder(
                animation: CopyTradingEngine(),
                builder: (context, _) {
                  final brokerCount = CopyTradingEngine().totalAccountsCount;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text(
                            'PANCHAYAGNAM TRADE MARKET',
                            style: TextStyle(color: Colors.white, fontSize: 17.5, fontWeight: FontWeight.w900, letterSpacing: 0.4),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981).withOpacity(0.2),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: const Color(0xFF10B981).withOpacity(0.5)),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.bolt_rounded, color: Color(0xFF10B981), size: 13),
                                SizedBox(width: 4),
                                Text(
                                  'INSTITUTIONAL ALPHA FLOOR',
                                  style: TextStyle(color: Color(0xFF10B981), fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 0.5),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Real-Time Quant Radar • SEBI Verified Alpha Calls • $brokerCount-Broker Instant Copy Execution',
                        style: TextStyle(color: Colors.white.withOpacity(0.75), fontSize: 11.5, fontWeight: FontWeight.w500),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),

          // Right Live Badges
          AnimatedBuilder(
            animation: CopyTradingEngine(),
            builder: (context, _) {
              final count = CopyTradingEngine().totalAccountsCount;
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.white.withOpacity(0.15)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.wifi_tethering_rounded, color: Color(0xFF10B981), size: 14),
                        const SizedBox(width: 6),
                        Text(
                          'NSE/BSE Tick: 11ms · ${DateFormat('HH:mm:ss').format(_now)}',
                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold, fontFamily: 'monospace'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF38BDF8).withOpacity(0.15),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF38BDF8).withOpacity(0.35)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.sync_rounded, color: Color(0xFF38BDF8), size: 14),
                        const SizedBox(width: 6),
                        Text(
                          '$count Brokers Synchronized',
                          style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 11, fontWeight: FontWeight.w900),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  // ── 2. Live Market Telemetry Bar ──
  Widget _buildMarketTelemetryStrip(bool isDark, Color borderCol) {
    final vixItem = _liveIndices.firstWhere(
      (it) => it['name'] == 'INDIA VIX',
      orElse: () => {'price': 14.22, 'prev': 14.40},
    );
    final vix = (vixItem['price'] as num).toDouble();
    final vixPrev = (vixItem['prev'] as num).toDouble();
    final vixPct = ((vix - vixPrev) / vixPrev) * 100;
    final niftyItem = _liveIndices.firstWhere(
      (it) => it['name'] == 'NIFTY 50',
      orElse: () => {'price': 24218.65, 'prev': 24092.40},
    );
    final niftySpot = (niftyItem['price'] as num).toDouble();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
        border: Border(bottom: BorderSide(color: borderCol)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _buildTelemetryBadge(
              icon: Icons.pie_chart_rounded,
              label: 'Market Breadth',
              val: '1,438 Adv / 782 Dec (A/D 1.84)',
              color: const Color(0xFF10B981),
              isDark: isDark,
            ),
            _buildTelemetryDivider(isDark),
            _buildTelemetryBadge(
              icon: Icons.account_balance_rounded,
              label: 'FII Net Cash',
              val: '+₹1,842.30 Cr',
              color: const Color(0xFF10B981),
              isDark: isDark,
            ),
            _buildTelemetryDivider(isDark),
            _buildTelemetryBadge(
              icon: Icons.domain_rounded,
              label: 'DII Net Cash',
              val: '+₹2,105.00 Cr',
              color: const Color(0xFF10B981),
              isDark: isDark,
            ),
            _buildTelemetryDivider(isDark),
            _buildTelemetryBadge(
              icon: Icons.speed_rounded,
              label: 'NIFTY PCR',
              val: '1.18 (Bullish Control)',
              color: const Color(0xFF38BDF8),
              isDark: isDark,
            ),
            _buildTelemetryDivider(isDark),
            _buildTelemetryBadge(
              icon: Icons.track_changes_rounded,
              label: 'Max Pain Strike',
              val: '24,150',
              color: const Color(0xFFF59E0B),
              isDark: isDark,
            ),
            _buildTelemetryDivider(isDark),
            _buildTelemetryBadge(
              icon: Icons.graphic_eq_rounded,
              label: 'India VIX',
              val: '${vix.toStringAsFixed(2)} (${vixPct >= 0 ? '+' : ''}${vixPct.toStringAsFixed(2)}%)',
              color: const Color(0xFF10B981),
              isDark: isDark,
            ),
            _buildTelemetryDivider(isDark),
            _buildTelemetryBadge(
              icon: Icons.public_rounded,
              label: 'Gift Nifty',
              val: '${_formatIndian(niftySpot + 91.5)} (+91 pts)',
              color: const Color(0xFF10B981),
              isDark: isDark,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTelemetryBadge({
    required IconData icon,
    required String label,
    required String val,
    required Color color,
    required bool isDark,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 6),
        Text(
          '$label: ',
          style: TextStyle(color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B), fontSize: 11, fontWeight: FontWeight.w600),
        ),
        Text(val, style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w900)),
      ],
    );
  }

  Widget _buildTelemetryDivider(bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Text('|', style: TextStyle(color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1), fontSize: 12)),
    );
  }

  // ── Tab 0: Market Overview & Radar ──
  Widget _buildMarketOverviewTab(bool isDark, Color cardBg, Color borderCol, Color textMain, Color textSub) {
    final heroCall = _alphaCalls.first;
    final heroLtp = (heroCall['ltp'] as num).toDouble();
    final heroEntry = (heroCall['entry'] as num).toDouble();
    final heroPct = ((heroLtp - heroEntry) / heroEntry) * 100;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        // 0. Live Benchmark Index Sparkline Cards
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Live NSE/BSE Indices & Sparklines', style: TextStyle(color: textMain, fontSize: 16, fontWeight: FontWeight.w900)),
            const Text('Click any Index for All Types (Options, Futures, ETFs) & Buy', style: TextStyle(color: Color(0xFF38BDF8), fontSize: 11, fontWeight: FontWeight.bold)),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 104,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _liveIndices.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, idx) {
              final item = _liveIndices[idx];
              final name = item['name'] as String;
              final price = (item['price'] as num).toDouble();
              final prev = (item['prev'] as num).toDouble();
              final diff = price - prev;
              final pct = (diff / prev) * 100;
              final isUp = name == 'INDIA VIX' ? diff <= 0 : diff >= 0;
              final accent = isUp ? const Color(0xFF10B981) : const Color(0xFFEF4444);
              final pts = (item['spark'] as List).cast<double>();

              return InkWell(
                onTap: () => _showIndexAllTypesModal(context, item),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: 215,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: borderCol),
                    boxShadow: [
                      BoxShadow(color: Colors.black.withOpacity(isDark ? 0.25 : 0.04), blurRadius: 8, offset: const Offset(0, 2)),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(name, style: TextStyle(color: textSub, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 0.4)),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                            decoration: BoxDecoration(color: accent.withOpacity(0.14), borderRadius: BorderRadius.circular(4)),
                            child: Text(
                              '${diff >= 0 ? '+' : ''}${pct.toStringAsFixed(2)}%',
                              style: TextStyle(color: accent, fontSize: 10, fontWeight: FontWeight.w900),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _formatIndian(price),
                                  style: TextStyle(color: textMain, fontSize: 16, fontWeight: FontWeight.w900),
                                ),
                                Text(
                                  '${diff >= 0 ? '+' : ''}${diff.toStringAsFixed(1)} · PCR ${item['pcr']}',
                                  style: TextStyle(color: accent, fontSize: 10, fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(
                            width: 64,
                            height: 30,
                            child: CustomPaint(painter: _MiniSparklinePainter(points: pts, color: accent)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),

        const SizedBox(height: 22),

        // 1. Institutional Trading Floor Pillars
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Institutional Trading Floor Pillars', style: TextStyle(color: textMain, fontSize: 16.5, fontWeight: FontWeight.w900, letterSpacing: -0.2)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: const Color(0xFF10B981).withOpacity(0.12), borderRadius: BorderRadius.circular(6)),
              child: const Text('PRO TERMINAL', style: TextStyle(color: Color(0xFF10B981), fontSize: 10, fontWeight: FontWeight.w900)),
            ),
          ],
        ),
        const SizedBox(height: 12),

        LayoutBuilder(
          builder: (context, constraints) {
            final double cardWidth = (constraints.maxWidth > 900)
                ? (constraints.maxWidth - 32) / 3
                : (constraints.maxWidth > 580)
                    ? (constraints.maxWidth - 16) / 2
                    : constraints.maxWidth;

            return Wrap(
              spacing: 16,
              runSpacing: 14,
              children: [
                _buildOverviewPillarCard(
                  width: cardWidth,
                  title: 'Alpha Trade Ideas',
                  subtitle: 'SEBI setups with live SL-to-Target ladders',
                  badge: '${_alphaCalls.length} LIVE',
                  badgeColor: const Color(0xFFEA580C),
                  icon: Icons.local_fire_department_rounded,
                  accentColor: const Color(0xFFEA580C),
                  isDark: isDark,
                  cardBg: cardBg,
                  borderCol: borderCol,
                  textMain: textMain,
                  textSub: textSub,
                  onTap: () => _tabController.animateTo(1),
                ),
                _buildOverviewPillarCard(
                  width: cardWidth,
                  title: 'Movers & Shockers',
                  subtitle: 'Volume surges (>300%), gainers & 52W highs',
                  badge: '4.8x VOL',
                  badgeColor: const Color(0xFF10B981),
                  icon: Icons.query_stats_rounded,
                  accentColor: const Color(0xFF10B981),
                  isDark: isDark,
                  cardBg: cardBg,
                  borderCol: borderCol,
                  textMain: textMain,
                  textSub: textSub,
                  onTap: () => _tabController.animateTo(2),
                ),
                _buildOverviewPillarCard(
                  width: cardWidth,
                  title: 'Quant Scanners',
                  subtitle: 'Supertrend, Gamma squeeze & block delivery',
                  badge: 'LIVE SCAN',
                  badgeColor: const Color(0xFF38BDF8),
                  icon: Icons.manage_search_rounded,
                  accentColor: const Color(0xFF38BDF8),
                  isDark: isDark,
                  cardBg: cardBg,
                  borderCol: borderCol,
                  textMain: textMain,
                  textSub: textSub,
                  onTap: () => _tabController.animateTo(3),
                ),
                _buildOverviewPillarCard(
                  width: cardWidth,
                  title: 'AI Quant Copilot',
                  subtitle: 'Instant OI, pivot & multi-leg hedge briefs',
                  badge: 'GEMINI AI',
                  badgeColor: const Color(0xFF6366F1),
                  icon: Icons.smart_toy_rounded,
                  accentColor: const Color(0xFF6366F1),
                  isDark: isDark,
                  cardBg: cardBg,
                  borderCol: borderCol,
                  textMain: textMain,
                  textSub: textSub,
                  onTap: () => _tabController.animateTo(4),
                ),
                _buildOverviewPillarCard(
                  width: cardWidth,
                  title: 'Leagues & Star Traders',
                  subtitle: '₹7.5L prize pool & verified 1-click auto copy',
                  badge: '₹7.5L POOL',
                  badgeColor: const Color(0xFFF59E0B),
                  icon: Icons.emoji_events_rounded,
                  accentColor: const Color(0xFFF59E0B),
                  isDark: isDark,
                  cardBg: cardBg,
                  borderCol: borderCol,
                  textMain: textMain,
                  textSub: textSub,
                  onTap: () => _tabController.animateTo(5),
                ),
                _buildOverviewPillarCard(
                  width: cardWidth,
                  title: 'Virtual Practice Arena',
                  subtitle: '₹10L paper trading desk with live MTM quotes',
                  badge: 'LIVE MTM',
                  badgeColor: const Color(0xFF10B981),
                  icon: Icons.account_balance_wallet_rounded,
                  accentColor: const Color(0xFF10B981),
                  isDark: isDark,
                  cardBg: cardBg,
                  borderCol: borderCol,
                  textMain: textMain,
                  textSub: textSub,
                  onTap: () => _tabController.animateTo(6),
                ),
              ],
            );
          },
        ),

        const SizedBox(height: 22),

        // 2. Interactive Sector Treemap & Institutional Strike OI Wall
        LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth > 920;
            final sectorWidget = _buildInteractiveSectorTreemap(isDark, cardBg, borderCol, textMain, textSub);
            final smartMoneyWidget = _buildSmartMoneyAndOiWallCard(isDark, cardBg, borderCol, textMain, textSub);

            if (isWide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 5, child: sectorWidget),
                  const SizedBox(width: 16),
                  Expanded(flex: 5, child: smartMoneyWidget),
                ],
              );
            }
            return Column(
              children: [
                sectorWidget,
                const SizedBox(height: 16),
                smartMoneyWidget,
              ],
            );
          },
        ),

        const SizedBox(height: 22),

        // 3. Featured Top Alpha Pick Hero Card (Dynamic 35-Broker Execution)
        AnimatedBuilder(
          animation: CopyTradingEngine(),
          builder: (context, _) {
            final activeCount = _activeBrokerCount(CopyTradingEngine());
            return Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: isDark
                      ? [const Color(0xFF1E293B), const Color(0xFF0F172A)]
                      : [const Color(0xFFEEF2FF), const Color(0xFFE0E7FF)],
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF6366F1).withOpacity(0.35)),
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 16,
                runSpacing: 12,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: const Color(0xFF6366F1).withOpacity(0.16), shape: BoxShape.circle),
                        child: const Icon(Icons.flash_on_rounded, color: Color(0xFF6366F1), size: 28),
                      ),
                      const SizedBox(width: 14),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text('TOP ALPHA PICK: ${heroCall['symbol']}', style: TextStyle(color: textMain, fontSize: 15.5, fontWeight: FontWeight.w900)),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(color: const Color(0xFF10B981), borderRadius: BorderRadius.circular(4)),
                                child: Text(
                                  '${heroPct >= 0 ? '+' : ''}${heroPct.toStringAsFixed(2)}% IN PROFIT',
                                  style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w900),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            'Live LTP: ₹${heroLtp.toStringAsFixed(2)}  •  Entry: ₹${heroEntry.toStringAsFixed(2)}  •  Target 1: ₹${heroCall['tgt1']}  •  SL: ₹${heroCall['sl']}  •  94% Conviction',
                            style: TextStyle(color: textSub, fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ElevatedButton.icon(
                        onPressed: () {
                          OrderPlacementTicketDialog.show(
                            context,
                            symbol: heroCall['symbol'] as String,
                            side: 'BUY',
                            ltp: heroLtp,
                            lotSize: heroCall['lot'] as int,
                            category: 'OPTIONS',
                          );
                        },
                        icon: const Icon(Icons.receipt_long_rounded, size: 16, color: Colors.white),
                        label: const Text('⚡ ORDER PAD', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: Colors.white, letterSpacing: 0.5)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFD97706),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                            side: const BorderSide(color: Color(0xFFFDE68A), width: 1.2),
                          ),
                          elevation: 3,
                          shadowColor: const Color(0xFFD97706).withOpacity(0.5),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton.icon(
                        onPressed: () {
                          OrderPlacementTicketDialog.show(
                            context,
                            symbol: heroCall['symbol'] as String,
                            side: 'BUY',
                            ltp: heroLtp,
                            lotSize: heroCall['lot'] as int,
                            category: 'EQUITY',
                          );
                        },
                        icon: const Icon(Icons.flash_on_rounded, size: 16, color: Colors.white),
                        label: Text(
                          '1-Click Execute ($activeCount Brokers)',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12.5),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF059669),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildInteractiveSectorTreemap(bool isDark, Color cardBg, Color borderCol, Color textMain, Color textSub) {
    final sectors = [
      {'name': 'Nifty Metal', 'chg': '+2.45%', 'pct': 0.85, 'isUp': true, 'leader': 'TATASTEEL', 'ltp': 194.50, 'ad': '14 Adv / 1 Dec'},
      {'name': 'Nifty IT', 'chg': '+1.85%', 'pct': 0.72, 'isUp': true, 'leader': 'PERSISTENT', 'ltp': 5490.00, 'ad': '9 Adv / 1 Dec'},
      {'name': 'Nifty Auto', 'chg': '+1.40%', 'pct': 0.58, 'isUp': true, 'leader': 'M&M', 'ltp': 3085.00, 'ad': '11 Adv / 4 Dec'},
      {'name': 'Nifty Realty', 'chg': '+0.95%', 'pct': 0.44, 'isUp': true, 'leader': 'DLF', 'ltp': 842.00, 'ad': '8 Adv / 2 Dec'},
      {'name': 'Nifty Bank', 'chg': '+0.62%', 'pct': 0.34, 'isUp': true, 'leader': 'HDFCBANK', 'ltp': 1742.00, 'ad': '8 Adv / 4 Dec'},
      {'name': 'Nifty FMCG', 'chg': '-0.35%', 'pct': 0.25, 'isUp': false, 'leader': 'ITC', 'ltp': 478.20, 'ad': '5 Adv / 10 Dec'},
    ];

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: borderCol)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Sector Performance Heatmap', style: TextStyle(color: textMain, fontSize: 15, fontWeight: FontWeight.w900)),
              const Text('Click Sector Leader to Trade', style: TextStyle(color: Color(0xFF10B981), fontSize: 10.5, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: sectors.map((sec) {
              final isUp = sec['isUp'] as bool;
              final col = isUp ? const Color(0xFF10B981) : const Color(0xFFEF4444);
              final leader = sec['leader'] as String;
              final ltp = (sec['ltp'] as num).toDouble();

              return InkWell(
                onTap: () {
                  OrderPlacementTicketDialog.show(context, symbol: leader, side: 'BUY', ltp: ltp, lotSize: 1, category: 'EQUITY');
                },
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: 175,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: col.withOpacity(isDark ? 0.12 : 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: col.withOpacity(0.35)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(sec['name'] as String, style: TextStyle(color: textMain, fontSize: 12.5, fontWeight: FontWeight.w900)),
                          Text(sec['chg'] as String, style: TextStyle(color: col, fontSize: 12, fontWeight: FontWeight.w900)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: (sec['pct'] as num).toDouble(),
                          backgroundColor: Colors.grey.withOpacity(0.18),
                          valueColor: AlwaysStoppedAnimation<Color>(col),
                          minHeight: 5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text('Top: $leader (₹${ltp.toStringAsFixed(0)})', style: TextStyle(color: textSub, fontSize: 10, fontWeight: FontWeight.w700)),
                      Text(sec['ad'] as String, style: TextStyle(color: col, fontSize: 9.5, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildSmartMoneyAndOiWallCard(bool isDark, Color cardBg, Color borderCol, Color textMain, Color textSub) {
    final oiStrikes = [
      {'strike': '24000', 'ce': 0.25, 'pe': 0.72},
      {'strike': '24100', 'ce': 0.34, 'pe': 0.88},
      {'strike': '24150', 'ce': 0.45, 'pe': 0.65},
      {'strike': '24200', 'ce': 0.56, 'pe': 0.78},
      {'strike': '24300', 'ce': 0.92, 'pe': 0.35},
      {'strike': '24400', 'ce': 0.84, 'pe': 0.18},
    ];

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: borderCol)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Smart Money & Strike OI Wall', style: TextStyle(color: textMain, fontSize: 15, fontWeight: FontWeight.w900)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: const Color(0xFF38BDF8).withOpacity(0.15), borderRadius: BorderRadius.circular(4)),
                child: const Text('FII/DII + NIFTY OI', style: TextStyle(color: Color(0xFF38BDF8), fontSize: 9.5, fontWeight: FontWeight.w900)),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // FII / DII Visual Split
          Row(
            children: [
              _miniFlowPill('FII Index Fut', '68.4% Long', const Color(0xFF10B981), isDark),
              const SizedBox(width: 8),
              _miniFlowPill('DII Flow (MTD)', '+₹38,450 Cr', const Color(0xFF10B981), isDark),
              const SizedBox(width: 8),
              _miniFlowPill('Prop Calls', '+42.5K Net', const Color(0xFF38BDF8), isDark),
            ],
          ),
          const SizedBox(height: 14),

          // Visual Strike OI Wall
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('PUT WRITERS (SUPPORT)', style: TextStyle(color: Color(0xFF10B981), fontSize: 9.5, fontWeight: FontWeight.w900)),
              Text('STRIKE', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 9.5, fontWeight: FontWeight.w900)),
              Text('CALL WRITERS (RESIST)', style: TextStyle(color: Color(0xFFEF4444), fontSize: 9.5, fontWeight: FontWeight.w900)),
            ],
          ),
          const SizedBox(height: 8),
          ...oiStrikes.map((row) {
            final strike = row['strike'] as String;
            final pe = row['pe'] as double;
            final ce = row['ce'] as double;
            final isAtm = strike == '24200';
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FractionallySizedBox(
                        widthFactor: pe,
                        child: Container(
                          height: 10,
                          decoration: const BoxDecoration(
                            color: Color(0xFF10B981),
                            borderRadius: BorderRadius.horizontal(left: Radius.circular(3)),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Container(
                    width: 58,
                    alignment: Alignment.center,
                    child: Text(
                      strike,
                      style: TextStyle(
                        color: isAtm ? const Color(0xFFF59E0B) : textMain,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: ce,
                        child: Container(
                          height: 10,
                          decoration: const BoxDecoration(
                            color: Color(0xFFEF4444),
                            borderRadius: BorderRadius.horizontal(right: Radius.circular(3)),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withOpacity(0.08),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFF10B981).withOpacity(0.25)),
            ),
            child: const Row(
              children: [
                Icon(Icons.verified_rounded, color: Color(0xFF10B981), size: 15),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Strong Put Floor at 24,100 vs Call Wall at 24,300 · Breakout above 24,300 opens 24,500.',
                    style: TextStyle(color: Color(0xFF10B981), fontSize: 10.5, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _miniFlowPill(String label, String val, Color col, bool isDark) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: col.withOpacity(0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 9.5, fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis),
            const SizedBox(height: 2),
            Text(val, style: TextStyle(color: col, fontSize: 11, fontWeight: FontWeight.w900), overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }

  Widget _buildOverviewPillarCard({
    required double width,
    required String title,
    required String subtitle,
    required String badge,
    required Color badgeColor,
    required IconData icon,
    required Color accentColor,
    required bool isDark,
    required Color cardBg,
    required Color borderCol,
    required Color textMain,
    required Color textSub,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: width,
        height: 110,
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderCol),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(isDark ? 0.25 : 0.03), blurRadius: 8, offset: const Offset(0, 2)),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          style: TextStyle(color: textMain, fontSize: 14.5, fontWeight: FontWeight.w900),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: badgeColor.withOpacity(0.14), borderRadius: BorderRadius.circular(4)),
                        child: Text(badge, style: TextStyle(color: badgeColor, fontSize: 9.5, fontWeight: FontWeight.w900)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(subtitle, style: TextStyle(color: textSub, fontSize: 11.5, height: 1.25), maxLines: 2, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: accentColor.withOpacity(0.12), shape: BoxShape.circle),
              child: Icon(icon, color: accentColor, size: 21),
            ),
          ],
        ),
      ),
    );
  }

  // ── Tab 1: Live Institutional Trade Ideas (SEBI & Quant Calls) ──
  Widget _buildTradeIdeasTab(bool isDark, Color cardBg, Color borderCol, Color textMain, Color textSub) {
    final filtered = _alphaCalls.where((c) {
      final catOk = _selectedTradeCategory == 'ALL' || c['category'] == _selectedTradeCategory;
      final q = _tradeSearchQuery.trim().toLowerCase();
      final qOk = q.isEmpty || (c['symbol'] as String).toLowerCase().contains(q) || (c['type'] as String).toLowerCase().contains(q);
      return catOk && qOk;
    }).toList();

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        // Performance Summary Banner
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderCol),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 10,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _buildFilterChip('ALL', 'All Calls (${_alphaCalls.length})', isDark),
                  _buildFilterChip('OPTIONS', 'F&O Options', isDark),
                  _buildFilterChip('EQUITY', 'Equities (Cash)', isDark),
                  _buildFilterChip('FUTURES', 'Index Futures', isDark),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 210,
                    height: 34,
                    child: TextField(
                      style: TextStyle(color: textMain, fontSize: 12),
                      decoration: InputDecoration(
                        hintText: 'Filter call e.g. NIFTY...',
                        hintStyle: TextStyle(color: textSub, fontSize: 11.5),
                        prefixIcon: const Icon(Icons.search_rounded, size: 16, color: Color(0xFF38BDF8)),
                        contentPadding: EdgeInsets.zero,
                        filled: true,
                        fillColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: borderCol)),
                      ),
                      onChanged: (v) => setState(() => _tradeSearchQuery = v),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: const Color(0xFF10B981).withOpacity(0.12), borderRadius: BorderRadius.circular(6)),
                    child: const Text('87.4% 30D HIT RATIO', style: TextStyle(color: Color(0xFF10B981), fontSize: 10.5, fontWeight: FontWeight.w900)),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        if (filtered.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: Center(child: Text('No trade ideas matching filter.', style: TextStyle(color: textSub))),
          )
        else
          ...filtered.map((call) => _buildInstitutionalTradeCard(call, isDark, cardBg, borderCol, textMain, textSub)),
      ],
    );
  }

  Widget _buildFilterChip(String key, String label, bool isDark) {
    final isSelected = _selectedTradeCategory == key;
    return ChoiceChip(
      label: Text(label, style: TextStyle(color: isSelected ? Colors.white : (isDark ? Colors.white70 : Colors.black87), fontSize: 12, fontWeight: FontWeight.bold)),
      selected: isSelected,
      selectedColor: const Color(0xFF10B981),
      backgroundColor: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
      onSelected: (_) => setState(() => _selectedTradeCategory = key),
    );
  }

  Widget _buildInstitutionalTradeCard(
    Map<String, dynamic> call,
    bool isDark,
    Color cardBg,
    Color borderCol,
    Color textMain,
    Color textSub,
  ) {
    final sym = call['symbol'] as String;
    final entry = (call['entry'] as num).toDouble();
    final tgt1 = (call['tgt1'] as num).toDouble();
    final tgt2 = (call['tgt2'] as num).toDouble();
    final sl = (call['sl'] as num).toDouble();
    final ltp = (call['ltp'] as num).toDouble();
    final pnlPct = ((ltp - entry) / entry) * 100;
    final isUp = pnlPct >= 0;
    final rr = call['rr'] as String;
    final score = call['score'] as String;
    final analyst = call['analyst'] as String;
    final rationale = call['rationale'] as String;
    final cat = call['category'] as String;
    final lot = (call['lot'] as num).toInt();

    final progress = ((ltp - sl) / math.max(1.0, tgt2 - sl)).clamp(0.05, 0.98);

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderCol),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(isDark ? 0.3 : 0.04), blurRadius: 10, offset: const Offset(0, 3))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(sym, style: TextStyle(color: textMain, fontSize: 16, fontWeight: FontWeight.w900)),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(color: const Color(0xFF38BDF8).withOpacity(0.15), borderRadius: BorderRadius.circular(4)),
                child: Text(call['type'] as String, style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 10, fontWeight: FontWeight.w900)),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(color: const Color(0xFF10B981).withOpacity(0.15), borderRadius: BorderRadius.circular(4)),
                child: Text(score, style: const TextStyle(color: Color(0xFF10B981), fontSize: 10, fontWeight: FontWeight.w900)),
              ),
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('Live LTP: ₹${_formatIndian(ltp)}', style: TextStyle(color: textMain, fontSize: 14, fontWeight: FontWeight.w900)),
                  Text(
                    '${isUp ? '+' : ''}${pnlPct.toStringAsFixed(2)}% from Entry',
                    style: TextStyle(color: isUp ? const Color(0xFF10B981) : const Color(0xFFEF4444), fontSize: 11, fontWeight: FontWeight.w900),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Price Ladder Progress Bar (SL -> Entry -> Live LTP -> T1 -> T2)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: borderCol.withOpacity(0.6)),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _buildCardMetric('Stop Loss', '₹${sl.toStringAsFixed(2)}', const Color(0xFFEF4444), textSub),
                    _buildCardMetric('Entry', '₹${entry.toStringAsFixed(2)}', textMain, textSub),
                    _buildCardMetric('Target 1', '₹${tgt1.toStringAsFixed(2)}', const Color(0xFF10B981), textSub),
                    _buildCardMetric('Target 2', '₹${tgt2.toStringAsFixed(2)}', const Color(0xFF10B981), textSub),
                    _buildCardMetric('Risk:Reward', rr, const Color(0xFF38BDF8), textSub),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 7,
                    backgroundColor: const Color(0xFFEF4444).withOpacity(0.22),
                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF10B981)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          Row(
            children: [
              const Icon(Icons.psychology_rounded, size: 16, color: Color(0xFF10B981)),
              const SizedBox(width: 6),
              Expanded(child: Text(rationale, style: TextStyle(color: textSub, fontSize: 12, height: 1.3))),
            ],
          ),
          const SizedBox(height: 4),
          Text('Verified by $analyst', style: const TextStyle(color: Color(0xFF64748B), fontSize: 10.5, fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),

          AnimatedBuilder(
            animation: CopyTradingEngine(),
            builder: (context, _) {
              final activeCount = _activeBrokerCount(CopyTradingEngine());
              return Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  ElevatedButton.icon(
                    onPressed: () {
                      OrderPlacementTicketDialog.show(context, symbol: sym, side: 'BUY', ltp: ltp, lotSize: lot, category: cat);
                    },
                    icon: const Icon(Icons.receipt_long_rounded, size: 16, color: Colors.white),
                    label: const Text('⚡ ORDER PAD', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: Colors.white, letterSpacing: 0.5)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFD97706),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: const BorderSide(color: Color(0xFFFDE68A), width: 1.2),
                      ),
                      elevation: 3,
                      shadowColor: const Color(0xFFD97706).withOpacity(0.5),
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: () {
                      OrderPlacementTicketDialog.show(
                        context,
                        symbol: sym,
                        side: 'BUY',
                        ltp: ltp,
                        lotSize: lot,
                        category: 'EQUITY',
                      );
                    },
                    icon: const Icon(Icons.flash_on_rounded, size: 16, color: Colors.white),
                    label: Text('1-Click Execute ($activeCount Brokers)', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCardMetric(String label, String val, Color valCol, Color textSub) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: textSub, fontSize: 10.5, fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        Text(val, style: TextStyle(color: valCol, fontSize: 12.5, fontWeight: FontWeight.w900)),
      ],
    );
  }

  // ── Tab 2: Market Movers & Volume Shockers ──
  Widget _buildMarketMoversTab(bool isDark, Color cardBg, Color borderCol, Color textMain, Color textSub) {
    final displayedList = _allMovers.where((m) {
      final symOk = _moverSearchQuery.trim().isEmpty || (m['symbol'] as String).toLowerCase().contains(_moverSearchQuery.trim().toLowerCase());
      if (!symOk) return false;
      switch (_selectedMoverTab) {
        case 'SHOCKERS':
          return m['tag'] == 'SHOCKER';
        case 'LOSERS':
          return m['tag'] == 'LOSER';
        case '52W':
          return m['52w'] == true;
        default:
          return m['tag'] != 'LOSER';
      }
    }).toList();

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 10,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _moverChip('GAINERS', 'Top Gainers (NSE)', isDark),
                _moverChip('SHOCKERS', 'Volume Shockers (>300%)', isDark),
                _moverChip('52W', '52-Week High Breakouts', isDark),
                _moverChip('LOSERS', 'Top Losers', isDark),
              ],
            ),
            SizedBox(
              width: 210,
              height: 34,
              child: TextField(
                style: TextStyle(color: textMain, fontSize: 12),
                decoration: InputDecoration(
                  hintText: 'Search mover symbol...',
                  hintStyle: TextStyle(color: textSub, fontSize: 11.5),
                  prefixIcon: const Icon(Icons.search_rounded, size: 16, color: Color(0xFF38BDF8)),
                  contentPadding: EdgeInsets.zero,
                  filled: true,
                  fillColor: isDark ? const Color(0xFF0F172A) : Colors.white,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: borderCol)),
                ),
                onChanged: (v) => setState(() => _moverSearchQuery = v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Table Header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0), borderRadius: BorderRadius.circular(8)),
          child: const Row(
            children: [
              Expanded(flex: 3, child: Text('SYMBOL & SECTOR', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900))),
              Expanded(flex: 2, child: Text('TREND & LTP', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900))),
              Expanded(flex: 2, child: Text('VOLUME SURGE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900))),
              Expanded(flex: 2, child: Text('DAY RANGE (L–H)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900))),
              Expanded(flex: 2, child: Text('VWAP & DEL%', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900))),
              Expanded(flex: 2, child: Text('INSTANT EXECUTE', textAlign: TextAlign.right, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900))),
            ],
          ),
        ),
        const SizedBox(height: 8),

        ...displayedList.map((m) {
          final sym = m['symbol'] as String;
          final sec = m['sector'] as String;
          final ltp = (m['ltp'] as num).toDouble();
          final prev = (m['prev'] as num).toDouble();
          final pct = ((ltp - prev) / prev) * 100;
          final isUp = pct >= 0;
          final col = isUp ? const Color(0xFF10B981) : const Color(0xFFEF4444);
          final vol = m['vol'] as String;
          final del = m['delivery'] as String;
          final vwap = (m['vwap'] as num).toDouble();
          final low = (m['low'] as num).toDouble();
          final high = (m['high'] as num).toDouble();
          final rangePos = ((ltp - low) / math.max(0.5, high - low)).clamp(0.05, 0.95);
          final spark = (m['spark'] as List).cast<double>();

          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(10), border: Border.all(color: borderCol)),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(sym, style: TextStyle(color: textMain, fontSize: 13.5, fontWeight: FontWeight.w900)),
                          if (m['52w'] == true) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(color: const Color(0xFFF59E0B).withOpacity(0.16), borderRadius: BorderRadius.circular(3)),
                              child: const Text('52W HIGH', style: TextStyle(color: Color(0xFFF59E0B), fontSize: 8.5, fontWeight: FontWeight.w900)),
                            ),
                          ],
                        ],
                      ),
                      Text(sec, style: TextStyle(color: textSub, fontSize: 10.5)),
                    ],
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Row(
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('₹${_formatIndian(ltp)}', style: TextStyle(color: textMain, fontSize: 12.5, fontWeight: FontWeight.w900)),
                          Text('${isUp ? '+' : ''}${pct.toStringAsFixed(2)}%', style: TextStyle(color: col, fontSize: 10.5, fontWeight: FontWeight.w900)),
                        ],
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 42,
                        height: 22,
                        child: CustomPaint(painter: _MiniSparklinePainter(points: spark, color: col)),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(color: col.withOpacity(0.12), borderRadius: BorderRadius.circular(4)),
                      child: Text(vol, style: TextStyle(color: col, fontSize: 10.5, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: rangePos,
                            minHeight: 5,
                            backgroundColor: Colors.grey.withOpacity(0.2),
                            valueColor: AlwaysStoppedAnimation<Color>(col),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text('L:${low.toStringAsFixed(0)} · H:${high.toStringAsFixed(0)}', style: TextStyle(color: textSub, fontSize: 9.5)),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('VWAP ₹${vwap.toStringAsFixed(1)}', style: TextStyle(color: textMain, fontSize: 11, fontWeight: FontWeight.bold)),
                      Text('Del: $del', style: TextStyle(color: textSub, fontSize: 10.5)),
                    ],
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      ElevatedButton(
                        onPressed: () {
                          OrderPlacementTicketDialog.show(context, symbol: sym, side: 'BUY', ltp: ltp, lotSize: 1, category: 'EQUITY');
                        },
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), minimumSize: Size.zero),
                        child: const Text('BUY', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900)),
                      ),
                      const SizedBox(width: 5),
                      ElevatedButton(
                        onPressed: () {
                          OrderPlacementTicketDialog.show(context, symbol: sym, side: 'SELL', ltp: ltp, lotSize: 1, category: 'EQUITY');
                        },
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6), minimumSize: Size.zero),
                        child: const Text('SELL', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900)),
                      ),
                      const SizedBox(width: 5),
                      Tooltip(
                        message: 'Copy across all ${CopyTradingEngine().totalAccountsCount} connected brokers',
                        child: InkWell(
                          onTap: () {
                            OrderPlacementTicketDialog.show(
                              context,
                              symbol: sym,
                              side: 'BUY',
                              ltp: ltp,
                              lotSize: 10,
                              category: 'EQUITY',
                            );
                          },
                          borderRadius: BorderRadius.circular(5),
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: const Color(0xFF38BDF8).withOpacity(0.15),
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(color: const Color(0xFF38BDF8).withOpacity(0.5)),
                            ),
                            child: const Icon(Icons.bolt_rounded, size: 15, color: Color(0xFF38BDF8)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _moverChip(String key, String label, bool isDark) {
    final isSelected = _selectedMoverTab == key;
    return ChoiceChip(
      label: Text(label, style: TextStyle(color: isSelected ? Colors.white : (isDark ? Colors.white70 : Colors.black87), fontSize: 11.5, fontWeight: FontWeight.bold)),
      selected: isSelected,
      selectedColor: const Color(0xFF10B981),
      backgroundColor: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
      onSelected: (_) => setState(() => _selectedMoverTab = key),
    );
  }

  // ── Tab 3: Quantitative Scanners ──
  Widget _buildQuantScannersTab(bool isDark, Color cardBg, Color borderCol, Color textMain, Color textSub) {
    final scanners = [
      {
        'title': 'Supertrend & EMA 9/21 Golden Crossover',
        'desc': 'Bullish Supertrend flip with 9 EMA cutting 21 EMA from below on daily candles with ATR confirmation.',
        'tag': 'TREND FOLLOWING',
        'strength': '94% BULLISH',
        'tagCol': const Color(0xFF10B981),
        'results': [
          {'sym': 'TATASTEEL', 'ltp': 194.50, 'chg': '+2.26%', 'rvol': '2.8x', 'tgt': 208.0, 'sl': 188.0},
          {'sym': 'PERSISTENT', 'ltp': 5490.00, 'chg': '+3.12%', 'rvol': '3.1x', 'tgt': 5780.0, 'sl': 5320.0},
          {'sym': 'BHARTIARTL', 'ltp': 1584.00, 'chg': '+1.45%', 'rvol': '2.2x', 'tgt': 1660.0, 'sl': 1540.0},
          {'sym': 'DIXON', 'ltp': 14820.00, 'chg': '+4.20%', 'rvol': '3.9x', 'tgt': 15600.0, 'sl': 14300.0},
          {'sym': 'BEL', 'ltp': 304.50, 'chg': '+2.85%', 'rvol': '2.5x', 'tgt': 328.0, 'sl': 292.0},
          {'sym': 'POLYCAB', 'ltp': 6740.00, 'chg': '+2.10%', 'rvol': '2.1x', 'tgt': 7100.0, 'sl': 6520.0},
        ],
      },
      {
        'title': 'Gamma Blast & Heavy Call Unwinding',
        'desc': 'Options where call writers are covering in panic, triggering aggressive upside gamma bursts and delta expansion.',
        'tag': 'F&O SQUEEZE',
        'strength': '92% MOMENTUM',
        'tagCol': const Color(0xFFEA580C),
        'results': [
          {'sym': 'NIFTY 24200 CE', 'ltp': 228.40, 'chg': '+18.4%', 'rvol': '4.8x', 'tgt': 310.0, 'sl': 185.0},
          {'sym': 'BANKNIFTY 51800 CE', 'ltp': 465.00, 'chg': '+24.6%', 'rvol': '5.2x', 'tgt': 620.0, 'sl': 380.0},
          {'sym': 'COFORGE', 'ltp': 7820.00, 'chg': '+4.15%', 'rvol': '3.6x', 'tgt': 8250.0, 'sl': 7580.0},
          {'sym': 'TRENT', 'ltp': 7120.00, 'chg': '+3.80%', 'rvol': '4.1x', 'tgt': 7600.0, 'sl': 6850.0},
          {'sym': 'MCX', 'ltp': 6350.00, 'chg': '+5.40%', 'rvol': '4.4x', 'tgt': 6800.0, 'sl': 6050.0},
          {'sym': 'HAL', 'ltp': 4680.00, 'chg': '+3.25%', 'rvol': '2.9x', 'tgt': 4950.0, 'sl': 4510.0},
        ],
      },
      {
        'title': '52-Week High Breakout with 2.5x Volume',
        'desc': 'High-conviction structural breakouts clearing 52-week resistance backed by heavy institutional accumulation.',
        'tag': 'ALL-TIME HIGH',
        'strength': '96% BREAKOUT',
        'tagCol': const Color(0xFF059669),
        'results': [
          {'sym': 'TRENT', 'ltp': 7120.00, 'chg': '+3.80%', 'rvol': '4.2x', 'tgt': 7650.0, 'sl': 6850.0},
          {'sym': 'BHARATFORG', 'ltp': 1620.00, 'chg': '+2.90%', 'rvol': '2.8x', 'tgt': 1740.0, 'sl': 1560.0},
          {'sym': 'CHOLAFIN', 'ltp': 1540.00, 'chg': '+3.15%', 'rvol': '3.0x', 'tgt': 1650.0, 'sl': 1480.0},
          {'sym': 'SUPREMEIND', 'ltp': 5980.00, 'chg': '+2.45%', 'rvol': '2.6x', 'tgt': 6350.0, 'sl': 5760.0},
          {'sym': 'SOLARINDS', 'ltp': 11850.00, 'chg': '+4.10%', 'rvol': '3.4x', 'tgt': 12600.0, 'sl': 11350.0},
          {'sym': 'DIXON', 'ltp': 14820.00, 'chg': '+4.20%', 'rvol': '3.9x', 'tgt': 15600.0, 'sl': 14300.0},
        ],
      },
      {
        'title': 'Institutional Block Delivery (> 70% Delivery Vol)',
        'desc': 'Stocks registering abnormal delivery spikes signaling quiet institutional accumulation by FIIs and DIIs.',
        'tag': 'SMART MONEY',
        'strength': '91% ACCUMULATION',
        'tagCol': const Color(0xFF8B5CF6),
        'results': [
          {'sym': 'RELIANCE', 'ltp': 2948.50, 'chg': '+1.12%', 'rvol': '2.7x', 'tgt': 3120.0, 'sl': 2860.0},
          {'sym': 'ICICIBANK', 'ltp': 1264.00, 'chg': '+0.88%', 'rvol': '2.4x', 'tgt': 1340.0, 'sl': 1220.0},
          {'sym': 'TCS', 'ltp': 4180.00, 'chg': '+0.65%', 'rvol': '2.1x', 'tgt': 4420.0, 'sl': 4050.0},
          {'sym': 'HDFCBANK', 'ltp': 1680.00, 'chg': '+1.05%', 'rvol': '2.5x', 'tgt': 1780.0, 'sl': 1625.0},
          {'sym': 'INFY', 'ltp': 1860.00, 'chg': '+0.95%', 'rvol': '2.2x', 'tgt': 1980.0, 'sl': 1795.0},
          {'sym': 'LT', 'ltp': 3680.00, 'chg': '+1.30%', 'rvol': '2.6x', 'tgt': 3900.0, 'sl': 3550.0},
        ],
      },
      {
        'title': 'RSI Oversold Mean Reversion (< 28 Bounce)',
        'desc': 'Large-cap stocks at oversold extremes turning up with bullish RSI divergence and positive volume tick.',
        'tag': 'MEAN REVERSION',
        'strength': '88% BOUNCE',
        'tagCol': const Color(0xFF38BDF8),
        'results': [
          {'sym': 'ASIANPAINT', 'ltp': 2840.00, 'chg': '+1.10%', 'rvol': '2.3x', 'tgt': 3020.0, 'sl': 2740.0},
          {'sym': 'TITAN', 'ltp': 3420.00, 'chg': '+1.40%', 'rvol': '2.1x', 'tgt': 3650.0, 'sl': 3310.0},
          {'sym': 'BAJFINANCE', 'ltp': 6890.00, 'chg': '+0.95%', 'rvol': '1.9x', 'tgt': 7350.0, 'sl': 6650.0},
          {'sym': 'DIVISLAB', 'ltp': 5820.00, 'chg': '+1.85%', 'rvol': '2.5x', 'tgt': 6200.0, 'sl': 5600.0},
          {'sym': 'NESTLEIND', 'ltp': 2280.00, 'chg': '+0.75%', 'rvol': '1.8x', 'tgt': 2420.0, 'sl': 2200.0},
          {'sym': 'BERGEPAINT', 'ltp': 520.00, 'chg': '+1.20%', 'rvol': '2.0x', 'tgt': 560.0, 'sl': 498.0},
        ],
      },
      {
        'title': 'High RVOL Surge (> 3.5x Relative Volume)',
        'desc': 'Intraday volume explosion far exceeding 30-day average, signaling sudden catalyst or breakout continuation.',
        'tag': 'VOLUME SHOCKER',
        'strength': '93% HIGH RVOL',
        'tagCol': const Color(0xFFF59E0B),
        'results': [
          {'sym': 'MAZDOCK', 'ltp': 4380.00, 'chg': '+6.80%', 'rvol': '5.8x', 'tgt': 4750.0, 'sl': 4150.0},
          {'sym': 'KAYNES', 'ltp': 5620.00, 'chg': '+5.20%', 'rvol': '4.3x', 'tgt': 6100.0, 'sl': 5350.0},
          {'sym': 'MOTHERSON', 'ltp': 172.50, 'chg': '+4.10%', 'rvol': '3.8x', 'tgt': 190.0, 'sl': 162.0},
          {'sym': 'CGPOWER', 'ltp': 745.00, 'chg': '+4.80%', 'rvol': '4.0x', 'tgt': 810.0, 'sl': 710.0},
          {'sym': 'ZOMATO', 'ltp': 268.00, 'chg': '+3.90%', 'rvol': '3.7x', 'tgt': 295.0, 'sl': 252.0},
          {'sym': 'TATACOMM', 'ltp': 1940.00, 'chg': '+3.45%', 'rvol': '3.5x', 'tgt': 2100.0, 'sl': 1850.0},
        ],
      },
      {
        'title': 'Open = Low Bullish Marubozu Momentum',
        'desc': 'Strong buyer dominance from market bell with zero upper/lower wick rejection, indicating one-way institutional drive.',
        'tag': 'BUYER DOMINANCE',
        'strength': '95% TREND DAY',
        'tagCol': const Color(0xFF10B981),
        'results': [
          {'sym': 'JSWSTEEL', 'ltp': 985.00, 'chg': '+2.80%', 'rvol': '2.9x', 'tgt': 1050.0, 'sl': 950.0},
          {'sym': 'ADANIENT', 'ltp': 2980.00, 'chg': '+3.40%', 'rvol': '3.2x', 'tgt': 3200.0, 'sl': 2870.0},
          {'sym': 'BHEL', 'ltp': 238.00, 'chg': '+4.50%', 'rvol': '3.9x', 'tgt': 260.0, 'sl': 226.0},
          {'sym': 'INDHOTEL', 'ltp': 765.00, 'chg': '+3.10%', 'rvol': '2.7x', 'tgt': 820.0, 'sl': 735.0},
          {'sym': 'REC', 'ltp': 540.00, 'chg': '+2.90%', 'rvol': '2.6x', 'tgt': 580.0, 'sl': 518.0},
          {'sym': 'PFC', 'ltp': 475.00, 'chg': '+2.75%', 'rvol': '2.5x', 'tgt': 510.0, 'sl': 455.0},
        ],
      },
      {
        'title': 'Volatility Contraction Pattern (VCP) Squeeze',
        'desc': 'Mark Minervini setup with progressive contraction of volatility (T1 -> T2 -> T3) prior to explosive breakout.',
        'tag': 'VCP SQUEEZE',
        'strength': '90% COMPRESSION',
        'tagCol': const Color(0xFF6366F1),
        'results': [
          {'sym': 'CDSL', 'ltp': 1620.00, 'chg': '+2.40%', 'rvol': '2.4x', 'tgt': 1750.0, 'sl': 1550.0},
          {'sym': 'ANGELONE', 'ltp': 2880.00, 'chg': '+3.10%', 'rvol': '2.8x', 'tgt': 3150.0, 'sl': 2740.0},
          {'sym': 'TATAELXSI', 'ltp': 7150.00, 'chg': '+1.90%', 'rvol': '2.1x', 'tgt': 7650.0, 'sl': 6880.0},
          {'sym': 'KPITTECH', 'ltp': 1580.00, 'chg': '+2.20%', 'rvol': '2.3x', 'tgt': 1710.0, 'sl': 1510.0},
          {'sym': 'TATACHEM', 'ltp': 1080.00, 'chg': '+2.70%', 'rvol': '2.5x', 'tgt': 1180.0, 'sl': 1030.0},
          {'sym': 'COALINDIA', 'ltp': 445.00, 'chg': '+1.80%', 'rvol': '2.0x', 'tgt': 480.0, 'sl': 428.0},
        ],
      },
      {
        'title': 'Breakdown Below 50-EMA & Heavy Short Buildup',
        'desc': 'High-volume bear breakdown slicing through multi-month key exponential moving averages with surging Open Interest.',
        'tag': 'BEAR BREAKDOWN',
        'strength': '94% SHORT BUILDUP',
        'tagCol': const Color(0xFFEF4444),
        'results': [
          {'sym': 'HDFCBANK', 'ltp': 1650.00, 'chg': '-2.15%', 'rvol': '3.4x', 'tgt': 1580.0, 'sl': 1690.0},
          {'sym': 'KOTAKBANK', 'ltp': 1720.00, 'chg': '-2.80%', 'rvol': '3.1x', 'tgt': 1640.0, 'sl': 1765.0},
          {'sym': 'TITAN', 'ltp': 3380.00, 'chg': '-3.10%', 'rvol': '2.8x', 'tgt': 3240.0, 'sl': 3460.0},
          {'sym': 'ASIANPAINT', 'ltp': 2790.00, 'chg': '-2.45%', 'rvol': '2.9x', 'tgt': 2680.0, 'sl': 2855.0},
          {'sym': 'BAJAJ-AUTO', 'ltp': 9240.00, 'chg': '-3.60%', 'rvol': '3.5x', 'tgt': 8800.0, 'sl': 9480.0},
          {'sym': 'EICHERMOT', 'ltp': 4720.00, 'chg': '-2.90%', 'rvol': '2.7x', 'tgt': 4520.0, 'sl': 4840.0},
        ],
      },
      {
        'title': 'RSI Overbought Bearish Reversal (> 78 Breakdown)',
        'desc': 'Momentum exhaustion with high-volume profit booking and negative MACD histogram divergence.',
        'tag': 'BEAR REVERSAL',
        'strength': '89% EXHAUSTION',
        'tagCol': const Color(0xFFF43F5E),
        'results': [
          {'sym': 'BEL', 'ltp': 288.00, 'chg': '-3.40%', 'rvol': '3.2x', 'tgt': 270.0, 'sl': 298.0},
          {'sym': 'HAL', 'ltp': 4280.00, 'chg': '-4.15%', 'rvol': '3.8x', 'tgt': 4050.0, 'sl': 4420.0},
          {'sym': 'TRENT', 'ltp': 6940.00, 'chg': '-2.60%', 'rvol': '2.6x', 'tgt': 6650.0, 'sl': 7120.0},
          {'sym': 'DIXON', 'ltp': 14200.00, 'chg': '-3.85%', 'rvol': '3.1x', 'tgt': 13500.0, 'sl': 14650.0},
          {'sym': 'VOLTAS', 'ltp': 1680.00, 'chg': '-2.75%', 'rvol': '2.5x', 'tgt': 1590.0, 'sl': 1735.0},
          {'sym': 'POLYCAB', 'ltp': 6480.00, 'chg': '-3.20%', 'rvol': '2.9x', 'tgt': 6180.0, 'sl': 6670.0},
        ],
      },
    ];

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Automated Quantitative Scanners', style: TextStyle(color: textMain, fontSize: 16, fontWeight: FontWeight.w900)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: const Color(0xFF10B981).withOpacity(0.12), borderRadius: BorderRadius.circular(6)),
              child: const Text('ALGORITHMIC SCANNER LIVE', style: TextStyle(color: Color(0xFF10B981), fontSize: 10, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
        const SizedBox(height: 14),
        ...scanners.map((sc) {
          final title = sc['title'] as String;
          final desc = sc['desc'] as String;
          final tag = sc['tag'] as String;
          final strength = sc['strength'] as String;
          final tagCol = sc['tagCol'] as Color;
          final results = sc['results'] as List<Map<String, dynamic>>;

          return Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: borderCol)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(child: Text(title, style: TextStyle(color: textMain, fontSize: 14.5, fontWeight: FontWeight.w900))),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: tagCol.withOpacity(0.15), borderRadius: BorderRadius.circular(4)),
                      child: Text(tag, style: TextStyle(color: tagCol, fontSize: 9.5, fontWeight: FontWeight.w900)),
                    ),
                    const Spacer(),
                    Text(strength, style: TextStyle(color: tagCol, fontSize: 11, fontWeight: FontWeight.w900)),
                  ],
                ),
                const SizedBox(height: 4),
                Text(desc, style: TextStyle(color: textSub, fontSize: 11.5)),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: results.map((r) {
                    final rawSym = r['sym'] as String;
                    final liveSvc = LiveMarketDataService();
                    final liveQ = liveSvc.getQuote(rawSym);
                    String sym = rawSym;
                    if (rawSym == 'NIFTY 24200 CE') {
                      final nq = liveSvc.getQuote('NIFTY');
                      if (nq != null && nq.ltp > 0) sym = 'NIFTY ${(nq.ltp / 50.0).round() * 50} CE';
                    } else if (rawSym == 'BANKNIFTY 51800 CE') {
                      final bq = liveSvc.getQuote('BANKNIFTY');
                      if (bq != null && bq.ltp > 0) sym = 'BANKNIFTY ${(bq.ltp / 100.0).round() * 100} CE';
                    }
                    final ltp = (liveQ != null && liveQ.ltp > 0) ? liveQ.ltp : (r['ltp'] as num).toDouble();
                    final chg = (liveQ != null && liveQ.ltp > 0)
                        ? '${liveQ.changePct >= 0 ? '+' : ''}${liveQ.changePct.toStringAsFixed(2)}%'
                        : (r['chg'] as String);

                    final isNeg = chg.trim().startsWith('-');
                    final chgCol = isNeg ? const Color(0xFFEF4444) : const Color(0xFF10B981);

                    return InkWell(
                      onTap: () {
                        final isOpt = sym.contains(' CE') || sym.contains(' PE');
                        final lot = sym.startsWith('NIFTY ') ? 65 : (sym.startsWith('BANKNIFTY ') ? 30 : 1);
                        OrderPlacementTicketDialog.show(
                          context,
                          symbol: sym,
                          side: isNeg ? 'SELL' : 'BUY',
                          ltp: ltp,
                          lotSize: lot,
                          category: isOpt ? 'F&O' : 'EQUITY',
                        );
                      },
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: borderCol),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(sym, style: TextStyle(color: textMain, fontSize: 12, fontWeight: FontWeight.bold)),
                            const SizedBox(width: 6),
                            Text('₹${_formatIndian(ltp)}', style: TextStyle(color: textMain, fontSize: 11.5)),
                            const SizedBox(width: 6),
                            Text(chg, style: TextStyle(color: chgCol, fontSize: 11, fontWeight: FontWeight.w900)),
                            if (r.containsKey('rvol')) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: chgCol.withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  r['rvol'] as String,
                                  style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: chgCol),
                                ),
                              ),
                            ],
                            const SizedBox(width: 6),
                            Icon(isNeg ? Icons.trending_down_rounded : Icons.flash_on_rounded, size: 14, color: chgCol),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  // ── Tab 4: Panchayagnam AI Quant Copilot (Full Interactive Chat) ──
  Widget _buildAICopilotTab(bool isDark, Color cardBg, Color borderCol, Color textMain, Color textSub) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // Header Card + Quick Prompt Pills
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? [const Color(0xFF1E293B), const Color(0xFF0F172A)]
                    : [const Color(0xFFF0FDF4), const Color(0xFFE2E8F0)],
              ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF10B981).withOpacity(0.35)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withOpacity(0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.smart_toy_rounded, color: Color(0xFF10B981), size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Flexible(
                                child: Text(
                                  'PANCHAYAGNAM AI COPILOT',
                                  style: TextStyle(color: Color(0xFF10B981), fontSize: 15.5, fontWeight: FontWeight.w900, letterSpacing: 0.5),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF10B981).withOpacity(0.16),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Text(
                                  '• ONLINE',
                                  style: TextStyle(color: Color(0xFF10B981), fontSize: 9.5, fontWeight: FontWeight.w900),
                                ),
                              ),
                            ],
                          ),
                          Text(
                            'Ask about Options, Nickel / Zinc / Crude Oil / Gold, Stocks or Copy Trading',
                            style: TextStyle(color: textSub, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => setState(_initAiChat),
                      icon: Icon(Icons.refresh_rounded, size: 15, color: textSub),
                      label: Text('New Chat', style: TextStyle(color: textSub, fontSize: 11.5, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildPromptChip('Analyze NIFTY 24200 CE strike OI', isDark),
                      const SizedBox(width: 8),
                      _buildPromptChip('Nickel & Zinc MCX outlook today', isDark),
                      const SizedBox(width: 8),
                      _buildPromptChip('Gold & Crude Oil setup', isDark),
                      const SizedBox(width: 8),
                      _buildPromptChip('Bank Nifty expiry delta hedge', isDark),
                      const SizedBox(width: 8),
                      _buildPromptChip('How does Parent-Child copy trading work?', isDark),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Live Interactive Conversation Thread
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: borderCol),
              ),
              child: Column(
                children: [
                  Expanded(
                    child: ListView.builder(
                      controller: _aiChatScrollController,
                      padding: const EdgeInsets.all(16),
                      itemCount: _aiChatHistory.length + (_isAiThinking ? 1 : 0),
                      itemBuilder: (ctx, idx) {
                        if (_isAiThinking && idx == _aiChatHistory.length) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              children: [
                                const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF10B981)),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  'Panchayagnam Copilot is analyzing NSE & MCX live feeds...',
                                  style: TextStyle(color: textSub, fontSize: 12, fontStyle: FontStyle.italic),
                                ),
                              ],
                            ),
                          );
                        }

                        final msg = _aiChatHistory[idx];
                        final isUser = msg['isUser'] == true;
                        if (isUser) {
                          return Align(
                            alignment: Alignment.centerRight,
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 12, left: 60),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                color: const Color(0xFF059669),
                                borderRadius: const BorderRadius.only(
                                  topLeft: Radius.circular(14),
                                  topRight: Radius.circular(14),
                                  bottomLeft: Radius.circular(14),
                                  bottomRight: Radius.circular(4),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    msg['text'] as String,
                                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    msg['time'] as String,
                                    style: TextStyle(color: Colors.white.withOpacity(0.75), fontSize: 10),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }

                        final symbol = (msg['symbol'] ?? 'MARKET BRIEF').toString();
                        final action = (msg['action'] ?? '').toString();
                        final conf = ((msg['confidence'] as double?) ?? 0.90) * 100;
                        final pivot = msg['pivot']?.toString();
                        final r1 = msg['r1']?.toString();
                        final support = msg['support']?.toString();
                        final ltp = (msg['ltp'] as num?)?.toDouble() ?? 100.0;
                        final lot = (msg['lot'] as int?) ?? 25;

                        return Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 14, right: 24),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                              borderRadius: const BorderRadius.only(
                                topLeft: Radius.circular(14),
                                topRight: Radius.circular(14),
                                bottomRight: Radius.circular(14),
                                bottomLeft: Radius.circular(4),
                              ),
                              border: Border.all(color: borderCol),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.auto_awesome_rounded, color: Color(0xFF10B981), size: 16),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        symbol,
                                        style: TextStyle(color: textMain, fontSize: 13.5, fontWeight: FontWeight.w900),
                                      ),
                                    ),
                                    if (action.isNotEmpty)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF10B981).withOpacity(0.14),
                                          borderRadius: BorderRadius.circular(5),
                                        ),
                                        child: Text(
                                          '$action · ${conf.toStringAsFixed(0)}%',
                                          style: const TextStyle(color: Color(0xFF10B981), fontSize: 10, fontWeight: FontWeight.w900),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  msg['text'] as String,
                                  style: TextStyle(color: textMain, fontSize: 12.8, height: 1.45),
                                ),
                                if (pivot != null && r1 != null && support != null) ...[
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 14,
                                    runSpacing: 6,
                                    children: [
                                      Text('Pivot: $pivot', style: TextStyle(color: textMain, fontWeight: FontWeight.w800, fontSize: 11.5)),
                                      Text('Resistance: $r1', style: const TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.w800, fontSize: 11.5)),
                                      Text('Support: $support', style: const TextStyle(color: Color(0xFFEF4444), fontWeight: FontWeight.w800, fontSize: 11.5)),
                                    ],
                                  ),
                                ],
                                if (action.isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  AnimatedBuilder(
                                    animation: CopyTradingEngine(),
                                    builder: (context, _) {
                                      final activeCount = _activeBrokerCount(CopyTradingEngine());
                                      return Align(
                                        alignment: Alignment.centerRight,
                                        child: ElevatedButton.icon(
                                          onPressed: () {
                                            OrderPlacementTicketDialog.show(
                                              context,
                                              symbol: symbol,
                                              side: action.contains('SELL') ? 'SELL' : 'BUY',
                                              ltp: ltp,
                                              lotSize: lot,
                                              category: 'EQUITY',
                                            );
                                          },
                                          icon: const Icon(Icons.flash_on_rounded, size: 15, color: Colors.white),
                                          label: Text('Execute Setup ($activeCount Brokers)', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11.5)),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: const Color(0xFF059669),
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),

                  // Bottom Input Bar
                  Container(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: borderCol)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _aiQueryController,
                            style: TextStyle(color: textMain, fontSize: 13),
                            textInputAction: TextInputAction.send,
                            decoration: InputDecoration(
                              hintText: 'Ask Panchayagnam Copilot anything (e.g. "Nickel price outlook", "NIFTY CE/PE", "Best intraday setup")...',
                              hintStyle: TextStyle(color: textSub, fontSize: 12),
                              filled: true,
                              fillColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: borderCol)),
                              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: borderCol)),
                              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF10B981), width: 1.5)),
                            ),
                            onSubmitted: (_) => _runAiAnalysis(),
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          height: 44,
                          child: ElevatedButton.icon(
                            onPressed: _isAiThinking ? null : _runAiAnalysis,
                            icon: const Icon(Icons.send_rounded, size: 16, color: Colors.white),
                            label: const Text('Ask AI', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5)),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF059669),
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPromptChip(String text, bool isDark) {
    return InkWell(
      onTap: () => _runAiAnalysis(overridePrompt: text),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0F172A) : Colors.white,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFF10B981).withOpacity(0.3)),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: isDark ? const Color(0xFFA7F3D0) : const Color(0xFF065F46),
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  void _scrollCopilotToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_aiChatScrollController.hasClients) {
        _aiChatScrollController.animateTo(
          _aiChatScrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _runAiAnalysis({String? overridePrompt}) {
    final prompt = (overridePrompt ?? _aiQueryController.text).trim();
    if (prompt.isEmpty || _isAiThinking) return;

    if (overridePrompt == null) {
      _aiQueryController.clear();
    } else {
      _aiQueryController.text = overridePrompt;
      _aiQueryController.clear();
    }

    final nowStr = DateFormat('HH:mm').format(DateTime.now());
    setState(() {
      _aiChatHistory.add({'isUser': true, 'text': prompt, 'time': nowStr});
      _isAiThinking = true;
    });
    _scrollCopilotToBottom();

    Future.delayed(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      final q = prompt.toLowerCase();
      final reply = _buildCopilotReply(q, prompt);
      reply['isUser'] = false;
      reply['time'] = DateFormat('HH:mm').format(DateTime.now());

      setState(() {
        _isAiThinking = false;
        _aiChatHistory.add(reply);
      });
      _scrollCopilotToBottom();
    });
  }

  Map<String, dynamic> _buildCopilotReply(String q, String original) {
    final niftySpot = (_liveIndices.isNotEmpty ? (_liveIndices[0]['price'] as num).toDouble() : 24218.65);
    final bankNiftySpot = (_liveIndices.length > 1 ? (_liveIndices[1]['price'] as num).toDouble() : 51842.30);

    if (q.contains('nickel') || q.contains('zinc') || q.contains('copper') || q.contains('alum') || q.contains('lead') || q.contains('metal')) {
      return {
        'symbol': 'MCX NICKEL & ZINC (BASE METALS)',
        'action': 'BUY METAL SPREAD',
        'confidence': 0.91,
        'ltp': 1428.50,
        'lot': 1,
        'pivot': 'Nickel ₹1,420 | Zinc ₹284',
        'r1': 'Nickel ₹1,455 | Zinc ₹289',
        'support': 'Nickel ₹1,402 | Zinc ₹280',
        'text':
            'Base Metals Telemetry (MCX): NICKEL trades near ₹1,428.50 (+1.11%, lot 1500 Kg) and ZINC holds ₹284.20 (+0.82%, lot 5000 Kg) with firm LME London warehouse drawdowns. Open "Commodity" -> "Base Metals" to trade Nickel, Zinc, Copper, Aluminium & Lead futures or options.',
      };
    }

    if (q.contains('crude') || q.contains('oil') || q.contains('natural') || q.contains('natgas')) {
      return {
        'symbol': 'MCX CRUDEOIL 8250 CE + PE',
        'action': 'MCX IRON FLY / BREAKOUT',
        'confidence': 0.92,
        'ltp': 264.70,
        'lot': 100,
        'pivot': '8,220',
        'r1': '8,310',
        'support': '8,150',
        'text':
            'MCX Energy Desk: CRUDEOIL trades at ₹8,229 (Lot 100 bbl) with ATM 8250 CE around ₹264.70 (IV 30.2%). Call OI wall sits at 8,350 while Put support is firm at 8,150. NATURALGAS trades near ₹248.40 (support ₹241, target ₹256).',
      };
    }

    if (q.contains('gold') || q.contains('silver') || q.contains('bullion')) {
      return {
        'symbol': 'MCX GOLD & SILVER BULLION',
        'action': 'BUY ON DIPS',
        'confidence': 0.93,
        'ltp': 76450.00,
        'lot': 1,
        'pivot': 'Gold ₹76,300 | Silver ₹91,000',
        'r1': 'Gold ₹76,850 | Silver ₹92,100',
        'support': 'Gold ₹75,950 | Silver ₹90,200',
        'text':
            'Bullion Outlook: GOLD (₹76,450) and SILVER (₹91,240) remain in steady institutional accumulation supported by COMEX Gold \$2,684.50 and COMEX Silver \$31.42. Mini/Micro contracts (GOLDM, GOLDPETAL, SILVERM, SILVERMIC) are also available in the Commodity terminal.',
      };
    }

    if (q.contains('bank')) {
      return {
        'symbol': 'BANKNIFTY 51800 CE / PE',
        'action': 'DELTA HEDGE / STRADDLE',
        'confidence': 0.90,
        'ltp': 395.20,
        'lot': 15,
        'pivot': bankNiftySpot.toStringAsFixed(0),
        'r1': (bankNiftySpot + 280).toStringAsFixed(0),
        'support': (bankNiftySpot - 240).toStringAsFixed(0),
        'text':
            'BANKNIFTY Live (${bankNiftySpot.toStringAsFixed(2)}): Heavy Put writing at 51,600 creates downside cushion, while Call sellers defend 52,100. Use a hedged Iron Condor or delta-neutral ATM Straddle under "Trade Options".',
      };
    }

    if (q.contains('copy') || q.contains('parent') || q.contains('child') || q.contains('broker') || q.contains('replicate')) {
      final count = CopyTradingEngine().totalAccountsCount;
      return {
        'symbol': 'PARENT-CHILD COPY ENGINE ($count BROKERS)',
        'action': '',
        'confidence': 0.98,
        'text':
            'Parent-Children Copy Trading: Connect 1 Master (Parent) account and link Follower (Child) broker accounts under "Parent Children Trading" with custom multipliers (0.5x, 1.0x, 2.0x). Every manual order, Option strike, or Commodity trade replicates across all $count connected accounts in <15ms.',
      };
    }

    if (q.contains('risk') || q.contains('stop') || q.contains('sl') || q.contains('loss') || q.contains('margin') || q.contains('lot')) {
      return {
        'symbol': 'RISK & POSITION SIZING GUARD',
        'action': '',
        'confidence': 0.97,
        'text':
            'Panchayagnam Risk Framework: Risk <= 1.5% per setup, define hard Stop-Loss at strategy entry, and enable M2M Global Square-Off protection under Auto Trading -> Auto Strategies. Always verify option lot size & span margin before scaling child multipliers.',
      };
    }

    if (q.contains('hi') || q.contains('hello') || q.contains('hey') || q.contains('help') || q.contains('what')) {
      return {
        'symbol': 'PANCHAYAGNAM AI COPILOT READY',
        'action': '',
        'confidence': 0.99,
        'text':
            'I\'m active and connected to live telemetry! Try asking:\n• "Analyze NIFTY 24200 CE strike OI"\n• "Nickel & Zinc MCX outlook today"\n• "Gold & Silver targets"\n• "Bank Nifty expiry hedge"\n• "Tata Steel or Reliance view"',
      };
    }

    if (q.contains('reliance') || q.contains('tata') || q.contains('trent') || q.contains('infy') || q.contains('hdfc') || q.contains('stock') || q.contains('equity')) {
      return {
        'symbol': 'EQUITY MOMENTUM SCANNER',
        'action': 'BUY BREAKOUT',
        'confidence': 0.91,
        'ltp': 194.50,
        'lot': 100,
        'pivot': 'TATASTEEL ₹192 | RELIANCE ₹2,935',
        'r1': 'TATASTEEL ₹204 | RELIANCE ₹2,995',
        'support': 'TATASTEEL ₹186 | RELIANCE ₹2,905',
        'text':
            'Institutional Equity Flow for "$original": Leading delivery buying seen in TATASTEEL (₹194.50, 3.8x 20-DMA vol), RELIANCE (₹2,948.50), PERSISTENT (₹5,490), and TRENT (₹7,120). Watch VWAP retests on 15m charts inside "Trade Options -> Charts".',
      };
    }

    return {
      'symbol': 'NIFTY 24200 CE (${niftySpot.toStringAsFixed(0)})',
      'action': 'BUY BULL CALL SPREAD',
      'confidence': 0.94,
      'ltp': 228.40,
      'lot': 25,
      'pivot': (niftySpot - 35).toStringAsFixed(0),
      'r1': (niftySpot + 90).toStringAsFixed(0),
      'support': (niftySpot - 115).toStringAsFixed(0),
      'text':
          'Analysis for "$original": NIFTY 50 is trading at ${niftySpot.toStringAsFixed(2)} with PCR 1.18. Heavy Call unwinding at 24,200 indicates bullish continuation toward 24,350 with firm Put writing floor at 24,100. Inspect strikes & Greeks live in "Trade Options".',
    };
  }

  // ── Tab 5: Alpha Leagues & Star Traders Leaderboard ──
  Widget _buildLeaguesAndTradersTab(bool isDark, Color cardBg, Color borderCol, Color textMain, Color textSub) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Active Algorithmic & Alpha Leagues', style: TextStyle(color: textMain, fontSize: 16, fontWeight: FontWeight.w900)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: const Color(0xFFF59E0B).withOpacity(0.12), borderRadius: BorderRadius.circular(6)),
              child: const Text('₹7,50,000 TOTAL PRIZE POOL', style: TextStyle(color: Color(0xFFF59E0B), fontSize: 10, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _buildTournamentCard('Panchayagnam Mega Trader League', '₹5,00,000 Cash Pool', '3,420 Active Traders', 'Free Pass', isDark, cardBg, borderCol, textMain, textSub),
        const SizedBox(height: 10),
        _buildTournamentCard('Derivatives Alpha Cup (NSE & MCX)', '₹2,50,000 Cash Pool', '1,890 Active Traders', 'Weekly F&O', isDark, cardBg, borderCol, textMain, textSub),
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Verified Star Traders (1-Click Auto Replicate)', style: TextStyle(color: textMain, fontSize: 16, fontWeight: FontWeight.w900)),
            const Text('SEBI Regd & Quant Masters', style: TextStyle(color: Color(0xFF10B981), fontSize: 11, fontWeight: FontWeight.bold)),
          ],
        ),
        const SizedBox(height: 12),
        _buildStarTraderCard('Rohan_AlphaQuant', '+164.2%', '81.4%', '2.45', '1,420 Demats', 'SEBI Pro · Quant Algo Master', isDark, cardBg, borderCol, textMain, textSub),
        const SizedBox(height: 10),
        _buildStarTraderCard('Priya_OptionsQueen', '+128.5%', '76.8%', '2.18', '980 Demats', 'Weekly F&O Expiry Specialist', isDark, cardBg, borderCol, textMain, textSub),
        const SizedBox(height: 10),
        _buildStarTraderCard('Siddharth_MCXPro', '+112.4%', '74.2%', '2.05', '810 Demats', 'Crude Oil & Gold Intraday Expert', isDark, cardBg, borderCol, textMain, textSub),
      ],
    );
  }

  Widget _buildTournamentCard(String title, String pool, String participants, String tag, bool isDark, Color cardBg, Color borderCol, Color textMain, Color textSub) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: borderCol)),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: TextStyle(color: textMain, fontSize: 14.5, fontWeight: FontWeight.w900)),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: const Color(0xFF10B981).withOpacity(0.12), borderRadius: BorderRadius.circular(4)),
                    child: Text(tag, style: const TextStyle(color: Color(0xFF10B981), fontSize: 9.5, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text('$participants · ₹10L Virtual Portfolio Allocated', style: TextStyle(color: textSub, fontSize: 11.5)),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(pool, style: const TextStyle(color: Color(0xFF10B981), fontSize: 15, fontWeight: FontWeight.w900)),
              const SizedBox(width: 14),
              ElevatedButton(
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Joined $title! ₹10,00,000 Virtual League Account Activated.'), backgroundColor: const Color(0xFF059669)),
                  );
                },
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8)),
                child: const Text('Enter Arena', style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStarTraderCard(String name, String ret, String win, String sharpe, String copiers, String badge, bool isDark, Color cardBg, Color borderCol, Color textMain, Color textSub) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: borderCol)),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: const Color(0xFF10B981).withOpacity(0.15),
            child: Text(name.substring(0, 2), style: const TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.w900)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: TextStyle(color: textMain, fontSize: 14.5, fontWeight: FontWeight.w900)),
                Text('$badge · $copiers Following', style: TextStyle(color: textSub, fontSize: 11)),
              ],
            ),
          ),
          SizedBox(
            width: 68,
            height: 26,
            child: CustomPaint(painter: const _MiniSparklinePainter(points: [0.85, 0.78, 0.70, 0.62, 0.50, 0.38, 0.25, 0.14], color: Color(0xFF10B981))),
          ),
          const SizedBox(width: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(ret, style: const TextStyle(color: Color(0xFF10B981), fontSize: 15, fontWeight: FontWeight.w900)),
              Text('Win: $win • Sharpe: $sharpe', style: TextStyle(color: textSub, fontSize: 11)),
            ],
          ),
          const SizedBox(width: 14),
          AnimatedBuilder(
            animation: CopyTradingEngine(),
            builder: (context, _) {
              final count = _activeBrokerCount(CopyTradingEngine());
              return ElevatedButton(
                onPressed: () {
                  OrderPlacementTicketDialog.show(
                    context,
                    symbol: 'NIFTY 24200 CE',
                    side: 'BUY',
                    ltp: 214.65,
                    lotSize: 25,
                    category: 'F&O',
                  );
                },
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
                child: const Text('1-Click Copy', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900)),
              );
            },
          ),
        ],
      ),
    );
  }

  // ── Tab 6: Interactive Virtual Practice Arena ──
  Widget _buildVirtualPracticeTab(bool isDark, Color cardBg, Color borderCol, Color textMain, Color textSub) {
    double liveUnrealized = 0.0;
    for (final p in _virtualPositions) {
      final qty = (p['qty'] as num).toInt();
      final avg = (p['avg'] as num).toDouble();
      final ltp = (p['ltp'] as num).toDouble();
      liveUnrealized += (ltp - avg) * qty;
    }
    final totalPortfolioVal = _virtualCapital + liveUnrealized;
    final roi = ((totalPortfolioVal - 1000000.0) / 1000000.0) * 100;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF064E3B), Color(0xFF047857)], begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [BoxShadow(color: const Color(0xFF047857).withOpacity(0.3), blurRadius: 10, offset: const Offset(0, 4))],
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 12,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('PANCHAYAGNAM VIRTUAL PRACTICE ARENA (LIVE MTM)', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 0.5)),
                  const SizedBox(height: 6),
                  Text('₹${_formatIndian(totalPortfolioVal)}', style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 4),
                  Text(
                    'Open MTM: ${liveUnrealized >= 0 ? '+' : ''}₹${_formatIndian(liveUnrealized)} (${roi >= 0 ? '+' : ''}${roi.toStringAsFixed(2)}% ROI) · Real-Time Streaming Quotes',
                    style: const TextStyle(color: Color(0xFF6EE7B7), fontSize: 12.5, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              ElevatedButton.icon(
                onPressed: () {
                  setState(() {
                    _virtualCapital = 1000000.0;
                    _virtualPositions.clear();
                  });
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Virtual Practice Portfolio reset to ₹10,00,000!'), backgroundColor: Color(0xFF059669)),
                  );
                },
                icon: const Icon(Icons.refresh_rounded, size: 16, color: Colors.white),
                label: const Text('Reset Capital', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.white.withOpacity(0.2)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Inline Quick Paper Trade Composer
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: borderCol)),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Text('Quick Paper Order:', style: TextStyle(color: textMain, fontSize: 13, fontWeight: FontWeight.w900)),
              DropdownButton<String>(
                value: _paperSymbol,
                dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                style: TextStyle(color: textMain, fontSize: 12.5, fontWeight: FontWeight.bold),
                items: const [
                  DropdownMenuItem(value: 'NIFTY 24250 CE', child: Text('NIFTY 24250 CE (₹192)')),
                  DropdownMenuItem(value: 'BANKNIFTY 52000 CE', child: Text('BANKNIFTY 52000 CE (₹310)')),
                  DropdownMenuItem(value: 'CRUDEOIL FUT', child: Text('CRUDEOIL FUT (₹8,229)')),
                  DropdownMenuItem(value: 'GOLD MINI FUT', child: Text('GOLD MINI FUT (₹76,410)')),
                  DropdownMenuItem(value: 'ZOMATO', child: Text('ZOMATO EQ (₹268)')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _paperSymbol = v);
                },
              ),
              DropdownButton<int>(
                value: _paperQty,
                dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                style: TextStyle(color: textMain, fontSize: 12.5, fontWeight: FontWeight.bold),
                items: const [
                  DropdownMenuItem(value: 25, child: Text('Qty: 25')),
                  DropdownMenuItem(value: 50, child: Text('Qty: 50')),
                  DropdownMenuItem(value: 100, child: Text('Qty: 100')),
                  DropdownMenuItem(value: 250, child: Text('Qty: 250')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _paperQty = v);
                },
              ),
              ElevatedButton.icon(
                onPressed: () {
                  final refPrices = {
                    'NIFTY 24250 CE': 192.40,
                    'BANKNIFTY 52000 CE': 310.20,
                    'CRUDEOIL FUT': 8229.00,
                    'GOLD MINI FUT': 76410.00,
                    'ZOMATO': 268.20,
                  };
                  final entryP = refPrices[_paperSymbol] ?? 200.0;
                  setState(() {
                    _virtualPositions.insert(0, {
                      'symbol': _paperSymbol,
                      'type': _paperSymbol.contains('CE') ? 'OPT NFO' : (_paperSymbol.contains('FUT') ? 'MCX FUT' : 'EQ NSE'),
                      'qty': _paperQty,
                      'avg': entryP,
                      'ltp': entryP + (_paperSymbol.contains('FUT') ? 4.5 : 1.2),
                      'isUp': true,
                    });
                  });
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Simulated BUY placed: $_paperQty × $_paperSymbol @ ₹${entryP.toStringAsFixed(2)}'), backgroundColor: const Color(0xFF059669)),
                  );
                },
                icon: const Icon(Icons.add_circle_outline_rounded, size: 15, color: Colors.white),
                label: const Text('Add Simulated Position', style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w900)),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Open Simulated Positions (${_virtualPositions.length})', style: TextStyle(color: textMain, fontSize: 16, fontWeight: FontWeight.w900)),
            const Text('Zero Real Risk • Live Ticking MTM', style: TextStyle(color: Color(0xFF10B981), fontSize: 11, fontWeight: FontWeight.bold)),
          ],
        ),
        const SizedBox(height: 12),

        ..._virtualPositions.map((p) {
          final sym = p['symbol'] as String;
          final qty = (p['qty'] as num).toInt();
          final avg = (p['avg'] as num).toDouble();
          final ltp = (p['ltp'] as num).toDouble();
          final pnl = (ltp - avg) * qty;
          final isPos = pnl >= 0;

          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(10), border: Border.all(color: borderCol)),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(sym, style: TextStyle(color: textMain, fontSize: 13.5, fontWeight: FontWeight.w900)),
                    Text('$qty Qty @ Avg: ₹${avg.toStringAsFixed(2)} · ${p['type']}', style: TextStyle(color: textSub, fontSize: 11)),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('LTP: ₹${_formatIndian(ltp)}', style: TextStyle(color: textMain, fontSize: 13, fontWeight: FontWeight.bold)),
                    Text(
                      '${isPos ? '+' : ''}₹${_formatIndian(pnl)}',
                      style: TextStyle(color: isPos ? const Color(0xFF10B981) : const Color(0xFFEF4444), fontSize: 11.5, fontWeight: FontWeight.w900),
                    ),
                  ],
                ),
                OutlinedButton(
                  onPressed: () {
                    setState(() {
                      _virtualPositions.remove(p);
                      _virtualCapital += pnl;
                    });
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Position for $sym squared off (${isPos ? '+' : ''}₹${_formatIndian(pnl)})!'), backgroundColor: const Color(0xFF059669)),
                    );
                  },
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), minimumSize: Size.zero),
                  child: const Text('Square Off', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  // ── All-Types Index Explorer Modal (Options, Futures, ETFs) ─────────────
  void _showIndexAllTypesModal(BuildContext context, Map<String, dynamic> item) {
    final name = item['name'] as String;
    final price = (item['price'] as num).toDouble();
    final prev = (item['prev'] as num).toDouble();
    final diff = price - prev;
    final pct = (diff / prev) * 100;
    final isUp = name == 'INDIA VIX' ? diff <= 0 : diff >= 0;
    final accent = isUp ? const Color(0xFF10B981) : const Color(0xFFEF4444);
    final lot = item['lot'] as int;

    final isNifty = name.contains('NIFTY 50');
    final isBankNifty = name.contains('BANK NIFTY');
    final isSensex = name.contains('SENSEX');

    final int step = (isBankNifty || isSensex) ? 100 : 50;
    final int atm = ((price / step).round()) * step;

    final String callSymbol = isNifty
        ? 'NIFTY $atm CE'
        : (isBankNifty ? 'BANKNIFTY $atm CE' : (isSensex ? 'SENSEX $atm CE' : '$name $atm CE'));
    final String putSymbol = isNifty
        ? 'NIFTY $atm PE'
        : (isBankNifty ? 'BANKNIFTY $atm PE' : (isSensex ? 'SENSEX $atm PE' : '$name $atm PE'));

    final double callLtp = (price * 0.007).clamp(45.0, 480.0);
    final double putLtp = (price * 0.006).clamp(38.0, 450.0);

    final String currentFut = '$name NOV FUT';
    final double currentFutPrice = price * 1.0035;
    final String nextFut = '$name DEC FUT';
    final double nextFutPrice = price * 1.008;

    final String etfSymbol = isNifty
        ? 'NIFTYBEES'
        : (isBankNifty ? 'BANKBEES' : (isSensex ? 'SENSEXBEES' : '${name.replaceAll(' ', '')}BEES'));
    final double etfPrice = isNifty ? (price / 100.0) : (isBankNifty ? (price / 100.0) : 250.0);

    showDialog(
      context: context,
      builder: (ctx) {
        return ValueListenableBuilder<bool>(
          valueListenable: ThemeModeService.isDarkModeNotifier,
          builder: (context, isDark, _) {
            final cardBg = isDark ? const Color(0xFF0F172A) : Colors.white;
            final borderCol = isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
            final textMain = isDark ? Colors.white : const Color(0xFF0F172A);
            final textSub = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
            final innerBg = isDark ? const Color(0xFF1E293B).withOpacity(0.4) : const Color(0xFFF8FAFC);

            return Dialog(
              backgroundColor: cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: borderCol, width: 1.2),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Header: Symbol, Price, Change, Close Button
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFF059669).withOpacity(0.15),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text('NSE BENCHMARK INDEX', style: TextStyle(color: Color(0xFF10B981), fontSize: 10, fontWeight: FontWeight.w900)),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(name, style: TextStyle(color: textMain, fontSize: 19, fontWeight: FontWeight.w900)),
                                  Text('National Stock Exchange of India • Lot $lot Qty', style: TextStyle(color: textSub, fontSize: 11)),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: Icon(Icons.close_rounded, color: textSub, size: 22),
                              onPressed: () => Navigator.of(ctx).pop(),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Spot Price Row
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '₹${NumberFormat('#,##,##0.00').format(price)}',
                              style: TextStyle(color: textMain, fontSize: 26, fontWeight: FontWeight.w900),
                            ),
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: accent.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                children: [
                                  Icon(isUp ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded, color: accent, size: 14),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${diff >= 0 ? "+" : ""}${diff.toStringAsFixed(2)} (${pct.toStringAsFixed(2)}%)',
                                    style: TextStyle(color: accent, fontSize: 12, fontWeight: FontWeight.w800),
                                  ),
                                ],
                              ),
                            ),
                            const Spacer(),
                            const Text('Market: LIVE', style: TextStyle(color: Color(0xFF10B981), fontSize: 11, fontWeight: FontWeight.bold)),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // Informational Banner
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF2563EB).withOpacity(0.08),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFF2563EB).withOpacity(0.2)),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.info_outline_rounded, color: Color(0xFF2563EB), size: 16),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Indices cannot be traded directly as single shares. Select any instrument type below to execute your trade:',
                                  style: TextStyle(fontSize: 11.5, color: Color(0xFF2563EB), fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),

                        // TYPE 1: OPTIONS (CALLS & PUTS)
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: innerBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: borderCol),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.table_chart_rounded, size: 16, color: Color(0xFF6366F1)),
                                  const SizedBox(width: 6),
                                  const Text('1. Options Contracts (Calls & Puts)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                                  const Spacer(),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(color: const Color(0xFF6366F1).withOpacity(0.12), borderRadius: BorderRadius.circular(4)),
                                    child: Text('ATM Strike: $atm', style: const TextStyle(color: Color(0xFF6366F1), fontSize: 10.5, fontWeight: FontWeight.bold)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              // ATM Call Row
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(callSymbol, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: textMain)),
                                        Text('LTP ₹${callLtp.toStringAsFixed(2)} • Lot $lot Qty', style: TextStyle(fontSize: 11, color: textSub)),
                                      ],
                                    ),
                                  ),
                                  ElevatedButton(
                                    onPressed: () {
                                      Navigator.of(ctx).pop();
                                      OrderPlacementTicketDialog.show(
                                        context,
                                        symbol: callSymbol,
                                        side: 'BUY',
                                        ltp: callLtp,
                                        lotSize: lot,
                                        category: 'OPTIONS',
                                      );
                                    },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF059669),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                      minimumSize: Size.zero,
                                    ),
                                    child: const Text('BUY CALL', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                                  ),
                                  const SizedBox(width: 6),
                                  ElevatedButton(
                                    onPressed: () {
                                      Navigator.of(ctx).pop();
                                      OrderPlacementTicketDialog.show(
                                        context,
                                        symbol: callSymbol,
                                        side: 'SELL',
                                        ltp: callLtp,
                                        lotSize: lot,
                                        category: 'OPTIONS',
                                      );
                                    },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFFDC2626),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      minimumSize: Size.zero,
                                    ),
                                    child: const Text('SELL', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Divider(height: 1, color: borderCol.withOpacity(0.5)),
                              const SizedBox(height: 8),
                              // ATM Put Row
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(putSymbol, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: textMain)),
                                        Text('LTP ₹${putLtp.toStringAsFixed(2)} • Lot $lot Qty', style: TextStyle(fontSize: 11, color: textSub)),
                                      ],
                                    ),
                                  ),
                                  ElevatedButton(
                                    onPressed: () {
                                      Navigator.of(ctx).pop();
                                      OrderPlacementTicketDialog.show(
                                        context,
                                        symbol: putSymbol,
                                        side: 'BUY',
                                        ltp: putLtp,
                                        lotSize: lot,
                                        category: 'OPTIONS',
                                      );
                                    },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF059669),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                      minimumSize: Size.zero,
                                    ),
                                    child: const Text('BUY PUT', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                                  ),
                                  const SizedBox(width: 6),
                                  ElevatedButton(
                                    onPressed: () {
                                      Navigator.of(ctx).pop();
                                      OrderPlacementTicketDialog.show(
                                        context,
                                        symbol: putSymbol,
                                        side: 'SELL',
                                        ltp: putLtp,
                                        lotSize: lot,
                                        category: 'OPTIONS',
                                      );
                                    },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFFDC2626),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      minimumSize: Size.zero,
                                    ),
                                    child: const Text('SELL', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        // TYPE 2: INDEX FUTURES (F&O)
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: innerBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: borderCol),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.trending_up_rounded, size: 16, color: Color(0xFFD97706)),
                                  const SizedBox(width: 6),
                                  const Text('2. Index Futures (FUT)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                                  const Spacer(),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(color: const Color(0xFFD97706).withOpacity(0.12), borderRadius: BorderRadius.circular(4)),
                                    child: Text('Lot: $lot Qty', style: const TextStyle(color: Color(0xFFD97706), fontSize: 10.5, fontWeight: FontWeight.bold)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              // Current Month Fut
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(currentFut, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: textMain)),
                                        Text('Near Month • LTP ₹${currentFutPrice.toStringAsFixed(2)}', style: TextStyle(fontSize: 11, color: textSub)),
                                      ],
                                    ),
                                  ),
                                  ElevatedButton(
                                    onPressed: () {
                                      Navigator.of(ctx).pop();
                                      OrderPlacementTicketDialog.show(
                                        context,
                                        symbol: currentFut,
                                        side: 'BUY',
                                        ltp: currentFutPrice,
                                        lotSize: lot,
                                        category: 'F&O',
                                      );
                                    },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF059669),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                      minimumSize: Size.zero,
                                    ),
                                    child: const Text('BUY FUT', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                                  ),
                                  const SizedBox(width: 6),
                                  ElevatedButton(
                                    onPressed: () {
                                      Navigator.of(ctx).pop();
                                      OrderPlacementTicketDialog.show(
                                        context,
                                        symbol: currentFut,
                                        side: 'SELL',
                                        ltp: currentFutPrice,
                                        lotSize: lot,
                                        category: 'F&O',
                                      );
                                    },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFFDC2626),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      minimumSize: Size.zero,
                                    ),
                                    child: const Text('SELL FUT', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Divider(height: 1, color: borderCol.withOpacity(0.5)),
                              const SizedBox(height: 8),
                              // Next Month Fut
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(nextFut, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: textMain)),
                                        Text('Far Month • LTP ₹${nextFutPrice.toStringAsFixed(2)}', style: TextStyle(fontSize: 11, color: textSub)),
                                      ],
                                    ),
                                  ),
                                  ElevatedButton(
                                    onPressed: () {
                                      Navigator.of(ctx).pop();
                                      OrderPlacementTicketDialog.show(
                                        context,
                                        symbol: nextFut,
                                        side: 'BUY',
                                        ltp: nextFutPrice,
                                        lotSize: lot,
                                        category: 'F&O',
                                      );
                                    },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF059669),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                      minimumSize: Size.zero,
                                    ),
                                    child: const Text('BUY FUT', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                                  ),
                                  const SizedBox(width: 6),
                                  ElevatedButton(
                                    onPressed: () {
                                      Navigator.of(ctx).pop();
                                      OrderPlacementTicketDialog.show(
                                        context,
                                        symbol: nextFut,
                                        side: 'SELL',
                                        ltp: nextFutPrice,
                                        lotSize: lot,
                                        category: 'F&O',
                                      );
                                    },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFFDC2626),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      minimumSize: Size.zero,
                                    ),
                                    child: const Text('SELL FUT', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        // TYPE 3: INDEX ETF (SPOT CASH EQUITY)
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: innerBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: borderCol),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        const Icon(Icons.account_balance_wallet_outlined, size: 15, color: Color(0xFF059669)),
                                        const SizedBox(width: 5),
                                        Text('3. $etfSymbol (Index ETF)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: textMain)),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text('Spot Equity Delivery • LTP ₹${etfPrice.toStringAsFixed(2)} • Zero Expiry Risk', style: TextStyle(fontSize: 11, color: textSub)),
                                  ],
                                ),
                              ),
                              ElevatedButton(
                                onPressed: () {
                                  Navigator.of(ctx).pop();
                                  OrderPlacementTicketDialog.show(
                                    context,
                                    symbol: etfSymbol,
                                    side: 'BUY',
                                    ltp: etfPrice,
                                    lotSize: 1,
                                    category: 'EQUITY',
                                  );
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF059669),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                  minimumSize: Size.zero,
                                ),
                                child: const Text('BUY ETF', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),

                        // Close button
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(color: borderCol),
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            child: Text('Close', style: TextStyle(color: textMain, fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _MiniSparklinePainter extends CustomPainter {
  final List<double> points;
  final Color color;

  const _MiniSparklinePainter({required this.points, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final path = Path();
    final fillPath = Path();

    for (int i = 0; i < points.length; i++) {
      final x = (i / (points.length - 1)) * size.width;
      final y = points[i] * size.height;
      if (i == 0) {
        path.moveTo(x, y);
        fillPath.moveTo(x, size.height);
        fillPath.lineTo(x, y);
      } else {
        path.lineTo(x, y);
        fillPath.lineTo(x, y);
      }
    }
    fillPath.lineTo(size.width, size.height);
    fillPath.close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [color.withOpacity(0.28), color.withOpacity(0.0)],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(fillPath, fillPaint);

    final strokePaint = Paint()
      ..color = color
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;
    canvas.drawPath(path, strokePaint);
  }

  @override
  bool shouldRepaint(covariant _MiniSparklinePainter oldDelegate) =>
      oldDelegate.points != points || oldDelegate.color != color;
}
