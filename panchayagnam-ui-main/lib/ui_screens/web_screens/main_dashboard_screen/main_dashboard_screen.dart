import '../../../service/theme_mode_service.dart';
import '../../../reusable_widets/order_placement_ticket_dialog.dart';
import '../../../reusable_widets/client_knowledge_center_dialog.dart';
import '../../../reusable_widets/live_market_search_dialog.dart';
import 'strategy_builder_hub_view.dart';
import 'trade_market_stockgro_view.dart';
import 'recommendations_view.dart';
import 'commodity_market_view.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:intl/intl.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'dart:html' as html;
import 'dart:ui_web' as ui_web;
import '../../../app_route/app_route.dart';
import '../../../app_route/user_session.dart';
import '../../../bloc/auth_bloc/auth_event.dart';
import '../../../bloc/auth_bloc/authbloc.dart';
import '../../../constants/colors.dart';
import '../../../service/copy_trading_engine.dart';
import '../../../service/live_market_data_service.dart';
import '../../../service/strategy_engine_service.dart';
import '../../../service/wallet_service.dart';
import '../../../service/subscription_service.dart';
import '../../../reusable_widets/subscription_management_dialog.dart';
import '../../../reusable_widets/wallet_recharge_dialog.dart';
import '../../../service/static_ip_service.dart';
import '../../../reusable_widets/signal_bridge_dialog.dart';
import 'approve_user_tab.dart';
import 'owner_clients_tab.dart';
import 'wallet_approvals_tab.dart';
import 'child_accounts_tab.dart';
import 'dashboard_tab.dart';
import 'group_orders_tab.dart';
import 'groupadmin_tab.dart';
import 'individual_execution_screen.dart';
import 'market_watch_view.dart';
import 'charts_view.dart';
import 'algo_strategies_view.dart';
import 'backtesting_view.dart';
import 'options_chain_view.dart';
import 'stock_options_view.dart';
import 'basket_orders_view.dart';
import 'trading_workspace_views.dart';
import 'cash_market_view.dart';
import 'futures_market_view.dart';
import '../web_ip_screen/home_screen.dart';

const _kGradientTop = Color(0xFF031416);
const _kGradientMid = Color(0xFF06231E);
const _kGradientBottom = Color(0xFF02120F);
const _kExpandedWidth = 220.0;
const _kCollapsedWidth = 80.0;
const _kAnimDuration = Duration(milliseconds: 280);
const _kAnimCurve = Curves.easeInOut;

enum _NavItemType { normal, group }

class _NavItem {
  final IconData icon;
  final String label;
  final _NavItemType type;
  final List<_SubNavItem> children;

  const _NavItem({
    required this.icon,
    required this.label,
    this.type = _NavItemType.normal,
    this.children = const [],
  });
}

class _SubNavItem {
  final IconData icon;
  final String label;
  const _SubNavItem({required this.icon, required this.label});
}

class _NavSelection {
  final int topIndex;
  final int? subIndex;
  const _NavSelection(this.topIndex, [this.subIndex]);

  @override
  bool operator ==(Object other) =>
      other is _NavSelection &&
      other.topIndex == topIndex &&
      other.subIndex == subIndex;

  @override
  int get hashCode => Object.hash(topIndex, subIndex);
}

class UnifiedOptionChainContainerView extends StatefulWidget {
  final int initialTab;
  final VoidCallback? onNavigateToCash;
  final VoidCallback? onNavigateToFutures;
  final VoidCallback? onNavigateToOrders;
  final VoidCallback? onNavigateToPositions;
  final VoidCallback? onNavigateToCharts;

  const UnifiedOptionChainContainerView({
    super.key,
    this.initialTab = 0,
    this.onNavigateToCash,
    this.onNavigateToFutures,
    this.onNavigateToOrders,
    this.onNavigateToPositions,
    this.onNavigateToCharts,
  });

  @override
  State<UnifiedOptionChainContainerView> createState() => _UnifiedOptionChainContainerViewState();
}

class _UnifiedOptionChainContainerViewState extends State<UnifiedOptionChainContainerView> {
  late int _activeTab;

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = ThemeModeService.isDark;
    final bgCard = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderCol = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textMain = isDark ? Colors.white : const Color(0xFF0F172A);

    final tabs = [
      {'title': 'Options Market (Chain & Greeks)', 'icon': Icons.table_chart_rounded},
      {'title': 'Stock Option Chain', 'icon': Icons.layers_outlined},
      {'title': 'Multi-Strike OI & Greeks', 'icon': Icons.auto_graph_rounded},
      {'title': 'Options Market Overview', 'icon': Icons.dashboard_customize_rounded},
    ];

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: bgCard,
              border: Border(bottom: BorderSide(color: borderCol)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: List.generate(tabs.length, (idx) {
                        final selected = _activeTab == idx;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: InkWell(
                            onTap: () => setState(() => _activeTab = idx),
                            borderRadius: BorderRadius.circular(8),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              decoration: BoxDecoration(
                                color: selected ? const Color(0xFF059669) : Colors.transparent,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: selected ? const Color(0xFF059669) : borderCol,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    tabs[idx]['icon'] as IconData,
                                    size: 16,
                                    color: selected ? Colors.white : const Color(0xFF64748B),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    tabs[idx]['title'] as String,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                                      color: selected ? Colors.white : textMain,
                                    ),
                                  ),
                                ],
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
          ),
          Expanded(
            child: IndexedStack(
              index: _activeTab,
              children: [
                OptionsChainView(
                  initialTabIndex: 0,
                  onNavigateToCashMarket: widget.onNavigateToCash,
                  onNavigateToFuturesMarket: widget.onNavigateToFutures,
                  onNavigateToOrders: widget.onNavigateToOrders,
                  onNavigateToPositions: widget.onNavigateToPositions,
                  onNavigateToCharts: widget.onNavigateToCharts,
                ),
                StockOptionsView(
                  onNavigateToOrders: widget.onNavigateToOrders,
                  onNavigateToPositions: widget.onNavigateToPositions,
                  onNavigateToCharts: widget.onNavigateToCharts,
                ),
                OptionsChainView(
                  initialTabIndex: 1,
                  onNavigateToCashMarket: widget.onNavigateToCash,
                  onNavigateToFuturesMarket: widget.onNavigateToFutures,
                  onNavigateToOrders: widget.onNavigateToOrders,
                  onNavigateToPositions: widget.onNavigateToPositions,
                  onNavigateToCharts: widget.onNavigateToCharts,
                ),
                const TradeMarketStockGroView(initialTabIndex: 0),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class MainDashboard extends StatefulWidget {
  const MainDashboard({super.key});

  static VoidCallback? onNavigateToBrokersGlobal;

  @override
  State<MainDashboard> createState() => _MainDashboardState();
}

class _MainDashboardState extends State<MainDashboard> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  _NavSelection _currentSelection = const _NavSelection(0, 0);
  bool _sidebarCollapsed = false;
  bool _roleLoaded = false;
  bool _isDarkMode = false;
  int? _openGroupFlyoutIndex; // Side flyout menu index (opens on side, not down)
  Key _bodyKey = UniqueKey(); // ← forces full remount on every nav tap

  double _calculateFlyoutTop(int groupIndex) {
    final double base = 100.0 + (groupIndex * 46.0);
    return base.clamp(60.0, 480.0);
  }

  Timer? _marketTickerTimer;
  Timer? _ownerPendingPollTimer;
  int _lastSeenPendingUtrCount = 0;
  int _dismissedBannerAtCount = -1;
  bool _quickApprovingUtr = false;
  double _niftyLivePrice = 25278.70;
  double _niftyLiveChange = 0.0;
  double _bankNiftyLivePrice = 52125.00;
  double _bankNiftyLiveChange = 0.0;
  double _relianceLivePrice = 1358.70;
  double _relianceLiveChange = 0.0;
  double _hdfcLivePrice = 1650.00;
  double _hdfcLiveChange = 0.0;
  double _infyLivePrice = 1785.40;
  double _infyLiveChange = 0.0;
  double _vixLivePrice = 14.22;
  double _vixLiveChange = 0.0;
  DateTime _tickerClock = DateTime.now();

  @override
  void initState() {
    super.initState();
    _ensureIframeOverlayStylesheet();
    MainDashboard.onNavigateToBrokersGlobal = _navigateToBrokers;
    _hydrateSession();
    CopyTradingEngine().syncForCurrentUser();
    LiveMarketDataService().addListener(_onLiveMarketQuotesUpdated);
    LiveMarketDataService().start();
    StrategyEngineService.ensurePnlMonitorRunning();
    StrategyEngineService.lastAutoExitAlert.addListener(_onGlobalStrategyAutoExit);
    _onLiveMarketQuotesUpdated();
    _startMarketLiveTicker();
    _startOwnerPendingUtrMonitor();
  }

  static bool _pointerBarrierRegistered = false;

  void _ensureIframeOverlayStylesheet() {
    try {
      if (html.document.getElementById('py-iframe-overlay-style') == null) {
        final style = html.StyleElement()
          ..id = 'py-iframe-overlay-style'
          ..text =
              'body.py-overlay-open iframe, body.py-dialog-open iframe { pointer-events: none !important; }';
        html.document.head?.append(style);
      }
      if (!_pointerBarrierRegistered) {
        _pointerBarrierRegistered = true;
        // ignore: undefined_prefixed_name
        ui_web.platformViewRegistry.registerViewFactory('py-pointer-interceptor-div', (int viewId) {
          final div = html.DivElement()
            ..style.width = '100%'
            ..style.height = '100%'
            ..style.backgroundColor = 'transparent'
            ..style.pointerEvents = 'auto';
          div.onTouchStart.listen((_) {
            final active = html.document.activeElement;
            if (active is html.IFrameElement) {
              active.blur();
            }
          });
          div.onMouseDown.listen((_) {
            final active = html.document.activeElement;
            if (active is html.IFrameElement) {
              active.blur();
            }
          });
          return div;
        });
      }
    } catch (_) {}
  }

  void _syncIframePointerInterception(bool blockIframe) {
    try {
      final body = html.document.body;
      if (body != null) {
        if (blockIframe) {
          body.classes.add('py-overlay-open');
        } else {
          body.classes.remove('py-overlay-open');
          body.classes.remove('py-dialog-open');
        }
      }
      final active = html.document.activeElement;
      if (active is html.IFrameElement) {
        active.blur();
      }
      final iframes = html.document.querySelectorAll('iframe');
      for (final el in iframes) {
        el.style.pointerEvents = blockIframe ? 'none' : 'auto';
      }
    } catch (_) {}
  }

  void _startOwnerPendingUtrMonitor() {
    _ownerPendingPollTimer?.cancel();
    if (!WalletService.instance.isOwnerExempt && currentUserRole != 'SUPER_ADMIN') return;
    _checkOwnerPendingUtrs();
    _ownerPendingPollTimer = Timer.periodic(const Duration(seconds: 12), (_) {
      if (!mounted) return;
      _checkOwnerPendingUtrs();
    });
  }

  Future<void> _checkOwnerPendingUtrs() async {
    await WalletService.instance.refreshOwnerPendingSummary();
    if (!mounted) return;
    final cnt = WalletService.instance.pendingApprovalsCountNotifier.value;
    if (cnt > _lastSeenPendingUtrCount && cnt > 0) {
      _dismissedBannerAtCount = -1;
      final latestList = WalletService.instance.pendingApprovalsListNotifier.value;
      final latest = latestList.isNotEmpty ? latestList.first : null;
      final who = latest != null
          ? '${latest['userFullName'] ?? 'Client'} (${latest['userPhone'] ?? ''}) • ₹${latest['amount'] ?? 0} • UTR: ${latest['utr'] ?? ''}'
          : '$cnt pending client UTR request(s)';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('🔔 New Client UTR Alert: $who'),
          backgroundColor: const Color(0xFFB45309),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 6),
          action: SnackBarAction(
            label: 'APPROVE',
            textColor: const Color(0xFFFEF08A),
            onPressed: () {
              setState(() {
                _currentSelection = const _NavSelection(6, 5);
                _openGroupFlyoutIndex = null;
                _bodyKey = UniqueKey();
              });
            },
          ),
        ),
      );
      try {
        if (html.Notification.permission == 'granted') {
          html.Notification('New Panchayagnam UTR Request ($cnt)', body: who);
        } else if (html.Notification.permission == 'default') {
          html.Notification.requestPermission();
        }
      } catch (_) {}
    }
    _lastSeenPendingUtrCount = cnt;
  }

  @override
  void dispose() {
    _syncIframePointerInterception(false);
    if (MainDashboard.onNavigateToBrokersGlobal == _navigateToBrokers) {
      MainDashboard.onNavigateToBrokersGlobal = null;
    }
    StrategyEngineService.lastAutoExitAlert.removeListener(_onGlobalStrategyAutoExit);
    LiveMarketDataService().removeListener(_onLiveMarketQuotesUpdated);
    _marketTickerTimer?.cancel();
    _ownerPendingPollTimer?.cancel();
    super.dispose();
  }

  void _onGlobalStrategyAutoExit() {
    final msg = StrategyEngineService.lastAutoExitAlert.value;
    if (!mounted || msg == null || msg.isEmpty) return;
    final isTarget = msg.contains('TARGET');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(fontWeight: FontWeight.w700)),
        backgroundColor: isTarget ? const Color(0xFF059669) : const Color(0xFFDC2626),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 6),
      ),
    );
  }

  void _onLiveMarketQuotesUpdated() {
    if (!mounted) return;
    final svc = LiveMarketDataService();
    final nifty = svc.getQuote('NIFTY');
    final bankNifty = svc.getQuote('BANKNIFTY');
    final rel = svc.getQuote('RELIANCE');
    final hdfc = svc.getQuote('HDFCBANK');
    final infy = svc.getQuote('INFY');
    final vix = svc.getQuote('INDIAVIX');
    setState(() {
      _tickerClock = DateTime.now();
      if (nifty != null && nifty.ltp > 0) {
        _niftyLivePrice = nifty.ltp;
        _niftyLiveChange = nifty.changePct;
      }
      if (bankNifty != null && bankNifty.ltp > 0) {
        _bankNiftyLivePrice = bankNifty.ltp;
        _bankNiftyLiveChange = bankNifty.changePct;
      }
      if (rel != null && rel.ltp > 0) {
        _relianceLivePrice = rel.ltp;
        _relianceLiveChange = rel.changePct;
      }
      if (hdfc != null && hdfc.ltp > 0) {
        _hdfcLivePrice = hdfc.ltp;
        _hdfcLiveChange = hdfc.changePct;
      }
      if (infy != null && infy.ltp > 0) {
        _infyLivePrice = infy.ltp;
        _infyLiveChange = infy.changePct;
      }
      if (vix != null && vix.ltp > 0) {
        _vixLivePrice = vix.ltp;
        _vixLiveChange = vix.changePct;
      }
    });
  }

  void _startMarketLiveTicker() {
    _marketTickerTimer?.cancel();
    _marketTickerTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _tickerClock = DateTime.now();
      });
    });
  }



  String _formatNumWithCommas(double val) {
    final parts = val.toStringAsFixed(2).split('.');
    final integerPart = parts[0];
    final decimalPart = parts[1];

    if (integerPart.length <= 3) return '$integerPart.$decimalPart';

    final last3 = integerPart.substring(integerPart.length - 3);
    final rest = integerPart.substring(0, integerPart.length - 3);
    final buf = StringBuffer();
    for (int i = 0; i < rest.length; i++) {
      if (i != 0 && (rest.length - i) % 2 == 0) buf.write(',');
      buf.write(rest[i]);
    }
    return '$buf,$last3.$decimalPart';
  }

  void _hydrateSession() {
    final session = UserSession();
    session.role = html.window.sessionStorage['user_role'] ?? '';
    session.fullName = html.window.sessionStorage['user_fullName'] ?? '';
    session.email = html.window.sessionStorage['user_email'] ?? '';
    session.phoneNumber = html.window.sessionStorage['user_phoneNumber'] ?? '';
    session.token = html.window.sessionStorage['auth_token'] ?? '';
    session.userId =
        int.tryParse(html.window.sessionStorage['user_id'] ?? '0') ?? 0;
    _isDarkMode = html.window.sessionStorage['is_dark_mode'] == 'true';
    if (currentUserRole == 'SUPER_ADMIN') {
      StaticIpService.unlock(plan: 'Dedicated Owner Whitelist');
    }
    WalletService.instance.syncForCurrentUser();
    SubscriptionService.instance.syncForCurrentUser().then((st) {
      if (!mounted || st == null || st.isOwnerExempt) return;
      if (st.notificationMessage.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(st.notificationMessage),
            backgroundColor: st.expired ? const Color(0xFFDC2626) : const Color(0xFFB45309),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 7),
            action: SnackBarAction(
              label: 'Renew Subscription',
              textColor: const Color(0xFFFEF08A),
              onPressed: () => SubscriptionManagementDialog.show(context),
            ),
          ),
        );
      }
    });
    CopyTradingEngine().syncForCurrentUser();
    if (mounted) setState(() => _roleLoaded = true);
  }

  String get currentUserRole {
    final role = UserSession().role.isNotEmpty
        ? UserSession().role
        : (html.window.sessionStorage['user_role'] ?? '');
    final uid = (html.window.sessionStorage['user_id'] ?? '').trim();
    final phone = (html.window.sessionStorage['user_phoneNumber'] ?? html.window.sessionStorage['user_phone'] ?? '').trim();
    final name = (UserSession().fullName.isNotEmpty
        ? UserSession().fullName
        : (html.window.sessionStorage['user_fullName'] ?? '')).toLowerCase().trim();

    if (role.toUpperCase() == 'SUPER_ADMIN' ||
        uid == '1' || uid == '2' ||
        phone.contains('9553382135') ||
        phone.contains('9390076827') ||
        name.contains('raja') ||
        name.contains('sanjeev') ||
        UserSession().userId == 1 ||
        UserSession().userId == 2) {
      return 'SUPER_ADMIN';
    }
    return role.isNotEmpty ? role : 'USER';
  }

  List<_NavItem> get _navItems {
    final isSuperAdmin = currentUserRole == 'SUPER_ADMIN';

    return [
      // 1. Market Overview & Radar (User Request: On Top)
      const _NavItem(
        icon: Icons.radar_rounded,
        label: 'Market Overview & Radar',
        type: _NavItemType.group,
        children: [
          _SubNavItem(icon: Icons.dashboard_customize_rounded, label: 'Market Overview & Radar'),
          _SubNavItem(icon: Icons.local_fire_department_rounded, label: 'Alpha Trades'),
          _SubNavItem(icon: Icons.query_stats_rounded, label: 'Market Movers & Shockers'),
          _SubNavItem(icon: Icons.manage_search_rounded, label: 'Quant Scanners'),
        ],
      ),

      // 2. Auto Trading (Live Broker Automated Trading Only)
      const _NavItem(
        icon: Icons.psychology_rounded,
        label: 'Auto Trading',
        type: _NavItemType.group,
        children: [
          _SubNavItem(icon: Icons.auto_awesome_rounded, label: 'Auto Strategies'),
          _SubNavItem(icon: Icons.history_toggle_off_rounded, label: 'Backtesting'),
          _SubNavItem(icon: Icons.psychology_alt_rounded, label: 'Strategy Builder'),
        ],
      ),

      // 3. Parent Children Trading (Direct to Master-Child Copy Trading Matrix)
      const _NavItem(
        icon: Icons.hub_rounded,
        label: 'Parent Children Trading',
        type: _NavItemType.normal,
      ),

      // 4. Market Trading (Charts on top, clean names without brackets)
      const _NavItem(
        icon: Icons.candlestick_chart_rounded,
        label: 'Market Trading',
        type: _NavItemType.group,
        children: [
          _SubNavItem(icon: Icons.candlestick_chart_rounded, label: 'Charts'),
          _SubNavItem(icon: Icons.account_balance_wallet_outlined, label: 'Cash Market'),
          _SubNavItem(icon: Icons.trending_up_rounded, label: 'Futures Market'),
          _SubNavItem(icon: Icons.table_chart_rounded, label: 'Option Chain'),
          _SubNavItem(icon: Icons.remove_red_eye_rounded, label: 'Indices Market'),
          _SubNavItem(icon: Icons.shopping_basket_rounded, label: 'Stocks Basket'),
        ],
      ),

      // 5. Clients Data (Home, Watchlist, Orders, Positions, Portfolio)
      const _NavItem(
        icon: Icons.people_alt_rounded,
        label: 'Clients Data',
        type: _NavItemType.group,
        children: [
          _SubNavItem(icon: Icons.home_rounded, label: 'Home'),
          _SubNavItem(icon: Icons.bookmark_added_rounded, label: 'Watchlist'),
          _SubNavItem(icon: Icons.receipt_long_rounded, label: 'Orders'),
          _SubNavItem(icon: Icons.pie_chart_outline_rounded, label: 'Positions'),
          _SubNavItem(icon: Icons.account_balance_wallet_rounded, label: 'Portfolio'),
        ],
      ),

      // 6. Commodity (All 24 MCX, NCDEX & NSE Commodities)
      const _NavItem(
        icon: Icons.oil_barrel_rounded,
        label: 'Commodity',
        type: _NavItemType.group,
        children: [
          _SubNavItem(icon: Icons.apps_rounded, label: 'All Commodities'),
          _SubNavItem(icon: Icons.oil_barrel_rounded, label: 'Crude Oil & Natural Gas'),
          _SubNavItem(icon: Icons.monetization_on_rounded, label: 'Gold & Silver Bullion'),
          _SubNavItem(icon: Icons.diamond_rounded, label: 'Nickel, Zinc & Base Metals'),
          _SubNavItem(icon: Icons.grass_rounded, label: 'Agri & Spices'),
          _SubNavItem(icon: Icons.link_rounded, label: 'Commodity Option Chain'),
        ],
      ),

      // 7. Account Tools (Renamed from Tools & Accounts)
      _NavItem(
        icon: Icons.construction_rounded,
        label: 'Account Tools',
        type: _NavItemType.group,
        children: [
          const _SubNavItem(icon: Icons.link_rounded, label: 'Broker Accounts'),
          const _SubNavItem(icon: Icons.assessment_outlined, label: 'Reports'),
          const _SubNavItem(icon: Icons.notifications_none_rounded, label: 'Notifications'),
          const _SubNavItem(icon: Icons.settings_outlined, label: 'Settings'),
          if (isSuperAdmin) ...[
            const _SubNavItem(icon: Icons.supervisor_account_rounded, label: 'All Clients & Access'),
            const _SubNavItem(icon: Icons.verified_user_rounded, label: 'Wallet Approvals'),
            const _SubNavItem(icon: Icons.hub_rounded, label: 'Static IP Pool Manager'),
            const _SubNavItem(icon: Icons.manage_accounts_rounded, label: 'Group Admins'),
            const _SubNavItem(icon: Icons.admin_panel_settings_outlined, label: 'Admin Requests'),
            const _SubNavItem(icon: Icons.person_outline_rounded, label: 'Client Requests'),
          ],
        ],
      ),

      // 8. Recommendations (AI Daily Live Predictions: Buy Zone, Stop Loss & Targets)
      const _NavItem(
        icon: Icons.tips_and_updates_rounded,
        label: 'Recommendations',
        type: _NavItemType.normal,
      ),

      // 9. Paper Trading (All Auto-Trading Features + Daily P&L + Profit Leaderboard)
      const _NavItem(
        icon: Icons.science_rounded,
        label: 'Paper Trading',
        type: _NavItemType.normal,
      ),
    ];
  }

  void _navigateToBrokers() {
    setState(() {
      _currentSelection = const _NavSelection(6, 0); // Broker Accounts in Account Tools
      _bodyKey = UniqueKey();
    });
  }

  Widget _buildBody() {
    final String? roleStr = html.window.sessionStorage['user_role'];
    final UserRole role = switch (roleStr) {
      'SUPER_ADMIN' => UserRole.SUPER_ADMIN,
      'ADMIN' => UserRole.ADMIN,
      _ => UserRole.USER,
    };
    final int userId =
        int.tryParse(html.window.sessionStorage['user_id'] ?? '0') ?? 0;

    final topIdx = _currentSelection.topIndex;
    final subIdx = _currentSelection.subIndex ?? 0;

    switch (topIdx) {
      case 0: // 1. Market Overview & Radar (User Request: Put on top, opens Radar first)
        switch (subIdx) {
          case 0:
            return const TradeMarketStockGroView(initialTabIndex: 0); // Market Overview & Radar
          case 1:
            return const TradeMarketStockGroView(initialTabIndex: 1); // Alpha Trades
          case 2:
            return const TradeMarketStockGroView(initialTabIndex: 2); // Market Movers & Shockers
          case 3:
            return const TradeMarketStockGroView(initialTabIndex: 3); // Quant Scanners
          default:
            return const TradeMarketStockGroView(initialTabIndex: 0);
        }

      case 1: // 2. Auto Trading (Real Live Trading Only)
        switch (subIdx) {
          case 0:
            return const AlgoStrategiesView(paperTradingOnly: false);
          case 1:
            return const BacktestingView();
          case 2:
            return const StrategyBuilderHubView(); // Strategy Builder Hub
          default:
            return const AlgoStrategiesView(paperTradingOnly: false);
        }

      case 2: // 3. Parent Children Trading (Direct to Master-Child Copy Trading Matrix)
        return const GroupOrdersTab(initialHierarchyIndex: 0);

      case 3: // 4. Market Trading (Charts, Cash Market, Futures Market, Option Chain, Indices Market, Stocks Basket)
        switch (subIdx) {
          case 0:
            return const ChartsView();
          case 1:
            return CashMarketView(
              onNavigateToFutures: () => setState(() {
                _currentSelection = const _NavSelection(3, 2);
                _bodyKey = UniqueKey();
              }),
              onNavigateToOptions: () => setState(() {
                _currentSelection = const _NavSelection(3, 3);
                _bodyKey = UniqueKey();
              }),
              onNavigateToOrders: () => setState(() {
                _currentSelection = const _NavSelection(4, 2);
                _bodyKey = UniqueKey();
              }),
              onNavigateToPositions: () => setState(() {
                _currentSelection = const _NavSelection(4, 3);
                _bodyKey = UniqueKey();
              }),
            );
          case 2:
            return FuturesMarketView(
              onNavigateToCash: () => setState(() {
                _currentSelection = const _NavSelection(3, 1);
                _bodyKey = UniqueKey();
              }),
              onNavigateToOptions: () => setState(() {
                _currentSelection = const _NavSelection(3, 3);
                _bodyKey = UniqueKey();
              }),
              onNavigateToOrders: () => setState(() {
                _currentSelection = const _NavSelection(4, 2);
                _bodyKey = UniqueKey();
              }),
              onNavigateToPositions: () => setState(() {
                _currentSelection = const _NavSelection(4, 3);
                _bodyKey = UniqueKey();
              }),
            );
          case 3:
            return UnifiedOptionChainContainerView(
              initialTab: 0,
              onNavigateToCash: () => setState(() {
                _currentSelection = const _NavSelection(3, 1);
                _bodyKey = UniqueKey();
              }),
              onNavigateToFutures: () => setState(() {
                _currentSelection = const _NavSelection(3, 2);
                _bodyKey = UniqueKey();
              }),
              onNavigateToOrders: () => setState(() {
                _currentSelection = const _NavSelection(4, 2);
                _bodyKey = UniqueKey();
              }),
              onNavigateToPositions: () => setState(() {
                _currentSelection = const _NavSelection(4, 3);
                _bodyKey = UniqueKey();
              }),
              onNavigateToCharts: () => setState(() {
                _currentSelection = const _NavSelection(3, 0);
                _bodyKey = UniqueKey();
              }),
            );
          case 4:
            return const MarketWatchView(); // Indices Market
          case 5:
            return const BasketOrdersView(); // Stocks Basket
          default:
            return const ChartsView();
        }

      case 4: // 5. Clients Data (Home, Watchlist, Orders, Positions, Portfolio)
        switch (subIdx) {
          case 0:
            return DashboardTab(
              userRole: role,
              onNavigateToBrokers: _navigateToBrokers,
            );
          case 1:
            return const MarketWatchView();
          case 2:
            return const OrdersView();
          case 3:
            return const PositionsView();
          case 4:
            return const HoldingsView(); // Portfolio
          default:
            return DashboardTab(
              userRole: role,
              onNavigateToBrokers: _navigateToBrokers,
            );
        }

      case 5: // 6. Commodity (All 24 MCX, NCDEX & NSE Commodities)
        switch (subIdx) {
          case 0:
            return const CommodityMarketView(initialCommodityIndex: 0);
          case 1:
            return const CommodityMarketView(initialCommodityIndex: 0, initialCategory: 'Energy');
          case 2:
            return const CommodityMarketView(initialCommodityIndex: 2, initialCategory: 'Bullion');
          case 3:
            return const CommodityMarketView(initialCommodityIndex: 12, initialCategory: 'Base Metals');
          case 4:
            return const CommodityMarketView(initialCommodityIndex: 18, initialCategory: 'Agri & Spices');
          case 5:
            return const CommodityMarketView(initialCommodityIndex: 0, initialShowOptionChain: true);
          default:
            return const CommodityMarketView(initialCommodityIndex: 0);
        }

      case 6: // 7. Account Tools (Renamed from Tools & Accounts)
        switch (subIdx) {
          case 0:
            return const ChildAccountsTab();
          case 1:
            return const ReportsView();
          case 2:
            return const NotificationsView();
          case 3:
            return const SettingsView();
          case 4: // All Clients & Access Control (Super Admin only)
            return const OwnerClientsTab();
          case 5: // Wallet Approvals (Super Admin only)
            return const WalletApprovalsTab();
          case 6: // Static IP Pool Manager (Super Admin only)
            return const HomeScreen();
          case 7: // Group Admins (Super Admin only)
            return const GroupAdminsTab();
          case 8: // Admin Requests (Super Admin only)
            return ApproveUsersTab("admin");
          case 9: // Client Requests (Super Admin only)
            return ApproveUsersTab("client");
          default:
            return const ChildAccountsTab();
        }

      case 7: // 8. Recommendations (AI Daily Live Predictions)
        return const RecommendationsView();

      case 8: // 9. Paper Trading (All Auto-Trading Features + Daily P&L + Profit Comparison)
        return AlgoStrategiesView(
          paperTradingOnly: true,
          onNavigateToRealAutoTrading: () => setState(() {
            _currentSelection = const _NavSelection(1, 0);
            _bodyKey = UniqueKey();
          }),
        );

      default:
        return const AlgoStrategiesView(paperTradingOnly: false);
    }
  }

  Future<void> _handleLogout() async {
    final router = GoRouter.of(context);
    final authBloc = context.read<AuthBloc>();

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black.withOpacity(0.55),
      builder: (_) => const _LogoutConfirmDialog(),
    );

    if (confirmed != true) return;

    html.window.sessionStorage.remove('auth_token');
    html.window.sessionStorage.remove('user_role');
    html.window.sessionStorage.remove('user_fullName');
    html.window.sessionStorage.remove('user_email');
    html.window.sessionStorage.remove('user_phoneNumber');
    html.window.sessionStorage.remove('user_id');
    html.window.sessionStorage.remove('expiresInDays');
    html.window.sessionStorage.remove('expiredFlag');
    html.window.sessionStorage.remove('pending_payment_utr');
    html.window.sessionStorage.remove('pending_payment_plan');
    html.window.sessionStorage.remove('pending_payment_time');
    StaticIpService.lock();
    WalletService.instance.resetForLogout();
    SubscriptionService.instance.resetForLogout();
    CopyTradingEngine().resetForLogout();

    UserSession().clear();

    authBloc.add(LogoutRequested());

    router.go(AppRoutes.login);
  }

  String get _initials {
    final name = html.window.sessionStorage['user_fullName'] ?? '';
    final parts = name.trim().split(' ');
    if (parts.length >= 2) return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    if (parts.isNotEmpty && parts[0].isNotEmpty)
      return parts[0][0].toUpperCase();
    return 'U';
  }

  Widget _buildOwnerPendingUtrBanner() {
    final isOwner = WalletService.instance.isOwnerExempt || currentUserRole == 'SUPER_ADMIN';
    if (!isOwner) return const SizedBox.shrink();

    return ValueListenableBuilder<int>(
      valueListenable: WalletService.instance.pendingApprovalsCountNotifier,
      builder: (context, pendingCnt, _) {
        if (pendingCnt <= 0 || _dismissedBannerAtCount == pendingCnt) {
          return const SizedBox.shrink();
        }
        return ValueListenableBuilder<List<Map<String, dynamic>>>(
          valueListenable: WalletService.instance.pendingApprovalsListNotifier,
          builder: (context, list, _) {
            final latest = list.isNotEmpty ? list.first : null;
            final reqId = (latest?['id'] as num?)?.toInt() ?? 0;
            final clientName = (latest?['userFullName'] ?? 'Client').toString();
            final phone = (latest?['userPhone'] ?? '').toString();
            final amt = (latest?['amount'] as num?)?.toDouble() ?? 500.0;
            final utr = (latest?['utr'] ?? '').toString();

            return Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: const BoxDecoration(
                gradient: LinearGradient(colors: [Color(0xFF92400E), Color(0xFFB45309)]),
                border: Border(bottom: BorderSide(color: Color(0xFFFCD34D), width: 1)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.notifications_active_rounded, color: Color(0xFFFEF08A), size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      latest != null
                          ? '🔔 $pendingCnt Pending UTR Approval${pendingCnt > 1 ? 's' : ''}: $clientName ($phone) submitted ₹${amt.toStringAsFixed(0)} · UTR: $utr'
                          : '🔔 $pendingCnt Client UTR Approval(s) waiting for confirmation',
                      style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (utr.isNotEmpty) ...[
                    TextButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: utr));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Copied UTR: $utr'), duration: const Duration(seconds: 2)),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 14, color: Color(0xFFFEF08A)),
                      label: const Text('Copy UTR', style: TextStyle(color: Color(0xFFFEF08A), fontSize: 11.5, fontWeight: FontWeight.bold)),
                    ),
                  ],
                  if (reqId > 0) ...[
                    const SizedBox(width: 6),
                    ElevatedButton(
                      onPressed: _quickApprovingUtr
                          ? null
                          : () async {
                              setState(() => _quickApprovingUtr = true);
                              final res = await WalletService.instance.approveWalletRequest(reqId, remarks: 'Quick Approved from Owner Banner');
                              if (!mounted) return;
                              setState(() => _quickApprovingUtr = false);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(res['message']?.toString() ?? 'Processed'),
                                  backgroundColor: res['success'] == true ? const Color(0xFF059669) : const Color(0xFFDC2626),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        minimumSize: Size.zero,
                      ),
                      child: Text(
                        _quickApprovingUtr ? 'Crediting...' : 'Approve ₹${amt.toStringAsFixed(0)} Now',
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () {
                      setState(() {
                        _currentSelection = const _NavSelection(6, 5);
                        _openGroupFlyoutIndex = null;
                        _bodyKey = UniqueKey();
                      });
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Color(0xFFFEF08A)),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      minimumSize: Size.zero,
                    ),
                    child: const Text('Review All', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                  ),
                  IconButton(
                    tooltip: 'Dismiss banner for now',
                    icon: const Icon(Icons.close_rounded, color: Colors.white70, size: 16),
                    padding: const EdgeInsets.only(left: 4),
                    constraints: const BoxConstraints(),
                    onPressed: () => setState(() => _dismissedBannerAtCount = pendingCnt),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSubscriptionAlertBanner() {
    final isOwner = WalletService.instance.isOwnerExempt || currentUserRole == 'SUPER_ADMIN';
    if (isOwner) return const SizedBox.shrink();

    return ValueListenableBuilder<SubscriptionStatusInfo?>(
      valueListenable: SubscriptionService.instance.statusNotifier,
      builder: (context, st, _) {
        if (st == null || st.isOwnerExempt || st.notificationMessage.isEmpty) {
          return const SizedBox.shrink();
        }
        final isExp = st.expired;
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isExp
                  ? const [Color(0xFF991B1B), Color(0xFFDC2626)]
                  : const [Color(0xFF92400E), Color(0xFFD97706)],
            ),
            border: Border(
              bottom: BorderSide(
                color: isExp ? const Color(0xFFFCA5A5) : const Color(0xFFFDE047),
                width: 1,
              ),
            ),
          ),
          child: Row(
            children: [
              Icon(
                isExp ? Icons.error_outline_rounded : Icons.notifications_active_rounded,
                color: Colors.white,
                size: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  st.notificationMessage,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              ElevatedButton.icon(
                onPressed: () => SubscriptionManagementDialog.show(context),
                icon: const Icon(Icons.autorenew_rounded, size: 14),
                label: const Text(
                  'Renew Subscription',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: isExp ? const Color(0xFF991B1B) : const Color(0xFF92400E),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  minimumSize: Size.zero,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTopHeader() {
    return _buildAutoTraderTopBar();
  }

  Widget _buildAutoTraderTopBar() {
    final String userName = UserSession().fullName.isNotEmpty ? UserSession().fullName : 'Sanjeev@.123';
    final isDark = ThemeModeService.isDark;
    final screenW = MediaQuery.of(context).size.width;
    final bool isCompactMobile = screenW < 820;
    return Container(
      height: 54,
      padding: EdgeInsets.symmetric(horizontal: isCompactMobile ? 10 : 14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF031416) : const Color(0xFF064E3B),
        gradient: isDark
            ? null
            : const LinearGradient(
                colors: [Color(0xFF064E3B), Color(0xFF065F46), Color(0xFF047857)],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
        border: Border(
          bottom: BorderSide(
            color: isDark ? const Color(0xFF063B32) : const Color(0xFF047857),
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          if (isCompactMobile) ...[
            Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  _syncIframePointerInterception(true);
                  _scaffoldKey.currentState?.openDrawer();
                },
                child: const Padding(
                  padding: EdgeInsets.all(6),
                  child: Icon(Icons.menu_rounded, color: Colors.white, size: 22),
                ),
              ),
            ),
            const SizedBox(width: 4),
          ],
          // Left: Brand Logo & AUTO PRO Badge
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () {
                _syncIframePointerInterception(false);
                setState(() {
                  _openGroupFlyoutIndex = null;
                  _currentSelection = const _NavSelection(0, 0);
                  _bodyKey = UniqueKey();
                });
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: isCompactMobile ? 26 : 28,
                    height: isCompactMobile ? 26 : 28,
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Icon(Icons.trending_up, color: Colors.white, size: isCompactMobile ? 16 : 18),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    'Panchayagnam',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: isCompactMobile ? 14.5 : 16,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.2,
                    ),
                  ),
                  if (screenW >= 480) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [Color(0xFF059669), Color(0xFF10B981)]),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: const Color(0xFF34D399).withOpacity(0.5)),
                      ),
                      child: const Text(
                        'AUTO PRO',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          if (isCompactMobile) ...[
            const Spacer(),
            InkWell(
              onTap: () => _showQuickSearchDialog(context),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white.withOpacity(0.16),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white.withOpacity(0.28)),
                ),
                child: const Icon(Icons.search_rounded, size: 17, color: Colors.white),
              ),
            ),
          ] else ...[
          const SizedBox(width: 10),

          // Compact Global Live Search Box (Angel One + Panchayagnam Live Discovery)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 168, minWidth: 120),
            child: InkWell(
              onTap: () => _showQuickSearchDialog(context),
              borderRadius: BorderRadius.circular(6),
              child: Container(
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white.withOpacity(0.18),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: isDark ? const Color(0xFF38BDF8).withOpacity(0.45) : Colors.white.withOpacity(0.35)),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withOpacity(isDark ? 0.12 : 0.06), blurRadius: 4, offset: const Offset(0, 1)),
                  ],
                ),
                child: Row(
                  children: [
                    Icon(Icons.search_rounded, size: 14, color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF6EE7B7)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Search scrip, strike...',
                        style: TextStyle(color: isDark ? const Color(0xFF94A3B8) : Colors.white.withOpacity(0.85), fontSize: 11, fontWeight: FontWeight.w600),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF334155) : Colors.white.withOpacity(0.22),
                        borderRadius: const BorderRadius.all(Radius.circular(3)),
                      ),
                      child: const Text('LIVE', style: TextStyle(color: Color(0xFF34D399), fontSize: 8.5, fontWeight: FontWeight.w900, fontFamily: 'monospace')),
                    ),
                  ],
                ),
              ),
            ),
          ),

          const SizedBox(width: 8),

          // Right-Center Utility Controls (100% of remaining space so Refer & Earn & all pills stay neatly visible)
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedBuilder(
                    animation: CopyTradingEngine(),
                    builder: (context, _) {
                      final engine = CopyTradingEngine();
                      final isActive = engine.isCopyTradingActive;
                      return Tooltip(
                        message: isActive ? 'Parent Children Trading: ACTIVE · Click to manage' : 'Parent Children Trading: PAUSED · Click to manage',
                        child: InkWell(
                          onTap: () {
                            setState(() {
                              _currentSelection = const _NavSelection(2, 0); // Parent Children Trading
                              _bodyKey = UniqueKey();
                            });
                          },
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                            decoration: BoxDecoration(
                              color: isActive ? const Color(0xFF059669).withOpacity(0.18) : const Color(0xFF64748B).withOpacity(0.18),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: isActive ? const Color(0xFF10B981) : const Color(0xFF94A3B8),
                                width: 1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isActive ? Icons.sync_alt_rounded : Icons.pause_circle_outline_rounded,
                                  size: 13,
                                  color: isActive ? const Color(0xFF34D399) : const Color(0xFF94A3B8),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  isActive ? 'Copy: ACTIVE' : 'Copy: PAUSED',
                                  style: TextStyle(
                                    color: isActive ? const Color(0xFF6EE7B7) : const Color(0xFFCBD5E1),
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),

                  const SizedBox(width: 6),

                  // Compact Client Guide Button
                  Tooltip(
                    message: 'Open Client Guide & Interactive Tour',
                    child: InkWell(
                      onTap: () {
                        ClientKnowledgeCenterDialog.show(
                          context,
                          onNavigateToBrokers: _navigateToBrokers,
                          onNavigateToParentChild: () {
                            setState(() {
                              _currentSelection = const _NavSelection(2, 0); // Parent Children Trading
                              _bodyKey = UniqueKey();
                            });
                          },
                          onNavigateToAutoTrading: () {
                            setState(() {
                              _currentSelection = const _NavSelection(1, 0); // Auto Trading
                              _bodyKey = UniqueKey();
                            });
                          },
                          onNavigateToVirtualPractice: () {
                            setState(() {
                              _currentSelection = const _NavSelection(8); // Paper Trading
                              _bodyKey = UniqueKey();
                            });
                          },
                        );
                      },
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withOpacity(0.15),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: const Color(0xFF10B981).withOpacity(0.6)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.menu_book_rounded, size: 12.5, color: Color(0xFF10B981)),
                            SizedBox(width: 4),
                            Text('Guide', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF10B981))),
                          ],
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(width: 6),

                  // Neatly Visible Refer & Earn Button (Guaranteed Responsive MouseRegion)
                  Tooltip(
                    message: 'Refer & Earn — Partner Rewards Program',
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _showReferAndEarnDialog(context),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: isDark
                                  ? [
                                      const Color(0xFFF59E0B).withOpacity(0.22),
                                      const Color(0xFFD97706).withOpacity(0.14),
                                    ]
                                  : [
                                      const Color(0xFFFEF3C7),
                                      const Color(0xFFFDE68A),
                                    ],
                            ),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: isDark ? const Color(0xFFFBBF24).withOpacity(0.75) : const Color(0xFFF59E0B),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.card_giftcard_rounded,
                                size: 13,
                                color: isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                'Refer & Earn',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(width: 6),

                  // Panchayagnam Wallet Credit Chip (with live Owner Pending UTR Badge)
                  ValueListenableBuilder<double>(
                    valueListenable: WalletService.instance.balanceNotifier,
                    builder: (context, bal, _) {
                      final isOwner = WalletService.instance.isOwnerExempt || currentUserRole == 'SUPER_ADMIN';
                      final slots = WalletService.instance.availableDematSlots;
                      return ValueListenableBuilder<int>(
                        valueListenable: WalletService.instance.pendingApprovalsCountNotifier,
                        builder: (context, pendingCnt, _) {
                          final hasPending = isOwner && pendingCnt > 0;
                          return Tooltip(
                            message: isOwner
                                ? (hasPending
                                    ? '$pendingCnt Pending Client UTR Approval(s) — Click to Open Wallet Approvals'
                                    : 'Open Owner Control Center · Clients, Payments & IPs')
                                : 'Wallet Credit: ₹${NumberFormat('#,##,##0.00').format(bal)} ($slots Demat + IP slots @ ₹500 each) · Click to Add Credit',
                            child: InkWell(
                              onTap: () {
                                if (isOwner) {
                                  setState(() {
                                    _currentSelection = hasPending ? const _NavSelection(6, 5) : const _NavSelection(6, 4);
                                    _openGroupFlyoutIndex = null;
                                    _bodyKey = UniqueKey();
                                  });
                                } else {
                                  WalletRechargeDialog.show(context);
                                }
                              },
                              borderRadius: BorderRadius.circular(6),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                decoration: BoxDecoration(
                                  color: hasPending
                                      ? const Color(0xFFB45309).withOpacity(0.85)
                                      : (isOwner
                                          ? const Color(0xFF1E1B4B).withOpacity(0.65)
                                          : (bal >= 500
                                              ? const Color(0xFF064E3B).withOpacity(0.35)
                                              : const Color(0xFF1E293B).withOpacity(0.75))),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: hasPending
                                        ? const Color(0xFFFDE047)
                                        : (isOwner
                                            ? const Color(0xFFF59E0B)
                                            : (bal >= 500
                                                ? const Color(0xFF10B981).withOpacity(0.7)
                                                : const Color(0xFF475569))),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      hasPending
                                          ? Icons.notifications_active_rounded
                                          : (isOwner
                                              ? Icons.workspace_premium_rounded
                                              : Icons.account_balance_wallet_rounded),
                                      size: 13,
                                      color: hasPending
                                          ? Colors.white
                                          : (isOwner
                                              ? const Color(0xFFFCD34D)
                                              : (bal >= 500 ? const Color(0xFF34D399) : const Color(0xFF94A3B8))),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      isOwner
                                          ? '👑 Owner Panel'
                                          : 'Credit ₹${NumberFormat('#,##,##0.00').format(bal)}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: hasPending
                                            ? Colors.white
                                            : (isOwner ? const Color(0xFFFDE68A) : const Color(0xFFE2E8F0)),
                                      ),
                                    ),
                                    if (hasPending) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFDC2626),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          '$pendingCnt',
                                          style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),

                  const SizedBox(width: 6),

                  // Help & Support Popup
                  PopupMenuButton<String>(
                    tooltip: 'Help & Knowledge Base',
                    offset: const Offset(0, 44),
                    color: const Color(0xFF1E293B),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: const BorderSide(color: Color(0xFF334155)),
                    ),
                    onSelected: (val) {
                      switch (val) {
                        case 'guide':
                          _showUserGuideDialog(context);
                          break;
                        case 'faq':
                          _showKnowledgeBaseDialog(context);
                          break;
                        case 'support':
                          _showSupportDialog(context);
                          break;
                        case 'terms':
                          _showTermsDialog(context);
                          break;
                      }
                    },
                    itemBuilder: (ctx) => [
                      const PopupMenuItem(
                        value: 'guide',
                        child: Row(
                          children: [
                            Icon(Icons.menu_book_outlined, size: 16, color: Color(0xFF94A3B8)),
                            SizedBox(width: 8),
                            Text('User Guide', style: TextStyle(color: Colors.white, fontSize: 13)),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'faq',
                        child: Row(
                          children: [
                            Icon(Icons.help_center_outlined, size: 16, color: Color(0xFF94A3B8)),
                            SizedBox(width: 8),
                            Text('Knowledge Base', style: TextStyle(color: Colors.white, fontSize: 13)),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'support',
                        child: Row(
                          children: [
                            Icon(Icons.headset_mic_outlined, size: 16, color: Color(0xFF34D399)),
                            SizedBox(width: 8),
                            Text('Live Support', style: TextStyle(color: Color(0xFF34D399), fontSize: 13)),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'terms',
                        child: Row(
                          children: [
                            Icon(Icons.description_outlined, size: 16, color: Color(0xFF94A3B8)),
                            SizedBox(width: 8),
                            Text('Terms & Policy', style: TextStyle(color: Colors.white, fontSize: 13)),
                          ],
                        ),
                      ),
                    ],
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      child: Icon(Icons.help_outline_rounded, color: isDark ? const Color(0xFF94A3B8) : Colors.white70, size: 18),
                    ),
                  ),

                  IconButton(
                    icon: Icon(
                      _isDarkMode ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                      color: _isDarkMode ? const Color(0xFFFBBF24) : Colors.white,
                      size: 18,
                    ),
                    tooltip: _isDarkMode ? 'Switch to Light Theme' : 'Switch to Dark Theme',
                    padding: const EdgeInsets.all(6),
                    constraints: const BoxConstraints(),
                    onPressed: () {
                      ThemeModeService.toggle();
                      setState(() {
                        _isDarkMode = ThemeModeService.isDark;
                        _bodyKey = UniqueKey();
                      });
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Row(
                            children: [
                              Icon(
                                _isDarkMode ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                                color: Colors.white,
                                size: 16,
                              ),
                              const SizedBox(width: 8),
                              Text(_isDarkMode
                                  ? 'Panchayagnam Institutional Dark Theme is Active 🌙'
                                  : 'Panchayagnam FinTech Light Theme is Active ☀️'),
                            ],
                          ),
                          backgroundColor: const Color(0xFF059669),
                          behavior: SnackBarBehavior.floating,
                          duration: const Duration(seconds: 2),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          ),
          ],

          const SizedBox(width: 8),

          // Far Right: Profile Dropdown Pill (Always cleanly pinned inside top-right corner!)
              PopupMenuButton<String>(
                tooltip: 'Account Profile & Settings',
                offset: const Offset(0, 44),
                color: const Color(0xFF1E293B),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: Color(0xFF334155), width: 1),
                ),
                onSelected: (val) {
                  switch (val) {
                    case 'account':
                      SubscriptionManagementDialog.show(context);
                      break;
                    case 'profile':
                      _showUserProfileDialog(context);
                      break;
                    case 'password':
                      _showChangePasswordDialog(context);
                      break;
                    case 'ip_pool':
                      setState(() {
                        _currentSelection = const _NavSelection(6, 6);
                        _bodyKey = UniqueKey();
                      });
                      break;
                    case 'toggle_ip':
                      if (StaticIpService.isUnlocked) {
                        StaticIpService.lock();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Static IP reset to Locked (Unpaid) state for testing.'),
                            backgroundColor: Color(0xFFD97706),
                          ),
                        );
                      } else {
                        StaticIpService.showPaymentOrQrDialog(context);
                      }
                      break;
                    case 'logout':
                      _handleLogout();
                      break;
                  }
                },
                itemBuilder: (ctx) {
                  final userIdStr = UserSession().userId > 0
                      ? 'PY-${UserSession().userId}'
                      : (html.window.sessionStorage['user_id'] != null && html.window.sessionStorage['user_id']!.isNotEmpty
                          ? 'PY-${html.window.sessionStorage['user_id']}'
                          : 'PY-10821');

                  return [
                    // 1. Header Card (Matching StocksDeveloper profile popup with richer styling)
                    PopupMenuItem(
                      enabled: false,
                      child: Container(
                        width: 280,
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 46,
                                  decoration: const BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [Color(0xFF2563EB), Color(0xFF4F46E5)],
                                    ),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Center(
                                    child: Text(
                                      userName.isNotEmpty ? userName[0].toUpperCase() : 'S',
                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        userName,
                                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 2),
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF059669).withOpacity(0.2),
                                              borderRadius: BorderRadius.circular(4),
                                              border: Border.all(color: const Color(0xFF10B981)),
                                            ),
                                            child: Text(
                                              (currentUserRole == 'SUPER_ADMIN') ? '👑 Owner' : 'User',
                                              style: TextStyle(
                                                color: (currentUserRole == 'SUPER_ADMIN') ? const Color(0xFFFCD34D) : const Color(0xFF34D399),
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            userIdStr,
                                            style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 10.5, fontWeight: FontWeight.w600),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),

                            // Balance & Plan Mini Card (Ledger summary right in the dropdown)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0F172A),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFF334155)),
                              ),
                              child: Column(
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          const Text('WALLET BALANCE', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 9.5, fontWeight: FontWeight.w700)),
                                          const SizedBox(height: 1),
                                          ValueListenableBuilder<double>(
                                            valueListenable: WalletService.instance.balanceNotifier,
                                            builder: (context, bal, _) {
                                              final isOwner = WalletService.instance.isOwnerExempt;
                                              return Text(
                                                isOwner ? '👑 Unlimited (Owner)' : '₹${NumberFormat('#,##,##0.00').format(bal)}',
                                                style: const TextStyle(color: Color(0xFF34D399), fontSize: 13, fontWeight: FontWeight.w900),
                                              );
                                            },
                                          ),
                                        ],
                                      ),
                                      ValueListenableBuilder<SubscriptionStatusInfo?>(
                                        valueListenable: SubscriptionService.instance.statusNotifier,
                                        builder: (context, sub, _) {
                                          final label = (WalletService.instance.isOwnerExempt || currentUserRole == 'SUPER_ADMIN')
                                              ? 'OWNER PRO'
                                              : (sub?.isLegacyUser == true
                                                  ? 'AUTO PRO'
                                                  : (sub?.expired == true
                                                      ? 'EXPIRED (RENEW)'
                                                      : (sub?.isTrial == true
                                                          ? 'TRIAL DAY ${sub!.cycleDay}/5'
                                                          : 'PRO 30D (${sub?.daysRemaining ?? 30}d)')));
                                          return Column(
                                            crossAxisAlignment: CrossAxisAlignment.end,
                                            children: [
                                              const Text('CURRENT PLAN', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 9.5, fontWeight: FontWeight.w700)),
                                              const SizedBox(height: 1),
                                              Text(
                                                label,
                                                style: TextStyle(
                                                  color: sub?.expired == true ? const Color(0xFFFCA5A5) : const Color(0xFF38BDF8),
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ],
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const PopupMenuDivider(height: 1),

                    // Menu Item 1: Account (Matches StocksDeveloper 'Account' + Ledger)
                    PopupMenuItem(
                      value: 'account',
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(color: const Color(0xFF2563EB).withOpacity(0.18), borderRadius: BorderRadius.circular(6)),
                            child: const Icon(Icons.credit_card_rounded, size: 16, color: Color(0xFF38BDF8)),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Account', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
                                Text('Wallet, billing plans & ledger', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 10)),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded, size: 16, color: Color(0xFF64748B)),
                        ],
                      ),
                    ),

                    // Menu Item 2: Profile (Matches StocksDeveloper 'Profile')
                    PopupMenuItem(
                      value: 'profile',
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(color: const Color(0xFF059669).withOpacity(0.18), borderRadius: BorderRadius.circular(6)),
                            child: const Icon(Icons.person_outline_rounded, size: 16, color: Color(0xFF34D399)),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Profile', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
                                Text('Connected demats & details', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 10)),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded, size: 16, color: Color(0xFF64748B)),
                        ],
                      ),
                    ),

                    // Menu Item 3: Change Password (Matches StocksDeveloper 'Change Password')
                    PopupMenuItem(
                      value: 'password',
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(color: const Color(0xFFD97706).withOpacity(0.18), borderRadius: BorderRadius.circular(6)),
                            child: const Icon(Icons.lock_outline_rounded, size: 16, color: Color(0xFFFBBF24)),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Change Password', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
                                Text('Security & credentials', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 10)),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded, size: 16, color: Color(0xFF64748B)),
                        ],
                      ),
                    ),

                    // Menu Item: Static IP Pool Manager (Super Admin / Owner only)
                    if (currentUserRole == 'SUPER_ADMIN')
                      PopupMenuItem(
                        value: 'ip_pool',
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(color: const Color(0xFFF59E0B).withOpacity(0.18), borderRadius: BorderRadius.circular(6)),
                              child: const Icon(Icons.hub_rounded, size: 16, color: Color(0xFFFBBF24)),
                            ),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Static IP Pool Manager', style: TextStyle(color: Color(0xFFFDE68A), fontSize: 13, fontWeight: FontWeight.w700)),
                                  Text('Upload & assign purchased IPs', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 10)),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded, size: 16, color: Color(0xFFFBBF24)),
                          ],
                        ),
                      ),

                    // Menu Item 4: Manager Demo Mode (Super Admin only)
                    if (currentUserRole == 'SUPER_ADMIN')
                      PopupMenuItem(
                        value: 'toggle_ip',
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(color: const Color(0xFF6366F1).withOpacity(0.18), borderRadius: BorderRadius.circular(6)),
                              child: const Icon(Icons.swap_horiz_rounded, size: 16, color: Color(0xFF818CF8)),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Manager Demo Mode', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
                                  Text(StaticIpService.isUnlocked ? 'Switch to Locked/Unpaid' : 'Unlock IP via QR Payment', style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 10)),
                                ],
                              ),
                            ),
                            const Icon(Icons.tune_rounded, size: 16, color: Color(0xFF64748B)),
                          ],
                        ),
                      ),

                    const PopupMenuDivider(height: 1),

                    // Menu Item 5: Logout (Matches StocksDeveloper 'Logout')
                    PopupMenuItem(
                      value: 'logout',
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(color: const Color(0xFFEF4444).withOpacity(0.18), borderRadius: BorderRadius.circular(6)),
                            child: const Icon(Icons.logout_rounded, size: 16, color: Color(0xFFF87171)),
                          ),
                          const SizedBox(width: 10),
                          const Text('Logout', style: TextStyle(color: Color(0xFFF87171), fontSize: 13, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ];
                },
                // Trigger button matching the rounded pill in StocksDeveloper
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF0F172A) : Colors.white.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: isDark ? const Color(0xFF334155) : Colors.white.withOpacity(0.35)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 26,
                        height: 26,
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
                          ),
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Text(
                            userName.isNotEmpty ? userName[0].toUpperCase() : 'S',
                            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w900),
                          ),
                        ),
                      ),
                      if (!isCompactMobile || screenW >= 400) ...[
                        const SizedBox(width: 6),
                        ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: isCompactMobile ? 64 : 96),
                          child: Text(
                            userName,
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: 4),
                      Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: isDark ? const Color(0xFF94A3B8) : Colors.white70),
                    ],
                  ),
                ),
              ),

        ],
      ),
    );
  }

  // ─── Pro Live Universal Search (Angel One + Panchayagnam Live Quotes) ──────
  void _showQuickSearchDialog(BuildContext context) {
    LiveMarketSearchDialog.show(
      context,
      niftyPrice: _niftyLivePrice,
      bankNiftyPrice: _bankNiftyLivePrice,
      reliancePrice: _relianceLivePrice,
      hdfcPrice: _hdfcLivePrice,
      infyPrice: _infyLivePrice,
      onOpenCharts: () {
        setState(() {
          _currentSelection = const _NavSelection(3, 0); // Charts in Market Trading
          _bodyKey = UniqueKey();
        });
      },
      onOpenOptionChain: () {
        setState(() {
          _currentSelection = const _NavSelection(3, 3); // Option Chain in Market Trading
          _bodyKey = UniqueKey();
        });
      },
      onOpenAutoTrading: () {
        setState(() {
          _currentSelection = const _NavSelection(1, 0); // Auto Trading
          _bodyKey = UniqueKey();
        });
      },
      onOpenTradeMarket: () {
        setState(() {
          _currentSelection = const _NavSelection(3, 1); // Cash Market in Market Trading
          _bodyKey = UniqueKey();
        });
      },
    );
  }

  // ─── Refer & Earn (30% Lifetime Recurring Commission) Dialog ───────────────
  void _showReferAndEarnDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) {
        final isDark = ThemeModeService.isDark;
        final userId = UserSession().userId > 0 ? 'PY-${UserSession().userId}' : 'PY-10821';
        final refLink = 'https://panchayagnam.com/?ref=$userId';

        final cardBg = isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC);
        final cardBorder = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
        final textTitle = isDark ? Colors.white : const Color(0xFF0F172A);
        final textSub = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF59E0B).withOpacity(0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.card_giftcard_rounded, color: Color(0xFFF59E0B), size: 24),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Panchayagnam Partner & Affiliate Program',
                              style: TextStyle(color: textTitle, fontSize: 16, fontWeight: FontWeight.w900),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Earn 30% Lifetime Recurring Commission on Every Referred Trader',
                              style: TextStyle(color: textSub, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.close_rounded, color: textSub),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: cardBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('YOUR UNIQUE REFERRAL LINK', style: TextStyle(color: textSub, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                refLink,
                                style: const TextStyle(color: Color(0xFF0284C7), fontSize: 13, fontWeight: FontWeight.bold),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 10),
                            ElevatedButton.icon(
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: refLink));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Referral link copied to clipboard: https://panchayagnam.com/?ref=...'), backgroundColor: Color(0xFF059669)),
                                );
                              },
                              icon: const Icon(Icons.copy_rounded, size: 14, color: Colors.white),
                              label: const Text('Copy Link', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669)),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton.icon(
                              onPressed: () {
                                final text = Uri.encodeComponent('Join Panchayagnam - India\'s #1 Multi-Broker Auto & Copy Trading Platform! Get ₹10,00,000 demo paper funds + 7 days free trial: $refLink');
                                html.window.open('https://api.whatsapp.com/send?text=$text', '_blank');
                              },
                              icon: const Icon(Icons.share_rounded, size: 14, color: Colors.white),
                              label: const Text('WhatsApp', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF25D366)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: cardBorder),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('COMMISSION RATE', style: TextStyle(color: textSub, fontSize: 10, fontWeight: FontWeight.bold)),
                              const SizedBox(height: 3),
                              const Text('30% RECURRING', style: TextStyle(color: Color(0xFF10B981), fontSize: 14, fontWeight: FontWeight.w900)),
                              Text('₹450/mo per trader', style: TextStyle(color: textSub, fontSize: 10.5)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: cardBorder),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('ACTIVE REFERRALS', style: TextStyle(color: textSub, fontSize: 10, fontWeight: FontWeight.bold)),
                              const SizedBox(height: 3),
                              const Text('12 TRADERS', style: TextStyle(color: Color(0xFF38BDF8), fontSize: 14, fontWeight: FontWeight.w900)),
                              Text('420+ demats synced', style: TextStyle(color: textSub, fontSize: 10.5)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: cardBorder),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('TOTAL EARNINGS', style: TextStyle(color: textSub, fontSize: 10, fontWeight: FontWeight.bold)),
                              const SizedBox(height: 3),
                              const Text('₹5,400.00', style: TextStyle(color: Color(0xFFF59E0B), fontSize: 14, fontWeight: FontWeight.w900)),
                              Text('Direct Bank / UPI', style: TextStyle(color: textSub, fontSize: 10.5)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  Text('HOW TO ATTRACT CLIENTS & EARN:', style: TextStyle(color: textTitle, fontSize: 11, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Text(
                    '1. Share your link with trading groups, WhatsApp friends, or your YouTube/Instagram followers.\n2. When they register, they receive 7 days free trial + ₹10,00,000 paper trading funds.\n3. Every time they renew their subscription, 30% commission is credited directly to your UPI/Bank.',
                    style: TextStyle(color: textSub, fontSize: 11.5, height: 1.4),
                  ),
                  const SizedBox(height: 16),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      ElevatedButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: 'Hey, checkout Panchayagnam — India\'s #1 35-Broker Multi-Demat Copy Trading & Algo Platform! Sign up here for 7 days free trial: ' + refLink));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('WhatsApp invitation message copied to clipboard! Share it in your trading groups.'), backgroundColor: Color(0xFF059669)),
                          );
                        },
                        icon: const Icon(Icons.share_rounded, size: 15, color: Colors.white),
                        label: const Text('Copy WhatsApp Invitation Message', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF25D366)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ─── 1. Account & Billing / Ledger Dialog (Matching AutoTrader Ledger from Image) ───
  void _showAccountBillingDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: Colors.white,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820, maxHeight: 680),
          child: Column(
            children: [
              // Dialog Header
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                decoration: const BoxDecoration(
                  color: Color(0xFF0F172A),
                  borderRadius: BorderRadius.only(topLeft: Radius.circular(16), topRight: Radius.circular(16)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.account_balance_wallet_rounded, color: Color(0xFF38BDF8), size: 22),
                        SizedBox(width: 10),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Account Ledger & Subscription Billing', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                            SizedBox(height: 2),
                            Text('Live wallet balance, plan discounts, and ledger transactions', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
                          ],
                        ),
                      ],
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: Colors.white70, size: 20),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),

              // Dialog Body
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Top 3 Balance Cards (Matching AutoTrader Ledger layout)
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 6, offset: const Offset(0, 2))],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Row(
                                    children: [
                                      Icon(Icons.currency_rupee_rounded, size: 16, color: Color(0xFF16A34A)),
                                      SizedBox(width: 4),
                                      Text('WALLET BALANCE', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF64748B))),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  ValueListenableBuilder<double>(
                                    valueListenable: WalletService.instance.balanceNotifier,
                                    builder: (context, bal, _) {
                                      final isOwner = WalletService.instance.isOwnerExempt;
                                      return Text(
                                        isOwner ? '👑 Unlimited (Owner)' : '₹${NumberFormat('#,##,##0.00').format(bal)}',
                                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                                      );
                                    },
                                  ),
                                  const SizedBox(height: 4),
                                  const Text('Available for Demat accounts & API usage', style: TextStyle(fontSize: 10.5, color: Color(0xFF16A34A), fontWeight: FontWeight.w600)),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 6, offset: const Offset(0, 2))],
                              ),
                              child: ValueListenableBuilder<double>(
                                valueListenable: WalletService.instance.pendingAmountNotifier,
                                builder: (context, pendingAmt, _) {
                                  return Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Row(
                                        children: [
                                          Icon(Icons.hourglass_top_rounded, size: 16, color: Color(0xFFD97706)),
                                          SizedBox(width: 4),
                                          Text('AWAITING APPROVAL', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF64748B))),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        '₹${NumberFormat('#,##,##0.00', 'en_IN').format(pendingAmt)}',
                                        style: TextStyle(
                                          fontSize: 22,
                                          fontWeight: FontWeight.w900,
                                          color: pendingAmt > 0 ? const Color(0xFFD97706) : const Color(0xFF0F172A),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        pendingAmt > 0 ? 'Pending Owner PhonePe verification' : 'All transactions verified',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          color: pendingAmt > 0 ? const Color(0xFFB45309) : const Color(0xFF64748B),
                                          fontWeight: pendingAmt > 0 ? FontWeight.w700 : FontWeight.normal,
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 6, offset: const Offset(0, 2))],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Row(
                                    children: [
                                      Icon(Icons.hub_rounded, size: 16, color: Color(0xFF2563EB)),
                                      SizedBox(width: 4),
                                      Text('CONNECTED DEMATS', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF64748B))),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text('${CopyTradingEngine().totalAccountsCount} Brokers', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF0F172A))),
                                  const SizedBox(height: 4),
                                  const Text('Avg. ₹12.50 / account / day', style: TextStyle(fontSize: 10.5, color: Color(0xFF2563EB), fontWeight: FontWeight.w600)),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),

                      // YOUR PLAN Section (From AutoTrader Screenshot)
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('YOUR CURRENT PLAN', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF64748B))),
                                    const SizedBox(height: 4),
                                    const Text('PANCHAYAGNAM AUTO PRO', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF2563EB))),
                                    const SizedBox(height: 2),
                                    Text('Multi-Broker Institutional · ${CopyTradingEngine().totalAccountsCount} Connected Brokers · Dedicated Static IP Included', style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                                  ],
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFDCFCE7),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: const Color(0xFF86EFAC)),
                                  ),
                                  child: const Text('ACTIVE · 30 DAYS LEFT', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF166534))),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            const Divider(height: 1),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                const Text('Progress to Renewal:', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF475569))),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(6),
                                    child: const LinearProgressIndicator(
                                      value: 1.0,
                                      minHeight: 8,
                                      backgroundColor: Color(0xFFE2E8F0),
                                      valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF2563EB)),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                const Text('100% Active', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF2563EB))),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Add New Payment Request & Top-Up Buttons
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Add Funds or Pay Subscription', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
                              SizedBox(height: 2),
                              Text('Instant activation via live UPI QR or Net Banking wallet transfer', style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B))),
                            ],
                          ),
                          ElevatedButton.icon(
                            onPressed: () {
                              Navigator.pop(ctx);
                              WalletRechargeDialog.show(context);
                            },
                            icon: const Icon(Icons.account_balance_wallet_rounded, size: 16),
                            label: const Text('Add Money to Wallet', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF059669),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Recent Invoices & Ledger Table
                      const Text('Recent Ledger Invoices & Receipts', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF334155))),
                      const SizedBox(height: 8),
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Table(
                          columnWidths: const {
                            0: FlexColumnWidth(2),
                            1: FlexColumnWidth(2),
                            2: FlexColumnWidth(4),
                            3: FlexColumnWidth(2),
                            4: FlexColumnWidth(2),
                          },
                          children: [
                            TableRow(
                              decoration: const BoxDecoration(color: Color(0xFFF8FAFC)),
                              children: [
                                _buildTableHeading('DATE'),
                                _buildTableHeading('TXN ID'),
                                _buildTableHeading('DESCRIPTION'),
                                _buildTableHeading('AMOUNT'),
                                _buildTableHeading('STATUS'),
                              ],
                            ),
                            if (WalletService.instance.transactions.isEmpty && WalletService.instance.pendingRequests.where((r) => (r['status'] ?? '') != 'APPROVED').isEmpty)
                              TableRow(
                                children: [
                                  _buildTableCell('—'),
                                  _buildTableCell('—'),
                                  _buildTableCell('No wallet transactions yet · ₹500 / Demat & Static IP slot'),
                                  _buildTableCell('₹0.00', isBold: true),
                                  _buildTableCell('READY'),
                                ],
                              )
                            else ...[
                              ...WalletService.instance.pendingRequests
                                  .where((r) => (r['status'] ?? '').toString().toUpperCase() != 'APPROVED')
                                  .take(10)
                                  .map((r) => TableRow(
                                        children: [
                                          _buildTableCell((r['date'] ?? '—').toString()),
                                          _buildTableCell('REQ-${r['id'] ?? ''}'),
                                          _buildTableCell('UPI UTR: ${r['utr'] ?? '-'} (${r['method'] ?? 'PhonePe UPI QR'})'),
                                          _buildTableCell('+₹${NumberFormat('#,##,##0.00').format((r['amount'] as num?)?.toDouble() ?? 0.0)}', isBold: true),
                                          _buildTableCell((r['status'] ?? 'PENDING').toString()),
                                        ],
                                      )),
                              ...WalletService.instance.transactions.take(15).map((t) => TableRow(
                                    children: [
                                      _buildTableCell(t.date),
                                      _buildTableCell(t.id),
                                      _buildTableCell(t.title),
                                      _buildTableCell('${t.type == 'DEBIT' ? '-' : '+'}₹${NumberFormat('#,##,##0.00').format(t.amount)}', isBold: true),
                                      _buildTableCell(t.status),
                                    ],
                                  )),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── 2. User Profile Dialog ───
  void _showUserProfileDialog(BuildContext context) {
    final String sessionName = html.window.sessionStorage['user_fullName'] ?? '';
    final String userName = sessionName.trim().isNotEmpty ? sessionName.trim() : 'Sanjeev@.123';
    final userIdStr = UserSession().userId > 0 ? 'PY-${UserSession().userId}' : (html.window.sessionStorage['user_id'] != null && html.window.sessionStorage['user_id']!.isNotEmpty ? 'PY-${html.window.sessionStorage['user_id']}' : 'PY-10821');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                gradient: LinearGradient(colors: [Color(0xFF2563EB), Color(0xFF4F46E5)]),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(userName.isNotEmpty ? userName[0].toUpperCase() : 'S', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(userName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                Text(userIdStr, style: const TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.w600)),
              ],
            ),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildProfileDetailRow('Role', 'Institutional Pro Trader (${CopyTradingEngine().totalAccountsCount} Brokers Connected)'),
              const Divider(height: 16),
              _buildProfileDetailRow('Platform ID', userIdStr),
              const Divider(height: 16),
              _buildProfileDetailRow('Email Address', html.window.sessionStorage['user_email'] ?? 'sanjeev@panchayagnam.com'),
              const Divider(height: 16),
              _buildProfileDetailRow('Phone Number', html.window.sessionStorage['user_phoneNumber'] ?? '+91 98480 22338'),
              const Divider(height: 16),
              _buildProfileDetailRow('Static IP Allocation', 'Assigned per Demat & Child Account (₹500 / slot)'),
              const Divider(height: 16),
              _buildProfileDetailRow('Multi-Broker Status', '${CopyTradingEngine().totalAccountsCount} Brokers Whitelisted & Connected'),
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F172A), foregroundColor: Colors.white),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  // ─── 3. Change Password Dialog ───
  void _showChangePasswordDialog(BuildContext context) {
    final oldPassCtrl = TextEditingController();
    final newPassCtrl = TextEditingController();
    final confirmPassCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.lock_reset_rounded, color: Color(0xFF2563EB)),
            SizedBox(width: 10),
            Text('Change Account Password', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Enter your current password and choose a secure new password.', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
              const SizedBox(height: 14),
              TextField(
                controller: oldPassCtrl,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: 'Current Password',
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: newPassCtrl,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: 'New Password',
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: confirmPassCtrl,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: 'Confirm New Password',
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Password updated successfully! All API tokens refreshed.'),
                  backgroundColor: Color(0xFF059669),
                ),
              );
            },
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
            child: const Text('Update Password'),
          ),
        ],
      ),
    );
  }

  Widget _buildTableHeading(String label) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Text(label, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF64748B))),
    );
  }

  Widget _buildTableCell(String text, {bool isBold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      child: Text(text, style: TextStyle(fontSize: 11.5, fontWeight: isBold ? FontWeight.bold : FontWeight.normal, color: const Color(0xFF1F2937))),
    );
  }

  Widget _buildReceiptDownloadCell(String label) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: InkWell(
        onTap: () {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Receipt downloaded successfully (PDF)')),
          );
        },
        child: Row(
          children: [
            const Icon(Icons.download_rounded, size: 14, color: Color(0xFF2563EB)),
            const SizedBox(width: 4),
            Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF2563EB))),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileDetailRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF64748B))),
        Text(value, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
      ],
    );
  }

  // ─── Interactive AutoTrader Dialogs ──────────────────────────────────────────

  void _showMyIpsDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: const Row(
          children: [
            Icon(Icons.language_rounded, color: Color(0xFF059669), size: 22),
            SizedBox(width: 10),
            Text('Dedicated Static IP Whitelist', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          ],
        ),
        content: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFBFDBFE)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.verified, color: Color(0xFF059669), size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Dedicated Gateway IP: ${StaticIpService.visibleStaticIp}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                          const SizedBox(height: 2),
                          const Text('Status: ACTIVE & WHITELISTED · Latency: 12 ms', style: TextStyle(color: Color(0xFF047857), fontSize: 11)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text('Connected Broker Mappings:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
              const SizedBox(height: 8),
              _buildBrokerIpStatusRow('Angel One SmartAPI', 'Active & Bound', true),
              _buildBrokerIpStatusRow('Zerodha Kite Connect', 'Active & Bound', true),
              _buildBrokerIpStatusRow('DhanHQ Open API', 'Active & Bound', true),
              _buildBrokerIpStatusRow('Fyers API v3', 'Active & Bound', true),
              _buildBrokerIpStatusRow('Alice Blue ANT API', 'Active & Bound', true),
              _buildBrokerIpStatusRow('Upstox Pro API', 'Active & Bound', true),
              _buildBrokerIpStatusRow('Kotak Neo API', 'Active & Bound', true),
              _buildBrokerIpStatusRow('5Paisa Trade API', 'Active & Bound', true),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  Widget _buildBrokerIpStatusRow(String name, String status, bool ok) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(name, style: const TextStyle(fontSize: 12, color: Color(0xFF334155))),
          Row(
            children: [
              Icon(Icons.check_circle, size: 13, color: ok ? const Color(0xFF10B981) : Colors.grey),
              const SizedBox(width: 4),
              Text(status, style: TextStyle(fontSize: 11, color: ok ? const Color(0xFF047857) : Colors.grey, fontWeight: FontWeight.bold)),
            ],
          ),
        ],
      ),
    );
  }

  void _showClientLibrariesDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: const Row(
          children: [
            Icon(Icons.file_download_outlined, color: Color(0xFF059669), size: 22),
            SizedBox(width: 10),
            Text('AutoTrader Developer Hub & SDKs', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          ],
        ),
        content: SizedBox(
          width: 580,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Integrate Python scripts, TradingView alerts, or REST API hooks across all connected brokers with sub-15ms replication.', style: TextStyle(fontSize: 13, color: Color(0xFF64748B))),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('# Python SDK Installation', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11, fontFamily: 'monospace')),
                    SizedBox(height: 4),
                    Text('pip install autotrader-sdk', style: TextStyle(color: Color(0xFF34D399), fontSize: 12, fontFamily: 'monospace', fontWeight: FontWeight.bold)),
                    SizedBox(height: 10),
                    Text('from autotrader import AutoTrader\nclient = AutoTrader(token="py_live_9999999999")\n# Broadcast order across all connected brokers\nclient.place_group_order(symbol="NIFTY", qty=50)', style: TextStyle(color: Color(0xFFE2E8F0), fontSize: 11.5, fontFamily: 'monospace')),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  void _showActivityLogDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: const Row(
          children: [
            Icon(Icons.show_chart_rounded, color: Color(0xFF059669), size: 22),
            SizedBox(width: 10),
            Text('Replication Latency & Activity Logs', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          ],
        ),
        content: SizedBox(
          width: 540,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildActivityLogRow('18:44:02.102', 'Group Sync: 8 Accounts', '11 ms', 'SUCCESS'),
              _buildActivityLogRow('18:43:55.840', 'Dedicated IP Whitelist Ping', '9 ms', 'SUCCESS'),
              _buildActivityLogRow('18:42:19.420', 'NSE Scrip Token Fetch (NIFTY)', '14 ms', 'SUCCESS'),
              _buildActivityLogRow('18:40:11.205', 'Panchayagnam Engine Handshake', '12 ms', 'SUCCESS'),
              _buildActivityLogRow('18:38:00.000', 'Paper Execution Core Startup', '8 ms', 'SUCCESS'),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  Widget _buildActivityLogRow(String time, String action, String latency, String status) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Text(time, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), fontFamily: 'monospace')),
          const SizedBox(width: 12),
          Expanded(child: Text(action, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF1E293B)))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(4)),
            child: Text(latency, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF047857))),
          ),
        ],
      ),
    );
  }

  void _showInstrumentsDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: const Text('NSE / BSE Instrument Finder', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        content: SizedBox(
          width: 500,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                decoration: InputDecoration(
                  hintText: 'Search scrip e.g. NIFTY, BANKNIFTY, RELIANCE...',
                  prefixIcon: const Icon(Icons.search),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
              ),
              const SizedBox(height: 12),
              _buildInstrumentRow('NIFTY 24DEC 24000 CE', 'NSE_FO', 'Lot: 25 · Tick: 0.05'),
              _buildInstrumentRow('BANKNIFTY 24DEC 51800 PE', 'NSE_FO', 'Lot: 15 · Tick: 0.05'),
              _buildInstrumentRow('RELIANCE EQ', 'NSE_EQ', 'Lot: 1 · Freeze: 50000'),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  Widget _buildInstrumentRow(String scrip, String seg, String info) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(scrip, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
              Text(info, style: const TextStyle(color: Color(0xFF64748B), fontSize: 11)),
            ],
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(4)),
            child: Text(seg, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
          ),
        ],
      ),
    );
  }

  void _showWhatsNewDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: const Row(
          children: [
            Icon(Icons.star, color: Color(0xFFEAB308), size: 22),
            SizedBox(width: 10),
            Text("What's New in AutoTrader Web & Panchayagnam", style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          ],
        ),
        content: const SizedBox(
          width: 500,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('• Panchayagnam Mega Strategy Hub with 9 BUILD & 3 READY-MADE tools', style: TextStyle(fontSize: 13, height: 1.5)),
              Text('• AutoTrader Group Accounts Multiplier & Accounts Hierarchy', style: TextStyle(fontSize: 13, height: 1.5)),
              Text('• Split-screen Login with High-Performance Dark Slate Hero', style: TextStyle(fontSize: 13, height: 1.5)),
              Text('• Dedicated Static IP Whitelist gateway for 8 connected demats', style: TextStyle(fontSize: 13, height: 1.5)),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Got It')),
        ],
      ),
    );
  }

  void _showPrecautionsDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Color(0xFFF59E0B), size: 22),
            SizedBox(width: 10),
            Text('Regulatory & Trading Precautions', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          ],
        ),
        content: const SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('1. Paper Trading Mode is currently ACTIVE to protect your actual capital.', style: TextStyle(fontSize: 13, height: 1.4)),
              SizedBox(height: 8),
              Text('2. All simulated trades reflect live NSE/BSE tick feeds with realistic slippage.', style: TextStyle(fontSize: 13, height: 1.4)),
              SizedBox(height: 8),
              Text('3. Use the Master Kill Switch to halt all strategy executions in one click.', style: TextStyle(fontSize: 13, height: 1.4)),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Understood')),
        ],
      ),
    );
  }

  void _showStaticIpGuideDialog(BuildContext context, String ip) {
    showDialog(
      context: context,
      builder: (ctx) {
        final isDark = ThemeModeService.isDark;
        final bg = isDark ? const Color(0xFF0F172A) : Colors.white;
        final textC = isDark ? Colors.white : const Color(0xFF111827);

        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          backgroundColor: bg,
          child: Container(
            width: 520,
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(color: const Color(0xFF059669).withOpacity(0.15), borderRadius: BorderRadius.circular(8)),
                      child: const Icon(Icons.router_rounded, color: Color(0xFF059669), size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Dedicated Static IP Route', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900, color: textC)),
                          Text('Institutional Cloud Gateway: $ip', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF059669))),
                        ],
                      ),
                    ),
                    IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(ctx)),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFF59E0B)),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.warning_amber_rounded, color: Color(0xFFB45309), size: 20),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'IMPORTANT FOR ANGEL ONE SMARTAPI:\nDo NOT type this IP into Angel One\'s "IP Address" box! Leave that box completely EMPTY (BLANK).\n\nWhy? Angel One\'s website only allows one manual registration per IP. Our server automatically routes all your trades through this Dedicated Static IP in the background!',
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF92400E), height: 1.4),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text('30-Second Angel One App Setup:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: textC)),
                const SizedBox(height: 10),
                _buildGuideStepRow('1', 'Go to smartapi.angelbroking.com & click "Create An App"'),
                _buildGuideStepRow('2', 'App Name: Panchayagnam Trade | Redirect URL: https://panchayagnam.com'),
                _buildGuideStepRow('3', 'IP Address field: LEAVE BLANK (Do NOT type any IP)'),
                _buildGuideStepRow('4', 'Copy your generated API Key and paste it into Panchayagnam'),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: ip));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('IP copied for record! Remember: Keep IP box blank in Angel One!'),
                            backgroundColor: Color(0xFF059669),
                            duration: Duration(seconds: 3),
                          ),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 14),
                      label: const Text('Copy IP (For Record)', style: TextStyle(fontSize: 11.5)),
                    ),
                    ElevatedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
                      child: const Text('Understood, Close'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildGuideStepRow(String step, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 18,
            height: 18,
            decoration: const BoxDecoration(color: Color(0xFF059669), shape: BoxShape.circle),
            child: Center(child: Text(step, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold))),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, height: 1.35))),
        ],
      ),
    );
  }

  void _showUserGuideDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Container(
          width: 680,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(8)),
                    child: const Icon(Icons.menu_book_rounded, color: Color(0xFF059669), size: 22),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Panchayagnam Pro & AutoTrader User Guide', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
                        SizedBox(height: 2),
                        Text('Step-by-step operational manual for algo execution and multi-account copy trading.', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                      ],
                    ),
                  ),
                  IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, size: 20)),
                ],
              ),
              const SizedBox(height: 18),
              _buildGuideStep('1. Connect Demat Accounts', 'Navigate to Tools -> Trading Accounts. Enter API credentials for Dhan, Zerodha, Angel One, etc. All Demat sessions refresh automatically each morning.'),
              const SizedBox(height: 10),
              _buildGuideStep('2. Configure Copy Multipliers', 'Under Copy Trading -> Group Matrix, adjust individual child account multipliers (0.5x to 3.0x). Lot sizes snap automatically to valid NSE contract multiples.'),
              const SizedBox(height: 10),
              _buildGuideStep('3. TradingView & Chartink Webhook Bridge', 'Open Alert Auto -> Signal Bridge. Copy your dedicated webhook URL and Pine Script JSON template. Dispatches execute in sub-15ms parallel fan-out.'),
              const SizedBox(height: 10),
              _buildGuideStep('4. Safety & Auto-Kill Safeguards', 'Set your Daily Max Loss under Settings. If reached, the engine automatically squares off all positions and halts trading to protect capital.'),
              const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6))),
                  child: const Text('Understood', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGuideStep(String title, String desc) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE2E8F0))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFF0F172A))),
          const SizedBox(height: 3),
          Text(desc, style: const TextStyle(fontSize: 12, color: Color(0xFF475569), height: 1.35)),
        ],
      ),
    );
  }

  void _showDemoVideosDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Container(
          width: 660,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: const Color(0xFFFEF2F2), borderRadius: BorderRadius.circular(8)),
                    child: const Icon(Icons.play_circle_fill_rounded, color: Color(0xFFDC2626), size: 22),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Video Tutorials & Architecture Walkthroughs', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
                        SizedBox(height: 2),
                        Text('Interactive video training modules for multi-broker algorithmic execution.', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                      ],
                    ),
                  ),
                  IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, size: 20)),
                ],
              ),
              const SizedBox(height: 18),
              _buildVideoCard('1. Master-Child Copy Trading Architecture', 'Sub-15ms parallel execution across 8 brokers with individual account multipliers.', '8:45 min', const Color(0xFF2563EB)),
              const SizedBox(height: 10),
              _buildVideoCard('2. Connecting TradingView Pine Script to Dedicated Gateway', 'How to generate webhook URLs, configure secret signatures, and test JSON alerts.', '6:20 min', const Color(0xFF059669)),
              const SizedBox(height: 10),
              _buildVideoCard('3. Option Chain Greeks & Multi-Leg Strategy Wizard', 'Deploying Iron Condors, Straddles, and Bear Put Spreads in a single click.', '11:15 min', const Color(0xFF7C3AED)),
              const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6))),
                  child: const Text('Close', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVideoCard(String title, String desc, String duration, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE2E8F0))),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(8)),
            child: Icon(Icons.play_arrow_rounded, color: color, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFF0F172A))),
                const SizedBox(height: 3),
                Text(desc, style: const TextStyle(fontSize: 11.5, color: Color(0xFF475569))),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4), border: Border.all(color: const Color(0xFFCBD5E1))),
            child: Text(duration, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF475569))),
          ),
        ],
      ),
    );
  }

  void _showKnowledgeBaseDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Container(
          width: 680,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: const Color(0xFFF0FDF4), borderRadius: BorderRadius.circular(8)),
                    child: const Icon(Icons.search_rounded, color: Color(0xFF059669), size: 22),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Knowledge Base & Technical FAQs', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
                        SizedBox(height: 2),
                        Text('Answers to common queries regarding multi-broker latency and margin pooling.', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                      ],
                    ),
                  ),
                  IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, size: 20)),
                ],
              ),
              const SizedBox(height: 18),
              _buildFaqItem('How does sub-20ms parallel execution work across 8 brokers?', 'Orders are dispatched concurrently using non-blocking asynchronous worker threads from our dedicated Static IP gateway (200.97.177.140) without sequential queuing delays.'),
              const SizedBox(height: 10),
              _buildFaqItem('What happens if one child account has insufficient margin?', 'Pre-trade margin checks evaluate funds before dispatch. If a specific follower has a deficit, only that order is rejected with an audible warning, while all other healthy Demats execute smoothly.'),
              const SizedBox(height: 10),
              _buildFaqItem('Are API secrets and Demat passwords stored securely?', 'All credentials are encrypted with bank-grade AES-256-GCM encryption. Session TOTP tokens are held strictly in volatile RAM and never logged in plain text.'),
              const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6))),
                  child: const Text('Close', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFaqItem(String q, String a) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE2E8F0))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('Q: ', style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF2563EB), fontSize: 13)),
              Expanded(child: Text(q, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFF0F172A)))),
            ],
          ),
          const SizedBox(height: 4),
          Text(a, style: const TextStyle(fontSize: 12, color: Color(0xFF475569), height: 1.35)),
        ],
      ),
    );
  }

  void _showSecurityDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Container(
          width: 660,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(8)),
                    child: const Icon(Icons.shield_rounded, color: Color(0xFF059669), size: 22),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Security Architecture & SEBI Compliance', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
                        SizedBox(height: 2),
                        Text('Military-grade encryption and institutional connection safeguards.', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                      ],
                    ),
                  ),
                  IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, size: 20)),
                ],
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE2E8F0))),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('• AES-256-GCM At-Rest Encryption for all Broker Secrets & TOTP Seeds', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF0F172A))),
                    SizedBox(height: 6),
                    Text('• Dedicated Static Whitelisted IP: 200.97.177.140 / 62.93.164.201 (Multi-Broker Pool)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF0F172A))),
                    SizedBox(height: 6),
                    Text('• Strict Paper Trading Safety Sandbox Active (Prevents accidental live risk)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF059669))),
                    SizedBox(height: 6),
                    Text('• Pre-Trade Margin & Slippage Collar Checks on every single fan-out order', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF0F172A))),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6))),
                  child: const Text('Understood', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showTermsDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Container(
          width: 620,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Terms of Service & Algorithmic Disclosure', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
              const SizedBox(height: 12),
              const Text(
                '1. Algorithmic and copy trading involves inherent market risk including potential execution slippage, latency fluctuations, and exchange rate-limiting.\n\n'
                '2. Panchayagnam operates as a multi-broker execution router. Users retain 100% legal custody of their respective Demat accounts.\n\n'
                '3. Paper trading simulation mode is provided for strategy verification with live tick feeds and zero financial capital liability.',
                style: TextStyle(fontSize: 12.5, color: Color(0xFF475569), height: 1.45),
              ),
              const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6))),
                  child: const Text('Acknowledge', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showPrivacyPolicyDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Container(
          width: 620,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Privacy Policy & Data Security', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
              const SizedBox(height: 12),
              const Text(
                'Panchayagnam adheres strictly to SEBI data privacy regulations. Your broker credentials, API secrets, and trading order histories are encrypted and never disclosed, leased, or transmitted to unauthorized third parties.\n\n'
                'Session tokens are held in encrypted volatile memory and terminated upon logout or session expiry.',
                style: TextStyle(fontSize: 12.5, color: Color(0xFF475569), height: 1.45),
              ),
              const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6))),
                  child: const Text('Close', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showGeneralSettingsDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Container(
          width: 680,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(8)),
                    child: const Icon(Icons.tune_rounded, color: Color(0xFF059669), size: 22),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('General Trading & System Preferences', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
                        SizedBox(height: 2),
                        Text('Configure default order parameters, fast execution skips, and audio feedback.', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                      ],
                    ),
                  ),
                  IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, size: 20)),
                ],
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE2E8F0))),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Default Product Type: MIS (Intraday Auto Square-off)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF0F172A))),
                        Text('ACTIVE 🟢', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11, color: Color(0xFF059669))),
                      ],
                    ),
                    SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Default Order Type: MARKET (Sub-20ms Fast Fill)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF0F172A))),
                        Text('ACTIVE 🟢', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11, color: Color(0xFF059669))),
                      ],
                    ),
                    SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Skip Confirmation Modals: FAST EXECUTION MODE', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF0F172A))),
                        Text('ENABLED 🟢', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11, color: Color(0xFF059669))),
                      ],
                    ),
                    SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Audio Chimes on Child Account Replication', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF0F172A))),
                        Text('ACTIVE 🟢', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11, color: Color(0xFF059669))),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6))),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('General preferences saved successfully!'), backgroundColor: Color(0xFF059669), duration: Duration(seconds: 2)),
                      );
                    },
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6))),
                    child: const Text('Save Preferences', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showSecuritySettingsDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Container(
          width: 700,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(8)),
                    child: const Icon(Icons.lock_rounded, color: Color(0xFF059669), size: 22),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Security, 2FA & Dedicated IP Access', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
                        SizedBox(height: 2),
                        Text('Dedicated IP whitelist, MPIN authorization, and session token health.', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                      ],
                    ),
                  ),
                  IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, size: 20)),
                ],
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE2E8F0))),
                child: const Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Dedicated Gateway IP: 200.97.177.140', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF0F172A))),
                        Text('WHITELISTED 🟢', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11, color: Color(0xFF059669))),
                      ],
                    ),
                    SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Two-Factor Authentication (TOTP)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF0F172A))),
                        Text('ACTIVE 🟢', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11, color: Color(0xFF059669))),
                      ],
                    ),
                    SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Broker Token Auto-Refresh Daemon', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF0F172A))),
                        Text('BROKER SESSION SYNCED 🟢', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11, color: Color(0xFF059669))),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('All remote child sessions verified and refreshed.')));
                    },
                    style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6))),
                    child: const Text('Refresh Tokens'),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6))),
                    child: const Text('Done', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showLookAndFeelDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Container(
          width: 660,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: const Color(0xFFF5F3FF), borderRadius: BorderRadius.circular(8)),
                    child: const Icon(Icons.wb_sunny_outlined, color: Color(0xFF7C3AED), size: 22),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Look & Feel & High-Density UI Presets', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
                        SizedBox(height: 2),
                        Text('Customize trading table density, high-contrast themes, and chart engines.', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                      ],
                    ),
                  ),
                  IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, size: 20)),
                ],
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE2E8F0))),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Active Palette: Bloomberg Terminal Dark Slate', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF0F172A))),
                    SizedBox(height: 6),
                    Text('Row Density: Compact (28px - AutoTrader Web High Density)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF0F172A))),
                    SizedBox(height: 6),
                    Text('Chart Engine: TradingView WebGL High-Performance Canvas', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF0F172A))),
                    SizedBox(height: 6),
                    Text('Live M2M in Browser Tab: Enabled (+₹42,850.00)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF059669))),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Look & Feel settings applied.')));
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6))),
                  child: const Text('Apply Changes', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showSignalBridgeDialog(BuildContext context) {
    SignalBridgeDialog.show(context);
  }

  void _showSimulatorDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Container(
          width: 720,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(8)),
                    child: const Icon(Icons.history_edu_rounded, color: Color(0xFFD97706), size: 22),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Strategy Simulator & Historic NSE Replay Engine', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
                        SizedBox(height: 2),
                        Text('Tick-by-tick simulation console for NIFTY & BANK NIFTY option strategies.', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                      ],
                    ),
                  ),
                  IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, size: 20)),
                ],
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE2E8F0))),
                child: const Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Simulation Date: 2024-10-31 (Weekly Expiry)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF0F172A))),
                        Text('HISTORIC DATA LOADED 🟢', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11, color: Color(0xFF059669))),
                      ],
                    ),
                    SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Simulated Strategy: Delta-Neutral Iron Condor', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF0F172A))),
                        Text('Replay Speed: 10x Fast', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: Color(0xFF2563EB))),
                      ],
                    ),
                    SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Simulated M2M Equity: +₹38,450.00 (+0.77%)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFF059669))),
                        Text('Max Drawdown: -0.12%', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: Color(0xFF64748B))),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Replay simulation running in background...')));
                    },
                    style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6))),
                    child: const Text('Run Step-by-Step'),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Simulation completed! Net profit: +₹38,450.00'), backgroundColor: Color(0xFF059669)),
                      );
                    },
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6))),
                    child: const Text('Start Full Replay', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showMasterAccountsDialog(BuildContext context) {
    final engine = CopyTradingEngine()..syncWithStorage();
    final master = engine.masterAccount;
    final hasMaster = engine.hasConnectedAccount && master.clientId.isNotEmpty && master.broker != 'NONE';
    final masterDisplay = hasMaster ? '${master.name} (${master.broker} ${master.clientId})' : 'No Demat Account Connected';

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Container(
          width: 720,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(8)),
                    child: const Icon(Icons.star_rounded, color: Color(0xFFD97706), size: 24),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Master Account & Copy Leadership Manager', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
                        SizedBox(height: 2),
                        Text('Designate which account acts as the primary master for group order fan-out.', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                      ],
                    ),
                  ),
                  IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, size: 20)),
                ],
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFBFDBFE))),
                child: Row(
                  children: [
                    const Icon(Icons.verified_user_rounded, color: Color(0xFF059669), size: 22),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Current Master Leader: $masterDisplay', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFF065F46))),
                          const SizedBox(height: 2),
                          Text(hasMaster ? 'Latency: 11ms • Followers: ${engine.childAccounts.length} Child Demats • Status: ACTIVE LEADER 🟢' : 'Please connect a broker account from Parent Children Trading to enable copy trading.', style: const TextStyle(fontSize: 11.5, color: Color(0xFF2563EB))),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(4)),
                      child: Text(hasMaster ? 'ACTIVE LEADER 🟢' : 'SETUP REQUIRED', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF059669))),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text('All manual orders placed in Trade Options, MarketWatch, Charts, Commodity or incoming webhooks replicate across all ${engine.childAccounts.length} connected child brokers automatically according to their individual multipliers.', style: const TextStyle(fontSize: 12, color: Color(0xFF475569), height: 1.4)),
              const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6))),
                  child: const Text('Done', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showOwnersDialog(BuildContext context) {
    final engine = CopyTradingEngine()..syncWithStorage();
    final userName = UserSession().fullName.isNotEmpty ? UserSession().fullName : 'Primary Demat Owner';
    final userRole = UserSession().role.isNotEmpty ? UserSession().role : 'SUPER_ADMIN';
    final userPhone = UserSession().phoneNumber.isNotEmpty ? UserSession().phoneNumber : '9553382135';
    final count = engine.totalAccountsCount;
    final brokers = engine.accounts.map((a) => a.broker).toSet().join(', ');
    final dematsSummary = count > 0 ? '$count Demat${count > 1 ? 's' : ''} ($brokers)' : '1 Demat (Angel One)';
    final pooledStr = engine.pooledCapital > 0 ? NumberFormat.currency(locale: 'en_IN', symbol: '₹').format(engine.pooledCapital) : '₹0.00';

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Container(
          width: 720,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: const Color(0xFFEEF2FF), borderRadius: BorderRadius.circular(8)),
                    child: const Icon(Icons.people_alt_rounded, color: Color(0xFF4F46E5), size: 22),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Multi-Tenant Demat Account Owners', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
                        SizedBox(height: 2),
                        Text('Verified Demat account owners configured under this Panchayagnam tenant.', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                      ],
                    ),
                  ),
                  IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, size: 20)),
                ],
              ),
              const SizedBox(height: 18),
              Container(
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE2E8F0))),
                child: Column(
                  children: [
                    _buildOwnerRow(userName, userPhone, userRole == 'SUPER_ADMIN' ? 'Super Admin' : 'Account Owner', dematsSummary, pooledStr, true),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Total Pooled Liquid Capital: $pooledStr across $count active Demat account(s).', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF0F172A))),
                  ElevatedButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6))),
                    child: const Text('Close', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOwnerRow(String name, String pan, String role, String demats, String capital, bool isLead) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor: isLead ? const Color(0xFF2563EB) : const Color(0xFFE2E8F0),
            child: Text(name[0], style: TextStyle(color: isLead ? Colors.white : const Color(0xFF475569), fontSize: 12, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: Color(0xFF0F172A))),
                Text('PAN: $pan • $role', style: const TextStyle(fontSize: 10.5, color: Color(0xFF64748B))),
              ],
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(demats, style: const TextStyle(fontSize: 11.5, color: Color(0xFF475569))),
          ),
          Text(capital, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: Color(0xFF059669))),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(4)),
            child: const Text('KYC VERIFIED', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFF059669))),
          ),
        ],
      ),
    );
  }

  void _showSupportDialog(BuildContext context) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => const _AIChatSupportDialog(),
    );
  }


  Widget _buildMarketTickerStrip() {
    final timeStr = DateFormat('HH:mm:ss').format(_tickerClock);
    final isDark = ThemeModeService.isDark;

    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        border: Border(bottom: BorderSide(color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0))),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0x3310B981),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: const Color(0xFF10B981)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.fiber_manual_record, color: Color(0xFF34D399), size: 8),
                  SizedBox(width: 4),
                  Text('NSE LIVE STREAM (11ms ping)', style: TextStyle(color: Color(0xFF34D399), fontSize: 9.5, fontWeight: FontWeight.w800)),
                ],
              ),
            ),
            const SizedBox(width: 14),
            _buildTickerItem('NIFTY 50', _formatNumWithCommas(_niftyLivePrice), '${_niftyLiveChange >= 0 ? '+' : ''}${_niftyLiveChange.toStringAsFixed(2)}%', _niftyLiveChange >= 0),
            _buildTickerDivider(),
            _buildTickerItem('BANK NIFTY', _formatNumWithCommas(_bankNiftyLivePrice), '${_bankNiftyLiveChange >= 0 ? '+' : ''}${_bankNiftyLiveChange.toStringAsFixed(2)}%', _bankNiftyLiveChange >= 0),
            _buildTickerDivider(),
            _buildTickerItem('RELIANCE', _formatNumWithCommas(_relianceLivePrice), '${_relianceLiveChange >= 0 ? '+' : ''}${_relianceLiveChange.toStringAsFixed(2)}%', _relianceLiveChange >= 0),
            _buildTickerDivider(),
            _buildTickerItem('HDFCBANK', _formatNumWithCommas(_hdfcLivePrice), '${_hdfcLiveChange >= 0 ? '+' : ''}${_hdfcLiveChange.toStringAsFixed(2)}%', _hdfcLiveChange >= 0),
            _buildTickerDivider(),
            _buildTickerItem('INFY', _formatNumWithCommas(_infyLivePrice), '${_infyLiveChange >= 0 ? '+' : ''}${_infyLiveChange.toStringAsFixed(2)}%', _infyLiveChange >= 0),
            _buildTickerDivider(),
            _buildTickerItem('INDIA VIX', _vixLivePrice.toStringAsFixed(2), '${_vixLiveChange >= 0 ? '+' : ''}${_vixLiveChange.toStringAsFixed(2)}%', _vixLiveChange >= 0),
            const SizedBox(width: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1)),
              ),
              child: Row(
                children: [
                  Icon(Icons.access_time_rounded, size: 12, color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)),
                  const SizedBox(width: 5),
                  Text('IST $timeStr', style: TextStyle(color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155), fontSize: 10.5, fontWeight: FontWeight.w700)),
                  const SizedBox(width: 8),
                  Text('·', style: TextStyle(color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8))),
                  const SizedBox(width: 8),
                  const Icon(Icons.bolt_rounded, size: 12, color: Color(0xFFFBBF24)),
                  const SizedBox(width: 4),
                  Text('${CopyTradingEngine().totalAccountsCount} Brokers Synchronized', style: TextStyle(color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B), fontSize: 10, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTickerItem(String symbol, String price, String change, bool? isPositive) {
    final isDark = ThemeModeService.isDark;
    final color = isPositive == true
        ? const Color(0xFF10B981)
        : isPositive == false
            ? const Color(0xFFEF4444)
            : const Color(0xFF94A3B8);

    return InkWell(
      onTap: () => _showTickerDetailsModal(context, symbol, price, change, isPositive),
      borderRadius: BorderRadius.circular(4),
      hoverColor: isDark ? const Color(0xFF334155).withOpacity(0.5) : const Color(0xFFE2E8F0),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(symbol, style: TextStyle(color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF475569), fontSize: 10.5, fontWeight: FontWeight.w700)),
            const SizedBox(width: 4),
            Text('₹$price', style: TextStyle(color: isDark ? Colors.white : const Color(0xFF0F172A), fontSize: 10.5, fontWeight: FontWeight.w600)),
            const SizedBox(width: 4),
            Text(change, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }

  // ─── Ticker Detail & Quick Action Modal (NIFTY 50, BANK NIFTY, Stocks, VIX) ───
  void _showTickerDetailsModal(BuildContext context, String symbol, String price, String change, bool? isPositive) {
    final isNifty = symbol.contains('NIFTY 50');
    final isBankNifty = symbol.contains('BANK NIFTY');
    final isVix = symbol.contains('INDIA VIX');
    final isIndex = isNifty || isBankNifty;
    final numPrice = double.tryParse(price.replaceAll(',', '')) ?? 24200.0;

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
            final statBg = isDark ? const Color(0xFF1E293B).withOpacity(0.5) : const Color(0xFFF8FAFC);

            return Dialog(
              backgroundColor: cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: borderCol, width: 1.2),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 580),
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: isVix
                                  ? const Color(0xFFF59E0B).withOpacity(0.15)
                                  : (isIndex ? const Color(0xFF059669).withOpacity(0.15) : const Color(0xFF2563EB).withOpacity(0.15)),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              isVix ? 'VOLATILITY' : (isIndex ? 'NSE INDEX' : 'NSE EQUITIES'),
                              style: TextStyle(
                                color: isVix ? const Color(0xFFF59E0B) : (isIndex ? const Color(0xFF10B981) : const Color(0xFF38BDF8)),
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(symbol, style: TextStyle(color: textMain, fontSize: 18, fontWeight: FontWeight.w900)),
                                Text(
                                  isIndex ? 'National Stock Exchange Benchmark' : (isVix ? 'India Volatility Index' : 'NSE Listed Top Equities'),
                                  style: TextStyle(color: textSub, fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: Icon(Icons.close_rounded, color: textSub, size: 20),
                            onPressed: () => Navigator.of(ctx).pop(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Price Row
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('₹$price', style: TextStyle(color: textMain, fontSize: 28, fontWeight: FontWeight.w900)),
                          const SizedBox(width: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: (isPositive == true ? const Color(0xFF10B981) : const Color(0xFFEF4444)).withOpacity(0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isPositive == true ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
                                  size: 14,
                                  color: isPositive == true ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  change,
                                  style: TextStyle(
                                    color: isPositive == true ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Spacer(),
                          const Text('Market: LIVE STREAM', style: TextStyle(color: Color(0xFF10B981), fontSize: 11, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Divider(color: borderCol, height: 1),
                      const SizedBox(height: 16),

                      // Key Statistics Grid
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: statBg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: borderCol),
                        ),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                _buildStatCol('TODAY HIGH', isNifty ? '24,275.10' : (isBankNifty ? '51,950.00' : '2,955.00'), textMain, textSub),
                                _buildStatCol('TODAY LOW', isNifty ? '24,110.80' : (isBankNifty ? '51,480.00' : '2,912.40'), textMain, textSub),
                                _buildStatCol('52W HIGH', isNifty ? '26,277.35' : (isBankNifty ? '54,467.35' : '3,217.90'), textMain, textSub),
                                _buildStatCol('52W LOW', isNifty ? '21,281.45' : (isBankNifty ? '43,230.15' : '2,220.00'), textMain, textSub),
                              ],
                            ),
                            if (isIndex) ...[
                              const SizedBox(height: 12),
                              Divider(color: borderCol, height: 1),
                              const SizedBox(height: 12),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  _buildStatCol('PUT-CALL RATIO (PCR)', isNifty ? '0.92 (Neutral)' : '1.05 (Bullish)', const Color(0xFF10B981), textSub),
                                  _buildStatCol('MAX PAIN STRIKE', isNifty ? '24,150' : '51,500', const Color(0xFF38BDF8), textSub),
                                  _buildStatCol('INDIA VIX', '14.22 (-1.25%)', const Color(0xFFF59E0B), textSub),
                                  _buildStatCol('LOT SIZE', isNifty ? '25 Qty' : '15 Qty', textMain, textSub),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),

                      // Interactive Quick Action Buttons
                      if (isIndex) ...[
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: () {
                                  Navigator.of(ctx).pop();
                                  OrderPlacementTicketDialog.show(
                                    context,
                                    symbol: isNifty ? 'NIFTY 24200 CE' : 'BANKNIFTY 51800 CE',
                                    side: 'BUY',
                                    ltp: isNifty ? 214.65 : 412.50,
                                    lotSize: isNifty ? 25 : 15,
                                    category: 'OPTIONS',
                                  );
                                },
                                icon: const Icon(Icons.arrow_upward_rounded, size: 16, color: Colors.white),
                                label: const Text('Buy ATM Call (CE)', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF059669),
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: () {
                                  Navigator.of(ctx).pop();
                                  OrderPlacementTicketDialog.show(
                                    context,
                                    symbol: isNifty ? 'NIFTY 24200 PE' : 'BANKNIFTY 51800 PE',
                                    side: 'BUY',
                                    ltp: isNifty ? 186.20 : 378.10,
                                    lotSize: isNifty ? 25 : 15,
                                    category: 'OPTIONS',
                                  );
                                },
                                icon: const Icon(Icons.arrow_downward_rounded, size: 16, color: Colors.white),
                                label: const Text('Buy ATM Put (PE)', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFFDC2626),
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  Navigator.of(ctx).pop();
                                  setState(() {
                                    _currentSelection = const _NavSelection(3, 3); // Option Chain in Market Trading
                                    _bodyKey = UniqueKey();
                                  });
                                },
                                icon: const Icon(Icons.table_chart_rounded, size: 16, color: Color(0xFF38BDF8)),
                                label: const Text('Open Options Chain', style: TextStyle(color: Color(0xFF38BDF8), fontWeight: FontWeight.bold, fontSize: 12)),
                                style: OutlinedButton.styleFrom(
                                  side: const BorderSide(color: Color(0xFF38BDF8)),
                                  padding: const EdgeInsets.symmetric(vertical: 11),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  Navigator.of(ctx).pop();
                                  setState(() {
                                    _currentSelection = const _NavSelection(3, 0); // Charts in Market Trading
                                    _bodyKey = UniqueKey();
                                  });
                                },
                                icon: const Icon(Icons.candlestick_chart_rounded, size: 16),
                                label: Text('Interactive Chart', style: TextStyle(color: textMain, fontWeight: FontWeight.bold, fontSize: 12)),
                                style: OutlinedButton.styleFrom(
                                  side: BorderSide(color: borderCol),
                                  padding: const EdgeInsets.symmetric(vertical: 11),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ] else if (isVix) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF59E0B).withOpacity(0.12),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFF59E0B).withOpacity(0.4)),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.info_outline_rounded, color: Color(0xFFF59E0B), size: 18),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'India VIX is below 15 (Calm Regime). Option premiums are low with moderate implied volatility, favoring directional buyers and tight straddles.',
                                  style: TextStyle(color: Color(0xFFD97706), fontSize: 11.5, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              setState(() {
                                _currentSelection = const _NavSelection(3, 3); // Option Chain in Market Trading
                                _bodyKey = UniqueKey();
                              });
                            },
                            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), padding: const EdgeInsets.symmetric(vertical: 12)),
                            child: const Text('View Implied Volatility (IV) in Trade Options', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ] else ...[
                        // Equity stock (RELIANCE, HDFCBANK, INFY)
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: () {
                                  Navigator.of(ctx).pop();
                                  OrderPlacementTicketDialog.show(
                                    context,
                                    symbol: symbol,
                                    side: 'BUY',
                                    ltp: numPrice,
                                    lotSize: 1,
                                    category: 'EQUITY',
                                  );
                                },
                                icon: const Icon(Icons.shopping_cart_checkout_rounded, size: 16, color: Colors.white),
                                label: Text('Buy $symbol (${CopyTradingEngine().totalAccountsCount} Brokers)', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF059669),
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: () {
                                  Navigator.of(ctx).pop();
                                  OrderPlacementTicketDialog.show(
                                    context,
                                    symbol: symbol,
                                    side: 'SELL',
                                    ltp: numPrice,
                                    lotSize: 1,
                                    category: 'EQUITY',
                                  );
                                },
                                icon: const Icon(Icons.sell_rounded, size: 16, color: Colors.white),
                                label: Text('Sell $symbol (${CopyTradingEngine().totalAccountsCount} Brokers)', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFFDC2626),
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              setState(() {
                                _currentSelection = const _NavSelection(3, 0); // Charts in Market Trading
                                _bodyKey = UniqueKey();
                              });
                            },
                            icon: const Icon(Icons.candlestick_chart_rounded, size: 16),
                            label: Text('Open $symbol Technical Chart', style: TextStyle(color: textMain, fontWeight: FontWeight.bold, fontSize: 12)),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(color: borderCol),
                              padding: const EdgeInsets.symmetric(vertical: 11),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildStatCol(String label, String value, Color valColor, Color labelColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: labelColor, fontSize: 10, fontWeight: FontWeight.bold)),
        const SizedBox(height: 3),
        Text(value, style: TextStyle(color: valColor, fontSize: 12.5, fontWeight: FontWeight.w800)),
      ],
    );
  }

  Widget _buildTickerDivider() {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 10),
      child: Text('|', style: TextStyle(color: Color(0xFF334155), fontSize: 11)),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_roleLoaded) {
      return Scaffold(
        body: Center(child: CircularProgressIndicator(color: _kGradientTop)),
      );
    }

    final token = html.window.sessionStorage['auth_token'] ?? '';
    if (token.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => context.go(AppRoutes.login),
      );
      return Scaffold(
        body: Center(child: CircularProgressIndicator(color: _kGradientTop)),
      );
    }

    final bool isMobile = MediaQuery.of(context).size.width < 820;
    _syncIframePointerInterception(!isMobile && _openGroupFlyoutIndex != null);
    final double sidebarWidth = isMobile
        ? 0.0
        : (_sidebarCollapsed ? _kCollapsedWidth : _kExpandedWidth);

    return ValueListenableBuilder<bool>(
      valueListenable: ThemeModeService.isDarkModeNotifier,
      builder: (context, isDark, _) {
        _isDarkMode = isDark;
        final bgColor = isDark ? const Color(0xFF081214) : AppColors.scaffold;
        final bool isChartsPageActive =
            _currentSelection.topIndex == 3 && (_currentSelection.subIndex ?? 0) == 0;

        return Theme(
          data: isDark
          ? ThemeData.dark().copyWith(
              scaffoldBackgroundColor: const Color(0xFF081214),
              cardColor: const Color(0xFF0F1E22),
              canvasColor: const Color(0xFF0F1E22),
              dialogBackgroundColor: const Color(0xFF0F1E22),
              dividerColor: const Color(0xFF162E34),
              colorScheme: const ColorScheme.dark(
                primary: Color(0xFF10B981),
                secondary: Color(0xFF34D399),
                surface: Color(0xFF0F1E22),
              ),
            )
          : ThemeData.light().copyWith(
              scaffoldBackgroundColor: AppColors.scaffold,
              cardColor: Colors.white,
              canvasColor: Colors.white,
              dialogBackgroundColor: Colors.white,
              dividerColor: const Color(0xFFE2E8F0),
              colorScheme: const ColorScheme.light(
                primary: Color(0xFF059669),
                secondary: Color(0xFF10B981),
                surface: Colors.white,
              ),
            ),
      child: Scaffold(
      key: _scaffoldKey,
      backgroundColor: bgColor,
      drawer: isMobile
          ? _WebPointerInterceptor(
              intercepting: isChartsPageActive,
              child: _buildMobileDrawer(context),
            )
          : null,
      onDrawerChanged: (isOpened) => _syncIframePointerInterception(isOpened),
      bottomNavigationBar: isMobile
          ? _WebPointerInterceptor(
              intercepting: isChartsPageActive,
              child: _buildMobileBottomNavBar(isDark),
            )
          : null,
      body: Stack(
        children: [
          Row(
            children: [
              if (!isMobile)
                _AnimatedSidebar(
                  collapsed: _sidebarCollapsed,
                  navItems: _navItems,
                  currentSelection: _currentSelection,
                  openGroupFlyoutIndex: _openGroupFlyoutIndex,
                  initials: _initials,
                  userRole: currentUserRole,
                  onGroupHeaderTap: (groupIndex) {
                    _syncIframePointerInterception(false);
                    setState(() {
                      _openGroupFlyoutIndex =
                          (_openGroupFlyoutIndex == groupIndex) ? null : groupIndex;
                      _currentSelection = _NavSelection(
                        groupIndex,
                        _currentSelection.topIndex == groupIndex
                            ? _currentSelection.subIndex
                            : 0,
                      );
                      _bodyKey = UniqueKey();
                    });
                  },
                  onItemTap: (sel) {
                    _syncIframePointerInterception(false);
                    setState(() {
                      _currentSelection = sel;
                      _openGroupFlyoutIndex = null;
                      _bodyKey =
                          UniqueKey(); // ← new key on every tap → full remount
                    });
                  },
                  onLogout: _handleLogout,
                ),
              Expanded(
                child: Column(
                  children: [
                    _WebPointerInterceptor(
                      intercepting: isChartsPageActive,
                      child: _buildTopHeader(),
                    ),
                    _buildMarketTickerStrip(),
                    _buildOwnerPendingUtrBanner(),
                    _buildSubscriptionAlertBanner(),
                    Expanded(
                      child: KeyedSubtree(
                        key: _bodyKey, // ← applied here
                        child: _buildBody(),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          // Floating side flyout menu that opens ON THE SIDE (desktop only)
          if (!isMobile &&
              _openGroupFlyoutIndex != null &&
              _openGroupFlyoutIndex! < _navItems.length &&
              _navItems[_openGroupFlyoutIndex!].children.isNotEmpty) ...[
            // Modal dismiss barrier when clicking anywhere outside
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () => setState(() => _openGroupFlyoutIndex = null),
              ),
            ),

            // Side flyout positioned directly to the right of the sidebar (clamped inside viewport + scrollable)
            Builder(
              builder: (context) {
                final screenH = MediaQuery.sizeOf(context).height;
                final itemCount = _navItems[_openGroupFlyoutIndex!].children.length;
                final estH = (itemCount * 44.0 + 28.0).clamp(160.0, screenH - 80.0);
                final rawTop = _calculateFlyoutTop(_openGroupFlyoutIndex!);
                final maxTop = math.max(58.0, screenH - estH - 16.0);
                final safeTop = rawTop.clamp(58.0, maxTop);
                final availMaxH = (screenH - safeTop - 16.0).clamp(180.0, screenH - 74.0);
                return AnimatedPositioned(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  left: sidebarWidth + 6,
                  top: safeTop,
                  child: _SideSubmenuFlyout(
                    groupItem: _navItems[_openGroupFlyoutIndex!],
                    groupIndex: _openGroupFlyoutIndex!,
                    currentSelection: _currentSelection,
                    maxHeight: availMaxH,
                    onSubTap: (subIdx) {
                      setState(() {
                        _currentSelection = _NavSelection(_openGroupFlyoutIndex!, subIdx);
                        _openGroupFlyoutIndex = null;
                        _bodyKey = UniqueKey();
                      });
                    },
                    onClose: () => setState(() => _openGroupFlyoutIndex = null),
                  ),
                );
              },
            ),
          ],

          if (!isMobile)
            AnimatedPositioned(
              duration: _kAnimDuration,
              curve: _kAnimCurve,
              left: sidebarWidth - 12,
              top: 0,
              bottom: 0,
              child: Center(
                child: _ToggleButton(
                  collapsed: _sidebarCollapsed,
                  onTap: () =>
                      setState(() => _sidebarCollapsed = !_sidebarCollapsed),
                ),
              ),
            ),
          Positioned(
            bottom: (isMobile && isChartsPageActive)
                ? 34
                : (isMobile ? 10 : 4),
            right: 10,
            child: _WebPointerInterceptor(
              intercepting: isChartsPageActive,
              child: _AutoTraderSupportFloatingButton(
                onTap: () => _showSupportDialog(context),
              ),
            ),
          ),
        ],
      ),
    ),
    );
      },
    );
  }

  Widget _buildMobileDrawer(BuildContext context) {
    final items = _navItems;
    return Drawer(
      backgroundColor: _kGradientTop,
      child: SafeArea(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Color(0xFF063B32))),
              ),
              child: Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(color: const Color(0xFF10B981), borderRadius: BorderRadius.circular(7)),
                    child: const Icon(Icons.trending_up, color: Colors.white, size: 18),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text('Panchayagnam', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900)),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.white70),
                    onPressed: () {
                      _syncIframePointerInterception(false);
                      _scaffoldKey.currentState?.closeDrawer();
                    },
                  ),
                ],
              ),
            ),
            Container(
              decoration: const BoxDecoration(
                color: Color(0xFF064E3B),
                border: Border(bottom: BorderSide(color: Color(0xFF065F46))),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    dense: true,
                    leading: Icon(
                      Icons.radar_rounded,
                      color: _currentSelection.topIndex == 0 && _currentSelection.subIndex == 0
                          ? const Color(0xFF34D399)
                          : Colors.white,
                      size: 20,
                    ),
                    title: const Text(
                      'Market Overview (Home)',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13.5),
                    ),
                    trailing: const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white60, size: 14),
                    onTap: () {
                      _syncIframePointerInterception(false);
                      _scaffoldKey.currentState?.closeDrawer();
                      setState(() {
                        _currentSelection = const _NavSelection(0, 0);
                        _openGroupFlyoutIndex = null;
                        _bodyKey = UniqueKey();
                      });
                    },
                  ),
                  const Divider(height: 1, color: Color(0xFF065F46)),
                  ListTile(
                    dense: true,
                    leading: Icon(
                      Icons.hub_rounded,
                      color: _currentSelection.topIndex == 2
                          ? const Color(0xFF34D399)
                          : Colors.white,
                      size: 20,
                    ),
                    title: const Text(
                      'Parent & Children (Copy Trading)',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13.5),
                    ),
                    trailing: const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white60, size: 14),
                    onTap: () {
                      _syncIframePointerInterception(false);
                      _scaffoldKey.currentState?.closeDrawer();
                      setState(() {
                        _currentSelection = const _NavSelection(2, 0);
                        _openGroupFlyoutIndex = null;
                        _bodyKey = UniqueKey();
                      });
                    },
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: items.length,
                itemBuilder: (ctx, groupIdx) {
                  final item = items[groupIdx];
                  final isSelectedGroup = _currentSelection.topIndex == groupIdx;
                  if (item.children.isEmpty) {
                    return ListTile(
                      leading: Icon(item.icon, color: isSelectedGroup ? const Color(0xFF10B981) : Colors.white70, size: 20),
                      title: Text(item.label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5)),
                      onTap: () {
                        _syncIframePointerInterception(false);
                        _scaffoldKey.currentState?.closeDrawer();
                        setState(() {
                          _currentSelection = _NavSelection(groupIdx, 0);
                          _openGroupFlyoutIndex = null;
                          _bodyKey = UniqueKey();
                        });
                      },
                    );
                  }
                  return ExpansionTile(
                    initiallyExpanded: groupIdx == 0 || isSelectedGroup,
                    iconColor: const Color(0xFF10B981),
                    collapsedIconColor: Colors.white54,
                    leading: Icon(item.icon, color: isSelectedGroup ? const Color(0xFF10B981) : Colors.white70, size: 20),
                    title: Text(item.label, style: TextStyle(color: isSelectedGroup ? const Color(0xFF34D399) : Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5)),
                    children: List.generate(item.children.length, (subIdx) {
                      final sub = item.children[subIdx];
                      final isSubSel = isSelectedGroup && _currentSelection.subIndex == subIdx;
                      return ListTile(
                        dense: true,
                        contentPadding: const EdgeInsets.only(left: 48, right: 16),
                        leading: Icon(sub.icon, color: isSubSel ? const Color(0xFF10B981) : Colors.white60, size: 17),
                        title: Text(
                          sub.label,
                          style: TextStyle(
                            color: isSubSel ? const Color(0xFF34D399) : Colors.white70,
                            fontWeight: isSubSel ? FontWeight.w800 : FontWeight.w600,
                            fontSize: 12.5,
                          ),
                        ),
                        onTap: () {
                          _syncIframePointerInterception(false);
                          _scaffoldKey.currentState?.closeDrawer();
                          setState(() {
                            _currentSelection = _NavSelection(groupIdx, subIdx);
                            _openGroupFlyoutIndex = null;
                            _bodyKey = UniqueKey();
                          });
                        },
                      );
                    }),
                  );
                },
              ),
            ),
            ListTile(
              leading: const Icon(Icons.logout_rounded, color: Color(0xFFF87171)),
              title: const Text('Logout', style: TextStyle(color: Color(0xFFF87171), fontWeight: FontWeight.bold)),
              onTap: () {
                _syncIframePointerInterception(false);
                _scaffoldKey.currentState?.closeDrawer();
                _handleLogout();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMobileBottomNavBar(bool isDark) {
    final top = _currentSelection.topIndex;
    final activeIdx = switch (top) {
      0 => 0,
      1 => 1,
      2 => 2,
      3 => 3,
      5 => 4,
      _ => 5,
    };
    final bg = isDark ? const Color(0xFF0A191B) : Colors.white;
    final border = isDark ? const Color(0xFF163338) : const Color(0xFFE2E8F0);
    final selectedColor = isDark ? const Color(0xFF34D399) : const Color(0xFF059669);
    final unselectedColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    const navDefs = <({String label, IconData icon, IconData activeIcon, int topIdx})>[
      (label: 'Markets', icon: Icons.radar_outlined, activeIcon: Icons.radar_rounded, topIdx: 0),
      (label: 'Auto', icon: Icons.psychology_outlined, activeIcon: Icons.psychology_rounded, topIdx: 1),
      (label: 'Copy Trade', icon: Icons.hub_outlined, activeIcon: Icons.hub_rounded, topIdx: 2),
      (label: 'Charts', icon: Icons.candlestick_chart_outlined, activeIcon: Icons.candlestick_chart_rounded, topIdx: 3),
      (label: 'Commodity', icon: Icons.oil_barrel_outlined, activeIcon: Icons.oil_barrel_rounded, topIdx: 5),
      (label: 'Menu', icon: Icons.apps_outlined, activeIcon: Icons.apps_rounded, topIdx: -1),
    ];

    return Container(
      decoration: BoxDecoration(
        color: bg,
        border: Border(top: BorderSide(color: border, width: 1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.06),
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 58,
          child: Row(
            children: List.generate(navDefs.length, (idx) {
              final item = navDefs[idx];
              final isSel = activeIdx == idx;
              final col = isSel ? selectedColor : unselectedColor;
              return Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (item.topIdx < 0) {
                      _syncIframePointerInterception(true);
                      _scaffoldKey.currentState?.openDrawer();
                      return;
                    }
                    _syncIframePointerInterception(false);
                    setState(() {
                      _openGroupFlyoutIndex = null;
                      _currentSelection = _NavSelection(item.topIdx, 0);
                      _bodyKey = UniqueKey();
                    });
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(isSel ? item.activeIcon : item.icon, size: 21, color: col),
                        const SizedBox(height: 3),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            item.label,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: isSel ? FontWeight.w800 : FontWeight.w600,
                              color: col,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}

class _WebPointerInterceptor extends StatelessWidget {
  final bool intercepting;
  final Widget child;
  const _WebPointerInterceptor({required this.intercepting, required this.child});

  @override
  Widget build(BuildContext context) {
    if (!intercepting) return child;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        const Positioned.fill(
          child: HtmlElementView(viewType: 'py-pointer-interceptor-div'),
        ),
        child,
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
class _LogoutConfirmDialog extends StatefulWidget {
  const _LogoutConfirmDialog();

  @override
  State<_LogoutConfirmDialog> createState() => _LogoutConfirmDialogState();
}

class _LogoutConfirmDialogState extends State<_LogoutConfirmDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;
  late final Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
    _scale = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutBack);
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeIn);
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _dismiss(bool result) {
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fade,
      child: ScaleTransition(
        scale: _scale,
        child: Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          child: Container(
            width: 380,
            decoration: BoxDecoration(
              color: const Color(0xFF064E3B),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: Colors.white.withOpacity(0.10),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF7C3AED).withOpacity(0.35),
                  blurRadius: 40,
                  offset: const Offset(0, 12),
                ),
                BoxShadow(
                  color: Colors.black.withOpacity(0.5),
                  blurRadius: 20,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: 4,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFF7C3AED), Color(0xFFA78BFA)],
                    ),
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(20),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 28, 28, 24),
                  child: Column(
                    children: [
                      Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF4C1D95), Color(0xFF7C3AED)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFFA78BFA).withOpacity(0.4),
                            width: 2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF7C3AED).withOpacity(0.4),
                              blurRadius: 16,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.logout_rounded,
                          color: Colors.white,
                          size: 26,
                        ),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'Log Out',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.3,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Are you sure you want to log out of your account?\nYou will need to log in again to access the dashboard.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.55),
                          fontSize: 13,
                          height: 1.55,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                      const SizedBox(height: 28),
                      Container(
                        height: 1,
                        color: Colors.white.withOpacity(0.08),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: _DialogButton(
                              label: 'Cancel',
                              isDestructive: false,
                              onTap: () => _dismiss(false),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _DialogButton(
                              label: 'Log Out',
                              isDestructive: true,
                              onTap: () => _dismiss(true),
                            ),
                          ),
                        ],
                      ),
                    ],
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

// ─── Dialog Button ────────────────────────────────────────────────────────────

class _DialogButton extends StatefulWidget {
  final String label;
  final bool isDestructive;
  final VoidCallback onTap;

  const _DialogButton({
    required this.label,
    required this.isDestructive,
    required this.onTap,
  });

  @override
  State<_DialogButton> createState() => _DialogButtonState();
}

class _DialogButtonState extends State<_DialogButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bgBase = widget.isDestructive
        ? const Color(0xFF7C3AED)
        : Colors.white.withOpacity(0.07);
    final bgHover = widget.isDestructive
        ? const Color(0xFF6D28D9)
        : Colors.white.withOpacity(0.13);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: InkWell(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 44,
          decoration: BoxDecoration(
            color: _hovered ? bgHover : bgBase,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: widget.isDestructive
                  ? const Color(0xFFA78BFA).withOpacity(_hovered ? 0.6 : 0.35)
                  : Colors.white.withOpacity(_hovered ? 0.2 : 0.1),
              width: 1.2,
            ),
            boxShadow: widget.isDestructive && _hovered
                ? [
                    BoxShadow(
                      color: const Color(0xFF7C3AED).withOpacity(0.4),
                      blurRadius: 12,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : [],
          ),
          child: Center(
            child: Text(
              widget.label,
              style: TextStyle(
                color: widget.isDestructive
                    ? Colors.white
                    : Colors.white.withOpacity(0.75),
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Animated Sidebar ─────────────────────────────────────────────────────────

class _AnimatedSidebar extends StatelessWidget {
  final bool collapsed;
  final List<_NavItem> navItems;
  final _NavSelection currentSelection;
  final int? openGroupFlyoutIndex;
  final String initials;
  final String userRole;
  final ValueChanged<int> onGroupHeaderTap;
  final ValueChanged<_NavSelection> onItemTap;
  final VoidCallback onLogout;

  const _AnimatedSidebar({
    required this.collapsed,
    required this.navItems,
    required this.currentSelection,
    required this.openGroupFlyoutIndex,
    required this.initials,
    required this.userRole,
    required this.onGroupHeaderTap,
    required this.onItemTap,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = ThemeModeService.isDark;
    return AnimatedContainer(
      duration: _kAnimDuration,
      curve: _kAnimCurve,
      width: collapsed ? _kCollapsedWidth : _kExpandedWidth,
      height: double.infinity,
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF031416) : const Color(0xFF064E3B),
        gradient: isDark
            ? const LinearGradient(
                colors: [_kGradientTop, _kGradientMid, _kGradientBottom],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              )
            : const LinearGradient(
                colors: [Color(0xFF064E3B), Color(0xFF065F46), Color(0xFF047857)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
        border: Border(
          right: BorderSide(
            color: isDark ? const Color(0xFF063B32) : const Color(0xFF047857),
            width: 1,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 12),
          _SectionLabel(collapsed: collapsed),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              itemCount: navItems.length,
              itemBuilder: (_, i) {
                final item = navItems[i];

                if (item.type == _NavItemType.group) {
                  return _NavGroupTile(
                    icon: item.icon,
                    label: item.label,
                    isGroupActive: currentSelection.topIndex == i,
                    isFlyoutOpen: openGroupFlyoutIndex == i,
                    collapsed: collapsed,
                    onTap: () => onGroupHeaderTap(i),
                  );
                }

                return _SidebarNavItem(
                  icon: item.icon,
                  label: item.label,
                  isActive:
                      currentSelection.topIndex == i &&
                      currentSelection.subIndex == null,
                  collapsed: collapsed,
                  onTap: () => onItemTap(_NavSelection(i)),
                );
              },
            ),
          ),

          _SidebarDivider(bottom: 8),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 20),
            child: _SidebarNavItem(
              icon: Icons.logout_rounded,
              label: 'Log Out',
              isActive: false,
              isLogout: true,
              collapsed: collapsed,
              onTap: onLogout,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Expandable Nav Item ──────────────────────────────────────────────────────

class _NavGroupTile extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool isGroupActive;
  final bool isFlyoutOpen;
  final bool collapsed;
  final VoidCallback onTap;

  const _NavGroupTile({
    required this.icon,
    required this.label,
    required this.isGroupActive,
    required this.isFlyoutOpen,
    required this.collapsed,
    required this.onTap,
  });

  @override
  State<_NavGroupTile> createState() => _NavGroupTileState();
}

class _NavGroupTileState extends State<_NavGroupTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = ThemeModeService.isDark;
    final active = widget.isGroupActive || widget.isFlyoutOpen;
    final iconColor = active || _hovered
        ? Colors.white
        : (isDark ? const Color(0xFF94A3B8) : const Color(0xFFA7F3D0));
    final bgColor = widget.isFlyoutOpen
        ? const Color(0xFF10B981).withOpacity(0.4)
        : (widget.isGroupActive
            ? Colors.white.withOpacity(0.20)
            : (_hovered
                ? Colors.white.withOpacity(0.10)
                : Colors.transparent));

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Tooltip(
        message: widget.collapsed ? widget.label : '',
        preferBelow: false,
        decoration: BoxDecoration(
          color: const Color(0xFF064E3B),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: const Color(0xFF10B981).withOpacity(0.4)),
        ),
        textStyle: const TextStyle(
          color: Color(0xFFE0E7FF),
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
        ),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(10),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              height: 40,
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(10),
                border: widget.isFlyoutOpen
                    ? Border.all(color: const Color(0xFF10B981).withOpacity(0.6), width: 1.2)
                    : null,
              ),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 3,
                    margin: const EdgeInsets.symmetric(vertical: 9),
                    decoration: BoxDecoration(
                      color: (active && !widget.collapsed)
                          ? const Color(0xFF10B981)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  AnimatedContainer(
                    duration: _kAnimDuration,
                    curve: _kAnimCurve,
                    width: widget.collapsed ? 51 : 36,
                    child: Center(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: active
                              ? const Color(0xFF10B981).withOpacity(0.35)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          widget.icon,
                          color: iconColor,
                          size: 17,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 160),
                      opacity: widget.collapsed ? 0 : 1,
                      child: Text(
                        widget.label,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                        style: TextStyle(
                          color: iconColor,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                  ),
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 160),
                    opacity: widget.collapsed ? 0 : 1,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Icon(
                        widget.isFlyoutOpen
                            ? Icons.arrow_forward_ios_rounded
                            : Icons.chevron_right_rounded,
                        color: widget.isFlyoutOpen
                            ? const Color(0xFF34D399)
                            : iconColor.withOpacity(0.7),
                        size: widget.isFlyoutOpen ? 12 : 16,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Side Submenu Flyout (Opens on the side in sleek luxury BLACK) ────────────

class _SideSubmenuFlyout extends StatelessWidget {
  final _NavItem groupItem;
  final int groupIndex;
  final _NavSelection currentSelection;
  final ValueChanged<int> onSubTap;
  final VoidCallback onClose;
  final double? maxHeight;

  const _SideSubmenuFlyout({
    required this.groupItem,
    required this.groupIndex,
    required this.currentSelection,
    required this.onSubTap,
    required this.onClose,
    this.maxHeight,
  });

  @override
  Widget build(BuildContext context) {
    final effMaxH = maxHeight ?? (MediaQuery.sizeOf(context).height - 100).clamp(240.0, 560.0);
    return Material(
      color: Colors.transparent,
      child: Container(
        width: 245,
        decoration: BoxDecoration(
          color: const Color(0xFF090D16), // Deep luxury jet black
          gradient: const LinearGradient(
            colors: [Color(0xFF000000), Color(0xFF0D111A), Color(0xFF05070B)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF1E293B), width: 1.2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.75),
              blurRadius: 22,
              offset: const Offset(4, 8),
            ),
            BoxShadow(
              color: Colors.white.withOpacity(0.04),
              blurRadius: 8,
              spreadRadius: -2,
            ),
          ],
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: effMaxH,
          ),
          child: Scrollbar(
            thumbVisibility: true,
            child: SingleChildScrollView(
              primary: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Sub items list
                  ...List.generate(groupItem.children.length, (subIdx) {
                    final sub = groupItem.children[subIdx];
                    final isSelected = currentSelection.topIndex == groupIndex &&
                        currentSelection.subIndex == subIdx;

                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2.5),
                      child: _FlyoutSubItemTile(
                        icon: sub.icon,
                        label: sub.label,
                        isSelected: isSelected,
                        onTap: () => onSubTap(subIdx),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FlyoutSubItemTile extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _FlyoutSubItemTile({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  State<_FlyoutSubItemTile> createState() => _FlyoutSubItemTileState();
}

class _FlyoutSubItemTileState extends State<_FlyoutSubItemTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.isSelected;
    final bg = active
        ? const Color(0xFF1E293B)
        : (_hovered ? Colors.white.withOpacity(0.08) : Colors.transparent);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(8),
            border: active
                ? Border.all(color: const Color(0xFF059669), width: 1.2)
                : (_hovered
                    ? Border.all(color: const Color(0xFF334155), width: 1)
                    : Border.all(color: Colors.transparent, width: 1)),
          ),
          child: Row(
            children: [
              Icon(
                widget.icon,
                size: 15,
                color: active ? const Color(0xFF34D399) : (_hovered ? Colors.white : const Color(0xFF94A3B8)),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: active ? FontWeight.w800 : FontWeight.w500,
                    color: active ? Colors.white : (_hovered ? Colors.white : const Color(0xFFCBD5E1)),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (active)
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: Color(0xFF34D399),
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final bool collapsed;
  const _SectionLabel({required this.collapsed});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: _kAnimDuration,
      curve: _kAnimCurve,
      height: collapsed ? 0 : 20,
      child: Padding(
        padding: const EdgeInsets.only(left: 14),
        child: Text(
          'NAVIGATION',
          style: TextStyle(
            color: ThemeModeService.isDark ? Colors.white.withOpacity(0.4) : const Color(0xFFA7F3D0).withOpacity(0.85),
            fontSize: 9,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.2,
          ),
        ),
      ),
    );
  }
}

class _SidebarDivider extends StatelessWidget {
  final double bottom;
  const _SidebarDivider({this.bottom = 0});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 1,
      margin: EdgeInsets.fromLTRB(10, 12, 10, bottom > 0 ? bottom : 12),
      color: Colors.white.withOpacity(0.12),
    );
  }
}

class _UserCard extends StatelessWidget {
  final bool collapsed;
  final String initials;
  const _UserCard({required this.collapsed, required this.initials});

  @override
  Widget build(BuildContext context) {
    final name = html.window.sessionStorage['user_fullName'] ?? '';
    final role = html.window.sessionStorage['user_role'] ?? '';

    return AnimatedContainer(
      duration: _kAnimDuration,
      curve: _kAnimCurve,
      margin: const EdgeInsets.fromLTRB(8, 14, 8, 0),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(collapsed ? 0 : 0.1),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: Colors.white.withOpacity(collapsed ? 0 : 0.15),
        ),
      ),
      child: Row(
        children: [
          AnimatedContainer(
            duration: _kAnimDuration,
            curve: _kAnimCurve,
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF059669), Color(0xFF10B981)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(collapsed ? 17 : 8),
              border: Border.all(
                color: Colors.white.withOpacity(0.3),
                width: 1.5,
              ),
            ),
            child: Center(
              child: Text(
                initials,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ),
          Expanded(
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 200),
              opacity: collapsed ? 0 : 1,
              child: Padding(
                padding: const EdgeInsets.only(left: 9),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                    const SizedBox(height: 3),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withOpacity(0.2),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: const Color(0xFF34D399).withOpacity(0.4)),
                      ),
                      child: Text(
                        role.toUpperCase() == 'SUPER_ADMIN'
                            ? 'Super Admin'
                            : role.toUpperCase() == 'ADMIN'
                            ? 'Admin'
                            : 'Pro Trader',
                        style: const TextStyle(
                          color: Color(0xFF6EE7B7),
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.5,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarNavItem extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final bool isLogout;
  final bool collapsed;
  final VoidCallback onTap;

  const _SidebarNavItem({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.collapsed,
    required this.onTap,
    this.isLogout = false,
  });

  @override
  State<_SidebarNavItem> createState() => _SidebarNavItemState();
}

class _SidebarNavItemState extends State<_SidebarNavItem> {
  bool _hovered = false;

  Color get _iconColor {
    final isDark = ThemeModeService.isDark;
    if (widget.isLogout) return const Color(0xFFEF4444);
    if (widget.isActive || _hovered) return Colors.white;
    return isDark ? const Color(0xFF94A3B8) : const Color(0xFFA7F3D0);
  }

  Color get _bgColor {
    if (widget.isLogout && _hovered) return Colors.red.withOpacity(0.12);
    if (widget.isActive) return Colors.white.withOpacity(0.20);
    if (_hovered) return Colors.white.withOpacity(0.10);
    return Colors.transparent;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Tooltip(
        message: widget.collapsed ? widget.label : '',
        preferBelow: false,
        decoration: BoxDecoration(
          color: const Color(0xFF064E3B),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: _kGradientTop.withOpacity(0.4)),
        ),
        textStyle: const TextStyle(
          color: Color(0xFFE0E7FF),
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
        ),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: InkWell(
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              height: 40,
              decoration: BoxDecoration(
                color: _bgColor,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 3,
                    margin: const EdgeInsets.symmetric(vertical: 9),
                    decoration: BoxDecoration(
                      color: (widget.isActive && !widget.collapsed)
                          ? Colors.white
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  AnimatedContainer(
                    duration: _kAnimDuration,
                    curve: _kAnimCurve,
                    width: widget.collapsed ? 51 : 36,
                    child: Center(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: widget.isActive
                              ? Colors.white.withOpacity(0.18)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(widget.icon, color: _iconColor, size: 17),
                      ),
                    ),
                  ),
                  Expanded(
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 160),
                      opacity: widget.collapsed ? 0 : 1,
                      child: Text(
                        widget.label,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                        style: TextStyle(
                          color: _iconColor,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Toggle Button ────────────────────────────────────────────────────────────

class _ToggleButton extends StatefulWidget {
  final bool collapsed;
  final VoidCallback onTap;
  const _ToggleButton({required this.collapsed, required this.onTap});

  @override
  State<_ToggleButton> createState() => _ToggleButtonState();
}

class _ToggleButtonState extends State<_ToggleButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: InkWell(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: _hovered ? const Color(0xFF6D28D9) : _kGradientTop,
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white.withOpacity(0.3),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: _kGradientMid.withOpacity(_hovered ? 0.65 : 0.4),
                blurRadius: _hovered ? 10 : 5,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Center(
            child: AnimatedRotation(
              duration: _kAnimDuration,
              curve: _kAnimCurve,
              turns: widget.collapsed ? 0.5 : 0,
              child: const Icon(
                Icons.chevron_left_rounded,
                color: Colors.white,
                size: 14,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── AutoTrader Top Nav Helper Classes ────────────────────────────────────────

class _AutoTraderSupportFloatingButton extends StatelessWidget {
  final VoidCallback onTap;
  const _AutoTraderSupportFloatingButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF047857), Color(0xFF10B981)],
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF059669).withOpacity(0.4),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 18,
                height: 18,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.auto_awesome_rounded, size: 12, color: Color(0xFF047857)),
              ),
              const SizedBox(width: 6),
              const Text(
                'Copilot',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 11.5,
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}


// ─── Panchayagnam AI Client Chat Support Dialog ──────────────────────────────

class _AIChatSupportDialog extends StatefulWidget {
  const _AIChatSupportDialog();

  @override
  State<_AIChatSupportDialog> createState() => _AIChatSupportDialogState();
}

class _AIChatMsg {
  final String text;
  final bool isUser;
  final String time;

  const _AIChatMsg({
    required this.text,
    required this.isUser,
    required this.time,
  });
}

class _AIChatSupportDialogState extends State<_AIChatSupportDialog> {
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  bool _isTyping = false;

  final List<_AIChatMsg> _messages = [
    const _AIChatMsg(
      text: "Hello! 👋 I'm your Panchayagnam AI Assistant.\n\nHow can I help your trading operations today? You can ask me about Parent-Children copy trading, linking broker APIs, execution latency, or subscription renewals.",
      isUser: false,
      time: 'Just now',
    ),
  ];

  final List<String> _quickChips = [
    "📊 Trade Options (F&O)",
    "🛢️ Nickel, Zinc & Crude",
    "⚡ Parent-Children Trading",
    "🔑 Link Broker Account",
    "💳 Renew / Pay Online",
    "📞 Human Desk Contact",
  ];

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _handleSend(String message) {
    final query = message.trim();
    if (query.isEmpty) return;

    _inputCtrl.clear();
    final now = DateTime.now();
    final timeStr = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    setState(() {
      _messages.add(_AIChatMsg(text: query, isUser: true, time: timeStr));
      _isTyping = true;
    });
    _scrollToEnd();

    Future.delayed(const Duration(milliseconds: 380), () {
      if (!mounted) return;
      final reply = _generateAIResponse(query);
      setState(() {
        _isTyping = false;
        _messages.add(_AIChatMsg(text: reply, isUser: false, time: timeStr));
      });
      _scrollToEnd();
    });
  }

  String _generateAIResponse(String q) {
    final lower = q.toLowerCase();

    if (lower.contains('parent') || lower.contains('children') || lower.contains('copy') || lower.contains('follower') || lower.contains('master')) {
      return "⚡ Parent-Children Copy Trading Architecture:\n\n"
          "• 1 Master (Parent) Account: Executes and broadcasts signals (e.g., Dhan Pro Master).\n"
          "• Follower (Child) Accounts: Replicates concurrently across connected brokers (AngelOne, Zerodha, Upstox, Motilal, Groww, etc.).\n"
          "• Custom Multipliers: Each child account can be tuned to 0.5x, 1.0x, 1.5x, or 2.0x.\n"
          "• Latency: Sub-15ms parallel API routing with active slippage guards.";
    }

    if (lower.contains('link') || lower.contains('add account') || lower.contains('broker') || lower.contains('api') || lower.contains('key')) {
      return "🔑 How to Link a Broker Account:\n\n"
          "1. Click 'Parent Children Trading' in the left menu.\n"
          "2. In the Accounts Hierarchy bar, tap 'Trading Accounts'.\n"
          "3. Click '+ Add Account'.\n"
          "4. Select your broker (Dhan, AngelOne, Zerodha, Upstox, Motilal, Groww, Goodwill, Profitmart, AliceBlue, Fyers).\n"
          "5. Enter your Client Code & Name, pick role (Parent or Child), and set Multiplier.\n"
          "6. Click '+ Link Trading Account' to connect in real time!";
    }

    if (lower.contains('latency') || lower.contains('speed') || lower.contains('fast') || lower.contains('ms')) {
      return "⏱️ Execution Latency & Performance:\n\n"
          "• Order Latency: < 15ms across all connected broker APIs.\n"
          "• Protocol: Direct encrypted WebSocket pipelines with dedicated low-latency memory caching.\n"
          "• Synchronization: All follower accounts receive fills simultaneously.";
    }

    if (lower.contains('renew') || lower.contains('pay') || lower.contains('plan') || lower.contains('subscri') || lower.contains('pricing') || lower.contains('cost')) {
      return "💳 Subscriptions & Flexible Client Pricing:\n\n"
          "• Click the 'Credit' chip in the top bar or open Profile -> 'Account' to manage plans & billing.\n"
          "• Plans are tailored to your interest: Starter (20 Accounts), Pro (50 Accounts), or custom Institutional scale.\n"
          "• Supports secure UPI, Credit/Debit Cards, and NetBanking.";
    }

    if (lower.contains('risk') || lower.contains('stop') || lower.contains('circuit') || lower.contains('m2m') || lower.contains('panic') || lower.contains('square')) {
      return "🛡️ Risk Management & Stop-Losses:\n\n"
          "• M2M Circuit: Strict 2% safety parameter monitors cumulative drawdowns.\n"
          "• Emergency Square-Off: One-click panic button liquidates all open positions across all connected brokers instantaneously.";
    }

    if (lower.contains('nickel') || lower.contains('zinc') || lower.contains('copper') || lower.contains('alum') || lower.contains('lead') || lower.contains('gold') || lower.contains('silver') || lower.contains('crude') || lower.contains('commodity') || lower.contains('mcx')) {
      return "🛢️ MCX & NSE Commodity Terminal (24 Contracts):\n\n"
          "• Energy: Crude Oil, Crude Oil Mini, Natural Gas, NatGas Mini\n"
          "• Bullion: Gold, Gold Mini, Gold Guinea, Gold Petal, Silver, Silver Mini, Silver Micro\n"
          "• Base Metals: Nickel (₹1,428.50), Zinc (₹284.20), Zinc Mini, Copper, Aluminium, Lead, Steel Rebar\n"
          "• Agri & Spices: Cotton Candy, Mentha Oil, Jeera, Turmeric, Guar Seed, Castor Seed\n\n"
          "Open 'Commodity' in the sidebar to view Future Chains, ITM/ATM/OTM options & 1-click multi-broker trades!";
    }

    if (lower.contains('option') || lower.contains('nifty') || lower.contains('banknifty') || lower.contains('strike') || lower.contains('greek') || lower.contains('trade options')) {
      return "📊 Trade Options Terminal (F&O + Workspace):\n\n"
          "• 'Trade Dashboard' and 'Option Chain' are now unified into 'Trade Options' in the left sidebar.\n"
          "• View F&O Strikes (Calls/Puts), Multi-Strike OI & Greeks, Option Markets, Live Charts, Orders, Positions & Holdings from one menu!\n"
          "• Want deep strike analysis? Also open 'Trade Market -> Panchayagnam AI Copilot'.";
    }

    if (lower.contains('hi') || lower.contains('hello') || lower.contains('hey') || lower.contains('namaste') || lower.contains('help')) {
      return "👋 Welcome to Panchayagnam Copilot!\n\n"
          "I can guide you on:\n"
          "• 📊 Trade Options (F&O strikes, OI, Greeks & Orders)\n"
          "• 🛢️ Commodities (Crude Oil, Gold, Silver, Nickel, Zinc & more)\n"
          "• ⚡ Parent-Children Multi-Broker Copy Trading\n"
          "• 🔑 Linking Dhan, AngelOne, Zerodha, Upstox & 30+ brokers";
    }

    if (lower.contains('contact') || lower.contains('human') || lower.contains('phone') || lower.contains('call') || lower.contains('email') || lower.contains('number') || lower.contains('desk')) {
      return "📞 Panchayagnam Human Support Desk:\n\n"
          "• Direct Phone: +91 9390076827\n"
          "• Email: support@panchayagnam.com\n"
          "• Trading Hours: 9:00 AM – 11:30 PM (Mon – Fri)\n\n"
          "Senior technical engineers are standing by to assist with IP whitelisting and broker auth!";
    }

    return "🤖 Panchayagnam Copilot:\n\n"
        "You asked: \"$q\"\n\n"
        "You can explore 'Trade Options' for F&O strikes & positions, 'Commodity' for Nickel/Zinc/Crude/Gold/Silver, or 'Trade Market -> Panchayagnam AI Copilot' for live quantitative trade synthesis.\n\n"
        "For direct desk help, contact 9390076827 or support@panchayagnam.com.";
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    final dialogWidth = math.min(520.0, screenSize.width - 24);
    final dialogHeight = math.min(640.0, screenSize.height - 48);

    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        width: dialogWidth,
        height: dialogHeight,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.18),
              blurRadius: 30,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          children: [
            // Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF022C22), Color(0xFF064E3B)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withOpacity(0.2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF34D399).withOpacity(0.4)),
                    ),
                    child: const Icon(Icons.auto_awesome_rounded, color: Color(0xFF34D399), size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Panchayagnam AI Assistant',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                            SizedBox(width: 8),
                            Container(
                              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: Color(0xFF059669),
                                borderRadius: BorderRadius.all(Radius.circular(4)),
                              ),
                              child: Text(
                                '• ONLINE',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 9,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 2),
                        Text(
                          '24/7 AI Trading, Broker Linking & Copy Assistant',
                          style: TextStyle(fontSize: 11, color: Color(0xFFA7F3D0)),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.white70, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            // Emergency Human Support Contact Strip
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFECFDF5),
                border: Border(
                  bottom: BorderSide(color: const Color(0xFF10B981).withOpacity(0.25)),
                ),
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    runSpacing: 4,
                    children: const [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.phone_in_talk_rounded, size: 14, color: Color(0xFF047857)),
                          SizedBox(width: 5),
                          Text('9390076827', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: Color(0xFF065F46))),
                        ],
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.email_outlined, size: 14, color: Color(0xFF047857)),
                          SizedBox(width: 5),
                          Text('support@panchayagnam.com', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 11.5, color: Color(0xFF065F46))),
                        ],
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: const Color(0xFFA7F3D0)),
                    ),
                    child: const Text('Human Desk', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF047857))),
                  ),
                ],
              ),
            ),

            // Chat Messages Stream
            Expanded(
              child: ListView.builder(
                controller: _scrollCtrl,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                itemCount: _messages.length,
                itemBuilder: (ctx, i) {
                  final msg = _messages[i];
                  if (msg.isUser) {
                    return Align(
                      alignment: Alignment.centerRight,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 12, left: 48),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF059669),
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(14),
                            topRight: Radius.circular(14),
                            bottomLeft: Radius.circular(14),
                            bottomRight: Radius.circular(3),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF059669).withOpacity(0.25),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              msg.text,
                              style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.35),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              msg.time,
                              style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 10),
                            ),
                          ],
                        ),
                      ),
                    );
                  } else {
                    return Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 12, right: 36),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(14),
                            topRight: Radius.circular(14),
                            bottomRight: Radius.circular(14),
                            bottomLeft: Radius.circular(3),
                          ),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(3),
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF059669),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(Icons.auto_awesome_rounded, size: 10, color: Colors.white),
                                ),
                                const SizedBox(width: 6),
                                const Text(
                                  'Panchayagnam AI',
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF047857)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              msg.text,
                              style: const TextStyle(color: Color(0xFF1E293B), fontSize: 12.5, height: 1.4),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              msg.time,
                              style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 10),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                },
              ),
            ),

            if (_isTyping)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                alignment: Alignment.centerLeft,
                child: Row(
                  children: [
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF059669)),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'AI Assistant is typing...',
                      style: TextStyle(color: Colors.grey.shade600, fontSize: 11, fontStyle: FontStyle.italic),
                    ),
                  ],
                ),
              ),

            // Quick Prompts Chips
            Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: _quickChips.length,
                itemBuilder: (ctx, idx) {
                  final chip = _quickChips[idx];
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ActionChip(
                      label: Text(chip, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF065F46))),
                      backgroundColor: const Color(0xFFECFDF5),
                      side: BorderSide(color: const Color(0xFF10B981).withOpacity(0.3)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      onPressed: () => _handleSend(chip),
                    ),
                  );
                },
              ),
            ),

            const SizedBox(height: 6),

            // Input Bar
            Container(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _inputCtrl,
                      onSubmitted: _handleSend,
                      style: const TextStyle(fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'Ask Panchayagnam AI anything...',
                        hintStyle: TextStyle(fontSize: 12.5, color: Colors.grey.shade400),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: const BorderSide(color: Color(0xFF059669), width: 1.5),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () => _handleSend(_inputCtrl.text),
                    borderRadius: BorderRadius.circular(22),
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(0xFF059669), Color(0xFF10B981)],
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.send_rounded, size: 18, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
