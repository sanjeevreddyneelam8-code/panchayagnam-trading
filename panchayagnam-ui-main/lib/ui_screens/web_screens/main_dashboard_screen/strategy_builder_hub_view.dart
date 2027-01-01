import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../service/copy_trading_engine.dart';
import '../../../service/live_market_data_service.dart';
import '../../../service/pine_script_interpreter.dart';
import '../../../service/strategy_engine_service.dart';
import '../../../service/theme_mode_service.dart';
import '../../../reusable_widets/copy_trade_receipt_dialog.dart';
import 'options_chain_view.dart';

class StrategyBuilderHubView extends StatefulWidget {
  const StrategyBuilderHubView({super.key});

  @override
  State<StrategyBuilderHubView> createState() => _StrategyBuilderHubViewState();
}

class _StrategyBuilderHubViewState extends State<StrategyBuilderHubView> {
  int _activeBuilderTab = 0; // 0: Build with AI, 1: Visual Rule Builder, 2: Program / Pine Script, 3: Multi-Leg Options, 4: Pre-Built Templates

  // AI Builder State
  final TextEditingController _aiPromptCtrl = TextEditingController(
    text: 'Buy Reliance on 5m EMA 9/21 crossover with 1% SL and 2% target',
  );
  bool _isGenerating = false;
  bool _isBacktestingVisual = false;

  // Visual Rule Builder State
  String _selectedInstrument = 'RELIANCE-EQ';
  String _selectedTimeframe = '5m';
  late final TextEditingController _entryCtrl1 =
      TextEditingController(text: '9 EMA crosses above 21 EMA');
  late final TextEditingController _entryCtrl2 =
      TextEditingController(text: 'RSI(14) > 55');
  late final TextEditingController _stopLossCtrl =
      TextEditingController(text: '1.0');
  late final TextEditingController _targetCtrl =
      TextEditingController(text: '2.0');

  // Program / Pine Script Builder State
  final TextEditingController _progSymbolCtrl = TextEditingController(text: 'RELIANCE');
  String _progTimeframe = '5m';
  String _progProductType = 'INTRADAY';
  int _progQty = 1;
  bool _isRunningProgram = false;
  bool _isExecutingProgram = false;
  PineExecutionResult? _progResult;
  double _progResolvedLtp = 0.0;
  final TextEditingController _progCodeCtrl = TextEditingController(
    text: '//@version=5\n'
        'strategy("EMA 9/21 Auto Buy/Sell", overlay=true)\n'
        'fast = ta.ema(close, 9)\n'
        'slow = ta.ema(close, 21)\n'
        'if ta.crossover(fast, slow)\n'
        '    strategy.entry("Buy", strategy.long)\n'
        'if ta.crossunder(fast, slow)\n'
        '    strategy.entry("Sell", strategy.short)',
  );

  @override
  void dispose() {
    _aiPromptCtrl.dispose();
    _entryCtrl1.dispose();
    _entryCtrl2.dispose();
    _stopLossCtrl.dispose();
    _targetCtrl.dispose();
    _progSymbolCtrl.dispose();
    _progCodeCtrl.dispose();
    super.dispose();
  }

  Future<void> _generateAiStrategy() async {
    if (_isGenerating) return;
    setState(() => _isGenerating = true);
    try {
      final spec = await StrategyEngineService.compileAndBacktestPrompt(_aiPromptCtrl.text);
      if (!mounted) return;
      setState(() => _isGenerating = false);
      _showCompiledSpecDialog(spec);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isGenerating = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Strategy compilation error: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    }
  }

  void _saveSpecToMyStrategies(CompiledStrategySpec spec) {
    final nowStr = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final id = 'USR-${DateTime.now().millisecondsSinceEpoch % 100000}';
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
    final int safeQty = spec.exchange == 'MCX' ? 1 : spec.lotSize;
    final bool isArmed = StrategyEngineService.isAutoExecuteArmed(isPaper: false);
    StrategyEngineService.saveStrategy(SavedAlgoStrategyRecord(
      id: id,
      name: spec.name,
      instrument: spec.tradableSymbol,
      timeframe: '${spec.timeframe} · Live',
      strategyType: '${spec.side} · ${spec.productType}',
      indicatorRule: '${spec.ruleSummary} • Target +${safeTgtPct.toStringAsFixed(1)}% (+₹${caps.targetInr.round()}) / SL -${safeSlPct.toStringAsFixed(isMini ? 2 : 1)}% (-₹${caps.slInr.round()})',
      qty: safeQty,
      exchange: spec.exchange,
      stopLossPct: safeSlPct,
      targetPct: safeTgtPct,
      dailyTargetInr: caps.targetInr,
      dailyMaxLossInr: caps.slInr,
      status: isArmed ? 'PAUSED' : 'RUNNING',
      winRate: spec.backtest.winRatePct,
      capitalRequired: safeCapStr,
      createdAt: nowStr,
    ));
  }

  void _showCompiledSpecDialog(CompiledStrategySpec spec) {
    final bt = spec.backtest;
    final retColor = bt.netReturnPct >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.auto_awesome_rounded, color: Color(0xFF2563EB)),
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
                child: Text('Rule: "${spec.ruleSummary}"', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF334155))),
              ),
              const SizedBox(height: 14),
              const Text('Live Resolved Instrument & Backtest Results (Real Exchange Candles):', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
              const SizedBox(height: 8),
              _buildParamRow('Tradable Target', '${spec.tradableSymbol} (${spec.exchange})'),
              _buildParamRow('Side & Product', '${spec.side} · ${spec.productType} · ${spec.timeframe}'),
              _buildParamRow('Live Market LTP', spec.liveLtp > 0 ? '₹${spec.liveLtp.toStringAsFixed(2)} (Lot ${spec.lotSize})' : 'Fetching on order'),
              _buildParamRow('Risk Config', 'SL ${spec.stopLossPct.toStringAsFixed(1)}% · Target ${spec.targetPct.toStringAsFixed(1)}%'),
              const Divider(height: 16),
              _buildParamRow('Candles Tested', '${bt.candlesTested} bars (${bt.dateRange})'),
              _buildParamRow('Historical Signals', '${bt.totalTrades} trades (${bt.wins} wins)'),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Measured Backtest', style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B))),
                    Text(
                      'ROI ${bt.netReturnPct >= 0 ? '+' : ''}${bt.netReturnPct.toStringAsFixed(2)}% · Win ${bt.winRatePct.toStringAsFixed(1)}% · Max DD -${bt.maxDrawdownPct.toStringAsFixed(2)}%',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: retColor),
                    ),
                  ],
                ),
              ),
              _buildParamRow('Profit Factor / Sharpe', '${bt.profitFactor.toStringAsFixed(2)} · Sharpe ${bt.sharpeEstimate.toStringAsFixed(2)}'),
              _buildParamRow('Demat Replication', '${CopyTradingEngine().totalAccountsCount} Connected Brokers'),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          OutlinedButton.icon(
            onPressed: () {
              _saveSpecToMyStrategies(spec);
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Saved "${spec.name}" to Deployed Strategies! Open Algo Strategies to manage it.'),
                  backgroundColor: const Color(0xFF2563EB),
                ),
              );
            },
            icon: const Icon(Icons.bookmark_add_rounded, size: 16),
            label: const Text('Save Strategy'),
          ),
          ElevatedButton.icon(
            onPressed: () async {
              _saveSpecToMyStrategies(spec);
              Navigator.pop(ctx);
              final engine = CopyTradingEngine()..syncWithStorage();
              final execLtp = spec.liveLtp > 0
                  ? spec.liveLtp
                  : (LiveMarketDataService().getQuote(spec.underlying)?.ltp ?? 0.0);
              final isOpt = spec.exchange == 'NFO' || spec.exchange == 'BFO' || spec.exchange == 'MCX';
              final int safeExecQty = spec.exchange == 'MCX' ? 1 : spec.lotSize;
              final result = await engine.replicateTrade(
                symbol: spec.tradableSymbol,
                side: spec.side,
                baseQty: safeExecQty,
                price: execLtp,
                orderType: isOpt ? 'LIMIT' : 'MARKET',
                productType: spec.productType,
                lotSize: safeExecQty,
                exchange: spec.exchange,
              );
              if (mounted) {
                CopyTradeReceiptDialog.show(context, result);
              }
            },
            icon: const Icon(Icons.rocket_launch_rounded, size: 16),
            label: Text('Execute Live (${CopyTradingEngine().totalAccountsCount} Brokers)'),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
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

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: ThemeModeService.isDarkModeNotifier,
      builder: (context, isDark, _) {
        final bgColor = isDark ? const Color(0xFF090D16) : const Color(0xFFF8FAFC);
        final cardColor = isDark ? const Color(0xFF111827) : Colors.white;
        final borderColor = isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
        final textColor = isDark ? Colors.white : const Color(0xFF111827);
        final subTextColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

        final bool isMobileW = MediaQuery.of(context).size.width < 760;

        return Scaffold(
          backgroundColor: bgColor,
          body: SingleChildScrollView(
            padding: EdgeInsets.all(isMobileW ? 14 : 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: isMobileW ? double.infinity : 760),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Build New Algorithmic Strategy', style: TextStyle(fontSize: isMobileW ? 18.5 : 22, fontWeight: FontWeight.w900, color: textColor)),
                          const SizedBox(height: 4),
                          Text('Create, backtest, and deploy high-frequency quantitative strategies across ${CopyTradingEngine().totalAccountsCount} connected brokers.', style: TextStyle(fontSize: isMobileW ? 12 : 13, color: subTextColor)),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(6), border: Border.all(color: const Color(0xFFA7F3D0))),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.bolt_rounded, size: 15, color: Color(0xFF059669)),
                          SizedBox(width: 4),
                          Text('Direct Broker Execution Engine', style: TextStyle(color: Color(0xFF065F46), fontSize: 11.5, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // 5 Builder Mode Selector Cards (2-column grid on mobile so labels never wrap vertically, 5-across on desktop)
                LayoutBuilder(
                  builder: (context, constraints) {
                    final maxW = constraints.maxWidth;
                    if (maxW >= 760) {
                      return Row(
                        children: [
                          Expanded(child: _buildModeCard(0, '🤖 Build with AI', 'Plain-English Prompt', Icons.auto_awesome_rounded, const Color(0xFF2563EB))),
                          const SizedBox(width: 12),
                          Expanded(child: _buildModeCard(1, '🧩 Visual Rules', 'No-Code Condition Blocks', Icons.dashboard_customize_rounded, const Color(0xFF059669))),
                          const SizedBox(width: 12),
                          Expanded(child: _buildModeCard(2, '💻 Program / Pine Code', 'Write Script & Auto-Buy', Icons.code_rounded, const Color(0xFF0EA5E9))),
                          const SizedBox(width: 12),
                          Expanded(child: _buildModeCard(3, '📊 Multi-Leg Options', 'Payoff & Greeks Wizard', Icons.candlestick_chart_rounded, const Color(0xFF7C3AED))),
                          const SizedBox(width: 12),
                          Expanded(child: _buildModeCard(4, '📦 Pre-Built Templates', 'Backtested Algos', Icons.library_books_rounded, const Color(0xFFD97706))),
                        ],
                      );
                    }
                    final halfW = (maxW - 10) / 2;
                    return Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        SizedBox(width: halfW, child: _buildModeCard(0, '🤖 Build with AI', 'Plain-English Prompt', Icons.auto_awesome_rounded, const Color(0xFF2563EB), compact: true)),
                        SizedBox(width: halfW, child: _buildModeCard(1, '🧩 Visual Rules', 'No-Code Conditions', Icons.dashboard_customize_rounded, const Color(0xFF059669), compact: true)),
                        SizedBox(width: halfW, child: _buildModeCard(2, '💻 Pine Code', 'Write Script & Buy', Icons.code_rounded, const Color(0xFF0EA5E9), compact: true)),
                        SizedBox(width: halfW, child: _buildModeCard(3, '📊 Multi-Leg Options', 'Payoff & Greeks', Icons.candlestick_chart_rounded, const Color(0xFF7C3AED), compact: true)),
                        SizedBox(width: maxW, child: _buildModeCard(4, '📦 Pre-Built Templates', 'Backtested Quant Algos', Icons.library_books_rounded, const Color(0xFFD97706), compact: true)),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 18),

                // Active Workspace Body
                if (_activeBuilderTab == 0)
                  _buildAiBuilderSection(cardColor, borderColor, textColor, subTextColor)
                else if (_activeBuilderTab == 1)
                  _buildVisualRuleSection(cardColor, borderColor, textColor, subTextColor)
                else if (_activeBuilderTab == 2)
                  _buildProgramCodeSection(cardColor, borderColor, textColor, subTextColor)
                else if (_activeBuilderTab == 3)
                  const OptionsChainView(initialTabIndex: 2)
                else
                  _buildTemplatesSection(cardColor, borderColor, textColor, subTextColor),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildModeCard(int idx, String title, String subtitle, IconData icon, Color color, {bool compact = false}) {
    final isSel = _activeBuilderTab == idx;
    return InkWell(
      onTap: () => setState(() => _activeBuilderTab = idx),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: EdgeInsets.all(compact ? 12 : 16),
        decoration: BoxDecoration(
          color: isSel ? color.withOpacity(0.12) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: isSel ? color : const Color(0xFFE2E8F0), width: isSel ? 2 : 1),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 6, offset: const Offset(0, 2))],
        ),
        child: compact
            ? Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(color: color.withOpacity(0.15), borderRadius: BorderRadius.circular(8)),
                    child: Icon(icon, color: color, size: 18),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: isSel ? color : const Color(0xFF0F172A))),
                        const SizedBox(height: 1),
                        Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, color: Colors.grey.shade600)),
                      ],
                    ),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: color.withOpacity(0.15), borderRadius: BorderRadius.circular(8)),
                    child: Icon(icon, color: color, size: 20),
                  ),
                  const SizedBox(height: 12),
                  Text(title, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: isSel ? color : const Color(0xFF0F172A))),
                  const SizedBox(height: 2),
                  Text(subtitle, style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                ],
              ),
      ),
    );
  }

  // 1. AI Builder Section
  Widget _buildAiBuilderSection(Color cardColor, Color borderColor, Color textColor, Color subTextColor) {
    final bool isMobileW = MediaQuery.of(context).size.width < 760;
    return Container(
      padding: EdgeInsets.all(isMobileW ? 16 : 24),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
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
                  const Icon(Icons.auto_awesome_rounded, color: Color(0xFF2563EB), size: 20),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Natural Language Strategy Builder (Gemini 2.5 Algo Copilot)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: isMobileW ? 14.5 : 16, color: textColor)),
                        const SizedBox(height: 2),
                        Text('Type your trading ideas in natural language. The AI will translate them into multi-broker execution logic.', style: TextStyle(fontSize: isMobileW ? 11.5 : 12, color: subTextColor)),
                      ],
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: const Color(0xFF2563EB).withOpacity(0.1), borderRadius: BorderRadius.circular(6)),
                child: const Text('GEMINI 2.5 ACTIVE', style: TextStyle(color: Color(0xFF2563EB), fontSize: 10, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          const SizedBox(height: 18),

          TextField(
            controller: _aiPromptCtrl,
            maxLines: 3,
            style: TextStyle(color: textColor, fontSize: 13.5),
            decoration: InputDecoration(
              hintText: 'e.g., At 09:20 AM sell ATM Call & Put for Bank Nifty with 25% stop loss per leg...',
              hintStyle: TextStyle(color: subTextColor),
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: borderColor)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF2563EB), width: 1.5)),
            ),
          ),
          const SizedBox(height: 14),

          // Quick Prompt Ideas
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              '9:20 Bank Nifty Short Straddle (25% SL)',
              'Supertrend (10,3) + 20 EMA 15m Momentum',
              'VWAP Reversal with 1:2 Risk-Reward',
              'Nifty 4-Legged Iron Condor for Expiry',
            ].map((p) => InkWell(
              onTap: () => setState(() => _aiPromptCtrl.text = p),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(6), border: Border.all(color: const Color(0xFFE2E8F0))),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.lightbulb_outline_rounded, size: 12, color: Color(0xFFD97706)),
                    const SizedBox(width: 4),
                    Text(p, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF334155))),
                  ],
                ),
              ),
            )).toList(),
          ),
          const SizedBox(height: 20),

          SizedBox(
            width: isMobileW ? double.infinity : null,
            height: 44,
            child: ElevatedButton.icon(
              onPressed: _isGenerating ? null : _generateAiStrategy,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              icon: _isGenerating
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.flash_on_rounded, size: 16),
              label: Text(_isGenerating ? 'Compiling Algorithmic Logic...' : 'Compile & Generate Live Strategy', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
            ),
          ),
        ],
      ),
    );
  }

  // 2. Visual Rule Builder Section
  Widget _buildVisualRuleSection(Color cardColor, Color borderColor, Color textColor, Color subTextColor) {
    final bool isMobileW = MediaQuery.of(context).size.width < 760;
    return Container(
      padding: EdgeInsets.all(isMobileW ? 16 : 24),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text('Visual No-Code Condition Canvas', style: TextStyle(fontSize: isMobileW ? 15 : 16, fontWeight: FontWeight.w900, color: textColor)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(6)),
                child: const Text('SUB-15ms EXECUTION READY', style: TextStyle(color: Color(0xFF059669), fontSize: 10, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Step 1: Instrument & Timeframe
          isMobileW
              ? Column(
                  children: [
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      value: _selectedInstrument,
                      decoration: InputDecoration(
                        labelText: 'Instrument Target',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      items: ['RELIANCE-EQ', 'NIFTY50-INDEX', 'BANKNIFTY-OPT', 'TCS-EQ', 'INFY-EQ', 'HDFCBANK-EQ', 'SBIN-EQ', 'TATASTEEL-EQ'].map((i) => DropdownMenuItem(value: i, child: Text(i, overflow: TextOverflow.ellipsis))).toList(),
                      onChanged: (v) => setState(() => _selectedInstrument = v!),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      value: _selectedTimeframe,
                      decoration: InputDecoration(
                        labelText: 'Candle Timeframe',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      items: ['1m', '5m', '15m', '1h', '1D'].map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                      onChanged: (v) => setState(() => _selectedTimeframe = v!),
                    ),
                  ],
                )
              : Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        isExpanded: true,
                        value: _selectedInstrument,
                        decoration: InputDecoration(
                          labelText: 'Instrument Target',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        items: ['RELIANCE-EQ', 'NIFTY50-INDEX', 'BANKNIFTY-OPT', 'TCS-EQ', 'INFY-EQ', 'HDFCBANK-EQ', 'SBIN-EQ', 'TATASTEEL-EQ'].map((i) => DropdownMenuItem(value: i, child: Text(i))).toList(),
                        onChanged: (v) => setState(() => _selectedInstrument = v!),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        isExpanded: true,
                        value: _selectedTimeframe,
                        decoration: InputDecoration(
                          labelText: 'Candle Timeframe',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        items: ['1m', '5m', '15m', '1h', '1D'].map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                        onChanged: (v) => setState(() => _selectedTimeframe = v!),
                      ),
                    ),
                  ],
                ),
          const SizedBox(height: 16),

          // Step 2: Entry Conditions (IF condition)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.play_circle_outline_rounded, color: Color(0xFF059669), size: 18),
                    SizedBox(width: 6),
                    Text('ENTRY CONDITION 1 (Trigger Rule)', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF065F46))),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _entryCtrl1,
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                    filled: true,
                    fillColor: Colors.white,
                  ),
                ),
                const SizedBox(height: 12),
                const Row(
                  children: [
                    Icon(Icons.add_circle_outline_rounded, color: Color(0xFF2563EB), size: 18),
                    SizedBox(width: 6),
                    Text('AND ENTRY CONDITION 2 (Filter Confirmation)', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF1E40AF))),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _entryCtrl2,
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                    filled: true,
                    fillColor: Colors.white,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Step 3: Risk Management (SL & Target)
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _stopLossCtrl,
                  decoration: InputDecoration(
                    labelText: 'Stop Loss %',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: TextField(
                  controller: _targetCtrl,
                  decoration: InputDecoration(
                    labelText: 'Target Profit %',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          ElevatedButton.icon(
            onPressed: _isBacktestingVisual
                ? null
                : () async {
                    setState(() => _isBacktestingVisual = true);
                    try {
                      final prompt = '$_selectedInstrument $_selectedTimeframe ${_entryCtrl1.text} ${_entryCtrl2.text} SL ${_stopLossCtrl.text}% Target ${_targetCtrl.text}%';
                      final spec = await StrategyEngineService.compileAndBacktestPrompt(prompt);
                      if (!mounted) return;
                      setState(() => _isBacktestingVisual = false);
                      _showCompiledSpecDialog(spec);
                    } catch (e) {
                      if (!mounted) return;
                      setState(() => _isBacktestingVisual = false);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Strategy backtest failed: $e'), backgroundColor: const Color(0xFFDC2626)),
                      );
                    }
                  },
            icon: _isBacktestingVisual
                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.analytics_rounded, size: 16),
            label: Text(_isBacktestingVisual
                ? 'Backtesting Real Candles...'
                : 'Backtest & Deploy (${CopyTradingEngine().totalAccountsCount} Brokers)'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF059669),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
        ],
      ),
    );
  }

  static const Set<String> _mcxCommodities = {
    'GOLD', 'GOLDM', 'GOLDPETAL', 'GOLDGUINEA',
    'SILVER', 'SILVERM', 'SILVERMIC',
    'CRUDEOIL', 'CRUDEOILM', 'NATURALGAS', 'NATGASMINI',
    'COPPER', 'ZINC', 'ALUMINIUM', 'LEAD', 'NICKEL',
  };

  (String cleanSym, String exchange, String tradableSym) _resolveProgramSymbol() {
    var raw = _progSymbolCtrl.text.trim().toUpperCase().replaceAll(' ', '').replaceAll('-EQ', '');
    if (raw.isEmpty) raw = 'RELIANCE';
    if (raw.startsWith('MCX:')) raw = raw.substring(4);
    if (raw.startsWith('BSE:')) raw = raw.substring(4);
    if (raw.startsWith('NSE:')) raw = raw.substring(4);
    if (raw.length > 3 && raw.endsWith('MCX')) {
      final candidate = raw.substring(0, raw.length - 3);
      if (_mcxCommodities.contains(candidate)) raw = candidate;
    }
    final isMcx = _mcxCommodities.contains(raw);
    final isBse = raw == 'SENSEX' || raw == 'BANKEX';
    final ex = isMcx ? 'MCX' : (isBse ? 'BSE' : 'NSE');
    final tradable = (isMcx || raw == 'NIFTY' || raw == 'BANKNIFTY' || raw == 'SENSEX' || raw == 'FINNIFTY' || raw == 'MIDCPNIFTY')
        ? raw
        : '$raw-EQ';
    return (raw, ex, tradable);
  }

  Future<void> _runProgramCodeBacktest() async {
    if (_isRunningProgram) return;
    final code = _progCodeCtrl.text.trim();
    if (code.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter or paste your Pine Script strategy code first.'), backgroundColor: Color(0xFFD97706)),
      );
      return;
    }
    setState(() => _isRunningProgram = true);
    try {
      final info = _resolveProgramSymbol();
      final rawCandles = await LiveMarketDataService().fetchCandles(
        symbol: info.$1,
        exchange: info.$2,
        timeframe: _progTimeframe,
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
      final q = LiveMarketDataService().getQuote(info.$1);
      final ltp = (q != null && q.ltp > 0) ? q.ltp : (converted.isNotEmpty ? (converted.last['close'] as num).toDouble() : 0.0);
      final res = PineScriptInterpreter.execute(
        code: code,
        candles: converted,
        fallbackName: '${info.$1} Program Strategy',
      );
      if (!mounted) return;
      setState(() {
        _isRunningProgram = false;
        _progResult = res;
        _progResolvedLtp = ltp;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isRunningProgram = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Program execution error: $e'), backgroundColor: const Color(0xFFDC2626)),
      );
    }
  }

  void _saveProgramStrategy() {
    final code = _progCodeCtrl.text.trim();
    if (code.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter your strategy program code first.'), backgroundColor: Color(0xFFD97706)),
      );
      return;
    }
    final info = _resolveProgramSymbol();
    final nowStr = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final id = 'USR-${DateTime.now().millisecondsSinceEpoch % 100000}';
    final title = _progResult?.title.isNotEmpty == true ? _progResult!.title : '${info.$1} Pine Program';
    final bool isMini = StrategyEngineService.isGoldOrSilverMini('${info.$3} $title');
    final String safeCapStr = isMini
        ? '₹1,20,000 MIS'
        : (info.$2 == 'MCX' ? '₹35,000 MIS' : (info.$2 == 'NFO' || info.$2 == 'BFO' ? '₹40,000 MIS' : '₹25,000 MIS'));
    final double effSlPct = isMini ? 1.25 : 1.0;
    final caps = StrategyEngineService.capitalTargets(
      safeCapStr,
      multiplier: 1,
      targetPct: 2.0,
      stopLossPct: effSlPct,
      instrument: info.$3,
      strategyId: id,
      strategyName: title,
    );
    final int safeQty = info.$2 == 'MCX' ? _progQty.clamp(1, 25) : _progQty;
    final bool isArmed = StrategyEngineService.isAutoExecuteArmed(isPaper: false);
    StrategyEngineService.saveStrategy(SavedAlgoStrategyRecord(
      id: id,
      name: title,
      instrument: info.$3,
      timeframe: _progTimeframe,
      strategyType: 'Pine Script Program · $_progProductType',
      indicatorRule: '${code.split('\n').take(3).join(' · ')} • Target +2.0% (+₹${caps.targetInr.round()}) / SL -${effSlPct.toStringAsFixed(isMini ? 2 : 1)}% (-₹${caps.slInr.round()})',
      programCode: code,
      qty: safeQty,
      exchange: info.$2,
      stopLossPct: effSlPct,
      targetPct: 2.0,
      dailyTargetInr: caps.targetInr,
      dailyMaxLossInr: caps.slInr,
      status: isArmed ? 'PAUSED' : 'RUNNING',
      winRate: _progResult?.winRatePct ?? 0.0,
      capitalRequired: safeCapStr,
      createdAt: nowStr,
    ));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Saved "$title" (${info.$2}:${info.$1})! Open Auto Strategies and turn Auto-Execute: ON for hands-free BUY/SELL.'),
        backgroundColor: const Color(0xFF059669),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  Future<void> _executeProgramSignalLive() async {
    if (_isExecutingProgram) return;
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
    if (_progResult == null) {
      await _runProgramCodeBacktest();
    }
    if (!mounted || _progResult == null) return;
    final info = _resolveProgramSymbol();
    final sig = _progResult!.lastSignal;
    final side = sig == 'SELL' ? 'SELL' : 'BUY';
    setState(() => _isExecutingProgram = true);
    try {
      final int execProgQty = info.$2 == 'MCX' ? _progQty.clamp(1, 25) : _progQty;
      final result = await engine.replicateTrade(
        symbol: info.$3,
        side: side,
        baseQty: execProgQty,
        price: _progResolvedLtp,
        orderType: 'MARKET',
        productType: _progProductType,
        lotSize: 1,
        exchange: info.$2,
      );
      if (!mounted) return;
      setState(() => _isExecutingProgram = false);
      CopyTradeReceiptDialog.show(context, result);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isExecutingProgram = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Order execution failed: $e'), backgroundColor: const Color(0xFFDC2626)),
      );
    }
  }

  Widget _buildProgramCodeSection(Color cardColor, Color borderColor, Color textColor, Color subTextColor) {
    final bool isMobileW = MediaQuery.of(context).size.width < 760;
    return Container(
      padding: EdgeInsets.all(isMobileW ? 16 : 24),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Programmatic / Pine Script Strategy Builder', style: TextStyle(fontSize: isMobileW ? 15 : 16, fontWeight: FontWeight.w900, color: textColor)),
                  const SizedBox(height: 2),
                  Text('Write custom Pine Script (v4/v5) rules, test bar-by-bar on live NSE/BSE/MCX candles, save for Auto-Execute, or fire live.', style: TextStyle(fontSize: 12, color: subTextColor)),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: const Color(0xFF0EA5E9).withOpacity(0.12), borderRadius: BorderRadius.circular(6)),
                child: const Text('PINE SCRIPT ENGINE LIVE', style: TextStyle(color: Color(0xFF0284C7), fontSize: 10, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (isMobileW) ...[
            TextField(
              controller: _progSymbolCtrl,
              decoration: InputDecoration(
                labelText: 'Stock / Index / MCX Symbol (e.g. RELIANCE, GOLDM)',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    value: _progTimeframe,
                    items: const ['1m', '5m', '15m', '1h', '1D'].map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                    onChanged: (v) => setState(() => _progTimeframe = v ?? '5m'),
                    decoration: InputDecoration(labelText: 'Timeframe', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 3,
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    value: _progProductType,
                    items: const ['INTRADAY', 'DELIVERY', 'CARRYFORWARD'].map((p) => DropdownMenuItem(value: p, child: Text(p, overflow: TextOverflow.ellipsis))).toList(),
                    onChanged: (v) => setState(() => _progProductType = v ?? 'INTRADAY'),
                    decoration: InputDecoration(labelText: 'Product', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 68,
                  child: TextFormField(
                    initialValue: '$_progQty',
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: 'Qty', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true),
                    onChanged: (v) => _progQty = (int.tryParse(v) ?? 1).clamp(1, 5000),
                  ),
                ),
              ],
            ),
          ] else
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _progSymbolCtrl,
                    decoration: InputDecoration(
                      labelText: 'Stock / Index / MCX Symbol (e.g. RELIANCE, NIFTY, GOLDM)',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<String>(
                    value: _progTimeframe,
                    items: const ['1m', '5m', '15m', '1h', '1D'].map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                    onChanged: (v) => setState(() => _progTimeframe = v ?? '5m'),
                    decoration: InputDecoration(labelText: 'Timeframe', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<String>(
                    value: _progProductType,
                    items: const ['INTRADAY', 'DELIVERY', 'CARRYFORWARD'].map((p) => DropdownMenuItem(value: p, child: Text(p))).toList(),
                    onChanged: (v) => setState(() => _progProductType = v ?? 'INTRADAY'),
                    decoration: InputDecoration(labelText: 'Product', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 90,
                  child: TextFormField(
                    initialValue: '$_progQty',
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: 'Qty', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true),
                    onChanged: (v) => _progQty = (int.tryParse(v) ?? 1).clamp(1, 5000),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: ['RELIANCE', 'HDFCBANK', 'TCS', 'INFY', 'SBIN', 'NIFTY', 'BANKNIFTY', 'SENSEX', 'GOLDM', 'CRUDEOIL']
                .map((sym) => ActionChip(
                      label: Text(sym, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700)),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() {
                        _progSymbolCtrl.text = sym;
                        _progResult = null;
                      }),
                    ))
                .toList(),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              ('EMA 9/21 Crossover', '//@version=5\nstrategy("EMA 9/21 Crossover", overlay=true)\nfast = ta.ema(close, 9)\nslow = ta.ema(close, 21)\nif ta.crossover(fast, slow)\n    strategy.entry("Buy", strategy.long)\nif ta.crossunder(fast, slow)\n    strategy.entry("Sell", strategy.short)'),
              ('RSI(14) Mean Reversion', '//@version=5\nstrategy("RSI 14 Reversal", overlay=false)\nr = ta.rsi(close, 14)\nif r < 35\n    strategy.entry("Buy", strategy.long)\nif r > 65\n    strategy.entry("Sell", strategy.short)'),
              ('Supertrend Breakout', '//@version=5\nstrategy("Supertrend 10/3", overlay=true)\n[st, dir] = ta.supertrend(3.0, 10)\nif dir < 0\n    strategy.entry("Buy", strategy.long)\nif dir > 0\n    strategy.entry("Sell", strategy.short)'),
              ('MACD Signal Cross', '//@version=5\nstrategy("MACD Momentum", overlay=false)\n[m, sig, hist] = ta.macd(close, 12, 26, 9)\nif ta.crossover(m, sig)\n    strategy.entry("Buy", strategy.long)\nif ta.crossunder(m, sig)\n    strategy.entry("Sell", strategy.short)'),
            ].map((preset) => OutlinedButton(
                  onPressed: () => setState(() {
                    _progCodeCtrl.text = preset.$2;
                    _progResult = null;
                  }),
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), visualDensity: VisualDensity.compact),
                  child: Text(preset.$1, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                )).toList(),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _progCodeCtrl,
            maxLines: 9,
            style: TextStyle(fontFamily: 'monospace', fontSize: 12.5, color: textColor),
            decoration: InputDecoration(
              labelText: 'Strategy Program (Pine Script v4/v5)',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
          if (_progResult != null) ...[
            const SizedBox(height: 12),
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
                  Text('${_progResult!.title} • ${_progSymbolCtrl.text.trim().toUpperCase()} ($_progTimeframe) @ ₹${_progResolvedLtp.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: Color(0xFF065F46))),
                  const SizedBox(height: 4),
                  Text('Backtest: ${_progResult!.summary} (${_progResult!.totalTrades} trades, Win ${_progResult!.winRatePct.toStringAsFixed(1)}%, ROI ${_progResult!.netReturnPct.toStringAsFixed(2)}%)', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF047857))),
                  const SizedBox(height: 2),
                  Text(
                    'Latest Live Candle Signal: ${_progResult!.lastSignal}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w900,
                      color: _progResult!.lastSignal == 'BUY'
                          ? const Color(0xFF059669)
                          : (_progResult!.lastSignal == 'SELL' ? const Color(0xFFDC2626) : const Color(0xFF475569)),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: _isRunningProgram ? null : _runProgramCodeBacktest,
                icon: _isRunningProgram
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.play_arrow_rounded, size: 17),
                label: Text(_isRunningProgram ? 'Running on Live Candles...' : 'Run & Backtest Code Live'),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
              ),
              OutlinedButton.icon(
                onPressed: _saveProgramStrategy,
                icon: const Icon(Icons.bookmark_add_rounded, size: 16),
                label: const Text('Save to Auto-Execute'),
              ),
              ElevatedButton.icon(
                onPressed: _isExecutingProgram ? null : _executeProgramSignalLive,
                icon: _isExecutingProgram
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.bolt_rounded, size: 16),
                label: Text('Execute ${_progResult?.lastSignal == 'SELL' ? 'SELL' : 'BUY'} Signal Live (${CopyTradingEngine().totalAccountsCount} Brokers)'),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // 4. Pre-Built Templates Section
  Widget _buildTemplatesSection(Color cardColor, Color borderColor, Color textColor, Color subTextColor) {
    final templates = [
      {'title': '9:20 AM Bank Nifty Short Straddle', 'prompt': 'Sell BANKNIFTY 5m ATM Call Put Straddle 25% SL 50% Target', 'type': 'Options Selling'},
      {'title': 'Nifty 15m Momentum Breakout', 'prompt': 'Buy NIFTY 15m EMA 9/21 Breakout 0.8% SL 2.0% Target', 'type': 'Trend Following'},
      {'title': 'Reliance 5m EMA + RSI Scalper', 'prompt': 'Buy RELIANCE 5m EMA 9/21 RSI(14) 0.8% SL 1.6% Target', 'type': 'Equity Scalping'},
      {'title': 'Tata Steel Swing Breakout', 'prompt': 'Buy TATASTEEL Daily Positional EMA 9/21 2.0% SL 5.0% Target', 'type': 'Swing Trading'},
    ];

    final bool isMobileW = MediaQuery.of(context).size.width < 760;
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: isMobileW ? 1 : 2,
        crossAxisSpacing: 14,
        mainAxisSpacing: 12,
        mainAxisExtent: isMobileW ? 132 : 165,
      ),
      itemCount: templates.length,
      itemBuilder: (ctx, idx) {
        final t = templates[idx];
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor),
            boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 6, offset: const Offset(0, 2))],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                    decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(4)),
                    child: Text(t['type']!, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8))),
                  ),
                  const Text('Live Candles Backtest', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF059669))),
                ],
              ),
              const SizedBox(height: 8),
              Text(t['title']!, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: textColor)),
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(t['prompt']!, style: TextStyle(fontSize: 10.5, color: subTextColor, fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: _isGenerating
                        ? null
                        : () async {
                            setState(() => _isGenerating = true);
                            try {
                              final spec = await StrategyEngineService.compileAndBacktestPrompt(t['prompt']!);
                              if (!mounted) return;
                              setState(() => _isGenerating = false);
                              _showCompiledSpecDialog(spec);
                            } catch (e) {
                              if (!mounted) return;
                              setState(() => _isGenerating = false);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Template backtest failed: $e'), backgroundColor: const Color(0xFFDC2626)),
                              );
                            }
                          },
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6)),
                    child: const Text('Backtest & Deploy', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
