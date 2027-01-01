import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../../../constants/api_url_constants.dart';
import '../../../service/copy_trading_engine.dart';
import '../../../service/live_market_data_service.dart';
import '../../../service/pine_script_interpreter.dart';
import '../../../service/strategy_engine_service.dart';
import '../../../reusable_widets/copy_trade_receipt_dialog.dart';
import '../../../service/theme_mode_service.dart';

class AlgoStrategiesView extends StatefulWidget {
  final bool paperTradingOnly;
  final VoidCallback? onNavigateToRealAutoTrading;

  const AlgoStrategiesView({
    super.key,
    this.paperTradingOnly = false,
    this.onNavigateToRealAutoTrading,
  });

  @override
  State<AlgoStrategiesView> createState() => _AlgoStrategiesViewState();
}

// ── Models ───────────────────────────────────────────────────────────────────

class AlgoStrategyModel {
  final String id;
  final String name;
  final String instrument;
  final String timeframe;
  final String strategyType;
  final String indicatorRule;
  final String programCode;
  final int qty;
  final int lotMultiplier;
  final String exchange;
  double stopLossPct;
  double targetPct;
  double dailyTargetInr;
  double dailyMaxLossInr;
  String status; // 'RUNNING', 'PAUSED'
  String lastTradeDate;
  String dailyCycleState; // 'IDLE', 'IN_TRADE', 'DONE_TODAY'
  String dailyExitReason;
  String activeSymbol;
  String entrySide;
  List<String> deployedBrokers;
  double todayPnl;
  int signalsTriggered;
  final double winRate;
  final String capitalRequired;
  final String createdAt;

  AlgoStrategyModel({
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
    required this.deployedBrokers,
    required this.todayPnl,
    required this.signalsTriggered,
    required this.winRate,
    required this.capitalRequired,
    required this.createdAt,
  });
}

class ExecutionLog {
  final String id;
  final String timestamp;
  final String strategyName;
  final String instrument;
  final String action;
  final int quantity;
  final double price;
  final String broker;
  final int latencyMs;
  final String orderId;
  final String status;

  ExecutionLog({
    required this.id,
    required this.timestamp,
    required this.strategyName,
    required this.instrument,
    required this.action,
    required this.quantity,
    required this.price,
    required this.broker,
    required this.latencyMs,
    required this.orderId,
    required this.status,
  });
}

class MarketplaceTemplate {
  final String id;
  final String title;
  final String category;
  final String description;
  final String instrument;
  final String timeframe;
  final String indicators;
  final double winRate;
  final double maxDrawdown;
  final double targetRoi;
  final String capitalReq;
  final String risk;
  final List<String> tags;
  final double sharpeRatio;
  final double calmarRatio;
  final double cagr1y;
  final List<double> monthlyPnl;

  const MarketplaceTemplate({
    required this.id,
    required this.title,
    required this.category,
    required this.description,
    required this.instrument,
    required this.timeframe,
    required this.indicators,
    required this.winRate,
    required this.maxDrawdown,
    required this.targetRoi,
    required this.capitalReq,
    required this.risk,
    required this.tags,
    this.sharpeRatio = 2.45,
    this.calmarRatio = 3.60,
    this.cagr1y = 64.5,
    this.monthlyPnl = const [5.8, 4.2, -1.1, 7.4, 6.1, 3.8, 8.2, -0.6, 9.1, 4.9, 5.5, 7.2],
  });
}

// ── State ────────────────────────────────────────────────────────────────────

class _LiveSignalSnapshot {
  final String symbol;
  final String direction; // 'BUY', 'SELL', 'NEUTRAL'
  final double ltp;
  final double ema9;
  final double ema21;
  final double rsi14;
  final double vwap;
  final String summary;

  const _LiveSignalSnapshot({
    required this.symbol,
    required this.direction,
    required this.ltp,
    required this.ema9,
    required this.ema21,
    required this.rsi14,
    required this.vwap,
    required this.summary,
  });
}

class _AlgoStrategiesViewState extends State<AlgoStrategiesView>
    with SingleTickerProviderStateMixin {
  final TextEditingController _aiPromptCtrl = TextEditingController(
    text: 'At 09:20 AM sell ATM Call & Put for Bank Nifty with 25% stop loss per leg, square off at 03:15 PM',
  );
  bool _isGeneratingAiStrategy = false;

  late TabController _tabController;
  bool _isExecutingSimulation = false;
  String _terminalSymbol = 'RELIANCE';
  int _terminalQty = 1;
  final TextEditingController _terminalQtyCtrl = TextEditingController(text: '1');
  String _terminalProduct = 'MIS (Intraday)';

  void _setTerminalQty(int qty) {
    final safeQty = qty.clamp(1, 99999);
    setState(() {
      _terminalQty = safeQty;
      if (_terminalQtyCtrl.text != '$safeQty') {
        _terminalQtyCtrl.value = TextEditingValue(
          text: '$safeQty',
          selection: TextSelection.collapsed(offset: '$safeQty'.length),
        );
      }
    });
  }
  double _terminalPrice = 0.0;
  String _activeFilter = 'ALL';
  String _pnlLedgerPeriod = 'DAILY'; // 'DAILY' | 'MONTHLY' | 'YEARLY'
  final Map<String, int> _templateMultipliers = {}; // Client 1x, 2x, 3x, 5x choice per strategy template
  bool _isPaperMode = false;
  bool get _isPaperView => widget.paperTradingOnly;
  bool get _effectivePaperMode => widget.paperTradingOnly;
  bool _isScanningSignals = false;
  bool _autoExecuteArmed = false;
  bool _autoExecuteCycleBusy = false;
  final Map<String, DateTime> _lastAutoExecAt = {};
  final Map<String, String> _lastAutoExecDir = {};
  final Map<String, _LiveSignalSnapshot> _liveSignals = {};
  final Map<String, String> _strategySignals = {};
  final Map<String, double> _strategySignalPrices = {};
  DateTime? _lastSignalScanAt;

  // Strictly holds ONLY strategies explicitly deployed by the logged-in user (loaded from persistent storage).
  // Deleted strategies stay removed and PAUSED strategies stay PAUSED across logout/login.
  final List<AlgoStrategyModel> _strategies = [];

  final List<MarketplaceTemplate> _marketplaceTemplates = [
    MarketplaceTemplate(
      id: 'PRO-DC-MCX',
      title: 'MCX Crude Oil Mini • Double-Candle + Trend Suite Pro (2nd Green BUY / 2nd Red SELL)',
      category: 'MCX Crude Oil Mini · 10xTrading + Turtle Suite',
      description: 'Dedicated CRUDEOILM-FUT (Lot 10) strategy using your chart indicators: automatically BUYs on the 2nd consecutive higher Green candle above 10xTrading EMA(9/21) & Turtle Breakout midline, and automatically SELLs on the 2nd consecutive lower Red candle below Trend Suite & VWAP. Strict 1:2 Target +2.0% / SL -1.0%.',
      instrument: 'CRUDEOILM-FUT',
      timeframe: '15m / MCX',
      indicators: '2nd Higher Green BUY / 2nd Lower Red SELL + 10xTrading EMA(9/21) + Turtle Breakout + VWAP • Lot 10 • 2.0% Target / 1.0% SL',
      winRate: 76.5,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 66.4,
      capitalReq: '₹25,000–₹35,000 MIS',
      risk: 'LOW-MEDIUM',
      sharpeRatio: 2.94,
      calmarRatio: 4.18,
      tags: ['2ND GREEN BUY', '2ND RED SELL', 'CRUDEOILM', '2.0% TARGET'],
      monthlyPnl: [6.2, 5.4, 2.8, 7.1, 5.9, 4.3, 7.6, 3.4, 6.8, 5.2, 6.4, 7.0],
    ),
    MarketplaceTemplate(
      id: 'PRO-OPT-N50',
      title: 'NIFTY 50 Options • QuantAlgo Directional Only (Skip Flat/Range)',
      category: 'NIFTY 50 Options · Bullish / Bearish Only',
      description: 'Built from QuantAlgo(20) + EMA(9/20): stays strictly NEUTRAL (no trade) whenever NIFTY 50 is range-bound or flat. Enters BUY (CE) only on strong Bullish breakout above trend lines, or SELL (PE) only on strong Bearish breakdown. 2.0% Target / 1.0% SL.',
      instrument: 'NIFTY50-OPT',
      timeframe: '15m / Intraday',
      indicators: 'QuantAlgo(20) + EMA(9/20) • Range-Bound = NEUTRAL (Skip)',
      winRate: 78.4,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 68.5,
      capitalReq: '₹35,000–₹50,000 MIS',
      risk: 'LOW-MEDIUM',
      sharpeRatio: 3.02,
      calmarRatio: 4.25,
      tags: ['NIFTY 50 OPTIONS', 'NO RANGE TRADE', 'QUANTALGO', '2.0% TARGET'],
      monthlyPnl: [6.8, 5.1, 2.4, 7.6, 5.9, 4.2, 8.1, 3.2, 7.4, 5.6, 6.7, 7.3],
    ),
    MarketplaceTemplate(
      id: 'PRO-OPT-BNF',
      title: 'BANK NIFTY Options • QuantAlgo Directional Only (Skip Flat/Range)',
      category: 'BANK NIFTY Options · Bullish / Bearish Only',
      description: 'Built from QuantAlgo(20) + EMA(9/20): skips flat/choppy BANK NIFTY sessions cleanly (NEUTRAL). Fires BUY (CE) only on clear Bullish momentum and SELL (PE) only on clear Bearish momentum. 2.0% Target / 1.0% SL.',
      instrument: 'BANKNIFTY-OPT',
      timeframe: '15m / Intraday',
      indicators: 'QuantAlgo(20) + EMA(9/20) • Range-Bound = NEUTRAL (Skip)',
      winRate: 77.2,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 72.1,
      capitalReq: '₹35,000–₹50,000 MIS',
      risk: 'LOW-MEDIUM',
      sharpeRatio: 2.95,
      calmarRatio: 4.10,
      tags: ['BANKNIFTY OPTIONS', 'NO RANGE TRADE', 'QUANTALGO', '2.0% TARGET'],
      monthlyPnl: [7.1, 5.5, 2.1, 8.0, 6.2, 4.0, 8.4, 3.5, 7.8, 5.9, 6.9, 7.6],
    ),
    MarketplaceTemplate(
      id: 'AUTO-201',
      title: 'NIFTY 50 15m Pullback + Trend Rider (2.0% Target · 1.0% SL)',
      category: 'Disciplined Index Trend · Intraday MIS',
      description: '1 entry per trading day on NIFTY 50: Buy EMA(9) > EMA(21) above EMA(50) & RSI 50-72. Auto-exits at +2.0% target or -1.0% stop loss on investment capital.',
      instrument: 'NIFTY50-INDEX',
      timeframe: '15m / Intraday',
      indicators: 'EMA(9/21/50) + RSI(14) • 2.0% Target / 1.0% SL',
      winRate: 64.0,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 48.6,
      capitalReq: '₹25,000 MIS',
      risk: 'LOW',
      sharpeRatio: 2.35,
      calmarRatio: 3.10,
      tags: ['DAILY 1-TRADE', 'NIFTY 50', '2.0% TARGET', '1.0% SL'],
      monthlyPnl: [4.2, 3.8, 1.5, 5.1, 3.9, 2.8, 4.6, 2.1, 5.4, 3.7, 4.1, 4.8],
    ),
    MarketplaceTemplate(
      id: 'PY-9340139',
      title: 'Panchayagnam Alpha • NIFTY Supertrend & Short Strangle',
      category: 'Panchayagnam Pro • Trend + Theta',
      description: 'Directional + neutral hybrid for NIFTY 50: Supertrend(10,3) & VWAP with 20Δ Strangle. Auto-exits at +2.0% Target or -1.0% Stop Loss on investment capital.',
      instrument: 'NIFTY50-OPT',
      timeframe: '5m / Intraday',
      indicators: 'Supertrend(10,3) + VWAP • 2.0% Target / 1.0% SL',
      winRate: 76.4,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 58.4,
      capitalReq: '₹1,65,000',
      risk: 'LOW-MEDIUM',
      sharpeRatio: 2.82,
      calmarRatio: 4.10,
      tags: ['PANCHAYAGNAM PRO', 'NIFTY 50', '2.0% TARGET', '1.0% SL'],
      monthlyPnl: [6.4, 4.9, -0.8, 7.8, 5.2, 4.5, 8.9, -1.2, 9.4, 5.6, 6.2, 7.1],
    ),
    MarketplaceTemplate(
      id: 'PY-9339171',
      title: 'Panchayagnam Quant • BANKNIFTY Iron Fly Re-Entry Hedge',
      category: 'Panchayagnam Pro • Defined Risk',
      description: '09:20 AM ATM BANKNIFTY hedged Iron Fly. Auto-exits strictly at +2.0% Target or -1.0% Stop Loss on investment capital.',
      instrument: 'BANKNIFTY-OPT',
      timeframe: '1m / Intraday',
      indicators: '09:20 ATM Short Iron Fly • 2.0% Target / 1.0% SL',
      winRate: 80.2,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 49.8,
      capitalReq: '₹1,90,000',
      risk: 'LOW',
      sharpeRatio: 3.05,
      calmarRatio: 4.45,
      tags: ['PANCHAYAGNAM PRO', 'BANKNIFTY', 'IRON FLY', '2.0% TARGET'],
      monthlyPnl: [5.1, 4.4, 3.2, 6.5, 4.8, 3.9, 6.9, -0.5, 7.4, 4.7, 5.8, 6.1],
    ),
    MarketplaceTemplate(
      id: 'PY-9614150',
      title: 'Panchayagnam Pulse • SENSEX & NIFTY Gamma ORB Scalper',
      category: 'Panchayagnam Pro • Momentum Option Buy',
      description: 'Captures expiry breakouts via 15m ORB + RSI(14) > 62 + Volume Surge. Auto-exits at +2.0% Target or -1.0% Stop Loss on investment capital.',
      instrument: 'SENSEX-OPT',
      timeframe: '3m / Expiry Gamma',
      indicators: '15m ORB + RSI(14) + Vol Surge • 2.0% Target / 1.0% SL',
      winRate: 69.8,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 71.2,
      capitalReq: '₹65,000',
      risk: 'MEDIUM',
      sharpeRatio: 2.64,
      calmarRatio: 3.85,
      tags: ['PANCHAYAGNAM PRO', 'SENSEX', '2.0% TARGET', '1.0% SL'],
      monthlyPnl: [8.2, 6.1, -2.4, 9.5, 7.4, -1.5, 11.2, 4.8, 10.6, 5.9, 8.1, 9.2],
    ),
    MarketplaceTemplate(
      id: 'PY-9614146',
      title: 'Panchayagnam Commodity • MCX CrudeOil & Gold Algo Hedger',
      category: 'Panchayagnam Pro • MCX Commodities',
      description: 'MCX commodity trend-catcher via EMA(9/21) + Supertrend(10,3). Auto-exits at +2.0% Target or -1.0% Stop Loss on investment capital.',
      instrument: 'CRUDEOIL-FUT',
      timeframe: '15m / MCX',
      indicators: 'EMA(9/21) + Supertrend(10,3) • 2.0% Target / 1.0% SL',
      winRate: 72.5,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 61.5,
      capitalReq: '₹1,25,000',
      risk: 'MEDIUM',
      sharpeRatio: 2.74,
      calmarRatio: 3.92,
      tags: ['PANCHAYAGNAM PRO', 'MCX', 'CRUDEOIL', '2.0% TARGET'],
      monthlyPnl: [5.9, 6.8, -1.6, 7.1, 5.4, 6.2, 8.5, -0.9, 7.9, 6.4, 7.3, 6.9],
    ),
    MarketplaceTemplate(
      id: 'TMP-001',
      title: '9:20 AM Bank Nifty Short Straddle',
      category: 'Delta Neutral Options Selling',
      description: 'Flagship intraday straddle: Sells ATM CE and PE at 09:20 AM with strict +2.0% Target and -1.0% Stop Loss on investment capital.',
      instrument: 'BANKNIFTY-OPT',
      timeframe: '1m Intraday',
      indicators: '0.50 ATM Straddle • 2.0% Target / 1.0% SL',
      winRate: 74.2,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 46.5,
      capitalReq: '₹1,80,000',
      risk: 'LOW-MEDIUM',
      tags: ['OPTIONS SELLING', 'DELTA NEUTRAL', '2.0% TARGET', '1.0% SL'],
    ),
    MarketplaceTemplate(
      id: 'TMP-002',
      title: 'Nifty 15m Momentum Breakout',
      category: 'Index Trend Following',
      description: 'Combines Supertrend(10,3) flip with VWAP confirmation on 15m candles. Auto-exits at +2.0% Target or -1.0% Stop Loss on investment capital.',
      instrument: 'NIFTY50-INDEX',
      timeframe: '15m Intraday',
      indicators: 'Supertrend(10,3) + VWAP • 2.0% Target / 1.0% SL',
      winRate: 68.5,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 52.0,
      capitalReq: '₹1,20,000',
      risk: 'MEDIUM',
      tags: ['INDEX', 'TREND FOLLOWING', '2.0% TARGET', '1.0% SL'],
    ),
    MarketplaceTemplate(
      id: 'TMP-003',
      title: 'EMA 9/21 Dynamic Trend Scalper',
      category: 'Equity Momentum Scalping',
      description: 'Dual EMA crossover scalper for liquid equities (BAJFINANCE, RELIANCE, HDFCBANK) with +2.0% Target and -1.0% Stop Loss on investment capital.',
      instrument: 'BAJFINANCE-EQ',
      timeframe: '5m Scalp',
      indicators: 'EMA(9/21) + RSI(14) > 55 • 2.0% Target / 1.0% SL',
      winRate: 71.0,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 38.4,
      capitalReq: '₹50,000',
      risk: 'LOW',
      tags: ['EQUITY', 'SCALPING', '2.0% TARGET', '1.0% SL'],
    ),
    MarketplaceTemplate(
      id: 'TMP-004',
      title: 'Weekly Nifty Iron Condor',
      category: 'Positional Range Bound',
      description: 'Harvests weekly option Theta decay with defined wing hedges. Auto-exits at +2.0% Target or -1.0% Stop Loss on investment capital.',
      instrument: 'NIFTY50-OPT',
      timeframe: 'Positional',
      indicators: 'Short 20Δ Strangle + 10Δ Wings • 2.0% Target / 1.0% SL',
      winRate: 81.5,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 34.0,
      capitalReq: '₹2,20,000',
      risk: 'VERY LOW',
      tags: ['OPTIONS', 'HEDGED', '2.0% TARGET', '1.0% SL'],
    ),
    MarketplaceTemplate(
      id: 'TMP-005',
      title: 'Bank Nifty Hero-Zero Option Buyer',
      category: 'Gamma Surge Option Buying',
      description: 'Momentum option buyer on RSI > 65 + 3x volume spike. Protected by +2.0% Target and -1.0% Stop Loss on investment capital.',
      instrument: 'BANKNIFTY-OPT',
      timeframe: '3m Momentum',
      indicators: 'RSI(14) > 65 + 3x Vol + MACD • 2.0% Target / 1.0% SL',
      winRate: 58.0,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 78.5,
      capitalReq: '₹40,000',
      risk: 'HIGH',
      tags: ['OPTION BUYING', 'GAMMA SCALP', '2.0% TARGET', '1.0% SL'],
    ),
    MarketplaceTemplate(
      id: 'TMP-007',
      title: '15m Opening Range Breakout (ORB Sniper)',
      category: 'Intraday Momentum Breakout',
      description: '09:15–09:30 ORB breakout engine with Volume > 1.8x confirmation. Auto-exits at +2.0% Target or -1.0% Stop Loss on investment capital.',
      instrument: 'SBIN-EQ',
      timeframe: '15m ORB',
      indicators: '15m ORB + VWAP Filter • 2.0% Target / 1.0% SL',
      winRate: 72.4,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 48.0,
      capitalReq: '₹60,000',
      risk: 'MEDIUM',
      tags: ['ORB', 'INTRADAY', '2.0% TARGET', '1.0% SL'],
    ),
    MarketplaceTemplate(
      id: 'TMP-008',
      title: 'MCX Crude Oil & Gold Breakout',
      category: 'Commodity Trend Momentum',
      description: 'Tracks live MCX Crude Oil & Gold quotes on EMA 9/21 crossover. Auto-exits at +2.0% Target or -1.0% Stop Loss on investment capital.',
      instrument: 'CRUDEOIL-FUT',
      timeframe: '15m MCX',
      indicators: 'EMA(9/21) + ATR(14) • 2.0% Target / 1.0% SL',
      winRate: 69.2,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 54.0,
      capitalReq: '₹1,10,000',
      risk: 'MEDIUM',
      tags: ['MCX', 'CRUDEOIL', '2.0% TARGET', '1.0% SL'],
    ),
    MarketplaceTemplate(
      id: 'TMP-009',
      title: 'MACD + ADX(14) Institutional Trend',
      category: 'Multi-Timeframe Trend Catcher',
      description: 'Enters when ADX(14) > 25 aligns with MACD flip. Strictly auto-exits at +2.0% Target or -1.0% Stop Loss on investment capital.',
      instrument: 'INFY-EQ',
      timeframe: '15m Trend',
      indicators: 'ADX(14) > 25 + MACD • 2.0% Target / 1.0% SL',
      winRate: 73.5,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 44.5,
      capitalReq: '₹80,000',
      risk: 'LOW-MEDIUM',
      tags: ['ADX', 'MACD', '2.0% TARGET', '1.0% SL'],
    ),
    MarketplaceTemplate(
      id: 'AUTO-204',
      title: 'MCX Crude Oil Mini (Lot 10 · 2.0% Target · 1.0% SL)',
      category: 'MCX Energy · 1 Mini Lot (10 Qty)',
      description: '1 entry per trading day on CRUDEOILM-FUT (Lot Size 10): EMA(9/21) + VWAP + RSI. Auto-exits at +2.0% target or -1.0% stop loss on investment capital.',
      instrument: 'CRUDEOILM-FUT',
      timeframe: '5m / MCX',
      indicators: 'EMA(9/21) + VWAP + RSI(14) • Lot Size 10 • 2.0% Target / 1.0% SL',
      winRate: 68.5,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 58.4,
      capitalReq: '₹25,000–₹35,000 MIS',
      risk: 'LOW-MEDIUM',
      sharpeRatio: 2.54,
      calmarRatio: 3.35,
      tags: ['MCX ENERGY', 'CRUDEOILM LOT 10', '2.0% TARGET', '1.0% SL'],
      monthlyPnl: [5.1, 4.2, -1.0, 6.3, 4.8, 3.2, 5.9, 2.7, 6.1, 4.4, 5.2, 5.8],
    ),
    MarketplaceTemplate(
      id: 'CMD-NG01',
      title: 'MCX Natural Gas Mini ORB + Supertrend (2.0% Target · 1.0% SL)',
      category: 'MCX Energy · NatGas Mini',
      description: 'Captures evening Henry Hub + MCX NATGASMINI breakouts using 15m ORB + Supertrend(10,3). Auto-exits at +2.0% Target (+₹1,500) & -1.0% Stop Loss (-₹750) on investment capital.',
      instrument: 'NATGASMINI-FUT',
      timeframe: '5m / MCX Energy',
      indicators: '15m ORB + Supertrend(10,3) + VWAP • 2.0% Target / 1.0% SL',
      winRate: 67.2,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 62.0,
      capitalReq: '₹25,000 MIS',
      risk: 'MEDIUM',
      sharpeRatio: 2.48,
      calmarRatio: 3.40,
      tags: ['MCX ENERGY', 'NATGASMINI', '2.0% TARGET', '1.0% SL'],
      monthlyPnl: [6.2, 4.5, -1.4, 7.1, 5.3, 3.8, 6.9, 2.2, 7.4, 4.9, 6.0, 6.4],
    ),
    MarketplaceTemplate(
      id: 'CMD-AU01',
      title: 'MCX Gold Mini Trend + VWAP Rider (+₹2,400 Target · -₹1,500 SL)',
      category: 'MCX Bullion · Gold Mini',
      description: '1 entry per trading day on GOLDM-FUT tracking COMEX Gold: EMA(9/21) above VWAP + RSI 50–70. Strictly auto-exits at +₹2,400 Target (2.0%) or -₹1,500 Stop Loss (1.25%).',
      instrument: 'GOLDM-FUT',
      timeframe: '15m / MCX Bullion',
      indicators: 'EMA(9/21) + VWAP + RSI(14) • Target +₹2,400 (2.0%) / SL -₹1,500 (1.25%)',
      winRate: 74.0,
      maxDrawdown: 1.25,
      targetRoi: 2.0,
      cagr1y: 49.5,
      capitalReq: '₹1,20,000 MIS',
      risk: 'LOW',
      sharpeRatio: 2.86,
      calmarRatio: 3.90,
      tags: ['MCX BULLION', 'GOLDM', '₹2,400 TARGET', '₹1,500 SL'],
      monthlyPnl: [4.1, 3.6, 1.8, 4.9, 4.3, 2.5, 5.2, 3.0, 5.6, 4.0, 4.7, 5.1],
    ),
    MarketplaceTemplate(
      id: 'CMD-AG01',
      title: 'MCX Silver Mini Momentum Squeeze (+₹2,400 Target · -₹1,500 SL)',
      category: 'MCX Bullion · Silver Mini',
      description: 'Tracks SILVERM-FUT volatility expansion with Bollinger Squeeze + MACD histogram flip. Strictly auto-exits at +₹2,400 Target (2.0%) or -₹1,500 Stop Loss (1.25%).',
      instrument: 'SILVERM-FUT',
      timeframe: '15m / MCX Bullion',
      indicators: 'Bollinger Squeeze + MACD(12,26,9) • Target +₹2,400 (2.0%) / SL -₹1,500 (1.25%)',
      winRate: 69.5,
      maxDrawdown: 1.25,
      targetRoi: 2.0,
      cagr1y: 55.2,
      capitalReq: '₹1,20,000 MIS',
      risk: 'LOW-MEDIUM',
      sharpeRatio: 2.61,
      calmarRatio: 3.45,
      tags: ['MCX BULLION', 'SILVERM', '₹2,400 TARGET', '₹1,500 SL'],
      monthlyPnl: [5.4, 3.9, -0.7, 6.1, 4.6, 3.4, 6.5, 2.3, 5.9, 4.2, 5.1, 5.7],
    ),
    MarketplaceTemplate(
      id: 'CMD-CU01',
      title: 'MCX Copper ADX + Supertrend Sniper (2.0% Target · 1.0% SL)',
      category: 'MCX Base Metals · Copper',
      description: 'Follows LME & MCX COPPER demand breakouts when ADX(14) > 22 aligns with Supertrend(10,2.5). Auto-exits at +2.0% Target or -1.0% Stop Loss on investment capital.',
      instrument: 'COPPER-FUT',
      timeframe: '15m / MCX Base Metals',
      indicators: 'Supertrend(10,2.5) + ADX(14) > 22 • 2.0% Target / 1.0% SL',
      winRate: 71.2,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 52.8,
      capitalReq: '₹45,000 MIS',
      risk: 'LOW-MEDIUM',
      sharpeRatio: 2.58,
      calmarRatio: 3.55,
      tags: ['MCX BASE METALS', 'COPPER', '2.0% TARGET', '1.0% SL'],
      monthlyPnl: [4.6, 4.1, 1.2, 5.5, 4.2, -0.5, 5.8, 2.9, 5.4, 3.9, 4.8, 5.2],
    ),
    MarketplaceTemplate(
      id: 'CMD-ZN01',
      title: 'MCX Zinc Mini Mean-Reversion + VWAP (2.0% Target · 1.0% SL)',
      category: 'MCX Base Metals · Zinc Mini',
      description: 'Captures MCX ZINCMINI intraday base-metal reversals at VWAP ± 2σ with RSI confirmation. Auto-exits at +2.0% Target or -1.0% Stop Loss on investment capital.',
      instrument: 'ZINCMINI-FUT',
      timeframe: '5m / MCX Base Metals',
      indicators: 'VWAP Bands + RSI(14) • 2.0% Target / 1.0% SL',
      winRate: 70.4,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 47.4,
      capitalReq: '₹25,000 MIS',
      risk: 'LOW',
      sharpeRatio: 2.45,
      calmarRatio: 3.30,
      tags: ['MCX BASE METALS', 'ZINCMINI', '2.0% TARGET', '1.0% SL'],
      monthlyPnl: [3.9, 3.4, 0.8, 4.8, 3.9, 2.1, 5.1, 1.9, 4.7, 3.5, 4.3, 4.6],
    ),
    MarketplaceTemplate(
      id: 'PY-N50-FUT-ST',
      title: 'NIFTY Futures • Supertrend(10,3) & VWAP Pro',
      category: 'NIFTY 50 Futures · Trend + VWAP',
      description: 'Based on Panchayagnam Alpha (#7): NIFTY Futures directional strategy combining Supertrend(10,3) & VWAP alignment. Strictly auto-exits at +2.0% Target or -1.0% Stop Loss on investment capital.',
      instrument: 'NIFTY-FUT',
      timeframe: '5m / Futures',
      indicators: 'Supertrend(10,3) + VWAP • 2.0% Target / 1.0% SL',
      winRate: 75.2,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 59.6,
      capitalReq: '₹1,45,000',
      risk: 'LOW-MEDIUM',
      sharpeRatio: 2.84,
      calmarRatio: 4.05,
      tags: ['NIFTY FUTURES', 'SUPERTREND + VWAP', '2.0% TARGET', '1.0% SL'],
      monthlyPnl: [6.1, 4.8, 1.9, 7.2, 5.4, 4.1, 8.2, 2.4, 7.9, 5.3, 6.0, 6.8],
    ),
    MarketplaceTemplate(
      id: 'PY-N50-OPT-ST',
      title: 'NIFTY Options • Supertrend(10,3) & VWAP Directional',
      category: 'NIFTY 50 Options · Trend + VWAP',
      description: 'Based on Panchayagnam Alpha (#7): NIFTY Options directional buyer on Supertrend(10,3) & VWAP breakout. Strictly auto-exits at +2.0% Target or -1.0% Stop Loss on investment capital.',
      instrument: 'NIFTY50-OPT',
      timeframe: '5m / Options',
      indicators: 'Supertrend(10,3) + VWAP • 2.0% Target / 1.0% SL',
      winRate: 74.8,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 63.4,
      capitalReq: '₹45,000',
      risk: 'MEDIUM',
      sharpeRatio: 2.79,
      calmarRatio: 3.95,
      tags: ['NIFTY OPTIONS', 'SUPERTREND + VWAP', '2.0% TARGET', '1.0% SL'],
      monthlyPnl: [6.5, 5.0, 1.6, 7.7, 5.6, 3.8, 8.6, 2.1, 8.3, 5.7, 6.4, 7.1],
    ),
    MarketplaceTemplate(
      id: 'PY-ORB-FUT',
      title: 'NIFTY Futures • 15m ORB + RSI(14) + Vol Surge',
      category: 'Futures Breakout · Momentum ORB',
      description: 'Based on Panchayagnam Pulse (#9): captures intraday Futures breakouts using 15m Opening Range + RSI(14) + Volume Surge. Auto-exits at +2.0% Target or -1.0% Stop Loss on investment capital.',
      instrument: 'NIFTY-FUT',
      timeframe: '3m / Futures',
      indicators: '15m ORB + RSI(14) + Vol Surge • 2.0% Target / 1.0% SL',
      winRate: 70.6,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 64.2,
      capitalReq: '₹1,35,000',
      risk: 'MEDIUM',
      sharpeRatio: 2.68,
      calmarRatio: 3.80,
      tags: ['FUTURES ORB', '15M ORB + RSI', '2.0% TARGET', '1.0% SL'],
      monthlyPnl: [7.4, 5.3, -0.9, 8.1, 6.4, 3.2, 9.4, 3.8, 8.7, 5.1, 7.2, 8.0],
    ),
    MarketplaceTemplate(
      id: 'PY-ORB-OPT',
      title: 'NIFTY Options • 15m ORB + RSI(14) Gamma Buyer',
      category: 'Options Breakout · Momentum ORB',
      description: 'Based on Panchayagnam Pulse (#9): captures explosive index Option moves via 15m Opening Range + RSI(14) + Volume Surge. Auto-exits at +2.0% Target or -1.0% Stop Loss on investment capital.',
      instrument: 'NIFTY50-OPT',
      timeframe: '3m / Options',
      indicators: '15m ORB + RSI(14) + Vol Surge • 2.0% Target / 1.0% SL',
      winRate: 69.5,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 70.4,
      capitalReq: '₹55,000',
      risk: 'MEDIUM',
      sharpeRatio: 2.65,
      calmarRatio: 3.88,
      tags: ['OPTIONS ORB', 'GAMMA SCALP', '2.0% TARGET', '1.0% SL'],
      monthlyPnl: [7.9, 5.8, -1.2, 8.9, 6.9, 3.5, 10.1, 4.1, 9.5, 5.6, 7.7, 8.6],
    ),
    MarketplaceTemplate(
      id: 'TMP-BNF-OPT',
      title: 'BANK NIFTY Options • 9:20 AM ATM Straddle & Breakout',
      category: 'BANK NIFTY Options · 9:20 AM Session',
      description: 'Based on 9:20 AM Bank Nifty Short Straddle (#11): trades ATM Bank Nifty Options at 09:20 AM open with strict +2.0% Target and -1.0% Stop Loss on investment capital.',
      instrument: 'BANKNIFTY-OPT',
      timeframe: '1m / Options',
      indicators: '09:20 ATM Straddle + EMA(9/21) • 2.0% Target / 1.0% SL',
      winRate: 74.6,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 48.2,
      capitalReq: '₹1,65,000',
      risk: 'LOW-MEDIUM',
      sharpeRatio: 2.88,
      calmarRatio: 4.02,
      tags: ['BANKNIFTY OPTIONS', '9:20 STRADDLE', '2.0% TARGET', '1.0% SL'],
      monthlyPnl: [4.9, 4.3, 2.7, 6.1, 4.6, 3.4, 6.6, 1.8, 7.0, 4.5, 5.4, 5.9],
    ),
    MarketplaceTemplate(
      id: 'TMP-BNF-FUT',
      title: 'BANK NIFTY Futures • 9:20 AM Momentum Breakout',
      category: 'BANK NIFTY Futures · 9:20 AM Session',
      description: 'Based on 9:20 AM Bank Nifty Strategy (#11): captures opening BANK NIFTY Futures momentum using 09:20 breakout + VWAP + EMA(9/21) with +2.0% Target and -1.0% Stop Loss.',
      instrument: 'BANKNIFTY-FUT',
      timeframe: '1m / Futures',
      indicators: '09:20 Breakout + VWAP + EMA(9/21) • 2.0% Target / 1.0% SL',
      winRate: 72.1,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 54.0,
      capitalReq: '₹1,75,000',
      risk: 'MEDIUM',
      sharpeRatio: 2.72,
      calmarRatio: 3.75,
      tags: ['BANKNIFTY FUTURES', '9:20 BREAKOUT', '2.0% TARGET', '1.0% SL'],
      monthlyPnl: [5.4, 4.6, 1.9, 6.8, 5.1, 3.0, 7.3, 2.2, 7.5, 4.9, 5.8, 6.3],
    ),
    MarketplaceTemplate(
      id: 'TMP-HZ-NIFTY',
      title: 'NIFTY Hero-Zero Option Buyer',
      category: 'Gamma Surge Option Buying · NIFTY',
      description: 'Based on Hero-Zero Strategy (#15): NIFTY 50 Option buyer triggered on RSI(14) > 65 + 3x volume spike + MACD momentum. Auto-exits at +2.0% Target or -1.0% Stop Loss on investment capital.',
      instrument: 'NIFTY50-OPT',
      timeframe: '3m Momentum',
      indicators: 'RSI(14) > 65 + 3x Vol + MACD • 2.0% Target / 1.0% SL',
      winRate: 60.5,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 74.8,
      capitalReq: '₹35,000',
      risk: 'HIGH',
      sharpeRatio: 2.52,
      calmarRatio: 3.65,
      tags: ['NIFTY HERO-ZERO', 'OPTION BUYING', '2.0% TARGET', '1.0% SL'],
      monthlyPnl: [8.5, 6.2, -1.8, 9.8, 7.1, 2.4, 11.4, -0.9, 10.2, 6.4, 8.3, 9.1],
    ),
    MarketplaceTemplate(
      id: 'TMP-HZ-SENSEX',
      title: 'SENSEX Hero-Zero Option Buyer',
      category: 'Gamma Surge Option Buying · SENSEX',
      description: 'Based on Hero-Zero Strategy (#15): BSE SENSEX Option buyer triggered on RSI(14) > 65 + 3x volume spike + MACD momentum. Auto-exits at +2.0% Target or -1.0% Stop Loss on investment capital.',
      instrument: 'SENSEX-OPT',
      timeframe: '3m Momentum',
      indicators: 'RSI(14) > 65 + 3x Vol + MACD • 2.0% Target / 1.0% SL',
      winRate: 59.4,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 79.2,
      capitalReq: '₹35,000',
      risk: 'HIGH',
      sharpeRatio: 2.58,
      calmarRatio: 3.72,
      tags: ['SENSEX HERO-ZERO', 'OPTION BUYING', '2.0% TARGET', '1.0% SL'],
      monthlyPnl: [9.1, 6.7, -2.1, 10.4, 7.6, 2.8, 12.0, -1.1, 10.9, 6.9, 8.8, 9.6],
    ),
    MarketplaceTemplate(
      id: 'PRO-HP-N50',
      title: 'NIFTY 50 Super-Momentum High Profit Engine',
      category: 'High-Profit Institutional · NIFTY Options',
      description: 'Combines Supertrend(10,3) + VWAP + QuantAlgo trend confirmation to capture high-probability NIFTY 50 directional moves while avoiding sideways chop. +2.0% Target / -1.0% SL.',
      instrument: 'NIFTY50-OPT',
      timeframe: '5m High-Profit',
      indicators: 'Supertrend(10,3) + VWAP + QuantAlgo • 2.0% Target / 1.0% SL',
      winRate: 82.4,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 86.5,
      capitalReq: '₹45,000',
      risk: 'LOW-MEDIUM',
      sharpeRatio: 3.35,
      calmarRatio: 4.85,
      tags: ['HIGH PROFIT', 'NIFTY OPTIONS', '2.0% TARGET', '1.0% SL'],
      monthlyPnl: [8.4, 7.1, 4.2, 9.5, 7.8, 6.1, 10.4, 4.9, 9.2, 7.3, 8.6, 9.4],
    ),
    MarketplaceTemplate(
      id: 'PRO-HP-BNF',
      title: 'BANK NIFTY Trend Accelerator High Profit Bot',
      category: 'High-Profit Institutional · BANKNIFTY Options',
      description: 'Captures sharp BANK NIFTY institutional trends using EMA(9/21) + VWAP + ADX(14) momentum filter. Auto-exits strictly at +2.0% Target / -1.0% SL.',
      instrument: 'BANKNIFTY-OPT',
      timeframe: '5m High-Profit',
      indicators: 'EMA(9/21) + VWAP + ADX(14) • 2.0% Target / 1.0% SL',
      winRate: 80.8,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 89.2,
      capitalReq: '₹50,000',
      risk: 'MEDIUM',
      sharpeRatio: 3.28,
      calmarRatio: 4.72,
      tags: ['HIGH PROFIT', 'BANKNIFTY OPTIONS', '2.0% TARGET', '1.0% SL'],
      monthlyPnl: [8.9, 7.4, 3.8, 10.1, 8.2, 5.5, 11.0, 4.6, 9.7, 7.8, 8.9, 9.8],
    ),
    MarketplaceTemplate(
      id: 'PRO-HP-CRUDE',
      title: 'MCX Crude Oil Institutional Trend Profit Rider',
      category: 'High-Profit MCX · CrudeOil Futures',
      description: 'Tracks high-conviction MCX US/London overlap momentum in CRUDEOILM-FUT (Lot 10) with Double-Candle + Supertrend(10,3) + VWAP. +2.0% Target / -1.0% SL.',
      instrument: 'CRUDEOILM-FUT',
      timeframe: '5m MCX Pro',
      indicators: 'Double-Candle + Supertrend(10,3) + VWAP • Lot 10 • 2.0% Target / 1.0% SL',
      winRate: 81.2,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 84.0,
      capitalReq: '₹28,000 MIS',
      risk: 'LOW-MEDIUM',
      sharpeRatio: 3.18,
      calmarRatio: 4.55,
      tags: ['HIGH PROFIT', 'MCX CRUDEOILM', '2.0% TARGET', '1.0% SL'],
      monthlyPnl: [7.9, 6.8, 4.5, 8.9, 7.4, 5.8, 9.6, 4.2, 8.7, 6.9, 8.1, 8.8],
    ),
    MarketplaceTemplate(
      id: 'PRO-HP-SENSEX',
      title: 'SENSEX Expiry Gamma High Profit Multiplier',
      category: 'High-Profit Expiry · SENSEX Options',
      description: '15m ORB + MACD + RSI(14) > 62 expiry gamma engine built for explosive SENSEX intraday trend legs. Capital protected +2.0% Target / -1.0% SL.',
      instrument: 'SENSEX-OPT',
      timeframe: '3m High-Profit',
      indicators: '15m ORB + MACD + RSI(14) • 2.0% Target / 1.0% SL',
      winRate: 77.6,
      maxDrawdown: 1.0,
      targetRoi: 2.0,
      cagr1y: 92.4,
      capitalReq: '₹40,000',
      risk: 'MEDIUM',
      sharpeRatio: 3.12,
      calmarRatio: 4.48,
      tags: ['HIGH PROFIT', 'SENSEX', '2.0% TARGET', '1.0% SL'],
      monthlyPnl: [9.4, 7.6, 3.2, 10.6, 8.5, 5.1, 11.5, 4.4, 10.1, 7.9, 9.2, 10.3],
    ),
    MarketplaceTemplate(
      id: 'PRO-HP-GOLD',
      title: 'MCX Gold Mini Institutional Breakout Pro',
      category: 'High-Profit Bullion · Gold Mini Futures',
      description: 'Captures evening COMEX & MCX Gold Mini breakouts via Bollinger Squeeze + EMA(9/21) + VWAP trend confirmation. +₹2,400 Target (2.0%) / -₹1,500 SL (1.25%).',
      instrument: 'GOLDM-FUT',
      timeframe: '15m Bullion Pro',
      indicators: 'BB Squeeze + EMA(9/21) + VWAP • Target +₹2,400 (2.0%) / SL -₹1,500 (1.25%)',
      winRate: 83.0,
      maxDrawdown: 1.25,
      targetRoi: 2.0,
      cagr1y: 78.6,
      capitalReq: '₹1,20,000 MIS',
      risk: 'LOW',
      sharpeRatio: 3.42,
      calmarRatio: 4.90,
      tags: ['HIGH PROFIT', 'GOLDM', '₹2,400 TARGET', '₹1,500 SL'],
      monthlyPnl: [6.9, 6.1, 4.8, 7.8, 6.7, 5.4, 8.5, 4.6, 7.9, 6.4, 7.3, 8.1],
    ),
  ];

  final TextEditingController _marketplaceSearchCtrl = TextEditingController();
  String _marketplaceSearchQuery = '';

  final List<ExecutionLog> _executionLogs = [];

  Timer? _livePnlTimer;
  Timer? _crossDeviceSyncTimer;
  List<Map<String, dynamic>> _liveBrokerPositions = [];
  DateTime? _lastBrokerPosSyncAt;
  bool _exitingWatchTrade = false;
  String? _lastDeployTemplateId;
  DateTime? _lastDeployAt;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });

    // Wire real connected client brokers dynamically from CopyTradingEngine
    final engine = CopyTradingEngine()..syncWithStorage();
    engine.addListener(_onCopyEngineChanged);
    if (!_isPaperView) {
      engine.fetchServerChildAccountsAndBalances();
    }
    StrategyEngineService.revision.addListener(_onStrategiesRevisionChanged);
    StrategyEngineService.ensurePnlMonitorRunning();
    StrategyEngineService.syncFromServer(force: true);
    _reloadStrategiesFromStorage();
    _autoExecuteArmed = StrategyEngineService.isAutoExecuteArmed(isPaper: _isPaperView);

    LiveMarketDataService().addListener(_onLiveMarketQuotesUpdated);
    LiveMarketDataService().start();
    LiveMarketDataService().fetchNow(force: true);
    if (!_isPaperView) {
      _fetchTradingMode();
      _refreshLiveBrokerPositions();
    }
    _refreshLiveSignals();
    _startLivePnlStream();
    _crossDeviceSyncTimer?.cancel();
    _crossDeviceSyncTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      StrategyEngineService.syncFromServer();
    });
  }

  bool _isReloadingStrategies = false;

  void _onStrategiesRevisionChanged() {
    if (!mounted || _isReloadingStrategies) return;
    setState(() {
      _autoExecuteArmed = StrategyEngineService.isAutoExecuteArmed(isPaper: _isPaperView);
      _reloadStrategiesFromStorage();
    });
  }

  void _reloadStrategiesFromStorage() {
    if (_isReloadingStrategies) return;
    _isReloadingStrategies = true;
    try {
      final savedCustom = StrategyEngineService.loadSavedStrategies(isPaper: _isPaperView);
      final tplByTitle = {
        for (final t in _marketplaceTemplates) t.title.trim().toLowerCase(): t,
      };
      final List<String> unwantedDoubleCandleIds = [];
      final filteredSaved = <SavedAlgoStrategyRecord>[];
      for (final s in savedCustom) {
        final isUnrequestedDc = s.id == 'PRO-DC-IDX' ||
            s.id == 'PPR-PRO-DC-IDX' ||
            s.id == 'PRO-DC-EQ' ||
            s.id == 'PPR-PRO-DC-EQ';
        if (isUnrequestedDc && s.dailyCycleState != 'IN_TRADE' && s.realizedTodayPnl == 0.0) {
          unwantedDoubleCandleIds.add(s.id);
          continue;
        }
        filteredSaved.add(s);
      }
      if (unwantedDoubleCandleIds.isNotEmpty) {
        final paperFlag = _isPaperView;
        Future.microtask(() {
          for (final id in unwantedDoubleCandleIds) {
            StrategyEngineService.removeStrategy(id, isPaper: paperFlag);
          }
        });
      }
      final List<AlgoStrategyModel> nextStrategies = [];
      final List<SavedAlgoStrategyRecord> migratedRecords = [];
      for (final s in filteredSaved) {
        String resolvedName = s.name
            .replaceAll(RegExp(r'\(\s*₹\s*1,?500\s*Target[^)]*\)', caseSensitive: false), '(2.0% Target · 1.0% SL)')
            .replaceAll(RegExp(r'₹\s*1,?500\s*Target\s*[·/•|,-]*\s*₹?\s*700\s*(?:Max\s*)?SL', caseSensitive: false), '2.0% Target · 1.0% SL')
            .replaceAll('OptiMatrix + QuantAlgo', 'QuantAlgo')
            .replaceAll('NIFTYBEES 15m Pullback', 'NIFTY 50 15m Pullback')
            .trim();
        if (resolvedName == 'Double-Candle Trend Pro • MCX Crude Oil Mini (2nd Green BUY / 2nd Red SELL)') {
          resolvedName = 'MCX Crude Oil Mini • Double-Candle + Trend Suite Pro (2nd Green BUY / 2nd Red SELL)';
        }
        final matchedTpl = tplByTitle[resolvedName.toLowerCase()] ?? tplByTitle[s.name.trim().toLowerCase()];
        int resolvedQty = s.qty;
        final bool isBullionMini = StrategyEngineService.isGoldOrSilverMini('${s.instrument} ${s.id} $resolvedName');
        final double effTgtPct = (s.targetPct > 0 && s.targetPct <= 25.0) ? s.targetPct : 2.0;
        final double effSlPct = (isBullionMini && (s.stopLossPct <= 0 || s.stopLossPct == 1.0))
            ? 1.25
            : ((s.stopLossPct > 0 && s.stopLossPct <= 25.0) ? s.stopLossPct : 1.0);
        final String effCapital = (isBullionMini && StrategyEngineService.parseInvestmentCapital(s.capitalRequired) < 100000.0)
            ? '₹1,20,000 MIS'
            : s.capitalRequired;
        final caps = StrategyEngineService.capitalTargets(
          effCapital,
          multiplier: s.lotMultiplier.clamp(1, 25),
          targetPct: effTgtPct,
          stopLossPct: effSlPct,
          instrument: s.instrument,
          strategyId: s.id,
          strategyName: resolvedName,
        );
        String resolvedRule = StrategyEngineService.sanitizeIndicatorRuleText(
          s.indicatorRule
              .replaceAll('EMA(9/20) + OptiMatrix(65) + QuantAlgo(20)', 'QuantAlgo(20) + EMA(9/20)')
              .replaceAll('OptiMatrix(65) + QuantAlgo(20)', 'QuantAlgo(20)'),
        );
        final bool hasLegacyRuleText = RegExp(r'₹\s*1,?500\s*Target', caseSensitive: false).hasMatch(resolvedRule) ||
            RegExp(r'Max\s*SL\s*₹?\s*700', caseSensitive: false).hasMatch(resolvedRule) ||
            RegExp(r'Target\s*\+[\d.]+%\s*\(\+₹\s*\d+\)\s*/\s*SL', caseSensitive: false).hasMatch(resolvedRule);
        double resolvedTgtInr = (isBullionMini ||
                hasLegacyRuleText ||
                s.dailyTargetInr < caps.targetInr ||
                s.dailyTargetInr > caps.targetInr * 1.5 + 1.0)
            ? caps.targetInr
            : (s.dailyTargetInr > 0 ? s.dailyTargetInr : caps.targetInr);
        double resolvedSlInr = (isBullionMini ||
                hasLegacyRuleText ||
                s.dailyMaxLossInr < caps.slInr ||
                s.dailyMaxLossInr > caps.slInr * 1.5 + 1.0)
            ? caps.slInr
            : (s.dailyMaxLossInr > 0 ? s.dailyMaxLossInr : caps.slInr);
        if (hasLegacyRuleText) {
          final cleanBaseRule = resolvedRule
              .replaceAll(RegExp(r'[•·|,-]*\s*Strictly exits on Target[^•\n]*', caseSensitive: false), '')
              .replaceAll(RegExp(r'[•·|,-]*\s*₹\s*1,?500\s*Target[^•\n]*', caseSensitive: false), '')
              .replaceAll(RegExp(r'[•·|,-]*\s*Target\s*\+[\d.]+%\s*\(\+₹[^)]+\)\s*/\s*SL\s*-[\d.]+%\s*\(-₹[^)]+\)', caseSensitive: false), '')
              .trim();
          final tgtLabel = '${effTgtPct.toStringAsFixed(1)}% Target (+₹${resolvedTgtInr.round()}) · ${effSlPct.toStringAsFixed(1)}% SL (-₹${resolvedSlInr.round()})';
          resolvedRule = cleanBaseRule.isNotEmpty ? '$cleanBaseRule • $tgtLabel' : tgtLabel;
        }
        bool needsPersist = resolvedName != s.name ||
            resolvedRule != s.indicatorRule ||
            effCapital != s.capitalRequired ||
            (s.stopLossPct - effSlPct).abs() >= 0.01 ||
            (s.dailyTargetInr - resolvedTgtInr).abs() >= 1.0 ||
            (s.dailyMaxLossInr - resolvedSlInr).abs() >= 1.0;
        final upInst = s.instrument.toUpperCase();
        if (!_isPaperView && (upInst.contains('NIFTY') && !upInst.contains('BANKNIFTY') && !upInst.contains('FINNIFTY') && !upInst.contains('NIFTYBEES')) && resolvedQty == 75 * s.lotMultiplier.clamp(1, 25)) {
          resolvedQty = 65 * s.lotMultiplier.clamp(1, 25);
          needsPersist = true;
        } else if (_isPaperView && s.qty <= 1) {
          final scaledBase = _defaultQtyForInstrument(
            s.instrument,
            effCapital,
            templateId: matchedTpl?.id ?? s.id,
          );
          if (scaledBase > 1) {
            resolvedQty = scaledBase * s.lotMultiplier.clamp(1, 25);
            needsPersist = true;
          }
        }
        if (needsPersist) {
          migratedRecords.add(SavedAlgoStrategyRecord(
            id: s.id,
            name: resolvedName,
            instrument: s.instrument,
            timeframe: s.timeframe,
            strategyType: s.strategyType,
            indicatorRule: resolvedRule,
            programCode: s.programCode,
            qty: resolvedQty,
            lotMultiplier: s.lotMultiplier,
            exchange: s.exchange,
            stopLossPct: effSlPct,
            targetPct: effTgtPct,
            dailyTargetInr: resolvedTgtInr,
            dailyMaxLossInr: resolvedSlInr,
            status: s.status,
            lastTradeDate: s.lastTradeDate,
            dailyCycleState: s.dailyCycleState,
            dailyExitReason: s.dailyExitReason,
            activeSymbol: s.activeSymbol,
            entrySide: s.entrySide,
            entryAtIso: s.entryAtIso,
            realizedTodayPnl: s.realizedTodayPnl,
            winRate: s.winRate,
            capitalRequired: effCapital,
            createdAt: s.createdAt,
          ));
        }
        if (_isPaperView && resolvedQty > 1) {
          StrategyEngineService.upgradeUndersizedPaperPosition(s.id, resolvedQty);
        }
        nextStrategies.add(AlgoStrategyModel(
          id: s.id,
          name: resolvedName,
          instrument: s.instrument,
          timeframe: s.timeframe,
          strategyType: s.strategyType,
          indicatorRule: resolvedRule,
          programCode: s.programCode,
          qty: resolvedQty,
          lotMultiplier: s.lotMultiplier,
          exchange: s.exchange,
          stopLossPct: effSlPct,
          targetPct: effTgtPct,
          dailyTargetInr: resolvedTgtInr,
          dailyMaxLossInr: resolvedSlInr,
          status: s.status,
          lastTradeDate: s.lastTradeDate,
          dailyCycleState: s.dailyCycleState,
          dailyExitReason: s.dailyExitReason,
          activeSymbol: s.activeSymbol,
          entrySide: s.entrySide,
          deployedBrokers: _isPaperView ? const ['PAPER SANDBOX'] : const ['Synced'],
          todayPnl: s.realizedTodayPnl,
          signalsTriggered: s.dailyCycleState == 'IDLE' ? 0 : 1,
          winRate: s.winRate,
          capitalRequired: effCapital,
          createdAt: s.createdAt,
        ));
      }
      _strategies
        ..clear()
        ..addAll(nextStrategies);
      if (migratedRecords.isNotEmpty) {
        StrategyEngineService.persistMigratedStrategies(migratedRecords, isPaper: _isPaperView);
      }
    } finally {
      _isReloadingStrategies = false;
    }
    if (!_isPaperView) {
      _syncDeployedBrokersFromEngine();
      final persistedLive = StrategyEngineService.loadLiveOrders();
      _executionLogs.clear();
      final seenKeys = <String>{};
      for (final lo in persistedLive) {
        final oid = (lo['orderId'] ?? '').toString();
        final sym = (lo['symbol'] ?? '').toString();
        final st = (lo['status'] ?? 'FILLED').toString();
        final ts = (lo['displayTime'] ?? lo['time'] ?? '').toString();
        final k = '$oid|$sym|$st|$ts';
        if (seenKeys.add(k)) {
          _executionLogs.add(
            ExecutionLog(
              id: oid.isNotEmpty ? oid : k,
              timestamp: ts,
              strategyName: (lo['strategyName'] ?? '').toString(),
              instrument: sym,
              action: (lo['side'] ?? 'BUY').toString(),
              quantity: (lo['qtyNum'] as num?)?.toInt() ?? 1,
              price: (lo['price'] as num?)?.toDouble() ?? 0.0,
              broker: (lo['broker'] ?? 'BROKER').toString(),
              latencyMs: 12,
              orderId: oid,
              status: st,
            ),
          );
        }
      }
    } else {
      // In Paper Trading view ONLY: sync persisted Paper Sandbox Orders into Paper Execution Feed
      final persistedPaper = StrategyEngineService.loadPaperOrders();
      final existingIds = _executionLogs.map((e) => e.orderId).toSet();
      for (final po in persistedPaper.reversed) {
        final oid = (po['orderId'] ?? '').toString();
        if (oid.isNotEmpty && !existingIds.contains(oid)) {
          _executionLogs.insert(
            0,
            ExecutionLog(
              id: oid,
              timestamp: (po['displayTime'] ?? po['time'] ?? '').toString(),
              strategyName: (po['strategyName'] ?? '').toString(),
              instrument: (po['symbol'] ?? '').toString(),
              action: (po['side'] ?? 'BUY').toString(),
              quantity: (po['qtyNum'] as num?)?.toInt() ?? 1,
              price: (po['price'] as num?)?.toDouble() ?? 0.0,
              broker: 'PAPER SANDBOX',
              latencyMs: 4,
              orderId: oid,
              status: (po['status'] ?? 'PAPER FILLED').toString(),
            ),
          );
        }
      }
    }
  }

  void _onCopyEngineChanged() {
    if (!mounted) return;
    setState(() {
      _syncDeployedBrokersFromEngine();
    });
  }

  void _syncDeployedBrokersFromEngine() {
    final engine = CopyTradingEngine();
    final realBrokers = engine.accounts
        .where((a) => a.isActive)
        .map((a) => '${a.broker} (${a.clientId} · ${a.multiplier}x)')
        .toList();
    final brokersToUse = realBrokers.isNotEmpty ? realBrokers : ['Connect Demat'];
    for (final s in _strategies) {
      s.deployedBrokers = List<String>.from(brokersToUse);
    }
  }

  Future<void> _fetchTradingMode() async {
    try {
      final res = await http
          .get(Uri.parse('${ApiUrls.baseUrl}/api/v1/market/mode'))
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final dec = jsonDecode(res.body);
        if (dec is Map && mounted) {
          setState(() {
            _isPaperMode = dec['paperTradingEnabled'] == true;
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _refreshLiveSignals() async {
    if (_isScanningSignals) return;
    _isScanningSignals = true;
    if (mounted) setState(() {});
    try {
      final scanSet = <String>{'NIFTY', 'BANKNIFTY', 'RELIANCE', 'HDFCBANK', 'SBIN', 'INFY', 'TCS'};
      for (final s in _strategies) {
        scanSet.add(_strategyUnderlying(s));
      }
      final syms = scanSet.toList();
      final svc = LiveMarketDataService();
      if (LiveMarketDataService.isAnyIndianMarketOpenNow() || svc.allQuotes.isEmpty) {
        await svc.fetchNow(force: true);
      }
      final Map<String, List<Map<String, dynamic>>> candleCache = {};
      Future<List<Map<String, dynamic>>> getCandlesCached(String sym, String ex, String tf) async {
        final key = '$ex:$sym:$tf';
        if (candleCache.containsKey(key)) return candleCache[key]!;
        final rows = await svc.fetchCandles(symbol: sym, exchange: ex, timeframe: tf);
        candleCache[key] = rows;
        return rows;
      }

      final next = <String, _LiveSignalSnapshot>{};
      await Future.wait(syms.map((sym) async {
        try {
          final ex = _exchangeForSymbol(sym);
          final candles = await getCandlesCached(sym, ex, '5m');
          if (candles.length >= 15) {
            int endLen = candles.length;
            while (endLen > 15) {
              final c = candles[endLen - 1];
              final o = (c['open'] as num?)?.toDouble() ?? 0.0;
              final h = (c['high'] as num?)?.toDouble() ?? 0.0;
              final l = (c['low'] as num?)?.toDouble() ?? 0.0;
              final cl = (c['close'] as num?)?.toDouble() ?? 0.0;
              if ((h - l).abs() < 1e-6 && (cl - o).abs() < 1e-6) {
                endLen--;
              } else {
                break;
              }
            }
            final completed = endLen < candles.length ? candles.sublist(0, endLen) : candles;
            final closes = completed.map((c) => (c['close'] as num).toDouble()).toList();
            final highs = completed.map((c) => (c['high'] as num).toDouble()).toList();
            final lows = completed.map((c) => (c['low'] as num).toDouble()).toList();
            final vols = completed.map((c) => (c['volume'] as num).toDouble()).toList();

            final ema9 = _calcEma(closes, 9);
            final ema21 = _calcEma(closes, 21);
            final rsi14 = _calcRsi(closes, 14);
            final vwap = _calcVwap(closes, highs, lows, vols);
            final q = svc.getQuote(sym);
            final ltp = (q != null && q.ltp > 0) ? q.ltp : closes.last;

            String dir = 'NEUTRAL';
            if (ema9 > ema21 && closes.last >= vwap && rsi14 >= 51 && rsi14 <= 78) {
              dir = 'BUY';
            } else if (ema9 < ema21 && closes.last <= vwap && rsi14 <= 49 && rsi14 >= 22) {
              dir = 'SELL';
            }

            next[sym] = _LiveSignalSnapshot(
              symbol: sym,
              direction: dir,
              ltp: ltp,
              ema9: ema9,
              ema21: ema21,
              rsi14: rsi14,
              vwap: vwap,
              summary: 'EMA9 ${ema9.toStringAsFixed(1)} ${ema9 >= ema21 ? ">" : "<"} EMA21 ${ema21.toStringAsFixed(1)} • RSI ${rsi14.toStringAsFixed(1)} • VWAP ${vwap.toStringAsFixed(1)}',
            );
            return;
          }
          // When closed or candles unavailable, stay NEUTRAL unless exchange is actively trading with strong momentum
          final q = svc.getQuote(sym);
          if (q != null && q.ltp > 0) {
            final pct = q.changePct;
            final bool openNow = LiveMarketDataService.isExchangeOpenForSymbol(sym, exchange: ex);
            final dir = openNow
                ? (pct >= 0.65 ? 'BUY' : (pct <= -0.65 ? 'SELL' : 'NEUTRAL'))
                : 'NEUTRAL';
            final pseudoRsi = (50.0 + (pct * 12.0)).clamp(15.0, 85.0);
            next[sym] = _LiveSignalSnapshot(
              symbol: sym,
              direction: dir,
              ltp: q.ltp,
              ema9: q.ltp,
              ema21: q.prevClose > 0 ? q.prevClose : q.ltp,
              rsi14: pseudoRsi,
              vwap: (q.high > 0 && q.low > 0) ? ((q.high + q.low + q.ltp) / 3.0) : q.ltp,
              summary: 'Close ₹${q.ltp.toStringAsFixed(1)} (${pct >= 0 ? '+' : ''}${pct.toStringAsFixed(2)}%)',
            );
          }
        } catch (_) {}
      }));
      final nextStratSigs = <String, String>{};
      final nextStratPrices = <String, double>{};
      for (final s in List<AlgoStrategyModel>.from(_strategies)) {
        final under = _strategyUnderlying(s);
        final ex = _resolveStrategyExchange(s);
        final tf = _cleanTimeframe(s.timeframe);
        if (s.programCode.trim().isNotEmpty) {
          final res = await _evaluateStrategyProgramSignal(s);
          nextStratSigs[s.id] = res.$1;
          if (res.$2 > 0) nextStratPrices[s.id] = res.$2;
        } else {
          final cList = await getCandlesCached(under, ex, tf);
          final evaluated = _evaluateBuiltInStrategySignal(s, cList, fallbackSnap: next[under] ?? _liveSignals[under]);
          nextStratSigs[s.id] = evaluated.$1;
          if (evaluated.$2 > 0) {
            nextStratPrices[s.id] = evaluated.$2;
          } else {
            final snap = next[under] ?? _liveSignals[under];
            if (snap != null && snap.ltp > 0) nextStratPrices[s.id] = snap.ltp;
          }
        }
      }
      if (mounted) {
        setState(() {
          if (next.isNotEmpty) {
            _liveSignals
              ..clear()
              ..addAll(next);
          }
          _strategySignals
            ..clear()
            ..addAll(nextStratSigs);
          _strategySignalPrices
            ..clear()
            ..addAll(nextStratPrices);
          _lastSignalScanAt = DateTime.now();
        });
      }
    } finally {
      _isScanningSignals = false;
      if (mounted) setState(() {});
    }
    if (_autoExecuteArmed && mounted && LiveMarketDataService.isAnyIndianMarketOpenNow()) {
      await _runAutoExecuteCycle();
    }
  }

  (String dir, double ltp) _evaluateBuiltInStrategySignal(
    AlgoStrategyModel s,
    List<Map<String, dynamic>> candles, {
    _LiveSignalSnapshot? fallbackSnap,
  }) {
    if (candles.length < 22) {
      return ('NEUTRAL', fallbackSnap?.ltp ?? 0.0);
    }
    // Strip trailing unformed flat-tick bars (open == high == low == close) appended by live feed
    int validLen = candles.length;
    while (validLen > 22) {
      final c = candles[validLen - 1];
      final o = (c['open'] as num?)?.toDouble() ?? 0.0;
      final h = (c['high'] as num?)?.toDouble() ?? 0.0;
      final l = (c['low'] as num?)?.toDouble() ?? 0.0;
      final cl = (c['close'] as num?)?.toDouble() ?? 0.0;
      if ((h - l).abs() < 1e-6 && (cl - o).abs() < 1e-6) {
        validLen--;
      } else {
        break;
      }
    }
    final activeCandles = validLen < candles.length ? candles.sublist(0, validLen) : candles;
    final opens = activeCandles.map((c) => (c['open'] as num?)?.toDouble() ?? 0.0).toList();
    final highs = activeCandles.map((c) => (c['high'] as num?)?.toDouble() ?? 0.0).toList();
    final lows = activeCandles.map((c) => (c['low'] as num?)?.toDouble() ?? 0.0).toList();
    final closes = activeCandles.map((c) => (c['close'] as num?)?.toDouble() ?? 0.0).toList();
    final vols = activeCandles.map((c) => (c['volume'] as num?)?.toDouble() ?? 0.0).toList();
    final n = closes.length;
    final quoteSvc = LiveMarketDataService();
    final underSym = _strategyUnderlying(s);
    final liveQuotePx = quoteSvc.getQuote(underSym)?.ltp ?? 0.0;
    final barClose = closes.last;
    final ltp = liveQuotePx > 0 ? liveQuotePx : (fallbackSnap != null && fallbackSnap.ltp > 0 ? fallbackSnap.ltp : barClose);
    if (barClose <= 0) return ('NEUTRAL', 0.0);

    // Isolate ONLY today's IST session candles so yesterday's close NEVER distorts today's Open/VWAP
    final String todayKey = StrategyEngineService.todayIstDate();
    final List<int> todayIndices = [];
    for (int i = 0; i < n; i++) {
      final tsMs = (activeCandles[i]['ts'] as num?)?.toInt() ?? 0;
      if (tsMs > 0) {
        final ist = DateTime.fromMillisecondsSinceEpoch(tsMs, isUtc: true).add(const Duration(hours: 5, minutes: 30));
        final dKey = '${ist.year}-${ist.month.toString().padLeft(2, '0')}-${ist.day.toString().padLeft(2, '0')}';
        if (dKey == todayKey) {
          todayIndices.add(i);
        }
      }
    }

    final exch = _resolveStrategyExchange(s);
    // Avoid 09:15-09:20 opening whipsaw only at very start of today's NSE session
    if (exch != 'MCX' && todayIndices.length == 1) {
      return ('NEUTRAL', ltp);
    }

    final double todayOpen = todayIndices.isNotEmpty ? opens[todayIndices.first] : opens[math.max(0, n - 6)];
    double pvToday = 0.0, volToday = 0.0;
    final int tailCount = math.min(18, n);
    final sessionIndices = todayIndices.isNotEmpty ? todayIndices : List<int>.generate(tailCount, (i) => n - tailCount + i);
    for (final idx in sessionIndices) {
      final tp = (highs[idx] + lows[idx] + closes[idx]) / 3.0;
      final v = vols[idx] > 0 ? vols[idx] : 1.0;
      pvToday += tp * v;
      volToday += v;
    }
    final double sessionVwap = volToday > 0 ? (pvToday / volToday) : _calcVwap(closes, highs, lows, vols);

    // Guard only extreme broad-index selloffs / rallies so individual stocks can still signal cleanly
    final double niftyChg = quoteSvc.getQuote('NIFTY')?.changePct ?? 0.0;
    final double bnfChg = quoteSvc.getQuote('BANKNIFTY')?.changePct ?? 0.0;
    final bool marketBearish = exch != 'MCX' && (niftyChg <= -0.80 || bnfChg <= -1.00);
    final bool marketBullish = exch != 'MCX' && (niftyChg >= 0.80 || bnfChg >= 1.00);

    final bool curGreen = closes.last > opens.last;
    final bool curRed = closes.last < opens.last;

    final ema9 = _calcEma(closes, 9);
    final ema21 = _calcEma(closes, 21);
    final ema50 = _calcEma(closes, n >= 50 ? 50 : 21);
    final rsi14 = _calcRsi(closes, 14);
    final key = '${s.id} ${s.name} ${s.strategyType} ${s.instrument}'.toUpperCase();

    // 10-bar Turtle Breakout channel midline
    double turtleHi = -1e18, turtleLo = 1e18;
    for (int i = math.max(0, n - 10); i < n; i++) {
      if (highs[i] > turtleHi) turtleHi = highs[i];
      if (lows[i] < turtleLo) turtleLo = lows[i];
    }
    final double turtleMid = (turtleHi + turtleLo) / 2.0;

    // 0B. NIFTY 50 & BANK NIFTY Options Directional-Only (QuantAlgo(20) + EMA(9/20))
    // Strictly skips Range-Bound / Flat sessions (returns NEUTRAL so no call/put is taken in sideways chop)
    if (key.contains('PRO-OPT-') ||
        key.contains('QUANTALGO') ||
        key.contains('OPTIMATRIX') ||
        key.contains('NO RANGE') ||
        ((key.contains('NIFTY50-OPT') || key.contains('BANKNIFTY-OPT')) &&
            !key.contains('STRADDLE') &&
            !key.contains('IRON FLY') &&
            !key.contains('CONDOR') &&
            !key.contains('SUPERTREND') &&
            !key.contains('ORB') &&
            !key.contains('HERO'))) {
      final ema20 = _calcEma(closes, 20);
      final ema20Prev = n > 2 ? _calcEma(closes.sublist(0, n - 1), 20) : ema20;
      final quantAlgo20 = ema20;
      final double emaSepPct = barClose > 0 ? ((ema9 - ema20).abs() / barClose) * 100.0 : 0.0;
      final double rangeWidthPct = barClose > 0 ? ((turtleHi - turtleLo) / barClose) * 100.0 : 0.0;

      // Range-bound or flat -> stay strictly NEUTRAL (do NOT take call or put)
      if (emaSepPct < 0.08 || rangeWidthPct < 0.28 || (rsi14 > 46.0 && rsi14 < 54.0)) {
        return ('NEUTRAL', ltp);
      }
      if (ema9 > ema20 &&
          ema20 >= ema20Prev &&
          barClose > ema9 &&
          barClose > quantAlgo20 &&
          curGreen &&
          rsi14 >= 55.0 &&
          rsi14 <= 78.0 &&
          !marketBearish) {
        return ('BUY', ltp);
      }
      if (ema9 < ema20 &&
          ema20 <= ema20Prev &&
          barClose < ema9 &&
          barClose < quantAlgo20 &&
          curRed &&
          rsi14 <= 45.0 &&
          rsi14 >= 22.0 &&
          !marketBullish) {
        return ('SELL', ltp);
      }
      return ('NEUTRAL', ltp);
    }

    // 0. Double-Candle + 10xTrading Trend Suite Strategy (2nd Higher Green BUY / 2nd Lower Red SELL)
    if (key.contains('DOUBLE-CANDLE') || key.contains('HIGHER GREEN') || key.contains('LOWER RED') || key.contains('PRO-DC')) {
      final bool prevGreen = closes[n - 2] > opens[n - 2];
      final bool secondHigherGreen = (prevGreen && curGreen && closes.last > closes[n - 2] && highs.last >= highs[n - 2]) ||
          (n >= 3 &&
              closes[n - 3] > opens[n - 3] &&
              prevGreen &&
              closes[n - 2] > closes[n - 3] &&
              highs[n - 2] >= highs[n - 3] &&
              closes.last >= closes[n - 2]);

      final bool prevRed = closes[n - 2] < opens[n - 2];
      final bool secondLowerRed = (prevRed && curRed && closes.last < closes[n - 2] && lows.last <= lows[n - 2]) ||
          (n >= 3 &&
              closes[n - 3] < opens[n - 3] &&
              prevRed &&
              closes[n - 2] < closes[n - 3] &&
              lows[n - 2] <= lows[n - 3] &&
              closes.last <= closes[n - 2]);

      if (secondHigherGreen &&
          (ema9 >= ema21 || barClose >= sessionVwap || barClose >= turtleMid) &&
          rsi14 >= 45 &&
          rsi14 <= 84 &&
          !marketBearish) {
        return ('BUY', ltp);
      }
      if (secondLowerRed &&
          (ema9 <= ema21 || barClose <= sessionVwap || barClose <= turtleMid) &&
          rsi14 <= 55 &&
          rsi14 >= 16 &&
          !marketBullish) {
        return ('SELL', ltp);
      }
      return ('NEUTRAL', ltp);
    }

    // 1. Pullback / Mean Reversion / Bollinger + RSI Reversal
    if (key.contains('PULLBACK')) {
      if (ema9 >= ema21 && barClose >= ema50 && barClose >= sessionVwap && rsi14 >= 48 && rsi14 <= 78 && !marketBearish) {
        return ('BUY', ltp);
      }
      if (ema9 <= ema21 && barClose <= ema50 && barClose <= sessionVwap && rsi14 <= 52 && rsi14 >= 22 && !marketBullish) {
        return ('SELL', ltp);
      }
      return ('NEUTRAL', ltp);
    }

    if (key.contains('BOLLINGER') || key.contains('REVERSAL') || key.contains('MEAN')) {
      final win = closes.sublist(n - 20);
      final mean = win.reduce((a, b) => a + b) / 20.0;
      double variance = 0.0;
      for (final x in win) {
        final d = x - mean;
        variance += d * d;
      }
      final sd = math.sqrt(variance / 20.0);
      final upperBb = mean + 1.8 * sd;
      final lowerBb = mean - 1.8 * sd;
      final prevClose = closes[n - 2];
      if ((prevClose <= lowerBb || barClose <= lowerBb || rsi14 <= 40.0) && closes.last >= prevClose && !marketBearish) {
        return ('BUY', ltp);
      }
      if ((prevClose >= upperBb || barClose >= upperBb || rsi14 >= 60.0) && closes.last <= prevClose && !marketBullish) {
        return ('SELL', ltp);
      }
      return ('NEUTRAL', ltp);
    }

    // 2. Breakout / ORB / Inside Bar / Squeeze
    if (key.contains('ORB') || key.contains('BREAKOUT') || key.contains('INSIDE') || key.contains('SQUEEZE')) {
      double rangeHi = -1e18, rangeLo = 1e18;
      final lookbackStart = math.max(0, n - 8);
      final lookbackEnd = n - 1;
      for (int i = lookbackStart; i < lookbackEnd; i++) {
        if (highs[i] > rangeHi) rangeHi = highs[i];
        if (lows[i] < rangeLo) rangeLo = lows[i];
      }
      if ((barClose > rangeHi || (ema9 > ema21 && barClose >= sessionVwap && barClose > todayOpen)) &&
          curGreen &&
          rsi14 >= 50 &&
          rsi14 <= 80 &&
          !marketBearish) {
        return ('BUY', ltp);
      }
      if ((barClose < rangeLo || (ema9 < ema21 && barClose <= sessionVwap && barClose < todayOpen)) &&
          curRed &&
          rsi14 <= 50 &&
          rsi14 >= 20 &&
          !marketBullish) {
        return ('SELL', ltp);
      }
      return ('NEUTRAL', ltp);
    }

    // 3. MACD Momentum / Institutional Trend
    if (key.contains('MACD') || key.contains('ADX') || key.contains('MOMENTUM') || key.contains('INSTITUTIONAL')) {
      final macdNow = _calcEma(closes, 12) - _calcEma(closes, 26);
      final macdPrev = _calcEma(closes.sublist(0, n - 1), 12) - _calcEma(closes.sublist(0, n - 1), 26);
      if (macdNow > 0 && macdNow >= macdPrev && ema9 > ema21 && barClose >= sessionVwap && rsi14 >= 50 && rsi14 <= 78 && !marketBearish) {
        return ('BUY', ltp);
      }
      if (macdNow < 0 && macdNow <= macdPrev && ema9 < ema21 && barClose <= sessionVwap && rsi14 <= 50 && rsi14 >= 22 && !marketBullish) {
        return ('SELL', ltp);
      }
      return ('NEUTRAL', ltp);
    }

    // 4. Supertrend / Smart Trend / MCX Spread (ATR + EMA + Session VWAP)
    double trSum = 0.0;
    for (int i = math.max(1, n - 10); i < n; i++) {
      final tr = math.max(highs[i] - lows[i], math.max((highs[i] - closes[i - 1]).abs(), (lows[i] - closes[i - 1]).abs()));
      trSum += tr;
    }
    final atr10 = trSum / 10.0;
    final midBand = (highs[n - 2] + lows[n - 2]) / 2.0;
    final upperSt = midBand + 2.0 * atr10;
    final lowerSt = midBand - 2.0 * atr10;
    if (barClose > lowerSt && barClose >= ema21 && ema9 > ema21 && barClose >= sessionVwap && rsi14 >= 50 && rsi14 <= 78 && !marketBearish) {
      return ('BUY', ltp);
    }
    if (barClose < upperSt && barClose <= ema21 && ema9 < ema21 && barClose <= sessionVwap && rsi14 <= 50 && rsi14 >= 22 && !marketBullish) {
      return ('SELL', ltp);
    }
    return ('NEUTRAL', ltp);
  }

  double _calcEma(List<double> prices, int period) {
    if (prices.isEmpty) return 0.0;
    final k = 2.0 / (period + 1);
    double ema = prices.first;
    for (int i = 1; i < prices.length; i++) {
      ema = (prices[i] * k) + (ema * (1 - k));
    }
    return ema;
  }

  double _calcRsi(List<double> prices, int period) {
    if (prices.length <= period) return 50.0;
    double gains = 0.0, losses = 0.0;
    final start = prices.length - period;
    for (int i = start; i < prices.length; i++) {
      final diff = prices[i] - prices[i - 1];
      if (diff >= 0) {
        gains += diff;
      } else {
        losses += diff.abs();
      }
    }
    if (losses == 0) return 100.0;
    final rs = (gains / period) / (losses / period);
    return 100.0 - (100.0 / (1.0 + rs));
  }

  double _calcVwap(List<double> closes, List<double> highs, List<double> lows, List<double> vols) {
    double pv = 0.0, totalV = 0.0;
    final start = closes.length > 30 ? closes.length - 30 : 0;
    for (int i = start; i < closes.length; i++) {
      final typical = (highs[i] + lows[i] + closes[i]) / 3.0;
      final v = vols[i] > 0 ? vols[i] : 1.0;
      pv += typical * v;
      totalV += v;
    }
    return totalV > 0 ? pv / totalV : closes.last;
  }

  static const Set<String> _mcxUnderlyings = {
    'GOLD', 'GOLDM', 'GOLDPETAL', 'GOLDGUINEA',
    'SILVER', 'SILVERM', 'SILVERMIC',
    'CRUDEOIL', 'CRUDEOILM', 'NATURALGAS', 'NATGASMINI',
    'COPPER', 'ZINC', 'ALUMINIUM', 'LEAD', 'NICKEL',
  };

  String _exchangeForSymbol(String cleanSym) {
    final up = cleanSym.toUpperCase().trim();
    if (_mcxUnderlyings.contains(up)) return 'MCX';
    if (up == 'SENSEX' || up == 'BANKEX') return 'BSE';
    return 'NSE';
  }

  String _cleanTimeframe(String rawTf) {
    final up = rawTf.toUpperCase().trim();
    if (up.startsWith('1M') || up.contains('1M ')) return '1m';
    if (up.startsWith('15M') || up.contains('15M')) return '15m';
    if (up.startsWith('1H') || up.contains('60M')) return '1h';
    if (up.startsWith('DAILY') || up.startsWith('1D') || up.contains('POSITIONAL')) return '1D';
    return '5m';
  }

  String _strategyUnderlying(AlgoStrategyModel s) {
    var inst = s.instrument.trim().toUpperCase();
    if (inst.startsWith('MCX:')) inst = inst.substring(4);
    if (inst.startsWith('BSE:')) inst = inst.substring(4);
    if (inst.startsWith('NSE:')) inst = inst.substring(4);
    inst = inst
        .replaceAll('-EQ', '')
        .replaceAll('-OPT', '')
        .replaceAll('-INDEX', '')
        .replaceAll('-FUT', '')
        .replaceAll(' FUT', '')
        .replaceAll(' ', '')
        .trim();
    if (inst.contains('BANKNIFTY')) return 'BANKNIFTY';
    if (inst.contains('FINNIFTY')) return 'FINNIFTY';
    if (inst.contains('MIDCPNIFTY')) return 'MIDCPNIFTY';
    if (inst.contains('SENSEX')) return 'SENSEX';
    if (inst == 'NIFTY50' || inst.contains('NIFTY50')) return 'NIFTY';
    if (inst.length > 3 && inst.endsWith('MCX')) {
      final base = inst.substring(0, inst.length - 3);
      if (_mcxUnderlyings.contains(base)) return base;
    }
    return inst.isNotEmpty ? inst : 'RELIANCE';
  }

  String _resolveStrategyExchange(AlgoStrategyModel s) {
    if (s.exchange.trim().isNotEmpty && s.exchange != 'NSE') return s.exchange.trim().toUpperCase();
    return _exchangeForSymbol(_strategyUnderlying(s));
  }

  Future<(String dir, double ltp)> _evaluateStrategyProgramSignal(AlgoStrategyModel s) async {
    final code = s.programCode.trim();
    if (code.isEmpty) return ('HOLD', 0.0);
    final underlying = _strategyUnderlying(s);
    final ex = _resolveStrategyExchange(s);
    final tf = _cleanTimeframe(s.timeframe);
    try {
      final rawCandles = await LiveMarketDataService().fetchCandles(
        symbol: underlying,
        exchange: ex,
        timeframe: tf,
        limit: 400,
      );
      final converted = <Map<String, dynamic>>[];
      for (final c in rawCandles) {
        final tsMs = (c['ts'] as num?)?.toInt() ?? 0;
        if (tsMs <= 0) continue;
        converted.add({
          'time': (tsMs ~/ 1000) + 19800,
          'open': (c['open'] as num?)?.toDouble() ?? 0.0,
          'high': (c['high'] as num?)?.toDouble() ?? 0.0,
          'low': (c['low'] as num?)?.toDouble() ?? 0.0,
          'close': (c['close'] as num?)?.toDouble() ?? 0.0,
          'volume': (c['volume'] as num?)?.toInt() ?? 0,
        });
      }
      while (converted.length > 22) {
        final tail = converted.last;
        final o = (tail['open'] as num?)?.toDouble() ?? 0.0;
        final h = (tail['high'] as num?)?.toDouble() ?? 0.0;
        final l = (tail['low'] as num?)?.toDouble() ?? 0.0;
        final cl = (tail['close'] as num?)?.toDouble() ?? 0.0;
        if ((h - l).abs() < 1e-6 && (cl - o).abs() < 1e-6) {
          converted.removeLast();
        } else {
          break;
        }
      }
      if (converted.isEmpty) return ('HOLD', 0.0);
      final res = PineScriptInterpreter.execute(code: code, candles: converted, fallbackName: s.name);
      final liveQuotePx = LiveMarketDataService().getQuote(underlying)?.ltp ?? 0.0;
      final ltp = liveQuotePx > 0 ? liveQuotePx : ((converted.last['close'] as num?)?.toDouble() ?? 0.0);
      String dir = res.lastSignal.toUpperCase();
      if (dir != 'BUY' && dir != 'SELL') {
        dir = 'NEUTRAL';
      } else if (res.markers.isNotEmpty && converted.length > 12) {
        final recentCutoff = (converted[converted.length - 12]['time'] as num?)?.toInt() ?? 0;
        final lastMarkerTs = (res.markers.last['time'] as num?)?.toInt() ?? 0;
        if (lastMarkerTs > 0 && lastMarkerTs < recentCutoff) {
          dir = 'NEUTRAL';
        }
      }
      return (dir, ltp);
    } catch (_) {
      return ('NEUTRAL', 0.0);
    }
  }

  String _resolveStrategySignalSync(AlgoStrategyModel s) {
    final cached = (_strategySignals[s.id] ?? '').toUpperCase().trim();
    if (cached == 'BUY' || cached == 'SELL') return cached;
    return 'NEUTRAL';
  }

  DateTime? _lastQuoteUiSyncAt;

  void _onLiveMarketQuotesUpdated() {
    if (!mounted) return;
    final now = DateTime.now();
    if (_lastQuoteUiSyncAt != null && now.difference(_lastQuoteUiSyncAt!).inMilliseconds < 1200) {
      return;
    }
    final svc = LiveMarketDataService();
    final key = _terminalSymbol == 'NIFTY 50 (ETF)' || _terminalSymbol == 'NIFTY 50'
        ? 'NIFTY'
        : (_terminalSymbol == 'BANK NIFTY (ETF)' || _terminalSymbol == 'BANK NIFTY'
            ? 'BANKNIFTY'
            : (_terminalSymbol == 'FIN NIFTY'
                ? 'FINNIFTY'
                : (_terminalSymbol == 'MIDCAP NIFTY' ? 'MIDCPNIFTY' : _terminalSymbol)));
    final q = svc.getQuote(key);
    if (q != null && q.ltp > 0 && (q.ltp - _terminalPrice).abs() >= 0.05) {
      _lastQuoteUiSyncAt = now;
      setState(() {
        _terminalPrice = q.ltp;
      });
    }
  }

  Future<void> _refreshLiveBrokerPositions() async {
    final engine = CopyTradingEngine()..syncWithStorage();
    if (!engine.hasConnectedAccount) return;
    try {
      final allLegs = await engine.fetchAllPositionLegs(includeClosed: true);
      if (!engine.lastAnyAccountFailed) {
        StrategyEngineService.reconcileTodayLivePnlWithBroker(allLegs, cleanSuccess: true);
      } else if (allLegs.isNotEmpty) {
        StrategyEngineService.reconcileTodayLivePnlWithBroker(allLegs);
      }
      final legs = allLegs
          .where((l) =>
              ((l['netQty'] as num?)?.toInt() ?? 0) != 0 &&
              (l['productType'] ?? '').toString().toUpperCase() != 'DELIVERY')
          .toList();
      final Map<String, Map<String, dynamic>> grouped = {};
      for (final leg in legs) {
        final netQty = (leg['netQty'] as num?)?.toInt() ?? 0;
        if (netQty == 0) continue;
        final sym = (leg['symbol'] ?? '').toString().trim();
        final canon = StrategyEngineService.canonicalSymbol(sym);
        final avg = (leg['avgPrice'] as num?)?.toDouble() ?? 0.0;
        final ltp = (leg['ltp'] as num?)?.toDouble() ?? avg;
        final bool hasBrokerPnl = leg['hasBrokerPnl'] == true;
        final pnl = (leg['pnl'] as num?)?.toDouble() ?? ((ltp - avg) * netQty);
        final g = grouped.putIfAbsent(canon, () => {
              'canon': canon,
              'symbol': sym,
              'exchange': (leg['exchange'] ?? 'NSE').toString(),
              'totalQty': 0,
              'weightedCost': 0.0,
              'ltp': ltp,
              'pnl': 0.0,
              'hasBrokerPnl': hasBrokerPnl,
              'legs': <Map<String, dynamic>>[],
            });
        final prevQty = g['totalQty'] as int;
        g['totalQty'] = prevQty + netQty;
        g['weightedCost'] = (g['weightedCost'] as double) + (avg * netQty.abs());
        if (ltp > 0) g['ltp'] = ltp;
        g['hasBrokerPnl'] = (g['hasBrokerPnl'] == true) || hasBrokerPnl;
        g['pnl'] = (g['pnl'] as double) + pnl;
        (g['legs'] as List<Map<String, dynamic>>).add(leg);
      }
      final next = <Map<String, dynamic>>[];
      for (final entry in grouped.values) {
        final totalQty = entry['totalQty'] as int;
        if (totalQty == 0) continue;
        final absQty = totalQty.abs();
        final avg = absQty > 0 ? ((entry['weightedCost'] as double) / absQty) : 0.0;
        final canon = entry['canon'] as String;
        final brokerLtp = (entry['ltp'] as num?)?.toDouble() ?? 0.0;
        final bool hasBrokerPnl = entry['hasBrokerPnl'] == true;
        final double brokerPnl = (entry['pnl'] as num?)?.toDouble() ?? 0.0;
        final q = LiveMarketDataService().getQuote(canon);
        final liveLtp = brokerLtp > 0 ? brokerLtp : ((q != null && q.ltp > 0) ? q.ltp : avg);
        final livePnl = (hasBrokerPnl || brokerPnl != 0.0)
            ? brokerPnl
            : ((liveLtp > 0 && avg > 0) ? ((liveLtp - avg) * totalQty) : brokerPnl);
        entry['avgPrice'] = avg;
        entry['ltp'] = liveLtp;
        entry['livePnl'] = livePnl;
        next.add(entry);
      }
      if (!mounted) return;
      if (engine.lastAnyAccountFailed && next.isEmpty && _liveBrokerPositions.isNotEmpty) {
        _lastBrokerPosSyncAt = DateTime.now();
        return;
      }
      setState(() {
        _liveBrokerPositions = next;
        _lastBrokerPosSyncAt = DateTime.now();
      });
    } catch (_) {}
  }

  Future<void> _exitLiveBrokerPositionGroup(Map<String, dynamic> group) async {
    if (_exitingWatchTrade) return;
    setState(() => _exitingWatchTrade = true);
    try {
      final sym = (group['symbol'] ?? '').toString();
      final int totalQty = (group['totalQty'] as num?)?.toInt() ?? 0;
      final double livePnl = (group['livePnl'] as num?)?.toDouble() ?? 0.0;
      final double liveLtp = (group['ltp'] as num?)?.toDouble() ?? 0.0;
      final legs = List<Map<String, dynamic>>.from(group['legs'] as List);
      final (int okCount, List<String> failedMsgs) = await CopyTradingEngine().squareOffPositionLegs(legs);
      final canon = StrategyEngineService.canonicalSymbol(sym);
      double settledPnl = livePnl;
      double settledPx = liveLtp;
      if (okCount > 0) {
        await Future.delayed(const Duration(milliseconds: 800));
        try {
          final postAll = await CopyTradingEngine().fetchAllPositionLegs(includeClosed: true);
          final bool exitBuySide = totalQty < 0;
          final settled = StrategyEngineService.extractBrokerPnlForSymbol(
            postAll,
            canon,
            isExitBuySide: exitBuySide,
            isMultiOrHedge: true,
          );
          if (settled.foundClosed || settled.foundAny) {
            final today = StrategyEngineService.todayIstDate();
            final double priorExited = StrategyEngineService.loadLiveOrders()
                .where((o) =>
                    (o['date'] ?? '').toString() == today &&
                    (o['status'] ?? '').toString().toUpperCase().contains('EXIT') &&
                    StrategyEngineService.canonicalSymbol((o['symbol'] ?? '').toString()) == canon)
                .fold<double>(0.0, (a, o) => a + ((o['pnl'] as num?)?.toDouble() ?? 0.0));
            settledPnl = double.parse((settled.closedOnlyPnl - priorExited).toStringAsFixed(2));
            if (settled.fillPrice > 0) settledPx = settled.fillPrice;
          }
        } catch (_) {}
      }
      StrategyEngineService.markSymbolClosedManuallyToday(sym, reason: 'MANUAL_WATCH_EXIT', pnl: settledPnl);
      if (okCount > 0) {
        final matched = _strategies
            .where((s) => StrategyEngineService.canonicalSymbol(s.activeSymbol.isNotEmpty ? s.activeSymbol : s.instrument) == canon)
            .firstOrNull;
        StrategyEngineService.recordLiveOrder(
          strategyId: matched?.id ?? 'WATCH-$canon',
          strategyName: matched?.name ?? sym,
          symbol: sym,
          side: totalQty >= 0 ? 'SELL' : 'BUY',
          qty: totalQty.abs() > 0 ? totalQty.abs() : 1,
          price: settledPx,
          status: 'LIVE EXITED',
          broker: '$okCount Broker(s)',
          remarks: 'MANUAL_WATCH_EXIT • P&L ${settledPnl >= 0 ? "+" : "-"}₹${settledPnl.abs().toStringAsFixed(2)}',
          pnl: settledPnl,
        );
        if (failedMsgs.isEmpty && mounted) {
          setState(() {
            _liveBrokerPositions.removeWhere((x) => (x['canon'] ?? '') == canon);
          });
        }
      }
      await Future.delayed(const Duration(milliseconds: 300));
      await _refreshLiveBrokerPositions();
      if (!mounted) return;
      setState(() => _reloadStrategiesFromStorage());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            failedMsgs.isEmpty
                ? 'Exited $sym across $okCount/${legs.length} account(s).'
                : 'Broker did not close $sym (${failedMsgs.join(" | ")}). Check if NSE/MCX is open or holding is CNC/T1.',
          ),
          backgroundColor: failedMsgs.isEmpty ? const Color(0xFF059669) : const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: failedMsgs.isEmpty ? 3 : 6),
        ),
      );
    } finally {
      if (mounted) setState(() => _exitingWatchTrade = false);
    }
  }

  Future<void> _exitAllWatchTrades() async {
    if (_exitingWatchTrade) return;
    setState(() => _exitingWatchTrade = true);
    try {
      if (_isPaperView) {
        final papers = StrategyEngineService.loadPaperPositions();
        for (final p in papers) {
          final sid = (p['strategyId'] ?? '').toString();
          final pnl = (p['pnl'] as num?)?.toDouble() ?? 0.0;
          StrategyEngineService.closePaperPosition(sid, reason: 'SQUARE_ALL_PAPER', overridePnl: pnl);
        }
        StrategyEngineService.pauseAllRunningStrategies(reason: 'SQUARE_ALL_PAPER', isPaper: true);
        if (!mounted) return;
        setState(() => _reloadStrategiesFromStorage());
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('🧪 All open Paper positions squared off cleanly.'),
            backgroundColor: Color(0xFFD97706),
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        final algoLiveGroups = _liveBrokerPositions.isNotEmpty ? _liveBrokerPositions : _filteredAlgoLivePositions();
        int okCount = 0;
        List<String> failedMsgs = const [];
        if (algoLiveGroups.isNotEmpty) {
          final legs = algoLiveGroups
              .expand((g) => List<Map<String, dynamic>>.from(g['legs'] as List))
              .toList();
          final res = await CopyTradingEngine().squareOffPositionLegs(legs);
          okCount = res.$1;
          failedMsgs = res.$2;
          if (failedMsgs.isEmpty && okCount > 0) {
            await Future.delayed(const Duration(milliseconds: 800));
            List<Map<String, dynamic>> postAll = const [];
            try {
              postAll = await CopyTradingEngine().fetchAllPositionLegs(includeClosed: true);
            } catch (_) {}
            StrategyEngineService.pauseAllRunningStrategies(reason: 'SQUARE_ALL_WATCH', isPaper: false);
            for (final g in algoLiveGroups) {
              final s = (g['symbol'] ?? '').toString();
              final c = StrategyEngineService.canonicalSymbol(s);
              final int tQty = (g['totalQty'] as num?)?.toInt() ?? 0;
              double p = (g['livePnl'] as num?)?.toDouble() ?? 0.0;
              double px = (g['ltp'] as num?)?.toDouble() ?? 0.0;
              if (postAll.isNotEmpty) {
                final settled = StrategyEngineService.extractBrokerPnlForSymbol(
                  postAll,
                  c,
                  isExitBuySide: tQty < 0,
                  isMultiOrHedge: true,
                );
                if (settled.foundClosed || settled.foundAny) {
                  p = settled.closedOnlyPnl;
                  if (settled.fillPrice > 0) px = settled.fillPrice;
                }
              }
              StrategyEngineService.markSymbolClosedManuallyToday(s, reason: 'SQUARE_ALL_WATCH', pnl: p);
              final matched = _strategies
                  .where((st) => StrategyEngineService.canonicalSymbol(st.activeSymbol.isNotEmpty ? st.activeSymbol : st.instrument) == c)
                  .firstOrNull;
              if (matched != null) {
                StrategyEngineService.recordLiveOrder(
                  strategyId: matched.id,
                  strategyName: matched.name,
                  symbol: s,
                  side: tQty >= 0 ? 'SELL' : 'BUY',
                  qty: tQty.abs() > 0 ? tQty.abs() : matched.qty,
                  price: px,
                  status: 'LIVE EXITED',
                  broker: '$okCount Broker(s)',
                  remarks: 'SQUARE_ALL_WATCH • P&L ${p >= 0 ? "+" : "-"}₹${p.abs().toStringAsFixed(2)}',
                  pnl: p,
                );
              }
            }
          }
          await Future.delayed(const Duration(milliseconds: 300));
          await _refreshLiveBrokerPositions();
        }
        if (!mounted) return;
        setState(() => _reloadStrategiesFromStorage());
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              failedMsgs.isEmpty
                  ? 'All active Live open positions squared off safely.'
                  : 'Broker did not close all positions (${failedMsgs.join(" | ")}).',
            ),
            backgroundColor: failedMsgs.isEmpty ? const Color(0xFF059669) : const Color(0xFFDC2626),
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: failedMsgs.isEmpty ? 3 : 6),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _exitingWatchTrade = false);
    }
  }

  void _startLivePnlStream() {
    _livePnlTimer?.cancel();
    _livePnlTimer = Timer.periodic(const Duration(milliseconds: 1200), (_) {
      if (!mounted) return;
      final svc = LiveMarketDataService();
      svc.setExtraWatchSymbols(_strategies.map(_strategyUnderlying));
      if (LiveMarketDataService.isAnyIndianMarketOpenNow() || svc.allQuotes.isEmpty) {
        svc.fetchPriorityNow();
        svc.fetchNow();
        svc.fetchCommoditiesNow();
      }
      final scanInterval = _autoExecuteArmed ? 4 : 10;
      if ((LiveMarketDataService.isAnyIndianMarketOpenNow() || _lastSignalScanAt == null) &&
          (_lastSignalScanAt == null || DateTime.now().difference(_lastSignalScanAt!).inSeconds >= scanInterval)) {
        _refreshLiveSignals();
      }
      final bool hasOpenLiveTrade = (!_isPaperView && _strategies.any((s) => s.dailyCycleState == 'IN_TRADE')) || _liveBrokerPositions.isNotEmpty;
      final int brokerSyncMs = hasOpenLiveTrade ? 900 : 4000;
      if (!_isPaperView &&
          (_lastBrokerPosSyncAt == null || DateTime.now().difference(_lastBrokerPosSyncAt!).inMilliseconds >= brokerSyncMs)) {
        _refreshLiveBrokerPositions();
      }
      setState(() {});
    });
  }

  String _toTradableSymbol(String raw, {bool isPaper = false}) {
    final up = raw.toUpperCase().replaceAll(' (ETF)', '').trim();
    if (up == 'NIFTYBEES' || up == 'NIFTYBEES-EQ') return 'NIFTY';
    if (up == 'BANKBEES' || up == 'BANKBEES-EQ') return 'BANKNIFTY';
    if (up == 'NIFTY 50' || up == 'NIFTY50' || up == 'NIFTY' || up == 'NIFTY50-INDEX' || up == 'NIFTY50-OPT' || up == 'NIFTY-FUT') {
      return 'NIFTY';
    }
    if (up == 'BANK NIFTY' || up == 'BANKNIFTY' || up == 'BANKNIFTY-OPT' || up == 'BANKNIFTY-FUT') {
      return 'BANKNIFTY';
    }
    if (up == 'SENSEX' || up == 'SENSEX-OPT' || up == 'SENSEX-INDEX' || up == 'SENSEX-FUT') {
      return 'SENSEX';
    }
    if (up.startsWith('CRUDEOIL') ||
        up.startsWith('GOLD') ||
        up.startsWith('SILVER') ||
        up.startsWith('NATURALGAS') ||
        up.startsWith('NATGAS') ||
        up.startsWith('COPPER') ||
        up.startsWith('ZINC') ||
        up.startsWith('ALUMINIUM') ||
        up.startsWith('LEAD') ||
        up.startsWith('NICKEL')) {
      final base = up.split(RegExp(r'[- ]')).first;
      return '$base FUT';
    }
    return up.replaceAll('-EQ', '').replaceAll('-FUT', '').trim();
  }

  Future<double> _resolveLiveLtp(String tradableSymbol, {double hintPrice = 0.0}) async {
    final svc = LiveMarketDataService();
    final q = svc.getQuote(tradableSymbol);
    if (q != null && q.ltp > 0) return q.ltp;
    try {
      final resp = await http
          .get(Uri.parse('${ApiUrls.baseUrl}/api/v1/market/quotes?symbols=${Uri.encodeComponent(tradableSymbol)}'))
          .timeout(const Duration(seconds: 6));
      if (resp.statusCode == 200) {
        final dec = jsonDecode(resp.body);
        if (dec is Map && dec['data'] is Map) {
          final entry = (dec['data'] as Map)[tradableSymbol.toUpperCase()];
          if (entry is Map) {
            final ltp = (entry['ltp'] as num?)?.toDouble() ?? double.tryParse((entry['ltp'] ?? '').toString()) ?? 0.0;
            if (ltp > 0) return ltp;
          }
        }
      }
    } catch (_) {}
    return hintPrice > 0 ? hintPrice : 0.0;
  }

  Future<void> _runAutoExecuteCycle() async {
    if (_autoExecuteCycleBusy || _isExecutingSimulation || !_autoExecuteArmed) return;
    if (!LiveMarketDataService.isAnyIndianMarketOpenNow()) return;
    final engine = CopyTradingEngine()..syncWithStorage();
    if (!_effectivePaperMode) {
      if (!engine.hasConnectedAccount) {
        await engine.fetchServerChildAccountsAndBalances();
      }
      if (!engine.hasConnectedAccount) {
        // Never turn off user's Auto-Execute switch on transient broker/network timeout!
        return;
      }
    }

    _autoExecuteCycleBusy = true;
    try {
      // Refresh & check open positions so we NEVER stack duplicate entries on the same stock
      final savedList = StrategyEngineService.loadSavedStrategies(isPaper: _isPaperView);
      final openCanonSymbols = <String>{};
      if (_effectivePaperMode) {
        for (final p in StrategyEngineService.loadPaperPositions()) {
          openCanonSymbols.add(StrategyEngineService.canonicalSymbol((p['symbol'] ?? '').toString()));
        }
      } else {
        final openLegs = await engine.fetchAllOpenPositionLegs();
        openCanonSymbols.addAll(openLegs
            .where((l) => ((l['netQty'] as num?)?.toInt() ?? 0) != 0)
            .map((l) => StrategyEngineService.canonicalSymbol((l['symbol'] ?? '').toString())));
      }
      for (final st in savedList) {
        if (st.dailyCycleState == 'IN_TRADE' && st.activeSymbol.isNotEmpty) {
          openCanonSymbols.add(StrategyEngineService.canonicalSymbol(st.activeSymbol));
        }
      }

      final today = StrategyEngineService.todayIstDate();
      // ONLY process strategies whose status == 'RUNNING' (Resumed); never touch PAUSED strategies!
      for (final s in _strategies.where((st) => st.status == 'RUNNING')) {
        // Sync latest cycle state from persistent storage
        final persisted = savedList.where((p) => p.id == s.id).firstOrNull;
        final cycleState = persisted?.dailyCycleState ?? s.dailyCycleState;
        final tradedDate = persisted?.lastTradeDate ?? s.lastTradeDate;
        if (cycleState != 'IDLE' || (tradedDate == today && cycleState != 'IDLE')) {
          continue; // Already entered or completed today -> wait for next trading day!
        }

        final String underlying = _strategyUnderlying(s);
        final String exch = _resolveStrategyExchange(s);
        final String tradableSymbol = exch == 'MCX' ? underlying : _toTradableSymbol(underlying, isPaper: _effectivePaperMode);
        if (!LiveMarketDataService.isExchangeOpenForSymbol(tradableSymbol, exchange: exch)) {
          continue;
        }
        final String canonTarget = StrategyEngineService.canonicalSymbol(tradableSymbol);
        if (!_effectivePaperMode && openCanonSymbols.contains(canonTarget)) {
          continue; // In live trading, avoid stacking the same stock twice
        }
        final bool alreadyOpenInPaper = _effectivePaperMode &&
            StrategyEngineService.loadPaperPositions().any((p) => (p['strategyId'] ?? '') == s.id);
        if (alreadyOpenInPaper) {
          continue;
        }

        String? dir;
        if (s.programCode.trim().isNotEmpty) {
          final res = await _evaluateStrategyProgramSignal(s);
          _strategySignals[s.id] = res.$1;
          if (res.$2 > 0) _strategySignalPrices[s.id] = res.$2;
          if (res.$1 == 'BUY' || res.$1 == 'SELL') {
            dir = res.$1;
          }
        } else {
          final cachedSig = (_strategySignals[s.id] ?? 'NEUTRAL').toUpperCase().trim();
          if (cachedSig == 'BUY' || cachedSig == 'SELL') {
            dir = cachedSig;
          }
        }
        if (dir == null) continue;

        if (!StrategyEngineService.tryAcquireInFlight(s.id)) continue;
        try {
          _lastAutoExecAt[s.id] = DateTime.now();
          _lastAutoExecDir[s.id] = dir;
          await _simulateStrategySignal(s, showDialogPopup: false, overrideSide: dir);
        } finally {
          StrategyEngineService.releaseInFlight(s.id);
        }
        if (!_effectivePaperMode) {
          break; // Live mode: at most 1 automated entry per scan cycle; Paper mode can test all running strategies!
        }
      }
    } finally {
      _autoExecuteCycleBusy = false;
    }
  }

  Future<void> _confirmArmAutoExecute() async {
    final runningCount = _strategies.where((s) => s.status == 'RUNNING').length;
    final pausedCount = _strategies.where((s) => s.status != 'RUNNING').length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Row(
          children: [
            Icon(Icons.auto_mode_rounded, color: _effectivePaperMode ? const Color(0xFFD97706) : const Color(0xFF059669)),
            const SizedBox(width: 8),
            Text(
              _effectivePaperMode ? 'Enable Paper Auto-Execute?' : 'Enable Live Auto-Execute?',
              style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
            ),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: Text(
            'Mode: ${_effectivePaperMode ? "🧪 PAPER SANDBOX (Simulated orders only)" : "🔴 LIVE BROKER EXECUTION (Real Orders)"}\n\n'
            '• Only RESUMED / RUNNING strategies ($runningCount active) will auto-execute.\n'
            '• PAUSED strategies ($pausedCount paused) will NOT be touched.\n'
            '• Strictly 1 entry per day per strategy, with auto-exit at Target % / Stop Loss % (resumes next trading day automatically).\n\n'
            'Turn Auto-Execute ON now?',
            style: const TextStyle(fontSize: 13, height: 1.45, color: Color(0xFF334155)),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep OFF (Manual)')),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.bolt_rounded, size: 16),
            label: Text(_effectivePaperMode ? 'Turn Paper Auto ON' : 'Turn Live Auto ON'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _effectivePaperMode ? const Color(0xFFD97706) : const Color(0xFF059669),
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    StrategyEngineService.setAutoExecuteArmed(true, isPaper: _isPaperView);
    setState(() => _autoExecuteArmed = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_effectivePaperMode
            ? '🧪 Paper Auto-Execute ON ($runningCount Running, $pausedCount Paused untouched).'
            : '🤖 Live Auto-Execute ON ($runningCount Running, $pausedCount Paused untouched).'),
        backgroundColor: _effectivePaperMode ? const Color(0xFFD97706) : const Color(0xFF059669),
        behavior: SnackBarBehavior.floating,
      ),
    );
    _refreshLiveSignals();
  }

  Future<void> _showScannerOrderConfirmDialog(_LiveSignalSnapshot sig) async {
    final tradable = _toTradableSymbol(sig.symbol);
    final String sigDir = sig.direction.toUpperCase().trim();
    if (sigDir != 'BUY' && sigDir != 'SELL') {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: Text('${sig.symbol} Signal is NEUTRAL / Waiting', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          content: SizedBox(
            width: 400,
            child: Text(
              'Live Price: ₹${sig.ltp.toStringAsFixed(2)}\n${sig.summary}\n\n'
              'There is no clear BUY or SELL signal active right now. Waiting for EMA/VWAP/RSI alignment before executing.',
              style: const TextStyle(fontSize: 12.5, height: 1.4, color: Color(0xFF475569)),
            ),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF047857), foregroundColor: Colors.white),
              child: const Text('OK (Keep Waiting)'),
            ),
          ],
        ),
      );
      return;
    }

    final String side = sigDir;
    int qty = 1;
    final qtyCtrl = TextEditingController(text: '1');

    final proceed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: Row(
            children: [
              const Icon(Icons.radar_rounded, color: Color(0xFF047857)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Signal Details: ${sig.symbol} -> $tradable',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Live Price: ₹${sig.ltp.toStringAsFixed(2)} • Active Strategy Signal: $side', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                      const SizedBox(height: 4),
                      Text(sig.summary, style: const TextStyle(fontSize: 11.5, color: Color(0xFF475569))),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text('Locked Signal Side ($side Only) & Quantity:', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: side == 'BUY' ? const Color(0xFF059669) : const Color(0xFFDC2626),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '$side ONLY',
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: Colors.white),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: TextField(
                        controller: qtyCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: const InputDecoration(labelText: 'Qty', isDense: true, border: OutlineInputBorder()),
                        onChanged: (v) => qty = (int.tryParse(v) ?? 1).clamp(1, 99999),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel (Do Not Order)')),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: side == 'BUY' ? const Color(0xFF059669) : const Color(0xFFDC2626),
                foregroundColor: Colors.white,
              ),
              child: Text(_effectivePaperMode ? 'Paper $side $qty $tradable' : 'Confirm $side $qty $tradable'),
            ),
          ],
        ),
      ),
    );
    qtyCtrl.dispose();
    if (proceed != true || !mounted) return;
    await _executeAutoTradeOrder(
      symbol: tradable,
      side: side,
      qty: qty,
      price: (tradable == 'NIFTYBEES' || tradable == 'BANKBEES') ? 0.0 : sig.ltp,
      strategyName: 'Live Scanner (${sig.symbol})',
    );
  }

  @override
  void dispose() {
    StrategyEngineService.revision.removeListener(_onStrategiesRevisionChanged);
    CopyTradingEngine().removeListener(_onCopyEngineChanged);
    LiveMarketDataService().removeListener(_onLiveMarketQuotesUpdated);
    _livePnlTimer?.cancel();
    _crossDeviceSyncTimer?.cancel();
    _terminalQtyCtrl.dispose();
    _marketplaceSearchCtrl.dispose();
    _tabController.dispose();
    super.dispose();
  }

  // ── Auto Trading: Execute on Master & Replicate to All Child Accounts ──────
  Future<void> _executeAutoTradeOrder({
    required String symbol,
    required String side,
    required int qty,
    required double price,
    String strategyName = 'Auto Trading Direct',
    bool showDialogPopup = true,
  }) async {
    final engine = CopyTradingEngine()..syncWithStorage();
    final String cleanSymbol = _toTradableSymbol(symbol);
    final double resolvedPrice = await _resolveLiveLtp(cleanSymbol, hintPrice: (cleanSymbol == 'NIFTYBEES' || cleanSymbol == 'BANKBEES') ? 0.0 : price);

    if (_effectivePaperMode) {
      final deskId = 'DESK-$cleanSymbol';
      StrategyEngineService.openPaperPosition(
        strategyId: deskId,
        strategyName: strategyName,
        symbol: cleanSymbol,
        side: side,
        qty: qty,
        entryPrice: resolvedPrice,
      );
      if (!mounted) return;
      setState(() => _reloadStrategiesFromStorage());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('🧪 PAPER $side: $qty $cleanSymbol @ ₹${resolvedPrice.toStringAsFixed(2)} saved to Paper Trading.'),
          backgroundColor: const Color(0xFFD97706),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
        ),
      );
      return;
    }

    if (engine.accounts.length <= 1) {
      await engine.fetchServerChildAccountsAndBalances();
    }
    if (!engine.hasConnectedAccount) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No Broker Demat connected. Add your broker account in Parent Children Trading first.'),
          backgroundColor: Color(0xFFD97706),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isExecutingSimulation = true);
    final master = engine.masterAccount;

    CopyExecutionReceipt? receipt;
    String? execErr;
    try {
      receipt = await engine.replicateTrade(
        symbol: cleanSymbol,
        side: side,
        baseQty: qty,
        price: resolvedPrice,
        orderType: 'MARKET',
        productType: _terminalProduct.contains('CNC') ? 'DELIVERY' : (_terminalProduct.contains('NRML') ? 'CARRYFORWARD' : 'INTRADAY'),
        lotSize: 1,
        replicateToChildren: true,
      );
    } catch (e) {
      execErr = e.toString();
      debugPrint('Error replicating auto trade: $e');
    }

    final timeStr = DateFormat('hh:mm:ss a').format(DateTime.now());
    final masterBrokerStr = master.broker != 'NONE' && master.clientId.isNotEmpty
        ? '${master.broker} (${master.clientId})'
        : 'Master Leader Account';

    final filled = receipt != null && receipt.totalAccountsFilled > 0;
    final realOrderId = (receipt != null && receipt.legs.isNotEmpty && receipt.legs.first.orderId.isNotEmpty)
        ? receipt.legs.first.orderId
        : 'FAILED';

    final newLog = ExecutionLog(
      id: 'LOG-${DateTime.now().millisecondsSinceEpoch % 100000}',
      timestamp: timeStr,
      strategyName: strategyName,
      instrument: cleanSymbol,
      action: side,
      quantity: qty,
      price: resolvedPrice,
      broker: masterBrokerStr,
      latencyMs: receipt?.avgLatencyMs.round() ?? 0,
      orderId: realOrderId,
      status: filled ? 'FILLED' : 'REJECTED',
    );

    if (!mounted) return;
    setState(() {
      _isExecutingSimulation = false;
      _executionLogs.insert(0, newLog);
    });
    if (filled) {
      final canonOrderSym = StrategyEngineService.canonicalSymbol(cleanSymbol);
      final matchStrat = _strategies
          .where((st) => st.status == 'RUNNING' && st.dailyCycleState == 'IDLE' &&
              StrategyEngineService.canonicalSymbol(_strategyUnderlying(st)) == canonOrderSym)
          .firstOrNull;
      if (matchStrat != null) {
        StrategyEngineService.markStrategyInTrade(matchStrat.id, symbol: cleanSymbol, side: side, isPaper: _isPaperView);
      }
      StrategyEngineService.ensurePnlMonitorRunning();
      StrategyEngineService.recordLiveOrder(
        strategyId: matchStrat?.id ?? 'DESK-$canonOrderSym',
        strategyName: matchStrat?.name ?? strategyName,
        symbol: cleanSymbol,
        side: side,
        qty: qty,
        price: resolvedPrice,
        status: 'FILLED',
        broker: masterBrokerStr,
        orderId: realOrderId,
      );
    }

    if (receipt != null) {
      if (showDialogPopup) {
        CopyTradeReceiptDialog.show(context, receipt);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('🤖 $strategyName: $side $qty $cleanSymbol — ${receipt.totalAccountsFilled}/${receipt.totalAccountsTargeted} account(s) filled'),
            backgroundColor: filled ? const Color(0xFF059669) : const Color(0xFFDC2626),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } else if (execErr != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Auto Trade Error: $execErr'),
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _simulateStrategySignal(AlgoStrategyModel strategy, {bool showDialogPopup = true, String? overrideSide}) async {
    final bool isPaper = _effectivePaperMode;
    final String today = StrategyEngineService.todayIstDate();
    final persisted = StrategyEngineService.loadSavedStrategies(isPaper: isPaper)
        .where((st) => st.id == strategy.id)
        .firstOrNull;
    final effectiveCycle = persisted?.dailyCycleState ?? strategy.dailyCycleState;
    final effectiveDate = persisted?.lastTradeDate ?? strategy.lastTradeDate;
    if (effectiveDate == today && effectiveCycle != 'IDLE') {
      if (showDialogPopup && mounted) {
        final reason = persisted?.dailyExitReason ?? strategy.dailyExitReason;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              reason.isNotEmpty
                  ? '✓ ${strategy.name}: $reason'
                  : '✓ ${strategy.name}: Already traded once today. It will work again tomorrow automatically.',
            ),
            backgroundColor: const Color(0xFF6B21A8),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
          ),
        );
      }
      return;
    }

    final engine = CopyTradingEngine()..syncWithStorage();
    if (!isPaper) {
      if (engine.accounts.length <= 1) {
        await engine.fetchServerChildAccountsAndBalances();
      }
      if (!engine.hasConnectedAccount) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No Broker Demat connected. Connect a Demat account or turn Paper Mode ON to test.'),
            backgroundColor: Color(0xFFD97706),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
    }

    final String underlying = _strategyUnderlying(strategy);
    final String exch = _resolveStrategyExchange(strategy);
    final String tradableSymbol = exch == 'MCX' ? underlying : _toTradableSymbol(underlying, isPaper: isPaper);
    if (!LiveMarketDataService.isExchangeOpenForSymbol(tradableSymbol, exchange: exch)) {
      if (showDialogPopup && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '⏸ Market Closed (${LiveMarketDataService.marketSessionLabel()}) for $tradableSymbol ($exch). Auto & Paper execution runs only during official trading hours.',
            ),
            backgroundColor: const Color(0xFFD97706),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
          ),
        );
      }
      return;
    }
    final int baseResolvedQty = strategy.qty <= 1
        ? (_defaultQtyForInstrument(strategy.instrument, strategy.capitalRequired, templateId: strategy.id) *
            strategy.lotMultiplier.clamp(1, 25))
        : strategy.qty;
    final int mult = strategy.lotMultiplier.clamp(1, 25);
    final int qty = isPaper && (tradableSymbol == 'NIFTY' || tradableSymbol == 'BANKNIFTY' || tradableSymbol == 'SENSEX')
        ? (tradableSymbol == 'NIFTY' ? 2 * mult : 1 * mult)
        : (baseResolvedQty > 0 ? baseResolvedQty : 1);
    final String prodType = strategy.strategyType.toUpperCase().contains('DELIVERY')
        ? 'DELIVERY'
        : (strategy.strategyType.toUpperCase().contains('CARRY') ? 'CARRYFORWARD' : 'INTRADAY');

    String side = (overrideSide ?? 'NEUTRAL').toUpperCase().trim();
    double progLtp = _strategySignalPrices[strategy.id] ?? 0.0;
    if (side != 'BUY' && side != 'SELL') {
      final displayedDir = _resolveStrategySignalSync(strategy);
      if (displayedDir == 'BUY' || displayedDir == 'SELL') {
        side = displayedDir;
      } else if (strategy.programCode.trim().isNotEmpty) {
        final progRes = await _evaluateStrategyProgramSignal(strategy);
        side = progRes.$1;
        if (progRes.$2 > 0) progLtp = progRes.$2;
      }
    }

    if (side != 'BUY' && side != 'SELL') {
      if (!showDialogPopup || !mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: const Text('Strategy Signal is NEUTRAL / Waiting', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          content: SizedBox(
            width: 400,
            child: Text(
              'No live BUY or SELL signal is active right now for ${strategy.name} ($underlying).\n\n'
              'This strategy only executes its single active rule signal (BUY or SELL). Keep it RUNNING and wait for the next live BUY or SELL trigger.',
              style: const TextStyle(fontSize: 12.5, height: 1.4, color: Color(0xFF475569)),
            ),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF047857), foregroundColor: Colors.white),
              child: const Text('OK (Keep Waiting)'),
            ),
          ],
        ),
      );
      return;
    }

    if (!mounted) return;
    setState(() => _isExecutingSimulation = true);
    final bool sameTradableAndSignalSym = StrategyEngineService.canonicalSymbol(tradableSymbol) ==
        StrategyEngineService.canonicalSymbol(underlying);
    final double livePrice = (sameTradableAndSignalSym && progLtp > 0)
        ? progLtp
        : await _resolveLiveLtp(tradableSymbol);
    if (livePrice <= 0) {
      if (!mounted) return;
      setState(() => _isExecutingSimulation = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Waiting for live price of $tradableSymbol before executing ${strategy.name}.'),
          backgroundColor: const Color(0xFFD97706),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (isPaper) {
      final opened = StrategyEngineService.openPaperPosition(
        strategyId: strategy.id,
        strategyName: strategy.name,
        symbol: tradableSymbol,
        side: side,
        qty: qty,
        entryPrice: livePrice,
      );
      if (!mounted) return;
      setState(() {
        _isExecutingSimulation = false;
        _reloadStrategiesFromStorage();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(opened
              ? '🧪 PAPER $side: $qty $tradableSymbol @ ₹${livePrice.toStringAsFixed(2)} — Monitoring +${strategy.targetPct.toStringAsFixed(1)}% Target / -${strategy.stopLossPct.toStringAsFixed(1)}% SL (1 trade/day).'
              : '✓ ${strategy.name}: Already completed today — tomorrow it will run again.'),
          backgroundColor: opened ? const Color(0xFFD97706) : const Color(0xFF6B21A8),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
        ),
      );
      return;
    }

    // Resolve proper Live derivative contract for Futures/Options/Protected-Hedge strategies
    final instUp = strategy.instrument.toUpperCase();
    String liveExecSym = tradableSymbol;
    String liveExecSide = side;
    String? liveHedgeOptSym;
    double liveExecPrice = livePrice;
    if (!isPaper) {
      final isExplicitFut = instUp.contains('-FUT') || instUp.endsWith(' FUT');
      final isExplicitOpt = instUp.contains('-OPT') ||
          strategy.strategyType.toUpperCase().contains('OPTION');
      if (isExplicitFut) {
        final base = StrategyEngineService.canonicalSymbol(strategy.instrument);
        liveExecSym = '$base-FUT';
      } else if (isExplicitOpt) {
        final base = StrategyEngineService.canonicalSymbol(strategy.instrument);
        final step = base == 'BANKNIFTY' || base == 'SENSEX' ? 100 : 50;
        final atm = (livePrice / step).round() * step;
        // Option Buyers buy CE on BUY signal and buy PE on SELL signal (defined risk!)
        liveExecSym = '$base $atm${side == 'SELL' ? 'PE' : 'CE'}';
        liveExecSide = 'BUY';
        liveExecPrice = 0.0;
      }
      if (strategy.id.endsWith('-HDG')) {
        final base = StrategyEngineService.canonicalSymbol(strategy.instrument);
        final step = base.startsWith('SILVER') ? 1000 : (base.startsWith('GOLD') ? 500 : 50);
        final atm = (livePrice / step).round() * step;
        liveHedgeOptSym = '$base $atm${side == 'SELL' ? 'CE' : 'PE'}';
      }
    }

    final String liveCanon = StrategyEngineService.canonicalSymbol(liveExecSym);
    int brokerBaseQty;
    int brokerLotSize;
    if (exch == 'MCX' ||
        liveCanon.startsWith('GOLD') ||
        liveCanon.startsWith('SILVER') ||
        liveCanon.startsWith('CRUDEOIL') ||
        liveCanon.startsWith('NATGAS') ||
        liveCanon.startsWith('NATURALGAS') ||
        liveCanon.startsWith('COPPER') ||
        liveCanon.startsWith('ZINC')) {
      // SmartAPI MCX expects quantity in exact LOTS (1x = 1 lot), NEVER raw grams/barrels (10/100/250/2500)!
      brokerLotSize = 1;
      brokerBaseQty = mult;
    } else if (liveCanon.startsWith('BANKNIFTY')) {
      brokerLotSize = 30;
      brokerBaseQty = 30 * mult;
    } else if (liveCanon.startsWith('FINNIFTY')) {
      brokerLotSize = 60;
      brokerBaseQty = 60 * mult;
    } else if (liveCanon.startsWith('SENSEX')) {
      brokerLotSize = 20;
      brokerBaseQty = 20 * mult;
    } else if (liveCanon.startsWith('NIFTY') && !liveCanon.startsWith('NIFTYBEES')) {
      brokerLotSize = 65;
      brokerBaseQty = 65 * mult;
    } else {
      brokerLotSize = 1;
      brokerBaseQty = qty > 0 ? qty : 1;
    }
    CopyExecutionReceipt? copyReceipt;
    String? execError;
    try {
      copyReceipt = await engine.replicateTrade(
        symbol: liveExecSym,
        side: liveExecSide,
        baseQty: brokerBaseQty,
        price: liveExecPrice,
        orderType: liveExecSym.endsWith('CE') || liveExecSym.endsWith('PE') ? 'LIMIT' : 'MARKET',
        productType: prodType,
        lotSize: brokerLotSize,
        exchange: exch,
        replicateToChildren: true,
      );
      if (copyReceipt.totalAccountsFilled > 0 && liveHedgeOptSym != null) {
        await engine.replicateTrade(
          symbol: liveHedgeOptSym,
          side: 'BUY',
          baseQty: brokerBaseQty,
          price: 0.0,
          orderType: 'MARKET',
          productType: prodType,
          lotSize: brokerLotSize,
          exchange: exch,
          replicateToChildren: true,
        );
      }
    } catch (e) {
      execError = e.toString();
    }

    final filled = copyReceipt != null && copyReceipt.totalAccountsFilled > 0;
    final firstLeg = (copyReceipt != null && copyReceipt.legs.isNotEmpty) ? copyReceipt.legs.first : null;
    final realOrderId = (firstLeg != null && firstLeg.orderId.isNotEmpty) ? firstLeg.orderId : 'FAILED';

    final timeStr = DateFormat('hh:mm:ss a').format(DateTime.now());
    final newLog = ExecutionLog(
      id: 'LOG-${DateTime.now().millisecondsSinceEpoch % 100000}',
      timestamp: timeStr,
      strategyName: strategy.name,
      instrument: '$liveExecSym (${strategy.id})',
      action: liveExecSide,
      quantity: qty,
      price: livePrice,
      broker: '${engine.masterAccount.broker} (${engine.masterAccount.clientId})',
      latencyMs: copyReceipt?.avgLatencyMs.round() ?? 0,
      orderId: realOrderId,
      status: filled ? 'FILLED' : 'REJECTED',
    );

    final String activeExecSym = liveExecSym.trim().isNotEmpty ? liveExecSym.trim() : tradableSymbol;
    if (!mounted) return;
    setState(() {
      _isExecutingSimulation = false;
      if (filled) {
        strategy.signalsTriggered += 1;
        strategy.dailyCycleState = 'IN_TRADE';
        strategy.lastTradeDate = StrategyEngineService.todayIstDate();
        strategy.activeSymbol = StrategyEngineService.canonicalSymbol(activeExecSym);
        strategy.entrySide = liveExecSide;
      }
      _executionLogs.insert(0, newLog);
    });

    if (filled) {
      StrategyEngineService.markStrategyInTrade(strategy.id, symbol: activeExecSym, side: liveExecSide, isPaper: false);
      StrategyEngineService.recordLiveOrder(
        strategyId: strategy.id,
        strategyName: strategy.name,
        symbol: liveExecSym,
        side: liveExecSide,
        qty: qty,
        price: livePrice,
        status: 'FILLED',
        broker: '${engine.masterAccount.broker} (${engine.masterAccount.clientId})',
        orderId: realOrderId,
      );
    } else if (!showDialogPopup) {
      // Automated order rejected (e.g. insufficient margin/funds) -> pause cleanly instead of spamming broker!
      StrategyEngineService.markStrategyDoneToday(
        strategy.id,
        reason: 'PAUSED (Order Rejected — Check Margin/Funds)',
        alsoPause: true,
      );
    }

    if (copyReceipt != null) {
      if (showDialogPopup) {
        CopyTradeReceiptDialog.show(context, copyReceipt);
      } else {
        final failReason = (!filled && firstLeg != null && firstLeg.message.isNotEmpty)
            ? ' — ${firstLeg.message}'
            : '';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('🤖 Auto-Execute (${strategy.name}): $side $qty $tradableSymbol — ${copyReceipt.totalAccountsFilled}/${copyReceipt.totalAccountsTargeted} filled$failReason'),
            backgroundColor: filled ? const Color(0xFF059669) : const Color(0xFFDC2626),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } else if (execError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Auto-Execute (${strategy.name}) failed: $execError'),
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  // ── Panchayagnam Style Multi-Broker Deployment Modal ──────────────────────────

  void _showDeployModal(MarketplaceTemplate template) {
    final engine = CopyTradingEngine();
    final connected = engine.accounts
        .where((a) => a.isActive)
        .map((a) => '${a.broker} (${a.clientId})')
        .toList();
    String execMode = _isPaperMode ? 'PAPER' : 'BROKER';
    int multiplier = _templateMultipliers[template.id] ?? 1;
    final allBrokerOptions = connected.isNotEmpty
        ? connected
        : [
            'AngelOne',
            'Motilal Oswal',
            'Profitmart',
            'Shoonya',
            'Flattrade',
            'Zerodha Kite',
            'Dhan',
            'Upstox Pro',
          ];
    final selectedBrokers = <String>{allBrokerOptions.first};

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          titlePadding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF059669).withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.rocket_launch_rounded, color: Color(0xFF059669), size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Deploy: ${template.title}',
                      style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      'Panchayagnam Multi-Broker Execution Engine',
                      style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                    ),
                  ],
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Execution Mode Picker
                  const Text('EXECUTION ENVIRONMENT', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF6B7280))),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () => setDlgState(() => execMode = 'PAPER'),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: execMode == 'PAPER' ? const Color(0xFFECFDF5) : Colors.grey.shade50,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: execMode == 'PAPER' ? const Color(0xFF10B981) : Colors.grey.shade300,
                                width: execMode == 'PAPER' ? 1.8 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.shield_outlined, color: execMode == 'PAPER' ? const Color(0xFF059669) : Colors.grey, size: 20),
                                const SizedBox(width: 8),
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Paper Trading (Safe)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: Color(0xFF065F46))),
                                      Text('Virtual capital • Zero risk', style: TextStyle(fontSize: 10.5, color: Color(0xFF047857))),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: InkWell(
                          onTap: () => setDlgState(() => execMode = 'BROKER'),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: execMode == 'BROKER' ? const Color(0xFFEFF6FF) : Colors.grey.shade50,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: execMode == 'BROKER' ? const Color(0xFF10B981) : Colors.grey.shade300,
                                width: execMode == 'BROKER' ? 1.8 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.bolt_rounded, color: execMode == 'BROKER' ? const Color(0xFF059669) : Colors.grey, size: 20),
                                const SizedBox(width: 8),
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Multi-Broker Live', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: Color(0xFF047857))),
                                      Text('Simulated sandbox gate', style: TextStyle(fontSize: 10.5, color: Color(0xFF047857))),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Multi-Broker Selection
                  const Text('SELECT TARGET BROKERS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF6B7280))),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: allBrokerOptions.map((broker) {
                        final isSel = selectedBrokers.contains(broker);
                        return FilterChip(
                          label: Text(broker, style: TextStyle(fontSize: 11.5, fontWeight: isSel ? FontWeight.w700 : FontWeight.w500)),
                          selected: isSel,
                          onSelected: (val) {
                            setDlgState(() {
                              if (val) {
                                selectedBrokers.add(broker);
                              } else {
                                if (selectedBrokers.length > 1) {
                                  selectedBrokers.remove(broker);
                                }
                              }
                            });
                          },
                          selectedColor: const Color(0xFF34D399), // Highlight with color
                          checkmarkColor: const Color(0xFF047857),
                          backgroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                            side: BorderSide(color: isSel ? const Color(0xFF059669) : Colors.grey.shade300, width: isSel ? 1.5 : 1),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Lot Multiplier
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('LOT MULTIPLIER', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF6B7280))),
                            const SizedBox(height: 6),
                            DropdownButtonFormField<int>(
                              value: multiplier,
                              items: const [
                                DropdownMenuItem(value: 1, child: Text('1x (Base Capital)')),
                                DropdownMenuItem(value: 2, child: Text('2x (Double Lots)')),
                                DropdownMenuItem(value: 3, child: Text('3x (Triple Lots)')),
                                DropdownMenuItem(value: 5, child: Text('5x (HNI)')),
                                DropdownMenuItem(value: 10, child: Text('10x (Institutional)')),
                              ],
                              onChanged: (v) => setDlgState(() => multiplier = v!),
                              decoration: InputDecoration(
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Builder(builder: (_) {
                          final bool isMini = StrategyEngineService.isGoldOrSilverMini('${template.instrument} ${template.id} ${template.title}');
                          final double modalSlPct = isMini ? 1.25 : 1.0;
                          final caps = StrategyEngineService.capitalTargets(
                            template.capitalReq,
                            multiplier: multiplier,
                            targetPct: 2.0,
                            stopLossPct: modalSlPct,
                            instrument: template.instrument,
                            strategyId: template.id,
                            strategyName: template.title,
                          );
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('SCALED CAPITAL · +2% / -${modalSlPct.toStringAsFixed(isMini ? 2 : 0)}%', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF6B7280))),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                decoration: BoxDecoration(
                                  color: Colors.grey.shade100,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: Colors.grey.shade300),
                                ),
                                child: Text(
                                  '₹${NumberFormat('#,##,##0').format(caps.capital.round())} • +₹${caps.targetInr.round()} / -₹${caps.slInr.round()}',
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: Color(0xFF111827)),
                                ),
                              ),
                            ],
                          );
                        }),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Summary Notice
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF059669).withOpacity(0.2)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline_rounded, color: Color(0xFF047857), size: 18),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Deploying across ${selectedBrokers.length} broker accounts at ${multiplier}x scale with +2.0% Target & -1.0% Stop Loss based on investment capital.',
                            style: const TextStyle(fontSize: 11.5, color: Color(0xFF064E3B), height: 1.3),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              onPressed: () {
                final int defaultQty = _defaultQtyForTemplate(template) * multiplier;
                final symExch = template.instrument.toUpperCase().contains('CRUDEOIL') ||
                        template.instrument.toUpperCase().contains('GOLD') ||
                        template.instrument.toUpperCase().contains('SILVER') ||
                        template.instrument.toUpperCase().contains('GAS') ||
                        template.instrument.toUpperCase().contains('COPPER') ||
                        template.instrument.toUpperCase().contains('ZINC')
                    ? 'MCX'
                    : 'NSE';
                final bool isMini = StrategyEngineService.isGoldOrSilverMini('${template.instrument} ${template.id} ${template.title}');
                const double tgtPct = 2.0;
                final double slPct = isMini ? 1.25 : 1.0;
                final caps = StrategyEngineService.capitalTargets(
                  template.capitalReq,
                  multiplier: multiplier,
                  targetPct: tgtPct,
                  stopLossPct: slPct,
                  instrument: template.instrument,
                  strategyId: template.id,
                  strategyName: template.title,
                );
                final initialStatus = _autoExecuteArmed ? 'PAUSED' : 'RUNNING';
                final newStrat = AlgoStrategyModel(
                  id: 'USR-${DateTime.now().millisecondsSinceEpoch % 100000}',
                  name: template.title,
                  instrument: template.instrument,
                  timeframe: template.timeframe,
                  strategyType: template.category,
                  indicatorRule: template.indicators,
                  qty: defaultQty,
                  lotMultiplier: multiplier,
                  exchange: symExch,
                  stopLossPct: slPct,
                  targetPct: tgtPct,
                  dailyTargetInr: caps.targetInr,
                  dailyMaxLossInr: caps.slInr,
                  status: initialStatus,
                  deployedBrokers: selectedBrokers.map((b) => '${b.split(' ')[0]} (${multiplier}x)').toList(),
                  todayPnl: 0.0,
                  signalsTriggered: 0,
                  winRate: template.winRate,
                  capitalRequired: template.capitalReq,
                  createdAt: DateFormat('yyyy-MM-dd').format(DateTime.now()),
                );

                StrategyEngineService.saveStrategy(SavedAlgoStrategyRecord(
                  id: newStrat.id,
                  name: newStrat.name,
                  instrument: newStrat.instrument,
                  timeframe: newStrat.timeframe,
                  strategyType: newStrat.strategyType,
                  indicatorRule: newStrat.indicatorRule,
                  qty: newStrat.qty,
                  lotMultiplier: multiplier,
                  exchange: newStrat.exchange,
                  stopLossPct: newStrat.stopLossPct,
                  targetPct: newStrat.targetPct,
                  dailyTargetInr: newStrat.dailyTargetInr,
                  dailyMaxLossInr: newStrat.dailyMaxLossInr,
                  status: newStrat.status,
                  winRate: newStrat.winRate,
                  capitalRequired: newStrat.capitalRequired,
                  createdAt: newStrat.createdAt,
                ), isPaper: _isPaperView);

                setState(() {
                  _reloadStrategiesFromStorage();
                });

                Navigator.of(ctx).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(_isPaperView
                        ? '✓ Deployed "${template.title}" to Paper Trading!'
                        : '✓ Deployed "${template.title}" across ${selectedBrokers.length} brokers!'),
                    backgroundColor: const Color(0xFF059669),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
              icon: const Icon(Icons.check_rounded, size: 18),
              label: const Text('Confirm & Deploy Strategy'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF059669),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Panchayagnam Style Mega Strategy Creator Hub ───────────────────────────────

  void _showPanchayagnamCreateMegaMenu() {
    showDialog(
      context: context,
      barrierColor: Colors.black.withOpacity(0.55),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: Container(
          width: 860,
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.88),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.18),
                blurRadius: 40,
                offset: const Offset(0, 16),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Top Brand Header
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFF1E1B4B), Color(0xFF312E81)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFEF4444), Color(0xFFF97316)],
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.hub_rounded, color: Colors.white, size: 22),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Text(
                                  'PANCHAYAGNAM STRATEGY CREATION HUB',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0x3310B981),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: const Color(0xFF10B981)),
                                  ),
                                  child: const Text('MULTI-BROKER READY', style: TextStyle(color: Color(0xFF34D399), fontSize: 9.5, fontWeight: FontWeight.w800)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Build using AI, visual rule sets, Pine Script, or deploy battle-tested ready-made institutional templates.',
                              style: TextStyle(color: Colors.white.withOpacity(0.8), fontSize: 11.5),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close_rounded, color: Colors.white),
                        tooltip: 'Close Menu',
                      ),
                    ],
                  ),
                ),

                // Scrollable Content
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // BUILD Section
                        const Text(
                          'BUILD',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF6B7280),
                            letterSpacing: 1.0,
                          ),
                        ),
                        const SizedBox(height: 12),
                        GridView.count(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisCount: MediaQuery.of(ctx).size.width < 700 ? 1 : 3,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 10,
                          childAspectRatio: MediaQuery.of(ctx).size.width < 700 ? 4.0 : 2.1,
                          children: [
                            _buildMegaMenuItem(
                              ctx: ctx,
                              icon: Icons.auto_awesome_rounded,
                              iconColor: const Color(0xFF10B981),
                              iconBg: const Color(0xFFECFDF5),
                              title: 'Using AI',
                              description: 'Connect Claude, ChatGPT and other AI tools to generate strategies',
                              onTap: () {
                                Navigator.pop(ctx);
                                _showAiStrategyPromptDialog();
                              },
                            ),
                            _buildMegaMenuItem(
                              ctx: ctx,
                              icon: Icons.dashboard_customize_rounded,
                              iconColor: const Color(0xFF4F46E5),
                              iconBg: const Color(0xFFEEF2FF),
                              title: 'Advanced Strategy Builder',
                              description: 'Full control — sets, legs, indicators and conditions',
                              onTap: () {
                                Navigator.pop(ctx);
                                _showCreateCustomStrategyDialog();
                              },
                            ),
                            _buildMegaMenuItem(
                              ctx: ctx,
                              icon: Icons.auto_fix_high_rounded,
                              iconColor: const Color(0xFF059669),
                              iconBg: const Color(0xFFEFF6FF),
                              title: 'Option Wizard',
                              description: 'Guided option legs, strike offsets and delta hedging',
                              onTap: () {
                                Navigator.pop(ctx);
                                _showOptionWizardDialog();
                              },
                            ),
                            _buildMegaMenuItem(
                              ctx: ctx,
                              icon: Icons.layers_rounded,
                              iconColor: const Color(0xFF059669),
                              iconBg: const Color(0xFFF5F3FF),
                              title: 'Advanced Wizard',
                              description: 'Multi-leg builder with automated entry and exit rules',
                              onTap: () {
                                Navigator.pop(ctx);
                                _showAdvancedWizardDialog();
                              },
                            ),
                            _buildMegaMenuItem(
                              ctx: ctx,
                              icon: Icons.shopping_bag_outlined,
                              iconColor: const Color(0xFFEA580C),
                              iconBg: const Color(0xFFFFF7ED),
                              title: 'StockBag',
                              description: 'A weighted basket of equities replicated to 8 accounts',
                              onTap: () {
                                Navigator.pop(ctx);
                                _showStockBagDialog();
                              },
                            ),
                            _buildMegaMenuItem(
                              ctx: ctx,
                              icon: Icons.code_rounded,
                              iconColor: const Color(0xFF059669),
                              iconBg: const Color(0xFFE0F2FE),
                              title: 'Pine Script Strategy',
                              description: 'Bring a TradingView script & Webhook alert across',
                              onTap: () {
                                Navigator.pop(ctx);
                                _showPineScriptBridgeDialog();
                              },
                            ),
                            _buildMegaMenuItem(
                              ctx: ctx,
                              icon: Icons.flash_on_rounded,
                              iconColor: const Color(0xFFD97706),
                              iconBg: const Color(0xFFFEF3C7),
                              title: 'Scalper',
                              description: 'Buys the dips and sells the rises on one contract',
                              onTap: () {
                                Navigator.pop(ctx);
                                _showScalperDialog();
                              },
                            ),
                            _buildMegaMenuItem(
                              ctx: ctx,
                              icon: Icons.sensors_rounded,
                              iconColor: const Color(0xFF0D9488),
                              iconBg: const Color(0xFFCCFBF1),
                              title: 'Signal Bridge',
                              description: 'Trade by sending Buy / Sell — from a button, link or Excel',
                              onTap: () {
                                Navigator.pop(ctx);
                                _showSignalBridgeDialog();
                              },
                            ),
                            _buildMegaMenuItem(
                              ctx: ctx,
                              icon: Icons.history_rounded,
                              iconColor: const Color(0xFFE11D48),
                              iconBg: const Color(0xFFFFE4E6),
                              title: 'Strategy Simulator',
                              description: 'Replay historical candles & live option chain',
                              onTap: () {
                                Navigator.pop(ctx);
                                _showStrategySimulatorDialog();
                              },
                            ),
                          ],
                        ),

                        const SizedBox(height: 24),

                        // READY-MADE Section
                        const Text(
                          'READY-MADE',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF6B7280),
                            letterSpacing: 1.0,
                          ),
                        ),
                        const SizedBox(height: 12),
                        GridView.count(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisCount: MediaQuery.of(ctx).size.width < 700 ? 1 : 3,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 10,
                          childAspectRatio: MediaQuery.of(ctx).size.width < 700 ? 4.0 : 2.1,
                          children: [
                            _buildMegaMenuItem(
                              ctx: ctx,
                              icon: Icons.shield_outlined,
                              iconColor: const Color(0xFF4F46E5),
                              iconBg: const Color(0xFFEEF2FF),
                              title: 'Pin the Range',
                              description: 'Ready-made NIFTY condor, one click to deploy',
                              onTap: () {
                                Navigator.pop(ctx);
                                _deployReadyMadeStrategy('Pin the Range (Nifty Iron Condor)', 'NIFTY50-OPT', 'Condor Range Harvester', 'Short 20Δ OTM Strangle + 10Δ Wings');
                              },
                            ),
                            _buildMegaMenuItem(
                              ctx: ctx,
                              icon: Icons.trending_up_rounded,
                              iconColor: const Color(0xFF059669),
                              iconBg: const Color(0xFFECFDF5),
                              title: 'Covered Calls',
                              description: 'Screen and write calls on portfolio holdings',
                              onTap: () {
                                Navigator.pop(ctx);
                                _deployReadyMadeStrategy('Covered Calls Income', 'RELIANCE-EQ', 'Synthetic Yield Generation', 'Hold Equity + Sell 15Δ OTM CE Monthly');
                              },
                            ),
                            _buildMegaMenuItem(
                              ctx: ctx,
                              icon: Icons.currency_rupee_rounded,
                              iconColor: const Color(0xFF10B981),
                              iconBg: const Color(0xFFECFDF5),
                              title: 'Cash Secured Puts',
                              description: 'Sell puts on bluechip stocks you would own at discount',
                              onTap: () {
                                Navigator.pop(ctx);
                                _deployReadyMadeStrategy('Cash Secured Puts Discount Entry', 'HDFCBANK-OPT', 'Value Accumulation', 'Sell 20Δ OTM Put at Key Support Level');
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMegaMenuItem({
    required BuildContext ctx,
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required String description,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFF9FAFB),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE5E7EB)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF111827),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    description,
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: Color(0xFF6B7280),
                      height: 1.25,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _deployReadyMadeStrategy(
    String name,
    String instrument,
    String type,
    String rule, {
    String programCode = '',
    int qty = 1,
    String exchange = 'NSE',
    String timeframe = '5m / Live',
    double winRate = 0.0,
  }) {
    final id = 'USR-${DateTime.now().millisecondsSinceEpoch % 100000}';
    final dateStr = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final liveBrokers = CopyTradingEngine().accounts
        .where((a) => a.isActive)
        .map((a) => '${a.broker} (${a.clientId} · ${a.multiplier}x)')
        .toList();
    final bool isMini = StrategyEngineService.isGoldOrSilverMini('$instrument $id $name');
    final bool isOptOrFut = exchange == 'NFO' || exchange == 'BFO' || instrument.toUpperCase().contains('-OPT') || instrument.toUpperCase().contains('-FUT');
    final String capStr = isMini
        ? '₹1,20,000 MIS'
        : (exchange == 'MCX' ? '₹35,000 MIS' : (isOptOrFut ? '₹40,000 MIS' : '₹25,000 MIS'));
    final double effSlPct = isMini ? 1.25 : 1.0;
    const double effTgtPct = 2.0;
    final caps = StrategyEngineService.capitalTargets(
      capStr,
      multiplier: 1,
      targetPct: effTgtPct,
      stopLossPct: effSlPct,
      instrument: instrument,
      strategyId: id,
      strategyName: name,
    );
    final int safeQty = exchange == 'MCX' ? 1 : qty;
    StrategyEngineService.saveStrategy(SavedAlgoStrategyRecord(
      id: id,
      name: name,
      instrument: instrument,
      timeframe: timeframe,
      strategyType: type,
      indicatorRule: '$rule • Target +${effTgtPct.toStringAsFixed(1)}% (+₹${caps.targetInr.round()}) / SL -${effSlPct.toStringAsFixed(isMini ? 2 : 1)}% (-₹${caps.slInr.round()})',
      programCode: programCode,
      qty: safeQty,
      exchange: exchange,
      stopLossPct: effSlPct,
      targetPct: effTgtPct,
      dailyTargetInr: caps.targetInr,
      dailyMaxLossInr: caps.slInr,
      status: _autoExecuteArmed ? 'PAUSED' : 'RUNNING',
      winRate: winRate,
      capitalRequired: capStr,
      createdAt: dateStr,
    ), isPaper: _isPaperView);
    setState(() {
      _reloadStrategiesFromStorage();
      _tabController.animateTo(0);
    });
    _refreshLiveSignals();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text('$name deployed successfully across ${CopyTradingEngine().totalAccountsCount} connected brokers!')),
          ],
        ),
        backgroundColor: const Color(0xFF059669),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showAiStrategyPromptDialog() {
    final promptCtrl = TextEditingController(
      text: 'Buy Reliance on 5m EMA 9/21 crossover with 1.0% SL and 2.5% target',
    );
    bool compiling = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.auto_awesome_rounded, color: Color(0xFF10B981)),
              SizedBox(width: 10),
              Text('Create & Backtest Strategy Using AI', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            ],
          ),
          content: SizedBox(
            width: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Describe your rule (compiles & backtests on real exchange candles):', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF4B5563))),
                const SizedBox(height: 8),
                TextField(
                  controller: promptCtrl,
                  maxLines: 4,
                  decoration: InputDecoration(
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    filled: true,
                    fillColor: const Color(0xFFF9FAFB),
                    hintText: 'e.g. Buy NIFTY 15m EMA 9/21 crossover with 0.8% SL and 2.0% target...',
                  ),
                ),
                const SizedBox(height: 12),
                const Text('Quick Prompts:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF6B7280))),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    'Buy NIFTY 15m RSI 60 Breakout 0.8% SL 2.0% Target',
                    'Sell BANKNIFTY 5m Short Straddle 25% SL',
                    'Buy RELIANCE 5m EMA 9/21 Trend 1.0% SL 2.5% Target',
                    'Buy HDFCBANK 15m VWAP Reversion 1.0% SL 2.0% Target',
                  ].map((p) => InkWell(
                    onTap: () => setDlg(() => promptCtrl.text = p),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(p, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF047857))),
                    ),
                  )).toList(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton.icon(
              onPressed: compiling
                  ? null
                  : () async {
                      final text = promptCtrl.text.trim();
                      if (text.isEmpty) return;
                      setDlg(() => compiling = true);
                      final spec = await StrategyEngineService.compileAndBacktestPrompt(text);
                      if (!mounted) return;
                      Navigator.pop(ctx);
                      _showAiGeneratedStrategyDialog(context, spec);
                    },
              icon: compiling
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.analytics_rounded, size: 16),
              label: Text(compiling ? 'Backtesting Real Candles...' : 'Compile & Backtest Live'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF059669),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showOptionWizardDialog() {
    String underlying = 'NIFTY';
    String strikeMode = 'ATM';
    String strategyStructure = 'Short Straddle (Sell CE + Sell PE)';
    double slPct = 25.0;
    int lots = 1;
    bool loadingChain = true;
    bool executing = false;
    Map<String, dynamic>? chainData;
    String? chainErr;

    Future<void> loadChain(StateSetter setDlg) async {
      setDlg(() {
        loadingChain = true;
        chainErr = null;
      });
      final res = await LiveMarketDataService().fetchOptionChain(underlying, force: true);
      if (!mounted) return;
      setDlg(() {
        loadingChain = false;
        chainData = res;
        if (res == null || res['strikes'] is! List || (res['strikes'] as List).isEmpty) {
          chainErr = 'Live option chain unavailable right now for $underlying.';
        }
      });
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlg) {
          if (loadingChain && chainData == null && chainErr == null) {
            Future.microtask(() => loadChain(setDlg));
          }
          final strikes = (chainData?['strikes'] as List?)?.whereType<Map>().toList() ?? [];
          int atmIdx = strikes.indexWhere((r) => r['isAtm'] == true);
          if (atmIdx < 0 && strikes.isNotEmpty) atmIdx = strikes.length ~/ 2;
          final offset = strikeMode == 'OTM1' ? 1 : (strikeMode == 'OTM2' ? 2 : 0);
          final ceRow = strikes.isNotEmpty ? Map<String, dynamic>.from(strikes[(atmIdx + offset).clamp(0, strikes.length - 1)]) : null;
          final peRow = strikes.isNotEmpty ? Map<String, dynamic>.from(strikes[(atmIdx - offset).clamp(0, strikes.length - 1)]) : null;
          final double spot = (chainData?['spot'] as num?)?.toDouble() ?? 0.0;
          final int lotSize = (chainData?['lotSize'] as num?)?.toInt() ?? (underlying == 'BANKNIFTY' ? 15 : 75);
          final String ceSym = (ceRow?['callSymbol'] ?? '$underlying CE').toString();
          final double ceLtp = (ceRow?['callLtp'] as num?)?.toDouble() ?? 0.0;
          final String peSym = (peRow?['putSymbol'] ?? '$underlying PE').toString();
          final double peLtp = (peRow?['putLtp'] as num?)?.toDouble() ?? 0.0;
          final String legSide = strategyStructure.startsWith('Long') ? 'BUY' : 'SELL';
          final String exch = (chainData?['exchange'] ?? (underlying == 'SENSEX' ? 'BFO' : 'NFO')).toString();

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Row(
              children: [
                Icon(Icons.auto_fix_high_rounded, color: Color(0xFF059669)),
                SizedBox(width: 10),
                Text('Live Option Chain Wizard', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              ],
            ),
            content: SizedBox(
              width: 530,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: underlying,
                          items: const [
                            DropdownMenuItem(value: 'NIFTY', child: Text('NIFTY 50')),
                            DropdownMenuItem(value: 'BANKNIFTY', child: Text('BANK NIFTY')),
                            DropdownMenuItem(value: 'FINNIFTY', child: Text('FIN NIFTY')),
                            DropdownMenuItem(value: 'SENSEX', child: Text('SENSEX')),
                          ],
                          onChanged: (v) {
                            if (v == null) return;
                            underlying = v;
                            chainData = null;
                            loadChain(setDlg);
                          },
                          decoration: InputDecoration(labelText: 'Underlying', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: strikeMode,
                          items: const [
                            DropdownMenuItem(value: 'ATM', child: Text('ATM Strike')),
                            DropdownMenuItem(value: 'OTM1', child: Text('OTM 1 Strike')),
                            DropdownMenuItem(value: 'OTM2', child: Text('OTM 2 Strikes')),
                          ],
                          onChanged: (v) => setDlg(() => strikeMode = v ?? 'ATM'),
                          decoration: InputDecoration(labelText: 'Strike Offset', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: strategyStructure,
                    items: const [
                      DropdownMenuItem(value: 'Short Straddle (Sell CE + Sell PE)', child: Text('Short Straddle (Sell CE + Sell PE)')),
                      DropdownMenuItem(value: 'Short Strangle (Sell OTM CE + Sell OTM PE)', child: Text('Short Strangle (Sell OTM CE + PE)')),
                      DropdownMenuItem(value: 'Long Straddle (Buy CE + Buy PE)', child: Text('Long Straddle (Buy CE + Buy PE)')),
                    ],
                    onChanged: (v) => setDlg(() => strategyStructure = v!),
                    decoration: InputDecoration(labelText: 'Option Structure', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: loadingChain
                        ? const Row(children: [SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)), SizedBox(width: 10), Text('Fetching Live Option Chain & Strikes...')])
                        : (chainErr != null
                            ? Text(chainErr!, style: const TextStyle(color: Color(0xFFDC2626), fontSize: 12))
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('$underlying Spot: ₹${spot.toStringAsFixed(2)} • Lot: $lotSize • Expiry: ${chainData?['expiry'] ?? 'Current'}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: Color(0xFF0F172A))),
                                  const SizedBox(height: 6),
                                  Text('Leg 1 ($legSide): $ceSym  @ ₹${ceLtp.toStringAsFixed(2)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF059669))),
                                  Text('Leg 2 ($legSide): $peSym  @ ₹${peLtp.toStringAsFixed(2)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF2563EB))),
                                  const SizedBox(height: 4),
                                  Text('Combined Straddle/Strangle Premium: ₹${(ceLtp + peLtp).toStringAsFixed(2)} • Qty: ${lots * lotSize} ($lots lot)', style: const TextStyle(fontSize: 11.5, color: Color(0xFF475569))),
                                ],
                              )),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Text('Lots: $lots', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      const SizedBox(width: 10),
                      IconButton(onPressed: () => setDlg(() => lots = (lots - 1).clamp(1, 50)), icon: const Icon(Icons.remove_circle_outline, size: 18)),
                      IconButton(onPressed: () => setDlg(() => lots = (lots + 1).clamp(1, 50)), icon: const Icon(Icons.add_circle_outline, size: 18)),
                      const Spacer(),
                      Text('SL/Leg: ${slPct.toStringAsFixed(0)}%', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    ],
                  ),
                  Slider(
                    value: slPct,
                    min: 10.0,
                    max: 60.0,
                    divisions: 10,
                    activeColor: const Color(0xFF059669),
                    onChanged: (v) => setDlg(() => slPct = v),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              OutlinedButton(
                onPressed: ceRow == null
                    ? null
                    : () {
                        Navigator.pop(ctx);
                        _deployReadyMadeStrategy(
                          'Option Wizard: $strategyStructure',
                          '$underlying-OPT',
                          '$legSide $ceSym + $peSym',
                          'Live Strikes $ceSym (₹$ceLtp) & $peSym (₹$peLtp) • SL ${slPct.toStringAsFixed(0)}%',
                        );
                      },
                child: const Text('Save Strategy'),
              ),
              ElevatedButton.icon(
                onPressed: (ceRow == null || peRow == null || executing)
                    ? null
                    : () async {
                        setDlg(() => executing = true);
                        final engine = CopyTradingEngine()..syncWithStorage();
                        final qty = lots * lotSize;
                        final r1 = await engine.replicateTrade(
                          symbol: ceSym,
                          symbolToken: (ceRow['callToken'] ?? '').toString(),
                          side: legSide,
                          baseQty: qty,
                          price: ceLtp,
                          orderType: 'LIMIT',
                          productType: 'INTRADAY',
                          lotSize: lotSize,
                          exchange: exch,
                        );
                        final r2 = await engine.replicateTrade(
                          symbol: peSym,
                          symbolToken: (peRow['putToken'] ?? '').toString(),
                          side: legSide,
                          baseQty: qty,
                          price: peLtp,
                          orderType: 'LIMIT',
                          productType: 'INTRADAY',
                          lotSize: lotSize,
                          exchange: exch,
                        );
                        _deployReadyMadeStrategy(
                          'Option Wizard: $ceSym + $peSym',
                          '$underlying-OPT',
                          'Live 2-Leg Options ($legSide)',
                          'Executed $ceSym @ ₹$ceLtp + $peSym @ ₹$peLtp',
                        );
                        if (!mounted) return;
                        Navigator.pop(ctx);
                        CopyTradeReceiptDialog.show(context, r2.totalAccountsFilled >= r1.totalAccountsFilled ? r2 : r1);
                      },
                icon: executing
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.rocket_launch_rounded, size: 16),
                label: Text('Execute Both Legs Live (${CopyTradingEngine().totalAccountsCount} Brokers)'),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showPineScriptBridgeDialog() {
    final symCtrl = TextEditingController(text: 'RELIANCE');
    String selectedTf = '5m';
    int qty = 1;
    final codeCtrl = TextEditingController(
      text: '//@version=5\n'
          'strategy("EMA 9/21 Breakout", overlay=true)\n'
          'fast = ta.ema(close, 9)\n'
          'slow = ta.ema(close, 21)\n'
          'if ta.crossover(fast, slow)\n'
          '    strategy.entry("Buy", strategy.long)\n'
          'if ta.crossunder(fast, slow)\n'
          '    strategy.entry("Sell", strategy.short)',
    );
    bool running = false;
    bool executing = false;
    PineExecutionResult? execRes;
    double resolvedLtp = LiveMarketDataService().getQuote('RELIANCE')?.ltp ?? 0.0;

    (String sym, String exch) parseDialogSym() {
      var s = symCtrl.text.trim().toUpperCase().replaceAll(' ', '').replaceAll('-EQ', '');
      if (s.startsWith('MCX:')) s = s.substring(4);
      if (s.startsWith('BSE:')) s = s.substring(4);
      if (s.startsWith('NSE:')) s = s.substring(4);
      if (s.length > 3 && s.endsWith('MCX')) {
        final cand = s.substring(0, s.length - 3);
        if (_mcxUnderlyings.contains(cand)) s = cand;
      }
      if (s.isEmpty) s = 'RELIANCE';
      return (s, _exchangeForSymbol(s));
    }

    Future<void> runPineBacktest(StateSetter setDlg) async {
      final parsed = parseDialogSym();
      final selectedSym = parsed.$1;
      final selectedEx = parsed.$2;
      setDlg(() => running = true);
      final rawCandles = await LiveMarketDataService().fetchCandles(
        symbol: selectedSym,
        exchange: selectedEx,
        timeframe: selectedTf,
        limit: 600,
      );
      final converted = <Map<String, dynamic>>[];
      for (final c in rawCandles) {
        final tsMs = (c['ts'] as num?)?.toInt() ?? 0;
        if (tsMs <= 0) continue;
        converted.add({
          'time': (tsMs ~/ 1000) + 19800,
          'open': (c['open'] as num?)?.toDouble() ?? 0.0,
          'high': (c['high'] as num?)?.toDouble() ?? 0.0,
          'low': (c['low'] as num?)?.toDouble() ?? 0.0,
          'close': (c['close'] as num?)?.toDouble() ?? 0.0,
          'volume': (c['volume'] as num?)?.toInt() ?? 0,
        });
      }
      final q = LiveMarketDataService().getQuote(selectedSym);
      final ltp = (q != null && q.ltp > 0) ? q.ltp : (converted.isNotEmpty ? (converted.last['close'] as num).toDouble() : 0.0);
      final res = PineScriptInterpreter.execute(code: codeCtrl.text, candles: converted, fallbackName: '$selectedSym Pine Strategy');
      if (!mounted) return;
      setDlg(() {
        running = false;
        execRes = res;
        resolvedLtp = ltp;
      });
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlg) {
          final parsed = parseDialogSym();
          final selectedSym = parsed.$1;
          final selectedEx = parsed.$2;
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Row(
              children: [
                Icon(Icons.code_rounded, color: Color(0xFF059669)),
                SizedBox(width: 10),
                Text('Live Pine Script Strategy Runner', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              ],
            ),
            content: SizedBox(
              width: 580,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: symCtrl,
                            onChanged: (_) => setDlg(() {}),
                            decoration: InputDecoration(
                              labelText: 'Instrument (NSE/BSE/MCX e.g. RELIANCE, NIFTY, GOLDM)',
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: selectedTf,
                            items: const ['1m', '5m', '15m', '1h', '1D'].map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                            onChanged: (v) => setDlg(() => selectedTf = v ?? '5m'),
                            decoration: InputDecoration(labelText: 'Timeframe', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 90,
                          child: TextFormField(
                            initialValue: '$qty',
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(labelText: 'Qty', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true),
                            onChanged: (v) => qty = (int.tryParse(v) ?? 1).clamp(1, 5000),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: ['RELIANCE', 'HDFCBANK', 'TCS', 'INFY', 'SBIN', 'NIFTY', 'BANKNIFTY', 'SENSEX', 'GOLDM', 'CRUDEOIL']
                          .map((s) => ActionChip(
                                label: Text(s, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
                                visualDensity: VisualDensity.compact,
                                onPressed: () => setDlg(() {
                                  symCtrl.text = s;
                                  execRes = null;
                                }),
                              ))
                          .toList(),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: codeCtrl,
                      maxLines: 8,
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                      decoration: InputDecoration(
                        labelText: 'Paste Your TradingView Pine Script Strategy (Real Bar-by-Bar Execution)',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    ElevatedButton.icon(
                      onPressed: running ? null : () => runPineBacktest(setDlg),
                      icon: running
                          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.play_arrow_rounded, size: 17),
                      label: Text(running ? 'Running on Live Candles...' : 'Run & Backtest Pine Script Live'),
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
                    ),
                    if (execRes != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFECFDF5),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFA7F3D0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${execRes!.title} • $selectedEx:$selectedSym ($selectedTf) @ ₹${resolvedLtp.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: Color(0xFF065F46))),
                            const SizedBox(height: 4),
                            Text('Result: ${execRes!.summary}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF047857))),
                            const SizedBox(height: 2),
                            Text(
                              'Latest Live Candle Signal: ${execRes!.lastSignal}',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w900,
                                color: execRes!.lastSignal == 'BUY'
                                    ? const Color(0xFF059669)
                                    : (execRes!.lastSignal == 'SELL' ? const Color(0xFFDC2626) : const Color(0xFF475569)),
                              ),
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
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
              OutlinedButton(
                onPressed: () {
                  final rawCode = codeCtrl.text.trim();
                  if (rawCode.isEmpty) return;
                  Navigator.pop(ctx);
                  final inst = selectedEx == 'MCX'
                      ? selectedSym
                      : (selectedSym == 'NIFTY' ? 'NIFTY50-INDEX' : (selectedSym == 'BANKNIFTY' ? 'BANKNIFTY-OPT' : '$selectedSym-EQ'));
                  _deployReadyMadeStrategy(
                    execRes?.title ?? '$selectedSym Pine Script',
                    inst,
                    'Pine Script Live Strategy',
                    rawCode.split('\n').take(3).join(' · '),
                    programCode: rawCode,
                    qty: qty,
                    exchange: selectedEx,
                    timeframe: selectedTf,
                    winRate: execRes?.winRatePct ?? 0.0,
                  );
                },
                child: const Text('Save Strategy'),
              ),
              ElevatedButton.icon(
                onPressed: executing
                    ? null
                    : () async {
                        final engine = CopyTradingEngine()..syncWithStorage();
                        if (!engine.hasConnectedAccount) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Connect at least one Broker Demat account in Account Tools -> Broker Accounts first.'),
                              backgroundColor: Color(0xFFD97706),
                            ),
                          );
                          return;
                        }
                        if (execRes == null) await runPineBacktest(setDlg);
                        final sig = execRes?.lastSignal ?? 'BUY';
                        final side = sig == 'SELL' ? 'SELL' : 'BUY';
                        final tradable = selectedEx == 'MCX' ? selectedSym : _toTradableSymbol(selectedSym);
                        setDlg(() => executing = true);
                        final receipt = await engine.replicateTrade(
                          symbol: tradable,
                          side: side,
                          baseQty: qty,
                          price: resolvedLtp > 0 ? resolvedLtp : await _resolveLiveLtp(tradable),
                          orderType: 'MARKET',
                          productType: 'INTRADAY',
                          lotSize: 1,
                          exchange: selectedEx,
                        );
                        if (!mounted) return;
                        Navigator.pop(ctx);
                        CopyTradeReceiptDialog.show(context, receipt);
                      },
                icon: executing
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.bolt_rounded, size: 16),
                label: Text('Execute ${execRes?.lastSignal == 'SELL' ? 'SELL' : 'BUY'} Signal Live (${CopyTradingEngine().totalAccountsCount} Brokers)'),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showScalperDialog() {
    String symbol = 'RELIANCE';
    int qty = 1;
    bool busy = false;
    final qtyCtrl = TextEditingController(text: '1');

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlg) {
          final q = LiveMarketDataService().getQuote(symbol);
          final ltp = q?.ltp ?? 0.0;
          final pct = q?.changePct ?? 0.0;
          Future<void> scalp(String side) async {
            setDlg(() => busy = true);
            final tradable = _toTradableSymbol(symbol);
            final px = ltp > 0 ? ltp : await _resolveLiveLtp(tradable);
            final engine = CopyTradingEngine()..syncWithStorage();
            final receipt = await engine.replicateTrade(
              symbol: tradable,
              side: side,
              baseQty: qty,
              price: px,
              orderType: 'MARKET',
              productType: 'INTRADAY',
              lotSize: 1,
              exchange: 'NSE',
            );
            if (!mounted) return;
            setDlg(() => busy = false);
            CopyTradeReceiptDialog.show(context, receipt);
          }

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Row(
              children: [
                Icon(Icons.flash_on_rounded, color: Color(0xFFD97706)),
                SizedBox(width: 8),
                Text('1-Click Live Scalper Terminal', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              ],
            ),
            content: SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    value: symbol,
                    items: const ['RELIANCE', 'HDFCBANK', 'SBIN', 'INFY', 'TCS', 'NIFTY', 'BANKNIFTY', 'TATASTEEL']
                        .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                        .toList(),
                    onChanged: (v) => setDlg(() => symbol = v ?? 'RELIANCE'),
                    decoration: InputDecoration(labelText: 'Scalp Instrument', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFE2E8F0))),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Live LTP: ₹${ltp.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                        Text('${pct >= 0 ? '+' : ''}${pct.toStringAsFixed(2)}%', style: TextStyle(fontWeight: FontWeight.w800, color: pct >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626))),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: qtyCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (v) => qty = (int.tryParse(v) ?? 1).clamp(1, 50000),
                    decoration: InputDecoration(labelText: 'Quantity', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: busy ? null : () => scalp('BUY'),
                          icon: const Icon(Icons.trending_up_rounded, size: 17),
                          label: const Text('BUY DIP LIVE', style: TextStyle(fontWeight: FontWeight.w800)),
                          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: busy ? null : () => scalp('SELL'),
                          icon: const Icon(Icons.trending_down_rounded, size: 17),
                          label: const Text('SELL RISE LIVE', style: TextStyle(fontWeight: FontWeight.w800)),
                          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14)),
                        ),
                      ),
                    ],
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
    );
  }

  void _showSignalBridgeDialog() {
    String symbol = 'RELIANCE';
    String side = 'BUY';
    String product = 'INTRADAY';
    int qty = 1;
    bool firing = false;
    final qtyCtrl = TextEditingController(text: '1');

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlg) {
          final endpoint = '${ApiUrls.baseUrl}/pyBrokerApi/order/${side.toLowerCase()}';
          final tradable = _toTradableSymbol(symbol);
          final ltp = LiveMarketDataService().getQuote(symbol)?.ltp ?? 0.0;
          final payloadJson = jsonEncode({
            'symbol': tradable,
            'exchange': 'NSE',
            'quantity': qty,
            'orderType': 'MARKET',
            'productType': product,
          });

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Row(
              children: [
                Icon(Icons.sensors_rounded, color: Color(0xFF0D9488)),
                SizedBox(width: 8),
                Text('Live Signal Bridge & Trigger', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              ],
            ),
            content: SizedBox(
              width: 510,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: symbol,
                          items: const ['RELIANCE', 'HDFCBANK', 'SBIN', 'INFY', 'TCS', 'NIFTY', 'BANKNIFTY', 'TATASTEEL']
                              .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                              .toList(),
                          onChanged: (v) => setDlg(() => symbol = v ?? 'RELIANCE'),
                          decoration: InputDecoration(labelText: 'Target Stock', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: side,
                          items: const [
                            DropdownMenuItem(value: 'BUY', child: Text('BUY')),
                            DropdownMenuItem(value: 'SELL', child: Text('SELL')),
                          ],
                          onChanged: (v) => setDlg(() => side = v ?? 'BUY'),
                          decoration: InputDecoration(labelText: 'Side', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 85,
                        child: TextField(
                          controller: qtyCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          onChanged: (v) => qty = (int.tryParse(v) ?? 1).clamp(1, 50000),
                          decoration: InputDecoration(labelText: 'Qty', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text('Live Backend Endpoint & Payload (for Excel / Webhook / Scripts):', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF475569))),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: const Color(0xFF0F172A), borderRadius: BorderRadius.circular(8)),
                    child: SelectableText(
                      'POST $endpoint\n$payloadJson',
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: Color(0xFF34D399)),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
              ElevatedButton.icon(
                onPressed: firing
                    ? null
                    : () async {
                        setDlg(() => firing = true);
                        final px = ltp > 0 ? ltp : await _resolveLiveLtp(tradable);
                        final engine = CopyTradingEngine()..syncWithStorage();
                        final receipt = await engine.replicateTrade(
                          symbol: tradable,
                          side: side,
                          baseQty: qty,
                          price: px,
                          orderType: 'MARKET',
                          productType: product,
                          lotSize: 1,
                          exchange: 'NSE',
                        );
                        if (!mounted) return;
                        Navigator.pop(ctx);
                        CopyTradeReceiptDialog.show(context, receipt);
                      },
                icon: firing
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.bolt_rounded, size: 16),
                label: Text('Fire $side Signal Live ($tradable · ${CopyTradingEngine().totalAccountsCount} Brokers)'),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0D9488), foregroundColor: Colors.white),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showStockBagDialog() {
    double totalBudget = 50000.0;
    final budgetCtrl = TextEditingController(text: '50000');
    final legs = <Map<String, dynamic>>[
      {'symbol': 'RELIANCE', 'weight': 25.0},
      {'symbol': 'HDFCBANK', 'weight': 25.0},
      {'symbol': 'ICICIBANK', 'weight': 25.0},
      {'symbol': 'INFY', 'weight': 25.0},
    ];
    bool executing = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlg) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.shopping_bag_outlined, color: Color(0xFFEA580C)),
              SizedBox(width: 8),
              Text('Weighted Equity StockBag Basket', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            ],
          ),
          content: SizedBox(
            width: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: budgetCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (v) => setDlg(() => totalBudget = (double.tryParse(v) ?? 50000).clamp(1000, 10000000)),
                  decoration: InputDecoration(
                    labelText: 'Total Basket Capital (₹)',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                for (final leg in legs) ...[
                  Builder(builder: (_) {
                    final sym = leg['symbol'] as String;
                    final wt = (leg['weight'] as num).toDouble();
                    final ltp = LiveMarketDataService().getQuote(sym)?.ltp ?? 0.0;
                    final alloc = totalBudget * (wt / 100.0);
                    final qty = ltp > 0 ? (alloc ~/ ltp).clamp(1, 50000) : 1;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Row(
                        children: [
                          Expanded(child: Text(sym, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13))),
                          Text('${wt.toStringAsFixed(0)}%', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFFEA580C))),
                          const SizedBox(width: 14),
                          Text(ltp > 0 ? 'LTP ₹${ltp.toStringAsFixed(1)}' : 'Live on exec', style: const TextStyle(fontSize: 11.5, color: Color(0xFF475569))),
                          const SizedBox(width: 14),
                          Text('Qty: $qty', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: Color(0xFF059669))),
                        ],
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton.icon(
              onPressed: executing
                  ? null
                  : () async {
                      setDlg(() => executing = true);
                      final engine = CopyTradingEngine()..syncWithStorage();
                      CopyExecutionReceipt? lastReceipt;
                      for (final leg in legs) {
                        final sym = leg['symbol'] as String;
                        final wt = (leg['weight'] as num).toDouble();
                        final px = await _resolveLiveLtp(sym);
                        final alloc = totalBudget * (wt / 100.0);
                        final qty = px > 0 ? (alloc ~/ px).clamp(1, 50000) : 1;
                        lastReceipt = await engine.replicateTrade(
                          symbol: '$sym-EQ',
                          side: 'BUY',
                          baseQty: qty,
                          price: px,
                          orderType: 'MARKET',
                          productType: 'DELIVERY',
                          lotSize: 1,
                          exchange: 'NSE',
                        );
                      }
                      _deployReadyMadeStrategy(
                        'StockBag Basket (₹${totalBudget.toStringAsFixed(0)})',
                        'EQUITY-BASKET',
                        'Weighted Equity Basket',
                        '25% RELIANCE + 25% HDFCBANK + 25% ICICIBANK + 25% INFY',
                      );
                      if (!mounted) return;
                      Navigator.pop(ctx);
                      if (lastReceipt != null) {
                        CopyTradeReceiptDialog.show(context, lastReceipt);
                      }
                    },
              icon: executing
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.rocket_launch_rounded, size: 16),
              label: Text('Execute StockBag Live (${CopyTradingEngine().totalAccountsCount} Brokers)'),
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEA580C), foregroundColor: Colors.white),
            ),
          ],
        ),
      ),
    );
  }

  void _showStrategySimulatorDialog() {
    String symbol = 'NIFTY';
    String timeframe = '15m';
    String rule = 'EMA 9/21 Crossover Breakout';
    bool running = false;
    CompiledStrategySpec? simSpec;
    Map<String, dynamic>? liveOc;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlg) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.history_rounded, color: Color(0xFFE11D48)),
              SizedBox(width: 8),
              Text('Real Candle & Option Chain Strategy Simulator', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
            ],
          ),
          content: SizedBox(
            width: 530,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: symbol,
                        items: const ['NIFTY', 'BANKNIFTY', 'RELIANCE', 'HDFCBANK', 'SBIN', 'TCS'].map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                        onChanged: (v) => setDlg(() => symbol = v ?? 'NIFTY'),
                        decoration: InputDecoration(labelText: 'Instrument', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: timeframe,
                        items: const ['5m', '15m', '1h', '1D'].map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                        onChanged: (v) => setDlg(() => timeframe = v ?? '15m'),
                        decoration: InputDecoration(labelText: 'Timeframe', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: rule,
                  items: const [
                    DropdownMenuItem(value: 'EMA 9/21 Crossover Breakout', child: Text('EMA 9/21 Crossover Breakout')),
                    DropdownMenuItem(value: 'Supertrend (10, 3) Trend Following', child: Text('Supertrend (10, 3) Trend Following')),
                    DropdownMenuItem(value: 'RSI (14) Mean Reversion', child: Text('RSI (14) Mean Reversion')),
                    DropdownMenuItem(value: 'VWAP Session Reclaim', child: Text('VWAP Session Reclaim')),
                  ],
                  onChanged: (v) => setDlg(() => rule = v ?? 'EMA 9/21 Crossover Breakout'),
                  decoration: InputDecoration(labelText: 'Simulation Rule', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: running
                      ? null
                      : () async {
                          setDlg(() => running = true);
                          final spec = await StrategyEngineService.compileAndBacktestPrompt('Buy $symbol $timeframe $rule 1.0% SL 2.2% Target');
                          Map<String, dynamic>? oc;
                          if (symbol == 'NIFTY' || symbol == 'BANKNIFTY') {
                            oc = await LiveMarketDataService().fetchOptionChain(symbol);
                          }
                          if (!mounted) return;
                          setDlg(() {
                            running = false;
                            simSpec = spec;
                            liveOc = oc;
                          });
                        },
                  icon: running
                      ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.play_circle_fill_rounded, size: 17),
                  label: Text(running ? 'Replaying Real Exchange Candles...' : 'Run Historical & Option Chain Replay'),
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFE11D48), foregroundColor: Colors.white),
                ),
                if (simSpec != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFE2E8F0))),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Replay Complete: ${simSpec!.backtest.candlesTested} Exchange Bars (${simSpec!.backtest.dateRange})', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                        const SizedBox(height: 4),
                        Text('Trades: ${simSpec!.backtest.totalTrades} (${simSpec!.backtest.wins} wins) • Win Rate: ${simSpec!.backtest.winRatePct.toStringAsFixed(1)}% • Max DD: -${simSpec!.backtest.maxDrawdownPct.toStringAsFixed(2)}%', style: const TextStyle(fontSize: 12)),
                        Text('Simulated ROI: ${simSpec!.backtest.netReturnPct >= 0 ? '+' : ''}${simSpec!.backtest.netReturnPct.toStringAsFixed(2)}% • Profit Factor: ${simSpec!.backtest.profitFactor.toStringAsFixed(2)}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: simSpec!.backtest.netReturnPct >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626))),
                        if (liveOc != null && liveOc!['strikes'] is List && (liveOc!['strikes'] as List).isNotEmpty) ...[
                          const Divider(height: 12),
                          Text('Live Option Chain ATM (${liveOc!['atm']}): Expiry ${liveOc!['expiry'] ?? 'Current'} • Lot ${liveOc!['lotSize']}', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF2563EB))),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            if (simSpec != null)
              ElevatedButton.icon(
                onPressed: () {
                  final s = simSpec!;
                  Navigator.pop(ctx);
                  _showAiGeneratedStrategyDialog(context, s);
                },
                icon: const Icon(Icons.rocket_launch_rounded, size: 16),
                label: const Text('Deploy Simulated Strategy'),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
              ),
          ],
        ),
      ),
    );
  }

  void _showAdvancedWizardDialog() {
    _showCreateCustomStrategyDialog();
  }

  // ── Custom Strategy Creator Dialog ─────────────────────────────────────────

  void _showCreateCustomStrategyDialog() {
    final nameCtrl = TextEditingController();
    String instrument = 'NIFTY50-INDEX';
    String timeframe = '5m';
    String indicator = 'EMA Crossover (9, 21)';
    double sl = 0.5;
    double target = 1.5;
    bool backtesting = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.psychology_rounded, color: Color(0xFF059669)),
              SizedBox(width: 8),
              Text('Create & Backtest Visual Rule Strategy', style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.w700)),
            ],
          ),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('STRATEGY NAME', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF6B7280))),
                  const SizedBox(height: 6),
                  TextField(
                    controller: nameCtrl,
                    decoration: InputDecoration(
                      hintText: 'e.g. Bank Nifty Morning Breakout',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('INSTRUMENT', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF6B7280))),
                            const SizedBox(height: 6),
                            DropdownButtonFormField<String>(
                              value: instrument,
                              items: const [
                                DropdownMenuItem(value: 'NIFTY50-INDEX', child: Text('NIFTY 50')),
                                DropdownMenuItem(value: 'BANKNIFTY-INDEX', child: Text('BANK NIFTY')),
                                DropdownMenuItem(value: 'RELIANCE-EQ', child: Text('RELIANCE')),
                                DropdownMenuItem(value: 'HDFCBANK-EQ', child: Text('HDFCBANK')),
                                DropdownMenuItem(value: 'TCS-EQ', child: Text('TCS')),
                                DropdownMenuItem(value: 'INFY-EQ', child: Text('INFY')),
                              ],
                              onChanged: (val) => setDlgState(() => instrument = val!),
                              decoration: InputDecoration(
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('TIMEFRAME', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF6B7280))),
                            const SizedBox(height: 6),
                            DropdownButtonFormField<String>(
                              value: timeframe,
                              items: const [
                                DropdownMenuItem(value: '1m', child: Text('1 Minute')),
                                DropdownMenuItem(value: '5m', child: Text('5 Minutes')),
                                DropdownMenuItem(value: '15m', child: Text('15 Minutes')),
                                DropdownMenuItem(value: '1h', child: Text('1 Hour')),
                              ],
                              onChanged: (val) => setDlgState(() => timeframe = val!),
                              decoration: InputDecoration(
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text('ENTRY INDICATOR RULE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF6B7280))),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    value: indicator,
                    items: const [
                      DropdownMenuItem(value: 'EMA Crossover (9, 21)', child: Text('EMA Crossover (Fast 9, Slow 21)')),
                      DropdownMenuItem(value: 'RSI Oversold/Overbought (14)', child: Text('RSI (14) < 30 / > 70')),
                      DropdownMenuItem(value: 'Supertrend (10, 3)', child: Text('Supertrend (10, 3)')),
                      DropdownMenuItem(value: 'VWAP Cross Reversion', child: Text('VWAP Bands Reversion')),
                      DropdownMenuItem(value: 'MACD Signal Cross', child: Text('MACD (12, 26, 9) Signal Cross')),
                    ],
                    onChanged: (val) => setDlgState(() => indicator = val!),
                    decoration: InputDecoration(
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('STOP LOSS (%)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF6B7280))),
                            const SizedBox(height: 6),
                            TextFormField(
                              initialValue: '0.5',
                              keyboardType: TextInputType.number,
                              onChanged: (v) => sl = double.tryParse(v) ?? 0.5,
                              decoration: InputDecoration(
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('TARGET PROFIT (%)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF6B7280))),
                            const SizedBox(height: 6),
                            TextFormField(
                              initialValue: '1.5',
                              keyboardType: TextInputType.number,
                              onChanged: (v) => target = double.tryParse(v) ?? 1.5,
                              decoration: InputDecoration(
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              onPressed: backtesting
                  ? null
                  : () async {
                      final title = nameCtrl.text.trim().isNotEmpty ? nameCtrl.text.trim() : '$instrument $indicator';
                      setDlgState(() => backtesting = true);
                      final spec = await StrategyEngineService.compileAndBacktestPrompt(
                        'Buy $instrument $timeframe $indicator SL $sl% Target $target% Name:$title',
                      );
                      final finalSpec = CompiledStrategySpec(
                        name: title,
                        underlying: spec.underlying,
                        tradableSymbol: spec.tradableSymbol,
                        exchange: spec.exchange,
                        side: spec.side,
                        timeframe: timeframe,
                        ruleSummary: '$indicator · SL $sl% · Target $target%',
                        productType: spec.productType,
                        stopLossPct: sl,
                        targetPct: target,
                        liveLtp: spec.liveLtp,
                        lotSize: spec.lotSize,
                        backtest: spec.backtest,
                      );
                      if (!mounted) return;
                      Navigator.of(ctx).pop();
                      _showAiGeneratedStrategyDialog(this.context, finalSpec);
                    },
              icon: backtesting
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.analytics_rounded, size: 16),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF059669),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              label: Text(backtesting ? 'Backtesting Real Candles...' : 'Backtest & Deploy Live'),
            ),
          ],
        ),
      ),
    );
  }

  // ── Build Method ───────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final engine = CopyTradingEngine();
    final connectedCount = engine.accounts.length;
    final brokerList = engine.accounts.map((a) => a.broker).toSet().toList();
    final brokerStr = brokerList.isNotEmpty ? brokerList.join(', ') : 'AngelOne, Dhan, Zerodha';
    final activeBrokerList = engine.accounts.where((a) => a.isActive).map((a) => '${a.broker} (${a.multiplier}x)').toList();
    final effectiveBrokers = activeBrokerList.isNotEmpty ? activeBrokerList : ['AngelOne (1x)'];
    for (final strat in _strategies) {
      strat.deployedBrokers = effectiveBrokers;
    }

    final double totalPnl = _strategies.fold(0.0, (acc, s) => acc + s.todayPnl);
    final int activeCount = _strategies.where((s) => s.status == 'RUNNING').length;

    return ValueListenableBuilder<bool>(
      valueListenable: ThemeModeService.isDarkModeNotifier,
      builder: (context, isDark, _) {
        final bg = isDark ? const Color(0xFF0B0F19) : const Color(0xFFF9FAFB);
        final cardBg = isDark ? const Color(0xFF111827) : Colors.white;
        final borderCol = isDark ? const Color(0xFF334155) : Colors.grey.shade200;
        final textMain = isDark ? Colors.white : const Color(0xFF111827);
        final textSub = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

        final bool isMobileW = MediaQuery.of(context).size.width < 760;

        return Scaffold(
          backgroundColor: bg,
          body: SingleChildScrollView(
            padding: EdgeInsets.only(bottom: isMobileW ? 72 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
          // ── Panchayagnam Style Institutional Header Banner ──
          Container(
            padding: EdgeInsets.fromLTRB(isMobileW ? 14 : 28, isMobileW ? 14 : 20, isMobileW ? 14 : 28, isMobileW ? 12 : 16),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: EdgeInsets.all(isMobileW ? 8 : 10),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: _isPaperView
                                  ? const [Color(0xFFD97706), Color(0xFFB45309)]
                                  : const [Color(0xFF059669), Color(0xFF4F46E5)],
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            _isPaperView ? Icons.science_rounded : Icons.auto_awesome_rounded,
                            color: Colors.white,
                            size: isMobileW ? 20 : 24,
                          ),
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
                                    _isPaperView ? 'Paper Trading Station' : 'Auto Trading Station',
                                    style: TextStyle(fontSize: isMobileW ? 17 : 20, fontWeight: FontWeight.w800, color: const Color(0xFF111827)),
                                  ),
                                  Chip(
                                    label: Text(
                                      _isPaperView ? 'Virtual ₹0 Risk Lab · Daily P&L' : 'Live Broker Auto Execution',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: _isPaperView ? const Color(0xFFB45309) : const Color(0xFF047857),
                                      ),
                                    ),
                                    backgroundColor: _isPaperView ? const Color(0xFFFEF3C7) : const Color(0xFFECFDF5),
                                    visualDensity: VisualDensity.compact,
                                    padding: EdgeInsets.zero,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _isPaperView
                                    ? 'Same live signals, capital sizing, and 1:2 Target/SL auto-exits as Auto Trading — executed in virtual Paper Sandbox (₹0 risk).'
                                    : 'Multi-broker live algorithmic execution with real-time tick analysis, auto Target/SL exits, and child-account replication.',
                                style: TextStyle(fontSize: isMobileW ? 11.5 : 12.5, color: Colors.grey.shade600),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (isMobileW)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () {
                              if (_isPaperView) {
                                StrategyEngineService.resetAllPaperTradingData();
                                _executionLogs.clear();
                                StrategyEngineService.setAutoExecuteArmed(false, isPaper: true);
                              } else {
                                StrategyEngineService.resetAllLiveTradingData();
                                _executionLogs.clear();
                              }
                              setState(() {
                                _autoExecuteArmed = false;
                                _reloadStrategiesFromStorage();
                              });
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(_isPaperView
                                      ? '🔄 Paper Trading reset to ₹0.00! Observe fresh trades, Targets, and Stop Losses cleanly.'
                                      : '🔄 Live P&L & order history reset to ₹0.00 cleanly.'),
                                  backgroundColor: const Color(0xFF047857),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            },
                            icon: const Icon(Icons.restart_alt_rounded, size: 15),
                            label: Text(_isPaperView ? 'Reset Paper' : 'Reset Live', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFB45309),
                              side: const BorderSide(color: Color(0xFFF59E0B), width: 1.4),
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                          const SizedBox(height: 8),
                          // Single aligned row on mobile so Square All sits cleanly beside Create Strategy
                          Row(
                            children: [
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: _isExecutingSimulation ||
                                          !_strategies.any((s) => s.status == 'RUNNING' && s.dailyCycleState == 'IDLE')
                                      ? null
                                      : () {
                                          final firstReady = _strategies
                                              .where((s) => s.status == 'RUNNING' && s.dailyCycleState == 'IDLE')
                                              .firstOrNull;
                                          if (firstReady != null) {
                                            _simulateStrategySignal(firstReady);
                                          }
                                        },
                                  icon: _isExecutingSimulation
                                      ? const SizedBox(
                                          width: 14,
                                          height: 14,
                                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                        )
                                      : Icon(_isPaperView ? Icons.science_rounded : Icons.bolt_rounded, size: 15),
                                  label: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      _isExecutingSimulation ? 'Running...' : (_isPaperView ? 'Test Top' : 'Execute Top'),
                                      maxLines: 1,
                                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                                    ),
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: _isPaperView ? const Color(0xFFD97706) : const Color(0xFF059669),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: _showPanchayagnamCreateMegaMenu,
                                  icon: const Icon(Icons.add_rounded, size: 15),
                                  label: const FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text('Create Strategy', maxLines: 1, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF059669),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: _isExecutingSimulation
                                      ? null
                                      : () async {
                                          if (_isPaperView) {
                                            await _exitAllWatchTrades();
                                            return;
                                          }
                                          StrategyEngineService.pauseAllRunningStrategies(reason: 'KILL_SWITCH', isPaper: false);
                                          final messenger = ScaffoldMessenger.of(context);
                                          final res = await CopyTradingEngine().emergencySquareOffDetailed();
                                          if (!mounted) return;
                                          setState(() {
                                            _autoExecuteArmed = false;
                                            _reloadStrategiesFromStorage();
                                          });
                                          messenger.showSnackBar(
                                            SnackBar(
                                              content: Text('🚨 SQUARE ALL: ${res.squaredCount}/${res.targetedLegs} positions closed, ${res.cancelledOrdersCount} pending cancelled, all strategies PAUSED.'),
                                              backgroundColor: const Color(0xFF991B1B),
                                              behavior: SnackBarBehavior.floating,
                                            ),
                                          );
                                        },
                                  icon: const Icon(Icons.cancel_rounded, size: 15),
                                  label: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      _isPaperView ? 'Exit All' : 'Square All',
                                      maxLines: 1,
                                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                                    ),
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFFDC2626),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      )
                    else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () {
                            if (_isPaperView) {
                              StrategyEngineService.resetAllPaperTradingData();
                              _executionLogs.clear();
                              StrategyEngineService.setAutoExecuteArmed(false, isPaper: true);
                            } else {
                              StrategyEngineService.resetAllLiveTradingData();
                              _executionLogs.clear();
                            }
                            setState(() {
                              _autoExecuteArmed = false;
                              _reloadStrategiesFromStorage();
                            });
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(_isPaperView
                                    ? '🔄 Paper Trading reset to ₹0.00! Observe fresh trades, Targets, and Stop Losses cleanly.'
                                    : '🔄 Live P&L & order history reset to ₹0.00 cleanly.'),
                                backgroundColor: const Color(0xFF047857),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          },
                          icon: const Icon(Icons.restart_alt_rounded, size: 16),
                          label: Text(_isPaperView ? 'Reset Paper' : 'Reset Live', style: const TextStyle(fontSize: 12)),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFB45309),
                            side: const BorderSide(color: Color(0xFFF59E0B), width: 1.4),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                        ElevatedButton.icon(
                          onPressed: _isExecutingSimulation ||
                                  !_strategies.any((s) => s.status == 'RUNNING' && s.dailyCycleState == 'IDLE')
                              ? null
                              : () {
                                  final firstReady = _strategies
                                      .where((s) => s.status == 'RUNNING' && s.dailyCycleState == 'IDLE')
                                      .firstOrNull;
                                  if (firstReady != null) {
                                    _simulateStrategySignal(firstReady);
                                  }
                                },
                          icon: _isExecutingSimulation
                              ? const SizedBox(
                                  width: 15,
                                  height: 15,
                                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                )
                              : Icon(_isPaperView ? Icons.science_rounded : Icons.bolt_rounded, size: 16),
                          label: Text(
                            _isExecutingSimulation
                                ? 'Executing...'
                                : (_isPaperView ? '🧪 Test Top Signal' : '⚡ Execute Top Signal'),
                            style: const TextStyle(fontSize: 12),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _isPaperView ? const Color(0xFFD97706) : const Color(0xFF059669),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                        ElevatedButton.icon(
                          onPressed: _showPanchayagnamCreateMegaMenu,
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: Text(_isPaperView ? 'Create Paper Strategy' : 'Create Strategy', style: const TextStyle(fontSize: 12)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF059669),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                        ElevatedButton.icon(
                          onPressed: _isExecutingSimulation
                              ? null
                              : () async {
                                  if (_isPaperView) {
                                    await _exitAllWatchTrades();
                                    return;
                                  }
                                  StrategyEngineService.pauseAllRunningStrategies(reason: 'KILL_SWITCH', isPaper: false);
                                  final messenger = ScaffoldMessenger.of(context);
                                  final res = await CopyTradingEngine().emergencySquareOffDetailed();
                                  if (!mounted) return;
                                  setState(() {
                                    _autoExecuteArmed = false;
                                    _reloadStrategiesFromStorage();
                                  });
                                  messenger.showSnackBar(
                                    SnackBar(
                                      content: Text('🚨 SQUARE ALL: ${res.squaredCount}/${res.targetedLegs} positions closed, ${res.cancelledOrdersCount} pending cancelled, all strategies PAUSED.'),
                                      backgroundColor: const Color(0xFF991B1B),
                                      behavior: SnackBarBehavior.floating,
                                      duration: const Duration(seconds: 5),
                                    ),
                                  );
                                },
                          icon: const Icon(Icons.dangerous_rounded, size: 16),
                          label: Text(_isPaperView ? '🧹 Square All Paper' : '🚨 Square All', style: const TextStyle(fontSize: 12)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFDC2626),
                            foregroundColor: Colors.white,
                            padding: EdgeInsets.symmetric(horizontal: isMobileW ? 10 : 14, vertical: isMobileW ? 9 : 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // ── Performance Metrics Strip (2-up grid on mobile, 4-across on desktop) ──
                Builder(builder: (_) {
                  final List<Widget> metricCards;
                  if (_isPaperView) {
                    final dailyList = StrategyEngineService.computePaperDailyPnlBreakdown();
                    final monthlyList = StrategyEngineService.computePeriodPnlBreakdown('MONTHLY', isPaper: true);
                    final yearlyList = StrategyEngineService.computePeriodPnlBreakdown('YEARLY', isPaper: true);
                    final leaderboard = StrategyEngineService.computePaperStrategyLeaderboard();
                    final todayStr = StrategyEngineService.todayIstDate();
                    final todayRow = dailyList.where((d) => d.date == todayStr).firstOrNull;
                    final double todayPaperPnl = todayRow?.netPnl ?? totalPnl;
                    final double monthPaperPnl = monthlyList.isNotEmpty ? monthlyList.first.netPnl : todayPaperPnl;
                    final double yearPaperPnl = yearlyList.isNotEmpty ? yearlyList.first.netPnl : monthPaperPnl;
                    final topLeader = leaderboard.firstOrNull;
                    metricCards = [
                      _buildMetricCard(
                        label: 'DAILY PAPER P&L',
                        value: '${todayPaperPnl >= 0 ? '+' : '-'}₹${NumberFormat('#,##,##0.00').format(todayPaperPnl.abs())}',
                        subtext: 'Realized ${(todayRow?.realizedPnl ?? 0) >= 0 ? '+' : '-'}₹${(todayRow?.realizedPnl ?? 0).abs().toStringAsFixed(0)} • Open ${(todayRow?.unrealizedPnl ?? 0) >= 0 ? '+' : '-'}₹${(todayRow?.unrealizedPnl ?? 0).abs().toStringAsFixed(0)}',
                        color: todayPaperPnl >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626),
                        icon: todayPaperPnl >= 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                      ),
                      _buildMetricCard(
                        label: 'MONTHLY / YEARLY',
                        value: '${monthPaperPnl >= 0 ? '+' : '-'}₹${NumberFormat('#,##,##0').format(monthPaperPnl.abs())} (1M)',
                        subtext: 'Yearly: ${yearPaperPnl >= 0 ? '+' : '-'}₹${NumberFormat('#,##,##0').format(yearPaperPnl.abs())} • ${dailyList.fold<int>(0, (a, b) => a + b.wins)}W/${dailyList.fold<int>(0, (a, b) => a + b.losses)}L',
                        color: yearPaperPnl >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626),
                        icon: Icons.calendar_month_rounded,
                      ),
                      _buildMetricCard(
                        label: 'TOP STRATEGY',
                        value: topLeader != null
                            ? '${topLeader.totalPnl >= 0 ? '+' : '-'}₹${topLeader.totalPnl.abs().toStringAsFixed(0)}'
                            : 'No Trades Yet',
                        subtext: topLeader != null
                            ? '${topLeader.strategyName} (${topLeader.winRatePct.toStringAsFixed(0)}% Win)'
                            : 'Test strategies to rank profit',
                        color: const Color(0xFFD97706),
                        icon: Icons.emoji_events_rounded,
                      ),
                      _buildMetricCard(
                        label: 'PAPER ACTIVE',
                        value: '$activeCount / ${_strategies.length} Run',
                        subtext: '₹10L Sandbox Mode',
                        color: const Color(0xFF047857),
                        icon: Icons.science_rounded,
                      ),
                    ];
                  } else {
                    final kpiLivePos = _liveBrokerPositions.isNotEmpty ? _liveBrokerPositions : _filteredAlgoLivePositions();
                    final liveDailyList = StrategyEngineService.computeLiveDailyPnlBreakdown(kpiLivePos);
                    final liveMonthlyList = StrategyEngineService.computePeriodPnlBreakdown('MONTHLY', isPaper: false, liveBrokerPositions: kpiLivePos);
                    final liveYearlyList = StrategyEngineService.computePeriodPnlBreakdown('YEARLY', isPaper: false, liveBrokerPositions: kpiLivePos);
                    final todayLiveStr = StrategyEngineService.todayIstDate();
                    final todayLiveRow = liveDailyList.where((d) => d.date == todayLiveStr).firstOrNull;
                    final double todayLivePnl = todayLiveRow?.netPnl ?? totalPnl;
                    final double monthLivePnl = liveMonthlyList.isNotEmpty ? liveMonthlyList.first.netPnl : todayLivePnl;
                    final double yearLivePnl = liveYearlyList.isNotEmpty ? liveYearlyList.first.netPnl : monthLivePnl;
                    metricCards = [
                      _buildMetricCard(
                        label: 'DAILY LIVE P&L',
                        value: '${todayLivePnl >= 0 ? '+' : '-'}₹${NumberFormat('#,##,##0.00').format(todayLivePnl.abs())}',
                        subtext: 'Real ${(todayLiveRow?.realizedPnl ?? 0) >= 0 ? '+' : '-'}₹${(todayLiveRow?.realizedPnl ?? 0).abs().toStringAsFixed(0)} • Open ${(todayLiveRow?.unrealizedPnl ?? 0) >= 0 ? '+' : '-'}₹${(todayLiveRow?.unrealizedPnl ?? 0).abs().toStringAsFixed(0)}',
                        color: todayLivePnl >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626),
                        icon: todayLivePnl >= 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                      ),
                      _buildMetricCard(
                        label: 'MONTHLY / YEARLY',
                        value: '${monthLivePnl >= 0 ? '+' : '-'}₹${NumberFormat('#,##,##0').format(monthLivePnl.abs())} (1M)',
                        subtext: 'Yearly: ${yearLivePnl >= 0 ? '+' : '-'}₹${NumberFormat('#,##,##0').format(yearLivePnl.abs())} • ${liveDailyList.fold<int>(0, (a, b) => a + b.wins)}W/${liveDailyList.fold<int>(0, (a, b) => a + b.losses)}L',
                        color: yearLivePnl >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626),
                        icon: Icons.calendar_month_rounded,
                      ),
                      _buildMetricCard(
                        label: 'RUNNING ALGOS',
                        value: '$activeCount / ${_strategies.length} Active',
                        subtext: 'Auto-executing signals',
                        color: const Color(0xFF059669),
                        icon: Icons.play_circle_outline_rounded,
                      ),
                      _buildMetricCard(
                        label: 'CONNECTED BROKERS',
                        value: '$connectedCount Demats Ready',
                        subtext: brokerStr,
                        color: const Color(0xFF059669),
                        icon: Icons.hub_rounded,
                      ),
                    ];
                  }
                  return LayoutBuilder(
                    builder: (context, constraints) {
                      final maxW = constraints.maxWidth;
                      if (maxW >= 820) {
                        return Row(
                          children: [
                            Expanded(child: metricCards[0]),
                            const SizedBox(width: 12),
                            Expanded(child: metricCards[1]),
                            const SizedBox(width: 12),
                            Expanded(child: metricCards[2]),
                            const SizedBox(width: 12),
                            Expanded(child: metricCards[3]),
                          ],
                        );
                      }
                      final halfW = (maxW - 8) / 2;
                      return Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: metricCards.map((c) => SizedBox(width: halfW, child: c)).toList(),
                      );
                    },
                  );
                }),
              ],
            ),
          ),

          // ── Panchayagnam Notice & Quick Guide Strip ──
          Container(
            padding: EdgeInsets.symmetric(horizontal: isMobileW ? 14 : 28, vertical: 8),
            decoration: const BoxDecoration(
              color: Color(0xFFF5F3FF),
              border: Border(bottom: BorderSide(color: Color(0xFFA7F3D0))),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF047857),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text('NOTICE', style: TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isMobileW
                        ? '35+ Brokers Algo Active'
                        : 'Multi-Broker Algo Execution Active across 35+ Brokers.',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF022C22)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                TextButton(
                  onPressed: _showPanchayagnamCreateMegaMenu,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    foregroundColor: const Color(0xFF047857),
                  ),
                  child: const Text('+ Build Strategy', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF047857))),
                ),
              ],
            ),
          ),

          // ── Tabs Header (Highlighted with Color & Black Letters) ──
          Container(
            color: Colors.white,
            padding: EdgeInsets.symmetric(horizontal: isMobileW ? 10 : 24, vertical: 6),
            child: TabBar(
              controller: _tabController,
              onTap: (idx) => setState(() {}),
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: Colors.black, // Sharp Black Letters
              unselectedLabelColor: const Color(0xFF4B5563),
              indicatorSize: TabBarIndicatorSize.tab,
              overlayColor: WidgetStateProperty.all(const Color(0xFFECFDF5)),
              splashBorderRadius: BorderRadius.circular(8),
              indicator: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: const Color(0xFF34D399).withOpacity(0.35), // Vibrant Color Highlight
                border: Border.all(color: const Color(0xFF059669), width: 1.5),
              ),
              indicatorPadding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
              dividerColor: Colors.transparent,
              labelStyle: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: Colors.black),
              unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              tabs: [
                Tab(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.dashboard_customize_rounded, size: 16, color: Colors.black),
                        const SizedBox(width: 8),
                        Text(
                          _isPaperView ? 'Paper Strategies (${_strategies.length})' : 'Deployed Strategies (${_strategies.length})',
                          style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900),
                        ),
                      ],
                    ),
                  ),
                ),
                Tab(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.storefront_rounded, size: 16, color: Colors.black),
                        const SizedBox(width: 8),
                        Text('Strategy Marketplace (${_marketplaceTemplates.length})', style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900)),
                      ],
                    ),
                  ),
                ),
                const Tab(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.emoji_events_rounded, size: 16, color: Colors.black),
                        SizedBox(width: 8),
                        Text('Daily P&L & Profit Ranking', style: TextStyle(color: Colors.black, fontWeight: FontWeight.w900)),
                      ],
                    ),
                  ),
                ),
                Tab(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.receipt_long_rounded, size: 16, color: Colors.black),
                        const SizedBox(width: 8),
                        Text(
                          _isPaperView ? 'Paper Execution Feed (${_executionLogs.length})' : 'Live Execution Feed (${_executionLogs.length})',
                          style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900),
                        ),
                      ],
                    ),
                  ),
                ),
                const Tab(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.tune_rounded, size: 16, color: Colors.black),
                        SizedBox(width: 8),
                        Text('Visual Rule Builder', style: TextStyle(color: Colors.black, fontWeight: FontWeight.w900)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          // ── Active Tab Content (Unified Full-Page Scrolling) ──
          if (_tabController.index == 0) ...[
            _buildDeployedStrategiesTab(),
          ] else if (_tabController.index == 1) ...[
            _buildMarketplaceTab(),
          ] else if (_tabController.index == 2) ...[
            _buildDailyPnlAndLeaderboardTab(),
          ] else if (_tabController.index == 3) ...[
            _buildExecutionFeedTab(),
          ] else ...[
            _buildRuleBuilderTab(),
          ],
        ],
      ),
    ),
  );
      },
    );
  }

  // ── Instant Auto Trading Terminal (Master Buy/Sell + Mirror to Children) ──
  Widget _buildInstantAutoTerminal(bool isDark, Color cardBg, Color borderCol, Color textMain, Color textSub) {
    final engine = CopyTradingEngine();
    final master = engine.masterAccount;
    final childCount = engine.activeFollowersCount;

    final svc = LiveMarketDataService();
    double getLivePrice(String symKey) => svc.getQuote(symKey)?.ltp ?? 0.0;

    final symbols = [
      {'name': 'RELIANCE', 'price': getLivePrice('RELIANCE')},
      {'name': 'HDFCBANK', 'price': getLivePrice('HDFCBANK')},
      {'name': 'INFY', 'price': getLivePrice('INFY')},
      {'name': 'TCS', 'price': getLivePrice('TCS')},
      {'name': 'ICICIBANK', 'price': getLivePrice('ICICIBANK')},
      {'name': 'SBIN', 'price': getLivePrice('SBIN')},
      {'name': 'BHARTIARTL', 'price': getLivePrice('BHARTIARTL')},
      {'name': 'ITC', 'price': getLivePrice('ITC')},
      {'name': 'LT', 'price': getLivePrice('LT')},
      {'name': 'KOTAKBANK', 'price': getLivePrice('KOTAKBANK')},
      {'name': 'AXISBANK', 'price': getLivePrice('AXISBANK')},
      {'name': 'TATAMOTORS', 'price': getLivePrice('TATAMOTORS')},
      {'name': 'MARUTI', 'price': getLivePrice('MARUTI')},
      {'name': 'SUNPHARMA', 'price': getLivePrice('SUNPHARMA')},
      {'name': 'BAJFINANCE', 'price': getLivePrice('BAJFINANCE')},
      {'name': 'TITAN', 'price': getLivePrice('TITAN')},
      {'name': 'NTPC', 'price': getLivePrice('NTPC')},
      {'name': 'ONGC', 'price': getLivePrice('ONGC')},
      {'name': 'POWERGRID', 'price': getLivePrice('POWERGRID')},
      {'name': 'ADANIENT', 'price': getLivePrice('ADANIENT')},
      {'name': 'ADANIPORTS', 'price': getLivePrice('ADANIPORTS')},
      {'name': 'COALINDIA', 'price': getLivePrice('COALINDIA')},
      {'name': 'TATASTEEL', 'price': getLivePrice('TATASTEEL')},
      {'name': 'HCLTECH', 'price': getLivePrice('HCLTECH')},
      {'name': 'WIPRO', 'price': getLivePrice('WIPRO')},
      {'name': 'TECHM', 'price': getLivePrice('TECHM')},
      {'name': 'HINDUNILVR', 'price': getLivePrice('HINDUNILVR')},
      {'name': 'NIFTY 50 (ETF)', 'price': getLivePrice('NIFTY')},
      {'name': 'BANK NIFTY (ETF)', 'price': getLivePrice('BANKNIFTY')},
    ];

    return Container(
      margin: const EdgeInsets.fromLTRB(28, 16, 28, 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF059669).withOpacity(0.4), width: 1.5),
        boxShadow: [
          BoxShadow(color: const Color(0xFF059669).withOpacity(isDark ? 0.2 : 0.08), blurRadius: 14, offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF059669).withOpacity(0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.bolt_rounded, color: Color(0xFF10B981), size: 22),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            _isPaperView ? '🧪 Instant Paper Trading Desk' : '⚡ Instant Auto Trading Desk',
                            style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900, color: textMain),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: _isPaperView ? const Color(0xFFFEF3C7) : const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              _isPaperView ? 'VIRTUAL SANDBOX · ₹0 REAL RISK' : 'MASTER ➔ CHILD AUTO-REPLICATION',
                              style: TextStyle(
                                color: _isPaperView ? const Color(0xFFB45309) : const Color(0xFF065F46),
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _isPaperView
                            ? 'Test instant BUY/SELL paper orders with live market prices & auto Target (%) / SL (%) exit monitoring.'
                            : 'Orders fill first on Master Demat (${master.broker} • ${master.clientId.isEmpty ? 'Active' : master.clientId}), then automatically replicate across all $childCount active Child Demats.',
                        style: TextStyle(fontSize: 11.5, color: textSub),
                      ),
                    ],
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: borderCol),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.speed_rounded, size: 14, color: Color(0xFF10B981)),
                    const SizedBox(width: 6),
                    Text('< 15ms Latency • 100% Replication', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: textSub)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Controls Row: Instrument, Lots, Product, and Action Buttons
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Symbol Selector
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: borderCol),
                ),
                child: DropdownButton<String>(
                  value: symbols.any((s) => s['name'] == _terminalSymbol) ? _terminalSymbol : 'RELIANCE',
                  underline: const SizedBox(),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: textMain),
                  dropdownColor: cardBg,
                  items: symbols.map((s) {
                    final sym = s['name'] as String;
                    final p = s['price'] as double;
                    return DropdownMenuItem<String>(
                      value: sym,
                      child: Text(p > 0 ? '$sym (₹${p.toStringAsFixed(2)})' : '$sym (Syncing...)'),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        _terminalSymbol = val;
                        final match = symbols.firstWhere((e) => e['name'] == val);
                        _terminalPrice = match['price'] as double;
                        _terminalQty = 1;
                        _terminalQtyCtrl.value = const TextEditingValue(
                          text: '1',
                          selection: TextSelection.collapsed(offset: 1),
                        );
                      });
                    }
                  },
                ),
              ),

              // Qty Quick Chips
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: borderCol),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Qty: ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: textSub)),
                    const SizedBox(width: 4),
                    InkWell(
                      onTap: _terminalQty > 1 ? () => _setTerminalQty(_terminalQty - 1) : null,
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: _terminalQty > 1
                              ? (isDark ? const Color(0xFF0F172A) : Colors.white)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: _terminalQty > 1 ? borderCol : borderCol.withOpacity(0.4),
                          ),
                        ),
                        child: Icon(
                          Icons.remove_rounded,
                          size: 16,
                          color: _terminalQty > 1 ? textMain : textSub.withOpacity(0.4),
                        ),
                      ),
                    ),
                    Container(
                      width: 52,
                      height: 28,
                      margin: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0F172A) : Colors.white,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFF059669).withOpacity(0.5)),
                      ),
                      child: TextField(
                        controller: _terminalQtyCtrl,
                        textAlign: TextAlign.center,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: textMain,
                        ),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                        ),
                        onChanged: (val) {
                          final parsed = int.tryParse(val);
                          if (parsed != null && parsed >= 1) {
                            setState(() => _terminalQty = parsed.clamp(1, 99999));
                          }
                        },
                        onSubmitted: (_) => _setTerminalQty(int.tryParse(_terminalQtyCtrl.text) ?? 1),
                      ),
                    ),
                    InkWell(
                      onTap: () => _setTerminalQty(_terminalQty + 1),
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: const Color(0xFF059669),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Icon(
                          Icons.add_rounded,
                          size: 16,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ...[1, 5, 10, 25].map((q) {
                      final isSel = _terminalQty == q;
                      return InkWell(
                        onTap: () => _setTerminalQty(q),
                        borderRadius: BorderRadius.circular(4),
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                          decoration: BoxDecoration(
                            color: isSel ? const Color(0xFF059669).withOpacity(0.16) : Colors.transparent,
                            borderRadius: BorderRadius.circular(4),
                            border: isSel ? Border.all(color: const Color(0xFF059669), width: 0.8) : null,
                          ),
                          child: Text(
                            '$q',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: isSel ? const Color(0xFF059669) : textSub,
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),

              // Product Type
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: borderCol),
                ),
                child: DropdownButton<String>(
                  value: _terminalProduct,
                  underline: const SizedBox(),
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: textMain),
                  dropdownColor: cardBg,
                  items: const [
                    DropdownMenuItem(value: 'MIS (Intraday)', child: Text('MIS (Intraday)')),
                    DropdownMenuItem(value: 'CNC (Delivery)', child: Text('CNC (Delivery)')),
                    DropdownMenuItem(value: 'NRML (Overnight)', child: Text('NRML (Overnight)')),
                  ],
                  onChanged: (val) {
                    if (val != null) setState(() => _terminalProduct = val);
                  },
                ),
              ),

              const SizedBox(width: 8),

              // BUY BUTTON (Master + Child)
              ElevatedButton.icon(
                onPressed: _isExecutingSimulation
                    ? null
                    : () {
                        final match = symbols.firstWhere(
                          (e) => e['name'] == _terminalSymbol,
                          orElse: () => {'name': _terminalSymbol, 'price': _terminalPrice},
                        );
                        final liveLtp = (match['price'] as num?)?.toDouble() ?? _terminalPrice;
                        _executeAutoTradeOrder(
                          symbol: _terminalSymbol,
                          side: 'BUY',
                          qty: _terminalQty,
                          price: liveLtp,
                        );
                      },
                icon: const Icon(Icons.arrow_upward_rounded, size: 16),
                label: Text(
                  _isPaperView ? '🧪 PAPER BUY ($_terminalQty)' : '🟢 AUTO BUY ($_terminalQty)',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, letterSpacing: 0.3),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF059669),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  elevation: 2,
                ),
              ),

              // SELL BUTTON (Master + Child)
              ElevatedButton.icon(
                onPressed: _isExecutingSimulation
                    ? null
                    : () {
                        final match = symbols.firstWhere(
                          (e) => e['name'] == _terminalSymbol,
                          orElse: () => {'name': _terminalSymbol, 'price': _terminalPrice},
                        );
                        final liveLtp = (match['price'] as num?)?.toDouble() ?? _terminalPrice;
                        _executeAutoTradeOrder(
                          symbol: _terminalSymbol,
                          side: 'SELL',
                          qty: _terminalQty,
                          price: liveLtp,
                        );
                      },
                icon: const Icon(Icons.arrow_downward_rounded, size: 16),
                label: Text(
                  _isPaperView ? '🧪 PAPER SELL ($_terminalQty)' : '🔴 AUTO SELL ($_terminalQty)',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, letterSpacing: 0.3),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  elevation: 2,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }


  // ── Metric Card ────────────────────────────────────────────────────────────

  Widget _buildMetricCard({
    required String label,
    required String value,
    required String subtext,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: Color(0xFF6B7280), letterSpacing: 0.4)),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(value, maxLines: 1, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: color)),
                ),
                Text(subtext, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: Colors.grey.shade500)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Tab 1: Deployed Strategies (Panchayagnam / Panchayagnam Style) ──────────

  bool _isTargetHitStrategy(AlgoStrategyModel s) {
    if (s.dailyCycleState != 'DONE_TODAY') return false;
    final r = s.dailyExitReason.toUpperCase();
    if (r.contains('STOP LOSS') || r.contains('SL HIT') || s.todayPnl < 0) return false;
    return s.todayPnl > 0 || r.contains('TARGET') || r.contains('PROFIT-LOCK');
  }

  bool _isSlHitStrategy(AlgoStrategyModel s) {
    if (s.dailyCycleState != 'DONE_TODAY') return false;
    if (_isTargetHitStrategy(s)) return false;
    final r = s.dailyExitReason.toUpperCase();
    return s.todayPnl < 0 || r.contains('STOP LOSS') || r.contains('SL HIT');
  }

  double _effectiveCompletedPnl(AlgoStrategyModel s) {
    final bool isSl = _isSlHitStrategy(s);
    if (isSl && s.todayPnl >= 0) {
      final m = RegExp(r'-\s*₹\s*([0-9][0-9,]*(?:\.[0-9]+)?)').firstMatch(s.dailyExitReason);
      final parsed = m != null ? double.tryParse((m.group(1) ?? '').replaceAll(',', '')) : null;
      return -(parsed != null && parsed > 0 ? parsed : (s.dailyMaxLossInr > 0 ? s.dailyMaxLossInr : 750.0));
    }
    if (s.todayPnl.abs() >= 0.01) return s.todayPnl;
    // Check recorded executed orders for this strategy today if cached strategy field is still 0.0
    final today = StrategyEngineService.todayIstDate();
    final orders = _isPaperView ? StrategyEngineService.loadPaperOrders() : StrategyEngineService.loadLiveOrders();
    final double orderSum = orders
        .where((o) =>
            (o['date'] ?? '').toString() == today &&
            (o['strategyId'] ?? '').toString() == s.id &&
            (o['status'] ?? '').toString().toUpperCase().contains('EXIT'))
        .fold<double>(0.0, (acc, o) => acc + ((o['pnl'] as num?)?.toDouble() ?? 0.0));
    if (orderSum.abs() >= 0.01) return orderSum;
    final m = RegExp(r'([+-])\s*₹\s*([0-9][0-9,]*(?:\.[0-9]+)?)').firstMatch(s.dailyExitReason);
    if (m != null) {
      final parsed = double.tryParse((m.group(2) ?? '').replaceAll(',', ''));
      if (parsed != null && parsed > 0) {
        return m.group(1) == '-' ? -parsed : parsed;
      }
    }
    return s.todayPnl;
  }

  Widget _buildTargetAndSlCompletedBoard() {
    if (_activeFilter == 'RUNNING' || _activeFilter == 'PAUSED') {
      return const SizedBox.shrink();
    }
    final completedToday = _strategies
        .where((s) => s.dailyCycleState == 'DONE_TODAY')
        .toList();
    final bool showEmptyNotice = _activeFilter == 'TARGET HIT' ||
        _activeFilter == 'SL HIT' ||
        _activeFilter == 'EXITED TODAY';
    if (completedToday.isEmpty && !showEmptyNotice) {
      return const SizedBox.shrink();
    }

    final targets = completedToday.where(_isTargetHitStrategy).toList();
    final stops = completedToday.where(_isSlHitStrategy).toList();
    final List<AlgoStrategyModel> visibleRows = switch (_activeFilter) {
      'TARGET HIT' => targets,
      'SL HIT' => stops,
      _ => completedToday,
    };
    if (visibleRows.isEmpty && !showEmptyNotice) {
      return const SizedBox.shrink();
    }
    final double totalClosedPnl =
        visibleRows.fold<double>(0.0, (acc, s) => acc + _effectiveCompletedPnl(s));
    final isMobileW = MediaQuery.sizeOf(context).width < 760;

    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: EdgeInsets.all(isMobileW ? 12 : 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEDE9FE),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.flag_circle_rounded, color: Color(0xFF6D28D9), size: 18),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Target Reached & Stop Loss Hit Today (${completedToday.length})',
                        style: TextStyle(
                          fontSize: isMobileW ? 13.5 : 15,
                          fontWeight: FontWeight.w900,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                      const Text(
                        'Auto-exited strategies locked for today — resume automatically tomorrow morning.',
                        style: TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFA7F3D0)),
                    ),
                    child: Text(
                      '🎯 Target Hit: ${targets.length}',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF047857)),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFFECACA)),
                    ),
                    child: Text(
                      '🛑 Stop Loss Hit: ${stops.length}',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFFDC2626)),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: totalClosedPnl >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Closed Net: ${totalClosedPnl >= 0 ? '+' : '-'}₹${NumberFormat('#,##,##0.00').format(totalClosedPnl.abs())}',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (visibleRows.isEmpty) ...[
            const SizedBox(height: 12),
            Text(
              _activeFilter == 'TARGET HIT'
                  ? 'No strategies have reached Target yet today.'
                  : (_activeFilter == 'SL HIT'
                      ? 'No strategies have hit Stop Loss yet today.'
                      : 'No strategies have reached Target or Stop Loss yet today. Active trades appear in the Watch box until Target (+2%) or Stop Loss (-1%) triggers.'),
              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
            ),
          ] else ...[
            const SizedBox(height: 12),
            ...visibleRows.map((s) {
              final bool isTgt = _isTargetHitStrategy(s);
              final bool isSl = _isSlHitStrategy(s);
              final Color badgeBg = isTgt
                  ? const Color(0xFF059669)
                  : (isSl ? const Color(0xFFDC2626) : const Color(0xFF475569));
              final String badgeTxt = isTgt
                  ? '🎯 TARGET REACHED'
                  : (isSl ? '🛑 STOP LOSS HIT' : '✓ MANUAL / CLOSED');
              final Color rowBg = isTgt
                  ? const Color(0xFFF0FDF4)
                  : (isSl ? const Color(0xFFFEF2F2) : const Color(0xFFF8FAFC));
              final Color borderCol = isTgt
                  ? const Color(0xFFBBF7D0)
                  : (isSl ? const Color(0xFFFECACA) : const Color(0xFFE2E8F0));
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: EdgeInsets.all(isMobileW ? 10 : 12),
                decoration: BoxDecoration(
                  color: rowBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: borderCol),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                decoration: BoxDecoration(
                                  color: badgeBg,
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  badgeTxt,
                                  style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Colors.white),
                                ),
                              ),
                              Text(
                                s.name,
                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                              ),
                              Text(
                                '• ${s.activeSymbol.isNotEmpty ? s.activeSymbol : s.instrument}',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF475569)),
                              ),
                              Text(
                                '• Cap Rule: +${s.targetPct.toStringAsFixed(1)}% (+₹${s.dailyTargetInr.round()}) / -${s.stopLossPct.toStringAsFixed(1)}% (-₹${s.dailyMaxLossInr.round()})',
                                style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF64748B)),
                              ),
                            ],
                          ),
                          if (s.dailyExitReason.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              s.dailyExitReason,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: isTgt ? const Color(0xFF065F46) : (isSl ? const Color(0xFF991B1B) : const Color(0xFF475569)),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Builder(builder: (_) {
                          final double dispPnl = _effectiveCompletedPnl(s);
                          return Text(
                            '${dispPnl >= 0 ? '+' : '-'}₹${NumberFormat('#,##,##0.00').format(dispPnl.abs())}',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w900,
                              color: dispPnl >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626),
                            ),
                          );
                        }),
                        const Text(
                          'Next day ready',
                          style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: Color(0xFF6B21A8)),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _buildDeployedStrategiesTab() {
    final int targetHitCount = _strategies.where(_isTargetHitStrategy).length;
    final int slHitCount = _strategies.where(_isSlHitStrategy).length;
    final int exitedCount = _strategies.where((s) => s.dailyCycleState == 'DONE_TODAY').length;
    final filtered = switch (_activeFilter) {
      'ALL' => _strategies,
      'TARGET HIT' => _strategies.where(_isTargetHitStrategy).toList(),
      'SL HIT' => _strategies.where(_isSlHitStrategy).toList(),
      'EXITED TODAY' => _strategies.where((s) => s.dailyCycleState == 'DONE_TODAY').toList(),
      _ => _strategies.where((s) => s.status == _activeFilter).toList(),
    };
    final isMobileW = MediaQuery.of(context).size.width < 760;

    return Padding(
      padding: EdgeInsets.all(isMobileW ? 14 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Filter Chips + Highlighted Execution Controls Bar
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: isMobileW ? 12 : 16,
              vertical: isMobileW ? 10 : 12,
            ),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 10,
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      ('ALL', 'ALL (${_strategies.length})', const Color(0xFF059669)),
                      ('RUNNING', 'RUNNING (${_strategies.where((s) => s.status == 'RUNNING').length})', const Color(0xFF059669)),
                      ('PAUSED', 'PAUSED (${_strategies.where((s) => s.status == 'PAUSED').length})', const Color(0xFF475569)),
                      ('TARGET HIT', '🎯 TARGET HIT ($targetHitCount)', const Color(0xFF059669)),
                      ('SL HIT', '🛑 SL HIT ($slHitCount)', const Color(0xFFDC2626)),
                      ('EXITED TODAY', 'EXITED TODAY ($exitedCount)', const Color(0xFF6D28D9)),
                    ].map((item) {
                      final f = item.$1;
                      final label = item.$2;
                      final activeCol = item.$3;
                      final isSel = _activeFilter == f;
                      return InkWell(
                        onTap: () => setState(() => _activeFilter = f),
                        borderRadius: BorderRadius.circular(8),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          decoration: BoxDecoration(
                            color: isSel ? activeCol : Colors.transparent,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: isSel ? Colors.white : const Color(0xFF475569),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    InkWell(
                      onTap: () {
                        if (_autoExecuteArmed) {
                          StrategyEngineService.setAutoExecuteArmed(false, isPaper: _isPaperView);
                          setState(() => _autoExecuteArmed = false);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(_isPaperView
                                  ? 'Paper Auto-Execute Loop paused (Manual Paper mode).'
                                  : 'Auto-Execute Loop paused (Manual mode).'),
                              backgroundColor: const Color(0xFF475569),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        } else {
                          _confirmArmAutoExecute();
                        }
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                        decoration: BoxDecoration(
                          gradient: _autoExecuteArmed
                              ? LinearGradient(
                                  colors: _isPaperView
                                      ? const [Color(0xFFD97706), Color(0xFFB45309)]
                                      : const [Color(0xFF059669), Color(0xFF047857)],
                                )
                              : const LinearGradient(
                                  colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                                ),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _autoExecuteArmed
                                ? (_isPaperView ? const Color(0xFFFBBF24) : const Color(0xFF34D399))
                                : const Color(0xFF334155),
                            width: 1.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: (_autoExecuteArmed
                                      ? const Color(0xFF059669)
                                      : const Color(0xFF0F172A))
                                  .withValues(alpha: 0.18),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: _autoExecuteArmed
                                    ? const Color(0xFF6EE7B7)
                                    : const Color(0xFF94A3B8),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              _autoExecuteArmed ? Icons.bolt_rounded : Icons.power_settings_new_rounded,
                              size: 16,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _autoExecuteArmed
                                  ? (_isPaperView
                                      ? 'Paper Auto: ON (${_strategies.where((s) => s.status == "RUNNING").length} Run)'
                                      : 'Auto Execution: ON (${_strategies.where((s) => s.status == "RUNNING").length} Active)')
                                  : (_isPaperView ? 'Paper Auto Execution: OFF' : 'Auto Execution: OFF'),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: _isScanningSignals ? null : _refreshLiveSignals,
                      icon: _isScanningSignals
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF047857)),
                            )
                          : const Icon(Icons.sync_rounded, size: 16),
                      label: Text(
                        _isScanningSignals ? 'Refreshing Live...' : 'Refresh Live Data',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFECFDF5),
                        foregroundColor: const Color(0xFF047857),
                        disabledBackgroundColor: const Color(0xFFF1F5F9),
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: const BorderSide(color: Color(0xFF10B981), width: 1.3),
                        ),
                      ),
                    ),
                    if (!_isPaperView)
                      OutlinedButton.icon(
                        onPressed: () {
                          StrategyEngineService.resetAllLiveTradingData();
                          _executionLogs.clear();
                          setState(() {
                            _autoExecuteArmed = false;
                            _reloadStrategiesFromStorage();
                          });
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('🔄 Live P&L & Execution Feed reset to ₹0.00 cleanly.'),
                              backgroundColor: Color(0xFF047857),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        },
                        icon: const Icon(Icons.restart_alt_rounded, size: 15),
                        label: const Text('Reset Live', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFB45309),
                          side: const BorderSide(color: Color(0xFFF59E0B), width: 1.3),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (_activeFilter == 'ALL' || _activeFilter == 'RUNNING')
            _buildActiveTradesWatchPanel(),
          _buildTargetAndSlCompletedBoard(),
          const SizedBox(height: 18),

          // Strategy Cards Grid (strictly user-deployed strategies)
          if (filtered.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Column(
                children: [
                  Icon(Icons.layers_clear_outlined, size: 38, color: Colors.grey.shade400),
                  const SizedBox(height: 10),
                  Text(
                    _strategies.isEmpty
                        ? 'No Deployed Strategies'
                        : 'No $_activeFilter Strategies',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF111827)),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Only strategies you explicitly deploy appear here. Deleted strategies stay removed and paused strategies stay paused.',
                    style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    children: [
                      ElevatedButton.icon(
                        onPressed: () => _tabController.animateTo(1),
                        icon: const Icon(Icons.storefront_rounded, size: 16),
                        label: const Text('Browse Strategy Marketplace'),
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
                      ),
                      OutlinedButton.icon(
                        onPressed: _showPanchayagnamCreateMegaMenu,
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: const Text('Create Strategy'),
                      ),
                    ],
                  ),
                ],
              ),
            )
          else
            Container(
              padding: EdgeInsets.all(isMobileW ? 12 : 16),
              decoration: BoxDecoration(
                color: const Color(0xFF064E3B),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF047857), width: 1.5),
              ),
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: filtered.length,
                separatorBuilder: (_, __) => const SizedBox(height: 16),
                itemBuilder: (ctx, idx) {
                  final s = filtered[idx];
                  return _buildPanchayagnamStrategyCard(s);
                },
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _showEditPercentLimitsDialog(AlgoStrategyModel s) async {
    final targetCtrl = TextEditingController(text: s.targetPct.toStringAsFixed(2));
    final lossCtrl = TextEditingController(text: s.stopLossPct.toStringAsFixed(2));
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text('Target & Stop Loss (%)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        content: SizedBox(
          width: 390,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Strategy executes once per trading day. As soon as live % move hits either Target (%) or Stop Loss (%), it exits automatically and resumes tomorrow.',
                style: TextStyle(fontSize: 12, color: Color(0xFF475569)),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: targetCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Target Profit (%) — Auto Exit',
                  suffixText: '%',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: lossCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Max Stop Loss (%) — Auto Stop Exit',
                  suffixText: '%',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
            child: const Text('Save % Limits'),
          ),
        ],
      ),
    );
    if (saved == true && mounted) {
      final newTgtPct = (double.tryParse(targetCtrl.text.trim()) ?? s.targetPct).clamp(0.1, 25.0);
      final newSlPct = (double.tryParse(lossCtrl.text.trim()) ?? s.stopLossPct).clamp(0.1, 25.0);
      StrategyEngineService.updatePercentLimits(s.id, newTgtPct, newSlPct, isPaper: _isPaperView);
      setState(() {
        s.targetPct = newTgtPct;
        s.stopLossPct = newSlPct;
      });
    }
    targetCtrl.dispose();
    lossCtrl.dispose();
  }

  List<Map<String, dynamic>> _filteredAlgoLivePositions() {
    if (_isPaperView) return const <Map<String, dynamic>>[];
    final today = StrategyEngineService.todayIstDate();
    final activeStrategies = _strategies.where((s) => s.dailyCycleState != 'DONE_TODAY').toList();
    final activeIds = {for (final s in activeStrategies) s.id};
    final doneSyms = <String>{
      for (final s in _strategies)
        if (s.dailyCycleState == 'DONE_TODAY') ...[
          StrategyEngineService.canonicalSymbol(s.activeSymbol.isNotEmpty ? s.activeSymbol : s.instrument),
          StrategyEngineService.canonicalSymbol(_toTradableSymbol(_strategyUnderlying(s))),
        ],
    }..removeWhere((e) => e.isEmpty);
    final algoSyms = <String>{
      for (final s in activeStrategies) ...[
        StrategyEngineService.canonicalSymbol(s.activeSymbol.isNotEmpty ? s.activeSymbol : s.instrument),
        StrategyEngineService.canonicalSymbol(_toTradableSymbol(_strategyUnderlying(s))),
      ],
      for (final lo in StrategyEngineService.loadLiveOrders())
        if ((lo['date'] ?? '').toString() == today &&
            !(lo['status'] ?? '').toString().toUpperCase().contains('REJECT') &&
            !(lo['status'] ?? '').toString().toUpperCase().contains('EXIT') &&
            activeIds.contains((lo['strategyId'] ?? '').toString()))
          StrategyEngineService.canonicalSymbol((lo['symbol'] ?? '').toString()),
    }..removeWhere((e) => e.isEmpty);
    return _liveBrokerPositions
        .where((g) {
          final c = (g['canon'] ?? '').toString();
          bool symMatches(String a) =>
              c == a ||
              (c.startsWith(a) &&
                  c.length > a.length &&
                  RegExp(r'^\d').hasMatch(c.substring(a.length)));
          final isAlgoSym = algoSyms.any(symMatches);
          final hasActive = activeStrategies.any((s) {
            final s1 = StrategyEngineService.canonicalSymbol(s.activeSymbol.isNotEmpty ? s.activeSymbol : s.instrument);
            final s2 = StrategyEngineService.canonicalSymbol(_toTradableSymbol(_strategyUnderlying(s)));
            return symMatches(s1) || symMatches(s2);
          });
          final isDoneOnly = !hasActive && doneSyms.any(symMatches);
          return isAlgoSym && !isDoneOnly;
        })
        .toList();
  }

  Widget _buildActiveTradesWatchPanel() {
    final papers = _isPaperView ? StrategyEngineService.loadPaperPositions() : const <Map<String, dynamic>>[];
    final liveGroups = !_isPaperView ? _liveBrokerPositions : const <Map<String, dynamic>>[];
    final hasLive = liveGroups.isNotEmpty;
    final hasPaper = papers.isNotEmpty;
    if (!hasLive && !hasPaper) return const SizedBox.shrink();

    double totalWatchPnl = 0.0;
    for (final p in papers) {
      final canon = StrategyEngineService.canonicalSymbol((p['symbol'] ?? '').toString());
      final q = LiveMarketDataService().getQuote(canon);
      final entry = (p['entryPrice'] as num?)?.toDouble() ?? 0.0;
      final prevLtp = (p['ltp'] as num?)?.toDouble() ?? entry;
      double ltp = (q != null && q.ltp > 0) ? q.ltp : prevLtp;
      if (StrategyEngineService.isAnomalousQuote(canon, ltp, entry, prevLtp: prevLtp)) {
        ltp = prevLtp;
      }
      final qty = (p['qty'] as num?)?.toInt() ?? 1;
      final isBuy = (p['side'] ?? 'BUY').toString().toUpperCase() == 'BUY';
      final pnl = (ltp > 0 && entry > 0) ? ((isBuy ? (ltp - entry) : (entry - ltp)) * qty) : ((p['pnl'] as num?)?.toDouble() ?? 0.0);
      totalWatchPnl += pnl;
    }
    for (final g in liveGroups) {
      final brokerPnl = (g['livePnl'] as num?)?.toDouble() ?? 0.0;
      final bool hasBrokerPnl = g['hasBrokerPnl'] == true;
      if (hasBrokerPnl || brokerPnl != 0.0) {
        totalWatchPnl += brokerPnl;
      } else {
        final canon = (g['canon'] ?? '').toString();
        final q = LiveMarketDataService().getQuote(canon);
        final avg = (g['avgPrice'] as num?)?.toDouble() ?? 0.0;
        final totalQty = (g['totalQty'] as num?)?.toInt() ?? 0;
        final prevLtp = (g['ltp'] as num?)?.toDouble() ?? avg;
        double ltp = prevLtp > 0 ? prevLtp : ((q != null && q.ltp > 0) ? q.ltp : avg);
        if (StrategyEngineService.isAnomalousQuote(canon, ltp, avg, prevLtp: prevLtp)) {
          ltp = prevLtp;
        }
        final pnl = (ltp > 0 && avg > 0) ? ((ltp - avg) * totalQty) : brokerPnl;
        totalWatchPnl += pnl;
      }
    }

    final totalActiveCount = liveGroups.length + papers.length;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: totalWatchPnl >= 0 ? const Color(0xFF10B981) : const Color(0xFFEF4444), width: 1.3),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _isPaperView ? const Color(0xFFD97706) : const Color(0xFF059669),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  _isPaperView ? 'PAPER TRADE WATCH & EXIT' : 'LIVE TRADE WATCH & EXIT',
                  style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 0.5),
                ),
              ),
              Text(
                '$totalActiveCount Active Open ${totalActiveCount == 1 ? "Trade" : "Trades"}',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Colors.white),
              ),
              Text(
                'Running M2M: ${totalWatchPnl >= 0 ? '+' : '-'}₹${totalWatchPnl.abs().toStringAsFixed(2)}',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: totalWatchPnl >= 0 ? const Color(0xFF34D399) : const Color(0xFFF87171),
                ),
              ),
              ElevatedButton.icon(
                onPressed: _exitingWatchTrade ? null : _exitAllWatchTrades,
                icon: const Icon(Icons.close_fullscreen_rounded, size: 14),
                label: Text(_exitingWatchTrade ? 'Exiting...' : (_isPaperView ? 'Exit All Paper ($totalActiveCount)' : 'Exit All Open ($totalActiveCount)')),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Live Broker Positions
          ...liveGroups.map((g) {
            final canon = (g['canon'] ?? '').toString();
            final sym = (g['symbol'] ?? canon).toString();
            final q = LiveMarketDataService().getQuote(canon);
            final totalQty = (g['totalQty'] as num?)?.toInt() ?? 0;
            final isBuy = totalQty >= 0;
            final side = isBuy ? 'BUY' : 'SELL';
            final avg = (g['avgPrice'] as num?)?.toDouble() ?? 0.0;
            final brokerLtp = (g['ltp'] as num?)?.toDouble() ?? 0.0;
            final ltp = brokerLtp > 0 ? brokerLtp : ((q != null && q.ltp > 0) ? q.ltp : avg);
            final bool hasBrokerPnl = g['hasBrokerPnl'] == true;
            final double brokerPnl = (g['livePnl'] as num?)?.toDouble() ?? 0.0;
            final pnl = (hasBrokerPnl || brokerPnl != 0.0)
                ? brokerPnl
                : ((ltp > 0 && avg > 0) ? ((ltp - avg) * totalQty) : brokerPnl);
            final matched = _strategies
                .where((st) {
                  if (st.dailyCycleState != 'IN_TRADE') return false;
                  final stUp = '${st.name} ${st.strategyType}'.toUpperCase();
                  final bool isMulti = st.id.endsWith('-HDG') ||
                      stUp.contains('HEDGE') ||
                      stUp.contains('STRADDLE') ||
                      stUp.contains('STRANGLE') ||
                      stUp.contains('SPREAD') ||
                      stUp.contains('CONDOR') ||
                      stUp.contains('IRON');
                  final stCanon = StrategyEngineService.canonicalSymbol(st.activeSymbol.isNotEmpty ? st.activeSymbol : st.instrument);
                  return StrategyEngineService.matchesStrategyBrokerLeg(canon, stCanon, isMultiOrHedge: isMulti);
                })
                .firstOrNull;
            final savedOwner = matched == null
                ? null
                : StrategyEngineService.loadSavedStrategies(isPaper: false)
                    .where((sv) => sv.id == matched.id)
                    .firstOrNull;
            final limits = StrategyEngineService.watchPositionLimits(
              sym,
              netQty: totalQty,
              avgPrice: avg,
              exchange: (g['exchange'] ?? 'NSE').toString(),
              ownerStrategy: savedOwner,
            );
            final bool allowAutoWatchGuard = _strategies.isNotEmpty || _autoExecuteArmed;
            final bool isProtectedWatch = matched != null || allowAutoWatchGuard;
            return _buildWatchTradeRow(
              isPaper: false,
              hasAutoRule: isProtectedWatch,
              title: matched?.name ?? (isProtectedWatch ? 'Auto Target/SL Guard' : 'Manual Broker Position'),
              symbol: sym,
              side: side,
              qty: totalQty.abs(),
              entryPrice: avg,
              ltp: ltp,
              pnl: pnl,
              targetPct: limits.targetPct,
              stopLossPct: limits.slPct,
              maxLossInrCap: limits.slInr,
              targetInrCap: limits.targetInr,
              onExit: () => _exitLiveBrokerPositionGroup(g),
            );
          }),
          // Active Paper Sandbox Positions
          ...papers.map((p) {
            final sid = (p['strategyId'] ?? '').toString();
            final sName = (p['strategyName'] ?? sid).toString();
            final sym = (p['symbol'] ?? '').toString();
            final canon = StrategyEngineService.canonicalSymbol(sym);
            final q = LiveMarketDataService().getQuote(canon);
            final side = (p['side'] ?? 'BUY').toString().toUpperCase();
            final isBuy = side == 'BUY';
            final qty = (p['qty'] as num?)?.toInt() ?? 1;
            final entry = (p['entryPrice'] as num?)?.toDouble() ?? 0.0;
            final prevLtp = (p['ltp'] as num?)?.toDouble() ?? entry;
            double ltp = (q != null && q.ltp > 0) ? q.ltp : prevLtp;
            if (StrategyEngineService.isAnomalousQuote(canon, ltp, entry, prevLtp: prevLtp)) {
              ltp = prevLtp;
            }
            final pnl = (ltp > 0 && entry > 0) ? ((isBuy ? (ltp - entry) : (entry - ltp)) * qty) : ((p['pnl'] as num?)?.toDouble() ?? 0.0);
            final matched = _strategies.where((st) => st.id == sid || StrategyEngineService.canonicalSymbol(st.activeSymbol.isNotEmpty ? st.activeSymbol : st.instrument) == canon).firstOrNull;
            final double tgtPct = (matched != null && matched.targetPct > 0 && matched.targetPct <= 25.0)
                ? matched.targetPct
                : 2.0;
            final double slPct = (matched != null && matched.stopLossPct > 0 && matched.stopLossPct <= 25.0)
                ? matched.stopLossPct
                : 1.0;
            final caps = StrategyEngineService.capitalTargets(
              matched?.capitalRequired ?? '₹25,000 MIS',
              multiplier: matched?.lotMultiplier ?? 1,
              targetPct: tgtPct,
              stopLossPct: slPct,
              instrument: matched?.instrument ?? sym,
              strategyId: matched?.id ?? '',
              strategyName: matched?.name ?? '',
            );
            final double tgtInr = (matched != null && matched.dailyTargetInr > 0) ? matched.dailyTargetInr : caps.targetInr;
            final double slInr = (matched != null && matched.dailyMaxLossInr > 0) ? matched.dailyMaxLossInr : caps.slInr;
            return _buildWatchTradeRow(
              isPaper: true,
              title: sName,
              symbol: sym,
              side: side,
              qty: qty,
              entryPrice: entry,
              ltp: ltp,
              pnl: pnl,
              targetPct: tgtPct,
              stopLossPct: slPct,
              maxLossInrCap: slInr,
              targetInrCap: tgtInr,
              onExit: () {
                StrategyEngineService.closePaperPosition(sid, reason: 'MANUAL_WATCH_EXIT', overridePnl: pnl);
                setState(() => _reloadStrategiesFromStorage());
              },
            );
          }),
        ],
      ),
    );
  }

  Widget _buildWatchTradeRow({
    required bool isPaper,
    bool hasAutoRule = true,
    required String title,
    required String symbol,
    required String side,
    required int qty,
    required double entryPrice,
    required double ltp,
    required double pnl,
    required double targetPct,
    required double stopLossPct,
    double maxLossInrCap = 700.0,
    double targetInrCap = 1500.0,
    required VoidCallback onExit,
  }) {
    final bool isProf = pnl >= 0;
    final double notional = entryPrice * qty;
    final double pnlPct = notional > 0 ? (pnl / notional) * 100.0 : 0.0;
    final double tgtProgress = hasAutoRule && targetInrCap > 0 && isProf ? (pnl / targetInrCap).clamp(0.0, 1.0) : 0.0;
    final double slProgress = hasAutoRule && maxLossInrCap > 0 && !isProf ? (pnl.abs() / maxLossInrCap).clamp(0.0, 1.0) : 0.0;
    final double progressVal = isProf ? tgtProgress : slProgress;
    final String distanceText = !hasAutoRule
        ? 'Manual Broker Position • Open M2M Only (No Auto-Exit)'
        : (isProf
            ? '₹${(targetInrCap - pnl).clamp(0.0, targetInrCap).round()} left to Target +₹${targetInrCap.round()} (${(tgtProgress * 100).round()}%)'
            : '₹${(maxLossInrCap - pnl.abs()).clamp(0.0, maxLossInrCap).round()} buffer left before SL -₹${maxLossInrCap.round()}');

    final bool isMobileCard = MediaQuery.sizeOf(context).width < 760;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: EdgeInsets.all(isMobileCard ? 10 : 12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: isProf ? const Color(0xFF065F46) : const Color(0xFF7F1D1D)),
      ),
      child: isMobileCard
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      decoration: BoxDecoration(
                        color: isPaper ? const Color(0xFFD97706) : const Color(0xFF2563EB),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(isPaper ? 'PAPER' : 'LIVE', style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Colors.white)),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      decoration: BoxDecoration(
                        color: side == 'BUY' ? const Color(0xFF059669) : const Color(0xFFDC2626),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text('$side $qty', style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Colors.white)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '$symbol • $title',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    ElevatedButton.icon(
                      onPressed: _exitingWatchTrade ? null : onExit,
                      icon: const Icon(Icons.logout_rounded, size: 13),
                      label: const Text('Exit', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFDC2626),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        'Entry ₹${entryPrice.toStringAsFixed(2)} → LTP ₹${ltp.toStringAsFixed(2)}',
                        style: const TextStyle(fontSize: 11, color: Color(0xFFCBD5E1)),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${pnlPct >= 0 ? "+" : "-"}${pnlPct.abs().toStringAsFixed(2)}% (${isProf ? '+' : '-'}₹${pnl.abs().toStringAsFixed(2)})',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: isProf ? const Color(0xFF34D399) : const Color(0xFFF87171)),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progressVal,
                    minHeight: 6,
                    backgroundColor: const Color(0xFF334155),
                    valueColor: AlwaysStoppedAnimation<Color>(isProf ? const Color(0xFF10B981) : const Color(0xFFEF4444)),
                  ),
                ),
                const SizedBox(height: 4),
                Text(distanceText, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: isProf ? const Color(0xFF6EE7B7) : const Color(0xFFFCA5A5))),
              ],
            )
          : Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: isPaper ? const Color(0xFFD97706) : const Color(0xFF2563EB),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(isPaper ? 'PAPER' : 'LIVE', style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Colors.white)),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: side == 'BUY' ? const Color(0xFF059669) : const Color(0xFFDC2626),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text('$side $qty', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Colors.white)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('$symbol • $title', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Colors.white), overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 2),
                      Text('Entry ₹${entryPrice.toStringAsFixed(2)} → Live LTP ₹${ltp.toStringAsFixed(2)}', style: const TextStyle(fontSize: 11, color: Color(0xFFCBD5E1))),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${pnlPct >= 0 ? "+" : "-"}${pnlPct.abs().toStringAsFixed(2)}% (${isProf ? '+' : '-'}₹${pnl.abs().toStringAsFixed(2)})',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: isProf ? const Color(0xFF34D399) : const Color(0xFFF87171)),
                          ),
                          Text(
                            !hasAutoRule
                                ? 'MANUAL BROKER'
                                : (isProf ? 'TGT +₹${targetInrCap.round()}' : 'SL -₹${maxLossInrCap.round()}'),
                            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF94A3B8)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: progressVal,
                          minHeight: 7,
                          backgroundColor: const Color(0xFF334155),
                          valueColor: AlwaysStoppedAnimation<Color>(isProf ? const Color(0xFF10B981) : const Color(0xFFEF4444)),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(distanceText, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: isProf ? const Color(0xFF6EE7B7) : const Color(0xFFFCA5A5))),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  onPressed: _exitingWatchTrade ? null : onExit,
                  icon: const Icon(Icons.logout_rounded, size: 15),
                  label: const Text('Exit Now', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFDC2626),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ],
            ),
    );
  }

  int _defaultQtyForTemplate(MarketplaceTemplate t) {
    return _defaultQtyForInstrument(t.instrument, t.capitalReq, templateId: t.id);
  }

  int _defaultQtyForInstrument(String instrument, String capitalReq, {String templateId = ''}) {
    final up = instrument.toUpperCase();
    final bool isMcxSym = up.contains('GOLD') ||
        up.contains('SILVER') ||
        up.contains('CRUDEOIL') ||
        up.contains('NATGAS') ||
        up.contains('NATURALGAS') ||
        up.contains('COPPER') ||
        up.contains('ZINC');
    if (!_isPaperView && isMcxSym) return 1; // Always 1 lot per 1x in Live MCX trading

    if (templateId == 'PRO-DC-MCX') return _isPaperView ? 10 : 1;
    if (templateId == 'PRO-OPT-N50' || templateId == 'PY-N50-FUT-ST' || templateId == 'PY-N50-OPT-ST' || templateId == 'PY-ORB-FUT' || templateId == 'PY-ORB-OPT' || templateId == 'TMP-HZ-NIFTY') return 65;
    if (templateId == 'PRO-OPT-BNF' || templateId == 'TMP-BNF-OPT' || templateId == 'TMP-BNF-FUT') return 30;
    if (templateId == 'TMP-HZ-SENSEX') return 20;
    if (templateId == 'AUTO-201') return 65;
    if (templateId == 'AUTO-202') return 60;
    if (templateId == 'AUTO-203') return 50;
    if (templateId == 'AUTO-204') return _isPaperView ? 10 : 1;
    if (templateId == 'CMD-NG01') return _isPaperView ? 250 : 1;

    if (up.contains('GOLDM')) return 10;
    if (up.contains('SILVERM')) return 5;
    if (up.contains('CRUDEOILM')) return 10;
    if (up.contains('CRUDEOIL')) return 100;
    if (up.contains('COPPER')) return 100;
    if (up.contains('ZINCMINI')) return 100;
    if (up.contains('BANKNIFTY')) return 30;
    if (up.contains('FINNIFTY')) return 60;
    if (up.contains('SENSEX')) return 20;
    if (up.contains('NIFTYBEES')) return 100;
    if (up.contains('BANKBEES')) return 40;
    if (up.contains('NIFTY')) return 65;

    final double baseCap = StrategyEngineService.parseInvestmentCapital(capitalReq);
    final canon = StrategyEngineService.canonicalSymbol(instrument);
    double ltp = LiveMarketDataService().getQuote(canon)?.ltp ?? 0.0;
    if (ltp <= 0) {
      if (canon.contains('TCS')) {
        ltp = 3900.0;
      } else if (canon.contains('INFY')) {
        ltp = 1850.0;
      } else if (canon.contains('SBIN')) {
        ltp = 800.0;
      } else if (canon.contains('HDFCBANK')) {
        ltp = 1650.0;
      } else if (canon.contains('RELIANCE')) {
        ltp = 1250.0;
      } else {
        ltp = 1000.0;
      }
    }
    if (!_isPaperView) {
      return (baseCap / ltp).floor().clamp(1, 10);
    }
    return math.max(10, (baseCap / ltp).round());
  }

  SavedAlgoStrategyRecord _recordFromTemplate(MarketplaceTemplate t, {required String status, int multiplier = 1}) {
    final int safeMult = multiplier.clamp(1, 25);
    final id = _isPaperView
        ? 'PPR-${t.id}'
        : 'USR-${DateTime.now().millisecondsSinceEpoch % 100000}';
    final created = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final bool isMini = StrategyEngineService.isGoldOrSilverMini('${t.instrument} ${t.id} ${t.title}');
    final double slPct = isMini ? 1.25 : 1.0;
    const double tgtPct = 2.0;
    final caps = StrategyEngineService.capitalTargets(
      t.capitalReq,
      multiplier: safeMult,
      targetPct: tgtPct,
      stopLossPct: slPct,
      instrument: t.instrument,
      strategyId: t.id,
      strategyName: t.title,
    );
    final tmpModel = AlgoStrategyModel(
      id: id,
      name: t.title,
      instrument: t.instrument,
      timeframe: t.timeframe,
      strategyType: t.category,
      indicatorRule: t.indicators,
      stopLossPct: slPct,
      targetPct: tgtPct,
      status: status,
      deployedBrokers: const [],
      todayPnl: 0,
      signalsTriggered: 0,
      winRate: t.winRate,
      capitalRequired: t.capitalReq,
      createdAt: created,
    );
    return SavedAlgoStrategyRecord(
      id: id,
      name: t.title,
      instrument: t.instrument,
      timeframe: t.timeframe,
      strategyType: t.category,
      indicatorRule: t.indicators,
      qty: _defaultQtyForTemplate(t) * safeMult,
      lotMultiplier: safeMult,
      exchange: _exchangeForSymbol(_strategyUnderlying(tmpModel)),
      stopLossPct: slPct,
      targetPct: tgtPct,
      dailyTargetInr: caps.targetInr,
      dailyMaxLossInr: caps.slInr,
      status: status,
      winRate: t.winRate,
      capitalRequired: t.capitalReq,
      createdAt: created,
    );
  }

  void _deployMarketplaceTemplate(MarketplaceTemplate t, {bool forceReal = false, int? multiplier}) {
    final now = DateTime.now();
    if (_lastDeployTemplateId == t.id &&
        _lastDeployAt != null &&
        now.difference(_lastDeployAt!).inMilliseconds < 800) {
      return;
    }
    _lastDeployTemplateId = t.id;
    _lastDeployAt = now;

    final int useMult = (multiplier ?? _templateMultipliers[t.id] ?? 1).clamp(1, 25);
    final bool targetPaper = _isPaperView && !forceReal;
    const String initialStatus = 'RUNNING';
    final rec = _recordFromTemplate(t, status: initialStatus, multiplier: useMult);
    StrategyEngineService.saveStrategy(rec, isPaper: targetPaper);

    setState(() {
      _reloadStrategiesFromStorage();
    });
    _refreshLiveSignals();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          forceReal
              ? '✓ Deployed "${t.title}" to Real Auto Trading!'
              : (targetPaper
                  ? '✓ Deployed "${t.title}" to Paper Trading Strategies!'
                  : (initialStatus == 'PAUSED'
                      ? '✓ Deployed "${t.title}" (PAUSED because Auto-Execute is ON — check BUY/SELL signal & Resume in Deployed tab).'
                      : '✓ Deployed "${t.title}" to Deployed Strategies.')),
        ),
        backgroundColor: const Color(0xFF059669),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
      ),
    );
  }

  Widget _buildPanchayagnamStrategyCard(AlgoStrategyModel s) {
    final isRunning = s.status == 'RUNNING';
    final isInTrade = s.dailyCycleState == 'IN_TRADE';
    final isDoneToday = s.dailyCycleState == 'DONE_TODAY';
    final isTgtDone = isDoneToday && _isTargetHitStrategy(s);
    final isSlDone = isDoneToday && _isSlHitStrategy(s);
    final String statusLabel = !isRunning
        ? (s.dailyExitReason.isNotEmpty ? 'PAUSED • ${s.dailyExitReason}' : 'PAUSED')
        : (isInTrade
            ? 'IN TRADE (${s.activeSymbol.isNotEmpty ? s.activeSymbol : s.instrument} · Monitoring +${s.targetPct.toStringAsFixed(1)}% / -${s.stopLossPct.toStringAsFixed(1)}%)'
            : (isDoneToday
                ? (isTgtDone
                    ? '🎯 TARGET REACHED · TOMORROW EXECUTES AUTO'
                    : (isSlDone
                        ? '🛑 STOP LOSS HIT · TOMORROW EXECUTES AUTO'
                        : '✓ COMPLETED TODAY · TOMORROW EXECUTES AUTO'))
                : 'RUNNING • 1 ENTRY/DAY READY'));
    final Color statusBg = !isRunning
        ? const Color(0xFFFEF3C7)
        : (isInTrade
            ? const Color(0xFFDBEAFE)
            : (isDoneToday
                ? (isTgtDone ? const Color(0xFF059669) : (isSlDone ? const Color(0xFFDC2626) : const Color(0xFF475569)))
                : const Color(0xFFD1FAE5)));
    final Color statusFg = !isRunning
        ? const Color(0xFF92400E)
        : (isInTrade
            ? const Color(0xFF1D4ED8)
            : (isDoneToday ? Colors.white : const Color(0xFF065F46)));

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDoneToday
              ? (isTgtDone ? const Color(0xFF10B981) : (isSlDone ? const Color(0xFFEF4444) : Colors.grey.shade300))
              : Colors.grey.shade200,
          width: isDoneToday ? 2.0 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Card Header (responsive Wrap on mobile so long status labels never overflow)
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
              border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: statusBg,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: statusFg,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                statusLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: statusFg,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(s.id, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey.shade600)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    s.strategyType,
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF047857)),
                  ),
                ),
              ],
            ),
          ),

          // Card Body (stacks cleanly on mobile < 760px, untouched side-by-side on desktop)
          Builder(
            builder: (context) {
              final bool isMobileCard = MediaQuery.sizeOf(context).width < 760;
              final leftDetails = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.name,
                    style: TextStyle(fontSize: isMobileCard ? 15 : 16, fontWeight: FontWeight.w800, color: const Color(0xFF111827)),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    s.indicatorRule,
                    style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700, height: 1.3),
                  ),
                  Builder(builder: (_) {
                    final snap = _liveSignals[_strategyUnderlying(s)];
                    final sigDir = _resolveStrategySignalSync(s);
                    final px = _strategySignalPrices[s.id] ?? snap?.ltp ?? 0.0;
                    final isBuy = sigDir == 'BUY';
                    final isSell = sigDir == 'SELL';
                    final bg = isBuy
                        ? const Color(0xFFD1FAE5)
                        : (isSell ? const Color(0xFFFEE2E2) : const Color(0xFFF1F5F9));
                    final fg = isBuy
                        ? const Color(0xFF065F46)
                        : (isSell ? const Color(0xFF991B1B) : const Color(0xFF475569));
                    final pxText = px > 0 ? ' @ ₹${px.toStringAsFixed(2)}' : '';
                    final sumText = snap != null ? ' • ${snap.summary}' : '';
                    return Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
                        child: Text(
                          'SIGNAL: $sigDir$pxText$sumText',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: fg),
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text('Deployed on:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF6B7280))),
                      ...s.deployedBrokers.map((b) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFFBFDBFE)),
                          ),
                          child: Text(
                            b,
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF047857)),
                          ),
                        );
                      }),
                    ],
                  ),
                ],
              );
              final statsBox = Container(
                width: isMobileCard ? double.infinity : null,
                padding: EdgeInsets.symmetric(horizontal: isMobileCard ? 12 : 16, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF9FAFB),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Column(
                  crossAxisAlignment: isMobileCard ? CrossAxisAlignment.start : CrossAxisAlignment.end,
                  children: [
                    const Text('TODAY P&L', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Color(0xFF6B7280))),
                    const SizedBox(height: 2),
                    Builder(builder: (_) {
                      double cardTodayPnl = isDoneToday ? _effectiveCompletedPnl(s) : s.todayPnl;
                      if (!isDoneToday && s.dailyCycleState == 'IN_TRADE' && !_isPaperView && cardTodayPnl.abs() < 0.01) {
                        final stUp = '${s.name} ${s.strategyType}'.toUpperCase();
                        final bool isMulti = s.id.endsWith('-HDG') ||
                            stUp.contains('HEDGE') ||
                            stUp.contains('STRADDLE') ||
                            stUp.contains('STRANGLE') ||
                            stUp.contains('SPREAD') ||
                            stUp.contains('CONDOR') ||
                            stUp.contains('IRON');
                        final stCanon = StrategyEngineService.canonicalSymbol(s.activeSymbol.isNotEmpty ? s.activeSymbol : s.instrument);
                        final double openSum = _liveBrokerPositions
                            .where((g) => StrategyEngineService.matchesStrategyBrokerLeg((g['canon'] ?? '').toString(), stCanon, isMultiOrHedge: isMulti))
                            .fold<double>(0.0, (acc, g) => acc + ((g['livePnl'] as num?)?.toDouble() ?? 0.0));
                        if (openSum.abs() >= 0.01) cardTodayPnl = openSum;
                      }
                      return Text(
                        '${cardTodayPnl >= 0 ? '+' : '-'}₹${NumberFormat('#,##,##0.00').format(cardTodayPnl.abs())}',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: cardTodayPnl >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626),
                        ),
                      );
                    }),
                    const SizedBox(height: 4),
                    Text(
                      'Target +${s.targetPct.toStringAsFixed(1)}% · Max SL -${s.stopLossPct.toStringAsFixed(1)}%',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.grey.shade600),
                    ),
                  ],
                ),
              );
              return Padding(
                padding: EdgeInsets.all(isMobileCard ? 14 : 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (isMobileCard) ...[
                      leftDetails,
                      const SizedBox(height: 12),
                      statsBox,
                    ] else
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 4, child: leftDetails),
                          const SizedBox(width: 24),
                          statsBox,
                        ],
                      ),
                if (isDoneToday) ...[
                  const SizedBox(height: 14),
                  Builder(builder: (_) {
                    final double donePnl = _effectiveCompletedPnl(s);
                    final Color bannerBg = isTgtDone
                        ? const Color(0xFF065F46)
                        : (isSlDone ? const Color(0xFF991B1B) : const Color(0xFF334155));
                    final Color bannerBorder = isTgtDone
                        ? const Color(0xFF10B981)
                        : (isSlDone ? const Color(0xFFEF4444) : const Color(0xFF64748B));
                    final String headline = isTgtDone
                        ? '🎯 TARGET REACHED (+₹${donePnl.abs().toStringAsFixed(0)}) — TOMORROW IT WILL EXECUTE AUTOMATICALLY'
                        : (isSlDone
                            ? '🛑 STOP LOSS HIT (-₹${donePnl.abs().toStringAsFixed(0)}) — TOMORROW IT WILL EXECUTE AUTOMATICALLY'
                            : '✓ EXITED FOR TODAY — TOMORROW IT WILL EXECUTE AUTOMATICALLY');
                    return Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: bannerBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: bannerBorder, width: 1.6),
                        boxShadow: [
                          BoxShadow(
                            color: bannerBg.withValues(alpha: 0.25),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isTgtDone
                                ? Icons.verified_rounded
                                : (isSlDone ? Icons.shield_rounded : Icons.check_circle_rounded),
                            size: 22,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  headline,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  s.dailyExitReason.isNotEmpty
                                      ? '${s.dailyExitReason} • Locked for today; auto-resumes tomorrow morning.'
                                      : 'Locked for today; automatically resumes tomorrow at market open.',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFFE2E8F0),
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
                const SizedBox(height: 16),
                const Divider(height: 1),
                const SizedBox(height: 14),

                // Card Actions + Client Interest Multiplier (1x / 2x / 3x / 5x)
                Builder(builder: (_) {
                  final caps = StrategyEngineService.capitalTargets(
                    s.capitalRequired,
                    multiplier: s.lotMultiplier,
                    targetPct: s.targetPct,
                    stopLossPct: s.stopLossPct,
                    instrument: s.instrument,
                    strategyId: s.id,
                    strategyName: s.name,
                  );
                  final slPctStr = (s.stopLossPct * 100).round() % 10 != 0
                      ? s.stopLossPct.toStringAsFixed(2)
                      : s.stopLossPct.toStringAsFixed(1);
                  return Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text('Target +${s.targetPct.toStringAsFixed(1)}% (+₹${caps.targetInr.round()})', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF059669))),
                          Text('SL -$slPctStr% (-₹${caps.slInr.round()})', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFFDC2626))),
                          Text('Cap ₹${NumberFormat('#,##,##0').format(caps.capital.round())} • Qty ${s.qty} (${s.lotMultiplier}x)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey.shade700)),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: const Color(0xFFCBD5E1)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [1, 2, 3, 5].map((m) {
                                final isSel = s.lotMultiplier == m;
                                return InkWell(
                                  onTap: s.dailyCycleState == 'IN_TRADE'
                                      ? null
                                      : () {
                                          StrategyEngineService.updateStrategyMultiplier(s.id, m, isPaper: _isPaperView);
                                          setState(() => _reloadStrategiesFromStorage());
                                        },
                                  borderRadius: BorderRadius.circular(4),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: isSel ? const Color(0xFF059669) : Colors.transparent,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      '${m}x',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        color: isSel ? Colors.white : const Color(0xFF475569),
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () => _showEditPercentLimitsDialog(s),
                            icon: const Icon(Icons.tune_rounded, size: 14),
                            label: const Text('Edit % Target/SL', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          // Live Strategy Signal Execute / Test Button (strictly single-direction)
                        Builder(builder: (_) {
                          final sigDir = _resolveStrategySignalSync(s);
                          final bool isBuy = sigDir == 'BUY';
                          final bool isSell = sigDir == 'SELL';
                          final String actionText = _effectivePaperMode
                              ? (isBuy
                                  ? '🧪 Test BUY (Paper)'
                                  : (isSell ? '🧪 Test SELL (Paper)' : '⏳ Waiting (NEUTRAL)'))
                              : (isBuy
                                  ? '⚡ Execute BUY (${s.qty})'
                                  : (isSell ? '⚡ Execute SELL (${s.qty})' : '⏳ Waiting (NEUTRAL)'));
                          final Color btnBg = (!isBuy && !isSell)
                              ? const Color(0xFF64748B)
                              : (_effectivePaperMode
                                  ? (isSell ? const Color(0xFFB45309) : const Color(0xFFD97706))
                                  : (isSell ? const Color(0xFFDC2626) : const Color(0xFF059669)));
                          return ElevatedButton.icon(
                            onPressed: isRunning && s.dailyCycleState == 'IDLE'
                                ? () => _simulateStrategySignal(
                                      s,
                                      overrideSide: (isBuy || isSell) ? sigDir : null,
                                    )
                                : null,
                            icon: Icon(
                              (!isBuy && !isSell)
                                  ? Icons.hourglass_empty_rounded
                                  : (_effectivePaperMode
                                      ? Icons.science_rounded
                                      : (isSell ? Icons.trending_down_rounded : Icons.flash_on_rounded)),
                              size: 16,
                            ),
                            label: Text(actionText),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: btnBg,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          );
                        }),
                        if (_effectivePaperMode && s.dailyCycleState != 'IDLE') ...[
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: () {
                              StrategyEngineService.resetStrategyCycleForPaperRetest(s.id);
                              setState(() => _reloadStrategiesFromStorage());
                            },
                            icon: const Icon(Icons.replay_rounded, size: 15),
                            label: const Text('Reset Paper Test', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFD97706),
                              side: const BorderSide(color: Color(0xFFFCD34D)),
                            ),
                          ),
                        ],
                        const SizedBox(width: 10),
                        // Pause / Resume Toggle
                        OutlinedButton.icon(
                          onPressed: () {
                            final nextStatus = isRunning ? 'PAUSED' : 'RUNNING';
                            StrategyEngineService.updateStrategyStatus(s.id, nextStatus, isPaper: _isPaperView);
                            setState(() {
                              s.status = nextStatus;
                            });
                          },
                          icon: Icon(isRunning ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 16),
                          label: Text(isRunning ? 'Pause' : 'Resume'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF4B5563),
                            side: BorderSide(color: Colors.grey.shade300),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          onPressed: () {
                            StrategyEngineService.removeStrategy(s.id, isPaper: _isPaperView);
                            setState(() => _strategies.remove(s));
                          },
                          icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Colors.redAccent),
                          tooltip: 'Delete Strategy',
                        ),
                      ],
                    ),
                  ],
                );
                }),
              ],
            ),
          );
            },
          ),
        ],
      ),
    );
  }

  // ── Tab 2: Strategy Marketplace (Panchayagnam / Panchayagnam Templates) ────

  Widget _buildMarketplaceTab() {
    final screenWidth = MediaQuery.of(context).size.width;
    final bool isMobileW = screenWidth < 760;
    final int crossCount = screenWidth > 1300 ? 3 : (screenWidth > 850 ? 2 : 1);

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: isMobileW ? 12 : 24, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Morning Broker Auth Daemon Banner (Zero Morning Token Friction)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF1E293B)),
            ),
            child: Row(
              children: [
                const Icon(Icons.bolt_rounded, size: 16, color: Color(0xFF38BDF8)),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'AUTOMATED MORNING BROKER AUTH: All 35+ Broker tokens auto-generated at 08:45 IST via TOTP.',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFFE2E8F0)),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: const Color(0xFF059669).withOpacity(0.2), borderRadius: BorderRadius.circular(4)),
                  child: const Text('ZERO FRICTION 🟢', style: TextStyle(color: Color(0xFF34D399), fontSize: 9.5, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Header (responsive for both desktop and mobile)
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: isMobileW ? double.infinity : 680),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Verified Panchayagnam Strategy Marketplace',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF111827)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Pre-built strategies with 1:2 Risk-Reward (2% Target / 1% SL) and 12-month Jan–Dec heatmaps.',
                      style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
                    ),
                  ],
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _showCustomStrategyBuilderDialog(context),
                    icon: const Icon(Icons.add_circle_outline_rounded, size: 16),
                    label: const Text('Add Custom Rule', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF2563EB),
                      side: const BorderSide(color: Color(0xFF2563EB)),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFA7F3D0))),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.verified_rounded, color: Color(0xFF059669), size: 15),
                        SizedBox(width: 5),
                        Text('Verified Institutional Quality', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF065F46))),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Strategy Marketplace Search Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFCBD5E1)),
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 8, offset: const Offset(0, 2))],
            ),
            child: Row(
              children: [
                const Icon(Icons.search_rounded, size: 20, color: Color(0xFF047857)),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _marketplaceSearchCtrl,
                    onChanged: (val) => setState(() => _marketplaceSearchQuery = val.trim()),
                    decoration: const InputDecoration(
                      hintText: 'Search strategies by name, symbol (NIFTY, BANKNIFTY, CRUDEOIL, SENSEX, GOLDM), indicator, or tag...',
                      hintStyle: TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
                      isDense: true,
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 6),
                    ),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
                  ),
                ),
                if (_marketplaceSearchQuery.isNotEmpty)
                  IconButton(
                    tooltip: 'Clear search',
                    onPressed: () {
                      _marketplaceSearchCtrl.clear();
                      setState(() => _marketplaceSearchQuery = '');
                    },
                    icon: const Icon(Icons.close_rounded, size: 18, color: Color(0xFF64748B)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Filtered Marketplace Templates
          Builder(
            builder: (context) {
              final q = _marketplaceSearchQuery.toLowerCase();
              final indexedFiltered = <({MarketplaceTemplate tpl, int indexNum})>[];
              for (int i = 0; i < _marketplaceTemplates.length; i++) {
                final t = _marketplaceTemplates[i];
                if (q.isEmpty ||
                    t.id.toLowerCase().contains(q) ||
                    t.title.toLowerCase().contains(q) ||
                    t.category.toLowerCase().contains(q) ||
                    t.instrument.toLowerCase().contains(q) ||
                    t.indicators.toLowerCase().contains(q) ||
                    t.description.toLowerCase().contains(q) ||
                    t.tags.any((tg) => tg.toLowerCase().contains(q))) {
                  indexedFiltered.add((tpl: t, indexNum: i + 1));
                }
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8, left: 2),
                    child: Text(
                      q.isEmpty
                          ? 'Showing all ${indexedFiltered.length} verified strategies'
                          : 'Found ${indexedFiltered.length} strategy match(es) for "$_marketplaceSearchQuery"',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Colors.grey.shade700),
                    ),
                  ),
                  Container(
                    padding: EdgeInsets.all(isMobileW ? 12 : 16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF064E3B),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFF047857), width: 1.5),
                    ),
                    child: indexedFiltered.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 28),
                            child: Center(
                              child: Column(
                                children: [
                                  const Icon(Icons.search_off_rounded, size: 34, color: Color(0xFFA7F3D0)),
                                  const SizedBox(height: 8),
                                  Text(
                                    'No strategy found for "$_marketplaceSearchQuery"',
                                    style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w800),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : (crossCount == 1
                            ? ListView.separated(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: indexedFiltered.length,
                                separatorBuilder: (_, __) => const SizedBox(height: 14),
                                itemBuilder: (ctx, idx) {
                                  final item = indexedFiltered[idx];
                                  return _buildMarketplaceCard(item.tpl, indexNumber: item.indexNum);
                                },
                              )
                            : GridView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: crossCount,
                                  crossAxisSpacing: 16,
                                  mainAxisSpacing: 16,
                                  mainAxisExtent: 396,
                                ),
                                itemCount: indexedFiltered.length,
                                itemBuilder: (ctx, idx) {
                                  final item = indexedFiltered[idx];
                                  return _buildMarketplaceCard(item.tpl, indexNumber: item.indexNum);
                                },
                              )),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  void _showCustomStrategyBuilderDialog(BuildContext context) {
    final titleCtrl = TextEditingController();
    final ttIdCtrl = TextEditingController();
    final ruleCtrl = TextEditingController(text: 'Supertrend(10,3) + VWAP Breakout • 25% SL • 50% Target');
    final capCtrl = TextEditingController(text: '₹1,25,000');
    String selectedInst = 'NIFTY50-OPT';
    String selectedTf = '5m Intraday';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlg) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.auto_awesome_rounded, color: Color(0xFF2563EB)),
              SizedBox(width: 8),
              Text('Create Custom Algo Strategy', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ],
          ),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: ttIdCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Strategy Code (optional, e.g. PY-101)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Strategy Name *',
                      hintText: 'e.g. Nifty Intraday Strangle Pro',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: selectedInst,
                          decoration: const InputDecoration(labelText: 'Instrument', border: OutlineInputBorder(), isDense: true),
                          items: const [
                            DropdownMenuItem(value: 'NIFTY50-OPT', child: Text('NIFTY50-OPT')),
                            DropdownMenuItem(value: 'BANKNIFTY-OPT', child: Text('BANKNIFTY-OPT')),
                            DropdownMenuItem(value: 'SENSEX-OPT', child: Text('SENSEX-OPT')),
                            DropdownMenuItem(value: 'CRUDEOIL-FUT', child: Text('CRUDEOIL-FUT')),
                            DropdownMenuItem(value: 'RELIANCE-EQ', child: Text('RELIANCE-EQ')),
                          ],
                          onChanged: (v) => setDlg(() => selectedInst = v!),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: selectedTf,
                          decoration: const InputDecoration(labelText: 'Timeframe', border: OutlineInputBorder(), isDense: true),
                          items: const [
                            DropdownMenuItem(value: '1m Intraday', child: Text('1m Intraday')),
                            DropdownMenuItem(value: '5m Intraday', child: Text('5m Intraday')),
                            DropdownMenuItem(value: '15m Intraday', child: Text('15m Intraday')),
                            DropdownMenuItem(value: 'Positional', child: Text('Positional')),
                          ],
                          onChanged: (v) => setDlg(() => selectedTf = v!),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: ruleCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Entry / Exit Rule Logic',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: capCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Capital Required',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton.icon(
              onPressed: () {
                final title = titleCtrl.text.trim().isNotEmpty
                    ? titleCtrl.text.trim()
                    : (ttIdCtrl.text.trim().isNotEmpty ? 'Panchayagnam #${ttIdCtrl.text.trim()} Custom Strategy' : 'Custom Algo Strategy');
                final idTag = ttIdCtrl.text.trim().isNotEmpty ? 'PY-${ttIdCtrl.text.trim()}' : 'CUST-${DateTime.now().millisecondsSinceEpoch % 10000}';
                final newTmpl = MarketplaceTemplate(
                  id: idTag,
                  title: title,
                  category: 'Custom Panchayagnam Rule',
                  description: ruleCtrl.text.trim(),
                  instrument: selectedInst,
                  timeframe: selectedTf,
                  indicators: ruleCtrl.text.trim(),
                  winRate: 72.0,
                  maxDrawdown: 4.0,
                  targetRoi: 48.0,
                  capitalReq: capCtrl.text.trim().isNotEmpty ? capCtrl.text.trim() : '₹1,00,000',
                  risk: 'MEDIUM',
                  tags: [idTag, selectedInst, 'CUSTOM'],
                );
                setState(() {
                  _marketplaceTemplates.insert(0, newTmpl);
                });
                Navigator.pop(ctx);
                _showDeployModal(newTmpl);
              },
              icon: const Icon(Icons.check_rounded, size: 16),
              label: const Text('Add & Configure'),
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
            ),
          ],
        ),
      ),
    );
  }

  void _showAiGeneratedStrategyDialog(BuildContext context, CompiledStrategySpec spec) {
    final bt = spec.backtest;
    final retCol = bt.netReturnPct >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: Color(0xFF059669)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Compiled & Backtested: ${spec.underlying}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 490,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(8)),
                child: Text('Rule Logic: "${spec.ruleSummary}"', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF334155))),
              ),
              const SizedBox(height: 14),
              const Text('Resolved Live Parameters & Historical Backtest:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(height: 8),
              _buildParamRow('Instrument Target', '${spec.tradableSymbol} (${spec.exchange})'),
              _buildParamRow('Execution Side / Product', '${spec.side} · ${spec.productType} · ${spec.timeframe}'),
              _buildParamRow('Live Market LTP', spec.liveLtp > 0 ? '₹${spec.liveLtp.toStringAsFixed(2)} (Lot ${spec.lotSize})' : 'Resolved on execution'),
              _buildParamRow('Stop Loss / Target', 'SL ${spec.stopLossPct.toStringAsFixed(1)}% · Target ${spec.targetPct.toStringAsFixed(1)}%'),
              const Divider(height: 16),
              _buildParamRow('Exchange Candles Tested', '${bt.candlesTested} bars (${bt.dateRange})'),
              _buildParamRow('Backtest Result', '${bt.totalTrades} trades · Win ${bt.winRatePct.toStringAsFixed(1)}% · Max DD -${bt.maxDrawdownPct.toStringAsFixed(2)}%'),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Measured ROI / Sharpe', style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B))),
                    Text(
                      '${bt.netReturnPct >= 0 ? '+' : ''}${bt.netReturnPct.toStringAsFixed(2)}% · Sharpe ${bt.sharpeEstimate.toStringAsFixed(2)} (PF ${bt.profitFactor.toStringAsFixed(2)})',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: retCol),
                    ),
                  ],
                ),
              ),
              _buildParamRow('Multi-Broker Routing', 'ALL ${CopyTradingEngine().totalAccountsCount} Connected Brokers'),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          OutlinedButton.icon(
            onPressed: () {
              final id = 'USR-${DateTime.now().millisecondsSinceEpoch % 100000}';
              final created = DateFormat('yyyy-MM-dd').format(DateTime.now());
              StrategyEngineService.saveStrategy(SavedAlgoStrategyRecord(
                id: id,
                name: spec.name,
                instrument: spec.tradableSymbol,
                timeframe: '${spec.timeframe} · Live',
                strategyType: '${spec.side} · ${spec.productType}',
                indicatorRule: spec.ruleSummary,
                qty: spec.lotSize,
                exchange: spec.exchange,
                stopLossPct: spec.stopLossPct,
                targetPct: spec.targetPct,
                status: 'RUNNING',
                winRate: bt.winRatePct,
                capitalRequired: '₹${(spec.liveLtp * spec.lotSize).toStringAsFixed(0)}',
                createdAt: created,
              ), isPaper: _isPaperView);
              setState(() {
                _reloadStrategiesFromStorage();
                _tabController.animateTo(0);
              });
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(_isPaperView
                      ? '🧪 Saved "${spec.name}" to Paper Strategies!'
                      : 'Saved "${spec.name}" to Deployed Strategies!'),
                  backgroundColor: const Color(0xFF059669),
                ),
              );
            },
            icon: const Icon(Icons.bookmark_add_rounded, size: 16),
            label: const Text('Save Only'),
          ),
          ElevatedButton.icon(
            onPressed: () async {
              final id = 'USR-${DateTime.now().millisecondsSinceEpoch % 100000}';
              final created = DateFormat('yyyy-MM-dd').format(DateTime.now());
              final bool isMini = StrategyEngineService.isGoldOrSilverMini('${spec.tradableSymbol} ${spec.name}');
              final String safeCapStr = isMini
                  ? '₹1,20,000 MIS'
                  : (spec.exchange == 'MCX'
                      ? '₹35,000 MIS'
                      : ((spec.exchange == 'NFO' || spec.exchange == 'BFO') ? '₹40,000 MIS' : '₹25,000 MIS'));
              final double safeTgtPct = spec.targetPct > 0 ? spec.targetPct.clamp(0.5, 10.0) : 2.0;
              final double safeSlPct = isMini ? 1.25 : (spec.stopLossPct > 0 ? spec.stopLossPct.clamp(0.5, 5.0) : 1.0);
              final caps = StrategyEngineService.capitalTargets(
                safeCapStr,
                multiplier: 1,
                targetPct: safeTgtPct,
                stopLossPct: safeSlPct,
                instrument: spec.tradableSymbol,
                strategyId: id,
                strategyName: spec.name,
              );
              final int safeExecQty = spec.exchange == 'MCX' ? 1 : spec.lotSize;
              StrategyEngineService.saveStrategy(SavedAlgoStrategyRecord(
                id: id,
                name: spec.name,
                instrument: spec.tradableSymbol,
                timeframe: '${spec.timeframe} · Live',
                strategyType: '${spec.side} · ${spec.productType}',
                indicatorRule: '${spec.ruleSummary} • Target +${safeTgtPct.toStringAsFixed(1)}% (+₹${caps.targetInr.round()}) / SL -${safeSlPct.toStringAsFixed(isMini ? 2 : 1)}% (-₹${caps.slInr.round()})',
                qty: safeExecQty,
                exchange: spec.exchange,
                stopLossPct: safeSlPct,
                targetPct: safeTgtPct,
                dailyTargetInr: caps.targetInr,
                dailyMaxLossInr: caps.slInr,
                status: _autoExecuteArmed ? 'PAUSED' : 'RUNNING',
                winRate: bt.winRatePct,
                capitalRequired: safeCapStr,
                createdAt: created,
              ), isPaper: _isPaperView);
              Navigator.pop(ctx);
              final execLtp = spec.liveLtp > 0
                  ? spec.liveLtp
                  : (LiveMarketDataService().getQuote(spec.underlying)?.ltp ?? 0.0);
              if (_effectivePaperMode) {
                StrategyEngineService.openPaperPosition(
                  strategyId: id,
                  strategyName: spec.name,
                  symbol: spec.tradableSymbol,
                  side: spec.side,
                  qty: safeExecQty,
                  entryPrice: execLtp,
                );
                if (mounted) {
                  setState(() {
                    _reloadStrategiesFromStorage();
                    _tabController.animateTo(0);
                  });
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('🧪 PAPER ${spec.side}: $safeExecQty ${spec.tradableSymbol} @ ₹${execLtp.toStringAsFixed(2)} saved to Paper Trading.'),
                      backgroundColor: const Color(0xFFD97706),
                    ),
                  );
                }
                return;
              }
              final engine = CopyTradingEngine()..syncWithStorage();
              final isOpt = spec.exchange == 'NFO' || spec.exchange == 'BFO' || spec.exchange == 'MCX';
              final receipt = await engine.replicateTrade(
                symbol: spec.tradableSymbol,
                side: spec.side,
                baseQty: safeExecQty,
                price: execLtp,
                orderType: isOpt ? 'LIMIT' : 'MARKET',
                productType: spec.productType,
                lotSize: safeExecQty,
                exchange: spec.exchange,
              );
              if (receipt.totalAccountsFilled > 0) {
                StrategyEngineService.markStrategyInTrade(
                  id,
                  symbol: spec.tradableSymbol,
                  side: spec.side,
                );
              }
              if (mounted) {
                CopyTradeReceiptDialog.show(context, receipt);
              }
            },
            icon: const Icon(Icons.rocket_launch_rounded, size: 16),
            label: Text(_effectivePaperMode
                ? 'Execute in Paper Mode'
                : 'Execute Live (${CopyTradingEngine().totalAccountsCount} Brokers)'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _effectivePaperMode ? const Color(0xFFD97706) : const Color(0xFF059669),
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  static Widget _buildParamRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B))),
          Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
        ],
      ),
    );
  }

  bool _isTemplateDeployed(MarketplaceTemplate t) {
    final normTitle = t.title.trim().toLowerCase();
    final paperId = 'PPR-${t.id}';
    return _strategies.any((s) =>
        s.id == t.id ||
        s.id == paperId ||
        s.name.trim().toLowerCase() == normTitle);
  }

  Widget _buildMarketplaceCard(MarketplaceTemplate t, {int indexNumber = 0}) {
    final bool alreadyDeployed = _isTemplateDeployed(t);
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF94A3B8), width: 1.4),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (indexNumber > 0) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F172A),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '#$indexNumber',
                        style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Colors.white),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                    decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(4)),
                    child: Text(t.category, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8))),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: t.risk == 'LOW' ? const Color(0xFFECFDF5) : const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text('${t.risk} RISK', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: t.risk == 'LOW' ? const Color(0xFF059669) : const Color(0xFFD97706))),
              ),
            ],
          ),
          const Divider(height: 12, thickness: 1, color: Color(0xFFE2E8F0)),
          Text(t.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF111827)), maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 3),
          Text(t.description, style: TextStyle(fontSize: 11, color: Colors.grey.shade600), maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 8),

          // Institutional Metrics: Sharpe Ratio, Max Drawdown, 1Y CAGR
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(6), border: Border.all(color: const Color(0xFFE2E8F0))),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _buildMetricCol('WIN RATE', '${t.winRate}%', const Color(0xFF059669)),
                _buildMetricCol('SHARPE', '${t.sharpeRatio}', const Color(0xFF2563EB)),
                _buildMetricCol('MAX DD', '-${t.maxDrawdown}%', const Color(0xFFDC2626)),
                _buildMetricCol('1Y CAGR', '+${(t.cagr1y != 64.5 ? t.cagr1y : (t.targetRoi > 15 ? t.targetRoi : 64.5)).toStringAsFixed(1)}%', const Color(0xFF059669)),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // 12-Month Interactive P&L Heatmap (Jan - Dec — click any month to view Days 1-30/31)
          Builder(builder: (_) {
            const List<String> monthNames = [
              'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
              'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
            ];
            final List<double> months = List.generate(12, (i) {
              if (i < t.monthlyPnl.length) return t.monthlyPnl[i];
              return 3.2 + (i % 3) * 0.6;
            });
            final double yearTotal = months.fold<double>(0.0, (a, b) => a + b);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('12-MONTH HEATMAP (CLICK MONTH):', style: TextStyle(fontSize: 8.8, fontWeight: FontWeight.w800, color: Color(0xFF64748B))),
                    Text(
                      '1Y: ${yearTotal >= 0 ? "+" : ""}${yearTotal.toStringAsFixed(1)}%',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        color: yearTotal >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                for (int row = 0; row < 2; row++) ...[
                  if (row == 1) const SizedBox(height: 4),
                  Row(
                    children: List.generate(6, (col) {
                      final mIdx = row * 6 + col;
                      final val = months[mIdx];
                      final isPos = val >= 0;
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(right: col < 5 ? 4 : 0),
                          child: InkWell(
                            onTap: () => _showMonthDailyHeatmapDialog(t, mIdx),
                            borderRadius: BorderRadius.circular(4),
                            child: Tooltip(
                              message: '${monthNames[mIdx]}: ${isPos ? '+' : ''}${val.toStringAsFixed(1)}% (Click for Days 1–31)',
                              child: Container(
                                height: 22,
                                decoration: BoxDecoration(
                                  color: isPos
                                      ? const Color(0xFF10B981).withOpacity(0.18 + (val.abs() / 8.0).clamp(0.0, 0.72))
                                      : const Color(0xFFEF4444).withOpacity(0.75),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(
                                    color: isPos ? const Color(0xFF10B981).withOpacity(0.45) : const Color(0xFFDC2626),
                                    width: 0.7,
                                  ),
                                ),
                                child: Center(
                                  child: Text(
                                    '${monthNames[mIdx]} ${isPos ? "+" : ""}${val.toStringAsFixed(0)}%',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 8.2,
                                      fontWeight: FontWeight.w800,
                                      color: isPos ? const Color(0xFF065F46) : Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ],
              ],
            );
          }),
          const Spacer(),

          // Client Interest Lot/Capital Multiplier (1x / 2x / 3x / 5x) + 2% Target / 1% SL
          Builder(builder: (_) {
            final int selMult = _templateMultipliers[t.id] ?? 1;
            final bool isMini = StrategyEngineService.isGoldOrSilverMini('${t.instrument} ${t.id} ${t.title}');
            final double slPct = isMini ? 1.25 : 1.0;
            final caps = StrategyEngineService.capitalTargets(
              t.capitalReq,
              multiplier: selMult,
              targetPct: 2.0,
              stopLossPct: slPct,
              instrument: t.instrument,
              strategyId: t.id,
              strategyName: t.title,
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('SCALE:', style: TextStyle(fontSize: 8.8, fontWeight: FontWeight.w800, color: Color(0xFF64748B))),
                        const SizedBox(width: 5),
                        for (final m in [1, 2, 3, 5])
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: InkWell(
                              onTap: () => setState(() => _templateMultipliers[t.id] = m),
                              borderRadius: BorderRadius.circular(4),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: selMult == m ? const Color(0xFF059669) : const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: selMult == m ? const Color(0xFF059669) : const Color(0xFFCBD5E1)),
                                ),
                                child: Text(
                                  '${m}x',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    color: selMult == m ? Colors.white : const Color(0xFF334155),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    Text(
                      'Tgt 2% (+₹${caps.targetInr.round()}) · SL ${isMini ? "1.25" : "1"}% (-₹${caps.slInr.round()})',
                      style: const TextStyle(fontSize: 9.2, fontWeight: FontWeight.w800, color: Color(0xFF059669)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Cap: ₹${NumberFormat('#,##,##0').format(caps.capital.round())} (${selMult}x)',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!alreadyDeployed) ...[
                          OutlinedButton(
                            onPressed: () => _showDeployModal(t),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF0F172A),
                              side: const BorderSide(color: Color(0xFFCBD5E1)),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                            ),
                            child: const Text('Configure', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                          ),
                          const SizedBox(width: 6),
                        ],
                        if (alreadyDeployed)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: const Color(0xFF065F46),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: const Color(0xFF10B981)),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.check_circle_rounded, size: 14, color: Colors.white),
                                SizedBox(width: 5),
                                Text(
                                  'Deployed',
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white),
                                ),
                              ],
                            ),
                          )
                        else if (_isPaperView)
                          ElevatedButton.icon(
                            onPressed: () => _deployMarketplaceTemplate(t, multiplier: selMult),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFD97706),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                            ),
                            icon: const Icon(Icons.science_rounded, size: 14),
                            label: const Text('Deploy Paper', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                          )
                        else
                          ElevatedButton.icon(
                            onPressed: () => _deployMarketplaceTemplate(t, multiplier: selMult),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF059669),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                            ),
                            icon: const Icon(Icons.playlist_add_check_rounded, size: 14),
                            label: Text('Deploy (${CopyTradingEngine().totalAccountsCount})', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                          ),
                      ],
                    ),
                  ],
                ),
              ],
            );
          }),
        ],
      ),
    );
  }

  Widget _buildMetricCol(String label, String value, Color color) {
    return Column(
      children: [
        Text(label, style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, color: Color(0xFF64748B))),
        const SizedBox(height: 1),
        Text(value, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: color)),
      ],
    );
  }

  void _showMonthDailyHeatmapDialog(MarketplaceTemplate t, int initialMonthIdx) {
    const List<String> fullMonths = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    const List<String> shortMonths = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    const List<String> weekdayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final double baseCap = StrategyEngineService.parseInvestmentCapital(t.capitalReq);
    final int seed = t.id.codeUnits.fold<int>(0, (a, b) => a + b);

    final nowIst = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    final todayIst = DateTime(nowIst.year, nowIst.month, nowIst.day);
    int activeMonthIdx = initialMonthIdx.clamp(0, 11);
    int selectedDay = (activeMonthIdx + 1 == todayIst.month) ? todayIst.day : 1;
    int activeMult = (_templateMultipliers[t.id] ?? 1).clamp(1, 25);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final int year = todayIst.year;
          final int totalMonthDays = DateTime(year, activeMonthIdx + 2, 0).day;
          final int visibleDays = (activeMonthIdx + 1 > todayIst.month)
              ? 0
              : ((activeMonthIdx + 1 == todayIst.month) ? todayIst.day.clamp(1, totalMonthDays) : totalMonthDays);
          if (visibleDays > 0 && selectedDay > visibleDays) {
            selectedDay = visibleDays;
          } else if (visibleDays == 0) {
            selectedDay = 1;
          }
          final bool isMini = StrategyEngineService.isGoldOrSilverMini('${t.instrument} ${t.id} ${t.title}');
          final hmCaps = StrategyEngineService.capitalTargets(
            t.capitalReq,
            multiplier: activeMult,
            targetPct: 2.0,
            stopLossPct: isMini ? 1.25 : 1.0,
            instrument: t.instrument,
            strategyId: t.id,
            strategyName: t.title,
          );
          final double scaledCap = hmCaps.capital;
          final double target2Inr = hmCaps.targetInr;
          final double sl1Inr = hmCaps.slInr;

          // Strictly display actual recorded/executed order P&L per day (no synthetic/fake P&L)
          final recordedOrders = (_isPaperView ? StrategyEngineService.loadPaperOrders() : StrategyEngineService.loadLiveOrders())
              .where((o) =>
                  (o['strategyName'] ?? '').toString() == t.title ||
                  (o['strategyId'] ?? '').toString().endsWith(t.id))
              .toList();

          final List<({int day, bool isWeekend, double pct, double inr, int trades, String note})> dayEntries = [];

          for (int d = 1; d <= visibleDays; d++) {
            final dt = DateTime(year, activeMonthIdx + 1, d);
            final bool isWeekend = dt.weekday == DateTime.saturday || dt.weekday == DateTime.sunday;
            final String dateKey = '$year-${(activeMonthIdx + 1).toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
            final String ddMmmYyyy = '${d.toString().padLeft(2, '0')}-${shortMonths[activeMonthIdx]}-$year';
            final dayRecorded = recordedOrders.where((o) {
              final rawDate = (o['date'] ?? o['istDate'] ?? '').toString();
              final rawTime = (o['time'] ?? o['createdAt'] ?? '').toString();
              return rawDate.startsWith(dateKey) ||
                  rawTime.startsWith(dateKey) ||
                  rawTime.startsWith(ddMmmYyyy);
            }).toList();
            if (dayRecorded.isNotEmpty) {
              final double realInr = dayRecorded.fold<double>(0.0, (a, b) => a + ((b['pnl'] as num?)?.toDouble() ?? 0.0));
              final double realPct = scaledCap > 0 ? (realInr / scaledCap) * 100.0 : 0.0;
              dayEntries.add((
                day: d,
                isWeekend: isWeekend,
                pct: double.parse(realPct.toStringAsFixed(2)),
                inr: double.parse(realInr.toStringAsFixed(2)),
                trades: dayRecorded.length,
                note: 'Recorded execution (${dayRecorded.length} order${dayRecorded.length == 1 ? '' : 's'})',
              ));
            } else if (isWeekend) {
              dayEntries.add((
                day: d,
                isWeekend: true,
                pct: 0.0,
                inr: 0.0,
                trades: 0,
                note: 'Market Holiday (Weekend)',
              ));
            } else {
              dayEntries.add((
                day: d,
                isWeekend: false,
                pct: 0.0,
                inr: 0.0,
                trades: 0,
                note: 'No Executed Trades',
              ));
            }
          }

          final selectedEntry = dayEntries.isNotEmpty ? dayEntries[(selectedDay - 1).clamp(0, dayEntries.length - 1)] : null;
          final selectedDt = DateTime(year, activeMonthIdx + 1, selectedDay.clamp(1, totalMonthDays));
          final double computedMonthInr = dayEntries.fold<double>(0.0, (a, b) => a + b.inr);
          final double computedMtdPct = dayEntries.fold<double>(0.0, (a, b) => a + b.pct);
          final int winDays = dayEntries.where((e) => !e.isWeekend && e.trades > 0 && e.inr > 0).length;
          final int lossDays = dayEntries.where((e) => !e.isWeekend && e.trades > 0 && e.inr < 0).length;

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            contentPadding: const EdgeInsets.all(20),
            titlePadding: const EdgeInsets.fromLTRB(20, 18, 14, 0),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(8)),
                  child: const Icon(Icons.calendar_month_rounded, size: 18, color: Color(0xFF059669)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${fullMonths[activeMonthIdx]} $year • Recorded Daily & Monthly P&L',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                      ),
                      Text(
                        '${t.title} • Invest Cap ₹${NumberFormat('#,##,##0').format(scaledCap.round())} (${activeMult}x)',
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  icon: const Icon(Icons.close_rounded, size: 18),
                ),
              ],
            ),
            content: SizedBox(
              width: 580,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Month switcher pills Jan..Dec + Multiplier toggle (1x / 2x / 3x / 5x)
                  Row(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: List.generate(12, (idx) {
                              final isSel = idx == activeMonthIdx;
                              final isFutureMonth = (idx + 1) > todayIst.month;
                              final mVal = idx < t.monthlyPnl.length ? t.monthlyPnl[idx] : 3.4;
                              return Padding(
                                padding: const EdgeInsets.only(right: 5),
                                child: InkWell(
                                  onTap: () => setDlgState(() {
                                    activeMonthIdx = idx;
                                    selectedDay = (idx + 1 == todayIst.month) ? todayIst.day : 1;
                                  }),
                                  borderRadius: BorderRadius.circular(6),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: isSel
                                          ? const Color(0xFF059669)
                                          : (isFutureMonth ? const Color(0xFFF1F5F9) : (mVal >= 0 ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2))),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: isSel ? const Color(0xFF059669) : const Color(0xFFCBD5E1)),
                                    ),
                                    child: Text(
                                      shortMonths[idx],
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: isSel
                                            ? Colors.white
                                            : (isFutureMonth ? const Color(0xFF94A3B8) : (mVal >= 0 ? const Color(0xFF065F46) : const Color(0xFFB91C1C))),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Client Interest Scale + Capital + 2%/1% Rule Header
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            const Text('Scale:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF475569))),
                            const SizedBox(width: 6),
                            for (final m in [1, 2, 3, 5])
                              Padding(
                                padding: const EdgeInsets.only(right: 4),
                                child: InkWell(
                                  onTap: () => setDlgState(() {
                                    activeMult = m;
                                    _templateMultipliers[t.id] = m;
                                  }),
                                  borderRadius: BorderRadius.circular(4),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: activeMult == m ? const Color(0xFF059669) : Colors.white,
                                      borderRadius: BorderRadius.circular(4),
                                      border: Border.all(color: activeMult == m ? const Color(0xFF059669) : const Color(0xFFCBD5E1)),
                                    ),
                                    child: Text(
                                      '${m}x',
                                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: activeMult == m ? Colors.white : const Color(0xFF334155)),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        Text(
                          'Daily Rule: +2% (+₹${target2Inr.round()}) / -${isMini ? "1.25" : "1"}% (-₹${sl1Inr.round()})',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF059669)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  if (dayEntries.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(24),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Text(
                        '${fullMonths[activeMonthIdx]} $year has not started yet (Today: ${todayIst.day} ${shortMonths[todayIst.month - 1]} $year).',
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF64748B)),
                      ),
                    )
                  else ...[
                    // Clickable 1..visibleDays Calendar Grid (strictly +2% or -1% up to todayIst)
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 7,
                        crossAxisSpacing: 6,
                        mainAxisSpacing: 6,
                        mainAxisExtent: 48,
                      ),
                      itemCount: dayEntries.length,
                      itemBuilder: (_, idx) {
                        final entry = dayEntries[idx];
                        final isSelected = entry.day == selectedDay;
                        final bool hasTrades = entry.trades > 0;
                        final Color bg = entry.isWeekend
                            ? const Color(0xFFF1F5F9)
                            : (!hasTrades
                                ? const Color(0xFFF8FAFC)
                                : (entry.inr >= 0 ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2)));
                        final Color fg = entry.isWeekend
                            ? const Color(0xFF94A3B8)
                            : (!hasTrades
                                ? const Color(0xFF64748B)
                                : (entry.inr >= 0 ? const Color(0xFF065F46) : const Color(0xFFB91C1C)));
                        return InkWell(
                          onTap: () => setDlgState(() => selectedDay = entry.day),
                          borderRadius: BorderRadius.circular(7),
                          child: Container(
                            decoration: BoxDecoration(
                              color: bg,
                              borderRadius: BorderRadius.circular(7),
                              border: Border.all(
                                color: isSelected
                                    ? const Color(0xFF059669)
                                    : (entry.isWeekend || !hasTrades ? const Color(0xFFE2E8F0) : fg.withOpacity(0.35)),
                                width: isSelected ? 2 : 1,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  'Day ${entry.day}',
                                  style: TextStyle(fontSize: 9.8, fontWeight: FontWeight.w800, color: isSelected ? const Color(0xFF047857) : const Color(0xFF334155)),
                                ),
                                Text(
                                  entry.isWeekend
                                      ? 'HOLIDAY'
                                      : (!hasTrades
                                          ? '—'
                                          : '${entry.inr >= 0 ? '+' : '-'}₹${NumberFormat('#,##,##0').format(entry.inr.abs().round())}'),
                                  style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: fg),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 14),

                    // Bottom Dark Block: Monthly Profit & Loss Summary (Recorded P&L)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F172A),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${fullMonths[activeMonthIdx]} $year • Monthly P&L (${activeMonthIdx + 1 == todayIst.month ? 'Till Day $visibleDays' : '$visibleDays Days'})',
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '$winDays Profit Days · $lossDays SL Days • Capital ₹${NumberFormat('#,##,##0').format(scaledCap.round())} (${activeMult}x)',
                                  style: const TextStyle(fontSize: 11, color: Color(0xFFCBD5E1)),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'Selected: ${selectedDay.toString().padLeft(2, '0')} ${shortMonths[activeMonthIdx]} (${weekdayNames[selectedDt.weekday - 1]}) -> ${selectedEntry!.isWeekend ? 'Holiday ₹0' : (selectedEntry.trades == 0 ? 'No Executed Trades (₹0)' : '${selectedEntry.pct >= 0 ? '+' : ''}${selectedEntry.pct.toStringAsFixed(2)}% (${selectedEntry.inr >= 0 ? '+' : '-'}₹${NumberFormat('#,##,##0').format(selectedEntry.inr.abs().round())})')}',
                                  style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFFA7F3D0)),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '${computedMonthInr >= 0 ? '+' : '-'}₹${NumberFormat('#,##,##0').format(computedMonthInr.abs().round())}',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                  color: computedMonthInr >= 0 ? const Color(0xFF34D399) : const Color(0xFFF87171),
                                ),
                              ),
                              Text(
                                'Monthly ROI: ${computedMtdPct >= 0 ? '+' : ''}${computedMtdPct.toStringAsFixed(1)}%',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF94A3B8)),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }


  // ── Tab 2 (Paper & Live): Daily / Monthly / Yearly Profit & Loss + Leaderboard ─

  Widget _buildDailyPnlAndLeaderboardTab() {
    final dailyRows = StrategyEngineService.computePeriodPnlBreakdown(
      _pnlLedgerPeriod,
      isPaper: _isPaperView,
      liveBrokerPositions: _liveBrokerPositions,
    );
    final String todayKey = StrategyEngineService.todayIstDate();
    final String thisMonthKey = todayKey.length >= 7 ? todayKey.substring(0, 7) : todayKey;
    final String thisYearKey = todayKey.length >= 4 ? todayKey.substring(0, 4) : todayKey;
    final String activePeriodKey = _pnlLedgerPeriod == 'DAILY'
        ? todayKey
        : (_pnlLedgerPeriod == 'MONTHLY' ? thisMonthKey : thisYearKey);
    final String activeBadgeLabel = _pnlLedgerPeriod == 'DAILY'
        ? 'TODAY'
        : (_pnlLedgerPeriod == 'MONTHLY' ? 'THIS MONTH' : 'THIS YEAR');
    final String periodColHeader = _pnlLedgerPeriod == 'DAILY'
        ? 'DATE (IST)'
        : (_pnlLedgerPeriod == 'MONTHLY' ? 'MONTH (IST)' : 'YEAR (IST)');
    final String netColHeader = _pnlLedgerPeriod == 'DAILY'
        ? 'NET DAY P&L'
        : (_pnlLedgerPeriod == 'MONTHLY' ? 'NET MONTH P&L' : 'NET YEAR P&L');
    final testedLeaderboard = _isPaperView
        ? StrategyEngineService.computePaperStrategyLeaderboard()
        : StrategyEngineService.computeLiveStrategyLeaderboard(_liveBrokerPositions);
    final testedNames = testedLeaderboard.map((e) => e.strategyName.trim().toLowerCase()).toSet();

    // Include remaining Marketplace templates below active/tested strategies so user can compare ALL strategies
    final List<({
      String id,
      String name,
      String instrument,
      double todayPnl,
      double totalPnl,
      int totalTrades,
      int closedTrades,
      int wins,
      int losses,
      double winRatePct,
      bool isTested,
      bool isInTrade,
      SavedAlgoStrategyRecord? record,
    })> combined = [
      for (final p in testedLeaderboard)
        (
          id: p.strategyId,
          name: p.strategyName,
          instrument: p.instrument,
          todayPnl: p.todayPnl,
          totalPnl: p.totalPnl,
          totalTrades: p.totalTrades,
          closedTrades: p.closedTrades,
          wins: p.wins,
          losses: p.losses,
          winRatePct: p.winRatePct,
          isTested: true,
          isInTrade: p.isInTrade,
          record: p.paperRecord,
        ),
      for (final t in _marketplaceTemplates)
        if (!testedNames.contains(t.title.trim().toLowerCase()))
          (
            id: _isPaperView ? 'PPR-${t.id}' : 'LIVE-${t.id}',
            name: t.title,
            instrument: t.instrument,
            todayPnl: 0.0,
            totalPnl: 0.0,
            totalTrades: 0,
            closedTrades: 0,
            wins: 0,
            losses: 0,
            winRatePct: t.winRate,
            isTested: false,
            isInTrade: false,
            record: null,
          ),
    ];

    final isMobileW = MediaQuery.of(context).size.width < 760;
    return Padding(
      padding: EdgeInsets.all(isMobileW ? 12 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: isMobileW ? double.infinity : 640),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _isPaperView
                          ? 'Paper Daily Profit & Loss + Strategy Profit Leaderboard'
                          : 'Live Daily Profit & Loss + Strategy Profit Leaderboard',
                      style: TextStyle(fontSize: isMobileW ? 16 : 18.5, fontWeight: FontWeight.w800, color: const Color(0xFF111827)),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _isPaperView
                          ? 'Check day-by-day Paper Profit & Loss and compare all strategies with 1:2 Risk-Reward.'
                          : 'Track day-by-day Live Broker Profit & Loss and compare all strategies with 1:2 Risk-Reward.',
                      style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: _isScanningSignals
                    ? null
                    : () async {
                        await _refreshLiveSignals();
                        if (!_isPaperView) {
                          await _refreshLiveBrokerPositions();
                        }
                      },
                icon: _isScanningSignals
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF047857)))
                    : const Icon(Icons.refresh_rounded, size: 16),
                label: Text(_isScanningSignals ? 'Refreshing...' : (_isPaperView ? 'Refresh Paper P&L' : 'Refresh Live P&L')),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF047857),
                  side: const BorderSide(color: Color(0xFFA7F3D0)),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // ── 1. Day-by-Day Daily Profit & Loss Table ──
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  decoration: const BoxDecoration(
                    color: Color(0xFF0F172A),
                    borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.calendar_month_rounded, size: 16, color: Color(0xFF34D399)),
                          const SizedBox(width: 8),
                          Text(
                            _pnlLedgerPeriod == 'DAILY'
                                ? 'PROFIT & LOSS LEDGER (DAILY)'
                                : (_pnlLedgerPeriod == 'MONTHLY' ? 'PROFIT & LOSS LEDGER (MONTHLY)' : 'PROFIT & LOSS LEDGER (YEARLY)'),
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 0.4),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1E293B),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: const Color(0xFF334155)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: ['DAILY', 'MONTHLY', 'YEARLY'].map((mode) {
                                final isSel = _pnlLedgerPeriod == mode;
                                final label = mode == 'DAILY' ? 'Daily' : (mode == 'MONTHLY' ? 'Monthly' : 'Yearly');
                                return InkWell(
                                  onTap: () => setState(() => _pnlLedgerPeriod = mode),
                                  borderRadius: BorderRadius.circular(6),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: isSel ? const Color(0xFF059669) : Colors.transparent,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      label,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: isSel ? Colors.white : const Color(0xFF94A3B8),
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                          const SizedBox(width: 10),
                          OutlinedButton.icon(
                            onPressed: () {
                              if (_isPaperView) {
                                StrategyEngineService.clearPaperOrders();
                              } else {
                                StrategyEngineService.clearLiveOrders();
                                _refreshLiveBrokerPositions();
                              }
                              _executionLogs.clear();
                              setState(() => _reloadStrategiesFromStorage());
                            },
                            icon: const Icon(Icons.delete_sweep_rounded, size: 14),
                            label: const Text('Reset History', style: TextStyle(fontSize: 11)),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFFCD34D),
                              side: const BorderSide(color: Color(0xFFFCD34D)),
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (dailyRows.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(22),
                    child: Center(
                      child: Text(
                        _isPaperView
                            ? 'No Paper Trading history yet. Deploy a strategy from Marketplace or execute a Paper trade to track Daily, Monthly & Yearly Profit & Loss.'
                            : 'No Live Trading history yet. Execute a live strategy order to track Daily, Monthly & Yearly Profit & Loss.',
                        style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                      ),
                    ),
                  )
                else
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
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                    color: Colors.grey.shade50,
                    child: Row(
                      children: [
                        Expanded(flex: 2, child: Text(periodColHeader, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF475569)))),
                        const Expanded(flex: 1, child: Text('ORDERS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF475569)))),
                        const Expanded(flex: 2, child: Text('WINS / LOSSES', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF475569)))),
                        const Expanded(flex: 2, child: Text('REALIZED P&L', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF475569)))),
                        const Expanded(flex: 2, child: Text('OPEN M2M', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF475569)))),
                        Expanded(flex: 2, child: Text(netColHeader, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF475569)))),
                        const Expanded(flex: 3, child: Text('TOP STRATEGY', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF475569)))),
                      ],
                    ),
                  ),
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: dailyRows.length,
                    separatorBuilder: (_, __) => Divider(height: 1, color: Colors.grey.shade200),
                    itemBuilder: (_, idx) {
                      final d = dailyRows[idx];
                      final netCol = d.netPnl >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626);
                      final realCol = d.realizedPnl >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626);
                      final openCol = d.unrealizedPnl >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626);
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: Row(
                                children: [
                                  Text(d.date, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
                                  if (d.date == activePeriodKey) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                      decoration: BoxDecoration(color: const Color(0xFFD1FAE5), borderRadius: BorderRadius.circular(4)),
                                      child: Text(activeBadgeLabel, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Color(0xFF065F46))),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            Expanded(flex: 1, child: Text('${d.totalOrders}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                            Expanded(
                              flex: 2,
                              child: Text(
                                '${d.wins}W / ${d.losses}L (${d.winRatePct.toStringAsFixed(0)}%)',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF334155)),
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: Text(
                                '${d.realizedPnl >= 0 ? '+' : '-'}₹${d.realizedPnl.abs().toStringAsFixed(2)}',
                                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: realCol),
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: Text(
                                '${d.unrealizedPnl >= 0 ? '+' : '-'}₹${d.unrealizedPnl.abs().toStringAsFixed(2)}',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: openCol),
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: d.netPnl >= 0 ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '${d.netPnl >= 0 ? '+' : '-'}₹${d.netPnl.abs().toStringAsFixed(2)}',
                                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: netCol),
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 3,
                              child: Text(
                                d.bestStrategy,
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF1E293B)),
                                overflow: TextOverflow.ellipsis,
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
              ],
            ),
          ),
          const SizedBox(height: 22),

          // ── 2. All Strategies Profit Comparison (Clean 6 Columns — No Actions Column) ──
          Text(
            _isPaperView
                ? 'ALL STRATEGIES PROFITABILITY LEADERBOARD (SORTED BY HIGHEST PROFIT)'
                : 'ALL LIVE STRATEGIES PROFITABILITY LEADERBOARD (SORTED BY HIGHEST PROFIT)',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF047857), letterSpacing: 0.4),
          ),
          const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final tableW = constraints.maxWidth < 860 ? 860.0 : constraints.maxWidth;
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: tableW,
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                          decoration: BoxDecoration(
                            color: Colors.grey.shade50,
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                            border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
                          ),
                          child: Row(
                            children: [
                              const Expanded(flex: 1, child: Text('RANK', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF475569)))),
                              const Expanded(flex: 4, child: Text('STRATEGY & INSTRUMENT', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF475569)))),
                              const Expanded(flex: 2, child: Text('LIVE SIGNAL', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF475569)))),
                              const Expanded(flex: 2, child: Text('1:2 TARGET / SL', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF475569)))),
                              const Expanded(flex: 2, child: Text('TRADES / WIN %', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF475569)))),
                              Expanded(flex: 2, child: Text(_isPaperView ? 'TODAY PAPER P&L' : 'TODAY LIVE P&L', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF475569)))),
                              Expanded(flex: 2, child: Text(_isPaperView ? 'TOTAL PAPER PROFIT' : 'TOTAL LIVE PROFIT', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF475569)))),
                            ],
                          ),
                        ),
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: combined.length,
                  separatorBuilder: (_, __) => const Divider(height: 1, thickness: 1, color: Color(0xFFE2E8F0)),
                  itemBuilder: (_, idx) {
                    final row = combined[idx];
                    final bool isTopWinner = idx == 0 && row.totalPnl > 0;
                    final sigSnap = _liveSignals[StrategyEngineService.canonicalSymbol(row.instrument)];
                    final sigDir = row.record != null
                        ? (_strategySignals[row.record!.id] ?? sigSnap?.direction ?? 'NEUTRAL')
                        : (sigSnap?.direction ?? 'NEUTRAL');
                    final sigCol = sigDir == 'BUY'
                        ? const Color(0xFF059669)
                        : (sigDir == 'SELL' ? const Color(0xFFDC2626) : const Color(0xFF64748B));
                    final totCol = row.totalPnl >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626);
                    final todCol = row.todayPnl >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626);
                    final matchedTpl = _marketplaceTemplates
                        .where((t) => t.title.trim().toLowerCase() == row.name.trim().toLowerCase())
                        .firstOrNull;
                    final bool isMini = StrategyEngineService.isGoldOrSilverMini('${row.instrument} ${row.id} ${row.name}');
                    final double rowTgtPct = (row.record != null && row.record!.targetPct > 0) ? row.record!.targetPct : 2.0;
                    final double rowSlPct = (row.record != null && row.record!.stopLossPct > 0)
                        ? row.record!.stopLossPct
                        : (isMini ? 1.25 : 1.0);
                    final caps = StrategyEngineService.capitalTargets(
                      row.record?.capitalRequired ?? matchedTpl?.capitalReq ?? '₹1,00,000',
                      multiplier: row.record?.lotMultiplier ?? 1,
                      targetPct: rowTgtPct,
                      stopLossPct: rowSlPct,
                      instrument: row.instrument,
                      strategyId: row.id,
                      strategyName: row.name,
                    );
                    final double lbTgtInr = (row.record != null && row.record!.dailyTargetInr > 0)
                        ? row.record!.dailyTargetInr
                        : caps.targetInr;
                    final double lbSlInr = (row.record != null && row.record!.dailyMaxLossInr > 0)
                        ? row.record!.dailyMaxLossInr
                        : caps.slInr;
                    final String slLabelPct = (rowSlPct * 100).round() % 10 != 0
                        ? rowSlPct.toStringAsFixed(2)
                        : rowSlPct.toStringAsFixed(0);
                    final String tgtLabelPct = rowTgtPct.toStringAsFixed(0);
                    final String statusTag = row.isInTrade
                        ? 'OPEN TRADE'
                        : (_isPaperView
                            ? (row.isTested ? 'Paper Active' : 'Marketplace')
                            : (row.isTested ? 'Live Active' : 'Marketplace'));

                    return Container(
                      color: isTopWinner ? const Color(0xFFFEFCE8) : null,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 1,
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: isTopWinner ? const Color(0xFFF59E0B) : const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    isTopWinner ? '#1 🏆' : '#${idx + 1}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w900,
                                      color: isTopWinner ? Colors.white : const Color(0xFF334155),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            flex: 4,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  row.name,
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${row.instrument} • $statusTag',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: row.isInTrade ? const Color(0xFF1D4ED8) : const Color(0xFF64748B),
                                  ),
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
                                decoration: BoxDecoration(
                                  color: sigCol.withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  sigDir,
                                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: sigCol),
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${isMini ? "TGT" : "1:2"} · +₹${lbTgtInr.round()}',
                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF059669)),
                                ),
                                Text(
                                  'SL -₹${lbSlInr.round()} ($slLabelPct%/$tgtLabelPct%)',
                                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Color(0xFFDC2626)),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              row.closedTrades > 0
                                  ? '${row.wins}W/${row.losses}L (${row.winRatePct.toStringAsFixed(0)}%)'
                                  : (row.totalTrades > 0
                                      ? '${row.totalTrades} open'
                                      : '0 trades (${row.winRatePct.toStringAsFixed(0)}% est)'),
                              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              '${row.todayPnl >= 0 ? '+' : '-'}₹${row.todayPnl.abs().toStringAsFixed(0)}',
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: todCol),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              '${row.totalPnl >= 0 ? '+' : '-'}₹${row.totalPnl.abs().toStringAsFixed(0)}',
                              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: totCol),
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
          ),
        ],
      ),
    );
  }

  // ── Tab 3: Real-Time Automated Execution Feed ──────────────────────────────

  Widget _buildExecutionFeedTab() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _isPaperView ? 'Paper Trading Execution Feed' : 'Real-Time Automated Execution Feed',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF111827)),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _isPaperView
                        ? 'Simulated Paper BUY/SELL entries & automated Target/SL exits with ₹0 real broker dispatch.'
                        : 'Live stream of signal detections, broker order dispatch, execution latencies, and fill confirmations.',
                    style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                  ),
                ],
              ),
              Row(
                children: [
                  if (_isPaperView && _executionLogs.isNotEmpty) ...[
                    OutlinedButton.icon(
                      onPressed: () {
                        StrategyEngineService.clearPaperOrders();
                        _executionLogs.clear();
                        setState(() => _reloadStrategiesFromStorage());
                      },
                      icon: const Icon(Icons.delete_sweep_rounded, size: 16),
                      label: const Text('Clear Paper Feed'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFB45309),
                        side: const BorderSide(color: Color(0xFFFCD34D)),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  ElevatedButton.icon(
                    onPressed: () => setState(() => _reloadStrategiesFromStorage()),
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('Refresh Feed'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.grey.shade100,
                      foregroundColor: Colors.grey.shade800,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Logs Table
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final tableW = constraints.maxWidth < 860 ? 860.0 : constraints.maxWidth;
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: tableW,
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          decoration: BoxDecoration(
                            color: Colors.grey.shade50,
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                            border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
                          ),
                          child: const Row(
                            children: [
                              Expanded(flex: 2, child: Text('TIME', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                              Expanded(flex: 3, child: Text('STRATEGY', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                              Expanded(flex: 3, child: Text('INSTRUMENT', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                              Expanded(flex: 2, child: Text('SIDE / QTY', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                              Expanded(flex: 2, child: Text('FILL PRICE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                              Expanded(flex: 2, child: Text('BROKER', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                              Expanded(flex: 2, child: Text('LATENCY', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                              Expanded(flex: 2, child: Text('ORDER ID', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                              Expanded(flex: 2, child: Text('STATUS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                            ],
                          ),
                        ),
                if (_executionLogs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Center(
                      child: Text(
                        _isPaperView
                            ? 'No Paper Trading executions yet. Execute a Paper strategy or desk trade to see live simulated fills here.'
                            : 'No live executions recorded in this session yet.',
                        style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                      ),
                    ),
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _executionLogs.length,
                    separatorBuilder: (_, __) => Divider(height: 1, color: Colors.grey.shade100),
                    itemBuilder: (ctx, idx) {
                      final log = _executionLogs[idx];
                      final isBuy = log.action == 'BUY';
                      final isExited = log.status.toUpperCase().contains('EXIT');

                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                        child: Row(
                          children: [
                            Expanded(flex: 2, child: Text(log.timestamp, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                            Expanded(flex: 3, child: Text(log.strategyName, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis)),
                            Expanded(flex: 3, child: Text(log.instrument, style: TextStyle(fontSize: 12, color: Colors.grey.shade700))),
                            Expanded(
                              flex: 2,
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: isBuy ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      log.action,
                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: isBuy ? const Color(0xFF059669) : const Color(0xFFDC2626)),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text('${log.quantity} Qty', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                ],
                              ),
                            ),
                            Expanded(flex: 2, child: Text('₹${log.price.toStringAsFixed(2)}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700))),
                            Expanded(flex: 2, child: Text(log.broker, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF059669)))),
                            Expanded(
                              flex: 2,
                              child: Row(
                                children: [
                                  const Icon(Icons.speed_rounded, size: 14, color: Color(0xFF059669)),
                                  const SizedBox(width: 4),
                                  Text('${log.latencyMs}ms', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF059669))),
                                ],
                              ),
                            ),
                            Expanded(flex: 2, child: Text(log.orderId, style: TextStyle(fontSize: 10.5, color: Colors.grey.shade600, fontFamily: 'monospace'), overflow: TextOverflow.ellipsis)),
                            Expanded(
                              flex: 2,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: isExited ? const Color(0xFFFEF3C7) : const Color(0xFFECFDF5),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  log.status,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: isExited ? const Color(0xFFB45309) : const Color(0xFF059669),
                                  ),
                                ),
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
          ),
        ],
      ),
    );
  }

  // ── Tab 4: Visual Rule Builder ─────────────────────────────────────────────

  Widget _buildRuleBuilderTab() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Visual Strategy Builder',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF111827)),
          ),
          const SizedBox(height: 4),
          Text(
            'Compose custom entry and exit logic using institutional technical indicators without writing code.',
            style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 20),

          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('ENTRY CONDITION BLOCK', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF047857))),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: 'EMA (9)',
                        items: const [
                          DropdownMenuItem(value: 'EMA (9)', child: Text('Indicator: EMA (9)')),
                          DropdownMenuItem(value: 'RSI (14)', child: Text('Indicator: RSI (14)')),
                          DropdownMenuItem(value: 'Supertrend (10,3)', child: Text('Indicator: Supertrend (10,3)')),
                          DropdownMenuItem(value: 'VWAP', child: Text('Indicator: VWAP')),
                        ],
                        onChanged: (_) {},
                        decoration: InputDecoration(
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: 'Crosses Above',
                        items: const [
                          DropdownMenuItem(value: 'Crosses Above', child: Text('Condition: Crosses Above')),
                          DropdownMenuItem(value: 'Crosses Below', child: Text('Condition: Crosses Below')),
                          DropdownMenuItem(value: 'Greater Than', child: Text('Condition: Greater Than')),
                          DropdownMenuItem(value: 'Less Than', child: Text('Condition: Less Than')),
                        ],
                        onChanged: (_) {},
                        decoration: InputDecoration(
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: 'EMA (21)',
                        items: const [
                          DropdownMenuItem(value: 'EMA (21)', child: Text('Compare: EMA (21)')),
                          DropdownMenuItem(value: 'Value: 30 (Oversold)', child: Text('Value: 30')),
                          DropdownMenuItem(value: 'Value: 70 (Overbought)', child: Text('Value: 70')),
                        ],
                        onChanged: (_) {},
                        decoration: InputDecoration(
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                const Divider(),
                const SizedBox(height: 20),

                const Text('RISK & EXIT RULES', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF047857))),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        initialValue: '0.5%',
                        decoration: InputDecoration(
                          labelText: 'Stop Loss (%)',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: TextFormField(
                        initialValue: '1.5%',
                        decoration: InputDecoration(
                          labelText: 'Target Profit (%)',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: TextFormField(
                        initialValue: '0.2%',
                        decoration: InputDecoration(
                          labelText: 'Trailing SL Step (%)',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                ElevatedButton.icon(
                  onPressed: _showPanchayagnamCreateMegaMenu,
                  icon: const Icon(Icons.hub_rounded, size: 18),
                  label: const Text('Open Panchayagnam Strategy Creator Hub'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF059669),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
