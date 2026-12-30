import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../reusable_widets/copy_trade_receipt_dialog.dart';
import '../../../reusable_widets/order_placement_ticket_dialog.dart';
import '../../../service/copy_trading_engine.dart';
import '../../../service/live_market_data_service.dart';
import '../../../service/strategy_engine_service.dart';
import '../../../service/theme_mode_service.dart';

/// Futures Contract Representation
class FuturesContractItem {
  final String symbol; // e.g. "NIFTY FUT" or "IOC FUT"
  final String displayName; // e.g. "NIFTY 28-NOV-24 FUT"
  final String underlying;
  final String category; // "INDEX" or "STOCK"
  final String expiry;
  final String exchange;
  final double baseLtp;
  final double spotLtp;
  final double prevClose;
  final int lotSize;
  final int volume;
  final double oiLakh;

  const FuturesContractItem({
    required this.symbol,
    required this.displayName,
    required this.underlying,
    required this.category,
    required this.expiry,
    this.exchange = 'NFO',
    required this.baseLtp,
    required this.spotLtp,
    required this.prevClose,
    required this.lotSize,
    required this.volume,
    required this.oiLakh,
  });

  double get basis => baseLtp - spotLtp;
  bool get isPremium => basis >= 0;
}

/// Dedicated Screen for FUTURES MARKET (Index & Stock Futures)
/// Allows trading standard lot futures contracts across NSE NFO and BSE BFO
class FuturesMarketView extends StatefulWidget {
  final VoidCallback? onNavigateToCash;
  final VoidCallback? onNavigateToOptions;
  final VoidCallback? onNavigateToOrders;
  final VoidCallback? onNavigateToPositions;

  const FuturesMarketView({
    super.key,
    this.onNavigateToCash,
    this.onNavigateToOptions,
    this.onNavigateToOrders,
    this.onNavigateToPositions,
  });

  @override
  State<FuturesMarketView> createState() => _FuturesMarketViewState();
}

class _FuturesMarketViewState extends State<FuturesMarketView> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  int _activeCategoryIndex = 0; // 0: All Futures, 1: Index Futures, 2: Stock Futures

  final NumberFormat _currencyFmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2);
  final NumberFormat _numFmt = NumberFormat('#,##,###');

  Timer? _tickTimer;
  final math.Random _random = math.Random();
  final Map<String, double> _liveLtpOverrides = {};
  final Map<String, double> _lastSeenLtp = {};
  final Map<String, bool> _tickFlashGreen = {};
  final Map<String, bool> _tickFlashRed = {};
  final Map<String, int> _futuresStrategyMultipliers = {};

  final List<String> _categories = [
    'All Futures Contracts',
    'Index Futures (NIFTY, BANKNIFTY)',
    'Stock Futures (IOC, RELIANCE, etc.)',
  ];

  late final List<FuturesContractItem> _allFutures;

  @override
  void initState() {
    super.initState();
    _initFuturesUniverse();
    LiveMarketDataService().addListener(_onLiveMarketUpdate);
    LiveMarketDataService().start();
    LiveMarketDataService().fetchNow(force: true);
    _startLiveTickSimulation();
  }

  void _onLiveMarketUpdate() {
    if (!mounted) return;
    bool anyFlash = false;
    final List<String> flashedSyms = [];
    for (final c in _allFutures) {
      final newLtp = _getLiveLtp(c);
      final prev = _lastSeenLtp[c.symbol];
      _lastSeenLtp[c.symbol] = newLtp;
      if (prev != null && newLtp != prev) {
        anyFlash = true;
        flashedSyms.add(c.symbol);
        if (newLtp > prev) {
          _tickFlashGreen[c.symbol] = true;
          _tickFlashRed[c.symbol] = false;
        } else {
          _tickFlashRed[c.symbol] = true;
          _tickFlashGreen[c.symbol] = false;
        }
      }
    }
    setState(() {});
    if (anyFlash) {
      Future.delayed(const Duration(milliseconds: 550), () {
        if (!mounted) return;
        setState(() {
          for (final sym in flashedSyms) {
            _tickFlashGreen[sym] = false;
            _tickFlashRed[sym] = false;
          }
        });
      });
    }
  }

  @override
  void dispose() {
    LiveMarketDataService().removeListener(_onLiveMarketUpdate);
    _searchCtrl.dispose();
    _tickTimer?.cancel();
    super.dispose();
  }

  void _initFuturesUniverse() {
    _allFutures = const [
      // ── Index Futures ───────────────────────────────────────────────
      FuturesContractItem(
        symbol: 'NIFTY FUT',
        displayName: 'NIFTY Current Month FUT',
        underlying: 'NIFTY 50',
        category: 'INDEX',
        expiry: 'Current Month',
        baseLtp: 25285.00,
        spotLtp: 25227.95,
        prevClose: 25240.00,
        lotSize: 65,
        volume: 185000,
        oiLakh: 142.5,
      ),
      FuturesContractItem(
        symbol: 'BANKNIFTY FUT',
        displayName: 'BANKNIFTY Current Month FUT',
        underlying: 'NIFTY BANK',
        category: 'INDEX',
        expiry: 'Current Month',
        baseLtp: 62180.00,
        spotLtp: 62038.65,
        prevClose: 62050.00,
        lotSize: 30,
        volume: 98000,
        oiLakh: 48.2,
      ),
      FuturesContractItem(
        symbol: 'FINNIFTY FUT',
        displayName: 'FINNIFTY Current Month FUT',
        underlying: 'NIFTY FINANCIAL',
        category: 'INDEX',
        expiry: 'Current Month',
        baseLtp: 28065.00,
        spotLtp: 27992.25,
        prevClose: 28010.00,
        lotSize: 60,
        volume: 42000,
        oiLakh: 19.8,
      ),
      FuturesContractItem(
        symbol: 'MIDCPNIFTY FUT',
        displayName: 'MIDCPNIFTY Current Month FUT',
        underlying: 'NIFTY MIDCAP SELECT',
        category: 'INDEX',
        expiry: 'Current Month',
        baseLtp: 14120.00,
        spotLtp: 14083.35,
        prevClose: 14105.00,
        lotSize: 120,
        volume: 31000,
        oiLakh: 14.5,
      ),
      FuturesContractItem(
        symbol: 'SENSEX FUT',
        displayName: 'SENSEX Current Month FUT',
        underlying: 'BSE SENSEX',
        category: 'INDEX',
        expiry: 'Current Month',
        exchange: 'BFO',
        baseLtp: 82210.00,
        spotLtp: 82031.81,
        prevClose: 82100.00,
        lotSize: 20,
        volume: 28000,
        oiLakh: 22.4,
      ),

      // ── Stock Futures (Featuring IOC with lot 4,875) ────────────────
      FuturesContractItem(
        symbol: 'IOC FUT',
        displayName: 'IOC Current Month FUT',
        underlying: 'Indian Oil Corporation',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 146.40,
        spotLtp: 145.95,
        prevClose: 144.20,
        lotSize: 4875,
        volume: 12400,
        oiLakh: 285.0,
      ),
      FuturesContractItem(
        symbol: 'RELIANCE FUT',
        displayName: 'RELIANCE Current Month FUT',
        underlying: 'Reliance Industries',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 1369.50,
        spotLtp: 1363.00,
        prevClose: 1373.00,
        lotSize: 250,
        volume: 45000,
        oiLakh: 182.0,
      ),
      FuturesContractItem(
        symbol: 'TCS FUT',
        displayName: 'TCS Current Month FUT',
        underlying: 'Tata Consultancy Services',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 4140.00,
        spotLtp: 4124.00,
        prevClose: 4115.00,
        lotSize: 175,
        volume: 24000,
        oiLakh: 76.4,
      ),
      FuturesContractItem(
        symbol: 'INFY FUT',
        displayName: 'INFY Current Month FUT',
        underlying: 'Infosys Ltd',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 1894.00,
        spotLtp: 1886.50,
        prevClose: 1878.00,
        lotSize: 400,
        volume: 38000,
        oiLakh: 112.0,
      ),
      FuturesContractItem(
        symbol: 'HDFCBANK FUT',
        displayName: 'HDFCBANK Current Month FUT',
        underlying: 'HDFC Bank Ltd',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 1752.00,
        spotLtp: 1745.20,
        prevClose: 1742.00,
        lotSize: 550,
        volume: 52000,
        oiLakh: 240.0,
      ),
      FuturesContractItem(
        symbol: 'ICICIBANK FUT',
        displayName: 'ICICIBANK Current Month FUT',
        underlying: 'ICICI Bank Ltd',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 1268.00,
        spotLtp: 1262.50,
        prevClose: 1260.00,
        lotSize: 700,
        volume: 36000,
        oiLakh: 145.0,
      ),
      FuturesContractItem(
        symbol: 'SBIN FUT',
        displayName: 'SBIN Current Month FUT',
        underlying: 'State Bank of India',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 818.50,
        spotLtp: 814.90,
        prevClose: 812.00,
        lotSize: 750,
        volume: 64000,
        oiLakh: 198.0,
      ),
      FuturesContractItem(
        symbol: 'TATASTEEL FUT',
        displayName: 'TATASTEEL Current Month FUT',
        underlying: 'Tata Steel Ltd',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 149.20,
        spotLtp: 148.60,
        prevClose: 147.50,
        lotSize: 5500,
        volume: 72000,
        oiLakh: 420.0,
      ),
      FuturesContractItem(
        symbol: 'TATAMOTORS FUT',
        displayName: 'TATAMOTORS Current Month FUT',
        underlying: 'Tata Motors Ltd',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 825.00,
        spotLtp: 821.40,
        prevClose: 818.00,
        lotSize: 1425,
        volume: 48000,
        oiLakh: 165.0,
      ),
      FuturesContractItem(
        symbol: 'BEL FUT',
        displayName: 'BEL Current Month FUT',
        underlying: 'Bharat Electronics',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 306.40,
        spotLtp: 304.80,
        prevClose: 303.00,
        lotSize: 1425,
        volume: 58000,
        oiLakh: 210.0,
      ),
      FuturesContractItem(
        symbol: 'HAL FUT',
        displayName: 'HAL Current Month FUT',
        underlying: 'Hindustan Aeronautics',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 4375.00,
        spotLtp: 4355.00,
        prevClose: 4335.00,
        lotSize: 150,
        volume: 18000,
        oiLakh: 54.0,
      ),
      FuturesContractItem(
        symbol: 'MAZDOCK FUT',
        displayName: 'MAZDOCK Current Month FUT',
        underlying: 'Mazagon Dock Shipbuilders',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 4280.00,
        spotLtp: 4260.00,
        prevClose: 4220.00,
        lotSize: 125,
        volume: 24000,
        oiLakh: 42.0,
      ),
      FuturesContractItem(
        symbol: 'NTPC FUT',
        displayName: 'NTPC Current Month FUT',
        underlying: 'NTPC Ltd',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 376.50,
        spotLtp: 374.80,
        prevClose: 372.00,
        lotSize: 1500,
        volume: 72000,
        oiLakh: 310.0,
      ),
      FuturesContractItem(
        symbol: 'ONGC FUT',
        displayName: 'ONGC Current Month FUT',
        underlying: 'Oil & Natural Gas Corp',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 266.80,
        spotLtp: 265.40,
        prevClose: 264.00,
        lotSize: 3850,
        volume: 85000,
        oiLakh: 460.0,
      ),
      FuturesContractItem(
        symbol: 'POWERGRID FUT',
        displayName: 'POWERGRID Current Month FUT',
        underlying: 'Power Grid Corp',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 326.00,
        spotLtp: 324.50,
        prevClose: 322.00,
        lotSize: 1800,
        volume: 68000,
        oiLakh: 290.0,
      ),
      FuturesContractItem(
        symbol: 'ADANIENT FUT',
        displayName: 'ADANIENT Current Month FUT',
        underlying: 'Adani Enterprises Ltd',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 2495.00,
        spotLtp: 2480.00,
        prevClose: 2470.00,
        lotSize: 300,
        volume: 45000,
        oiLakh: 120.0,
      ),
      FuturesContractItem(
        symbol: 'ADANIPORTS FUT',
        displayName: 'ADANIPORTS Current Month FUT',
        underlying: 'Adani Ports & SEZ',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 1292.00,
        spotLtp: 1285.00,
        prevClose: 1275.00,
        lotSize: 400,
        volume: 52000,
        oiLakh: 165.0,
      ),
      FuturesContractItem(
        symbol: 'TATAPOWER FUT',
        displayName: 'TATAPOWER Current Month FUT',
        underlying: 'Tata Power Co Ltd',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 420.50,
        spotLtp: 418.50,
        prevClose: 415.00,
        lotSize: 1350,
        volume: 92000,
        oiLakh: 380.0,
      ),
      FuturesContractItem(
        symbol: 'COALINDIA FUT',
        displayName: 'COALINDIA Current Month FUT',
        underlying: 'Coal India Ltd',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 444.80,
        spotLtp: 442.90,
        prevClose: 440.00,
        lotSize: 2100,
        volume: 62000,
        oiLakh: 240.0,
      ),
      FuturesContractItem(
        symbol: 'BPCL FUT',
        displayName: 'BPCL Current Month FUT',
        underlying: 'Bharat Petroleum Corp',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 309.80,
        spotLtp: 308.20,
        prevClose: 306.00,
        lotSize: 1800,
        volume: 48000,
        oiLakh: 195.0,
      ),
      FuturesContractItem(
        symbol: 'GAIL FUT',
        displayName: 'GAIL Current Month FUT',
        underlying: 'GAIL India Ltd',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 203.80,
        spotLtp: 202.40,
        prevClose: 200.50,
        lotSize: 2950,
        volume: 54000,
        oiLakh: 260.0,
      ),
      FuturesContractItem(
        symbol: 'PFC FUT',
        displayName: 'PFC Current Month FUT',
        underlying: 'Power Finance Corp',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 497.50,
        spotLtp: 495.00,
        prevClose: 490.00,
        lotSize: 1300,
        volume: 78000,
        oiLakh: 340.0,
      ),
      FuturesContractItem(
        symbol: 'REC FUT',
        displayName: 'REC Current Month FUT',
        underlying: 'REC Ltd',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 530.80,
        spotLtp: 528.00,
        prevClose: 522.00,
        lotSize: 1000,
        volume: 82000,
        oiLakh: 360.0,
      ),
      FuturesContractItem(
        symbol: 'BHEL FUT',
        displayName: 'BHEL Current Month FUT',
        underlying: 'Bharat Heavy Electricals',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 246.80,
        spotLtp: 245.00,
        prevClose: 242.00,
        lotSize: 2625,
        volume: 95000,
        oiLakh: 410.0,
      ),
      FuturesContractItem(
        symbol: 'BANKBARODA FUT',
        displayName: 'BANKBARODA Current Month FUT',
        underlying: 'Bank of Baroda',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 256.40,
        spotLtp: 255.00,
        prevClose: 252.50,
        lotSize: 2925,
        volume: 64000,
        oiLakh: 280.0,
      ),
      FuturesContractItem(
        symbol: 'CANBK FUT',
        displayName: 'CANBK Current Month FUT',
        underlying: 'Canara Bank',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 106.50,
        spotLtp: 105.80,
        prevClose: 104.80,
        lotSize: 6750,
        volume: 71000,
        oiLakh: 320.0,
      ),
      FuturesContractItem(
        symbol: 'IDFCFIRSTB FUT',
        displayName: 'IDFCFIRSTB Current Month FUT',
        underlying: 'IDFC First Bank',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 68.90,
        spotLtp: 68.40,
        prevClose: 69.20,
        lotSize: 7500,
        volume: 84000,
        oiLakh: 520.0,
      ),
      FuturesContractItem(
        symbol: 'BAJAJFINSV FUT',
        displayName: 'BAJAJFINSV Current Month FUT',
        underlying: 'Bajaj Finserv Ltd',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 1638.00,
        spotLtp: 1630.00,
        prevClose: 1620.00,
        lotSize: 500,
        volume: 38000,
        oiLakh: 140.0,
      ),
      FuturesContractItem(
        symbol: 'SHRIRAMFIN FUT',
        displayName: 'SHRIRAMFIN Current Month FUT',
        underlying: 'Shriram Finance Ltd',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 3195.00,
        spotLtp: 3180.00,
        prevClose: 3150.00,
        lotSize: 150,
        volume: 29000,
        oiLakh: 88.0,
      ),
      FuturesContractItem(
        symbol: 'SBILIFE FUT',
        displayName: 'SBILIFE Current Month FUT',
        underlying: 'SBI Life Insurance Co',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 1528.00,
        spotLtp: 1520.00,
        prevClose: 1510.00,
        lotSize: 375,
        volume: 24000,
        oiLakh: 72.0,
      ),
      FuturesContractItem(
        symbol: 'HDFCLIFE FUT',
        displayName: 'HDFCLIFE Current Month FUT',
        underlying: 'HDFC Life Insurance Co',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 688.50,
        spotLtp: 685.00,
        prevClose: 680.00,
        lotSize: 1100,
        volume: 35000,
        oiLakh: 115.0,
      ),
      FuturesContractItem(
        symbol: 'CHOLAFIN FUT',
        displayName: 'CHOLAFIN Current Month FUT',
        underlying: 'Cholamandalam Inv & Fin',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 1368.00,
        spotLtp: 1360.00,
        prevClose: 1345.00,
        lotSize: 625,
        volume: 32000,
        oiLakh: 98.0,
      ),
      FuturesContractItem(
        symbol: 'TECHM FUT',
        displayName: 'TECHM Current Month FUT',
        underlying: 'Tech Mahindra Ltd',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 1718.00,
        spotLtp: 1710.00,
        prevClose: 1698.00,
        lotSize: 600,
        volume: 42000,
        oiLakh: 130.0,
      ),
      FuturesContractItem(
        symbol: 'LTIM FUT',
        displayName: 'LTIM Current Month FUT',
        underlying: 'LTIMindtree Ltd',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 6080.00,
        spotLtp: 6050.00,
        prevClose: 6010.00,
        lotSize: 150,
        volume: 19000,
        oiLakh: 58.0,
      ),
      FuturesContractItem(
        symbol: 'M&M FUT',
        displayName: 'M&M Current Month FUT',
        underlying: 'Mahindra & Mahindra',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 2995.00,
        spotLtp: 2980.00,
        prevClose: 2955.00,
        lotSize: 200,
        volume: 46000,
        oiLakh: 150.0,
      ),
      FuturesContractItem(
        symbol: 'BAJAJ-AUTO FUT',
        displayName: 'BAJAJ-AUTO Current Month FUT',
        underlying: 'Bajaj Auto Ltd',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 9890.00,
        spotLtp: 9850.00,
        prevClose: 9780.00,
        lotSize: 75,
        volume: 16000,
        oiLakh: 44.0,
      ),
      FuturesContractItem(
        symbol: 'HEROMOTOCO FUT',
        displayName: 'HEROMOTOCO Current Month FUT',
        underlying: 'Hero MotoCorp Ltd',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 4875.00,
        spotLtp: 4850.00,
        prevClose: 4820.00,
        lotSize: 150,
        volume: 22000,
        oiLakh: 62.0,
      ),
      FuturesContractItem(
        symbol: 'TVSMOTOR FUT',
        displayName: 'TVSMOTOR Current Month FUT',
        underlying: 'TVS Motor Co Ltd',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 2492.00,
        spotLtp: 2480.00,
        prevClose: 2450.00,
        lotSize: 250,
        volume: 34000,
        oiLakh: 96.0,
      ),
      FuturesContractItem(
        symbol: 'JINDALSTEL FUT',
        displayName: 'JINDALSTEL Current Month FUT',
        underlying: 'Jindal Steel & Power',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 972.00,
        spotLtp: 965.00,
        prevClose: 955.00,
        lotSize: 625,
        volume: 48000,
        oiLakh: 160.0,
      ),
      FuturesContractItem(
        symbol: 'HINDALCO FUT',
        displayName: 'HINDALCO Current Month FUT',
        underlying: 'Hindalco Industries',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 659.00,
        spotLtp: 655.00,
        prevClose: 648.00,
        lotSize: 1400,
        volume: 58000,
        oiLakh: 215.0,
      ),
      FuturesContractItem(
        symbol: 'JSWSTEEL FUT',
        displayName: 'JSWSTEEL Current Month FUT',
        underlying: 'JSW Steel Ltd',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 985.00,
        spotLtp: 980.00,
        prevClose: 972.00,
        lotSize: 675,
        volume: 52000,
        oiLakh: 185.0,
      ),
      FuturesContractItem(
        symbol: 'VEDL FUT',
        displayName: 'VEDL Current Month FUT',
        underlying: 'Vedanta Ltd',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 471.50,
        spotLtp: 468.00,
        prevClose: 464.00,
        lotSize: 1550,
        volume: 76000,
        oiLakh: 310.0,
      ),
      FuturesContractItem(
        symbol: 'ULTRACEMCO FUT',
        displayName: 'ULTRACEMCO Current Month FUT',
        underlying: 'UltraTech Cement Ltd',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 11490.00,
        spotLtp: 11450.00,
        prevClose: 11380.00,
        lotSize: 100,
        volume: 15000,
        oiLakh: 42.0,
      ),
      FuturesContractItem(
        symbol: 'GRASIM FUT',
        displayName: 'GRASIM Current Month FUT',
        underlying: 'Grasim Industries Ltd',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 2692.00,
        spotLtp: 2680.00,
        prevClose: 2660.00,
        lotSize: 250,
        volume: 28000,
        oiLakh: 78.0,
      ),
      FuturesContractItem(
        symbol: 'CIPLA FUT',
        displayName: 'CIPLA Current Month FUT',
        underlying: 'Cipla Ltd',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 1528.00,
        spotLtp: 1520.00,
        prevClose: 1512.00,
        lotSize: 650,
        volume: 31000,
        oiLakh: 86.0,
      ),
      FuturesContractItem(
        symbol: 'DRREDDY FUT',
        displayName: 'DRREDDY Current Month FUT',
        underlying: 'Dr Reddy\'s Laboratories',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 1245.00,
        spotLtp: 1240.00,
        prevClose: 1232.00,
        lotSize: 125,
        volume: 26000,
        oiLakh: 64.0,
      ),
      FuturesContractItem(
        symbol: 'MCX FUT',
        displayName: 'MCX Current Month FUT',
        underlying: 'Multi Commodity Exchange',
        category: 'STOCK',
        expiry: 'Current Month',
        baseLtp: 6385.00,
        spotLtp: 6350.00,
        prevClose: 6250.00,
        lotSize: 125,
        volume: 44000,
        oiLakh: 92.0,
      ),
    ];
  }

  void _startLiveTickSimulation() {
    _tickTimer?.cancel();
    _tickTimer = Timer.periodic(const Duration(seconds: 2), (timer) {
      if (!mounted) return;
      LiveMarketDataService().fetchNow(force: true);
    });
  }

  double _getSpotLtp(FuturesContractItem contract) {
    final cleanSym = contract.symbol.replaceAll(' FUT', '').trim();
    final quote = LiveMarketDataService().getQuote(cleanSym);
    if (quote != null && quote.ltp > 0) {
      return quote.ltp;
    }
    return contract.spotLtp;
  }

  double _getLiveLtp(FuturesContractItem contract) {
    if (_liveLtpOverrides.containsKey(contract.symbol)) {
      return _liveLtpOverrides[contract.symbol]!;
    }
    final cleanSym = contract.symbol.replaceAll(' FUT', '').trim();
    final quote = LiveMarketDataService().getQuote(cleanSym);
    if (quote != null && quote.ltp > 0) {
      final premium = contract.baseLtp - contract.spotLtp;
      return double.parse((quote.ltp + premium).toStringAsFixed(2));
    }
    return contract.baseLtp;
  }

  List<FuturesContractItem> get _filteredFutures {
    return _allFutures.where((f) {
      final matchesSearch = _searchQuery.isEmpty ||
          f.symbol.toUpperCase().contains(_searchQuery.toUpperCase()) ||
          f.underlying.toUpperCase().contains(_searchQuery.toUpperCase()) ||
          f.displayName.toUpperCase().contains(_searchQuery.toUpperCase());

      if (!matchesSearch) return false;

      if (_activeCategoryIndex == 1) return f.category == 'INDEX';
      if (_activeCategoryIndex == 2) return f.category == 'STOCK';
      return true;
    }).toList();
  }

  void _openFuturesOrderTicket(FuturesContractItem contract, String side) {
    final ltp = _getLiveLtp(contract);
    OrderPlacementTicketDialog.show(
      context,
      symbol: contract.symbol,
      side: side,
      ltp: ltp,
      lotSize: contract.lotSize,
      category: 'F&O',
    );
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

        final filtered = _filteredFutures;

        return Scaffold(
          backgroundColor: bg,
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Top Market Segment Switcher Bar
                _buildSegmentSwitcherBar(isDark),
                const SizedBox(height: 16),

                // 2. Banner Header
                _buildFuturesHeader(isDark, cardBg, borderCol, textMain, textSub),
                const SizedBox(height: 16),

                // 3. Search & Filter Bar
                _buildSearchAndFilterBar(isDark, cardBg, borderCol, textMain, textSub),
                const SizedBox(height: 16),

                // 4. Live Futures Contracts Table
                _buildFuturesTable(filtered, isDark, cardBg, borderCol, textMain, textSub),
                const SizedBox(height: 18),

                // 5. Institutional Futures Strategies (same layout as Commodity)
                _buildFuturesStrategiesSection(filtered, isDark, cardBg, borderCol, textMain, textSub),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSegmentSwitcherBar(bool isDark) {
    final bool isMobileW = MediaQuery.sizeOf(context).width < 760;
    return Container(
      padding: EdgeInsets.all(isMobileW ? 4 : 6),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131D2E) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: isDark ? const Color(0xFF1E293B) : const Color(0xFFCBD5E1)),
      ),
      child: Row(
        children: [
          // Cash Market
          Expanded(
            child: InkWell(
              onTap: widget.onNavigateToCash,
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: isMobileW ? 4 : 8, vertical: isMobileW ? 9 : 10),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.account_balance_wallet_outlined, color: const Color(0xFF10B981), size: isMobileW ? 14 : 16),
                      SizedBox(width: isMobileW ? 4 : 8),
                      Text(
                        isMobileW ? 'Cash' : '🟢 CASH MARKET (EQUITY / STOCKS)',
                        maxLines: 1,
                        style: TextStyle(
                          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
                          fontWeight: FontWeight.w800,
                          fontSize: isMobileW ? 12 : 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),

          // Futures Market (Active)
          Expanded(
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: isMobileW ? 4 : 8, vertical: isMobileW ? 9 : 10),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFF0284C7), Color(0xFF38BDF8)]),
                borderRadius: BorderRadius.circular(8),
                boxShadow: [
                  BoxShadow(color: const Color(0xFF0284C7).withOpacity(0.3), blurRadius: 6, offset: const Offset(0, 2)),
                ],
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.check_circle_rounded, color: Colors.white, size: isMobileW ? 14 : 16),
                    SizedBox(width: isMobileW ? 4 : 8),
                    Text(
                      isMobileW ? 'Futures' : '🔵 FUTURES MARKET (INDEX & STOCK FUT)',
                      maxLines: 1,
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: isMobileW ? 12 : 13,
                        letterSpacing: isMobileW ? 0.1 : 0.3,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),

          // Options Market
          Expanded(
            child: InkWell(
              onTap: widget.onNavigateToOptions,
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: isMobileW ? 4 : 8, vertical: isMobileW ? 9 : 10),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.table_chart_rounded, color: const Color(0xFFA855F7), size: isMobileW ? 14 : 16),
                      SizedBox(width: isMobileW ? 4 : 8),
                      Text(
                        isMobileW ? 'Options' : '🟣 OPTIONS MARKET (CHAIN & GREEKS)',
                        maxLines: 1,
                        style: TextStyle(
                          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
                          fontWeight: FontWeight.w800,
                          fontSize: isMobileW ? 12 : 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFuturesHeader(bool isDark, Color cardBg, Color borderCol, Color textMain, Color textSub) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderCol),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF0284C7).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.trending_up_rounded, color: Color(0xFF0284C7), size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Panchayagnam Futures Market (Index & Stock Futures)',
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: textMain),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE0F2FE),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFFBAE6FD)),
                          ),
                          child: const Text(
                            'NSE NFO • MONTHLY EXPIRIES • HIGH LEVERAGE',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF0369A1)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Trade NIFTY, BANKNIFTY, IOC FUT, RELIANCE FUT and top stock futures. Enforces standard contract lot sizes and near/next month expiries with instant Angel One routing.',
                      style: TextStyle(fontSize: 12.5, color: textSub),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0C4A6E).withOpacity(0.25) : const Color(0xFFF0F9FF),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFF0284C7).withOpacity(0.3)),
            ),
            child: Row(
              children: [
                const Icon(Icons.info_outline_rounded, color: Color(0xFF0284C7), size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '⚡ Futures vs Cash: Futures orders require trading in multiples of standard contract lots (e.g., 65 for Nifty, 30 for BankNifty, 4,875 for IOC). If you want to buy 1 share or custom quantities without lot minimums, use the 🟢 Cash Market tab above.',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isDark ? const Color(0xFFBAE6FD) : const Color(0xFF0369A1)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchAndFilterBar(bool isDark, Color cardBg, Color borderCol, Color textMain, Color textSub) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Container(
                height: 44,
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: borderCol),
                ),
                child: TextField(
                  controller: _searchCtrl,
                  style: TextStyle(color: textMain, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'Search Futures Contracts (e.g., NIFTY, BANKNIFTY, IOC, RELIANCE, TCS)...',
                    hintStyle: TextStyle(color: textSub, fontSize: 12.5),
                    prefixIcon: const Icon(Icons.search_rounded, size: 20, color: Color(0xFF0284C7)),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 16),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onChanged: (val) => setState(() => _searchQuery = val.trim()),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Category Pills
        Row(
          children: List.generate(_categories.length, (idx) {
            final isSel = _activeCategoryIndex == idx;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(_categories[idx]),
                selected: isSel,
                onSelected: (_) => setState(() => _activeCategoryIndex = idx),
                selectedColor: const Color(0xFF0284C7),
                backgroundColor: cardBg,
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: isSel ? FontWeight.w800 : FontWeight.w600,
                  color: isSel ? Colors.white : textSub,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(color: isSel ? const Color(0xFF0284C7) : borderCol),
                ),
              ),
            );
          }),
        ),
      ],
    );
  }

  Widget _buildFuturesTable(List<FuturesContractItem> contracts, bool isDark, Color cardBg, Color borderCol, Color textMain, Color textSub) {
    if (contracts.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(40),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: borderCol)),
        child: Column(
          children: [
            const Icon(Icons.search_off_rounded, size: 40, color: Color(0xFF94A3B8)),
            const SizedBox(height: 12),
            Text('No futures contracts found matching "$_searchQuery"', style: TextStyle(fontWeight: FontWeight.bold, color: textMain)),
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderCol),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final tableW = constraints.maxWidth < 840 ? 840.0 : constraints.maxWidth;
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: tableW,
              child: Column(
                children: [
                  // Table Header
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E293B).withOpacity(0.5) : const Color(0xFFF1F5F9),
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
                      border: Border(bottom: BorderSide(color: borderCol)),
                    ),
                    child: Row(
                      children: [
                        Expanded(flex: 3, child: Text('FUTURES CONTRACT', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: textSub))),
                        Expanded(flex: 1, child: Text('EXPIRY', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: textSub))),
                        Expanded(flex: 2, child: Text('FUTURES LTP (₹)', textAlign: TextAlign.right, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: textSub))),
                        Expanded(flex: 2, child: Text('SPOT & BASIS', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: textSub))),
                        Expanded(flex: 2, child: Text('LOT SIZE', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: textSub))),
                        Expanded(flex: 2, child: Text('CONTRACT VALUE', textAlign: TextAlign.right, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: textSub))),
                        const Expanded(flex: 3, child: Text('1-CLICK FUTURES TRADE', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF0284C7)))),
                      ],
                    ),
                  ),

          // Table Rows
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: contracts.length,
            separatorBuilder: (_, __) => Divider(height: 1, color: borderCol),
            itemBuilder: (ctx, i) {
              final contract = contracts[i];
              final cleanSym = contract.symbol.replaceAll(' FUT', '').trim();
              final quote = LiveMarketDataService().getQuote(cleanSym);
              final ltp = _getLiveLtp(contract);
              final spotLtp = _getSpotLtp(contract);
              final basis = ltp - spotLtp;
              final hasLiveQuote = quote != null && quote.ltp > 0;
              final change = hasLiveQuote ? quote.change : (ltp - contract.prevClose);
              final changePct = hasLiveQuote ? quote.changePct : ((change / contract.prevClose) * 100);
              final isPositive = change >= 0;
              final contractVal = ltp * contract.lotSize;
              final isFlashingGreen = _tickFlashGreen[contract.symbol] == true;
              final isFlashingRed = _tickFlashRed[contract.symbol] == true;

              return AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                color: isFlashingGreen
                    ? const Color(0xFF10B981).withOpacity(0.12)
                    : (isFlashingRed ? const Color(0xFFEF4444).withOpacity(0.12) : Colors.transparent),
                child: Row(
                  children: [
                    // Contract & Underlying
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                contract.symbol,
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: textMain),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0284C7).withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  contract.exchange,
                                  style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            contract.underlying,
                            style: TextStyle(fontSize: 11, color: textSub),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),

                    // Expiry
                    Expanded(
                      flex: 1,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            contract.expiry,
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: textSub),
                          ),
                        ),
                      ),
                    ),

                    // Futures LTP
                    Expanded(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isPositive ? Icons.arrow_drop_up_rounded : Icons.arrow_drop_down_rounded,
                                size: 20,
                                color: isPositive ? const Color(0xFF16A34A) : const Color(0xFFDC2626),
                              ),
                              Text(
                                _currencyFmt.format(ltp),
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w900,
                                  color: isPositive ? const Color(0xFF16A34A) : const Color(0xFFDC2626),
                                ),
                              ),
                            ],
                          ),
                          Text(
                            '${isPositive ? '+' : ''}${change.toStringAsFixed(2)} (${isPositive ? '+' : ''}${changePct.toStringAsFixed(2)}%)',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: isPositive ? const Color(0xFF16A34A) : const Color(0xFFDC2626),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Spot & Basis
                    Expanded(
                      flex: 2,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text('Spot: ₹${spotLtp.toStringAsFixed(1)}', style: TextStyle(fontSize: 10.5, color: textSub)),
                          Text(
                            'Basis: ${basis >= 0 ? '+' : ''}${basis.toStringAsFixed(1)}',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: basis >= 0 ? const Color(0xFF16A34A) : const Color(0xFFDC2626),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Lot Size
                    Expanded(
                      flex: 2,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF0369A1).withOpacity(0.2) : const Color(0xFFE0F2FE),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFF0284C7).withOpacity(0.4)),
                          ),
                          child: Text(
                            '${_numFmt.format(contract.lotSize)} Qty',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF0284C7)),
                          ),
                        ),
                      ),
                    ),

                    // Total Contract Value
                    Expanded(
                      flex: 2,
                      child: Text(
                        _currencyFmt.format(contractVal),
                        textAlign: TextAlign.right,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: textMain),
                      ),
                    ),

                    // Action Buttons [ BUY FUT ] [ SELL FUT ]
                    Expanded(
                      flex: 3,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0284C7),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              elevation: 0,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                            ),
                            onPressed: () => _openFuturesOrderTicket(contract, 'BUY'),
                            child: const Text('BUY FUT', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11)),
                          ),
                          const SizedBox(width: 6),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFDC2626),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              elevation: 0,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                            ),
                            onPressed: () => _openFuturesOrderTicket(contract, 'SELL'),
                            child: const Text('SELL FUT', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildFuturesStrategiesSection(
    List<FuturesContractItem> filtered,
    bool isDark,
    Color cardBg,
    Color borderCol,
    Color textMain,
    Color textSub,
  ) {
    final activeFut = filtered.isNotEmpty
        ? filtered.first
        : (_allFutures.isNotEmpty
            ? _allFutures.first
            : const FuturesContractItem(
                symbol: 'NIFTY FUT',
                displayName: 'NIFTY FUT',
                underlying: 'NIFTY',
                category: 'INDEX',
                expiry: 'Current Month',
                exchange: 'NFO',
                baseLtp: 25300.0,
                spotLtp: 25275.0,
                prevClose: 25200.0,
                lotSize: 75,
                volume: 100000,
                oiLakh: 25.0,
              ));
    final futSym = activeFut.symbol;
    final futLot = activeFut.lotSize;
    final futLtp = _getLiveLtp(activeFut);

    final instStrategies = [
      {
        'id': 'FUT-BRK-${activeFut.underlying}',
        'name': 'Futures Breakout Rider',
        'legs': '$futSym · Supertrend(10,3) + VWAP (${activeFut.expiry})',
        'symbol': futSym,
        'side': 'BUY',
        'price': futLtp,
        'cap': 145000.0,
        'col': const Color(0xFF059669),
      },
      {
        'id': 'FUT-PULL-${activeFut.underlying}',
        'name': 'EMA(9/21) Pullback Pro',
        'legs': '$futSym · EMA(9/21) + RSI(14) Trend (${activeFut.expiry})',
        'symbol': futSym,
        'side': 'BUY',
        'price': futLtp,
        'cap': 135000.0,
        'col': const Color(0xFF0284C7),
      },
      {
        'id': 'FUT-HEDGE-${activeFut.underlying}',
        'name': 'Protected FUT + PE Hedge',
        'legs': 'Long $futSym + ATM PE Hedge (${activeFut.expiry})',
        'symbol': futSym,
        'side': 'BUY',
        'price': futLtp,
        'cap': 160000.0,
        'col': const Color(0xFF7C3AED),
      },
    ];

    final indexFutStrategies = [
      {
        'sector': 'NIFTY FUT',
        'id': 'FM-IDX-NIFTY-ST',
        'name': 'NIFTY FUT Institutional VWAP + EMA(9/21) Rider',
        'symbol': 'NIFTY-FUT',
        'legs': 'NIFTY FUT · VWAP + EMA(9/21) + Vol Surge (Monthly)',
        'side': 'BUY',
        'price': LiveMarketDataService().getQuote('NIFTY')?.ltp ?? 25275.0,
        'qty': 75,
        'cap': 145000.0,
        'col': const Color(0xFF059669),
      },
      {
        'sector': 'BANKNIFTY FUT',
        'id': 'FM-IDX-BNF-ORB',
        'name': 'BANKNIFTY FUT 9:20 ORB + ADX(14) Breakout',
        'symbol': 'BANKNIFTY-FUT',
        'legs': 'BANKNIFTY FUT · 15m ORB High/Low + ADX > 25 (Monthly)',
        'side': 'BUY',
        'price': LiveMarketDataService().getQuote('BANKNIFTY')?.ltp ?? 62850.0,
        'qty': 30,
        'cap': 175000.0,
        'col': const Color(0xFFD97706),
      },
      {
        'sector': 'FINNIFTY FUT',
        'id': 'FM-IDX-FIN-SCALP',
        'name': 'FINNIFTY FUT Double-Candle Trend Momentum',
        'symbol': 'FINNIFTY-FUT',
        'legs': 'FINNIFTY FUT · 2nd Green Higher Close + RSI > 58',
        'side': 'BUY',
        'price': LiveMarketDataService().getQuote('FINNIFTY')?.ltp ?? 24800.0,
        'qty': 65,
        'cap': 135000.0,
        'col': const Color(0xFF2563EB),
      },
      {
        'sector': 'MIDCPNIFTY FUT',
        'id': 'FM-IDX-MID-SQZ',
        'name': 'MIDCPNIFTY FUT Bollinger Squeeze + Volume Pro',
        'symbol': 'MIDCPNIFTY-FUT',
        'legs': 'MIDCPNIFTY FUT · BB Squeeze Breakout + 2x Vol',
        'side': 'BUY',
        'price': LiveMarketDataService().getQuote('MIDCPNIFTY')?.ltp ?? 12950.0,
        'qty': 120,
        'cap': 125000.0,
        'col': const Color(0xFF7C3AED),
      },
      {
        'sector': 'NIFTY FUT',
        'id': 'FM-IDX-NIFTY-PB',
        'name': 'NIFTY FUT Smart Money VWAP Pullback + MACD',
        'symbol': 'NIFTY-FUT',
        'legs': 'NIFTY FUT · VWAP Bounce + MACD Cross (Monthly)',
        'side': 'BUY',
        'price': LiveMarketDataService().getQuote('NIFTY')?.ltp ?? 25275.0,
        'qty': 75,
        'cap': 140000.0,
        'col': const Color(0xFF0284C7),
      },
      {
        'sector': 'BANKNIFTY FUT',
        'id': 'FM-IDX-BNF-TREND',
        'name': 'BANKNIFTY FUT Supertrend(10,3) High-Profit',
        'symbol': 'BANKNIFTY-FUT',
        'legs': 'BANKNIFTY FUT · Supertrend Flip + VWAP Align',
        'side': 'BUY',
        'price': LiveMarketDataService().getQuote('BANKNIFTY')?.ltp ?? 62850.0,
        'qty': 30,
        'cap': 165000.0,
        'col': const Color(0xFF0F766E),
      },
    ];

    final stockFutStrategies = [
      {
        'sector': 'RELIANCE FUT',
        'id': 'FM-STK-REL',
        'name': 'RELIANCE FUT Institutional VWAP + 2x Vol Pro',
        'symbol': 'RELIANCE-FUT',
        'legs': 'RELIANCE FUT · VWAP + EMA(9/21) Breakout (Monthly)',
        'side': 'BUY',
        'price': LiveMarketDataService().getQuote('RELIANCE')?.ltp ?? 1235.0,
        'qty': 500,
        'cap': 165000.0,
        'col': const Color(0xFF059669),
      },
      {
        'sector': 'SBIN FUT',
        'id': 'FM-STK-SBIN',
        'name': 'SBIN FUT 15m ORB + Supertrend(10,3) Rider',
        'symbol': 'SBIN-FUT',
        'legs': 'SBIN FUT · 15m ORB + Supertrend(10,3) + ADX > 25',
        'side': 'BUY',
        'price': LiveMarketDataService().getQuote('SBIN')?.ltp ?? 785.0,
        'qty': 750,
        'cap': 135000.0,
        'col': const Color(0xFF0284C7),
      },
      {
        'sector': 'HDFCBANK FUT',
        'id': 'FM-STK-HDFC',
        'name': 'HDFCBANK FUT EMA(9/21) + ADX Momentum',
        'symbol': 'HDFCBANK-FUT',
        'legs': 'HDFCBANK FUT · EMA(9>21) + RSI(14) > 58 (Monthly)',
        'side': 'BUY',
        'price': LiveMarketDataService().getQuote('HDFCBANK')?.ltp ?? 1720.0,
        'qty': 550,
        'cap': 155000.0,
        'col': const Color(0xFFD97706),
      },
      {
        'sector': 'TCS FUT',
        'id': 'FM-STK-TCS',
        'name': 'TCS FUT Opening Range Breakout + RSI Pro',
        'symbol': 'TCS-FUT',
        'legs': 'TCS FUT · ORB High/Low + Vol Surge (Monthly)',
        'side': 'BUY',
        'price': LiveMarketDataService().getQuote('TCS')?.ltp ?? 4120.0,
        'qty': 175,
        'cap': 145000.0,
        'col': const Color(0xFF2563EB),
      },
      {
        'sector': 'INFY FUT',
        'id': 'FM-STK-INFY',
        'name': 'INFY FUT Double-Candle Smart Money Scalper',
        'symbol': 'INFY-FUT',
        'legs': 'INFY FUT · 2nd Green Higher Close + MACD Cross',
        'side': 'BUY',
        'price': LiveMarketDataService().getQuote('INFY')?.ltp ?? 1860.0,
        'qty': 400,
        'cap': 140000.0,
        'col': const Color(0xFF7C3AED),
      },
      {
        'sector': 'ICICIBANK FUT',
        'id': 'FM-STK-ICICI',
        'name': 'ICICIBANK FUT VWAP Bounce + Trend Accelerator',
        'symbol': 'ICICIBANK-FUT',
        'legs': 'ICICIBANK FUT · VWAP Pullback + ADX(14) > 25',
        'side': 'BUY',
        'price': LiveMarketDataService().getQuote('ICICIBANK')?.ltp ?? 1295.0,
        'qty': 700,
        'cap': 150000.0,
        'col': const Color(0xFF0F766E),
      },
    ];

    final bestFutStrategies = _activeCategoryIndex == 1
        ? indexFutStrategies
        : (_activeCategoryIndex == 2
            ? stockFutStrategies
            : [
                ...indexFutStrategies.take(3),
                ...stockFutStrategies.take(3),
              ]);
    final String bestFutHeading = _activeCategoryIndex == 1
        ? 'Best Index Futures Profit Strategies (NIFTY, BANKNIFTY, FINNIFTY, MIDCPNIFTY)'
        : (_activeCategoryIndex == 2
            ? 'Best Stock Futures Profit Strategies (Top Liquid NSE Stock Futures)'
            : 'Best Futures Strategies Across Index & Stock Futures');
    final String bestFutSub = _activeCategoryIndex == 1
        ? 'Dedicated Index Futures Engine · +2% Target / -1% SL'
        : (_activeCategoryIndex == 2
            ? 'Dedicated Stock Futures Engine · +2% Target / -1% SL'
            : 'Index & Stock Futures · +2% Target / -1% SL');

    Future<void> deployAndExecuteLive(
      Map<String, dynamic> st,
      String targetSym,
      int mult,
      int baseQty,
    ) async {
      final nowIst = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
      final double baseCap = (st['cap'] as num?)?.toDouble() ?? 135000.0;
      final double capScaled = baseCap * mult;
      final double tgtInr = double.parse((capScaled * 0.02).toStringAsFixed(0));
      final double slInr = double.parse((capScaled * 0.01).toStringAsFixed(0));
      final int qtyScaled = baseQty * mult;
      final double price = (st['price'] as num).toDouble();
      final String side = st['side'] as String;
      final isMcx = targetSym.contains('CRUDE') || targetSym.contains('GOLD') || targetSym.contains('SILVER');
      final String useExch = isMcx ? 'MCX' : 'NFO';
      final liveRec = SavedAlgoStrategyRecord(
        id: 'LIVE-${st['id']}',
        name: st['name'] as String,
        instrument: targetSym,
        timeframe: '5m / Futures',
        strategyType: 'Futures Momentum',
        indicatorRule: '${st['legs']} (${mult}x) • Target +2.0% (+₹$tgtInr) / SL -1.0% (-₹$slInr)',
        qty: qtyScaled,
        lotMultiplier: mult,
        exchange: useExch,
        stopLossPct: 1.0,
        targetPct: 2.0,
        dailyTargetInr: tgtInr,
        dailyMaxLossInr: slInr,
        status: 'RUNNING',
        winRate: 74.0,
        capitalRequired: '₹${NumberFormat('#,##,##0').format(baseCap.round())} MIS',
        createdAt: nowIst.toIso8601String(),
      );
      StrategyEngineService.saveStrategy(liveRec, isPaper: false);
      StrategyEngineService.setAutoExecuteArmed(true, isPaper: false);

      final engine = CopyTradingEngine()..syncWithStorage();
      final receipt = await engine.replicateTrade(
        symbol: targetSym,
        side: side,
        baseQty: qtyScaled,
        price: price,
        exchange: useExch,
        lotSize: baseQty,
      );
      if (!mounted) return;
      if (receipt.tradeId == 'ERR-NO-BROKER') {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('⚡ Saved "${st['name']}" (${mult}x) to Auto Trading (RUNNING)! Connect a broker or place Live order below.'),
            backgroundColor: const Color(0xFF059669),
          ),
        );
        OrderPlacementTicketDialog.show(context, symbol: targetSym, side: side, ltp: price, lotSize: qtyScaled, category: 'FUTURES');
        return;
      }
      if (receipt.totalAccountsFilled > 0) {
        StrategyEngineService.markStrategyInTrade(liveRec.id, symbol: targetSym, side: side);
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('⚡ LIVE EXECUTED "${st['name']}" ($targetSym × $qtyScaled · ${mult}x) on ${receipt.totalAccountsFilled}/${receipt.totalAccountsTargeted} brokers & added to Auto Trading!'),
          backgroundColor: const Color(0xFF059669),
        ),
      );
      CopyTradeReceiptDialog.show(context, receipt);
    }

    void saveAndNotifyPaper(Map<String, dynamic> st, String targetSym, int mult, int baseQty) {
      final nowIst = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
      final double baseCap = (st['cap'] as num?)?.toDouble() ?? 135000.0;
      final double capScaled = baseCap * mult;
      final double tgtInr = double.parse((capScaled * 0.02).toStringAsFixed(0));
      final double slInr = double.parse((capScaled * 0.01).toStringAsFixed(0));
      final isMcx = targetSym.contains('CRUDE') || targetSym.contains('GOLD') || targetSym.contains('SILVER');
      final rec = SavedAlgoStrategyRecord(
        id: 'PPR-${st['id']}',
        name: st['name'] as String,
        instrument: targetSym,
        timeframe: '5m / Futures',
        strategyType: 'Futures Momentum',
        indicatorRule: '${st['legs']} (${mult}x) • Target +2.0% (+₹$tgtInr) / SL -1.0% (-₹$slInr)',
        qty: baseQty * mult,
        lotMultiplier: mult,
        exchange: isMcx ? 'MCX' : 'NFO',
        stopLossPct: 1.0,
        targetPct: 2.0,
        dailyTargetInr: tgtInr,
        dailyMaxLossInr: slInr,
        status: 'RUNNING',
        winRate: 74.0,
        capitalRequired: '₹${NumberFormat('#,##,##0').format(baseCap.round())} MIS',
        createdAt: nowIst.toIso8601String(),
      );
      StrategyEngineService.saveStrategy(rec, isPaper: true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('🧪 Saved "${st['name']}" (${mult}x) to Paper Trading with +2% Target (+₹${tgtInr.round()}) / -1% SL (-₹${slInr.round()})!'),
          backgroundColor: const Color(0xFFD97706),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            Text('1-Click Institutional Futures Strategies ($futSym · Lot $futLot)', style: TextStyle(color: textMain, fontSize: 15, fontWeight: FontWeight.w900)),
            const Text('Capital Protected (+2.0% Target / -1.0% SL)', style: TextStyle(color: Color(0xFF10B981), fontSize: 11, fontWeight: FontWeight.bold)),
          ],
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final cardW = constraints.maxWidth > 900 ? (constraints.maxWidth - 24) / 3 : constraints.maxWidth;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: instStrategies.map((st) {
                final sid = st['id'] as String;
                final mult = _futuresStrategyMultipliers[sid] ?? 1;
                final col = st['col'] as Color;
                final legs = st['legs'] as String;
                final price = (st['price'] as num).toDouble();
                final side = st['side'] as String;
                final targetSym = st['symbol'] as String;
                final scaledCap = ((st['cap'] as num).toDouble()) * mult;
                final tgtInr = (scaledCap * 0.02).round();
                final slInr = (scaledCap * 0.01).round();
                final qtyScaled = futLot * mult;
                return Container(
                  width: cardW,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: col.withOpacity(0.45))),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(child: Text(st['name'] as String, style: TextStyle(color: col, fontSize: 12.5, fontWeight: FontWeight.w900), overflow: TextOverflow.ellipsis)),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              InkWell(
                                onTap: () => saveAndNotifyPaper(st, targetSym, mult, futLot),
                                borderRadius: BorderRadius.circular(5),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                  decoration: BoxDecoration(color: const Color(0xFFD97706), borderRadius: BorderRadius.circular(5)),
                                  child: const Text('Paper 🧪', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900)),
                                ),
                              ),
                              const SizedBox(width: 5),
                              InkWell(
                                onTap: () => deployAndExecuteLive(st, targetSym, mult, futLot),
                                borderRadius: BorderRadius.circular(5),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(5)),
                                  child: const Text('Live ⚡', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900)),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(legs, style: TextStyle(color: textMain, fontSize: 12.5, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 3),
                      Text('Cap ₹${NumberFormat('#,##,##0').format(scaledCap.round())} · Tgt 2% (+₹$tgtInr) · SL 1% (-₹$slInr)', style: TextStyle(color: textSub, fontSize: 10.5)),
                      const SizedBox(height: 6),
                      Row(
                        children: [1, 2, 3, 5].map((m) {
                          final isSel = m == mult;
                          return Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: InkWell(
                              onTap: () => setState(() => _futuresStrategyMultipliers[sid] = m),
                              borderRadius: BorderRadius.circular(4),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: isSel ? const Color(0xFF059669) : (isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9)),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: isSel ? const Color(0xFF059669) : borderCol),
                                ),
                                child: Text('${m}x', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: isSel ? Colors.white : textSub)),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                );
              }).toList(),
            );
          },
        ),
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            Text(bestFutHeading, style: TextStyle(color: textMain, fontSize: 14.5, fontWeight: FontWeight.w900)),
            Text(bestFutSub, style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 11, fontWeight: FontWeight.bold)),
          ],
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final cardW = constraints.maxWidth > 900 ? (constraints.maxWidth - 24) / 3 : constraints.maxWidth;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: bestFutStrategies.map((st) {
                final sid = st['id'] as String;
                final mult = _futuresStrategyMultipliers[sid] ?? 1;
                final col = st['col'] as Color;
                final targetSym = st['symbol'] as String;
                final legs = st['legs'] as String;
                final price = (st['price'] as num).toDouble();
                final side = st['side'] as String;
                final baseQty = st['qty'] as int;
                final qtyScaled = baseQty * mult;
                final scaledCap = ((st['cap'] as num).toDouble()) * mult;
                final tgtInr = (scaledCap * 0.02).round();
                final slInr = (scaledCap * 0.01).round();
                final isMcx = targetSym.contains('CRUDE') || targetSym.contains('GOLD') || targetSym.contains('SILVER');
                return Container(
                  width: cardW,
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: col.withOpacity(0.45))),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(color: col.withOpacity(0.14), borderRadius: BorderRadius.circular(4)),
                            child: Text(st['sector'] as String, style: TextStyle(color: col, fontSize: 9.5, fontWeight: FontWeight.w900)),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              InkWell(
                                onTap: () => saveAndNotifyPaper(st, targetSym, mult, baseQty),
                                borderRadius: BorderRadius.circular(5),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                  decoration: BoxDecoration(color: const Color(0xFFD97706), borderRadius: BorderRadius.circular(5)),
                                  child: const Text('Paper 🧪', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900)),
                                ),
                              ),
                              const SizedBox(width: 5),
                              InkWell(
                                onTap: () => deployAndExecuteLive(st, targetSym, mult, baseQty),
                                borderRadius: BorderRadius.circular(5),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(5)),
                                  child: const Text('Live ⚡', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900)),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(st['name'] as String, style: TextStyle(color: textMain, fontSize: 12.5, fontWeight: FontWeight.w900), maxLines: 1, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 2),
                      Text(legs, style: TextStyle(color: col, fontSize: 10.5, fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 2),
                      Text('Qty $qtyScaled · Cap ₹${NumberFormat('#,##,##0').format(scaledCap.round())} · Tgt +2% (₹$tgtInr) / SL -1% (₹$slInr)', style: TextStyle(color: textSub, fontSize: 10), maxLines: 2, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 6),
                      Row(
                        children: [1, 2, 3, 5].map((m) {
                          final isSel = m == mult;
                          return Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: InkWell(
                              onTap: () => setState(() => _futuresStrategyMultipliers[sid] = m),
                              borderRadius: BorderRadius.circular(4),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: isSel ? const Color(0xFF059669) : (isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9)),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: isSel ? const Color(0xFF059669) : borderCol),
                                ),
                                child: Text('${m}x', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: isSel ? Colors.white : textSub)),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }
}
