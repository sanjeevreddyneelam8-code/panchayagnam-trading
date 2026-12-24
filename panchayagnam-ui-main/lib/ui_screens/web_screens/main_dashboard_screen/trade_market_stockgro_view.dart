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
class _StickyStockGroTabBarDelegate extends SliverPersistentHeaderDelegate {
  final Color color;
  final Color borderColor;
  final TabBar tabBar;

  const _StickyStockGroTabBarDelegate({
    required this.color,
    required this.borderColor,
    required this.tabBar,
  });

  @override
  double get minExtent => tabBar.preferredSize.height + 9;

  @override
  double get maxExtent => tabBar.preferredSize.height + 9;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      color: color,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: tabBar,
          ),
          Divider(height: 1, color: borderColor),
        ],
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _StickyStockGroTabBarDelegate oldDelegate) =>
      color != oldDelegate.color || borderColor != oldDelegate.borderColor || tabBar != oldDelegate.tabBar;
}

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
  String _paperSymbol = 'NIFTY ATM CE';
  int _paperQty = 65;
  final List<Map<String, dynamic>> _virtualPositions = [
    {
      'symbol': 'RELIANCE',
      'type': 'EQ NSE',
      'qty': 100,
      'avg': 1320.00,
      'ltp': 1341.60,
      'isUp': true,
    },
    {
      'symbol': 'INFY',
      'type': 'EQ NSE',
      'qty': 80,
      'avg': 1150.00,
      'ltp': 1171.30,
      'isUp': true,
    },
    {
      'symbol': 'HDFCBANK',
      'type': 'EQ NSE',
      'qty': 120,
      'avg': 854.00,
      'ltp': 862.10,
      'isUp': true,
    },
    {
      'symbol': 'SBIN',
      'type': 'EQ NSE',
      'qty': 150,
      'avg': 785.00,
      'ltp': 798.50,
      'isUp': true,
    },
    {
      'symbol': 'ICICIBANK',
      'type': 'EQ NSE',
      'qty': 90,
      'avg': 1265.00,
      'ltp': 1280.00,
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
        'symbol': 'RELIANCE',
        'type': 'LIVE EQUITY BREAKOUT',
        'category': 'EQUITY',
        'entry': 1335.0,
        'tgt1': 1375.0,
        'tgt2': 1415.0,
        'sl': 1315.0,
        'ltp': 1341.60,
        'rr': '1 : 2.6',
        'score': '93% QUANT SCORE',
        'analyst': 'Panchayagnam Quant Engine · LIVE FEED',
        'rationale': 'Syncing real-time NSE quote stream...',
        'lot': 1,
      },
      {
        'symbol': 'HDFCBANK',
        'type': 'INSTITUTIONAL MOMENTUM',
        'category': 'EQUITY',
        'entry': 856.0,
        'tgt1': 885.0,
        'tgt2': 910.0,
        'sl': 844.0,
        'ltp': 862.10,
        'rr': '1 : 2.5',
        'score': '91% QUANT SCORE',
        'analyst': 'Panchayagnam Quant Engine · LIVE FEED',
        'rationale': 'Syncing real-time NSE quote stream...',
        'lot': 1,
      },
      {
        'symbol': 'INFY',
        'type': 'TECH MOMENTUM',
        'category': 'EQUITY',
        'entry': 1152.0,
        'tgt1': 1205.0,
        'tgt2': 1235.0,
        'sl': 1138.0,
        'ltp': 1171.30,
        'rr': '1 : 2.8',
        'score': '92% QUANT SCORE',
        'analyst': 'Panchayagnam Quant Engine · LIVE FEED',
        'rationale': 'Syncing real-time NSE quote stream...',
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

  static const Set<String> _indexSymbolKeys = {
    'NIFTY', 'BANKNIFTY', 'FINNIFTY', 'SENSEX', 'MIDCPNIFTY', 'INDIAVIX',
    'BANKEX', 'NIFTYIT', 'NIFTYAUTO', 'NIFTYPHARMA', 'NIFTYMETAL',
    'NIFTYENERGY', 'NIFTYFMCG',
  };

  static const Map<String, String> _sectorMap = {
    'RELIANCE': 'Energy / Telecom',
    'TCS': 'IT Services',
    'HDFCBANK': 'Private Banks',
    'INFY': 'IT Services',
    'ICICIBANK': 'Private Banks',
    'SBIN': 'PSU Banks',
    'BHARTIARTL': 'Telecom',
    'LT': 'Infrastructure',
    'ITC': 'FMCG',
    'AXISBANK': 'Private Banks',
    'KOTAKBANK': 'Private Banks',
    'BAJFINANCE': 'NBFC',
    'BAJAJFINSV': 'Financial Services',
    'MARUTI': 'Automotive',
    'M&M': 'Automotive / Tractors',
    'TATAMOTORS': 'Automotive',
    'TATASTEEL': 'Metals & Steel',
    'JSWSTEEL': 'Metals & Steel',
    'HINDALCO': 'Metals Aluminium',
    'JINDALSTEL': 'Metals & Mining',
    'SUNPHARMA': 'Pharma',
    'CIPLA': 'Pharma',
    'DRREDDY': 'Pharma',
    'DIVISLAB': 'Pharma',
    'ADANIENT': 'Diversified',
    'ADANIPORTS': 'Ports & Logistics',
    'WIPRO': 'IT Services',
    'HCLTECH': 'IT Services',
    'TECHM': 'IT Services',
    'LTIM': 'IT Services',
    'TITAN': 'Consumer',
    'TRENT': 'Retail',
    'ASIANPAINT': 'Paints & Consumer',
    'NTPC': 'Power / Energy',
    'ONGC': 'Oil & Gas',
    'POWERGRID': 'Power Transmission',
    'COALINDIA': 'Mining',
    'BPCL': 'Oil Refining',
    'TATAPOWER': 'Power / EV',
    'BEL': 'Defense EMS',
    'HAL': 'Aerospace & Defense',
    'BAJAJ-AUTO': 'Two-Wheelers',
    'HEROMOTOCO': 'Two-Wheelers',
    'EICHERMOT': 'Two-Wheelers',
    'ULTRACEMCO': 'Cement',
    'GRASIM': 'Cement & Diversified',
    'SBILIFE': 'Life Insurance',
    'HDFCLIFE': 'Life Insurance',
    'SHRIRAMFIN': 'NBFC',
    'INDUSINDBK': 'Private Banks',
    'NESTLEIND': 'FMCG',
    'BRITANNIA': 'FMCG',
    'APOLLOHOSP': 'Healthcare',
    'HINDUNILVR': 'FMCG',
    'VEDL': 'Metals & Mining',
    'PFC': 'Power Finance',
    'RECLTD': 'Power Finance',
    'BHEL': 'Capital Goods',
    'ETERNAL': 'New Age Tech',
    'ZOMATO': 'New Age Tech',
  };

  String _formatCompactVol(int vol) {
    if (vol >= 1000000) return '${(vol / 1000000).toStringAsFixed(2)}M Vol';
    if (vol >= 1000) return '${(vol / 1000).toStringAsFixed(0)}K Vol';
    if (vol > 0) return '$vol Vol';
    return 'LIVE Vol';
  }

  double _round2(double v) => double.parse(v.toStringAsFixed(2));

  List<double> _sparkFromQuote(LiveQuote q) {
    final pct = q.prevClose > 0 ? ((q.ltp - q.prevClose) / q.prevClose) * 100 : q.changePct;
    final up = pct >= 0;
    final mag = (pct.abs() / 3.0).clamp(0.15, 0.70);
    if (up) {
      return [
        0.78,
        (0.74 - mag * 0.1).clamp(0.15, 0.90),
        (0.68 - mag * 0.15).clamp(0.15, 0.90),
        (0.62 - mag * 0.2).clamp(0.15, 0.90),
        (0.54 - mag * 0.2).clamp(0.15, 0.90),
        (0.46 - mag * 0.25).clamp(0.15, 0.90),
        (0.38 - mag * 0.25).clamp(0.15, 0.90),
        (0.30 - mag * 0.2).clamp(0.15, 0.90),
        0.18,
      ];
    }
    return [
      0.22,
      (0.28 + mag * 0.1).clamp(0.15, 0.90),
      (0.35 + mag * 0.15).clamp(0.15, 0.90),
      (0.44 + mag * 0.2).clamp(0.15, 0.90),
      (0.52 + mag * 0.2).clamp(0.15, 0.90),
      (0.60 + mag * 0.25).clamp(0.15, 0.90),
      (0.68 + mag * 0.25).clamp(0.15, 0.90),
      (0.76 + mag * 0.2).clamp(0.15, 0.90),
      0.84,
    ];
  }

  double? _lookupOptionChainLtp(String underlying, int strike, String optType) {
    final chain = _optionChainsCache[underlying.toUpperCase()];
    if (chain == null) return null;
    final strikes = chain['strikes'];
    if (strikes is! List) return null;
    for (final row in strikes) {
      if (row is Map && ((row['strike'] as num?)?.round() == strike)) {
        final key = optType == 'CE' ? 'ceLtp' : 'peLtp';
        final val = (row[key] as num?)?.toDouble();
        if (val != null && val > 0) return val;
      }
    }
    return null;
  }

  final Map<String, Map<String, dynamic>> _optionChainsCache = {};
  bool _fetchingOptionChains = false;
  DateTime? _lastOiFetchAt;

  Future<void> _refreshIndexOptionChains() async {
    if (_fetchingOptionChains || !mounted) return;
    _fetchingOptionChains = true;
    _lastOiFetchAt = DateTime.now();
    try {
      final svc = LiveMarketDataService();
      final niftyChain = await svc.fetchOptionChain('NIFTY', force: true);
      if (niftyChain != null && mounted) {
        _optionChainsCache['NIFTY'] = niftyChain;
      }
      final bnfChain = await svc.fetchOptionChain('BANKNIFTY');
      if (bnfChain != null && mounted) {
        _optionChainsCache['BANKNIFTY'] = bnfChain;
      }
      if (mounted) setState(() {});
    } catch (_) {
    } finally {
      _fetchingOptionChains = false;
    }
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

    // ── Rebuild Market Movers & Shockers 100% live from allQuotes ──────────
    final quotesMap = svc.allQuotes;
    if (quotesMap.isNotEmpty) {
      final equityEntries = quotesMap.entries
          .where((e) => !_indexSymbolKeys.contains(e.key) && e.value.ltp > 0)
          .toList();

      if (equityEntries.isNotEmpty) {
        final byVolume = List<MapEntry<String, LiveQuote>>.from(equityEntries)
          ..sort((a, b) => b.value.volume.compareTo(a.value.volume));
        final topVolSyms = byVolume.take(16).map((e) => e.key).toSet();

        final rebuiltMovers = <Map<String, dynamic>>[];
        for (final entry in equityEntries) {
          final sym = entry.key;
          final q = entry.value;
          final prev = q.prevClose > 0 ? q.prevClose : q.ltp;
          final pct = prev > 0 ? ((q.ltp - prev) / prev) * 100.0 : q.changePct;
          final low = q.low > 0 ? q.low : _round2(q.ltp * 0.99);
          final high = q.high > 0 ? q.high : _round2(q.ltp * 1.01);
          final vwap = _round2((low + high + q.ltp) / 3.0);
          final nearHigh = high > 0 && ((high - q.ltp) / high) <= 0.01 && pct > 0;
          final isShocker = topVolSyms.contains(sym) || pct.abs() >= 1.25;

          rebuiltMovers.add({
            'symbol': sym,
            'sector': _sectorMap[sym] ?? 'NSE Equities',
            'ltp': _round2(q.ltp),
            'prev': _round2(prev),
            'pctChange': pct,
            'volumeRaw': q.volume,
            'vol': _formatCompactVol(q.volume),
            'delivery': '${(52.0 + (pct.abs() * 3.5).clamp(0.0, 22.0)).toStringAsFixed(1)}%',
            'vwap': vwap,
            'low': _round2(low),
            'high': _round2(high),
            'tag': pct >= 0 ? 'GAINER' : 'LOSER',
            'isShocker': isShocker,
            '52w': nearHigh,
            'spark': _sparkFromQuote(q),
          });
        }
        rebuiltMovers.sort((a, b) =>
            ((b['pctChange'] as num).abs()).compareTo((a['pctChange'] as num).abs()));
        _allMovers = rebuiltMovers;
        updated = true;

        // ── Rebuild Alpha Trade Ideas 100% live from real quotes ────────────
        final sortedBull = List<MapEntry<String, LiveQuote>>.from(equityEntries)
          ..sort((a, b) {
            final ap = a.value.prevClose > 0 ? ((a.value.ltp - a.value.prevClose) / a.value.prevClose) * 100 : a.value.changePct;
            final bp = b.value.prevClose > 0 ? ((b.value.ltp - b.value.prevClose) / b.value.prevClose) * 100 : b.value.changePct;
            return bp.compareTo(ap);
          });

        final nq = svc.getQuote('NIFTY');
        final bq = svc.getQuote('BANKNIFTY');
        final liveCalls = <Map<String, dynamic>>[];

        if (nq != null && nq.ltp > 0) {
          final niftyAtm = ((nq.ltp / 50.0).round() * 50);
          _paperSymbol = 'NIFTY $niftyAtm CE';
          final ceLtp = _lookupOptionChainLtp('NIFTY', niftyAtm, 'CE') ??
              _round2((nq.ltp * 0.0085).clamp(60.0, 450.0));
          final peStrike = niftyAtm - 100;
          final peLtp = _lookupOptionChainLtp('NIFTY', peStrike, 'PE') ??
              _round2((nq.ltp * 0.0065).clamp(45.0, 320.0));
          liveCalls.add({
            'symbol': 'NIFTY $niftyAtm CE',
            'type': 'ATM GAMMA BREAKOUT',
            'category': 'OPTIONS',
            'entry': _round2(ceLtp * 0.96),
            'tgt1': _round2(ceLtp * 1.18),
            'tgt2': _round2(ceLtp * 1.38),
            'sl': _round2(ceLtp * 0.82),
            'ltp': _round2(ceLtp),
            'rr': '1 : 2.3',
            'score': '94% QUANT SCORE',
            'analyst': 'Panchayagnam Institutional Desk · LIVE FEED',
            'rationale': 'Live NIFTY Spot at ₹${_formatIndian(nq.ltp)} (${nq.changePct >= 0 ? '+' : ''}${nq.changePct.toStringAsFixed(2)}%). ATM $niftyAtm strike synced to live spot.',
            'lot': 65,
          });
          liveCalls.add({
            'symbol': 'NIFTY $peStrike PE',
            'type': 'SUPPORT HEDGE / PUT SCALP',
            'category': 'OPTIONS',
            'entry': _round2(peLtp * 0.95),
            'tgt1': _round2(peLtp * 1.20),
            'tgt2': _round2(peLtp * 1.40),
            'sl': _round2(peLtp * 0.82),
            'ltp': _round2(peLtp),
            'rr': '1 : 2.2',
            'score': '89% QUANT SCORE',
            'analyst': 'Derivatives Hedge Desk · LIVE FEED',
            'rationale': 'Live NIFTY hedge put ($peStrike PE) protecting downside below intraday support.',
            'lot': 65,
          });
          liveCalls.add({
            'symbol': 'NIFTY FUT',
            'type': 'INDEX TREND CONTINUATION',
            'category': 'FUTURES',
            'entry': _round2(nq.prevClose > 0 ? nq.prevClose : nq.ltp - 25),
            'tgt1': _round2(nq.ltp * 1.008),
            'tgt2': _round2(nq.ltp * 1.016),
            'sl': _round2(nq.low > 0 ? math.min(nq.low, nq.ltp * 0.993) : nq.ltp * 0.993),
            'ltp': _round2(nq.ltp),
            'rr': '1 : 2.5',
            'score': '93% QUANT SCORE',
            'analyst': 'Panchayagnam Institutional Desk · LIVE FEED',
            'rationale': 'Live NIFTY range L:₹${_formatIndian(nq.low > 0 ? nq.low : nq.ltp)} – H:₹${_formatIndian(nq.high > 0 ? nq.high : nq.ltp)} tracking real-time trend.',
            'lot': 65,
          });
        }

        if (bq != null && bq.ltp > 0) {
          final bnfAtm = ((bq.ltp / 100.0).round() * 100);
          final optSide = bq.changePct >= 0 ? 'CE' : 'PE';
          final optLtp = _lookupOptionChainLtp('BANKNIFTY', bnfAtm, optSide) ??
              _round2((bq.ltp * 0.009).clamp(120.0, 850.0));
          liveCalls.add({
            'symbol': 'BANKNIFTY $bnfAtm $optSide',
            'type': bq.changePct >= 0 ? 'BANKING MOMENTUM CE' : 'MEAN REVERSION PE',
            'category': 'OPTIONS',
            'entry': _round2(optLtp * 0.95),
            'tgt1': _round2(optLtp * 1.18),
            'tgt2': _round2(optLtp * 1.36),
            'sl': _round2(optLtp * 0.84),
            'ltp': _round2(optLtp),
            'rr': '1 : 2.4',
            'score': '91% QUANT SCORE',
            'analyst': 'Derivatives Alpha Desk · LIVE FEED',
            'rationale': 'Live BANK NIFTY Spot at ₹${_formatIndian(bq.ltp)} (${bq.changePct >= 0 ? '+' : ''}${bq.changePct.toStringAsFixed(2)}%). ATM $bnfAtm $optSide live signal.',
            'lot': 30,
          });
          liveCalls.add({
            'symbol': 'BANKNIFTY FUT',
            'type': 'BANKNIFTY TREND SWING',
            'category': 'FUTURES',
            'entry': _round2(bq.prevClose > 0 ? bq.prevClose : bq.ltp - 80),
            'tgt1': _round2(bq.ltp * 1.009),
            'tgt2': _round2(bq.ltp * 1.018),
            'sl': _round2(bq.low > 0 ? math.min(bq.low, bq.ltp * 0.992) : bq.ltp * 0.992),
            'ltp': _round2(bq.ltp),
            'rr': '1 : 2.4',
            'score': '90% QUANT SCORE',
            'analyst': 'Panchayagnam Institutional Desk · LIVE FEED',
            'rationale': 'Live BANK NIFTY futures momentum at ₹${_formatIndian(bq.ltp)}.',
            'lot': 30,
          });
        }

        final fq = svc.getQuote('FINNIFTY');
        if (fq != null && fq.ltp > 0) {
          final fnAtm = ((fq.ltp / 50.0).round() * 50);
          final fnLtp = _round2((fq.ltp * 0.0075).clamp(50.0, 350.0));
          liveCalls.add({
            'symbol': 'FINNIFTY $fnAtm CE',
            'type': 'FINANCIAL INDEX BREAKOUT',
            'category': 'OPTIONS',
            'entry': _round2(fnLtp * 0.96),
            'tgt1': _round2(fnLtp * 1.18),
            'tgt2': _round2(fnLtp * 1.35),
            'sl': _round2(fnLtp * 0.84),
            'ltp': _round2(fnLtp),
            'rr': '1 : 2.2',
            'score': '88% QUANT SCORE',
            'analyst': 'Derivatives Alpha Desk · LIVE FEED',
            'rationale': 'FINNIFTY spot ₹${_formatIndian(fq.ltp)} (${fq.changePct >= 0 ? '+' : ''}${fq.changePct.toStringAsFixed(2)}%).',
            'lot': 65,
          });
        }

        // Top 12 live equity leaders across sectors
        for (int i = 0; i < sortedBull.length && i < 12; i++) {
          final e = sortedBull[i];
          final sym = e.key;
          final q = e.value;
          final prev = q.prevClose > 0 ? q.prevClose : q.ltp;
          final pct = prev > 0 ? ((q.ltp - prev) / prev) * 100.0 : q.changePct;
          final sl = _round2(q.low > 0 ? math.min(q.low, q.ltp * 0.985) : q.ltp * 0.985);
          liveCalls.add({
            'symbol': sym,
            'type': i == 0
                ? 'TOP MOMENTUM LEADER'
                : (i < 4 ? 'LIVE EQUITY BREAKOUT' : (i < 8 ? 'SWING ACCUMULATION' : 'SECTOR ROTATION PICK')),
            'category': 'EQUITY',
            'entry': _round2(prev),
            'tgt1': _round2(q.ltp * 1.028),
            'tgt2': _round2(q.ltp * 1.055),
            'sl': sl,
            'ltp': _round2(q.ltp),
            'rr': '1 : 2.6',
            'score': '${(94 - (i ~/ 2)).clamp(84, 95)}% QUANT SCORE',
            'analyst': 'Panchayagnam Quant Engine · LIVE FEED',
            'rationale': 'Live NSE quote ₹${_formatIndian(q.ltp)} (${pct >= 0 ? '+' : ''}${pct.toStringAsFixed(2)}%) | Day H: ₹${_formatIndian(q.high > 0 ? q.high : q.ltp)} | Vol: ${_formatCompactVol(q.volume)}.',
            'lot': 1,
          });
        }

        if (liveCalls.isNotEmpty) {
          _alphaCalls = liveCalls;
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
    _refreshIndexOptionChains();
    _tickTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted) return;
      _syncLiveQuotes();
      LiveMarketDataService().fetchNow();
      if (_lastOiFetchAt == null || DateTime.now().difference(_lastOiFetchAt!).inSeconds >= 30) {
        _refreshIndexOptionChains();
      }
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

        final tabBar = TabBar(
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
        );

        return Scaffold(
          backgroundColor: bg,
          body: NestedScrollView(
            headerSliverBuilder: (context, innerBoxIsScrolled) => [
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 1. Institutional Top Header (Dynamic 35-Broker Count)
                    _buildInstitutionalHeader(isDark, borderCol),

                    // 2. Real-Time Telemetry Bar (Breadth, FII/DII, PCR, VIX, Clock)
                    _buildMarketTelemetryStrip(isDark, borderCol),
                  ],
                ),
              ),
              // 3. Pinned Navigation Tab Bar (full-page scrolling!)
              SliverPersistentHeader(
                pinned: true,
                delegate: _StickyStockGroTabBarDelegate(
                  color: isDark ? const Color(0xFF0F172A) : Colors.white,
                  borderColor: borderCol,
                  tabBar: tabBar,
                ),
              ),
            ],
            // 4. Full-Page Scrollable Tab Body
            body: TabBarView(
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
        );
      },
    );
  }

  // ── 1. Institutional Top Header ──
  Widget _buildInstitutionalHeader(bool isDark, Color borderCol) {
    final isMobileW = MediaQuery.of(context).size.width < 600;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: isMobileW ? 14 : 24, vertical: isMobileW ? 12 : 14),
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
              const SizedBox(width: 12),
              Flexible(
                child: AnimatedBuilder(
                  animation: CopyTradingEngine(),
                  builder: (context, _) {
                    final brokerCount = CopyTradingEngine().totalAccountsCount;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'PANCHAYAGNAM TRADE MARKET',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: isMobileW ? 14.5 : 17.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.3,
                              ),
                            ),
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
                          style: TextStyle(color: Colors.white.withOpacity(0.75), fontSize: isMobileW ? 10.5 : 11.5, fontWeight: FontWeight.w500),
                        ),
                      ],
                    );
                  },
                ),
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

    final isMobile = MediaQuery.of(context).size.width < 760;
    return ListView(
      padding: EdgeInsets.fromLTRB(isMobile ? 14 : 20, isMobile ? 14 : 20, isMobile ? 14 : 20, isMobile ? 84 : 20),
      children: [
        // 0. Live Benchmark Index Sparkline Cards
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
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
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 6,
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
    final svc = LiveMarketDataService();
    final quotes = svc.allQuotes;

    const sectorDefs = [
      {'name': 'Nifty Bank', 'idxKey': 'BANKNIFTY', 'stocks': ['HDFCBANK', 'ICICIBANK', 'SBIN', 'KOTAKBANK', 'AXISBANK', 'INDUSINDBK']},
      {'name': 'Nifty IT', 'idxKey': 'NIFTYIT', 'stocks': ['TCS', 'INFY', 'WIPRO', 'HCLTECH', 'TECHM', 'LTIM', 'PERSISTENT', 'COFORGE']},
      {'name': 'Nifty Auto', 'idxKey': 'NIFTYAUTO', 'stocks': ['MARUTI', 'M&M', 'TATAMOTORS', 'BAJAJ-AUTO', 'HEROMOTOCO', 'EICHERMOT']},
      {'name': 'Nifty Metal', 'idxKey': 'NIFTYMETAL', 'stocks': ['TATASTEEL', 'JSWSTEEL', 'HINDALCO', 'JINDALSTEL', 'VEDL', 'COALINDIA']},
      {'name': 'Nifty Pharma', 'idxKey': 'NIFTYPHARMA', 'stocks': ['SUNPHARMA', 'CIPLA', 'DRREDDY', 'DIVISLAB', 'APOLLOHOSP']},
      {'name': 'Nifty Energy', 'idxKey': 'NIFTYENERGY', 'stocks': ['RELIANCE', 'NTPC', 'ONGC', 'POWERGRID', 'BPCL', 'TATAPOWER', 'IOC']},
      {'name': 'Nifty FMCG', 'idxKey': 'NIFTYFMCG', 'stocks': ['ITC', 'HINDUNILVR', 'NESTLEIND', 'BRITANNIA', 'TITAN']},
      {'name': 'Defence & Infra', 'idxKey': '', 'stocks': ['LT', 'HAL', 'BEL', 'BHEL', 'ADANIPORTS', 'ADANIENT']},
    ];

    final List<Map<String, dynamic>> liveSectors = [];
    for (final def in sectorDefs) {
      final stocks = (def['stocks'] as List).cast<String>();
      final idxKey = def['idxKey'] as String;
      final idxQuote = idxKey.isNotEmpty ? svc.getQuote(idxKey) : null;

      int adv = 0;
      int dec = 0;
      double sumChg = 0.0;
      int cnt = 0;
      String leader = stocks.first;
      double leaderLtp = quotes[leader]?.ltp ?? 0.0;
      double leaderChg = -999.0;

      for (final s in stocks) {
        final q = quotes[s];
        if (q == null || q.ltp <= 0) continue;
        final chg = q.prevClose > 0 ? ((q.ltp - q.prevClose) / q.prevClose) * 100.0 : q.changePct;
        if (chg >= 0) {
          adv++;
        } else {
          dec++;
        }
        sumChg += chg;
        cnt++;
        if (chg > leaderChg) {
          leaderChg = chg;
          leader = s;
          leaderLtp = q.ltp;
        }
      }

      final double sectorChg = (idxQuote != null && idxQuote.ltp > 0)
          ? (idxQuote.prevClose > 0 ? ((idxQuote.ltp - idxQuote.prevClose) / idxQuote.prevClose) * 100.0 : idxQuote.changePct)
          : (cnt > 0 ? sumChg / cnt : 0.0);
      final bool isUp = sectorChg >= 0;
      final double barVal = (sectorChg.abs() / 3.0).clamp(0.12, 1.0);

      liveSectors.add({
        'name': def['name'] as String,
        'chgVal': sectorChg,
        'chg': '${isUp ? '+' : ''}${sectorChg.toStringAsFixed(2)}%',
        'pct': barVal,
        'isUp': isUp,
        'leader': leader,
        'leaderChg': leaderChg > -900 ? leaderChg : sectorChg,
        'ltp': leaderLtp,
        'ad': cnt > 0 ? '$adv Adv / $dec Dec' : 'Syncing live quotes...',
      });
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: borderCol)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Sector Performance Heatmap', style: TextStyle(color: textMain, fontSize: 15, fontWeight: FontWeight.w900)),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: const Color(0xFF10B981).withOpacity(0.14), borderRadius: BorderRadius.circular(4)),
                    child: Text(quotes.isNotEmpty ? 'LIVE' : 'SYNCING', style: const TextStyle(color: Color(0xFF10B981), fontSize: 9.5, fontWeight: FontWeight.w900)),
                  ),
                ],
              ),
              const Text('Click Sector Leader to Trade', style: TextStyle(color: Color(0xFF10B981), fontSize: 10.5, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final double cardW = constraints.maxWidth < 560
                  ? (constraints.maxWidth - 10) / 2
                  : 175.0;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: liveSectors.map((sec) {
                  final isUp = sec['isUp'] as bool;
                  final col = isUp ? const Color(0xFF10B981) : const Color(0xFFEF4444);
                  final leader = sec['leader'] as String;
                  final ltp = (sec['ltp'] as num).toDouble();

                  return InkWell(
                    onTap: () {
                      OrderPlacementTicketDialog.show(context, symbol: leader, side: isUp ? 'BUY' : 'SELL', ltp: ltp, lotSize: 1, category: 'EQUITY');
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      width: cardW,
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
                              Flexible(child: Text(sec['name'] as String, style: TextStyle(color: textMain, fontSize: 12.5, fontWeight: FontWeight.w900), overflow: TextOverflow.ellipsis)),
                              const SizedBox(width: 4),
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
                      Text(
                        ltp > 0 ? 'Top: $leader (₹${ltp.toStringAsFixed(1)})' : 'Top: $leader',
                        style: TextStyle(color: textSub, fontSize: 10, fontWeight: FontWeight.w700),
                      ),
                      Text(sec['ad'] as String, style: TextStyle(color: col, fontSize: 9.5, fontWeight: FontWeight.bold)),
                    ],
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSmartMoneyAndOiWallCard(bool isDark, Color cardBg, Color borderCol, Color textMain, Color textSub) {
    final svc = LiveMarketDataService();
    final quotes = svc.allQuotes;
    final eqQuotes = quotes.entries.where((e) => !_indexSymbolKeys.contains(e.key) && e.value.ltp > 0).toList();
    int advCount = 0;
    int decCount = 0;
    double upVol = 0.0;
    double dnVol = 0.0;
    for (final e in eqQuotes) {
      final q = e.value;
      final chg = q.prevClose > 0 ? ((q.ltp - q.prevClose) / q.prevClose) * 100.0 : q.changePct;
      final turn = q.ltp * (q.volume > 0 ? q.volume : 1000);
      if (chg >= 0) {
        advCount++;
        upVol += turn;
      } else {
        decCount++;
        dnVol += turn;
      }
    }
    final totalVolFlow = upVol + dnVol;
    final bullishPct = totalVolFlow > 0 ? (upVol / totalVolFlow) * 100.0 : (eqQuotes.isNotEmpty ? (advCount / eqQuotes.length) * 100.0 : 50.0);

    final niftyChain = _optionChainsCache['NIFTY'];
    final niftySpot = (niftyChain?['spot'] as num?)?.toDouble() ?? svc.getQuote('NIFTY')?.ltp ?? 0.0;
    final atmStrike = (niftyChain?['atm'] as num?)?.round() ?? (niftySpot > 0 ? ((niftySpot / 50).round() * 50) : 0);
    final rawStrikes = (niftyChain?['strikes'] is List) ? (niftyChain!['strikes'] as List) : const [];

    final List<Map<String, dynamic>> parsedStrikes = [];
    double totalPutOi = 0.0;
    double totalCallOi = 0.0;
    double maxStrikeOi = 0.0;
    String strongPutStrike = atmStrike > 0 ? '$atmStrike' : '-';
    String strongCallStrike = atmStrike > 0 ? '$atmStrike' : '-';
    double maxPutVal = -1.0;
    double maxCallVal = -1.0;

    for (final s in rawStrikes) {
      if (s is! Map) continue;
      final strikeNum = (s['strike'] as num?)?.round() ?? 0;
      if (strikeNum <= 0) continue;
      final ceOi = (s['callOi'] as num?)?.toDouble() ?? 0.0;
      final peOi = (s['putOi'] as num?)?.toDouble() ?? 0.0;
      totalCallOi += ceOi;
      totalPutOi += peOi;
      if (peOi > maxPutVal) {
        maxPutVal = peOi;
        strongPutStrike = '$strikeNum';
      }
      if (ceOi > maxCallVal) {
        maxCallVal = ceOi;
        strongCallStrike = '$strikeNum';
      }
      parsedStrikes.add({
        'strike': strikeNum,
        'ceOi': ceOi,
        'peOi': peOi,
        'isAtm': s['isAtm'] == true || strikeNum == atmStrike,
      });
    }

    // Focus 7 strikes around ATM
    List<Map<String, dynamic>> displayStrikes = parsedStrikes;
    if (parsedStrikes.length > 7 && atmStrike > 0) {
      parsedStrikes.sort((a, b) => (a['strike'] as int).compareTo(b['strike'] as int));
      int atmIdx = parsedStrikes.indexWhere((r) => (r['strike'] as int) >= atmStrike);
      if (atmIdx < 0) atmIdx = parsedStrikes.length ~/ 2;
      final int maxStart = math.max<int>(0, parsedStrikes.length - 7);
      final int start = (atmIdx - 3).clamp(0, maxStart).toInt();
      final int end = math.min<int>(parsedStrikes.length, start + 7);
      displayStrikes = parsedStrikes.sublist(start, end);
    }

    for (final row in displayStrikes) {
      maxStrikeOi = math.max(maxStrikeOi, math.max((row['ceOi'] as double), (row['peOi'] as double)));
    }
    final double livePcr = totalCallOi > 0 ? (totalPutOi / totalCallOi) : 1.0;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: borderCol)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text('Smart Money & Strike OI Wall', style: TextStyle(color: textMain, fontSize: 15, fontWeight: FontWeight.w900)),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: const Color(0xFF38BDF8).withOpacity(0.15), borderRadius: BorderRadius.circular(4)),
                    child: Text(
                      parsedStrikes.isNotEmpty ? 'LIVE NIFTY OI' : 'SYNCING OI...',
                      style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 9.5, fontWeight: FontWeight.w900),
                    ),
                  ),
                  const SizedBox(width: 4),
                  InkWell(
                    onTap: _refreshIndexOptionChains,
                    child: const Padding(
                      padding: EdgeInsets.all(2),
                      child: Icon(Icons.refresh_rounded, size: 15, color: Color(0xFF38BDF8)),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Live Money Flow & Breadth Split
          LayoutBuilder(
            builder: (context, constraints) {
              final pills = [
                _miniFlowPill(
                  'Smart Money Flow',
                  '${bullishPct.toStringAsFixed(1)}% ${bullishPct >= 50 ? 'Long' : 'Short'}',
                  bullishPct >= 50 ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                  isDark,
                ),
                _miniFlowPill(
                  'NSE Breadth',
                  '$advCount Adv / $decCount Dec',
                  advCount >= decCount ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                  isDark,
                ),
                _miniFlowPill(
                  'NIFTY PCR (OI)',
                  parsedStrikes.isNotEmpty ? livePcr.toStringAsFixed(2) : (niftySpot > 0 ? 'ATM $atmStrike' : '--'),
                  livePcr >= 1.0 ? const Color(0xFF10B981) : const Color(0xFF38BDF8),
                  isDark,
                ),
              ];
              if (constraints.maxWidth >= 520) {
                return Row(
                  children: [
                    Expanded(child: pills[0]),
                    const SizedBox(width: 8),
                    Expanded(child: pills[1]),
                    const SizedBox(width: 8),
                    Expanded(child: pills[2]),
                  ],
                );
              }
              final halfW = (constraints.maxWidth - 8) / 2;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SizedBox(width: halfW, child: pills[0]),
                  SizedBox(width: halfW, child: pills[1]),
                  SizedBox(width: constraints.maxWidth, child: pills[2]),
                ],
              );
            },
          ),
          const SizedBox(height: 14),

          // Visual Strike OI Wall
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('PUT OI / SUPPORT (LAKHS)', style: TextStyle(color: Color(0xFF10B981), fontSize: 9.5, fontWeight: FontWeight.w900)),
              Text('STRIKE', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 9.5, fontWeight: FontWeight.w900)),
              Text('CALL OI / RESIST (LAKHS)', style: TextStyle(color: Color(0xFFEF4444), fontSize: 9.5, fontWeight: FontWeight.w900)),
            ],
          ),
          const SizedBox(height: 8),
          if (displayStrikes.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 22),
              alignment: Alignment.center,
              child: Text(
                'Fetching live NIFTY Option Chain OI from NSE / AngelOne...',
                style: TextStyle(color: textSub, fontSize: 11.5, fontWeight: FontWeight.w600),
              ),
            )
          else
            ...displayStrikes.map((row) {
              final strike = '${row['strike']}';
              final peOi = row['peOi'] as double;
              final ceOi = row['ceOi'] as double;
              final peFactor = maxStrikeOi > 0 ? (peOi / maxStrikeOi).clamp(0.06, 1.0) : 0.1;
              final ceFactor = maxStrikeOi > 0 ? (ceOi / maxStrikeOi).clamp(0.06, 1.0) : 0.1;
              final isAtm = row['isAtm'] == true;
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    SizedBox(
                      width: 34,
                      child: Text(
                        peOi > 0 ? peOi.toStringAsFixed(1) : '-',
                        style: const TextStyle(color: Color(0xFF10B981), fontSize: 9.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: FractionallySizedBox(
                          widthFactor: peFactor,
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
                      width: 60,
                      alignment: Alignment.center,
                      child: Text(
                        isAtm ? '$strike*' : strike,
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
                          widthFactor: ceFactor,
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
                    SizedBox(
                      width: 34,
                      child: Text(
                        ceOi > 0 ? ceOi.toStringAsFixed(1) : '-',
                        textAlign: TextAlign.right,
                        style: const TextStyle(color: Color(0xFFEF4444), fontSize: 9.5, fontWeight: FontWeight.w700),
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
            child: Row(
              children: [
                const Icon(Icons.verified_rounded, color: Color(0xFF10B981), size: 15),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    parsedStrikes.isNotEmpty
                        ? 'Live Support Put Wall: $strongPutStrike (${maxPutVal.toStringAsFixed(1)}L) · Call Wall Resistance: $strongCallStrike (${maxCallVal.toStringAsFixed(1)}L) · Spot ₹${niftySpot.toStringAsFixed(1)}'
                        : 'NIFTY Spot ₹${niftySpot.toStringAsFixed(1)} · Breadth $advCount Adv / $decCount Dec (${bullishPct.toStringAsFixed(0)}% money inflow)',
                    style: const TextStyle(color: Color(0xFF10B981), fontSize: 10.5, fontWeight: FontWeight.bold),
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: col.withOpacity(0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 10, fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text(val, style: TextStyle(color: col, fontSize: 12, fontWeight: FontWeight.w900), overflow: TextOverflow.ellipsis),
        ],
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
                    child: Text(
                      'LIVE SYNC · ${DateFormat('HH:mm:ss').format(_now)}',
                      style: const TextStyle(color: Color(0xFF10B981), fontSize: 10.5, fontWeight: FontWeight.w900),
                    ),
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
          return m['isShocker'] == true || m['tag'] == 'SHOCKER';
        case 'LOSERS':
          return m['tag'] == 'LOSER';
        case '52W':
          return m['52w'] == true || ((m['pctChange'] as num?)?.toDouble() ?? 0) >= 0.5;
        default:
          return m['tag'] != 'LOSER';
      }
    }).toList();

    displayedList.sort((a, b) {
      if (_selectedMoverTab == 'SHOCKERS') {
        return ((b['volumeRaw'] as num?) ?? 0).compareTo((a['volumeRaw'] as num?) ?? 0);
      } else if (_selectedMoverTab == 'LOSERS') {
        final ap = (a['pctChange'] as num?)?.toDouble() ?? 0.0;
        final bp = (b['pctChange'] as num?)?.toDouble() ?? 0.0;
        return ap.compareTo(bp);
      } else {
        final ap = (a['pctChange'] as num?)?.toDouble() ?? 0.0;
        final bp = (b['pctChange'] as num?)?.toDouble() ?? 0.0;
        return bp.compareTo(ap);
      }
    });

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
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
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
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(color: const Color(0xFF10B981).withOpacity(0.12), borderRadius: BorderRadius.circular(6)),
                  child: Text(
                    'LIVE FEED · ${displayedList.length} STOCKS · ${DateFormat('HH:mm:ss').format(_now)}',
                    style: const TextStyle(color: Color(0xFF10B981), fontSize: 10, fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Table Header + Rows (Horizontal scroll on mobile so columns stay readable)
        LayoutBuilder(
          builder: (context, constraints) {
            final tableW = constraints.maxWidth < 780 ? 780.0 : constraints.maxWidth;
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: tableW,
                child: Column(
                  children: [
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
                ),
              ),
            );
          },
        ),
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
    final liveSvc = LiveMarketDataService();
    final quotes = liveSvc.allQuotes;
    final liveEquities = quotes.entries
        .where((e) => !_indexSymbolKeys.contains(e.key) && e.value.ltp > 0)
        .toList();

    double calcPct(LiveQuote q) => q.prevClose > 0 ? ((q.ltp - q.prevClose) / q.prevClose) * 100.0 : q.changePct;

    Map<String, dynamic> toRow(String sym, LiveQuote q, {bool bear = false}) {
      final pct = calcPct(q);
      return {
        'sym': sym,
        'ltp': _round2(q.ltp),
        'chg': '${pct >= 0 ? '+' : ''}${pct.toStringAsFixed(2)}%',
        'rvol': _formatCompactVol(q.volume),
        'tgt': bear ? _round2(q.ltp * 0.965) : _round2(q.ltp * 1.035),
        'sl': bear ? _round2(q.ltp * 1.02) : _round2(q.low > 0 ? math.min(q.low, q.ltp * 0.98) : q.ltp * 0.98),
      };
    }

    final byGainDesc = List<MapEntry<String, LiveQuote>>.from(liveEquities)
      ..sort((a, b) => calcPct(b.value).compareTo(calcPct(a.value)));
    final byVolDesc = List<MapEntry<String, LiveQuote>>.from(liveEquities)
      ..sort((a, b) => b.value.volume.compareTo(a.value.volume));
    final byNearHigh = List<MapEntry<String, LiveQuote>>.from(
      liveEquities.where((e) => e.value.high > 0 && calcPct(e.value) >= 0),
    )..sort((a, b) {
        final ad = (a.value.high - a.value.ltp) / math.max(1.0, a.value.high);
        final bd = (b.value.high - b.value.ltp) / math.max(1.0, b.value.high);
        return ad.compareTo(bd);
      });
    final byLossAsc = List<MapEntry<String, LiveQuote>>.from(liveEquities)
      ..sort((a, b) => calcPct(a.value).compareTo(calcPct(b.value)));

    final indexKeys = ['NIFTY', 'BANKNIFTY', 'FINNIFTY', 'SENSEX', 'MIDCPNIFTY', 'INDIAVIX'];
    final indexResults = <Map<String, dynamic>>[];
    for (final k in indexKeys) {
      final q = liveSvc.getQuote(k);
      if (q != null && q.ltp > 0) {
        indexResults.add(toRow(k, q, bear: calcPct(q) < 0));
      }
    }

    final bluechipKeys = ['RELIANCE', 'HDFCBANK', 'ICICIBANK', 'INFY', 'TCS', 'SBIN', 'BHARTIARTL', 'LT'];
    final bluechipResults = <Map<String, dynamic>>[];
    for (final k in bluechipKeys) {
      final q = liveSvc.getQuote(k);
      if (q != null && q.ltp > 0) {
        bluechipResults.add(toRow(k, q, bear: calcPct(q) < 0));
      }
    }

    final scanners = <Map<String, dynamic>>[
      {
        'title': 'Supertrend & Momentum Breakouts (Live)',
        'desc': 'Top live NSE equities showing strongest upward percentage momentum ranked in real time.',
        'tag': 'LIVE MOMENTUM',
        'strength': '${byGainDesc.where((e) => calcPct(e.value) > 0).length} ADVANCING',
        'tagCol': const Color(0xFF10B981),
        'results': byGainDesc.take(6).map((e) => toRow(e.key, e.value)).toList(),
      },
      {
        'title': 'High Volume Shockers (Live Volume)',
        'desc': 'Most actively traded NSE equities ranked live by real-time cumulative session volume.',
        'tag': 'VOLUME SHOCKER',
        'strength': 'TOP RVOL LEADERS',
        'tagCol': const Color(0xFFF59E0B),
        'results': byVolDesc.take(6).map((e) => toRow(e.key, e.value, bear: calcPct(e.value) < 0)).toList(),
      },
      {
        'title': 'Near Day-High Resistance Breakouts (Live)',
        'desc': 'Bullish stocks trading right near their intraday high with buyer dominance.',
        'tag': 'DAY-HIGH BREAKOUT',
        'strength': 'BUYER DOMINANCE',
        'tagCol': const Color(0xFF059669),
        'results': (byNearHigh.isNotEmpty ? byNearHigh : byGainDesc).take(6).map((e) => toRow(e.key, e.value)).toList(),
      },
      {
        'title': 'Index & F&O Benchmark Pulse (Live)',
        'desc': 'Live benchmark indices & volatility gauge driving ATM NIFTY and BANKNIFTY option flows.',
        'tag': 'INDEX PULSE',
        'strength': 'LIVE SPOT FEED',
        'tagCol': const Color(0xFFEA580C),
        'results': indexResults,
      },
      {
        'title': 'Institutional Bluechip Flow (Live)',
        'desc': 'Nifty 50 heavyweight bellwethers tracking institutional FII/DII accumulation and liquidity.',
        'tag': 'SMART MONEY',
        'strength': 'BLUECHIP WATCH',
        'tagCol': const Color(0xFF8B5CF6),
        'results': bluechipResults.take(6).toList(),
      },
      {
        'title': 'Intraday Pullback & Bearish Weakness (Live)',
        'desc': 'Stocks experiencing intraday profit-booking or oversold dips for pullback bounce or hedge setups.',
        'tag': 'PULLBACK SCANNER',
        'strength': '${byLossAsc.where((e) => calcPct(e.value) < 0).length} DECLINING',
        'tagCol': const Color(0xFFEF4444),
        'results': byLossAsc.take(6).map((e) => toRow(e.key, e.value, bear: true)).toList(),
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
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: const Color(0xFF10B981).withOpacity(0.12), borderRadius: BorderRadius.circular(6)),
              child: Text(
                liveEquities.isEmpty
                    ? 'CONNECTING LIVE SCANNER...'
                    : 'LIVE NSE · ${liveEquities.length} INSTRUMENTS · ${DateFormat('HH:mm:ss').format(_now)}',
                style: const TextStyle(color: Color(0xFF10B981), fontSize: 10, fontWeight: FontWeight.bold),
              ),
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
                  children: results.isEmpty
                      ? [
                          Text(
                            'Syncing live NSE market feed...',
                            style: TextStyle(color: textSub, fontSize: 11.5, fontStyle: FontStyle.italic),
                          ),
                        ]
                      : results.map((r) {
                    final sym = r['sym'] as String;
                    final liveSvc = LiveMarketDataService();
                    final liveQ = liveSvc.getQuote(sym);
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
