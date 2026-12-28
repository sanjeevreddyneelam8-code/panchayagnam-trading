/// Rich TradingView-style catalog of 1,200+ Built-in, Fundamental, Community & Marketplace
/// indicators, strategies, profiles, patterns, and option overlays.
class ChartIndicatorEntry {
  final String id;
  final String name;
  final String author;
  final String avatarTag;
  final String description;
  final String section; // Technicals | Fundamentals | Editors' picks | Top | Trending | Marketplace
  final String pill; // Indicators | Strategies | Profiles | Patterns | Options
  final String badgeText; // e.g. FREE | BUILT-IN | EDITORS' PICK | STRATEGY | 4.9★
  final String usersLabel; // e.g. 24.8K
  final String colorHex;
  final String engineKind; // builtin_* | ema | sma | vwap | supertrend | bb | donchian | strategy_ema
  final int period;
  final double multiplier;

  const ChartIndicatorEntry({
    required this.id,
    required this.name,
    required this.author,
    required this.avatarTag,
    required this.description,
    required this.section,
    required this.pill,
    required this.badgeText,
    required this.usersLabel,
    required this.colorHex,
    required this.engineKind,
    this.period = 21,
    this.multiplier = 2.0,
  });
}

class ChartIndicatorCatalog {
  static List<ChartIndicatorEntry>? _cached;

  static List<ChartIndicatorEntry> get allItems => _cached ??= _buildCatalog();

  static List<ChartIndicatorEntry> _buildCatalog() {
    final items = <ChartIndicatorEntry>[
      const ChartIndicatorEntry(
        id: 'mkt_double_candle_pro',
        name: 'Double-Candle Higher Green BUY / Lower Red SELL + Trend Suite',
        author: 'Panchayagnam Pro',
        avatarTag: 'PY',
        description: 'Strong trend strategy: plots Green BUY when 2nd green candle closes higher above EMA trend, and Red SELL when 2nd red candle closes lower below EMA trend.',
        section: 'Technicals',
        pill: 'Strategies',
        badgeText: 'PRO ALGO',
        usersLabel: '98.5K',
        colorHex: '#059669',
        engineKind: 'double_candle',
        period: 21,
      ),
      // ── Featured TradingView-Style Marketplace Flagships ──────────────────────
      const ChartIndicatorEntry(
        id: 'mkt_premium_suite',
        name: 'Premium Indicator Suite',
        author: 'TrendFriend',
        avatarTag: 'TF',
        description: 'Get full access to 10 institutional trend, ATR & momentum tools on Panchayagnam',
        section: 'Marketplace',
        pill: 'Indicators',
        badgeText: 'FREE',
        usersLabel: '84.2K',
        colorHex: '#059669',
        engineKind: 'ema',
        period: 21,
      ),
      const ChartIndicatorEntry(
        id: 'mkt_market_context',
        name: 'Market Context • Almazov Trade',
        author: 'Almazov Trade',
        avatarTag: 'MA',
        description: 'Map institutional order blocks & multi-timeframe equilibrium structure across bars',
        section: 'Marketplace',
        pill: 'Profiles',
        badgeText: 'FREE',
        usersLabel: '62.5K',
        colorHex: '#2563eb',
        engineKind: 'sma',
        period: 34,
      ),
      const ChartIndicatorEntry(
        id: 'mkt_quantalgo',
        name: 'QuantAlgo Essential',
        author: 'QuantAlgo',
        avatarTag: 'QA',
        description: 'Unlock QuantAlgo exclusive trend detection, breakout arrows & adaptive momentum',
        section: 'Marketplace',
        pill: 'Strategies',
        badgeText: 'FREE',
        usersLabel: '51.9K',
        colorHex: '#7c3aed',
        engineKind: 'strategy_ema',
        period: 13,
      ),
      const ChartIndicatorEntry(
        id: 'mkt_trendpro',
        name: 'TrendPro Suite — Find Your Edge',
        author: 'TrendPro Lab',
        avatarTag: 'TP',
        description: 'LevelUp your trading with this high-performance institutional trend collection',
        section: 'Marketplace',
        pill: 'Indicators',
        badgeText: 'FREE',
        usersLabel: '47.1K',
        colorHex: '#0ea5e9',
        engineKind: 'ema',
        period: 34,
      ),
      const ChartIndicatorEntry(
        id: 'mkt_bigbeluga',
        name: 'BigBeluga Smart Money Premium',
        author: 'BigBeluga',
        avatarTag: 'BB',
        description: 'Access BigBeluga smart liquidity zones, sweep detection & trend confirmation',
        section: 'Marketplace',
        pill: 'Patterns',
        badgeText: 'FREE',
        usersLabel: '44.8K',
        colorHex: '#f59e0b',
        engineKind: 'ema',
        period: 55,
      ),
      const ChartIndicatorEntry(
        id: 'mkt_magic_diagonals',
        name: 'Magic Diagonals — Trading Lab',
        author: 'Trading Lab',
        avatarTag: 'MD',
        description: 'Research-backed reversal diagonals & dynamic support/resistance rails for intraday',
        section: 'Marketplace',
        pill: 'Indicators',
        badgeText: 'FREE',
        usersLabel: '39.3K',
        colorHex: '#ec4899',
        engineKind: 'sma',
        period: 50,
      ),
      const ChartIndicatorEntry(
        id: 'mkt_10xtrading',
        name: '10xTrading Institutional Indicators',
        author: '10xTrading',
        avatarTag: '10X',
        description: 'Systematic NSE & BankNifty trend execution toolkit for clear entries & exits',
        section: 'Marketplace',
        pill: 'Strategies',
        badgeText: 'FREE',
        usersLabel: '36.4K',
        colorHex: '#10b981',
        engineKind: 'strategy_ema',
        period: 21,
      ),
      const ChartIndicatorEntry(
        id: 'mkt_lonesomeblue',
        name: 'LonesomeTheBlue Pro Trading Suite',
        author: 'LonesomeTheBlue',
        avatarTag: 'LTB',
        description: 'Adaptive Support/Resistance pivots, breakout trend channels & volume momentum',
        section: 'Marketplace',
        pill: 'Profiles',
        badgeText: 'FREE',
        usersLabel: '58.7K',
        colorHex: '#0284c7',
        engineKind: 'sma',
        period: 89,
      ),
      const ChartIndicatorEntry(
        id: 'mkt_luxalgo_smc',
        name: 'LuxAlgo Signals & Order Blocks Pro',
        author: 'LuxAlgo',
        avatarTag: 'LUX',
        description: 'All-in-one Smart Money Concepts, BOS/CHoCH trendline & institutional signals',
        section: 'Marketplace',
        pill: 'Strategies',
        badgeText: 'FREE',
        usersLabel: '92.4K',
        colorHex: '#6366f1',
        engineKind: 'strategy_ema',
        period: 9,
      ),
    ];

    // ── Generate 1,260+ Rich Searchable Indicators Across All Sections ───────
    const studios = [
      ('TrendFriend', 'TF', '#059669'),
      ('Almazov Trade', 'MA', '#2563eb'),
      ('QuantAlgo', 'QA', '#7c3aed'),
      ('TrendPro Lab', 'TP', '#0ea5e9'),
      ('BigBeluga', 'BB', '#f59e0b'),
      ('Trading Lab', 'MD', '#ec4899'),
      ('10xTrading', '10X', '#10b981'),
      ('LonesomeTheBlue', 'LTB', '#0284c7'),
      ('LuxAlgo', 'LUX', '#6366f1'),
      ('DeltaFlow', 'DF', '#14b8a6'),
      ('AlphaQuant', 'AQ', '#f97316'),
      ('NiftyEdge', 'NE', '#22c55e'),
      ('VortexLab', 'VL', '#8b5cf6'),
      ('SigmaChart', 'SC', '#06b6d4'),
      ('ApexAlgo', 'AA', '#ef4444'),
      ('SmartDesk', 'SD', '#3b82f6'),
      ('ProScalp', 'PS', '#d97706'),
      ('OptiMatrix', 'OM', '#db2777'),
      ('KiteFlow', 'KF', '#16a34a'),
      ('TrendForge', 'TR', '#4f46e5'),
      ('VwapMaster', 'VM', '#0891b2'),
      ('MacroPulse', 'MP', '#65a30d'),
      ('BreakoutAI', 'BA', '#ea580c'),
      ('OrderBlockHQ', 'OB', '#9333ea'),
    ];

    const templates = [
      ('Order Block Atlas', 'Marketplace', 'Profiles', 'sma', 'Detects high-volume institutional demand & supply zones', 34),
      ('Smart Money Trend Ribbon', 'Marketplace', 'Indicators', 'ema', 'Multi-band dynamic trend cloud & institutional pullback filter', 21),
      ('Liquidity Sweep Hunter', 'Marketplace', 'Strategies', 'strategy_ema', 'Flags stop-hunt sweeps with instant directional entry arrows', 15),
      ('Adaptive Supertrend Matrix', 'Technicals', 'Indicators', 'ema', 'Dynamic volatility-adjusted trend trailing curve', 26),
      ('Institutional VWAP Flow', 'Technicals', 'Indicators', 'vwap', 'Intraday fair-value anchor tracking institutional execution', 20),
      ('Squeeze Breakout Scanner', 'Trending', 'Patterns', 'sma', 'Identifies low-volatility compression before explosive moves', 20),
      ('Nifty Scalper Momentum', 'Top', 'Strategies', 'strategy_ema', 'Tuned for 1m/5m index momentum breakouts with clear BUY/SELL tags', 9),
      ('BankNifty Gamma Pulse', 'Marketplace', 'Options', 'ema', 'Tracks index volatility acceleration around key weekly strikes', 13),
      ('Opening Range 15m Edge', 'Editors\' picks', 'Strategies', 'strategy_ema', 'Captures post-09:30 IST directional continuation swings', 18),
      ('Moving Average Envelope', 'Technicals', 'Indicators', 'sma', 'Smooth baseline filter eliminating choppy sideways noise', 50),
      ('Fair Value Gap Locator', 'Marketplace', 'Patterns', 'ema', 'Highlights institutional imbalance mid-points on candles', 12),
      ('Option OI Pressure Gauge', 'Marketplace', 'Options', 'vwap', 'Combines option-writing equilibrium with intraday price anchor', 20),
      ('Golden Cross Regime Filter', 'Technicals', 'Indicators', 'sma', 'Long-term trend filter separating accumulation from distribution', 200),
      ('Intraday Pullback Sniper', 'Top', 'Strategies', 'strategy_ema', 'Precision dip-buying & rally-selling signal generator', 25),
      ('Market Structure Shift Pro', 'Editors\' picks', 'Patterns', 'ema', 'Maps higher-high / lower-low structural pivots in real time', 30),
      ('High-Frequency Delta Ribbon', 'Trending', 'Indicators', 'ema', 'Fast-reacting moving baseline for active tape readers', 8),
      ('Volume Footprint Proxy', 'Technicals', 'Profiles', 'vwap', 'Session-weighted cumulative volume pressure curve', 20),
      ('Multi-Period Volatility Line', 'Marketplace', 'Indicators', 'sma', 'Stabilized ATR-weighted directional trend reference', 65),
      ('Earnings Momentum Drift', 'Fundamentals', 'Profiles', 'ema', 'Post-results drift & institutional accumulation tracker', 55),
      ('Sector Rotation Benchmark', 'Fundamentals', 'Profiles', 'sma', 'Comparative strength filter against Nifty 500 leaders', 100),
      ('MCX Commodity Trend Suite', 'Marketplace', 'Indicators', 'ema', 'Noise-filtered trend curve tuned for Crude Oil & Gold sessions', 28),
      ('Ichimoku Kijun Baseline', 'Technicals', 'Indicators', 'sma', 'Classic equilibrium trend midpoint line', 26),
      ('Fibonacci Mean Anchor', 'Editors\' picks', 'Indicators', 'ema', 'Fibonacci period golden-ratio dynamic equilibrium curve', 89),
      ('Trend Exhaustion Warning', 'Trending', 'Patterns', 'sma', 'Highlights overextended swings returning to mean equilibrium', 45),
      ('Hedge Fund Trend Follower', 'Marketplace', 'Strategies', 'strategy_ema', 'Systematic dual-trigger trend capture with minimal whipsaw', 42),
      ('Zero-Lag Institutional EMA', 'Technicals', 'Indicators', 'ema', 'Reduced-lag exponential average for fast execution timing', 14),
      ('Pivot Equilibrium Matrix', 'Technicals', 'Profiles', 'sma', 'Balanced midpoint guide across intraday & daily timeframes', 75),
      ('Max Pain Strike Magnet', 'Marketplace', 'Options', 'sma', 'Tracks convergence toward weekly expiry neutral equilibrium', 40),
      ('ScalpLab Reversal Radar', 'Marketplace', 'Patterns', 'ema', 'Spots early exhaustion & fast mean-reversion inflection points', 11),
      ('Quant Valuation Trend', 'Fundamentals', 'Profiles', 'sma', 'Long-horizon institutional quality & momentum overlay', 150),
      ('Auto Channel Mean Tracker', 'Technicals', 'Indicators', 'ema', 'Midline channel regression tracking steady swing trends', 38),
      ('Smart Volume Weighted Band', 'Trending', 'Indicators', 'vwap', 'Real-time institutional cost-basis tracking from market open', 20),
      ('FinNifty Weekly Breakout', 'Marketplace', 'Options', 'strategy_ema', 'Signal timing for Tuesday/Thursday index volatility swings', 16),
      ('Double-Smooth Swing Algo', 'Top', 'Strategies', 'strategy_ema', 'Low-noise positional swing crossover signals', 34),
      ('VWAP Reclaim Confirmation', 'Editors\' picks', 'Strategies', 'strategy_ema', 'Flags high-probability VWAP reclaim reversal triggers', 20),
      ('Institutional Accumulation', 'Fundamentals', 'Indicators', 'ema', 'Detects steady multi-session accumulation above key baseline', 120),
      ('Keltner Mean Baseline', 'Technicals', 'Indicators', 'ema', 'Core EMA anchor used in volatility channel strategies', 20),
      ('Turtle Breakout Filter', 'Technicals', 'Strategies', 'strategy_ema', 'Systematic trend-following breakout confirmation line', 55),
      ('Day Trader VWAP Cross', 'Trending', 'Strategies', 'strategy_ema', 'Rapid intraday direction flip detector', 10),
      ('Power-Hour Momentum', 'Marketplace', 'Indicators', 'ema', 'Tracks late-session 14:30–15:30 IST institutional surge', 17),
      ('Swing Guard 100-Period', 'Technicals', 'Indicators', 'sma', 'Mid-to-long-term swing support & trend health line', 100),
      ('Micro-Trend Pulse 7', 'Trending', 'Indicators', 'ema', 'Ultra-fast 7-bar pulse line for 1m scalpers', 7),
      ('Relative Strength Baseline', 'Fundamentals', 'Profiles', 'ema', 'Institutional outperformance benchmark vs broad market', 60),
      ('Option Seller Comfort Band', 'Marketplace', 'Options', 'sma', 'Identifies calm range-bound equilibrium phases', 44),
      ('Smart Algo Entry Cloud', 'Marketplace', 'Strategies', 'strategy_ema', 'Clean arrow-based entry confirmation for discretionary traders', 22),
      ('Session Fair Value Mean', 'Technicals', 'Profiles', 'vwap', 'Dynamic intraday fair value resetting every NSE open', 20),
      ('Bull / Bear Regime Gauge', 'Fundamentals', 'Indicators', 'sma', '144-bar regime compass for positional portfolios', 144),
      ('Fractal Harmonic Guide', 'Marketplace', 'Patterns', 'ema', 'Geometric trend progression & pullback guide', 34),
      ('AlgoPulse Multi-Asset', 'Marketplace', 'Indicators', 'ema', 'Universal equities, F&O & MCX momentum curve', 19),
      ('Trend Continuation Pro', 'Top', 'Indicators', 'ema', 'Identifies clean trend resumption after shallow pauses', 27),
      ('Volatility Shield Filter', 'Editors\' picks', 'Profiles', 'sma', 'Smooths high-VIX whipsaws across volatile sessions', 70),
      ('Sniper Pullback EMA', 'Marketplace', 'Indicators', 'ema', 'Targets shallow trend retracements on 5m & 15m charts', 12),
    ];

    int counter = 0;
    for (int sIdx = 0; sIdx < studios.length; sIdx++) {
      final studio = studios[sIdx];
      for (int tIdx = 0; tIdx < templates.length; tIdx++) {
        final tpl = templates[tIdx];
        counter++;
        final period = ((tpl.$6 + (sIdx * 3)) % 185) + 5;
        final usersK = (4.2 + ((counter * 7) % 780) / 10.0).toStringAsFixed(1);
        final section = tIdx % 3 == 0 ? 'Marketplace' : tpl.$2;
        items.add(ChartIndicatorEntry(
          id: 'cat_${sIdx}_$tIdx',
          name: '${tpl.$1} — ${studio.$1}',
          author: studio.$1,
          avatarTag: studio.$2,
          description: '${tpl.$5} (Period $period)',
          section: section,
          pill: tpl.$3,
          badgeText: section == 'Technicals'
              ? 'BUILT-IN'
              : (section == 'Fundamentals' ? 'METRICS' : 'FREE'),
          usersLabel: '${usersK}K',
          colorHex: studio.$3,
          engineKind: tpl.$4,
          period: period,
        ));
      }
    }

    return items;
  }
}
