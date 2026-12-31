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
import 'main_dashboard_screen.dart';

/// CommodityMarketView
/// Panchayagnam MCX, NCDEX & NSE Commodity Derivatives Terminal
/// Inspired by Angel One's clean Future Chain + Options Watchlist (ITM/ATM/OTM)
/// upgraded to institutional trading-floor standards:
/// - 24 Commodities across Energy, Bullion, Base Metals (Nickel, Zinc, Copper, Aluminium, Lead, Steel) & Agri
/// - Exchange selector (MCX | NSE) & Expiry selector (Nov | Dec | Jan)
/// - Live 1.1s Future Chain card with embedded sparkline, Day Range bar, Bid/Ask pressure, CHARTS & OPTION CHAIN
/// - MCX Expiry Term Curve (Nov/Dec/Jan) + Lot Economics & Tick Value Calculator
/// - Live-priced 1-Click Commodity Strategy Strip (ATM Straddle, Bull Call Spread, Futures Hedge)
/// - OHLC Candlestick Chart Modal (5m/15m/1H/4H/1D) & Visual OI-Bar Dual-Side Option Chain Modal
class CommodityMarketView extends StatefulWidget {
  final int initialCommodityIndex;
  final bool initialShowOptionChain;
  final String? initialCategory;

  const CommodityMarketView({
    super.key,
    this.initialCommodityIndex = 0,
    this.initialShowOptionChain = false,
    this.initialCategory,
  });

  @override
  State<CommodityMarketView> createState() => _CommodityMarketViewState();
}

class _CommodityMarketViewState extends State<CommodityMarketView> {
  final TextEditingController _searchCtrl = TextEditingController();
  final math.Random _rand = math.Random();
  Timer? _tickTimer;
  DateTime _now = DateTime.now();

  late int _selectedCommodityIdx;
  String _selectedCategory = 'ALL'; // ALL | Energy | Bullion | Base Metals | Agri & Spices
  String _selectedExchange = 'MCX'; // MCX | NSE
  String _selectedExpiry = ''; // Dynamically initialized per active commodity contract schedule
  String _optionTypeMode = 'CALL'; // CALL | PUT | BOTH
  final Map<String, List<Map<String, dynamic>>> _liveMcxOptionChains = {};
  final Map<String, String> _liveMcxOptionExpiries = {};
  final Map<String, int> _liveMcxOptionLots = {};
  String _strikeFilter = '';
  String _commodityFilter = '';
  int _calcLots = 1;
  final Map<String, int> _commodityMultipliers = {}; // Client 1x, 2x, 3x, 5x choice per strategy

  late List<Map<String, dynamic>> _commodities;

  @override
  void initState() {
    super.initState();
    _initCommodityUniverse();
    _selectedCommodityIdx = widget.initialCommodityIndex.clamp(0, _commodities.length - 1);
    if (widget.initialCategory != null && widget.initialCategory!.isNotEmpty) {
      _selectedCategory = widget.initialCategory!;
      final firstMatch = _commodities.indexWhere((c) => c['category'] == _selectedCategory);
      if (firstMatch != -1 && widget.initialCommodityIndex == 0) {
        _selectedCommodityIdx = firstMatch;
      }
    }
    LiveMarketDataService().addListener(_syncLiveCommodities);
    LiveMarketDataService().start();
    LiveMarketDataService().fetchCommoditiesNow(force: true);
    _syncLiveCommodities();
    _startLiveTicks();

    if (widget.initialShowOptionChain) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showFullOptionChainModal(context);
      });
    }
  }

  void _initCommodityUniverse() {
    _commodities = [
      // ── Energy ──
      {
        'category': 'Energy',
        'tabName': 'Crude Oil',
        'symbol': 'CRUDEOIL',
        'unit': '100 bbl',
        'lot': 100,
        'tickPerPoint': 100.0,
        'marginPerLot': 142500.0,
        'spot': 8229.00,
        'prevClose': 8180.50,
        'high': 8268.00,
        'low': 8135.00,
        'oi': '28.4L',
        'vol': '44.2K',
        'pcr': 1.14,
        'step': 50,
        'atm': 8250,
        'ivBase': 30.2,
        'flash': 0,
        'buyPressure': 0.64,
        'spark': [0.70, 0.64, 0.66, 0.54, 0.50, 0.55, 0.42, 0.36, 0.38, 0.25, 0.21, 0.17],
        'presetCalls': {8150: 314.80, 8200: 287.30, 8250: 264.70, 8300: 241.70, 8350: 217.40},
      },
      {
        'category': 'Energy',
        'tabName': 'Natural Gas',
        'symbol': 'NATURALGAS',
        'unit': '1250 mmBtu',
        'lot': 1250,
        'tickPerPoint': 1250.0,
        'marginPerLot': 118000.0,
        'spot': 248.40,
        'prevClose': 242.10,
        'high': 252.80,
        'low': 240.50,
        'oi': '41.8L',
        'vol': '89.5K',
        'pcr': 0.96,
        'step': 5,
        'atm': 250,
        'ivBase': 46.5,
        'flash': 0,
        'buyPressure': 0.59,
        'spark': [0.76, 0.68, 0.72, 0.59, 0.52, 0.48, 0.43, 0.37, 0.31, 0.27, 0.22, 0.18],
        'presetCalls': <int, double>{},
      },
      {
        'category': 'Bullion',
        'tabName': 'Gold',
        'symbol': 'GOLD',
        'unit': '1 Kg (₹/10g)',
        'lot': 100,
        'tickPerPoint': 100.0,
        'marginPerLot': 585000.0,
        'spot': 76450.00,
        'prevClose': 76120.00,
        'high': 76680.00,
        'low': 75980.00,
        'oi': '18.9L',
        'vol': '12.4K',
        'pcr': 1.28,
        'step': 500,
        'atm': 76500,
        'ivBase': 14.8,
        'flash': 0,
        'buyPressure': 0.68,
        'spark': [0.72, 0.66, 0.60, 0.55, 0.51, 0.46, 0.41, 0.35, 0.30, 0.24, 0.20, 0.16],
        'presetCalls': <int, double>{},
      },
      {
        'category': 'Bullion',
        'tabName': 'Silver',
        'symbol': 'SILVER',
        'unit': '30 Kg',
        'lot': 30,
        'tickPerPoint': 30.0,
        'marginPerLot': 248000.0,
        'spot': 91240.00,
        'prevClose': 90480.00,
        'high': 91800.00,
        'low': 90120.00,
        'oi': '24.5L',
        'vol': '19.8K',
        'pcr': 1.19,
        'step': 500,
        'atm': 91000,
        'ivBase': 22.4,
        'flash': 0,
        'buyPressure': 0.62,
        'spark': [0.78, 0.72, 0.64, 0.61, 0.54, 0.47, 0.39, 0.34, 0.28, 0.22, 0.19, 0.14],
        'presetCalls': <int, double>{},
      },
      {
        'category': 'Energy',
        'tabName': 'Crude Oil Mini',
        'symbol': 'CRUDEOILM',
        'unit': '10 bbl',
        'lot': 10,
        'tickPerPoint': 10.0,
        'marginPerLot': 25000.0,
        'spot': 8231.00,
        'prevClose': 8182.00,
        'high': 8270.00,
        'low': 8138.00,
        'oi': '14.2L',
        'vol': '62.1K',
        'pcr': 1.12,
        'step': 50,
        'atm': 8250,
        'ivBase': 30.4,
        'flash': 0,
        'buyPressure': 0.63,
        'spark': [0.69, 0.63, 0.65, 0.53, 0.49, 0.54, 0.41, 0.35, 0.37, 0.24, 0.20, 0.16],
        'presetCalls': {8150: 316.20, 8200: 288.50, 8250: 265.10, 8300: 242.40, 8350: 218.00},
      },
      {
        'category': 'Energy',
        'tabName': 'NatGas Mini',
        'symbol': 'NATGASMINI',
        'unit': '250 mmBtu',
        'lot': 250,
        'tickPerPoint': 250.0,
        'marginPerLot': 25000.0,
        'spot': 251.00,
        'prevClose': 253.70,
        'high': 255.00,
        'low': 249.50,
        'oi': '19.4L',
        'vol': '51.2K',
        'pcr': 0.99,
        'step': 5,
        'atm': 250,
        'ivBase': 45.8,
        'flash': 0,
        'buyPressure': 0.58,
        'spark': [0.74, 0.66, 0.70, 0.58, 0.50, 0.47, 0.42, 0.36, 0.30, 0.25, 0.20, 0.16],
        'presetCalls': <int, double>{},
      },
      {
        'category': 'Bullion',
        'tabName': 'Gold Mini',
        'symbol': 'GOLDM',
        'unit': '100 g (₹/10g)',
        'lot': 10,
        'tickPerPoint': 10.0,
        'marginPerLot': 120000.0,
        'spot': 123061.00,
        'prevClose': 122200.00,
        'high': 123500.00,
        'low': 122100.00,
        'oi': '12.6L',
        'vol': '28.3K',
        'pcr': 1.22,
        'step': 500,
        'atm': 123000,
        'ivBase': 15.1,
        'flash': 0,
        'buyPressure': 0.66,
        'spark': [0.71, 0.65, 0.59, 0.54, 0.50, 0.45, 0.40, 0.34, 0.29, 0.23, 0.19, 0.15],
        'presetCalls': <int, double>{},
      },
      {
        'category': 'Bullion',
        'tabName': 'Gold Guinea',
        'symbol': 'GOLDGUINEA',
        'unit': '8 g (₹/8g)',
        'lot': 1,
        'tickPerPoint': 1.0,
        'marginPerLot': 5200.0,
        'spot': 61280.00,
        'prevClose': 61020.00,
        'high': 61490.00,
        'low': 60880.00,
        'oi': '6.4L',
        'vol': '15.2K',
        'pcr': 1.18,
        'step': 500,
        'atm': 61500,
        'ivBase': 15.4,
        'flash': 0,
        'buyPressure': 0.63,
        'spark': [0.70, 0.64, 0.60, 0.53, 0.49, 0.44, 0.39, 0.33, 0.28, 0.22, 0.18, 0.14],
        'presetCalls': <int, double>{},
      },
      {
        'category': 'Bullion',
        'tabName': 'Gold Petal',
        'symbol': 'GOLDPETAL',
        'unit': '1 g (₹/1g)',
        'lot': 1,
        'tickPerPoint': 1.0,
        'marginPerLot': 680.0,
        'spot': 7685.00,
        'prevClose': 7648.00,
        'high': 7710.00,
        'low': 7625.00,
        'oi': '9.8L',
        'vol': '38.4K',
        'pcr': 1.25,
        'step': 100,
        'atm': 7700,
        'ivBase': 14.9,
        'flash': 0,
        'buyPressure': 0.67,
        'spark': [0.73, 0.67, 0.61, 0.56, 0.51, 0.46, 0.41, 0.35, 0.29, 0.24, 0.20, 0.16],
        'presetCalls': <int, double>{},
      },
      {
        'category': 'Bullion',
        'tabName': 'Silver Mini',
        'symbol': 'SILVERM',
        'unit': '5 Kg',
        'lot': 5,
        'tickPerPoint': 5.0,
        'marginPerLot': 120000.0,
        'spot': 152281.00,
        'prevClose': 146938.00,
        'high': 153100.00,
        'low': 148500.00,
        'oi': '16.8L',
        'vol': '31.7K',
        'pcr': 1.16,
        'step': 1000,
        'atm': 152000,
        'ivBase': 22.8,
        'flash': 0,
        'buyPressure': 0.61,
        'spark': [0.77, 0.71, 0.63, 0.60, 0.53, 0.46, 0.38, 0.33, 0.27, 0.21, 0.18, 0.13],
        'presetCalls': <int, double>{},
      },
      {
        'category': 'Bullion',
        'tabName': 'Silver Micro',
        'symbol': 'SILVERMIC',
        'unit': '1 Kg',
        'lot': 1,
        'tickPerPoint': 1.0,
        'marginPerLot': 8650.0,
        'spot': 91195.00,
        'prevClose': 90440.00,
        'high': 91740.00,
        'low': 90060.00,
        'oi': '21.3L',
        'vol': '49.6K',
        'pcr': 1.15,
        'step': 500,
        'atm': 91000,
        'ivBase': 23.0,
        'flash': 0,
        'buyPressure': 0.60,
        'spark': [0.76, 0.70, 0.62, 0.59, 0.52, 0.45, 0.37, 0.32, 0.26, 0.20, 0.17, 0.12],
        'presetCalls': <int, double>{},
      },
      // ── Base Metals ──
      {
        'category': 'Base Metals',
        'tabName': 'Copper',
        'symbol': 'COPPER',
        'unit': '2500 Kg',
        'lot': 2500,
        'tickPerPoint': 2500.0,
        'marginPerLot': 164000.0,
        'spot': 842.60,
        'prevClose': 836.40,
        'high': 848.10,
        'low': 833.20,
        'oi': '9.4L',
        'vol': '14.6K',
        'pcr': 1.04,
        'step': 10,
        'atm': 840,
        'ivBase': 19.6,
        'flash': 0,
        'buyPressure': 0.55,
        'spark': [0.68, 0.62, 0.58, 0.55, 0.51, 0.48, 0.44, 0.39, 0.36, 0.32, 0.28, 0.24],
        'presetCalls': <int, double>{},
      },
      {
        'category': 'Base Metals',
        'tabName': 'Nickel',
        'symbol': 'NICKEL',
        'unit': '1500 Kg',
        'lot': 1500,
        'tickPerPoint': 1500.0,
        'marginPerLot': 178000.0,
        'spot': 1428.50,
        'prevClose': 1412.80,
        'high': 1441.20,
        'low': 1406.00,
        'oi': '11.8L',
        'vol': '18.4K',
        'pcr': 1.08,
        'step': 20,
        'atm': 1420,
        'ivBase': 24.5,
        'flash': 0,
        'buyPressure': 0.61,
        'spark': [0.74, 0.69, 0.64, 0.60, 0.55, 0.49, 0.43, 0.38, 0.33, 0.29, 0.24, 0.19],
        'presetCalls': <int, double>{},
      },
      {
        'category': 'Base Metals',
        'tabName': 'Zinc',
        'symbol': 'ZINC',
        'unit': '5000 Kg',
        'lot': 5000,
        'tickPerPoint': 5000.0,
        'marginPerLot': 132000.0,
        'spot': 284.20,
        'prevClose': 281.90,
        'high': 286.50,
        'low': 280.10,
        'oi': '7.2L',
        'vol': '8.9K',
        'pcr': 0.98,
        'step': 5,
        'atm': 285,
        'ivBase': 18.2,
        'flash': 0,
        'buyPressure': 0.53,
        'spark': [0.66, 0.63, 0.59, 0.57, 0.52, 0.49, 0.46, 0.42, 0.39, 0.35, 0.31, 0.28],
        'presetCalls': <int, double>{},
      },
      {
        'category': 'Base Metals',
        'tabName': 'Zinc Mini',
        'symbol': 'ZINCMINI',
        'unit': '1000 Kg',
        'lot': 1000,
        'tickPerPoint': 1000.0,
        'marginPerLot': 26800.0,
        'spot': 284.35,
        'prevClose': 282.00,
        'high': 286.60,
        'low': 280.30,
        'oi': '5.9L',
        'vol': '11.4K',
        'pcr': 1.01,
        'step': 5,
        'atm': 285,
        'ivBase': 18.4,
        'flash': 0,
        'buyPressure': 0.54,
        'spark': [0.65, 0.62, 0.58, 0.55, 0.51, 0.48, 0.45, 0.41, 0.38, 0.34, 0.30, 0.27],
        'presetCalls': <int, double>{},
      },
      {
        'category': 'Base Metals',
        'tabName': 'Aluminium',
        'symbol': 'ALUMINIUM',
        'unit': '5000 Kg',
        'lot': 5000,
        'tickPerPoint': 5000.0,
        'marginPerLot': 108000.0,
        'spot': 242.80,
        'prevClose': 240.95,
        'high': 244.90,
        'low': 239.60,
        'oi': '8.6L',
        'vol': '12.1K',
        'pcr': 1.05,
        'step': 5,
        'atm': 245,
        'ivBase': 17.8,
        'flash': 0,
        'buyPressure': 0.57,
        'spark': [0.69, 0.65, 0.61, 0.57, 0.53, 0.49, 0.45, 0.41, 0.37, 0.33, 0.28, 0.24],
        'presetCalls': <int, double>{},
      },
      {
        'category': 'Base Metals',
        'tabName': 'Lead',
        'symbol': 'LEAD',
        'unit': '5000 Kg',
        'lot': 5000,
        'tickPerPoint': 5000.0,
        'marginPerLot': 89500.0,
        'spot': 186.40,
        'prevClose': 185.10,
        'high': 188.20,
        'low': 184.40,
        'oi': '4.8L',
        'vol': '6.7K',
        'pcr': 0.94,
        'step': 5,
        'atm': 185,
        'ivBase': 16.5,
        'flash': 0,
        'buyPressure': 0.51,
        'spark': [0.64, 0.61, 0.58, 0.55, 0.52, 0.49, 0.47, 0.44, 0.41, 0.38, 0.35, 0.32],
        'presetCalls': <int, double>{},
      },
      {
        'category': 'Base Metals',
        'tabName': 'Steel Rebar',
        'symbol': 'STEELREBAR',
        'unit': '5 MT',
        'lot': 5,
        'tickPerPoint': 5.0,
        'marginPerLot': 28500.0,
        'spot': 46850.00,
        'prevClose': 46520.00,
        'high': 47120.00,
        'low': 46340.00,
        'oi': '3.9L',
        'vol': '5.4K',
        'pcr': 1.02,
        'step': 500,
        'atm': 47000,
        'ivBase': 15.2,
        'flash': 0,
        'buyPressure': 0.56,
        'spark': [0.68, 0.64, 0.60, 0.56, 0.52, 0.48, 0.44, 0.40, 0.36, 0.32, 0.29, 0.25],
        'presetCalls': <int, double>{},
      },
      // ── Agri & Spices ──
      {
        'category': 'Agri & Spices',
        'tabName': 'Cotton Candy',
        'symbol': 'COTTONCNDY',
        'unit': '48 Candy',
        'lot': 48,
        'tickPerPoint': 48.0,
        'marginPerLot': 94000.0,
        'spot': 56420.00,
        'prevClose': 56080.00,
        'high': 56750.00,
        'low': 55920.00,
        'oi': '3.2L',
        'vol': '4.1K',
        'pcr': 1.06,
        'step': 500,
        'atm': 56500,
        'ivBase': 19.0,
        'flash': 0,
        'buyPressure': 0.58,
        'spark': [0.71, 0.67, 0.63, 0.59, 0.54, 0.50, 0.46, 0.41, 0.37, 0.32, 0.27, 0.23],
        'presetCalls': <int, double>{},
      },
      {
        'category': 'Agri & Spices',
        'tabName': 'Mentha Oil',
        'symbol': 'MENTHAOIL',
        'unit': '360 Kg',
        'lot': 360,
        'tickPerPoint': 360.0,
        'marginPerLot': 44500.0,
        'spot': 938.50,
        'prevClose': 931.20,
        'high': 945.00,
        'low': 928.40,
        'oi': '2.7L',
        'vol': '3.8K',
        'pcr': 1.03,
        'step': 10,
        'atm': 940,
        'ivBase': 17.5,
        'flash': 0,
        'buyPressure': 0.55,
        'spark': [0.68, 0.64, 0.60, 0.57, 0.53, 0.49, 0.46, 0.42, 0.39, 0.35, 0.30, 0.26],
        'presetCalls': <int, double>{},
      },
      {
        'category': 'Agri & Spices',
        'tabName': 'Jeera',
        'symbol': 'JEERAUNJHA',
        'unit': '3 MT (₹/100kg)',
        'lot': 30,
        'tickPerPoint': 30.0,
        'marginPerLot': 68000.0,
        'spot': 24680.00,
        'prevClose': 24410.00,
        'high': 24890.00,
        'low': 24320.00,
        'oi': '4.4L',
        'vol': '5.9K',
        'pcr': 1.11,
        'step': 200,
        'atm': 24600,
        'ivBase': 25.4,
        'flash': 0,
        'buyPressure': 0.62,
        'spark': [0.75, 0.69, 0.64, 0.59, 0.53, 0.47, 0.41, 0.36, 0.31, 0.26, 0.21, 0.17],
        'presetCalls': <int, double>{},
      },
      {
        'category': 'Agri & Spices',
        'tabName': 'Turmeric',
        'symbol': 'TMCFGRNZM',
        'unit': '5 MT (₹/100kg)',
        'lot': 50,
        'tickPerPoint': 50.0,
        'marginPerLot': 61000.0,
        'spot': 13920.00,
        'prevClose': 13780.00,
        'high': 14060.00,
        'low': 13690.00,
        'oi': '3.8L',
        'vol': '4.6K',
        'pcr': 1.07,
        'step': 200,
        'atm': 14000,
        'ivBase': 23.1,
        'flash': 0,
        'buyPressure': 0.59,
        'spark': [0.72, 0.66, 0.61, 0.57, 0.51, 0.47, 0.42, 0.37, 0.32, 0.28, 0.24, 0.20],
        'presetCalls': <int, double>{},
      },
      {
        'category': 'Agri & Spices',
        'tabName': 'Guar Seed',
        'symbol': 'GUARSEED10',
        'unit': '5 MT (₹/100kg)',
        'lot': 50,
        'tickPerPoint': 50.0,
        'marginPerLot': 38500.0,
        'spot': 5340.00,
        'prevClose': 5295.00,
        'high': 5385.00,
        'low': 5270.00,
        'oi': '6.1L',
        'vol': '9.2K',
        'pcr': 1.02,
        'step': 50,
        'atm': 5350,
        'ivBase': 21.0,
        'flash': 0,
        'buyPressure': 0.56,
        'spark': [0.70, 0.65, 0.61, 0.56, 0.52, 0.48, 0.44, 0.39, 0.35, 0.31, 0.27, 0.22],
        'presetCalls': <int, double>{},
      },
      {
        'category': 'Agri & Spices',
        'tabName': 'Castor Seed',
        'symbol': 'CASTOR',
        'unit': '5 MT (₹/100kg)',
        'lot': 50,
        'tickPerPoint': 50.0,
        'marginPerLot': 42000.0,
        'spot': 6415.00,
        'prevClose': 6370.00,
        'high': 6460.00,
        'low': 6345.00,
        'oi': '5.3L',
        'vol': '7.4K',
        'pcr': 1.04,
        'step': 50,
        'atm': 6400,
        'ivBase': 19.8,
        'flash': 0,
        'buyPressure': 0.57,
        'spark': [0.69, 0.64, 0.60, 0.55, 0.51, 0.47, 0.43, 0.39, 0.34, 0.30, 0.26, 0.21],
        'presetCalls': <int, double>{},
      },
    ];
  }

  void _syncLiveCommodities() {
    if (!mounted) return;
    final svc = LiveMarketDataService();
    bool updated = false;
    for (final c in _commodities) {
      final sym = (c['symbol'] ?? '').toString().toUpperCase();
      final q = svc.getCommodityQuote(sym);
      if (q != null && q.ltp > 0) {
        final prevSpot = (c['spot'] as num).toDouble();
        c['spot'] = q.ltp;
        c['prevClose'] = q.prevClose > 0 ? q.prevClose : q.ltp;
        c['high'] = q.high > 0 ? q.high : q.ltp;
        c['low'] = q.low > 0 ? q.low : q.ltp;
        if (q.volume > 0) {
          c['vol'] = q.volume >= 1000
              ? '${(q.volume / 1000.0).toStringAsFixed(1)}K'
              : '${q.volume}';
        }
        if (q.oi > 0) {
          c['oi'] = q.oi >= 100000
              ? '${(q.oi / 100000.0).toStringAsFixed(1)}L'
              : '${(q.oi / 1000.0).toStringAsFixed(1)}K';
        }
        final step = (c['step'] as num?)?.toInt() ?? 50;
        if (step > 0) {
          c['atm'] = ((q.ltp / step).round() * step);
        }
        // Clear old preset option prices when real live MCX price differs from template
        if (c['presetCalls'] is Map && (c['presetCalls'] as Map).isNotEmpty) {
          c['presetCalls'] = <int, double>{};
        }
        c['flash'] = q.ltp > prevSpot ? 1 : (q.ltp < prevSpot ? -1 : 0);
        updated = true;
      }
    }
    if (updated && mounted) {
      setState(() {
        _now = DateTime.now();
      });
    }
  }

  Future<void> _fetchLiveMcxOptionChain(String sym, {bool force = false}) async {
    final key = sym.trim().toUpperCase();
    final data = await LiveMarketDataService().fetchOptionChain(key, force: force);
    if (!mounted || data == null) return;
    final raw = data['strikes'];
    if (raw is! List || raw.isEmpty) return;

    final list = <Map<String, dynamic>>[];
    for (final s in raw) {
      if (s is! Map) continue;
      list.add(Map<String, dynamic>.from(s));
    }
    if (list.isNotEmpty && mounted) {
      setState(() {
        _liveMcxOptionChains[key] = list;
        final exp = (data['expiry'] ?? '').toString().trim();
        if (exp.isNotEmpty) _liveMcxOptionExpiries[key] = exp;
        final lSz = (data['lotSize'] as num?)?.toInt();
        if (lSz != null && lSz > 0) _liveMcxOptionLots[key] = lSz;
      });
    }
  }

  void _startLiveTicks() {
    _tickTimer?.cancel();
    _fetchLiveMcxOptionChain(_commodities[_selectedCommodityIdx]['symbol'] as String, force: true);
    _tickTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!mounted) return;
      _syncLiveCommodities();
      LiveMarketDataService().fetchCommoditiesNow(force: true);
      final activeSym = _commodities[_selectedCommodityIdx]['symbol'] as String;
      _fetchLiveMcxOptionChain(activeSym);
    });
  }

  @override
  void dispose() {
    LiveMarketDataService().removeListener(_syncLiveCommodities);
    _tickTimer?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  String _formatIndianPrice(double val) {
    final parts = val.abs().toStringAsFixed(2).split('.');
    final intPart = parts[0];
    final decPart = parts[1];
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

  static const List<String> _shortMonths = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  DateTime _shiftToPrevWeekday(DateTime dt) {
    var d = dt;
    while (d.weekday == DateTime.saturday || d.weekday == DateTime.sunday) {
      d = d.subtract(const Duration(days: 1));
    }
    return d;
  }

  DateTime _subtractTradingDays(DateTime dt, int days) {
    var d = dt;
    int left = days;
    while (left > 0) {
      d = d.subtract(const Duration(days: 1));
      if (d.weekday != DateTime.saturday && d.weekday != DateTime.sunday) {
        left--;
      }
    }
    return d;
  }

  String _fmtMcxDate(DateTime dt) {
    final dd = dt.day.toString().padLeft(2, '0');
    final mon = _shortMonths[dt.month - 1];
    final yy = (dt.year % 100).toString().padLeft(2, '0');
    return '$dd-$mon-$yy';
  }

  /// Computes the next 3 REAL upcoming MCX contract expiries per commodity schedule from current IST date.
  List<({String code, String futDate, String optDate, double mult, String prevBench})> _getActiveExpiriesForSymbol([String? symbol]) {
    final sym = (symbol ?? _commodities[_selectedCommodityIdx]['symbol'] as String).toUpperCase();
    final nowIst = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    final today = DateTime(nowIst.year, nowIst.month, nowIst.day);

    DateTime contractDateForMonth(int y, int m) {
      if (sym.startsWith('CRUDEOIL')) {
        // MCX Crude Oil & CrudeOil Mini expire on 19th (or preceding weekday)
        return _shiftToPrevWeekday(DateTime(y, m, 19));
      } else if (sym.contains('GAS')) {
        // MCX Natural Gas & NatGas Mini expire ~2 trading days before month-end
        final lastDay = DateTime(y, m + 1, 0);
        return _subtractTradingDays(_shiftToPrevWeekday(lastDay), 2);
      } else if (sym == 'GOLDGUINEA' || sym == 'GOLDPETAL') {
        // MCX Gold Guinea & Gold Petal expire on the last trading weekday of every month
        return _shiftToPrevWeekday(DateTime(y, m + 1, 0));
      } else if (sym.startsWith('GOLD')) {
        // MCX Gold Mini (monthly) & Gold Standard (bi-monthly) expire on 5th (or preceding weekday)
        return _shiftToPrevWeekday(DateTime(y, m, 5));
      } else if (sym == 'SILVERM' || sym == 'SILVERMIC') {
        // MCX Silver Mini & Silver Micro expire on last trading weekday of Feb, Apr, Jun, Aug, Nov
        return _shiftToPrevWeekday(DateTime(y, m + 1, 0));
      } else if (sym.startsWith('SILVER')) {
        // MCX Standard Silver expires on 5th of Mar/May/Jul/Sep/Dec
        return _shiftToPrevWeekday(DateTime(y, m, 5));
      } else {
        // Base Metals (Copper, Zinc, Nickel, Aluminium, Lead) & Agri: last weekday of month
        return _shiftToPrevWeekday(DateTime(y, m + 1, 0));
      }
    }

    bool isScheduledMonth(int m) {
      if (sym == 'GOLDM' || sym == 'GOLDGUINEA' || sym == 'GOLDPETAL') {
        return true; // Monthly MCX contracts (e.g. GOLDM 05-Jan-27, 05-Feb-27...)
      }
      if (sym.startsWith('GOLD')) return m % 2 == 0; // Standard Gold 1Kg: Feb, Apr, Jun, Aug, Oct, Dec
      if (sym == 'SILVERM' || sym == 'SILVERMIC') {
        return const {2, 4, 6, 8, 11}.contains(m); // Feb, Apr, Jun, Aug, Nov (e.g. SILVERM 26-FEB-27)
      }
      if (sym.startsWith('SILVER')) return const {3, 5, 7, 9, 12}.contains(m); // Standard Silver 30Kg: Mar, May, Jul, Sep, Dec
      return true; // Monthly
    }

    final List<DateTime> upcoming = [];
    DateTime? prevContract;
    int offset = -2;
    while (upcoming.length < 3 && offset < 24) {
      final base = DateTime(today.year, today.month + offset, 1);
      if (isScheduledMonth(base.month)) {
        final futDt = contractDateForMonth(base.year, base.month);
        if (!futDt.isBefore(today)) {
          upcoming.add(futDt);
        } else {
          prevContract = futDt;
        }
      }
      offset++;
    }

    final String prevBench = prevContract != null ? _shortMonths[prevContract.month - 1] : _shortMonths[(upcoming.first.month + 10) % 12];
    final List<double> mults = const [1.0, 1.006, 1.012];
    return List.generate(upcoming.length, (i) {
      final dt = upcoming[i];
      final optDt = _subtractTradingDays(dt, sym.contains('GOLD') || sym.contains('SILVER') ? 2 : 2);
      return (
        code: _shortMonths[dt.month - 1],
        futDate: _fmtMcxDate(dt),
        optDate: _fmtMcxDate(optDt),
        mult: mults[i.clamp(0, 2)],
        prevBench: prevBench,
      );
    });
  }

  String _effectiveExpiryCode([String? sym]) {
    final months = _getActiveExpiriesForSymbol(sym);
    if (_selectedExpiry.isNotEmpty && months.any((m) => m.code == _selectedExpiry)) {
      return _selectedExpiry;
    }
    return months.first.code;
  }

  int _expirySlotIndex([String? exp, String? sym]) {
    final months = _getActiveExpiriesForSymbol(sym);
    final code = exp ?? _effectiveExpiryCode(sym);
    final idx = months.indexWhere((m) => m.code == code);
    return idx >= 0 ? idx : 0;
  }

  String _expiryFutDate([String? exp]) {
    final months = _getActiveExpiriesForSymbol();
    final idx = _expirySlotIndex(exp);
    return months[idx].futDate;
  }

  String _expiryOptDate([String? exp]) {
    final activeSym = (_commodities[_selectedCommodityIdx]['symbol'] as String).toUpperCase();
    final months = _getActiveExpiriesForSymbol(activeSym);
    final idx = _expirySlotIndex(exp, activeSym);
    if (exp == null && idx == 0 && (_liveMcxOptionExpiries[activeSym]?.isNotEmpty ?? false)) {
      return _liveMcxOptionExpiries[activeSym]!;
    }
    return months[idx].optDate;
  }

  double _expiryMultiplier([String? exp]) {
    final months = _getActiveExpiriesForSymbol();
    final idx = _expirySlotIndex(exp);
    return months[idx].mult;
  }

  List<Map<String, dynamic>> _buildStrikesForCommodity(Map<String, dynamic> c) {
    final sym = c['symbol'] as String;
    final liveStrikes = _liveMcxOptionChains[sym.toUpperCase()];
    final spot = (c['spot'] as num).toDouble() * _expiryMultiplier();
    final step = c['step'] as int;
    final atm = c['atm'] as int;
    final ivBase = (c['ivBase'] as num).toDouble();
    final presets = c['presetCalls'] as Map<int, double>;
    final slotIdx = _expirySlotIndex(null, sym);

    if (liveStrikes != null && liveStrikes.isNotEmpty && slotIdx == 0) {
      final mapped = <Map<String, dynamic>>[];
      for (final item in liveStrikes) {
        final strikeNum = (item['strike'] as num?)?.toInt() ?? 0;
        if (strikeNum <= 0) continue;
        final ceLtp = (item['callLtp'] as num?)?.toDouble() ?? 0.0;
        final peLtp = (item['putLtp'] as num?)?.toDouble() ?? 0.0;
        if (ceLtp <= 0 && peLtp <= 0) continue;
        final ceChg = (item['callChange'] as num?)?.toDouble() ?? 0.0;
        final ceChgPct = (item['callChangePct'] as num?)?.toDouble() ?? 0.0;
        final peChg = (item['putChange'] as num?)?.toDouble() ?? 0.0;
        final peChgPct = (item['putChangePct'] as num?)?.toDouble() ?? 0.0;
        final ceOi = (item['callOi'] as num?)?.toDouble() ?? 0.0;
        final peOi = (item['putOi'] as num?)?.toDouble() ?? 0.0;
        final ceVol = (item['callVolume'] as num?)?.toInt() ?? 0;
        final peVol = (item['putVolume'] as num?)?.toInt() ?? 0;
        final isAtm = item['isAtm'] == true || (strikeNum - spot).abs() < (step * 0.5);
        final distSteps = (strikeNum - spot) / math.max(1, step);
        final ceDelta = double.parse((1.0 / (1.0 + math.exp(distSteps * 0.65))).toStringAsFixed(2));
        final peDelta = double.parse((ceDelta - 1.0).toStringAsFixed(2));
        mapped.add({
          'symbol': sym,
          'strike': strikeNum,
          'ceMoneyness': isAtm ? 'ATM' : (strikeNum < spot ? 'ITM' : 'OTM'),
          'peMoneyness': isAtm ? 'ATM' : (strikeNum > spot ? 'ITM' : 'OTM'),
          'ceLtp': ceLtp,
          'ceChg': ceChg,
          'ceChgPct': ceChgPct,
          'ceDelta': ceDelta,
          'ceOi': ceOi > 0 ? '${ceOi.toStringAsFixed(1)}L' : '1.0L',
          'ceOiNorm': (ceOi / 45.0).clamp(0.12, 1.0),
          'ceVol': ceVol >= 1000 ? '${(ceVol / 1000).toStringAsFixed(1)}K' : '$ceVol',
          'ceIv': '${ivBase.toStringAsFixed(1)}%',
          'peLtp': peLtp,
          'peChg': peChg,
          'peChgPct': peChgPct,
          'peDelta': peDelta,
          'peOi': peOi > 0 ? '${peOi.toStringAsFixed(1)}L' : '1.0L',
          'peOiNorm': (peOi / 45.0).clamp(0.12, 1.0),
          'peVol': peVol >= 1000 ? '${(peVol / 1000).toStringAsFixed(1)}K' : '$peVol',
          'peIv': '${(ivBase + 0.5).toStringAsFixed(1)}%',
          'callSymbol': (item['callSymbol'] ?? '$sym $strikeNum CE').toString(),
          'callToken': (item['callToken'] ?? '').toString(),
          'putSymbol': (item['putSymbol'] ?? '$sym $strikeNum PE').toString(),
          'putToken': (item['putToken'] ?? '').toString(),
        });
      }
      if (mapped.isNotEmpty) return mapped;
    }

    final rows = <Map<String, dynamic>>[];
    for (int offset = -3; offset <= 4; offset++) {
      final strike = atm + (offset * step);
      final ceIntrinsic = math.max(0.0, spot - strike);
      final ceDistFactor = math.max(0.15, 1.0 - (offset.abs() * 0.14));
      final baseTimeVal = spot * 0.026 * ceDistFactor * (slotIdx == 1 ? 1.18 : (slotIdx == 2 ? 1.34 : 1.0));
      final cePreset = (slotIdx == 0 && _selectedExchange == 'MCX') ? presets[strike] : null;
      final ceLtp = cePreset != null
          ? double.parse(cePreset.toStringAsFixed(2))
          : double.parse((ceIntrinsic + baseTimeVal).toStringAsFixed(2));
      final ceChg = double.parse((ceLtp * 0.042 + (offset == 0 ? 1.5 : 0.4)).toStringAsFixed(2));
      final ceChgPct = double.parse(((ceChg / math.max(1.0, ceLtp - ceChg)) * 100).toStringAsFixed(2));
      final ceDelta = double.parse((0.50 - (offset * 0.09)).clamp(0.12, 0.88).toStringAsFixed(2));
      final ceMoneyness = strike < spot - (step * 0.4)
          ? 'ITM'
          : (strike > spot + (step * 0.4) ? 'OTM' : 'ATM');

      final peIntrinsic = math.max(0.0, strike - spot);
      final peLtp = double.parse((peIntrinsic + baseTimeVal * 0.96).toStringAsFixed(2));
      final peChg = double.parse((-(peLtp * 0.031)).toStringAsFixed(2));
      final peChgPct = double.parse(((peChg / math.max(1.0, peLtp - peChg)) * 100).toStringAsFixed(2));
      final peDelta = double.parse((-0.50 - (offset * 0.09)).clamp(-0.88, -0.12).toStringAsFixed(2));
      final peMoneyness = strike > spot + (step * 0.4)
          ? 'ITM'
          : (strike < spot - (step * 0.4) ? 'OTM' : 'ATM');

      final ceOiNum = (14.2 + (offset + 4) * 3.1).clamp(4.0, 45.0);
      final peOiNum = (29.8 - (offset + 3) * 2.4).clamp(4.0, 45.0);

      rows.add({
        'symbol': sym,
        'strike': strike,
        'ceMoneyness': ceMoneyness,
        'peMoneyness': peMoneyness,
        'ceLtp': ceLtp,
        'ceChg': ceChg,
        'ceChgPct': ceChgPct,
        'ceDelta': ceDelta,
        'ceOi': '${ceOiNum.toStringAsFixed(1)}L',
        'ceOiNorm': (ceOiNum / 45.0).clamp(0.12, 1.0),
        'ceVol': '${(18.4 - offset.abs() * 2.1).toStringAsFixed(1)}K',
        'ceIv': '${(ivBase - offset * 0.5).toStringAsFixed(1)}%',
        'peLtp': peLtp,
        'peChg': peChg,
        'peChgPct': peChgPct,
        'peDelta': peDelta,
        'peOi': '${peOiNum.toStringAsFixed(1)}L',
        'peOiNorm': (peOiNum / 45.0).clamp(0.12, 1.0),
        'peVol': '${(16.2 - offset.abs() * 1.9).toStringAsFixed(1)}K',
        'peIv': '${(ivBase + 0.6 + offset * 0.4).toStringAsFixed(1)}%',
      });
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final c = _commodities[_selectedCommodityIdx];
    final sym = c['symbol'] as String;
    final tabName = c['tabName'] as String;
    final unit = c['unit'] as String;
    final lot = c['lot'] as int;
    final baseSpot = (c['spot'] as num).toDouble();
    final spot = baseSpot * _expiryMultiplier();
    final prevClose = (c['prevClose'] as num).toDouble() * _expiryMultiplier();
    final diff = spot - prevClose;
    final chgPct = (diff / prevClose) * 100;
    final isUp = diff >= 0;
    final flash = c['flash'] as int;
    final spark = (c['spark'] as List).cast<double>();
    final buyPressure = c['buyPressure'] as double;
    final tickPerPoint = (c['tickPerPoint'] as num).toDouble();
    final marginPerLot = (c['marginPerLot'] as num).toDouble();
    final allStrikes = _buildStrikesForCommodity(c);
    final strikes = _strikeFilter.trim().isEmpty
        ? allStrikes
        : allStrikes.where((s) => s['strike'].toString().contains(_strikeFilter.trim())).toList();

    return ValueListenableBuilder<bool>(
      valueListenable: ThemeModeService.isDarkModeNotifier,
      builder: (context, isDark, _) {
        final bg = isDark ? const Color(0xFF090D16) : const Color(0xFFF8FAFC);
        final cardBg = isDark ? const Color(0xFF111827) : Colors.white;
        final borderCol = isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
        final textMain = isDark ? Colors.white : const Color(0xFF0F172A);
        final textSub = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

        final isMobileW = MediaQuery.sizeOf(context).width < 760;

        return Scaffold(
          backgroundColor: bg,
          body: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Top Header & Strike Search
                _buildTopHeader(isDark, borderCol),

                // 2. Global Commodities Benchmark Strip
                _buildGlobalCommoditiesStrip(isDark, borderCol, textSub),

                // 3. Horizontal Commodity Selector Tabs (Crude Oil, Natural Gas, Gold, Silver, etc.)
                _buildCommodityTabsBar(isDark, cardBg, borderCol, textMain, textSub),

                // 4. Main Derivatives Workspace
                Padding(
                  padding: EdgeInsets.fromLTRB(isMobileW ? 12 : 20, isMobileW ? 12 : 20, isMobileW ? 12 : 20, isMobileW ? 84 : 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Exchange (MCX|NSE) + Live Session Clock + Expiry (Nov|Dec|Jan)
                      _buildExchangeAndExpiryBar(
                        isDark, cardBg, borderCol, textMain, textSub, sym, tabName, spot, lot, unit, c['pcr'] as double,
                      ),
                      const SizedBox(height: 18),

                      // Future Chain Card + Futures Curve / Lot Profit Calculator
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final futCard = _buildFutureChainCard(
                            isDark: isDark,
                            cardBg: cardBg,
                            borderCol: borderCol,
                            textMain: textMain,
                            textSub: textSub,
                            sym: sym,
                            unit: unit,
                            lot: lot,
                            spot: spot,
                            diff: diff,
                            chgPct: chgPct,
                            isUp: isUp,
                            flash: flash,
                            high: (c['high'] as num).toDouble() * _expiryMultiplier(),
                            low: (c['low'] as num).toDouble() * _expiryMultiplier(),
                            oi: c['oi'] as String,
                            vol: c['vol'] as String,
                            spark: spark,
                            buyPressure: buyPressure,
                          );

                          final sideRail = _buildTermCurveAndCalculatorPanel(
                            isDark: isDark,
                            cardBg: cardBg,
                            borderCol: borderCol,
                            textMain: textMain,
                            textSub: textSub,
                            sym: sym,
                            baseSpot: baseSpot,
                            tickPerPoint: tickPerPoint,
                            marginPerLot: marginPerLot,
                            unit: unit,
                          );

                          if (constraints.maxWidth > 1020) {
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(flex: 7, child: futCard),
                                const SizedBox(width: 16),
                                Expanded(flex: 4, child: sideRail),
                              ],
                            );
                          }
                          return Column(
                            children: [
                              futCard,
                              const SizedBox(height: 16),
                              sideRail,
                            ],
                          );
                        },
                      ),

                      const SizedBox(height: 18),

                      // 1-Click Live Commodity Strategy Strip (ATM Straddle / Spread / Hedge)
                      _buildCommodityStrategyStrip(
                        isDark: isDark,
                        cardBg: cardBg,
                        borderCol: borderCol,
                        textMain: textMain,
                        textSub: textSub,
                        sym: sym,
                        spot: spot,
                        lot: lot,
                        allStrikes: allStrikes,
                      ),

                      const SizedBox(height: 18),

                      // Options Watchlist Section (Call / Put / Straddle + ITM/ATM/OTM)
                      _buildOptionsWatchlistSection(
                        isDark: isDark,
                        cardBg: cardBg,
                        borderCol: borderCol,
                        textMain: textMain,
                        textSub: textSub,
                        sym: sym,
                        lot: lot,
                        strikes: strikes,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTopHeader(bool isDark, Color borderCol) {
    final screenW = MediaQuery.sizeOf(context).width;
    final isMobileW = screenW < 700;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: isMobileW ? 12 : 24, vertical: 14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0B132B) : const Color(0xFF1E293B),
        border: Border(bottom: BorderSide(color: borderCol)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 12,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Color(0xFFD97706), Color(0xFFF59E0B)]),
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: [BoxShadow(color: const Color(0xFFF59E0B).withOpacity(0.32), blurRadius: 10, offset: const Offset(0, 3))],
                    ),
                    child: const Icon(Icons.oil_barrel_rounded, color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'COMMODITY DERIVATIVES FLOOR',
                              style: TextStyle(color: Colors.white, fontSize: isMobileW ? 14.5 : 17.5, fontWeight: FontWeight.w900, letterSpacing: 0.4),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981).withOpacity(0.18),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: const Color(0xFF10B981).withOpacity(0.5)),
                              ),
                              child: const Text(
                                'MCX & NSE LIVE',
                                style: TextStyle(color: Color(0xFF10B981), fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 0.4),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Future Chain, Options Watchlist (ITM/ATM/OTM Greeks), Straddle Builder & Multi-Broker Replication',
                          style: TextStyle(color: Colors.white.withOpacity(0.74), fontSize: isMobileW ? 10.5 : 11.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: isMobileW ? math.min(260.0, screenW - 28) : 245,
                    height: 36,
                child: TextField(
                  controller: _searchCtrl,
                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                  decoration: InputDecoration(
                    hintText: 'Search Nickel, Zinc, Gold or 8250...',
                    hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
                    prefixIcon: const Icon(Icons.search_rounded, size: 16, color: Color(0xFF38BDF8)),
                    filled: true,
                    fillColor: const Color(0xFF0F172A),
                    contentPadding: EdgeInsets.zero,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF334155))),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF334155))),
                    suffixIcon: (_strikeFilter.isNotEmpty || _commodityFilter.isNotEmpty)
                        ? IconButton(
                            icon: const Icon(Icons.close_rounded, size: 15, color: Color(0xFF94A3B8)),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() {
                                _strikeFilter = '';
                                _commodityFilter = '';
                              });
                            },
                          )
                        : null,
                  ),
                  onChanged: (v) {
                    final q = v.trim();
                    setState(() {
                      if (q.isEmpty) {
                        _strikeFilter = '';
                        _commodityFilter = '';
                      } else if (RegExp(r'^[0-9]+$').hasMatch(q)) {
                        _strikeFilter = q;
                        _commodityFilter = '';
                      } else {
                        _strikeFilter = '';
                        _commodityFilter = q.toLowerCase();
                        _selectedCategory = 'ALL';
                        final matchIdx = _commodities.indexWhere((c) =>
                            c['tabName'].toString().toLowerCase().contains(_commodityFilter) ||
                            c['symbol'].toString().toLowerCase().contains(_commodityFilter));
                        if (matchIdx != -1) {
                          _selectedCommodityIdx = matchIdx;
                        }
                      }
                    });
                  },
                ),
              ),
              const SizedBox(width: 10),
              AnimatedBuilder(
                animation: CopyTradingEngine(),
                builder: (context, _) {
                  final engine = CopyTradingEngine();
                  final count = engine.totalAccountsCount;
                  final hasAcc = engine.hasConnectedAccount;
                  final isSingle = count <= 1;
                  final brokerName = engine.masterAccount.broker;
                  return InkWell(
                    onTap: () {
                      if (!hasAcc) {
                        MainDashboard.onNavigateToBrokersGlobal?.call();
                      }
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7.5),
                      decoration: BoxDecoration(
                        color: (hasAcc ? const Color(0xFF38BDF8) : const Color(0xFFF59E0B)).withOpacity(0.14),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: (hasAcc ? const Color(0xFF38BDF8) : const Color(0xFFF59E0B)).withOpacity(0.35)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(hasAcc ? Icons.sync_rounded : Icons.account_balance_wallet_outlined, color: hasAcc ? const Color(0xFF38BDF8) : const Color(0xFFF59E0B), size: 14),
                          const SizedBox(width: 6),
                          Text(
                            hasAcc
                                ? (isSingle ? '$brokerName Demat Active' : '$count Brokers Synced')
                                : 'Connect Broker Account',
                            style: TextStyle(color: hasAcc ? const Color(0xFF38BDF8) : const Color(0xFFF59E0B), fontSize: 11, fontWeight: FontWeight.w900),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
        ],
      ),
    );
  }

  Widget _buildGlobalCommoditiesStrip(bool isDark, Color borderCol, Color textSub) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
        border: Border(bottom: BorderSide(color: borderCol)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _stripMetric('WTI CRUDE', '\$71.42 (+0.64%)', const Color(0xFF10B981)),
            _stripDivider(textSub),
            _stripMetric('COMEX GOLD', '\$2,684.50 (+0.43%)', const Color(0xFF10B981)),
            _stripDivider(textSub),
            _stripMetric('COMEX SILVER', '\$31.42 (+0.85%)', const Color(0xFF10B981)),
            _stripDivider(textSub),
            _stripMetric('LME NICKEL', '\$16,240 (+1.12%)', const Color(0xFF10B981)),
            _stripDivider(textSub),
            _stripMetric('LME ZINC', '\$3,045 (+0.88%)', const Color(0xFF10B981)),
            _stripDivider(textSub),
            _stripMetric('LME COPPER', '\$9,480 (+0.74%)', const Color(0xFF10B981)),
            _stripDivider(textSub),
            _stripMetric('LME ALUMINIUM', '\$2,612 (+0.54%)', const Color(0xFF10B981)),
            _stripDivider(textSub),
            _stripMetric('HENRY HUB NATGAS', '\$2.88 (+2.10%)', const Color(0xFF10B981)),
            _stripDivider(textSub),
            _stripMetric('USD/INR', '84.38 (-0.04%)', const Color(0xFFF59E0B)),
            _stripDivider(textSub),
            _stripMetric('MCX SESSION', '09:00–23:30 IST OPEN', const Color(0xFF38BDF8)),
            _stripDivider(textSub),
            Text(
              'STREAM ${DateFormat('HH:mm:ss').format(_now)} IST',
              style: TextStyle(color: textSub, fontSize: 10.5, fontWeight: FontWeight.bold, fontFamily: 'monospace'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stripMetric(String label, String val, Color col) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('$label: ', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF64748B))),
        Text(val, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: col)),
      ],
    );
  }

  Widget _stripDivider(Color textSub) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Text('|', style: TextStyle(color: textSub.withOpacity(0.4), fontSize: 11)),
      );

  Widget _buildCommodityTabsBar(bool isDark, Color cardBg, Color borderCol, Color textMain, Color textSub) {
    final categories = ['ALL', 'Energy', 'Bullion', 'Base Metals', 'Agri & Spices'];
    final visibleIndices = <int>[];
    for (int i = 0; i < _commodities.length; i++) {
      final c = _commodities[i];
      final matchesCat = _selectedCategory == 'ALL' || c['category'] == _selectedCategory;
      final matchesSearch = _commodityFilter.isEmpty ||
          c['tabName'].toString().toLowerCase().contains(_commodityFilter) ||
          c['symbol'].toString().toLowerCase().contains(_commodityFilter);
      if (matchesCat && matchesSearch) {
        visibleIndices.add(i);
      }
    }

    return Container(
      width: double.infinity,
      color: cardBg,
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Category filter bar
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: categories.map((cat) {
                final count = cat == 'ALL'
                    ? _commodities.length
                    : _commodities.where((c) => c['category'] == cat).length;
                final active = _selectedCategory == cat;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: InkWell(
                    onTap: () {
                      setState(() {
                        _selectedCategory = cat;
                        final firstMatch = cat == 'ALL'
                            ? 0
                            : _commodities.indexWhere((c) => c['category'] == cat);
                        if (firstMatch != -1 &&
                            cat != 'ALL' &&
                            _commodities[_selectedCommodityIdx]['category'] != cat) {
                          _selectedCommodityIdx = firstMatch;
                        }
                      });
                    },
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                      decoration: BoxDecoration(
                        color: active
                            ? const Color(0xFF059669)
                            : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9)),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: active ? const Color(0xFF10B981) : borderCol,
                        ),
                      ),
                      child: Text(
                        '$cat ($count)',
                        style: TextStyle(
                          color: active ? Colors.white : textSub,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 10),
          // Commodity cards strip
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: visibleIndices.isEmpty
                  ? [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          'No matching commodity found. Clear search to view all ${_commodities.length} MCX commodities.',
                          style: TextStyle(color: textSub, fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ]
                  : visibleIndices.map((idx) {
                      final item = _commodities[idx];
                      final active = _selectedCommodityIdx == idx;
                      final spot = (item['spot'] as num).toDouble();
                      final prev = (item['prevClose'] as num).toDouble();
                      final pct = ((spot - prev) / prev) * 100;
                      final isUp = spot >= prev;

                      return Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: InkWell(
                          onTap: () => setState(() => _selectedCommodityIdx = idx),
                          borderRadius: BorderRadius.circular(10),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: active
                                  ? const Color(0xFF2563EB).withOpacity(isDark ? 0.25 : 0.1)
                                  : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC)),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: active ? const Color(0xFF38BDF8) : borderCol,
                                width: active ? 1.5 : 1,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      item['tabName'] as String,
                                      style: TextStyle(
                                        color: active ? (isDark ? Colors.white : const Color(0xFF1D4ED8)) : textMain,
                                        fontSize: 13,
                                        fontWeight: active ? FontWeight.w900 : FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF334155).withOpacity(isDark ? 0.6 : 0.12),
                                        borderRadius: BorderRadius.circular(3),
                                      ),
                                      child: Text(
                                        item['symbol'] as String,
                                        style: TextStyle(
                                          color: textSub,
                                          fontSize: 9,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '₹${_formatIndianPrice(spot)} (${isUp ? '+' : ''}${pct.toStringAsFixed(2)}%)',
                                  style: TextStyle(
                                    color: isUp ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExchangeAndExpiryBar(
    bool isDark,
    Color cardBg,
    Color borderCol,
    Color textMain,
    Color textSub,
    String sym,
    String tabName,
    double spot,
    int lot,
    String unit,
    double pcr,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: borderCol)),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 12,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Exchange', style: TextStyle(color: textMain, fontSize: 13.5, fontWeight: FontWeight.w800)),
              const SizedBox(width: 12),
              _segmentedToggle(
                options: const ['MCX', 'NSE'],
                selected: _selectedExchange,
                isDark: isDark,
                onSelect: (v) => setState(() => _selectedExchange = v),
              ),
            ],
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: borderCol),
            ),
            child: Text(
              '$tabName ($sym)  ·  Contract Lot: $unit  ·  OI PCR: $pcr',
              style: TextStyle(color: textSub, fontSize: 11.5, fontWeight: FontWeight.w700),
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Expiry', style: TextStyle(color: textMain, fontSize: 13.5, fontWeight: FontWeight.w800)),
              const SizedBox(width: 12),
              _segmentedToggle(
                options: _getActiveExpiriesForSymbol(sym).map((m) => m.code).toList(),
                selected: _effectiveExpiryCode(sym),
                isDark: isDark,
                onSelect: (v) => setState(() => _selectedExpiry = v),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _segmentedToggle({
    required List<String> options,
    required String selected,
    required bool isDark,
    required ValueChanged<String> onSelect,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: options.map((opt) {
          final isSelected = opt == selected;
          return InkWell(
            onTap: () => onSelect(opt),
            borderRadius: BorderRadius.circular(7),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 7),
              decoration: BoxDecoration(
                color: isSelected ? const Color(0xFF2563EB) : Colors.transparent,
                borderRadius: BorderRadius.circular(7),
              ),
              child: Text(
                opt,
                style: TextStyle(
                  color: isSelected ? Colors.white : (isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155)),
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildFutureChainCard({
    required bool isDark,
    required Color cardBg,
    required Color borderCol,
    required Color textMain,
    required Color textSub,
    required String sym,
    required String unit,
    required int lot,
    required double spot,
    required double diff,
    required double chgPct,
    required bool isUp,
    required int flash,
    required double high,
    required double low,
    required String oi,
    required String vol,
    required List<double> spark,
    required double buyPressure,
  }) {
    final futContract = '$sym FUT';
    final bid = spot - math.max(0.5, spot * 0.00015);
    final ask = spot + math.max(0.5, spot * 0.00015);
    final rangePos = ((spot - low) / math.max(0.5, high - low)).clamp(0.06, 0.94);
    final accentCol = isUp ? const Color(0xFF10B981) : const Color(0xFFEF4444);
    final bool isMobileCard = MediaQuery.sizeOf(context).width < 760;

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderCol),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(isDark ? 0.25 : 0.04), blurRadius: 10, offset: const Offset(0, 3))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.all(isMobileCard ? 12 : 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Future Chain',
                          style: TextStyle(
                            color: textMain,
                            fontSize: isMobileCard ? 14.5 : 16,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(color: const Color(0xFFF59E0B).withOpacity(0.15), borderRadius: BorderRadius.circular(5)),
                          child: Text('$_selectedExchange · $unit', style: const TextStyle(color: Color(0xFFF59E0B), fontSize: 9.5, fontWeight: FontWeight.w900)),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(color: accentCol.withOpacity(0.14), borderRadius: BorderRadius.circular(5)),
                          child: Text(
                            isMobileCard ? 'BULLISH BUY' : 'SUPERTREND: BULLISH BUY',
                            style: TextStyle(color: accentCol, fontSize: 9.5, fontWeight: FontWeight.w900),
                          ),
                        ),
                        Text('Exp: ${_expiryFutDate()}', style: TextStyle(color: textSub, fontSize: isMobileCard ? 11 : 12, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Main Contract Row + Embedded Live Sparkline (Responsive on all phone widths)
                LayoutBuilder(
                  builder: (context, cardConstraints) {
                    final rangeBar = ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 260),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(child: Text('Day Low ₹${_formatIndianPrice(low)}', style: TextStyle(color: textSub, fontSize: 10.5, fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis)),
                              const SizedBox(width: 6),
                              Flexible(child: Text('High ₹${_formatIndianPrice(high)}', style: TextStyle(color: textSub, fontSize: 10.5, fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis)),
                            ],
                          ),
                          const SizedBox(height: 4),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: rangePos,
                              minHeight: 5.5,
                              backgroundColor: Colors.grey.withOpacity(0.2),
                              valueColor: AlwaysStoppedAnimation<Color>(accentCol),
                            ),
                          ),
                        ],
                      ),
                    );
                    final sparkBox = Container(
                      width: cardConstraints.maxWidth < 540 ? 96 : 115,
                      height: 50,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: borderCol),
                      ),
                      child: CustomPaint(
                        painter: _CommoditySparklinePainter(points: spark, color: accentCol),
                      ),
                    );
                    final priceBox = AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: flash == 1
                            ? const Color(0xFF10B981).withOpacity(0.14)
                            : (flash == -1 ? const Color(0xFFEF4444).withOpacity(0.14) : Colors.transparent),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '₹${_formatIndianPrice(spot)} ${isUp ? '▲' : '▼'}',
                            style: TextStyle(color: accentCol, fontSize: cardConstraints.maxWidth < 540 ? 18 : 22, fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${isUp ? '+' : ''}₹${diff.toStringAsFixed(2)} (${isUp ? '+' : ''}${chgPct.toStringAsFixed(2)}%)',
                            style: TextStyle(color: accentCol, fontSize: 11.5, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    );
                    if (cardConstraints.maxWidth >= 560) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(sym, style: TextStyle(color: textMain, fontSize: 21, fontWeight: FontWeight.w900)),
                                const SizedBox(height: 4),
                                Text(
                                  'Bid ₹${_formatIndianPrice(bid)}  |  Ask ₹${_formatIndianPrice(ask)}  ·  OI: $oi · Vol: $vol',
                                  style: TextStyle(color: textSub, fontSize: 12),
                                ),
                                const SizedBox(height: 10),
                                rangeBar,
                              ],
                            ),
                          ),
                          sparkBox,
                          const SizedBox(width: 14),
                          priceBox,
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  sym,
                                  maxLines: 1,
                                  style: TextStyle(
                                    color: textMain,
                                    fontSize: 19,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            priceBox,
                          ],
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 10,
                          runSpacing: 4,
                          children: [
                            Text(
                              'Bid ₹${_formatIndianPrice(bid)}',
                              style: TextStyle(color: textSub, fontSize: 11, fontWeight: FontWeight.w600),
                            ),
                            Text(
                              'Ask ₹${_formatIndianPrice(ask)}',
                              style: TextStyle(color: textSub, fontSize: 11, fontWeight: FontWeight.w600),
                            ),
                            Text(
                              'OI: $oi · Vol: $vol',
                              style: TextStyle(color: textSub, fontSize: 11, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(child: rangeBar),
                            const SizedBox(width: 10),
                            sparkBox,
                          ],
                        ),
                      ],
                    );
                  },
                ),

                const SizedBox(height: 16),

                // Buy / Sell Pressure Depth + Execution Action Row
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 14,
                  runSpacing: 12,
                  children: [
                    // Orderflow Bid/Ask Pressure Meter
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 260),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('Buyers ${(buyPressure * 100).toStringAsFixed(0)}%', style: const TextStyle(color: Color(0xFF10B981), fontSize: 10.5, fontWeight: FontWeight.w900)),
                              Text('Sellers ${((1 - buyPressure) * 100).toStringAsFixed(0)}%', style: const TextStyle(color: Color(0xFFEF4444), fontSize: 10.5, fontWeight: FontWeight.w900)),
                            ],
                          ),
                          const SizedBox(height: 4),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: Row(
                              children: [
                                Expanded(
                                  flex: (buyPressure * 100).round(),
                                  child: Container(height: 6, color: const Color(0xFF10B981)),
                                ),
                                Expanded(
                                  flex: ((1 - buyPressure) * 100).round(),
                                  child: Container(height: 6, color: const Color(0xFFEF4444)),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Action Buttons (Full width uniform 3-up row on mobile; untouched Wrap on desktop)
                    isMobileCard
                        ? Row(
                            children: [
                              Expanded(
                                child: ElevatedButton(
                                  onPressed: () {
                                    OrderPlacementTicketDialog.show(context, symbol: futContract, side: 'BUY', ltp: spot, lotSize: lot, category: 'COMMODITY');
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF059669),
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                                  ),
                                  child: const FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text('BUY FUT', style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w900)),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: ElevatedButton(
                                  onPressed: () {
                                    OrderPlacementTicketDialog.show(context, symbol: futContract, side: 'SELL', ltp: spot, lotSize: lot, category: 'COMMODITY');
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFFDC2626),
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                                  ),
                                  child: const FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text('SELL FUT', style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w900)),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: AnimatedBuilder(
                                  animation: CopyTradingEngine(),
                                  builder: (context, _) {
                                    final count = CopyTradingEngine().totalAccountsCount;
                                    return OutlinedButton.icon(
                                      onPressed: () async {
                                        if (!CopyTradingEngine().hasConnectedAccount) {
                                          OrderPlacementTicketDialog.show(context, symbol: futContract, side: 'BUY', ltp: spot, lotSize: lot, category: 'COMMODITY');
                                          return;
                                        }
                                        final messenger = ScaffoldMessenger.of(context);
                                        final receipt = await CopyTradingEngine().replicateTrade(
                                          symbol: futContract,
                                          side: 'BUY',
                                          baseQty: lot,
                                          price: 0.0,
                                          orderType: 'MARKET',
                                          productType: 'CARRYFORWARD',
                                          lotSize: lot,
                                          exchange: 'MCX',
                                        );
                                        if (!mounted) return;
                                        final filled = receipt.totalAccountsFilled;
                                        final total = receipt.totalAccountsTargeted;
                                        final firstErr = receipt.legs.where((l) => l.status == 'REJECTED').map((l) => '${l.clientId}: ${l.message}').firstOrNull ?? '';
                                        messenger.showSnackBar(
                                          SnackBar(
                                            content: Text(filled > 0
                                                ? '⚡ $futContract filled on $filled/$total brokers${firstErr.isNotEmpty ? ' ($firstErr)' : ''}'
                                                : '❌ $futContract rejected ($firstErr)'),
                                            backgroundColor: filled > 0 ? const Color(0xFF059669) : const Color(0xFFDC2626),
                                          ),
                                        );
                                      },
                                      icon: const Icon(Icons.flash_on_rounded, size: 13, color: Color(0xFF10B981)),
                                      label: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text('Copy ($count)', style: const TextStyle(color: Color(0xFF10B981), fontSize: 11, fontWeight: FontWeight.w800)),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        side: const BorderSide(color: Color(0xFF10B981)),
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          )
                        : Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              ElevatedButton(
                                onPressed: () {
                                  OrderPlacementTicketDialog.show(context, symbol: futContract, side: 'BUY', ltp: spot, lotSize: lot, category: 'COMMODITY');
                                },
                                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10)),
                                child: const Text('BUY FUT', style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w900)),
                              ),
                              ElevatedButton(
                                onPressed: () {
                                  OrderPlacementTicketDialog.show(context, symbol: futContract, side: 'SELL', ltp: spot, lotSize: lot, category: 'COMMODITY');
                                },
                                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10)),
                                child: const Text('SELL FUT', style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w900)),
                              ),
                              AnimatedBuilder(
                                animation: CopyTradingEngine(),
                                builder: (context, _) {
                                  final count = CopyTradingEngine().totalAccountsCount;
                                  return OutlinedButton.icon(
                                    onPressed: () async {
                                      if (!CopyTradingEngine().hasConnectedAccount) {
                                        OrderPlacementTicketDialog.show(context, symbol: futContract, side: 'BUY', ltp: spot, lotSize: lot, category: 'COMMODITY');
                                        return;
                                      }
                                      final messenger = ScaffoldMessenger.of(context);
                                      final receipt = await CopyTradingEngine().replicateTrade(
                                        symbol: futContract,
                                        side: 'BUY',
                                        baseQty: lot,
                                        price: 0.0,
                                        orderType: 'MARKET',
                                        productType: 'CARRYFORWARD',
                                        lotSize: lot,
                                        exchange: 'MCX',
                                      );
                                      if (!mounted) return;
                                      final filled = receipt.totalAccountsFilled;
                                      final total = receipt.totalAccountsTargeted;
                                      final firstErr = receipt.legs.where((l) => l.status == 'REJECTED').map((l) => '${l.clientId}: ${l.message}').firstOrNull ?? '';
                                      messenger.showSnackBar(
                                        SnackBar(
                                          content: Text(filled > 0
                                              ? '⚡ $futContract filled on $filled/$total brokers${firstErr.isNotEmpty ? ' ($firstErr)' : ''}'
                                              : '❌ $futContract rejected ($firstErr)'),
                                          backgroundColor: filled > 0 ? const Color(0xFF059669) : const Color(0xFFDC2626),
                                        ),
                                      );
                                    },
                                    icon: const Icon(Icons.flash_on_rounded, size: 14, color: Color(0xFF10B981)),
                                    label: Text('Copy ($count Brokers)', style: const TextStyle(color: Color(0xFF10B981), fontSize: 11, fontWeight: FontWeight.w800)),
                                    style: OutlinedButton.styleFrom(side: const BorderSide(color: Color(0xFF10B981)), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10)),
                                  );
                                },
                              ),
                            ],
                          ),
                  ],
                ),
              ],
            ),
          ),

          Divider(height: 1, color: borderCol),

          // CHARTS | OPTION CHAIN Action Strip
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => _showCommodityChartModal(context, sym, spot, spark, isDark),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.candlestick_chart_rounded, color: Color(0xFF3B82F6), size: 18),
                        SizedBox(width: 8),
                        Text('CHARTS', style: TextStyle(color: Color(0xFF3B82F6), fontSize: 12.5, fontWeight: FontWeight.w900, letterSpacing: 0.6)),
                      ],
                    ),
                  ),
                ),
              ),
              Container(width: 1, height: 24, color: borderCol),
              Expanded(
                child: InkWell(
                  onTap: () => _showFullOptionChainModal(context),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.link_rounded, color: Color(0xFF3B82F6), size: 18),
                        SizedBox(width: 8),
                        Text('OPTION CHAIN', style: TextStyle(color: Color(0xFF3B82F6), fontSize: 12.5, fontWeight: FontWeight.w900, letterSpacing: 0.6)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTermCurveAndCalculatorPanel({
    required bool isDark,
    required Color cardBg,
    required Color borderCol,
    required Color textMain,
    required Color textSub,
    required String sym,
    required double baseSpot,
    required double tickPerPoint,
    required double marginPerLot,
    required String unit,
  }) {
    final months = _getActiveExpiriesForSymbol(sym);
    final activeCode = _effectiveExpiryCode(sym);
    final tickValueTotal = tickPerPoint * _calcLots;
    final totalMargin = marginPerLot * _calcLots;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: borderCol)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('$sym Futures Term Curve', style: TextStyle(color: textMain, fontSize: 14.5, fontWeight: FontWeight.w900)),
              const Text('Real MCX Expiries', style: TextStyle(color: Color(0xFF38BDF8), fontSize: 10.5, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 10),

          ...months.asMap().entries.map((entry) {
            final idx = entry.key;
            final m = entry.value;
            final price = baseSpot * m.mult;
            final spread = price - baseSpot;
            final isSel = m.code == activeCode;
            return InkWell(
              onTap: () => setState(() => _selectedExpiry = m.code),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                margin: const EdgeInsets.only(bottom: 7),
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                decoration: BoxDecoration(
                  color: isSel ? const Color(0xFF2563EB).withOpacity(isDark ? 0.22 : 0.08) : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC)),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: isSel ? const Color(0xFF38BDF8) : borderCol),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${m.code} (${m.futDate})', style: TextStyle(color: textMain, fontSize: 12, fontWeight: FontWeight.w800)),
                        Text(idx == 0 ? 'Front Month Benchmark' : '+₹${spread.toStringAsFixed(1)} vs ${m.code == months.first.code ? m.prevBench : months.first.code}', style: TextStyle(color: textSub, fontSize: 10)),
                      ],
                    ),
                    Text('₹${_formatIndianPrice(price)}', style: TextStyle(color: isSel ? const Color(0xFF38BDF8) : const Color(0xFF10B981), fontSize: 13, fontWeight: FontWeight.w900)),
                  ],
                ),
              ),
            );
          }),

          const SizedBox(height: 10),
          Divider(height: 1, color: borderCol),
          const SizedBox(height: 10),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Lot P&L & Margin Calculator', style: TextStyle(color: textMain, fontSize: 13.5, fontWeight: FontWeight.w900)),
              Wrap(
                spacing: 4,
                children: [1, 2, 5, 10].map((lots) {
                  final active = _calcLots == lots;
                  return InkWell(
                    onTap: () => setState(() => _calcLots = lots),
                    borderRadius: BorderRadius.circular(5),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: active ? const Color(0xFF10B981) : (isDark ? const Color(0xFF0F172A) : const Color(0xFFE2E8F0)),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text('${lots}L', style: TextStyle(color: active ? Colors.white : textSub, fontSize: 10, fontWeight: FontWeight.w900)),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: borderCol),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('P&L per ₹1 move ($_calcLots Lot)', style: TextStyle(color: textSub, fontSize: 11)),
                    Text('₹${_formatIndianPrice(tickValueTotal)} / pt', style: const TextStyle(color: Color(0xFF10B981), fontSize: 12, fontWeight: FontWeight.w900)),
                  ],
                ),
                const SizedBox(height: 5),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Est. NRML Margin ($unit)', style: TextStyle(color: textSub, fontSize: 11)),
                    Text('₹${_formatIndianPrice(totalMargin)}', style: TextStyle(color: textMain, fontSize: 11.5, fontWeight: FontWeight.w800)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCommodityStrategyStrip({
    required bool isDark,
    required Color cardBg,
    required Color borderCol,
    required Color textMain,
    required Color textSub,
    required String sym,
    required double spot,
    required int lot,
    required List<Map<String, dynamic>> allStrikes,
  }) {
    final atmRow = allStrikes.firstWhere(
      (r) => r['ceMoneyness'] == 'ATM',
      orElse: () => allStrikes[allStrikes.length ~/ 2],
    );
    final atmStrike = atmRow['strike'] as int;
    final atmIdx = allStrikes.indexOf(atmRow);
    final otmRow = allStrikes[(atmIdx + 1).clamp(0, allStrikes.length - 1)];

    final ceLtp = atmRow['ceLtp'] as double;
    final peLtp = atmRow['peLtp'] as double;
    final otmCeLtp = otmRow['ceLtp'] as double;
    final straddlePrem = ceLtp + peLtp;
    final spreadDebit = math.max(1.0, ceLtp - otmCeLtp);

    final String activeExpDate = _expiryFutDate();
    final double activeCap1x = ((_commodities[_selectedCommodityIdx]['marginPerLot'] as num?)?.toDouble() ?? 35000.0);
    final strategies = [
      {
        'id': 'MCX-${sym}-STRD',
        'sector': 'Options Income',
        'name': 'ATM Short Straddle',
        'legs': '$sym $atmStrike CE + PE',
        'side': 'SELL',
        'price': straddlePrem,
        'qty': lot,
        'cap': activeCap1x,
        'col': const Color(0xFFF59E0B),
      },
      {
        'id': 'MCX-${sym}-SPRD',
        'sector': 'Defined Risk',
        'name': 'Bull Call Spread',
        'legs': 'Buy $atmStrike CE / Sell ${otmRow['strike']} CE',
        'side': 'BUY',
        'price': spreadDebit,
        'qty': lot,
        'cap': activeCap1x,
        'col': const Color(0xFF10B981),
      },
      {
        'id': 'MCX-${sym}-HDG',
        'sector': 'Trend + Hedge',
        'name': 'Protected FUT + PE Hedge',
        'legs': 'Long $sym FUT + Buy $atmStrike PE',
        'side': 'BUY',
        'price': spot,
        'qty': lot,
        'cap': activeCap1x,
        'col': const Color(0xFF38BDF8),
      },
    ];

    final List<Map<String, dynamic>> sectorAllStars = [
      {
        'sector': 'ENERGY',
        'id': 'CMD-CRUDE01',
        'name': 'Crude Oil Mini Smart Trend (10 Qty)',
        'symbol': 'CRUDEOILM',
        'legs': 'CRUDEOILM · EMA(9/21) + VWAP (${_getActiveExpiriesForSymbol('CRUDEOILM').first.futDate})',
        'side': 'BUY',
        'price': 7558.0,
        'qty': 10,
        'cap': 25000.0,
        'col': const Color(0xFFEA580C),
      },
      {
        'sector': 'ENERGY',
        'id': 'CMD-NG01',
        'name': 'NatGas Mini Opening Range Breakout',
        'symbol': 'NATGASMINI',
        'legs': 'NATGASMINI · SuperTrend(10,2) + Vol (${_getActiveExpiriesForSymbol('NATGASMINI').first.futDate})',
        'side': 'BUY',
        'price': 251.0,
        'qty': 250,
        'cap': 25000.0,
        'col': const Color(0xFFD97706),
      },
      {
        'sector': 'BULLION',
        'id': 'CMD-AU01',
        'name': 'Gold Mini London/NY Session VWAP',
        'symbol': 'GOLDM',
        'legs': 'GOLDM · EMA(20) + VWAP Pullback (${_getActiveExpiriesForSymbol('GOLDM').first.futDate})',
        'side': 'BUY',
        'price': 123061.0,
        'qty': 10,
        'cap': 120000.0,
        'col': const Color(0xFFCA8A04),
      },
      {
        'sector': 'BULLION',
        'id': 'CMD-AG01',
        'name': 'Silver Mini Volatility Squeeze Rider',
        'symbol': 'SILVERM',
        'legs': 'SILVERM · Bollinger + RSI(14) (${_getActiveExpiriesForSymbol('SILVERM').first.futDate})',
        'side': 'BUY',
        'price': 152281.0,
        'qty': 5,
        'cap': 120000.0,
        'col': const Color(0xFF64748B),
      },
      {
        'sector': 'BASE METALS',
        'id': 'CMD-CU01',
        'name': 'Copper LME-MCX Spread Trend',
        'symbol': 'COPPER',
        'legs': 'COPPER · ADX(14) + EMA(9/21) (${_getActiveExpiriesForSymbol('COPPER').first.futDate})',
        'side': 'BUY',
        'price': 818.0,
        'qty': 1,
        'cap': 45000.0,
        'col': const Color(0xFFB45309),
      },
      {
        'sector': 'BASE METALS',
        'id': 'CMD-ZN01',
        'name': 'Zinc Mini Intraday Mean Reversion',
        'symbol': 'ZINCMINI',
        'legs': 'ZINCMINI · VWAP + RSI(14) (${_getActiveExpiriesForSymbol('ZINCMINI').first.futDate})',
        'side': 'BUY',
        'price': 282.0,
        'qty': 1,
        'cap': 25000.0,
        'col': const Color(0xFF0284C7),
      },
    ];

    ({double cap, double tgtInr, double slInr, double tgtPct, double slPct}) resolvedCapsFor(
      Map<String, dynamic> st,
      String targetSym,
      int mult,
    ) {
      final sid = (st['id'] ?? '').toString();
      final sName = (st['name'] ?? '').toString();
      final double baseCap = (st['cap'] as num?)?.toDouble() ?? 35000.0;
      final bool isMini = StrategyEngineService.isGoldOrSilverMini('$targetSym $sid $sName');
      const double tgtPct = 2.0;
      final double slPct = isMini ? 1.25 : 1.0;
      final caps = StrategyEngineService.capitalTargets(
        '₹${baseCap.round()} MIS',
        multiplier: mult,
        targetPct: tgtPct,
        stopLossPct: slPct,
        instrument: targetSym,
        strategyId: sid,
        strategyName: sName,
      );
      return (cap: caps.capital, tgtInr: caps.targetInr, slInr: caps.slInr, tgtPct: tgtPct, slPct: slPct);
    }

    Future<void> deployAndExecuteLive(
      Map<String, dynamic> st,
      String targetSym,
      int mult, {
      List<({String symbol, String side, double price})> multiLegs = const [],
    }) async {
      final nowIst = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
      final rc = resolvedCapsFor(st, targetSym, mult);
      final double tgtInr = rc.tgtInr;
      final double slInr = rc.slInr;
      final double baseCap1x = rc.cap / mult.clamp(1, 25);
      final int baseQty = st['qty'] as int;
      final int qtyScaled = baseQty * mult;
      final liveRec = SavedAlgoStrategyRecord(
        id: 'LIVE-${st['id']}',
        name: st['name'] as String,
        instrument: '$targetSym-FUT',
        timeframe: '5m Intraday',
        strategyType: 'MCX ${st['sector']}',
        indicatorRule: '${st['legs']} (${mult}x) • Target +${rc.tgtPct.toStringAsFixed(1)}% (+₹${tgtInr.round()}) / SL -${rc.slPct.toStringAsFixed(2)}% (-₹${slInr.round()})',
        qty: qtyScaled,
        lotMultiplier: mult,
        exchange: 'MCX',
        stopLossPct: rc.slPct,
        targetPct: rc.tgtPct,
        dailyTargetInr: tgtInr,
        dailyMaxLossInr: slInr,
        status: 'RUNNING',
        winRate: 74.5,
        capitalRequired: '₹${NumberFormat('#,##,##0').format(baseCap1x.round())} MIS',
        createdAt: nowIst.toIso8601String(),
      );
      StrategyEngineService.saveStrategy(liveRec, isPaper: false);
      StrategyEngineService.setAutoExecuteArmed(true, isPaper: false);

      final engine = CopyTradingEngine()..syncWithStorage();
      if (!engine.hasConnectedAccount) {
        await engine.fetchServerChildAccountsAndBalances();
      }

      if (multiLegs.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              engine.hasConnectedAccount
                  ? '⚡ "${st['name']}" (${mult}x) saved to Auto Trading (RUNNING · Auto Execution ON)! Will execute ONLY when live BUY/SELL signal confirms (+₹${tgtInr.round()} / -₹${slInr.round()}).'
                  : '⚡ "${st['name']}" (${mult}x) saved to Auto Trading (RUNNING)! Connect a Broker in Parent Children Trading to auto-execute live.',
            ),
            backgroundColor: const Color(0xFF059669),
            duration: const Duration(seconds: 4),
          ),
        );
        return;
      }

      if (!engine.hasConnectedAccount) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('⚡ Saved "${st['name']}" (${mult}x) to Auto Trading (RUNNING)! Connect a broker or place Live order below.'),
            backgroundColor: const Color(0xFF059669),
          ),
        );
        OrderPlacementTicketDialog.show(
          context,
          symbol: multiLegs.first.symbol,
          side: multiLegs.first.side,
          ltp: multiLegs.first.price,
          lotSize: targetSym.toUpperCase() == 'GOLDM' ? mult * 100 : qtyScaled,
          category: 'COMMODITY',
        );
        return;
      }

      CopyExecutionReceipt? lastReceipt;
      final List<String> filledLegs = [];
      final List<String> failedLegs = [];
      for (final leg in multiLegs) {
        final legUpper = leg.symbol.toUpperCase();
        final bool isGoldM = legUpper.startsWith('GOLDM');
        final int liveQty = isGoldM ? mult * 100 : qtyScaled;
        final int liveLot = isGoldM ? 100 : baseQty;
        final r = await engine.replicateTrade(
          symbol: leg.symbol,
          side: leg.side,
          baseQty: liveQty,
          price: leg.price,
          exchange: 'MCX',
          lotSize: liveLot,
        );
        lastReceipt = r;
        if (r.totalAccountsFilled > 0) {
          filledLegs.add('${leg.side} ${leg.symbol}');
          StrategyEngineService.recordLiveOrder(
            strategyId: liveRec.id,
            strategyName: liveRec.name,
            symbol: leg.symbol,
            side: leg.side,
            qty: qtyScaled,
            price: leg.price,
            status: 'FILLED',
            broker: '${engine.masterAccount.broker} (${engine.masterAccount.clientId})',
            orderId: r.legs.isNotEmpty ? r.legs.first.orderId : '',
          );
        } else {
          final reason = r.legs.isNotEmpty ? r.legs.first.message : 'Rejected';
          failedLegs.add('${leg.symbol}: $reason');
        }
      }

      if (!mounted) return;
      if (filledLegs.isNotEmpty) {
        StrategyEngineService.markStrategyInTrade(
          liveRec.id,
          symbol: multiLegs.first.symbol,
          side: multiLegs.first.side,
        );
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            failedLegs.isEmpty
                ? '⚡ LIVE EXECUTED ALL LEGS: ${filledLegs.join(" + ")} (${mult}x · SL -₹${slInr.round()} / Tgt +₹${tgtInr.round()})!'
                : '⚡ ${filledLegs.isEmpty ? "Broker Rejected" : "Executed: ${filledLegs.join(" + ")}"} | Failed: ${failedLegs.join("; ")}',
          ),
          backgroundColor: failedLegs.isEmpty ? const Color(0xFF059669) : const Color(0xFFD97706),
          duration: const Duration(seconds: 5),
        ),
      );
      if (lastReceipt != null && lastReceipt.tradeId != 'ERR-NO-BROKER') {
        CopyTradeReceiptDialog.show(context, lastReceipt);
      }
    }

    void saveAndNotifyPaper(Map<String, dynamic> st, String targetSym, int mult) {
      final nowIst = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
      final rc = resolvedCapsFor(st, targetSym, mult);
      final double tgtInr = rc.tgtInr;
      final double slInr = rc.slInr;
      final double baseCap1x = rc.cap / mult.clamp(1, 25);
      final int baseQty = st['qty'] as int;
      final rec = SavedAlgoStrategyRecord(
        id: 'PPR-${st['id']}',
        name: st['name'] as String,
        instrument: '$targetSym-FUT',
        timeframe: '5m Intraday',
        strategyType: 'MCX ${st['sector']}',
        indicatorRule: '${st['legs']} (${mult}x) • Target +${rc.tgtPct.toStringAsFixed(1)}% (+₹${tgtInr.round()}) / SL -${rc.slPct.toStringAsFixed(2)}% (-₹${slInr.round()})',
        qty: baseQty * mult,
        lotMultiplier: mult,
        exchange: 'MCX',
        stopLossPct: rc.slPct,
        targetPct: rc.tgtPct,
        dailyTargetInr: tgtInr,
        dailyMaxLossInr: slInr,
        status: 'RUNNING',
        winRate: 74.5,
        capitalRequired: '₹${NumberFormat('#,##,##0').format(baseCap1x.round())} MIS',
        createdAt: nowIst.toIso8601String(),
      );
      StrategyEngineService.saveStrategy(rec, isPaper: true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('🧪 Saved "${st['name']}" (${mult}x) to Paper Trading with +${rc.tgtPct.toStringAsFixed(1)}% Target (+₹${tgtInr.round()}) / -${rc.slPct.toStringAsFixed(2)}% SL (-₹${slInr.round()})!'),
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
            Text('1-Click Institutional Commodity Strategies ($sym ATM $atmStrike · Exp $activeExpDate)', style: TextStyle(color: textMain, fontSize: 15, fontWeight: FontWeight.w900)),
            Text(
              (sym == 'GOLDM' || sym == 'SILVERM')
                  ? 'Capital Protected (+₹2,400 Target / -₹1,500 SL)'
                  : 'Capital Protected (+2.0% Target / -1.0% SL)',
              style: const TextStyle(color: Color(0xFF10B981), fontSize: 11, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final cardW = constraints.maxWidth > 900 ? (constraints.maxWidth - 24) / 3 : constraints.maxWidth;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: strategies.map((st) {
                final sid = st['id'] as String;
                final mult = _commodityMultipliers[sid] ?? 1;
                final col = st['col'] as Color;
                final legs = st['legs'] as String;
                final price = st['price'] as double;
                final side = st['side'] as String;
                final rc = resolvedCapsFor(st, sym, mult);
                final scaledCap = rc.cap;
                final tgtInr = rc.tgtInr.round();
                final slInr = rc.slInr.round();
                final qtyScaled = lot * mult;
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
                          Text(st['name'] as String, style: TextStyle(color: col, fontSize: 12.5, fontWeight: FontWeight.w900)),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              InkWell(
                                onTap: () => saveAndNotifyPaper(st, sym, mult),
                                borderRadius: BorderRadius.circular(5),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                  decoration: BoxDecoration(color: const Color(0xFFD97706), borderRadius: BorderRadius.circular(5)),
                                  child: const Text('Paper 🧪', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900)),
                                ),
                              ),
                              const SizedBox(width: 5),
                              InkWell(
                                onTap: () async {
                                  if (sid.endsWith('-STRD')) {
                                    deployAndExecuteLive(st, sym, mult, multiLegs: [
                                      (symbol: '$sym ${atmStrike}CE', side: 'SELL', price: ceLtp),
                                      (symbol: '$sym ${atmStrike}PE', side: 'SELL', price: peLtp),
                                    ]);
                                    return;
                                  }
                                  // Check live 5m trend signal BEFORE firing directional FUT/Spread legs (matches Paper Trading!)
                                  String trendDir = 'NEUTRAL';
                                  try {
                                    final candles = await LiveMarketDataService().fetchCandles(symbol: sym, exchange: 'MCX', timeframe: '5m');
                                    if (candles.length >= 21) {
                                      final closes = candles.map((c) => (c['close'] as num?)?.toDouble() ?? 0.0).toList();
                                      final highs = candles.map((c) => (c['high'] as num?)?.toDouble() ?? 0.0).toList();
                                      final lows = candles.map((c) => (c['low'] as num?)?.toDouble() ?? 0.0).toList();
                                      final vols = candles.map((c) => (c['volume'] as num?)?.toDouble() ?? 1.0).toList();
                                      double ema(int p) {
                                        final k = 2.0 / (p + 1);
                                        var v = closes.first;
                                        for (final x in closes.skip(1)) {
                                          v = x * k + v * (1 - k);
                                        }
                                        return v;
                                      }
                                      final e9 = ema(9);
                                      final e21 = ema(21);
                                      double pv = 0.0, tv = 0.0;
                                      for (int i = math.max(0, closes.length - 18); i < closes.length; i++) {
                                        final tp = (highs[i] + lows[i] + closes[i]) / 3.0;
                                        final vv = vols[i] > 0 ? vols[i] : 1.0;
                                        pv += tp * vv;
                                        tv += vv;
                                      }
                                      final vwap = tv > 0 ? pv / tv : closes.last;
                                      if (e9 > e21 && closes.last >= vwap) {
                                        trendDir = 'BUY';
                                      } else if (e9 < e21 && closes.last <= vwap) {
                                        trendDir = 'SELL';
                                      }
                                    }
                                  } catch (_) {}
                                  if (trendDir == 'NEUTRAL') {
                                    // Signal is sideways/neutral -> deploy into Auto Trading RUNNING & wait cleanly like Paper Trading!
                                    deployAndExecuteLive(st, sym, mult);
                                    return;
                                  }
                                  final List<({String symbol, String side, double price})> legsToPlace;
                                  if (sid.endsWith('-HDG')) {
                                    legsToPlace = trendDir == 'SELL'
                                        ? [
                                            (symbol: '$sym-FUT', side: 'SELL', price: spot),
                                            (symbol: '$sym ${atmStrike}CE', side: 'BUY', price: ceLtp),
                                          ]
                                        : [
                                            (symbol: '$sym-FUT', side: 'BUY', price: spot),
                                            (symbol: '$sym ${atmStrike}PE', side: 'BUY', price: peLtp),
                                          ];
                                  } else {
                                    // Bull Call Spread when BUY trend, Bear Put Spread when SELL trend
                                    final peOtmRow = allStrikes[(atmIdx - 1).clamp(0, allStrikes.length - 1)];
                                    final peOtmLtp = (peOtmRow['peLtp'] as num?)?.toDouble() ?? peLtp * 0.55;
                                    legsToPlace = trendDir == 'SELL'
                                        ? [
                                            (symbol: '$sym ${atmStrike}PE', side: 'BUY', price: peLtp),
                                            (symbol: '$sym ${peOtmRow['strike']}PE', side: 'SELL', price: peOtmLtp),
                                          ]
                                        : [
                                            (symbol: '$sym ${atmStrike}CE', side: 'BUY', price: ceLtp),
                                            (symbol: '$sym ${otmRow['strike']}CE', side: 'SELL', price: otmCeLtp),
                                          ];
                                  }
                                  deployAndExecuteLive(st, sym, mult, multiLegs: legsToPlace);
                                },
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
                      Text('Cap ₹${NumberFormat('#,##,##0').format(scaledCap.round())} · Tgt +${rc.tgtPct.toStringAsFixed(1)}% (+₹$tgtInr) · SL -${rc.slPct.toStringAsFixed(2)}% (-₹$slInr)', style: TextStyle(color: textSub, fontSize: 10.5)),
                      const SizedBox(height: 6),
                      Row(
                        children: [1, 2, 3, 5].map((m) {
                          final isSel = m == mult;
                          return Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: InkWell(
                              onTap: () => setState(() => _commodityMultipliers[sid] = m),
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
            Text('Best MCX Strategies Across Energy, Bullion & Base Metals', style: TextStyle(color: textMain, fontSize: 14.5, fontWeight: FontWeight.w900)),
            const Text('Real Angel One Expiries · Capital Protected Targets & SL', style: TextStyle(color: Color(0xFF38BDF8), fontSize: 11, fontWeight: FontWeight.bold)),
          ],
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final cardW = constraints.maxWidth > 900 ? (constraints.maxWidth - 24) / 3 : constraints.maxWidth;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: sectorAllStars.map((st) {
                final sid = st['id'] as String;
                final mult = _commodityMultipliers[sid] ?? 1;
                final col = st['col'] as Color;
                final targetSym = st['symbol'] as String;
                final legs = st['legs'] as String;
                final price = st['price'] as double;
                final side = st['side'] as String;
                final baseQty = st['qty'] as int;
                final qtyScaled = baseQty * mult;
                final rc = resolvedCapsFor(st, targetSym, mult);
                final scaledCap = rc.cap;
                final tgtInr = rc.tgtInr.round();
                final slInr = rc.slInr.round();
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
                                onTap: () => saveAndNotifyPaper(st, targetSym, mult),
                                borderRadius: BorderRadius.circular(5),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                  decoration: BoxDecoration(color: const Color(0xFFD97706), borderRadius: BorderRadius.circular(5)),
                                  child: const Text('Paper 🧪', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900)),
                                ),
                              ),
                              const SizedBox(width: 5),
                              InkWell(
                                onTap: () => deployAndExecuteLive(st, targetSym, mult),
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
                      Text('Qty $qtyScaled · Cap ₹${NumberFormat('#,##,##0').format(scaledCap.round())} · Tgt +${rc.tgtPct.toStringAsFixed(1)}% (+₹$tgtInr) / SL -${rc.slPct.toStringAsFixed(2)}% (-₹$slInr)', style: TextStyle(color: textSub, fontSize: 10), maxLines: 2, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 6),
                      Row(
                        children: [1, 2, 3, 5].map((m) {
                          final isSel = m == mult;
                          return Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: InkWell(
                              onTap: () => setState(() => _commodityMultipliers[sid] = m),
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

  Widget _buildOptionsWatchlistSection({
    required bool isDark,
    required Color cardBg,
    required Color borderCol,
    required Color textMain,
    required Color textSub,
    required String sym,
    required int lot,
    required List<Map<String, dynamic>> strikes,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: borderCol)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Options Watchlist', style: TextStyle(color: textMain, fontSize: 16, fontWeight: FontWeight.w900)),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(color: const Color(0xFF10B981).withOpacity(0.12), borderRadius: BorderRadius.circular(4)),
                    child: Text('LIVE GREEKS & OI (${_expiryOptDate()})', style: const TextStyle(color: Color(0xFF10B981), fontSize: 10, fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
              _segmentedToggle(
                options: const ['Call', 'Put', 'Straddle'],
                selected: _optionTypeMode == 'CALL' ? 'Call' : (_optionTypeMode == 'PUT' ? 'Put' : 'Straddle'),
                isDark: isDark,
                onSelect: (val) {
                  setState(() {
                    _optionTypeMode = val == 'Call' ? 'CALL' : (val == 'Put' ? 'PUT' : 'BOTH');
                  });
                },
              ),
            ],
          ),
          const SizedBox(height: 16),

          if (strikes.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(child: Text('No strikes matching "$_strikeFilter"', style: TextStyle(color: textSub, fontSize: 13))),
            )
          else
            Column(
              children: strikes.expand((row) {
                final List<Widget> widgets = [];
                if (_optionTypeMode == 'CALL' || _optionTypeMode == 'BOTH') {
                  widgets.add(_buildOptionStrikeTile(row: row, isCall: true, sym: sym, lot: lot, isDark: isDark, borderCol: borderCol, textMain: textMain, textSub: textSub));
                }
                if (_optionTypeMode == 'PUT' || _optionTypeMode == 'BOTH') {
                  widgets.add(_buildOptionStrikeTile(row: row, isCall: false, sym: sym, lot: lot, isDark: isDark, borderCol: borderCol, textMain: textMain, textSub: textSub));
                }
                return widgets;
              }).toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildOptionStrikeTile({
    required Map<String, dynamic> row,
    required bool isCall,
    required String sym,
    required int lot,
    required bool isDark,
    required Color borderCol,
    required Color textMain,
    required Color textSub,
  }) {
    final strike = row['strike'] as int;
    final moneyness = (isCall ? row['ceMoneyness'] : row['peMoneyness']) as String;
    final ltp = (isCall ? row['ceLtp'] : row['peLtp']) as double;
    final chg = (isCall ? row['ceChg'] : row['peChg']) as double;
    final chgPct = (isCall ? row['ceChgPct'] : row['peChgPct']) as double;
    final delta = (isCall ? row['ceDelta'] : row['peDelta']) as double;
    final oi = (isCall ? row['ceOi'] : row['peOi']) as String;
    final oiNorm = (isCall ? row['ceOiNorm'] : row['peOiNorm']) as double;
    final vol = (isCall ? row['ceVol'] : row['peVol']) as String;
    final iv = (isCall ? row['ceIv'] : row['peIv']) as String;
    final isUp = chg >= 0;
    final optType = isCall ? 'CE' : 'PE';
    final fullContract = (isCall ? row['callSymbol'] : row['putSymbol'])?.toString().isNotEmpty == true
        ? (isCall ? row['callSymbol'] : row['putSymbol']).toString()
        : '$sym $strike $optType';
    final optionToken = (isCall ? row['callToken'] : row['putToken'])?.toString() ?? '';
    final effectiveLot = _liveMcxOptionLots[sym.toUpperCase()] ?? lot;

    Color mFg = const Color(0xFF64748B);
    Color mBg = const Color(0xFF64748B).withOpacity(0.14);
    if (moneyness == 'ITM') {
      mFg = const Color(0xFF059669);
      mBg = const Color(0xFF10B981).withOpacity(0.16);
    } else if (moneyness == 'ATM') {
      mFg = const Color(0xFFD97706);
      mBg = const Color(0xFFF59E0B).withOpacity(0.18);
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: moneyness == 'ATM'
            ? const Color(0xFFF59E0B).withOpacity(isDark ? 0.08 : 0.04)
            : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC)),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: moneyness == 'ATM' ? const Color(0xFFF59E0B).withOpacity(0.55) : borderCol),
      ),
      child: LayoutBuilder(
        builder: (context, rowConstraints) {
          final infoCol = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(sym, style: TextStyle(color: textMain, fontSize: 14, fontWeight: FontWeight.w900)),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: mBg, borderRadius: BorderRadius.circular(4)),
                    child: Text(moneyness, style: TextStyle(color: mFg, fontSize: 10, fontWeight: FontWeight.w900)),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: (isCall ? const Color(0xFF10B981) : const Color(0xFFEF4444)).withOpacity(0.14), borderRadius: BorderRadius.circular(4)),
                    child: Text(optType, style: TextStyle(color: isCall ? const Color(0xFF10B981) : const Color(0xFFEF4444), fontSize: 10, fontWeight: FontWeight.w900)),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${_expiryOptDate()}  $strike $optType   ·   OI: $oi  ·  Vol: $vol  ·  IV: $iv  ·  Δ $delta',
                style: TextStyle(color: textSub, fontSize: 11.5, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 5),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 180),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: oiNorm,
                    minHeight: 3.5,
                    backgroundColor: Colors.grey.withOpacity(0.18),
                    valueColor: AlwaysStoppedAnimation<Color>(isCall ? const Color(0xFF10B981) : const Color(0xFFEF4444)),
                  ),
                ),
              ),
            ],
          );
          final priceCol = Column(
            crossAxisAlignment: rowConstraints.maxWidth >= 560 ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              Text(
                '₹${_formatIndianPrice(ltp)} ${isUp ? '▲' : '▼'}',
                style: TextStyle(color: isUp ? const Color(0xFF10B981) : const Color(0xFFEF4444), fontSize: 15, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 2),
              Text(
                '${isUp ? '+' : ''}₹${chg.toStringAsFixed(2)} (${isUp ? '+' : ''}${chgPct.toStringAsFixed(2)}%)',
                style: TextStyle(color: isUp ? const Color(0xFF10B981) : const Color(0xFFEF4444), fontSize: 11, fontWeight: FontWeight.w700),
              ),
            ],
          );
          final buyBtn = InkWell(
            onTap: () {
              OrderPlacementTicketDialog.show(context, symbol: fullContract, token: optionToken.isNotEmpty ? optionToken : null, side: 'BUY', ltp: ltp, lotSize: effectiveLot, category: 'COMMODITY');
            },
            borderRadius: BorderRadius.circular(5),
            child: Container(
              width: 32,
              height: 30,
              decoration: BoxDecoration(color: const Color(0xFF059669), borderRadius: BorderRadius.circular(5)),
              alignment: Alignment.center,
              child: const Text('B', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
            ),
          );
          final sellBtn = InkWell(
            onTap: () {
              OrderPlacementTicketDialog.show(context, symbol: fullContract, token: optionToken.isNotEmpty ? optionToken : null, side: 'SELL', ltp: ltp, lotSize: effectiveLot, category: 'COMMODITY');
            },
            borderRadius: BorderRadius.circular(5),
            child: Container(
              width: 32,
              height: 30,
              decoration: BoxDecoration(color: const Color(0xFFEF4444), borderRadius: BorderRadius.circular(5)),
              alignment: Alignment.center,
              child: const Text('S', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
            ),
          );
          final copyBtn = Tooltip(
            message: 'Replicate across all ${CopyTradingEngine().totalAccountsCount} connected brokers',
            child: InkWell(
              onTap: () async {
                if (!CopyTradingEngine().hasConnectedAccount) {
                  OrderPlacementTicketDialog.show(context, symbol: fullContract, token: optionToken.isNotEmpty ? optionToken : null, side: 'BUY', ltp: ltp, lotSize: effectiveLot, category: 'COMMODITY');
                  return;
                }
                final messenger = ScaffoldMessenger.of(context);
                final snappedLtp = ((ltp * 20.0).round() / 20.0);
                final receipt = await CopyTradingEngine().replicateTrade(
                  symbol: fullContract,
                  side: 'BUY',
                  baseQty: effectiveLot,
                  price: snappedLtp,
                  orderType: 'LIMIT',
                  productType: 'CARRYFORWARD',
                  lotSize: effectiveLot,
                  exchange: 'MCX',
                  symbolToken: optionToken.isNotEmpty ? optionToken : null,
                );
                if (!mounted) return;
                final filled = receipt.totalAccountsFilled;
                final total = receipt.totalAccountsTargeted;
                final firstErr = receipt.legs.where((l) => l.status == 'REJECTED').map((l) => '${l.clientId}: ${l.message}').firstOrNull ?? '';
                messenger.showSnackBar(
                  SnackBar(
                    content: Text(filled > 0
                        ? '⚡ $fullContract filled on $filled/$total brokers${firstErr.isNotEmpty ? ' ($firstErr)' : ''}'
                        : '❌ $fullContract rejected ($firstErr)'),
                    backgroundColor: filled > 0 ? const Color(0xFF059669) : const Color(0xFFDC2626),
                  ),
                );
              },
              borderRadius: BorderRadius.circular(5),
              child: Container(
                width: 32,
                height: 30,
                decoration: BoxDecoration(
                  color: const Color(0xFF38BDF8).withOpacity(0.16),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: const Color(0xFF38BDF8).withOpacity(0.5)),
                ),
                alignment: Alignment.center,
                child: const Icon(Icons.bolt_rounded, color: Color(0xFF38BDF8), size: 16),
              ),
            ),
          );
          if (rowConstraints.maxWidth >= 560) {
            return Row(
              children: [
                Expanded(flex: 3, child: infoCol),
                priceCol,
                const SizedBox(width: 16),
                buyBtn,
                const SizedBox(width: 6),
                sellBtn,
                const SizedBox(width: 6),
                copyBtn,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              infoCol,
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  priceCol,
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      buyBtn,
                      const SizedBox(width: 6),
                      sellBtn,
                      const SizedBox(width: 6),
                      copyBtn,
                    ],
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  // ── Upgraded OHLC Candlestick & EMA Chart Modal ──
  void _showCommodityChartModal(BuildContext context, String sym, double spot, List<double> spark, bool isDark) {
    String selectedTf = '15m';
    final lot = _commodities[_selectedCommodityIdx]['lot'] as int;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => Dialog(
          backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.candlestick_chart_rounded, color: Color(0xFF38BDF8), size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '$sym ($_selectedExchange ${_effectiveExpiryCode(sym)}) · Institutional Candlestick & EMA',
                          style: TextStyle(color: isDark ? Colors.white : const Color(0xFF0F172A), fontSize: 16, fontWeight: FontWeight.w900),
                        ),
                      ),
                      Wrap(
                        spacing: 4,
                        children: ['5m', '15m', '1H', '4H', '1D'].map((tf) {
                          final active = tf == selectedTf;
                          return InkWell(
                            onTap: () => setModalState(() => selectedTf = tf),
                            borderRadius: BorderRadius.circular(5),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: active ? const Color(0xFF2563EB) : (isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0)),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(tf, style: TextStyle(color: active ? Colors.white : const Color(0xFF94A3B8), fontSize: 11, fontWeight: FontWeight.w800)),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(width: 8),
                      IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(ctx)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    height: 270,
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF090D16),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF1E293B)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '$selectedTf  |  LTP ₹${_formatIndianPrice(spot)}  |  EMA(20) ₹${_formatIndianPrice(spot * 0.994)}  |  VWAP ₹${_formatIndianPrice(spot * 0.996)}',
                              style: const TextStyle(color: Color(0xFF10B981), fontSize: 11.5, fontWeight: FontWeight.bold),
                            ),
                            const Text('SUPERTREND (10,3): BUY 🟢', style: TextStyle(color: Color(0xFF34D399), fontSize: 11, fontWeight: FontWeight.w900)),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Expanded(
                          child: CustomPaint(
                            size: const Size(double.infinity, double.infinity),
                            painter: _OhlcCandlestickPainter(tfSeed: selectedTf.hashCode),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Pivot: ₹${_formatIndianPrice(spot * 0.997)}   ·   R1: ₹${_formatIndianPrice(spot * 1.008)}   ·   S1: ₹${_formatIndianPrice(spot * 0.991)}',
                        style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5, fontWeight: FontWeight.bold),
                      ),
                      Row(
                        children: [
                          ElevatedButton(
                            onPressed: () {
                              Navigator.pop(ctx);
                              OrderPlacementTicketDialog.show(context, symbol: '$sym FUT', side: 'BUY', ltp: spot, lotSize: lot, category: 'COMMODITY');
                            },
                            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669)),
                            child: const Text('BUY FUT', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton(
                            onPressed: () {
                              Navigator.pop(ctx);
                              OrderPlacementTicketDialog.show(context, symbol: '$sym FUT', side: 'SELL', ltp: spot, lotSize: lot, category: 'COMMODITY');
                            },
                            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
                            child: const Text('SELL FUT', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Upgraded Dual-Side MCX Option Chain Modal with OI Bars ──
  void _showFullOptionChainModal(BuildContext context) {
    final c = _commodities[_selectedCommodityIdx];
    final sym = c['symbol'] as String;
    final lot = c['lot'] as int;
    final strikes = _buildStrikesForCommodity(c);
    final isDark = ThemeModeService.isDarkModeNotifier.value;

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920, maxHeight: 650),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.table_chart_rounded, color: Color(0xFF10B981), size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '$sym ($_selectedExchange · ${_effectiveExpiryCode(sym)}) Commodity Option Chain',
                        style: TextStyle(color: isDark ? Colors.white : const Color(0xFF0F172A), fontSize: 16, fontWeight: FontWeight.w900),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(ctx)),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final tableW = constraints.maxWidth < 740 ? 740.0 : constraints.maxWidth;
                      return SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: SizedBox(
                          width: tableW,
                          height: constraints.maxHeight,
                          child: Column(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                                decoration: BoxDecoration(color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(8)),
                                child: const Row(
                                  children: [
                                    Expanded(flex: 2, child: Text('CALL OI BAR', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900))),
                                    Expanded(child: Text('IV / Δ', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900))),
                                    Expanded(child: Text('CALL LTP', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: Color(0xFF10B981)))),
                                    Expanded(child: Text('STRIKE', textAlign: TextAlign.center, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900))),
                                    Expanded(child: Text('PUT LTP', textAlign: TextAlign.right, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: Color(0xFFEF4444)))),
                                    Expanded(child: Text('IV / Δ', textAlign: TextAlign.right, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900))),
                                    Expanded(flex: 2, child: Text('PUT OI BAR', textAlign: TextAlign.right, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900))),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                              Expanded(
                                child: ListView.separated(
                                  itemCount: strikes.length,
                                  separatorBuilder: (_, __) => const Divider(height: 1),
                                  itemBuilder: (_, idx) {
                                    final r = strikes[idx];
                                    final strike = r['strike'] as int;
                                    final ceLtp = r['ceLtp'] as double;
                                    final peLtp = r['peLtp'] as double;
                                    final ceOiNorm = r['ceOiNorm'] as double;
                                    final peOiNorm = r['peOiNorm'] as double;
                                    final isAtm = r['ceMoneyness'] == 'ATM';

                                    return Container(
                                      color: isAtm ? const Color(0xFFF59E0B).withOpacity(0.12) : Colors.transparent,
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            flex: 2,
                                            child: Row(
                                              children: [
                                                SizedBox(width: 44, child: Text('${r['ceOi']}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold))),
                                                Expanded(
                                                  child: FractionallySizedBox(
                                                    alignment: Alignment.centerLeft,
                                                    widthFactor: ceOiNorm,
                                                    child: Container(height: 7, decoration: BoxDecoration(color: const Color(0xFF10B981).withOpacity(0.65), borderRadius: BorderRadius.circular(3))),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Expanded(child: Text('${r['ceIv']} / ${r['ceDelta']}', style: const TextStyle(fontSize: 10.5, color: Color(0xFF94A3B8)))),
                                          Expanded(
                                            child: InkWell(
                                              onTap: () {
                                                Navigator.pop(ctx);
                                                OrderPlacementTicketDialog.show(context, symbol: '$sym $strike CE', side: 'BUY', ltp: ceLtp, lotSize: lot, category: 'COMMODITY');
                                              },
                                              child: Text('₹$ceLtp', style: const TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.bold, fontSize: 12.5)),
                                            ),
                                          ),
                                          Expanded(
                                            child: Text(
                                              isAtm ? '$strike ATM' : '$strike',
                                              textAlign: TextAlign.center,
                                              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: isAtm ? const Color(0xFFF59E0B) : null),
                                            ),
                                          ),
                                          Expanded(
                                            child: InkWell(
                                              onTap: () {
                                                Navigator.pop(ctx);
                                                OrderPlacementTicketDialog.show(context, symbol: '$sym $strike PE', side: 'BUY', ltp: peLtp, lotSize: lot, category: 'COMMODITY');
                                              },
                                              child: Text('₹$peLtp', textAlign: TextAlign.right, style: const TextStyle(color: Color(0xFFEF4444), fontWeight: FontWeight.bold, fontSize: 12.5)),
                                            ),
                                          ),
                                          Expanded(child: Text('${r['peIv']} / ${r['peDelta']}', textAlign: TextAlign.right, style: const TextStyle(fontSize: 10.5, color: Color(0xFF94A3B8)))),
                                          Expanded(
                                            flex: 2,
                                            child: Row(
                                              children: [
                                                Expanded(
                                                  child: FractionallySizedBox(
                                                    alignment: Alignment.centerRight,
                                                    widthFactor: peOiNorm,
                                                    child: Container(height: 7, decoration: BoxDecoration(color: const Color(0xFFEF4444).withOpacity(0.65), borderRadius: BorderRadius.circular(3))),
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                SizedBox(width: 44, child: Text('${r['peOi']}', textAlign: TextAlign.right, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold))),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CommoditySparklinePainter extends CustomPainter {
  final List<double> points;
  final Color color;

  const _CommoditySparklinePainter({required this.points, required this.color});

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
        colors: [color.withOpacity(0.32), color.withOpacity(0.0)],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(fillPath, fillPaint);

    final linePaint = Paint()
      ..color = color
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;
    canvas.drawPath(path, linePaint);
  }

  @override
  bool shouldRepaint(covariant _CommoditySparklinePainter oldDelegate) =>
      oldDelegate.points != points || oldDelegate.color != color;
}

class _OhlcCandlestickPainter extends CustomPainter {
  final int tfSeed;
  const _OhlcCandlestickPainter({required this.tfSeed});

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = const Color(0xFF1E293B)
      ..strokeWidth = 1;
    for (int g = 1; g <= 3; g++) {
      final y = (g / 4) * size.height;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    const count = 24;
    final slotW = size.width / count;
    final candleW = slotW * 0.56;
    final r = math.Random(tfSeed + 42);
    double cursor = 0.68;
    final emaPath = Path();

    for (int i = 0; i < count; i++) {
      final isBull = (i % 5 != 2) ? r.nextDouble() > 0.35 : false;
      final move = (r.nextDouble() * 0.08 + 0.02) * (isBull ? -1 : 1);
      final open = cursor.clamp(0.18, 0.82);
      final close = (cursor + move).clamp(0.14, 0.84);
      final high = math.min(open, close) - r.nextDouble() * 0.05;
      final low = math.max(open, close) + r.nextDouble() * 0.05;
      cursor = close;

      final xCenter = i * slotW + slotW / 2;
      final col = close <= open ? const Color(0xFF10B981) : const Color(0xFFEF4444);
      final paint = Paint()
        ..color = col
        ..strokeWidth = 1.6;

      canvas.drawLine(Offset(xCenter, high * size.height), Offset(xCenter, low * size.height), paint);
      final rectTop = math.min(open, close) * size.height;
      final rectH = math.max(4.0, (open - close).abs() * size.height);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(xCenter - candleW / 2, rectTop, candleW, rectH), const Radius.circular(1.5)),
        paint..style = PaintingStyle.fill,
      );

      final emaY = ((open + close) / 2 + 0.05) * size.height;
      if (i == 0) {
        emaPath.moveTo(xCenter, emaY);
      } else {
        emaPath.lineTo(xCenter, emaY);
      }
    }

    final emaPaint = Paint()
      ..color = const Color(0xFF38BDF8)
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke;
    canvas.drawPath(emaPath, emaPaint);
  }

  @override
  bool shouldRepaint(covariant _OhlcCandlestickPainter oldDelegate) => oldDelegate.tfSeed != tfSeed;
}
