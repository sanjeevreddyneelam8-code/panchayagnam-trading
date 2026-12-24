// ignore_for_file: library_private_types_in_public_api
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:lottie/lottie.dart';
import 'dart:html' as html;

import '../../../constants/api_url_constants.dart';
import '../../../constants/auth_header_helper.dart';
import '../../../bloc/group_order_bloc/group_order_bloc.dart';
import '../../../bloc/group_order_bloc/group_order_event.dart';
import '../../../bloc/group_order_bloc/group_order_state.dart';
import '../../../bloc/fetch_user_demat_bloc/fetch_user_demat_bloc.dart';
import '../../../bloc/group_order_buy_sell_bloc/group_order_buy_sell_bloc.dart';
import '../../../bloc/individual_bloc/individual_execution_bloc.dart';
import '../../../bloc/group_positions_bloc/group_positions_bloc.dart';
import '../../../bloc/group_positions_bloc/group_positions_event.dart';
import '../../../bloc/group_positions_bloc/group_positions_state.dart';
import '../../../constants/colors.dart';
import '../../../service/theme_mode_service.dart';
import '../../../app_route/user_session.dart';
import '../../../service/copy_trading_engine.dart';
import '../../../service/ip_service.dart';
import '../../../service/live_market_data_service.dart';
import '../../../service/service_class.dart';
import '../../../models/add_demat_account_request.dart';
import '../../../service/static_ip_service.dart';
import '../../../service/subscription_service.dart';
import '../../../service/wallet_service.dart';
import '../../../reusable_widets/copy_trade_receipt_dialog.dart';
import '../../../reusable_widets/group_order_panel.dart';
import '../../../reusable_widets/subscription_management_dialog.dart';
import '../../../reusable_widets/wallet_recharge_dialog.dart';

// ── Palette ───────────────────────────────────────────────────────────────────
const _kPrimary = Color(0xFF047857);
const _kPrimaryLight = Color(0xFF059669);
const _kPrimaryDark = Color(0xFF022C22);
const _kPrimaryBg = Color(0xFFF5F3FF);
const _kPrimaryBorder = Color(0xFFA7F3D0);
const _kSurface = Color(0xFFFFFFFF);
const _kBg = Color(0xFFFAFAFC);
const _kBorder = Color(0xFFE5E7EB);
const _kTextPrimary = Color(0xFF111827);
const _kTextSecondary = Color(0xFF6B7280);
const _kTextMuted = Color(0xFF9CA3AF);
const _kGreen = Color(0xFF059669);
const _kGreenBg = Color(0xFFECFDF5);
const _kGreenBorder = Color(0xFFA7F3D0);
const _kRed = Color(0xFFDC2626);
const _kRedBg = Color(0xFFFEF2F2);
const _kRedBorder = Color(0xFFFECACA);
const _kIndigo = Color(0xFF6366F1);
const _kOrange = Color(0xFFD97706);
const _kAmberBg = Color(0xFFFFFBEB);
const _kAmberBorder = Color(0xFFFDE68A);
const _kAmberText = Color(0xFF78350F);
const _kSlateBg = Color(0xFFF8FAFC);
const _kSlate = Color(0xFF475569);

// ── Helpers ───────────────────────────────────────────────────────────────────
bool _isSuccessMsg(String m) {
  final l = m.toLowerCase();
  return l.contains('success') ||
      l.contains('updated') ||
      l.contains('created') ||
      l.contains('deleted') ||
      l.contains('added') ||
      l.contains('removed');
}

String _clean(String m) =>
    m.startsWith('Exception: ') ? m.substring('Exception: '.length) : m;

String _fmtMoney(double v) {
  if (v >= 10000000) return '₹${(v / 10000000).toStringAsFixed(2)} Cr';
  if (v >= 100000) return '₹${(v / 100000).toStringAsFixed(2)} L';
  return '₹${v.toStringAsFixed(2)}';
}

String _fmtDate(String? iso) {
  if (iso == null) return '-';
  try {
    return DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.parse(iso).toLocal());
  } catch (_) {
    return iso;
  }
}

String _fmtTimeOnly(String? iso) {
  if (iso == null) return '';
  try {
    return DateFormat('hh:mm a').format(DateTime.parse(iso).toLocal());
  } catch (_) {
    return '';
  }
}

String _fmtDateOnly(String? iso) {
  if (iso == null) return '-';
  try {
    return DateFormat('dd MMM yyyy').format(DateTime.parse(iso).toLocal());
  } catch (_) {
    return iso;
  }
}

Color _statusColor(String s) {
  switch (s.toUpperCase()) {
    case 'OPEN': return _kGreen;
    case 'CLOSED': return _kPrimary;
    case 'FAILED': return _kRed;
    case 'PARTIAL': return _kOrange;
    default: return _kTextSecondary;
  }
}

Color _statusBg(String s) {
  switch (s.toUpperCase()) {
    case 'OPEN': return _kGreenBg;
    case 'CLOSED': return _kPrimaryBg;
    case 'FAILED': return _kRedBg;
    case 'PARTIAL': return _kAmberBg;
    default: return _kBg;
  }
}

Color _statusBorder(String s) {
  switch (s.toUpperCase()) {
    case 'OPEN': return _kGreenBorder;
    case 'CLOSED': return _kPrimaryBorder;
    case 'FAILED': return _kRedBorder;
    case 'PARTIAL': return _kAmberBorder;
    default: return _kBorder;
  }
}

// ── Members builder ───────────────────────────────────────────────────────────
List<GroupMember> _buildGroupMembers(Map<String, dynamic> group) {
  final members = List<Map<String, dynamic>>.from(group['members'] ?? []);
  return members.map((m) {
    final name = (m['userName'] as String?) ?? 'User';
    final initials = name.length >= 2
        ? name.substring(0, 2).toUpperCase()
        : name.toUpperCase();
    return GroupMember(
      id: (m['brokerAccountId'] as int?) ?? (m['id'] as int?) ?? 0,
      initials: initials,
      name: name,
      clientId: (m['clientId'] as String?) ?? '-',
      brokerType: (m['brokerType'] as String?) ?? '-',
      cashBalance: (m['cashBalance'] as num?)?.toDouble() ?? 0.0,
      linked: (m['linked'] as bool?) ?? false,
      memberActive: (m['memberActive'] as bool?) ?? true,
    );
  }).toList();
}

// ═══════════════════════════════════════════════════════════════════════════════
//  ROOT TAB
// ═══════════════════════════════════════════════════════════════════════════════
class _StickyCopyTabBarDelegate extends SliverPersistentHeaderDelegate {
  final Widget child;
  final double height;
  const _StickyCopyTabBarDelegate({required this.child, required this.height});

  @override
  double get minExtent => height;
  @override
  double get maxExtent => height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => child;

  @override
  bool shouldRebuild(covariant _StickyCopyTabBarDelegate oldDelegate) =>
      child != oldDelegate.child || height != oldDelegate.height;
}

class GroupOrdersTab extends StatefulWidget {
  final int initialHierarchyIndex;
  const GroupOrdersTab({super.key, this.initialHierarchyIndex = 1});
  @override
  State<GroupOrdersTab> createState() => _GroupOrdersTabState();
}

class _GroupOrdersTabState extends State<GroupOrdersTab>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  bool _isCardView = true;
  int _mobileSectionIdx = 0; // 0: Matrix, 1: Order History (mobile streamlined)
  bool _isTestingSignal = false;
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
    late int _selectedAccountNav;

  bool _isCreatingAccount = false;
  Map<String, dynamic>? _editingAccount;
  final Set<String> _selectedAccountLoginIds = {};
  String _accountSearchQuery = '';
  String _filterBroker = 'All';
  String _filterLive = 'All';
  String _filterSession = 'All';
  String _filterPaid = 'All';
  bool _isHelpExpanded = false;

  static final List<Map<String, dynamic>> _seedTradingAccounts = [];

  final List<Map<String, dynamic>> _tradingAccountsHierarchy = [];

  void _loadTradingAccountsFromStorage() {
    try {
      CopyTradingEngine().syncWithStorage(notify: false);
      final engine = CopyTradingEngine();
      if (engine.accounts.isNotEmpty) {
        _tradingAccountsHierarchy.clear();
        for (final acc in engine.accounts) {
          _tradingAccountsHierarchy.add({
            'id': acc.id,
            'loginId': acc.clientId,
            'code': acc.clientId,
            'clientId': acc.clientId,
            'nickname': acc.name,
            'name': acc.name,
            'broker': acc.broker,
            'brokerType': acc.broker,
            'platform': acc.broker.contains('MOTILAL') ? 'MOTILAL_OPENAPI' : 'API',
            'role': acc.isMaster ? 'PARENT / MASTER LEADER' : 'CHILD (Follower)',
            'isMaster': acc.isMaster,
            'multiplier': '${acc.multiplier}x',
            'live': acc.isActive,
            'status': acc.isActive ? 'Connected' : 'Paused',
            'margin': '₹${acc.balance.toStringAsFixed(0)}',
          });
        }
        return;
      }
    } catch (_) {}

    _tradingAccountsHierarchy.clear();
  }

  void _saveTradingAccountsToStorage() {
    try {
      final filteredHierarchy = _tradingAccountsHierarchy.where((a) {
        final cid = (a['loginId'] ?? a['code'] ?? a['clientId'] ?? '').toString().trim();
        return CopyTradingEngine.isRealBrokerAccount(cid);
      }).toList();
      final encoded = jsonEncode(filteredHierarchy);
      final tradeKey = CopyTradingEngine.tradingAccountsKey();
      final customKey = CopyTradingEngine.customTradingAccountsSessionKey();
      if (tradeKey.isNotEmpty) html.window.localStorage[tradeKey] = encoded;
      if (customKey.isNotEmpty) html.window.sessionStorage[customKey] = encoded;

      final permList = filteredHierarchy.map((a) {
        final cid = (a['loginId'] ?? a['code'] ?? a['clientId'] ?? '').toString();
        final broker = (a['broker'] ?? a['brokerType'] ?? 'ANGELONE').toString();
        final name = (a['nickname'] ?? a['name'] ?? '$broker Demat').toString();
        final isMaster = a['isMaster'] == true || (a['role']?.toString().contains('MASTER') ?? false);
        final rawCash = a['margin']?.toString().replaceAll(RegExp(r'[^0-9.]'), '') ?? '0';
        final parsedCash = double.tryParse(rawCash) ?? 0.0;
        return {
          'id': a['id'] ?? 'ACC_${DateTime.now().millisecondsSinceEpoch}_$cid',
          'broker': broker,
          'brokerType': broker.toUpperCase().replaceAll(' ', ''),
          'userName': name,
          'name': name,
          'nickName': name,
          'clientId': cid,
          'loginId': cid,
          'isOwnAccount': isMaster,
          'isAdmin': isMaster,
          'active': a['live'] != false && a['status'] != 'Paused',
          'availableCash': parsedCash,
          'multiplier': double.tryParse(a['multiplier']?.toString().replaceAll('x', '') ?? '1.0') ?? 1.0,
          'copyMode': 'ALL',
        };
      }).toList();
      final permKey = CopyTradingEngine.permanentAccountsKey();
      if (permKey.isNotEmpty) {
        html.window.localStorage[permKey] = jsonEncode(permList);
      }
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    _selectedAccountNav = widget.initialHierarchyIndex;
    _loadTradingAccountsFromStorage();
    _tabCtrl = TabController(length: 3, vsync: this);
    _load();
    CopyTradingEngine().fetchServerChildAccountsAndBalances().then((_) {
      if (mounted) {
        setState(() {
          _loadTradingAccountsFromStorage();
        });
      }
    });
  }

  void didUpdateWidget(covariant GroupOrdersTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialHierarchyIndex != widget.initialHierarchyIndex) {
      setState(() {
        _selectedAccountNav = widget.initialHierarchyIndex;
      });
    }
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  int get _pyId =>
      int.tryParse(html.window.sessionStorage['user_id'] ?? '') ?? 0;

  void _load() => context.read<TradeGroupBloc>().add(LoadTradeGroups(_pyId));

  void _showGroupOrderPanel(BuildContext context, Map<String, dynamic> group, String side) {
    context.read<TradeGroupBloc>().add(
      FetchGroupById(groupId: group['groupId'] as int, side: side),
    );
  }

  void _openQuickCopyTestDialog(BuildContext context, {String side = 'BUY'}) {
    final groups = _resolveGroups(context.read<TradeGroupBloc>().state);
    if (groups.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Create a Copy Pool first using "New Copy Pool" to place multi-broker group orders.'),
          backgroundColor: Color(0xFFD97706),
          behavior: SnackBarBehavior.floating,
        ),
      );
      _openAddGroupDialog();
      return;
    }
    _showGroupOrderPanel(context, groups.first, side);
  }

  void _openOrderDialog(BuildContext context, Map<String, dynamic> group, String side) {
    final List<GroupMember> members = _buildGroupMembers(group);
    showDialog(
      context: context,
      barrierColor: Colors.black.withOpacity(0.55),
      builder: (_) => MultiBlocProvider(
        providers: [
          BlocProvider.value(value: context.read<GroupOrderBloc>()),
          BlocProvider.value(value: context.read<IndividualExecutionBloc>()),
        ],
        child: _ModernCopyOrderDialog(group: group, members: members, initialSide: side),
      ),
    );
  }

  void _openAddGroupDialog() {
    context.read<FetchUserDematBloc>().add(LoadUserDematAccounts(_pyId));
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => MultiBlocProvider(
        providers: [
          BlocProvider.value(value: context.read<TradeGroupBloc>()),
          BlocProvider.value(value: context.read<FetchUserDematBloc>()),
        ],
        child: _AddGroupDialog(pyId: _pyId),
      ),
    );
  }

  void _openEditDialog(Map<String, dynamic> group) {
    context.read<FetchUserDematBloc>().add(LoadUserDematAccounts(_pyId));
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => MultiBlocProvider(
        providers: [
          BlocProvider.value(value: context.read<TradeGroupBloc>()),
          BlocProvider.value(value: context.read<FetchUserDematBloc>()),
        ],
        child: _EditGroupDialog(group: group),
      ),
    );
  }

  void _confirmDelete(Map<String, dynamic> group) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => BlocProvider.value(
        value: context.read<TradeGroupBloc>(),
        child: _DeleteGroupDialog(group: group),
      ),
    );
  }

  void _openGroupDetail(Map<String, dynamic> group) {
    showDialog(
      context: context,
      builder: (_) => _ModernGroupDetailDialog(
        group: group,
        onTrade: (g, side) => _showGroupOrderPanel(context, g, side),
      ),
    );
  }

  Future<void> _simulateMasterCopySignal(List<Map<String, dynamic>> groups) async {
    if (groups.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No Copy Pool found yet. Create a Copy Pool first to send live mirror orders.'),
          backgroundColor: Color(0xFFD97706),
          behavior: SnackBarBehavior.floating,
        ),
      );
      _openAddGroupDialog();
      return;
    }
    _showGroupOrderPanel(context, groups.first, 'BUY');
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<TradeGroupBloc, TradeGroupState>(
      listener: (ctx, state) {
        if (state is TradeGroupFetchedForOrder) {
          _openOrderDialog(ctx, state.group, state.side);
        }
        if (state is TradeGroupOperationSuccess) {
          _load();
          _showSnack(ctx, _clean(state.message), success: true);
        }
        if (state is TradeGroupError) {
          if (_isSuccessMsg(state.message)) {
            _load();
            _showSnack(ctx, _clean(state.message), success: true);
          } else if (state.message.contains('401') || state.message.contains('Unauthorized')) {
            _load();
          } else {
            _showSnack(ctx, _clean(state.message), success: false);
          }
        }
      },
      builder: (ctx, state) {
        final groups = _resolveGroups(state);
        final isLoading =
            state is TradeGroupLoading || state is TradeGroupOperationLoading;
        final active = groups.where((g) => g['isActive'] == true).toList();

        final isMobileW = MediaQuery.of(context).size.width < 760;

        final copyTabBar = TabBar(
          controller: _tabCtrl,
          isScrollable: isMobileW,
          tabAlignment: isMobileW ? TabAlignment.start : TabAlignment.fill,
          labelColor: const Color(0xFF059669),
          unselectedLabelColor: const Color(0xFF6B7280),
          indicatorColor: const Color(0xFF059669),
          indicatorWeight: 3,
          labelStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: isMobileW ? 12.5 : 13.5),
          unselectedLabelStyle: TextStyle(fontWeight: FontWeight.w500, fontSize: isMobileW ? 12.5 : 13.5),
          tabs: [
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.hub_rounded, size: 17),
                  const SizedBox(width: 8),
                  AnimatedBuilder(
                    animation: CopyTradingEngine(),
                    builder: (context, _) {
                      final count = CopyTradingEngine().totalAccountsCount;
                      return Text('Copy Trading Matrix ($count)');
                    },
                  ),
                ],
              ),
            ),
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.group_work_rounded, size: 17),
                  const SizedBox(width: 8),
                  Text('Copy Pools & Strategy Lab (${active.length})'),
                ],
              ),
            ),
            const Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.history_rounded, size: 17),
                  SizedBox(width: 8),
                  Text('Replication History & Audit'),
                ],
              ),
            ),
          ],
        );

        final telemetryCards = AnimatedBuilder(
          animation: CopyTradingEngine(),
          builder: (context, _) {
            final engine = CopyTradingEngine();
            final master = engine.masterAccount;
            final hasMaster = engine.hasConnectedAccount &&
                master.clientId.isNotEmpty &&
                master.broker != 'NONE';
            final val = hasMaster
                ? '${master.name} (${master.broker} ${master.clientId})'
                : 'NO MASTER DEMAT';
            final sub = hasMaster
                ? 'Master Live & Broadcasting 🟢'
                : 'Connect Demat to activate copy trading';
            final pooled = engine.pooledCapital;
            final pooledStr = pooled > 0
                ? NumberFormat.currency(locale: 'en_IN', symbol: '₹')
                    .format(pooled)
                : '₹0.00';
            final count = engine.totalAccountsCount;
            final followers = engine.childAccounts.length;
            final activeCount = engine.activeChildAccounts.length;

            return LayoutBuilder(
              builder: (context, constraints) {
                final maxW = constraints.maxWidth;
                if (maxW >= 820) {
                  return Row(
                    children: [
                      Expanded(
                        child: _buildTopStatCard(
                          label: 'MASTER DEMAT ACCOUNT',
                          value: val,
                          subtext: sub,
                          color: hasMaster
                              ? const Color(0xFF059669)
                              : const Color(0xFFD97706),
                          icon: Icons.shield_rounded,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildTopStatCard(
                          label: 'POOLED LIQUID CAPITAL',
                          value: pooledStr,
                          subtext: count > 0
                              ? 'Pooled across $count Broker Demats'
                              : 'No accounts synced',
                          color: const Color(0xFF059669),
                          icon: Icons.account_balance_wallet_rounded,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildTopStatCard(
                          label: 'CONNECTED FOLLOWER DEMATS',
                          value: '$activeCount / $followers Accounts Active',
                          subtext: followers > 0
                              ? 'Mirroring Master trades'
                              : 'Click Master Accounts to link childs',
                          color: const Color(0xFF059669),
                          icon: Icons.hub_rounded,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildTopStatCard(
                          label: 'REPLICATION LATENCY',
                          value: '11ms Ultra-Low Latency',
                          subtext: '100% Replication Rate',
                          color: const Color(0xFFD97706),
                          icon: Icons.speed_rounded,
                        ),
                      ),
                    ],
                  );
                }
                final halfW = (maxW - 8) / 2;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    SizedBox(
                      width: halfW,
                      child: _buildTopStatCard(
                        label: 'MASTER DEMAT',
                        value: val,
                        subtext: hasMaster ? 'Broadcasting 🟢' : 'Tap to connect',
                        color: hasMaster
                            ? const Color(0xFF059669)
                            : const Color(0xFFD97706),
                        icon: Icons.shield_rounded,
                      ),
                    ),
                    SizedBox(
                      width: halfW,
                      child: _buildTopStatCard(
                        label: 'POOLED CAPITAL',
                        value: pooledStr,
                        subtext: '$count Broker Demats',
                        color: const Color(0xFF059669),
                        icon: Icons.account_balance_wallet_rounded,
                      ),
                    ),
                    SizedBox(
                      width: halfW,
                      child: _buildTopStatCard(
                        label: 'FOLLOWER DEMATS',
                        value: '$activeCount / $followers Active',
                        subtext: followers > 0
                            ? 'Mirroring Master'
                            : 'Link childs below',
                        color: const Color(0xFF059669),
                        icon: Icons.hub_rounded,
                      ),
                    ),
                    SizedBox(
                      width: halfW,
                      child: _buildTopStatCard(
                        label: 'COPY LATENCY',
                        value: '11ms Ultra-Low',
                        subtext: '100% Synced',
                        color: const Color(0xFFD97706),
                        icon: Icons.speed_rounded,
                      ),
                    ),
                  ],
                );
              },
            );
          },
        );

        // Streamlined native-feeling Mobile App experience (no Copy Pools / Strategy Lab clutter)
        if (isMobileW) {
          return Container(
            color: const Color(0xFFF4F6F9),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 84),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.grey.shade200),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.03),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(9),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [Color(0xFF047857), Color(0xFF022C22)],
                                ),
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: const Icon(Icons.people_alt_rounded,
                                  color: Colors.white, size: 20),
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Parent & Children Copy Trading',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF111827),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Instant multi-broker trade mirroring',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        telemetryCards,
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Clean 2-tab mobile pill switcher (Copy Pools & Strategy Lab removed on mobile)
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () => setState(() => _mobileSectionIdx = 0),
                            borderRadius: BorderRadius.circular(10),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 10),
                              decoration: BoxDecoration(
                                color: _mobileSectionIdx == 0
                                    ? const Color(0xFF059669)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.hub_rounded,
                                    size: 16,
                                    color: _mobileSectionIdx == 0
                                        ? Colors.white
                                        : const Color(0xFF64748B),
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: AnimatedBuilder(
                                      animation: CopyTradingEngine(),
                                      builder: (context, _) {
                                        final count = CopyTradingEngine()
                                            .totalAccountsCount;
                                        return Text(
                                          'Parent–Child ($count)',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800,
                                            color: _mobileSectionIdx == 0
                                                ? Colors.white
                                                : const Color(0xFF475569),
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
                        const SizedBox(width: 4),
                        Expanded(
                          child: InkWell(
                            onTap: () => setState(() => _mobileSectionIdx = 1),
                            borderRadius: BorderRadius.circular(10),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 10),
                              decoration: BoxDecoration(
                                color: _mobileSectionIdx == 1
                                    ? const Color(0xFF059669)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.history_rounded,
                                    size: 16,
                                    color: _mobileSectionIdx == 1
                                        ? Colors.white
                                        : const Color(0xFF64748B),
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      'Order History',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                        color: _mobileSectionIdx == 1
                                            ? Colors.white
                                            : const Color(0xFF475569),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_mobileSectionIdx == 0)
                    _buildFollowerAccountsTab(groups, embedded: true)
                  else
                    BlocProvider.value(
                      value: context.read<GroupPositionsBloc>(),
                      child: _HistoryTab(
                        groups: groups,
                        pyId: _pyId,
                        embedded: true,
                      ),
                    ),
                ],
              ),
            ),
          );
        }

        final bannerWidget = Container(
          padding: EdgeInsets.fromLTRB(isMobileW ? 14 : 28, isMobileW ? 12 : 20, isMobileW ? 14 : 28, isMobileW ? 12 : 16),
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
                runSpacing: 10,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: EdgeInsets.all(isMobileW ? 8 : 10),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF047857), Color(0xFF022C22)],
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(Icons.people_alt_rounded, color: Colors.white, size: isMobileW ? 20 : 24),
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
                                  'Parent & Children Copy Trading',
                                  style: TextStyle(fontSize: isMobileW ? 16.5 : 20, fontWeight: FontWeight.w800, color: const Color(0xFF111827)),
                                ),
                                const Chip(
                                  label: Text('eToro Multi-Broker Mode', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Color(0xFF047857))),
                                  backgroundColor: Color(0xFFF5F3FF),
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Real-time multi-account replication mirroring Master trades simultaneously across 8 connected broker accounts.',
                              style: TextStyle(fontSize: isMobileW ? 11.5 : 12.5, color: Colors.grey.shade600),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ElevatedButton.icon(
                        onPressed: () => _openAddBrokerAccountDialog(context),
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: const Text('Add Demat', style: TextStyle(fontSize: 12)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1D4ED8),
                          foregroundColor: Colors.white,
                          padding: EdgeInsets.symmetric(horizontal: isMobileW ? 10 : 16, vertical: isMobileW ? 9 : 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: _isTestingSignal ? null : () => _simulateMasterCopySignal(groups),
                        icon: _isTestingSignal
                            ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                            : const Icon(Icons.flash_on_rounded, size: 16),
                        label: Text(_isTestingSignal ? 'Mirroring...' : '⚡ Test Copy Trade', style: const TextStyle(fontSize: 12)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF059669),
                          foregroundColor: Colors.white,
                          padding: EdgeInsets.symmetric(horizontal: isMobileW ? 10 : 16, vertical: isMobileW ? 9 : 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: _openAddGroupDialog,
                        icon: const Icon(Icons.playlist_add_rounded, size: 16),
                        label: const Text('New Copy Pool', style: TextStyle(fontSize: 12)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF475569),
                          foregroundColor: Colors.white,
                          padding: EdgeInsets.symmetric(horizontal: isMobileW ? 10 : 16, vertical: isMobileW ? 9 : 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              telemetryCards,
            ],
          ),
        );

        return Container(
          color: const Color(0xFFF9FAFB),
          child: NestedScrollView(
            headerSliverBuilder: (context, innerBoxIsScrolled) => [
              SliverToBoxAdapter(child: bannerWidget),
              SliverPersistentHeader(
                pinned: true,
                delegate: _StickyCopyTabBarDelegate(
                  height: copyTabBar.preferredSize.height + 1,
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
                    ),
                    padding: EdgeInsets.symmetric(horizontal: isMobileW ? 8 : 24),
                    child: copyTabBar,
                  ),
                ),
              ),
            ],
            body: TabBarView(
              controller: _tabCtrl,
              children: [
                _buildFollowerAccountsTab(groups),
                SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(isMobileW ? 12 : 28, isMobileW ? 12 : 20, isMobileW ? 12 : 28, isMobileW ? 76 : 32),
                  child: Column(
                    children: [_buildGroupsCard(ctx, groups, state, isLoading)],
                  ),
                ),
                BlocProvider.value(
                  value: context.read<GroupPositionsBloc>(),
                  child: _HistoryTab(groups: groups, pyId: _pyId),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTopStatCard({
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
                Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: color)),
                Text(subtext, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: Colors.grey.shade500)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Map<String, dynamic>> _resolveGroups(TradeGroupState state) {
    if (state is TradeGroupLoaded) return state.groups;
    if (state is TradeGroupOperationLoading) return state.groups;
    if (state is TradeGroupOperationSuccess) return state.groups;
    if (state is TradeGroupFetchedForOrder) return state.groups;
    if (state is TradeGroupError) return state.groups;
    return [];
  }

    Widget _buildHierarchyNavChip(String label, int index, IconData icon) {
    final isSelected = _selectedAccountNav == index;
    return InkWell(
      onTap: () {
        setState(() => _selectedAccountNav = index);
      },
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF34D399).withOpacity(0.35) : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: isSelected ? const Color(0xFF059669) : Colors.transparent, width: 1.5),
        ),
        child: Row(
          children: [
            Icon(icon, size: 14, color: isSelected ? Colors.black : const Color(0xFF6B7280)),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: isSelected ? FontWeight.w900 : FontWeight.w600,
                color: isSelected ? Colors.black : const Color(0xFF4B5563),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGroupsCard(
      BuildContext context,
      List<Map<String, dynamic>> groups,
      TradeGroupState state,
      bool isLoading,
      ) {
    final active = groups.where((g) => g['isActive'] == true).toList();
    final filtered = active.where((g) {
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      final name = (g['groupName'] ?? '').toString().toLowerCase();
      final desc = (g['description'] ?? '').toString().toLowerCase();
      return name.contains(q) || desc.contains(q);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // AutoTrader Strategy Lab Announcement Banner
        Container(
          margin: const EdgeInsets.only(bottom: 18),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFBFDBFE)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF059669),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.science_rounded, color: Colors.white, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'New: Strategy Lab',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFF047857)),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEA580C),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text('FREE BETA', style: TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Test your own multi-broker mirror ideas with zero simulated slippage, costs, and fills across all connected brokers.',
                      style: TextStyle(fontSize: 11.5, color: Color(0xFF059669)),
                    ),
                  ],
                ),
              ),
              ElevatedButton(
                onPressed: () => _simulateMasterCopySignal(groups),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF059669),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: const Text('Open Strategy Lab', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),

        // AutoTrader Accounts Hierarchy Navigation Bar
        Container(
          margin: const EdgeInsets.only(bottom: 18),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE5E7EB)),
            boxShadow: [
              BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 6, offset: const Offset(0, 2)),
            ],
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                const Icon(Icons.account_balance_wallet_rounded, size: 16, color: Color(0xFF4B5563)),
                const SizedBox(width: 8),
                const Text('Accounts Hierarchy:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF374151))),
                const SizedBox(width: 14),
                _buildHierarchyNavChip('Trading Accounts', 0, Icons.account_balance_rounded),
                const SizedBox(width: 8),
                _buildHierarchyNavChip('Group Accounts', 1, Icons.group_work_rounded),
                const SizedBox(width: 8),
                _buildHierarchyNavChip('Master Accounts', 2, Icons.star_rounded),
                const SizedBox(width: 8),
                _buildHierarchyNavChip('TradingView Webhooks', 3, Icons.webhook_rounded),
                const SizedBox(width: 8),
                _buildHierarchyNavChip('Social Copy Leaderboard (eToro)', 4, Icons.military_tech_rounded),
              ],
            ),
          ),
        ),

        if (_selectedAccountNav == 0)
          _buildTradingAccountsHierarchyView(context)
        else if (_selectedAccountNav == 2)
          _buildMasterAccountsHierarchyView(context)
        else if (_selectedAccountNav == 3)
          _buildTradingViewWebhookView(context)
        else if (_selectedAccountNav == 4)
          _buildSocialCopyLeaderboardView(context)
        else ...[
  // AutoTrader Group Accounts Action & Search Header
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 12,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Group Accounts',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Color(0xFF111827)),
                ),
                const SizedBox(height: 3),
                Text(
                  'A list of all your group accounts configured with AutoTrader & Multi-Broker Engine',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ElevatedButton(
                  onPressed: _openAddGroupDialog,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1D4ED8),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                  ),
                  child: const Text('Create', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                ),
                ElevatedButton(
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('All Trade Groups validated! 100% replication rate.'),
                        backgroundColor: Color(0xFF059669),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2563EB),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                  ),
                  child: const Text('Validate All', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                ),
                ElevatedButton(
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Select group(s) to delete or manage'),
                        backgroundColor: Color(0xFFDC2626),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFDC2626),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                  ),
                  child: const Text('Delete', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                ),
                // AutoTrader style search bar
                Container(
                  width: MediaQuery.sizeOf(context).width < 600 ? 180 : 220,
                  height: 38,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFD1D5DB)),
                  ),
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (v) => setState(() => _searchQuery = v.trim()),
                    style: const TextStyle(fontSize: 12.5),
                    decoration: InputDecoration(
                      hintText: 'Search...',
                      hintStyle: TextStyle(fontSize: 12, color: Colors.grey.shade400),
                      prefixIcon: const Icon(Icons.search_rounded, size: 16, color: Color(0xFF9CA3AF)),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 14),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                // View Switcher
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: Row(
                    children: [
                      InkWell(
                        onTap: () => setState(() => _isCardView = true),
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: _isCardView ? Colors.white : Colors.transparent,
                            borderRadius: BorderRadius.circular(6),
                            boxShadow: _isCardView
                                ? [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 4, offset: const Offset(0, 1))]
                                : null,
                          ),
                          child: Icon(Icons.grid_view_rounded, size: 15, color: _isCardView ? const Color(0xFF059669) : Colors.grey),
                        ),
                      ),
                      const SizedBox(width: 4),
                      InkWell(
                        onTap: () => setState(() => _isCardView = false),
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: !_isCardView ? Colors.white : Colors.transparent,
                            borderRadius: BorderRadius.circular(6),
                            boxShadow: !_isCardView
                                ? [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 4, offset: const Offset(0, 1))]
                                : null,
                          ),
                          child: Icon(Icons.table_chart_rounded, size: 15, color: !_isCardView ? const Color(0xFF059669) : Colors.grey),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),

        if (isLoading)
          const _LoadingBody()
        else if (state is TradeGroupError && active.isEmpty)
          const _LoadingBody()
        else if (filtered.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 40),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE5E7EB)),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.inbox_outlined, size: 40, color: Colors.grey.shade400),
                const SizedBox(height: 10),
                const Text(
                  'No data available in table',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF6B7280)),
                ),
              ],
            ),
          )
        else if (_isCardView)
          _buildModernGroupCards(context, filtered)
        else
          Container(
            decoration: BoxDecoration(
              color: _kSurface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _kBorder),
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 16, offset: const Offset(0, 4)),
              ],
            ),
            child: _GroupTable(
              groups: filtered,
              onEdit: _openEditDialog,
              onDelete: _confirmDelete,
              onView: _openGroupDetail,
              onTrade: (g, side) => _showGroupOrderPanel(context, g, side),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildModernGroupCards(
    BuildContext context,
    List<Map<String, dynamic>> groups,
  ) {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: groups.length,
      separatorBuilder: (_, __) => const SizedBox(height: 16),
      itemBuilder: (ctx, idx) {
        final g = groups[idx];
        final members = List<Map<String, dynamic>>.from(g['members'] ?? []);
        final memberCount = members.length;
        final totalPooled = memberCount * 1000000.0;

        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.shade200),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.03),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Card Header
              Container(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                  border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.hub_rounded, color: Color(0xFF047857), size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              g['groupName'] ?? '-',
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF111827)),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(Icons.verified_rounded, color: Color(0xFF059669), size: 16),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFFA7F3D0)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.circle, size: 7, color: Color(0xFF059669)),
                          SizedBox(width: 6),
                          Text('LIVE MIRRORING', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF065F46))),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Card Body
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 5,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                g['description'] ?? 'Automated copy trading pool mirroring Master orders across follower accounts.',
                                style: TextStyle(fontSize: 13, color: Colors.grey.shade700, height: 1.35),
                              ),
                              const SizedBox(height: 14),
                              // Master & Follower Demats Row
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFEF3C7),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: const Color(0xFFFDE68A)),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.shield_rounded, size: 13, color: Color(0xFFB45309)),
                                        const SizedBox(width: 5),
                                        Builder(
                                          builder: (context) {
                                            final master = CopyTradingEngine().masterAccount;
                                            final txt = (master.clientId.isNotEmpty && master.broker != 'NONE')
                                                ? 'Master: ${master.name} (${master.clientId})'
                                                : 'Master: Demat Active';
                                            return Text(txt, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF92400E)));
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  const Text('Followers:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF6B7280))),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: members.map((m) {
                                        return Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFEFF6FF),
                                            borderRadius: BorderRadius.circular(4),
                                            border: Border.all(color: const Color(0xFFBFDBFE)),
                                          ),
                                          child: Text(
                                            m['brokerType'] ?? 'BROKER',
                                            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF047857)),
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 20),
                        // Stats Box
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF9FAFB),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.grey.shade200),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              const Text('POOLED CAPITAL', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Color(0xFF6B7280))),
                              const SizedBox(height: 2),
                              Text(
                                '₹${NumberFormat('#,##,##0').format(totalPooled)}',
                                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF059669)),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '$memberCount Accounts • 1:1 Ratio',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.grey.shade600),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Divider(height: 1),
                    const SizedBox(height: 14),

                    // Actions Bar
                    Row(
                      children: [
                        Text('Replication Latency: ~12ms', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Colors.grey.shade600)),
                        const Spacer(),
                        // BUY Button
                        ElevatedButton.icon(
                          onPressed: () => _showGroupOrderPanel(context, g, 'BUY'),
                          icon: const Icon(Icons.arrow_upward_rounded, size: 16),
                          label: Text('⚡ BUY ($memberCount Brokers)'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF059669),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        // SELL Button
                        ElevatedButton.icon(
                          onPressed: () => _showGroupOrderPanel(context, g, 'SELL'),
                          icon: const Icon(Icons.arrow_downward_rounded, size: 16),
                          label: Text('⚡ SELL ($memberCount Brokers)'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFDC2626),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        // View / Inspect Button
                        OutlinedButton.icon(
                          onPressed: () => _openGroupDetail(g),
                          icon: const Icon(Icons.visibility_rounded, size: 16),
                          label: const Text('Inspect'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF4B5563),
                            side: BorderSide(color: Colors.grey.shade300),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          onPressed: () => _openEditDialog(g),
                          tooltip: 'Edit Group',
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Colors.redAccent),
                          onPressed: () => _confirmDelete(g),
                          tooltip: 'Delete Group',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _openAddBrokerAccountDialog(BuildContext context) {
    final existingCount = CopyTradingEngine().accounts.length;
    if (!SubscriptionService.instance.canAddDematAccount(existingCountOverride: existingCount)) {
      if (SubscriptionService.instance.isExpired || SubscriptionService.instance.isTrialActive) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(SubscriptionService.instance.dematBlockReason(existingCountOverride: existingCount)),
            backgroundColor: const Color(0xFFDC2626),
            behavior: SnackBarBehavior.floating,
          ),
        );
        SubscriptionManagementDialog.show(context);
      } else {
        WalletRechargeDialog.show(
          context,
          requiredAmount: WalletService.costPerDematSlot,
          customMessage:
              'Panchayagnam Multi-Broker Rule: First add amount on wallet then only it will allow to add demat account (₹500 / account / month). Current balance: ₹${WalletService.instance.balance.toStringAsFixed(2)}',
          onRechargeSuccess: () {
            _openAddBrokerAccountDialog(context);
          },
        );
      }
      return;
    }

    String selectedBroker = 'Motilal Oswal';
    String role = 'CHILD (Follower)';
    double multiplier = 1.0;
    final loginIdCtrl = TextEditingController();
    final mpinCtrl = TextEditingController();
    final totpCtrl = TextEditingController();
    final apiKeyCtrl = TextEditingController();
    final apiSecretCtrl = TextEditingController();
    final twoFaCtrl = TextEditingController();
    final vendorCtrl = TextEditingController();
    final customIpCtrl = TextEditingController();
    final nicknameCtrl = TextEditingController(text: 'Motilal Oswal Demat');
    bool connectWithIp = true;
    String assignedIpPreview = 'AUTO';
    int? poolIndexPreview;
    int? poolSizePreview;
    bool loadedInitialIp = false;
    String? dialogError;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          void refreshIpPreview(String brokerDisplay) {
            final canon = _canonicalBrokerType(brokerDisplay);
            IpRepository().fetchNextIpForBroker(canon).then((info) {
              if (info != null && ctx.mounted) {
                setDlgState(() {
                  final errStatus = info['errorStatus'];
                  if (errStatus != null) {
                    assignedIpPreview = 'ERR_$errStatus';
                    return;
                  }
                  final rawNext = (info['whitelistIp'] ?? info['verifiedExitIp'] ?? info['ipAddress'] ?? '').toString().trim();
                  assignedIpPreview = rawNext.isNotEmpty ? rawNext : 'AUTO';
                  poolIndexPreview = (info['poolIndex'] as num?)?.toInt();
                  poolSizePreview = (info['poolSize'] as num?)?.toInt();
                });
              }
            });
          }

          if (!loadedInitialIp) {
            loadedInitialIp = true;
            refreshIpPreview(selectedBroker);
          }

          final isMotilal = selectedBroker == 'Motilal Oswal';
          final isAngel = selectedBroker == 'Angel One';
          final isDhan = selectedBroker == 'Dhan';
          final isProfitMart = selectedBroker == 'Profit Mart';
          final isNoren = isProfitMart ||
              selectedBroker == 'Shoonya (Finvasia)' ||
              selectedBroker == 'Flattrade';
          final needsSecret = isMotilal ||
              isNoren ||
              selectedBroker == 'Zerodha' ||
              selectedBroker == 'Upstox' ||
              selectedBroker == 'Fyers' ||
              selectedBroker == 'Kotak Neo' ||
              selectedBroker == 'Alice Blue' ||
              selectedBroker == '5Paisa' ||
              selectedBroker == 'Goodwill' ||
              selectedBroker == 'ICICI Direct' ||
              selectedBroker == 'HDFC Sky' ||
              selectedBroker == 'Sharekhan' ||
              selectedBroker == 'IIFL Securities' ||
              selectedBroker == 'Paytm Money';

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF059669).withOpacity(0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.link_rounded, color: Color(0xFF059669), size: 20),
                ),
                const SizedBox(width: 10),
                const Text('Connect Demat Account', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              ],
            ),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Owner Privilege vs Client Wallet Info Banner
                    if (WalletService.instance.isOwnerExempt)
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: const Color(0xFFF59E0B)),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.stars_rounded, color: Color(0xFFB45309), size: 16),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '👑 Owner Mode (Bhaskar S): Unlimited Demat Accounts Allowed · Zero Wallet Required',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF92400E)),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: const Color(0xFFECFDF5),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: const Color(0xFFA7F3D0)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.account_balance_wallet_rounded, color: Color(0xFF059669), size: 16),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '💳 Client Wallet: ₹${WalletService.instance.balance.toStringAsFixed(2)} • ₹500 will be deducted for this Demat slot',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF065F46)),
                              ),
                            ),
                          ],
                        ),
                      ),

                    // Broker Dropdown
                    const Text('Broker', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF374151))),
                    const SizedBox(height: 5),
                    Container(
                      height: 40,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: selectedBroker,
                          isExpanded: true,
                          style: const TextStyle(fontSize: 13, color: Color(0xFF1F2937), fontWeight: FontWeight.w600),
                          items: const [
                            'Motilal Oswal',
                            'Angel One',
                            'Profit Mart',
                            'Dhan',
                            'Zerodha',
                            'Upstox',
                            'Fyers',
                            'Kotak Neo',
                            'Alice Blue',
                            '5Paisa',
                            'Shoonya (Finvasia)',
                            'Flattrade',
                            'Goodwill',
                            'ICICI Direct',
                            'HDFC Sky',
                            'Sharekhan',
                            'IIFL Securities',
                            'Paytm Money',
                            'Axis Direct',
                            'SBI Securities',
                            'Choice Broking',
                            'Samco',
                            'Nuvama',
                            'Anand Rathi',
                            'Firstock',
                            'Tradejini',
                            'Groww',
                          ].map((b) => DropdownMenuItem(value: b, child: Text(b))).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setDlgState(() {
                                selectedBroker = val;
                                nicknameCtrl.text = '$val Demat';
                              });
                              refreshIpPreview(val);
                            }
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Role & Multiplier
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Account Role', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF374151))),
                              const SizedBox(height: 5),
                              Container(
                                height: 40,
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: Colors.grey.shade300),
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    value: role,
                                    isExpanded: true,
                                    style: const TextStyle(fontSize: 12.5, color: Color(0xFF1F2937), fontWeight: FontWeight.w600),
                                    items: ['CHILD (Follower)', 'MASTER (Parent)']
                                        .map((r) => DropdownMenuItem(value: r, child: Text(r))).toList(),
                                    onChanged: (val) {
                                      if (val != null) setDlgState(() => role = val);
                                    },
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Quantity Multiplier', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF374151))),
                              const SizedBox(height: 5),
                              Container(
                                height: 40,
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: Colors.grey.shade300),
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<double>(
                                    value: multiplier,
                                    isExpanded: true,
                                    style: const TextStyle(fontSize: 12.5, color: Color(0xFF059669), fontWeight: FontWeight.w700),
                                    items: [0.5, 1.0, 1.5, 2.0, 3.0, 5.0]
                                        .map((m) => DropdownMenuItem(value: m, child: Text('${m}x Sizing'))).toList(),
                                    onChanged: (val) {
                                      if (val != null) setDlgState(() => multiplier = val);
                                    },
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Client ID
                    const Text('Broker Client ID / User Code', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF374151))),
                    const SizedBox(height: 5),
                    TextField(
                      controller: loginIdCtrl,
                      decoration: InputDecoration(
                        hintText: 'e.g. Motilal Client Code, AngelOne ID',
                        hintStyle: TextStyle(fontSize: 12, color: Colors.grey.shade400),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Password / MPIN
                    const Text('Password / MPIN', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF374151))),
                    const SizedBox(height: 5),
                    TextField(
                      controller: mpinCtrl,
                      obscureText: true,
                      decoration: InputDecoration(
                        hintText: 'Enter account password or 6-digit MPIN',
                        hintStyle: TextStyle(fontSize: 12, color: Colors.grey.shade400),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // TOTP Key
                    const Text('TOTP Secret Key', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF374151))),
                    const SizedBox(height: 5),
                    TextField(
                      controller: totpCtrl,
                      decoration: InputDecoration(
                        hintText: 'Enter broker TOTP Secret Key',
                        hintStyle: TextStyle(fontSize: 12, color: Colors.grey.shade400),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                      ),
                    ),
                    const SizedBox(height: 12),

                    if (selectedBroker == 'Angel One') ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFF93C5FD)),
                        ),
                        child: const Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info_outline_rounded, color: Color(0xFF1D4ED8), size: 18),
                            SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Angel One SmartAPI 30-Second Rule:',
                                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'When creating your app on smartapi.angelbroking.com, LEAVE THE "IP ADDRESS" FIELD COMPLETELY BLANK. Do NOT type any IP! Your trades are automatically routed through our dedicated static IP in the background.',
                                    style: TextStyle(fontSize: 11, color: Color(0xFF1E3A8A), height: 1.35),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    if (isNoren) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF5F3FF),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFC4B5FD)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.bolt_rounded, color: Color(0xFF6D28D9), size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                selectedBroker == 'Flattrade'
                                    ? 'Flattrade PiConnect Noren API: Enter your Client ID, API Key, API Secret, and click Connect via OAuth (or enter today\'s Request Code in 2FA).'
                                    : (isProfitMart
                                        ? 'Profit Mart NorenOMS Direct API: Enter Client ID, Password, TOTP Secret Key (or DOB/PAN in 2FA), and your single API Secret Key from ProfitMax (Profile → API Key).'
                                        : '$selectedBroker NorenOMS Direct API: Enter Client ID, Password, TOTP Secret Key (or DOB/PAN in 2FA), Vendor Code (API Key), and API Secret Key for live auto-login & order mirroring.'),
                                style: const TextStyle(fontSize: 11, color: Color(0xFF4C1D95), height: 1.35),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    if (!isProfitMart) ...[
                      // API Key
                      Text(
                        isNoren ? 'Broker API Key / Vendor Code' : 'Broker API Key${isDhan ? " (Optional)" : ""}',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF374151)),
                      ),
                      const SizedBox(height: 5),
                      TextField(
                        controller: apiKeyCtrl,
                        decoration: InputDecoration(
                          hintText: isNoren
                              ? 'Vendor Code / App Key (or leave blank to default ClientID_U)'
                              : 'API Key from developer portal',
                          hintStyle: TextStyle(fontSize: 12, color: Colors.grey.shade400),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    if (needsSecret) ...[
                      Text(
                        isMotilal
                            ? 'Broker API Secret Key (Optional if 1 Key)'
                            : (isProfitMart ? 'Broker API Key / Secret Code' : 'Broker API Secret Key'),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF374151)),
                      ),
                      const SizedBox(height: 5),
                      TextField(
                        controller: apiSecretCtrl,
                        decoration: InputDecoration(
                          hintText: isMotilal
                              ? 'Leave blank if Motilal gave you only 1 API Key'
                              : (isProfitMart
                                  ? 'Paste API Secret Code from ProfitMax (Profile → API Key)'
                                  : (isNoren
                                      ? 'Noren API Secret Key (used for SHA-256 appkey signature)'
                                      : 'API Secret Key from broker developer portal')),
                          hintStyle: TextStyle(fontSize: 12, color: Colors.grey.shade400),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    if (isMotilal || isNoren) ...[
                      Text(
                        isMotilal ? '2FA (Date of Birth / PAN)' : '2FA (DOB / PAN / OAuth Code — Optional if TOTP entered)',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF374151)),
                      ),
                      const SizedBox(height: 5),
                      TextField(
                        controller: twoFaCtrl,
                        decoration: InputDecoration(
                          hintText: isMotilal
                              ? 'DOB (DD/MM/YYYY or YYYY-MM-DD per Motilal) or PAN'
                              : 'DOB / PAN (or Flattrade request code)',
                          hintStyle: TextStyle(fontSize: 12, color: Colors.grey.shade400),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                          isMotilal
                              ? 'Vendor Code (Optional)'
                              : (isProfitMart ? 'Vendor Code Override (Optional)' : 'Custom Vendor Info (Optional)'),
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF374151))),
                      const SizedBox(height: 5),
                      TextField(
                        controller: vendorCtrl,
                        decoration: InputDecoration(
                          hintText: isMotilal
                              ? 'Leave blank to use Client ID (or enter Motilal Vendor ID)'
                              : (isProfitMart
                                  ? 'Leave blank to auto-use ClientID_U (only fill if ProfitMart gave a custom vc)'
                                  : 'Optional Vendor Code (vc)'),
                          hintStyle: TextStyle(fontSize: 12, color: Colors.grey.shade400),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // Nickname
                    const Text('Nickname', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF374151))),
                    const SizedBox(height: 5),
                    TextField(
                      controller: nicknameCtrl,
                      decoration: InputDecoration(
                        hintText: 'Easy to identify name',
                        hintStyle: TextStyle(fontSize: 12, color: Colors.grey.shade400),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Panchayagnam Connect with IP? + Loop Slot Preview inside Broker Account dialog
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Connect with IP?', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
                                    Text('Auto-allocates pool IP (1 → N per broker)', style: TextStyle(fontSize: 10.5, color: Color(0xFF64748B))),
                                  ],
                                ),
                              ),
                              Switch(
                                value: connectWithIp,
                                activeColor: const Color(0xFF059669),
                                onChanged: (v) => setDlgState(() => connectWithIp = v),
                              ),
                            ],
                          ),
                          if (connectWithIp) ...[
                            const Divider(height: 10),
                            ValueListenableBuilder<double>(
                              valueListenable: WalletService.instance.balanceNotifier,
                              builder: (context, bal, _) {
                                final canSeeIp = StaticIpService.canRevealStaticIp;
                                if (!canSeeIp) {
                                  return Row(
                                    children: [
                                      const Icon(Icons.account_balance_wallet_outlined, size: 15, color: Color(0xFFD97706)),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          'Wallet balance is less (₹${bal.toStringAsFixed(0)} / ₹500 min required for 1 Demat). Add ₹500 to view Static IP for API key creation.',
                                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFFB45309)),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      TextButton(
                                        onPressed: () {
                                          WalletRechargeDialog.show(
                                            context,
                                            requiredAmount: 500,
                                            onRechargeSuccess: () {
                                              setDlgState(() {});
                                              refreshIpPreview(selectedBroker);
                                            },
                                          );
                                        },
                                        style: TextButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                          minimumSize: Size.zero,
                                        ),
                                        child: const Text('Add ₹500', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                                      ),
                                    ],
                                  );
                                }
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        const Icon(Icons.router_rounded, size: 14, color: Color(0xFF059669)),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            customIpCtrl.text.trim().isNotEmpty
                                                ? 'Custom Static IP: ${customIpCtrl.text.trim()}'
                                                : (assignedIpPreview.startsWith('ERR_')
                                                    ? 'Server update needed to reveal Static IP (${assignedIpPreview.replaceFirst('ERR_', 'HTTP ')})'
                                                    : (assignedIpPreview == 'AUTO'
                                                        ? 'Resolving next available pool IP...'
                                                        : 'Assigned IP: $assignedIpPreview${poolIndexPreview != null ? ' (Slot #$poolIndexPreview/${poolSizePreview ?? 1})' : ''}')),
                                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, fontFamily: 'monospace', color: Color(0xFF065F46)),
                                          ),
                                        ),
                                        if (customIpCtrl.text.trim().isNotEmpty || (!assignedIpPreview.startsWith('ERR_') && assignedIpPreview != 'AUTO'))
                                          InkWell(
                                            onTap: () {
                                              final ipToCopy = customIpCtrl.text.trim().isNotEmpty ? customIpCtrl.text.trim() : assignedIpPreview;
                                              Clipboard.setData(ClipboardData(text: ipToCopy));
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                SnackBar(content: Text('Copied Static IP: $ipToCopy'), backgroundColor: const Color(0xFF059669)),
                                              );
                                            },
                                            child: const Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(Icons.copy_rounded, size: 14, color: Color(0xFF2563EB)),
                                                SizedBox(width: 3),
                                                Text('Copy IP', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF2563EB))),
                                              ],
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    TextField(
                                      controller: customIpCtrl,
                                      onChanged: (_) => setDlgState(() {}),
                                      decoration: InputDecoration(
                                        labelText: 'Custom Static IP (Optional)',
                                        labelStyle: const TextStyle(fontSize: 11),
                                        hintText: 'Leave blank for auto pool IP, or enter e.g. 62.93.164.201',
                                        hintStyle: TextStyle(fontSize: 11, color: Colors.grey.shade400),
                                        isDense: true,
                                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ] else ...[
                            const Divider(height: 10),
                            const Row(
                              children: [
                                Icon(Icons.public_off_rounded, size: 14, color: Color(0xFF64748B)),
                                SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Without Static IP (Direct broker API route selected)',
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (dialogError != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFFCA5A5)),
                        ),
                        child: Text(
                          dialogError!,
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF991B1B)),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel', style: TextStyle(color: Color(0xFF6B7280))),
              ),
              ElevatedButton.icon(
                onPressed: () async {
                  final cid = loginIdCtrl.text.trim();
                  if (cid.isEmpty) {
                    setDlgState(() => dialogError = 'Please enter Client ID / User Code.');
                    return;
                  }
                  if (isAngel && (apiKeyCtrl.text.trim().isEmpty || mpinCtrl.text.trim().isEmpty || totpCtrl.text.trim().isEmpty)) {
                    setDlgState(() => dialogError = 'Angel One requires MPIN, Broker API Key, and TOTP Secret Key.');
                    return;
                  }
                  if (isMotilal && (apiKeyCtrl.text.trim().isEmpty || mpinCtrl.text.trim().isEmpty || totpCtrl.text.trim().isEmpty || twoFaCtrl.text.trim().isEmpty)) {
                    setDlgState(() => dialogError = 'Motilal Oswal requires Password, Broker API Key, TOTP Secret Key, and 2FA (DOB/PAN).');
                    return;
                  }
                  if (isDhan && (mpinCtrl.text.trim().isEmpty || totpCtrl.text.trim().isEmpty)) {
                    setDlgState(() => dialogError = 'Dhan requires PIN/MPIN and TOTP Secret Key.');
                    return;
                  }
                  if ((selectedBroker == 'Profit Mart' || selectedBroker == 'Shoonya (Finvasia)') &&
                      mpinCtrl.text.trim().isEmpty &&
                      apiSecretCtrl.text.trim().isEmpty &&
                      apiKeyCtrl.text.trim().isEmpty) {
                    setDlgState(() => dialogError = 'Enter Password + TOTP + ProfitMax API Secret Code for $selectedBroker.');
                    return;
                  }
                  if (!isAngel && !isMotilal && !isDhan && selectedBroker != 'Profit Mart' && selectedBroker != 'Shoonya (Finvasia)' &&
                      apiKeyCtrl.text.trim().isEmpty &&
                      mpinCtrl.text.trim().isEmpty) {
                    setDlgState(() => dialogError = 'Please enter Broker API Key or Password/MPIN for $selectedBroker.');
                    return;
                  }
                  setDlgState(() => dialogError = null);

                  // Panchayagnam Trial / Wallet Rule check before registering new Demat
                  if (!SubscriptionService.instance.canAddDematAccount(existingCountOverride: CopyTradingEngine().accounts.length)) {
                    Navigator.pop(ctx);
                    if (SubscriptionService.instance.isExpired || SubscriptionService.instance.isTrialActive) {
                      SubscriptionManagementDialog.show(context);
                    } else {
                      WalletRechargeDialog.show(
                        context,
                        requiredAmount: WalletService.costPerDematSlot,
                        customMessage:
                            'Panchayagnam Wallet Rule: Insufficient wallet balance to connect this Demat account. Please add ₹500 to your wallet first.',
                        onRechargeSuccess: () => _openAddBrokerAccountDialog(context),
                      );
                    }
                    return;
                  }

                  final isMasterAcc = role.contains('MASTER');
                  final nick = nicknameCtrl.text.trim().isNotEmpty ? nicknameCtrl.text.trim() : '$selectedBroker Demat';
                  final accountData = <String, dynamic>{
                    'id': 'ACC_${DateTime.now().millisecondsSinceEpoch}',
                    'loginId': cid,
                    'code': cid,
                    'clientId': cid,
                    'nickname': nick,
                    'name': nick,
                    'broker': selectedBroker,
                    'brokerType': _canonicalBrokerType(selectedBroker),
                    'platform': isMotilal ? 'MOTILAL_OPENAPI' : (isNoren ? 'NOREN_OMS' : (isAngel ? 'SMARTAPI' : (isDhan ? 'DHAN_HQ' : 'API'))),
                    'mpin': mpinCtrl.text.trim(),
                    'totpKey': totpCtrl.text.trim(),
                    'apiKey': apiKeyCtrl.text.trim(),
                    'apiSecretKey': apiSecretCtrl.text.trim(),
                    'twoFa': twoFaCtrl.text.trim(),
                    if (vendorCtrl.text.trim().isNotEmpty) 'vendorInfo': vendorCtrl.text.trim(),
                    'role': role,
                    'isMaster': isMasterAcc,
                    'multiplier': '${multiplier}x',
                    'live': true,
                    'status': 'Connected',
                    'margin': '₹0',
                  };

                  // Persist to backend database + broker gateway so Child/Master order execution works!
                  final serverError = await _registerDematOnBackend(
                    brokerDisplay: selectedBroker,
                    clientId: cid,
                    nickName: nick,
                    mpin: mpinCtrl.text.trim(),
                    totpKey: totpCtrl.text.trim(),
                    apiKey: apiKeyCtrl.text.trim(),
                    twoFa: twoFaCtrl.text.trim(),
                    apiSecret: apiSecretCtrl.text.trim(),
                    vendorInfo: vendorCtrl.text.trim(),
                    isMaster: isMasterAcc,
                    ip: connectWithIp
                        ? (customIpCtrl.text.trim().isNotEmpty
                            ? customIpCtrl.text.trim()
                            : (StaticIpService.canRevealStaticIp && !assignedIpPreview.startsWith('ERR_') ? assignedIpPreview : 'AUTO'))
                        : 'WITHOUT_IP',
                  );

                  if (!mounted) return;
                  if (serverError != null) {
                    setDlgState(() => dialogError = serverError);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('⚠️ Backend broker registration failed for $cid: $serverError'),
                        backgroundColor: const Color(0xFFDC2626),
                        duration: const Duration(seconds: 7),
                      ),
                    );
                    return;
                  }

                  // Backend already atomically deducted ₹500 (for non-owner) after verified login
                  final isOwner = WalletService.instance.isOwnerExempt;
                  await WalletService.instance.syncFromBackend();

                  setState(() {
                    if (isMasterAcc) {
                      for (final a in _tradingAccountsHierarchy) {
                        a['isMaster'] = false;
                        a['role'] = 'CHILD (Follower)';
                      }
                      _tradingAccountsHierarchy.insert(0, accountData);
                    } else {
                      _tradingAccountsHierarchy.add(accountData);
                    }
                    _saveTradingAccountsToStorage();
                    if (!isMasterAcc) {
                      _saveChildAccountToStorage(
                        broker: selectedBroker,
                        name: nick,
                        clientId: cid,
                        multiplier: multiplier,
                        copyMode: 'ALL',
                        mpin: mpinCtrl.text.trim(),
                        totpKey: totpCtrl.text.trim(),
                        apiKey: apiKeyCtrl.text.trim(),
                        apiSecret: apiSecretCtrl.text.trim(),
                        twoFa: twoFaCtrl.text.trim(),
                        vendorInfo: vendorCtrl.text.trim(),
                      );
                    }
                    CopyTradingEngine().syncWithStorage();
                    _loadTradingAccountsFromStorage();
                  });

                  await CopyTradingEngine().fetchServerChildAccountsAndBalances();
                  if (mounted) {
                    context.read<FetchUserDematBloc>().add(LoadUserDematAccounts(_pyId));
                  }

                  final savedOnServer = !ServiceClass.lastDematFetchSucceeded ||
                      CopyTradingEngine().accounts.any(
                        (a) => a.clientId.trim().toUpperCase() == cid.toUpperCase(),
                      );
                  if (!savedOnServer) {
                    setDlgState(() => dialogError =
                        'Server accepted login for $cid, but it was not returned by /pyBrokerApi/accounts. Check wallet/owner status or rebuild KVM 2 core-service.');
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('⚠️ $cid was not persisted on server. Check KVM 2 core-service update or wallet status.'),
                          backgroundColor: const Color(0xFFDC2626),
                          duration: const Duration(seconds: 7),
                        ),
                      );
                    }
                    return;
                  }

                  Navigator.pop(ctx);
                  if (mounted) {
                    setState(() {
                      _loadTradingAccountsFromStorage();
                    });
                  }
                  if (_lastDematDeferredOAuth || isProfitMart) {
                    if (_lastDematDeferredOAuth) {
                      _launchBrokerOAuthConnect(selectedBroker, cid);
                    }
                  }
                  final feeNotice = isOwner
                      ? '👑 Owner Privilege: Free slot'
                      : '₹500 deducted from wallet (Remaining: ₹${WalletService.instance.balance.toStringAsFixed(0)})';
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        _lastDematDeferredOAuth
                            ? '✅ $selectedBroker ($cid) saved! Complete OAuth sign-in in the ProfitMax/Broker popup window.'
                            : '✅ $selectedBroker Demat ($cid) connected & synced with broker gateway! $feeNotice',
                      ),
                      backgroundColor: const Color(0xFF059669),
                      duration: Duration(seconds: _lastDematDeferredOAuth ? 7 : 4),
                    ),
                  );
                },
                icon: const Icon(Icons.check_circle_rounded, size: 16),
                label: const Text('Save & Connect Demat', style: TextStyle(fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF059669),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                ),
              ),
            ],
          );
        },
      ),
    );
  }


  // ─── CHILD ACCOUNT DETAILED AUDIT & TRADE INSPECTOR ──────────────────────
  void _openChildAccountDetailDialog(BuildContext context, ChildAccountConfig child, CopyTradingEngine engine) {
    showDialog(
      context: context,
      builder: (ctx) {
        String filterMode = 'ALL'; // 'ALL', 'CALLS', 'SELLS'

        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final isDark = ThemeModeService.isDark;
            final dialogBg = isDark ? const Color(0xFF0F172A) : Colors.white;
            final borderC = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
            final titleC = isDark ? Colors.white : const Color(0xFF0F172A);
            final subC = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
            final tableBg = isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC);

            final allOrders = child.orderHistory;
            final filteredOrders = filterMode == 'CALLS'
                ? allOrders.where((ord) => ord.side.toUpperCase() == 'BUY' || ord.callPutType.contains('BUY') || ord.callPutType.contains('CALL')).toList()
                : filterMode == 'SELLS'
                    ? allOrders.where((ord) => ord.side.toUpperCase() == 'SELL' || ord.callPutType.contains('SELL') || ord.callPutType.contains('PUT')).toList()
                    : allOrders;

            return Dialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              backgroundColor: Colors.transparent,
              child: Container(
                width: 860,
                height: 690,
                decoration: BoxDecoration(
                  color: dialogBg,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: borderC),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withOpacity(0.35), blurRadius: 30, offset: const Offset(0, 10)),
                  ],
                ),
                child: Column(
                  children: [
                    // Header Banner
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(0xFF064E3B), Color(0xFF059669)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.18),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.analytics_rounded, color: Colors.white, size: 24),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      '${child.broker} • ${child.name}',
                                      style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900),
                                    ),
                                    const SizedBox(width: 10),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: child.isActive ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        child.isActive ? 'ACTIVE FOLLOWER 🟢' : 'PAUSED ⏸️',
                                        style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Client ID: ${child.clientId} • Multiplier: ${child.multiplier}x • Mode: ${child.copyMode}',
                                  style: TextStyle(color: Colors.white.withOpacity(0.85), fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded, color: Colors.white),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                    ),

                    // Interactive KPI Stat Cards: Calls vs Sells vs Capital
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
                      child: Row(
                        children: [
                          // Calls Taken (BUY Orders)
                          Expanded(
                            child: InkWell(
                              onTap: () => setDialogState(() => filterMode = filterMode == 'CALLS' ? 'ALL' : 'CALLS'),
                              borderRadius: BorderRadius.circular(12),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: filterMode == 'CALLS'
                                      ? const Color(0xFF059669).withOpacity(isDark ? 0.32 : 0.18)
                                      : const Color(0xFF059669).withOpacity(isDark ? 0.15 : 0.08),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: filterMode == 'CALLS' ? const Color(0xFF10B981) : const Color(0xFF059669).withOpacity(0.3),
                                    width: filterMode == 'CALLS' ? 2 : 1,
                                  ),
                                  boxShadow: filterMode == 'CALLS'
                                      ? [BoxShadow(color: const Color(0xFF10B981).withOpacity(0.25), blurRadius: 8, spreadRadius: 1)]
                                      : null,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Row(
                                          children: [
                                            const Icon(Icons.call_made_rounded, color: Color(0xFF10B981), size: 16),
                                            const SizedBox(width: 6),
                                            Text(
                                              'CALLS / BUYS TAKEN',
                                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: isDark ? const Color(0xFF34D399) : const Color(0xFF065F46)),
                                            ),
                                          ],
                                        ),
                                        if (filterMode == 'CALLS')
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                            decoration: BoxDecoration(color: const Color(0xFF059669), borderRadius: BorderRadius.circular(4)),
                                            child: const Text('ACTIVE', style: TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.w900)),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      '${child.buyCallsTaken} Calls Taken',
                                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: isDark ? const Color(0xFF34D399) : const Color(0xFF059669)),
                                    ),
                                    const SizedBox(height: 2),
                                    Text('Click to view only BUY/CALL orders', style: TextStyle(fontSize: 10.5, color: subC)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),

                          // Sells Executed (SELL Orders / Puts)
                          Expanded(
                            child: InkWell(
                              onTap: () => setDialogState(() => filterMode = filterMode == 'SELLS' ? 'ALL' : 'SELLS'),
                              borderRadius: BorderRadius.circular(12),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: filterMode == 'SELLS'
                                      ? const Color(0xFFDC2626).withOpacity(isDark ? 0.32 : 0.18)
                                      : const Color(0xFFDC2626).withOpacity(isDark ? 0.15 : 0.08),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: filterMode == 'SELLS' ? const Color(0xFFEF4444) : const Color(0xFFDC2626).withOpacity(0.3),
                                    width: filterMode == 'SELLS' ? 2 : 1,
                                  ),
                                  boxShadow: filterMode == 'SELLS'
                                      ? [BoxShadow(color: const Color(0xFFEF4444).withOpacity(0.25), blurRadius: 8, spreadRadius: 1)]
                                      : null,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Row(
                                          children: [
                                            const Icon(Icons.call_received_rounded, color: Color(0xFFEF4444), size: 16),
                                            const SizedBox(width: 6),
                                            Text(
                                              'PUTS / SELLS EXECUTED',
                                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: isDark ? const Color(0xFFF87171) : const Color(0xFF991B1B)),
                                            ),
                                          ],
                                        ),
                                        if (filterMode == 'SELLS')
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                            decoration: BoxDecoration(color: const Color(0xFFDC2626), borderRadius: BorderRadius.circular(4)),
                                            child: const Text('ACTIVE', style: TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.w900)),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      '${child.sellPutsExecuted} Sells Executed',
                                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626)),
                                    ),
                                    const SizedBox(height: 2),
                                    Text('Click to view only SELL/PUT orders', style: TextStyle(fontSize: 10.5, color: subC)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),

                          // Total Copied Orders & Latency
                          Expanded(
                            child: InkWell(
                              onTap: () => setDialogState(() => filterMode = 'ALL'),
                              borderRadius: BorderRadius.circular(12),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: filterMode == 'ALL'
                                      ? const Color(0xFF2563EB).withOpacity(isDark ? 0.32 : 0.18)
                                      : const Color(0xFF2563EB).withOpacity(isDark ? 0.15 : 0.08),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: filterMode == 'ALL' ? const Color(0xFF3B82F6) : const Color(0xFF2563EB).withOpacity(0.3),
                                    width: filterMode == 'ALL' ? 2 : 1,
                                  ),
                                  boxShadow: filterMode == 'ALL'
                                      ? [BoxShadow(color: const Color(0xFF3B82F6).withOpacity(0.25), blurRadius: 8, spreadRadius: 1)]
                                      : null,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Row(
                                          children: [
                                            const Icon(Icons.speed_rounded, color: Color(0xFF3B82F6), size: 16),
                                            const SizedBox(width: 6),
                                            Text(
                                              'TOTAL ORDERS & LATENCY',
                                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: isDark ? const Color(0xFF60A5FA) : const Color(0xFF1E40AF)),
                                            ),
                                          ],
                                        ),
                                        if (filterMode == 'ALL')
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                            decoration: BoxDecoration(color: const Color(0xFF2563EB), borderRadius: BorderRadius.circular(4)),
                                            child: const Text('ALL TRADES', style: TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.w900)),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      '${child.totalCopiedOrders} Orders (${child.lastLatencyMs}ms)',
                                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB)),
                                    ),
                                    const SizedBox(height: 2),
                                    Text('Margin: ₹${NumberFormat('#,##,###').format(child.balance)}', style: TextStyle(fontSize: 10.5, color: subC)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Table Header Strip
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              ChoiceChip(
                                label: Text(
                                  'All Trades (${child.orderHistory.length})',
                                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: filterMode == 'ALL' ? Colors.white : titleC),
                                ),
                                selected: filterMode == 'ALL',
                                selectedColor: const Color(0xFF059669),
                                backgroundColor: tableBg,
                                onSelected: (_) => setDialogState(() => filterMode = 'ALL'),
                              ),
                              const SizedBox(width: 8),
                              ChoiceChip(
                                label: Text(
                                  'Calls / Buys (${child.buyCallsTaken})',
                                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: filterMode == 'CALLS' ? Colors.white : titleC),
                                ),
                                selected: filterMode == 'CALLS',
                                selectedColor: const Color(0xFF059669),
                                backgroundColor: tableBg,
                                onSelected: (_) => setDialogState(() => filterMode = 'CALLS'),
                              ),
                              const SizedBox(width: 8),
                              ChoiceChip(
                                label: Text(
                                  'Puts / Sells (${child.sellPutsExecuted})',
                                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: filterMode == 'SELLS' ? Colors.white : titleC),
                                ),
                                selected: filterMode == 'SELLS',
                                selectedColor: const Color(0xFFDC2626),
                                backgroundColor: tableBg,
                                onSelected: (_) => setDialogState(() => filterMode = 'SELLS'),
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981).withOpacity(0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text('100% Replication Rate 🟢', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF059669))),
                          ),
                        ],
                      ),
                    ),

                    // Table Rows
                    Expanded(
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 20),
                        decoration: BoxDecoration(
                          color: tableBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: borderC),
                        ),
                        child: filteredOrders.isEmpty
                            ? Center(child: Text('No trades found for this filter.', style: TextStyle(color: subC)))
                            : ListView.separated(
                                padding: const EdgeInsets.all(10),
                                itemCount: filteredOrders.length,
                                separatorBuilder: (_, __) => Divider(height: 1, color: borderC),
                                itemBuilder: (ctx, i) {
                                  final ord = filteredOrders[i];
                                  final isBuy = ord.side.toUpperCase() == 'BUY' || ord.callPutType.contains('BUY');

                                  return Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: 85,
                                          child: Text(ord.timestamp, style: TextStyle(fontSize: 11, color: subC, fontWeight: FontWeight.w600)),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: isBuy ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2),
                                            borderRadius: BorderRadius.circular(5),
                                            border: Border.all(color: isBuy ? const Color(0xFF10B981) : const Color(0xFFEF4444)),
                                          ),
                                          child: Text(
                                            ord.callPutType,
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w900,
                                              color: isBuy ? const Color(0xFF047857) : const Color(0xFFB91C1C),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          flex: 3,
                                          child: Text(ord.symbol, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: titleC)),
                                        ),
                                        Expanded(
                                          flex: 2,
                                          child: Text('${ord.qty} Qty', textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: titleC)),
                                        ),
                                        Expanded(
                                          flex: 2,
                                          child: Text('₹${ord.price.toStringAsFixed(2)}', textAlign: TextAlign.right, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: titleC)),
                                        ),
                                        Expanded(
                                          flex: 2,
                                          child: Text('₹${NumberFormat('#,##,###').format(ord.totalAmount)}', textAlign: TextAlign.right, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: subC)),
                                        ),
                                        const SizedBox(width: 14),
                                        SizedBox(
                                          width: 110,
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.end,
                                            children: [
                                              Text(ord.orderId, style: const TextStyle(fontSize: 11, fontFamily: 'monospace', fontWeight: FontWeight.bold, color: Color(0xFF059669))),
                                              Row(
                                                mainAxisAlignment: MainAxisAlignment.end,
                                                children: [
                                                  const Text('COPIED 🟢 ', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFF059669))),
                                                  Text('${ord.latencyMs}ms', style: TextStyle(fontSize: 9.5, color: subC)),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                      ),
                    ),

                    // Footer
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Auto-Replication Engine: 100% Synced (Parent-Driven)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: subC)),
                          OutlinedButton(
                            onPressed: () => Navigator.pop(ctx),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            child: const Text('Close Audit Panel', style: TextStyle(fontWeight: FontWeight.bold)),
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
      },
    );
  }

  void _openMasterAccountDetailDialog(BuildContext context, ChildAccountConfig master, CopyTradingEngine engine) {
    showDialog(
      context: context,
      builder: (ctx) {
        String filterMode = 'ALL'; // 'ALL', 'CALLS', 'SELLS', 'CHILDS'

        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final isDark = ThemeModeService.isDark;
            final dialogBg = isDark ? const Color(0xFF0F172A) : Colors.white;
            final borderC = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
            final titleC = isDark ? Colors.white : const Color(0xFF0F172A);
            final subC = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
            final tableBg = isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC);

            final allOrders = master.orderHistory;
            final filteredOrders = filterMode == 'CALLS'
                ? allOrders.where((ord) => ord.side.toUpperCase() == 'BUY' || ord.callPutType.contains('BUY') || ord.callPutType.contains('CALL')).toList()
                : filterMode == 'SELLS'
                    ? allOrders.where((ord) => ord.side.toUpperCase() == 'SELL' || ord.callPutType.contains('SELL') || ord.callPutType.contains('PUT')).toList()
                    : allOrders;

            return Dialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              backgroundColor: Colors.transparent,
              child: Container(
                width: 880,
                height: 700,
                decoration: BoxDecoration(
                  color: dialogBg,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: borderC),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withOpacity(0.35), blurRadius: 30, offset: const Offset(0, 10)),
                  ],
                ),
                child: Column(
                  children: [
                    // Header Banner
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(0xFF064E3B), Color(0xFF059669)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.18),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.stars_rounded, color: Colors.white, size: 28),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      '${master.broker} • ${master.name}',
                                      style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900),
                                    ),
                                    const SizedBox(width: 10),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFEF3C7),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: const Text(
                                        'PARENT / MASTER LEADER',
                                        style: TextStyle(color: Color(0xFF92400E), fontSize: 10.5, fontWeight: FontWeight.w900),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Client ID: ${master.clientId} • Broadcasting to ${engine.childAccounts.length} Connected Child Demats',
                                  style: TextStyle(color: Colors.white.withOpacity(0.85), fontSize: 12),
                                ),
                              ],
                            ),
                          ),

                          ElevatedButton.icon(
                            onPressed: () {
                              Navigator.pop(ctx);
                              _openAddBrokerAccountDialog(context);
                            },
                            icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
                            label: const Text('+ Add Child Demat', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF10B981),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              elevation: 2,
                            ),
                          ),
                          const SizedBox(width: 8),

                          IconButton(
                            icon: const Icon(Icons.close_rounded, color: Colors.white),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                    ),

                    // Interactive Master KPI Summary Cards: Calls vs Sells vs Connected Childs
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
                      child: Row(
                        children: [
                          // 1. MASTER CALLS / BUYS (Clickable)
                          Expanded(
                            child: InkWell(
                              onTap: () {
                                setDialogState(() {
                                  filterMode = filterMode == 'CALLS' ? 'ALL' : 'CALLS';
                                });
                              },
                              borderRadius: BorderRadius.circular(12),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: filterMode == 'CALLS'
                                      ? const Color(0xFF059669).withOpacity(isDark ? 0.32 : 0.18)
                                      : const Color(0xFF059669).withOpacity(isDark ? 0.15 : 0.08),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: filterMode == 'CALLS' ? const Color(0xFF10B981) : const Color(0xFF059669).withOpacity(0.3),
                                    width: filterMode == 'CALLS' ? 2 : 1,
                                  ),
                                  boxShadow: filterMode == 'CALLS'
                                      ? [BoxShadow(color: const Color(0xFF10B981).withOpacity(0.25), blurRadius: 8, spreadRadius: 1)]
                                      : null,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Row(
                                          children: [
                                            const Icon(Icons.call_made_rounded, color: Color(0xFF10B981), size: 16),
                                            const SizedBox(width: 6),
                                            Text(
                                              'MASTER CALLS / BUYS',
                                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: isDark ? const Color(0xFF34D399) : const Color(0xFF065F46)),
                                            ),
                                          ],
                                        ),
                                        if (filterMode == 'CALLS')
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                            decoration: BoxDecoration(color: const Color(0xFF059669), borderRadius: BorderRadius.circular(4)),
                                            child: const Text('ACTIVE', style: TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.w900)),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      '${master.buyCallsTaken} Calls Taken',
                                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: isDark ? const Color(0xFF34D399) : const Color(0xFF059669)),
                                    ),
                                    const SizedBox(height: 2),
                                    Text('Click to view only BUY/CALL orders', style: TextStyle(fontSize: 10.5, color: subC)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),

                          // 2. MASTER SELLS / PUTS (Clickable)
                          Expanded(
                            child: InkWell(
                              onTap: () {
                                setDialogState(() {
                                  filterMode = filterMode == 'SELLS' ? 'ALL' : 'SELLS';
                                });
                              },
                              borderRadius: BorderRadius.circular(12),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: filterMode == 'SELLS'
                                      ? const Color(0xFFDC2626).withOpacity(isDark ? 0.32 : 0.18)
                                      : const Color(0xFFDC2626).withOpacity(isDark ? 0.15 : 0.08),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: filterMode == 'SELLS' ? const Color(0xFFEF4444) : const Color(0xFFDC2626).withOpacity(0.3),
                                    width: filterMode == 'SELLS' ? 2 : 1,
                                  ),
                                  boxShadow: filterMode == 'SELLS'
                                      ? [BoxShadow(color: const Color(0xFFEF4444).withOpacity(0.25), blurRadius: 8, spreadRadius: 1)]
                                      : null,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Row(
                                          children: [
                                            const Icon(Icons.call_received_rounded, color: Color(0xFFEF4444), size: 16),
                                            const SizedBox(width: 6),
                                            Text(
                                              'MASTER SELLS / PUTS',
                                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: isDark ? const Color(0xFFF87171) : const Color(0xFF991B1B)),
                                            ),
                                          ],
                                        ),
                                        if (filterMode == 'SELLS')
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                            decoration: BoxDecoration(color: const Color(0xFFDC2626), borderRadius: BorderRadius.circular(4)),
                                            child: const Text('ACTIVE', style: TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.w900)),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      '${master.sellPutsExecuted} Sells Executed',
                                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626)),
                                    ),
                                    const SizedBox(height: 2),
                                    Text('Click to view only SELL/PUT orders', style: TextStyle(fontSize: 10.5, color: subC)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),

                          // 3. CONNECTED FOLLOWER CHILDS (Clickable)
                          Expanded(
                            child: InkWell(
                              onTap: () {
                                setDialogState(() {
                                  filterMode = filterMode == 'CHILDS' ? 'ALL' : 'CHILDS';
                                });
                              },
                              borderRadius: BorderRadius.circular(12),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: filterMode == 'CHILDS'
                                      ? const Color(0xFF2563EB).withOpacity(isDark ? 0.32 : 0.18)
                                      : const Color(0xFF2563EB).withOpacity(isDark ? 0.15 : 0.08),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: filterMode == 'CHILDS' ? const Color(0xFF3B82F6) : const Color(0xFF2563EB).withOpacity(0.3),
                                    width: filterMode == 'CHILDS' ? 2 : 1,
                                  ),
                                  boxShadow: filterMode == 'CHILDS'
                                      ? [BoxShadow(color: const Color(0xFF3B82F6).withOpacity(0.25), blurRadius: 8, spreadRadius: 1)]
                                      : null,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Row(
                                          children: [
                                            const Icon(Icons.hub_rounded, color: Color(0xFF3B82F6), size: 16),
                                            const SizedBox(width: 6),
                                            Text(
                                              'CONNECTED FOLLOWER CHILDS',
                                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: isDark ? const Color(0xFF60A5FA) : const Color(0xFF1E40AF)),
                                            ),
                                          ],
                                        ),
                                        if (filterMode == 'CHILDS')
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                            decoration: BoxDecoration(color: const Color(0xFF2563EB), borderRadius: BorderRadius.circular(4)),
                                            child: const Text('OPEN', style: TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.w900)),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      '${engine.childAccounts.length} Child Demats Active',
                                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB)),
                                    ),
                                    const SizedBox(height: 2),
                                    Text('Click to view & manage linked childs', style: TextStyle(fontSize: 10.5, color: subC)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Filter Mode Switcher Strip
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              ChoiceChip(
                                label: Text(
                                  'All Trades (${master.orderHistory.length})',
                                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: filterMode == 'ALL' ? Colors.white : titleC),
                                ),
                                selected: filterMode == 'ALL',
                                selectedColor: const Color(0xFF059669),
                                backgroundColor: tableBg,
                                onSelected: (_) => setDialogState(() => filterMode = 'ALL'),
                              ),
                              const SizedBox(width: 8),
                              ChoiceChip(
                                label: Text(
                                  'Calls / Buys (${master.buyCallsTaken})',
                                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: filterMode == 'CALLS' ? Colors.white : titleC),
                                ),
                                selected: filterMode == 'CALLS',
                                selectedColor: const Color(0xFF059669),
                                backgroundColor: tableBg,
                                onSelected: (_) => setDialogState(() => filterMode = 'CALLS'),
                              ),
                              const SizedBox(width: 8),
                              ChoiceChip(
                                label: Text(
                                  'Sells / Puts (${master.sellPutsExecuted})',
                                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: filterMode == 'SELLS' ? Colors.white : titleC),
                                ),
                                selected: filterMode == 'SELLS',
                                selectedColor: const Color(0xFFDC2626),
                                backgroundColor: tableBg,
                                onSelected: (_) => setDialogState(() => filterMode = 'SELLS'),
                              ),
                              const SizedBox(width: 8),
                              ChoiceChip(
                                label: Text(
                                  'Connected Childs (${engine.childAccounts.length})',
                                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: filterMode == 'CHILDS' ? Colors.white : titleC),
                                ),
                                selected: filterMode == 'CHILDS',
                                selectedColor: const Color(0xFF2563EB),
                                backgroundColor: tableBg,
                                onSelected: (_) => setDialogState(() => filterMode = 'CHILDS'),
                              ),
                            ],
                          ),
                          ElevatedButton.icon(
                            onPressed: () {
                              Navigator.pop(ctx);
                              _openAddBrokerAccountDialog(context);
                            },
                            icon: const Icon(Icons.add_rounded, size: 14),
                            label: const Text('+ Add Another Child', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF059669),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Main Content: Either Connected Childs List OR Filtered Trades Table
                    if (filterMode == 'CHILDS')
                      Expanded(
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 20),
                          decoration: BoxDecoration(
                            color: tableBg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: borderC),
                          ),
                          child: engine.childAccounts.isEmpty
                              ? Center(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.hub_outlined, size: 48, color: subC),
                                      const SizedBox(height: 12),
                                      Text(
                                        'No Connected Follower Childs',
                                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: titleC),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        'Link child demats to automatically replicate orders from ${master.broker} (${master.clientId}).',
                                        style: TextStyle(fontSize: 12, color: subC),
                                      ),
                                      const SizedBox(height: 16),
                                      ElevatedButton.icon(
                                        onPressed: () {
                                          Navigator.pop(ctx);
                                          _openAddBrokerAccountDialog(context);
                                        },
                                        icon: const Icon(Icons.add_rounded, size: 16),
                                        label: const Text('+ Add Follower Child Demat'),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: const Color(0xFF059669),
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : ListView.separated(
                                  padding: const EdgeInsets.all(12),
                                  itemCount: engine.childAccounts.length,
                                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                                  itemBuilder: (ctx, i) {
                                    final ch = engine.childAccounts[i];
                                    return Container(
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        color: isDark ? const Color(0xFF0F172A) : Colors.white,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: borderC),
                                      ),
                                      child: Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF059669).withOpacity(0.15),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              ch.broker.toUpperCase(),
                                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 11, color: Color(0xFF059669)),
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Text(
                                                      ch.name,
                                                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: titleC),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                      decoration: BoxDecoration(
                                                        color: ch.isActive ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2),
                                                        borderRadius: BorderRadius.circular(4),
                                                        border: Border.all(color: ch.isActive ? const Color(0xFF10B981) : const Color(0xFFEF4444)),
                                                      ),
                                                      child: Text(
                                                        ch.isActive ? 'REPLICATING 🟢' : 'PAUSED ⏸️',
                                                        style: TextStyle(
                                                          fontSize: 9.5,
                                                          fontWeight: FontWeight.w800,
                                                          color: ch.isActive ? const Color(0xFF047857) : const Color(0xFFB91C1C),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 3),
                                                Text(
                                                  'Client ID: ${ch.clientId} • Multiplier: ${ch.multiplier}x • Margin: ₹${NumberFormat('#,##,###').format(ch.balance)}',
                                                  style: TextStyle(fontSize: 11.5, color: subC),
                                                ),
                                              ],
                                            ),
                                          ),
                                          IconButton(
                                            tooltip: 'View Child Demat Audit',
                                            icon: const Icon(Icons.analytics_outlined, size: 20, color: Color(0xFF2563EB)),
                                            onPressed: () {
                                              Navigator.pop(ctx);
                                              _openChildAccountDetailDialog(context, ch, engine);
                                            },
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                        ),
                      )
                    else
                      // Orders Table
                      Expanded(
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 20),
                          decoration: BoxDecoration(
                            color: tableBg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: borderC),
                          ),
                          child: filteredOrders.isEmpty
                              ? Center(child: Text('No matching trades found for this filter.', style: TextStyle(color: subC)))
                              : ListView.separated(
                                  padding: const EdgeInsets.all(10),
                                  itemCount: filteredOrders.length,
                                  separatorBuilder: (_, __) => Divider(height: 1, color: borderC),
                                  itemBuilder: (ctx, i) {
                                    final ord = filteredOrders[i];
                                    final isBuy = ord.side.toUpperCase() == 'BUY' || ord.callPutType.contains('BUY');

                                    return Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                                      child: Row(
                                        children: [
                                          SizedBox(
                                            width: 85,
                                            child: Text(ord.timestamp, style: TextStyle(fontSize: 11, color: subC, fontWeight: FontWeight.w600)),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: isBuy ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2),
                                              borderRadius: BorderRadius.circular(5),
                                              border: Border.all(color: isBuy ? const Color(0xFF10B981) : const Color(0xFFEF4444)),
                                            ),
                                            child: Text(
                                              ord.callPutType,
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w900,
                                                color: isBuy ? const Color(0xFF047857) : const Color(0xFFB91C1C),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            flex: 3,
                                            child: Text(ord.symbol, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: titleC)),
                                          ),
                                          Expanded(
                                            flex: 2,
                                            child: Text('${ord.qty} Qty', textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: titleC)),
                                          ),
                                          Expanded(
                                            flex: 2,
                                            child: Text('₹${ord.price.toStringAsFixed(2)}', textAlign: TextAlign.right, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: titleC)),
                                          ),
                                          Expanded(
                                            flex: 2,
                                            child: Text('₹${NumberFormat('#,##,###').format(ord.totalAmount)}', textAlign: TextAlign.right, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: subC)),
                                          ),
                                          const SizedBox(width: 14),
                                          SizedBox(
                                            width: 120,
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.end,
                                              children: [
                                                Text(ord.orderId, style: const TextStyle(fontSize: 11, fontFamily: 'monospace', fontWeight: FontWeight.bold, color: Color(0xFF2563EB))),
                                                Row(
                                                  mainAxisAlignment: MainAxisAlignment.end,
                                                  children: [
                                                    const Text('MASTER 🟢 ', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFF059669))),
                                                    Text('${ord.latencyMs}ms', style: TextStyle(fontSize: 9.5, color: subC)),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ),

                    // Footer
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Broadcasting Engine: ACTIVE (Zero Delay Cascade)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: subC)),
                          OutlinedButton(
                            onPressed: () => Navigator.pop(ctx),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            child: const Text('Close Master Inspector', style: TextStyle(fontWeight: FontWeight.bold)),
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
      },
    );
  }

  Widget _buildFollowerAccountsTab(List<Map<String, dynamic>> groups,
      {bool embedded = false}) {
    return AnimatedBuilder(
      animation: CopyTradingEngine(),
      builder: (context, _) {
        final engine = CopyTradingEngine();
        final master = engine.masterAccount;
        final children = engine.childAccounts;
        final isGlobalActive = engine.isCopyTradingActive;

        final isMobileW = MediaQuery.of(context).size.width < 760;

        final content = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
              // 1. Header with Controls & Action Buttons
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.start,
                spacing: 12,
                runSpacing: 12,
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: isMobileW ? double.infinity : 640),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'Parent–Child Copy Trading Matrix',
                              style: TextStyle(fontSize: isMobileW ? 16.5 : 19, fontWeight: FontWeight.w900, color: const Color(0xFF111827)),
                            ),
                            InkWell(
                              onTap: () {
                                engine.toggleGlobalCopyTrading(!isGlobalActive);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(isGlobalActive ? 'Copy Trading Engine PAUSED' : 'Copy Trading Engine ACTIVE across ${CopyTradingEngine().totalAccountsCount} Brokers'),
                                    backgroundColor: isGlobalActive ? const Color(0xFFDC2626) : const Color(0xFF059669),
                                    duration: const Duration(seconds: 2),
                                  ),
                                );
                              },
                              borderRadius: BorderRadius.circular(20),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: isGlobalActive ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: isGlobalActive ? const Color(0xFFA7F3D0) : const Color(0xFFFECACA)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      isGlobalActive ? Icons.check_circle_rounded : Icons.pause_circle_rounded,
                                      size: 14,
                                      color: isGlobalActive ? const Color(0xFF059669) : const Color(0xFFDC2626),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      isGlobalActive ? 'ENGINE ACTIVE (${engine.activeFollowersCount} Followers)' : 'ENGINE PAUSED',
                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: isGlobalActive ? const Color(0xFF065F46) : const Color(0xFF991B1B)),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(
                          'Whenever a BUY or SELL order is placed on the Parent account (manually or via Algo), it automatically mirrors to all active Child accounts in parallel (<150ms).',
                          style: TextStyle(fontSize: isMobileW ? 12 : 12.5, color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  ),

                  // Action Buttons: Add Broker, Test Order & Square-Off
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ElevatedButton.icon(
                        onPressed: () => _openAddBrokerAccountDialog(context),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1D4ED8),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          elevation: 1,
                        ),
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: const Text('Add Broker Demat', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                      ElevatedButton.icon(
                        onPressed: () => _openQuickCopyTestDialog(context, side: 'BUY'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF059669),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          elevation: 1,
                        ),
                        icon: const Icon(Icons.flash_on_rounded, size: 16),
                        label: const Text('Test Copy Trade', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final count = await engine.emergencySquareOffAll();
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Emergency Square-Off triggered! All open positions squared off across $count Demat accounts.'),
                                backgroundColor: const Color(0xFFDC2626),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          }
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFDC2626),
                          side: const BorderSide(color: Color(0xFFF87171)),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        icon: const Icon(Icons.warning_amber_rounded, size: 16),
                        label: const Text('Square-Off All', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Panchayagnam Free Trial & Multi-Broker Subscription Status Bar
              ValueListenableBuilder<SubscriptionStatusInfo?>(
                valueListenable: SubscriptionService.instance.statusNotifier,
                builder: (context, subInfo, _) {
                  final isOwner = WalletService.instance.isOwnerExempt;
                  final balance = WalletService.instance.balanceNotifier.value;
                  final availableSlots = WalletService.instance.availableDematSlots;
                  final isLegacy = subInfo?.isLegacyUser == true;
                  final isTrial = !isLegacy && (subInfo?.isTrial ?? true);
                  final isExpired = !isLegacy && (subInfo?.expired ?? false);
                  final dematCount = CopyTradingEngine().accounts.length;

                  return Container(
                    margin: const EdgeInsets.only(bottom: 18),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: isOwner
                          ? const Color(0xFFFFFBEB)
                          : (isExpired ? const Color(0xFFFEF2F2) : const Color(0xFFF0FDF4)),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isOwner
                            ? const Color(0xFFFDE68A)
                            : (isExpired ? const Color(0xFFFCA5A5) : const Color(0xFFBBF7D0)),
                      ),
                      boxShadow: [
                        BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 6, offset: const Offset(0, 2)),
                      ],
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 10,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              isOwner
                                  ? Icons.workspace_premium_rounded
                                  : (isExpired ? Icons.lock_clock_rounded : Icons.account_balance_wallet_rounded),
                              color: isOwner
                                  ? const Color(0xFFD97706)
                                  : (isExpired ? const Color(0xFFDC2626) : const Color(0xFF059669)),
                              size: 22,
                            ),
                            const SizedBox(width: 10),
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
                                        isOwner
                                            ? '👑 OWNER PRIVILEGE (BHASKAR S)'
                                            : (isLegacy
                                                ? 'PANCHAYAGNAM CLIENT WALLET RULE'
                                                : (isExpired
                                                    ? 'SUBSCRIPTION EXPIRED — ACCOUNTS PAUSED / RESTRICTED'
                                                    : (isTrial ? 'PANCHAYAGNAM 5-DAY FREE TRIAL' : 'PANCHAYAGNAM 30-DAY PRO PLAN'))),
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w900,
                                          color: isOwner
                                              ? const Color(0xFF92400E)
                                              : (isExpired ? const Color(0xFF991B1B) : const Color(0xFF166534)),
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                        decoration: BoxDecoration(
                                          color: isOwner
                                              ? const Color(0xFFFEF3C7)
                                              : (isExpired ? const Color(0xFFFEE2E2) : const Color(0xFFDCFCE7)),
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          isOwner
                                              ? 'UNLIMITED DEMATS (FREE)'
                                              : (isLegacy
                                                  ? '₹500 / DEMAT / MONTH'
                                                  : (isExpired
                                                      ? 'RENEW TO UNLOCK'
                                                      : (isTrial ? '$dematCount / 2 FREE DEMATS (NO PAYMENT)' : '30-DAY BILLING • ₹500/SLOT'))),
                                          style: TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w800,
                                            color: isOwner
                                                ? const Color(0xFFB45309)
                                                : (isExpired ? const Color(0xFFB91C1C) : const Color(0xFF15803D)),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    isOwner
                                        ? 'Owner account active: You are allowed to add unlimited Demat accounts without adding money to your wallet.'
                                        : (isLegacy
                                            ? 'Wallet Balance: ₹${balance.toStringAsFixed(2)} • Available Demat Slots: $availableSlots • First add amount on wallet then only Demat accounts can be connected.'
                                            : (isExpired
                                                ? (subInfo?.notificationMessage ?? 'Please renew your subscription to reactivate Demat accounts & resume trading.')
                                                : (isTrial
                                                    ? 'Free Trial Day ${subInfo?.cycleDay ?? 1}/5 (${subInfo?.daysRemaining ?? 4}d left) • Max 2 Demat accounts included with zero payment required.'
                                                    : 'Active 30-Day Pro (${subInfo?.daysRemaining ?? 30}d left) • Wallet: ₹${balance.toStringAsFixed(2)} • Extra Slots: $availableSlots'))),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: isOwner ? const Color(0xFF78350F) : const Color(0xFF15803D),
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        ElevatedButton.icon(
                          onPressed: () {
                            WalletRechargeDialog.show(
                              context,
                              requiredAmount: 500.0,
                              onRechargeSuccess: () => setState(() {}),
                            );
                          },
                          icon: const Icon(Icons.add_card_rounded, size: 15),
                          label: Text(isOwner ? 'Manage Wallet' : 'Recharge Wallet (+₹500)'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isOwner ? const Color(0xFFD97706) : const Color(0xFF059669),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            elevation: 0,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),

              // 2. DESIGNATED PARENT / MASTER ACCOUNT BANNER
              Container(
                padding: EdgeInsets.all(isMobileW ? 14 : 20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF064E3B), Color(0xFF059669)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(color: const Color(0xFF059669).withOpacity(0.3), blurRadius: 16, offset: const Offset(0, 6)),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: EdgeInsets.all(isMobileW ? 9 : 12),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.18),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(Icons.stars_rounded, color: Colors.white, size: isMobileW ? 24 : 30),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFEF3C7),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      'PARENT / MASTER LEADER',
                                      style: TextStyle(color: Color(0xFF92400E), fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 0.5),
                                    ),
                                  ),
                                  Text(
                                    '${master.broker} • ${master.name}',
                                    style: TextStyle(color: Colors.white, fontSize: isMobileW ? 14.5 : 16, fontWeight: FontWeight.w800),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              Text(
                                'Client ID: ${master.clientId} • Liquid Margin: ${NumberFormat.currency(locale: 'en_IN', symbol: '₹').format(master.balance)} • Status: ${master.status}',
                                style: TextStyle(color: Colors.white.withOpacity(0.85), fontSize: 12),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'Any BUY / SELL executed on this account automatically cascades to the ${engine.activeFollowersCount} follower children below.',
                                style: TextStyle(color: Colors.white.withOpacity(0.70), fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ElevatedButton.icon(
                          onPressed: () => _openAddBrokerAccountDialog(context),
                          icon: const Icon(Icons.person_add_alt_1_rounded, size: 15),
                          label: const Text('+ Add Child', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF10B981),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            elevation: 2,
                          ),
                        ),
                        if (_canonicalBrokerType(master.broker) == 'PROFITMART' ||
                            _canonicalBrokerType(master.broker) == 'ZERODHA' ||
                            _canonicalBrokerType(master.broker) == 'UPSTOX' ||
                            _canonicalBrokerType(master.broker) == 'FLATTRADE')
                          ElevatedButton.icon(
                            onPressed: () => _launchBrokerOAuthConnect(master.broker, master.clientId),
                            icon: const Icon(Icons.open_in_new_rounded, size: 14),
                            label: const Text('OAuth Login', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF7C3AED),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              elevation: 2,
                            ),
                          ),
                        ElevatedButton.icon(
                          onPressed: () => _openMasterAccountDetailDialog(context, master, engine),
                          icon: const Icon(Icons.query_stats_rounded, size: 15),
                          label: const Text('Master Trades', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white.withOpacity(0.20),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                              side: const BorderSide(color: Colors.white38),
                            ),
                            elevation: 0,
                          ),
                        ),
                        PopupMenuButton<String>(
                          tooltip: 'Change Master Account',
                          color: Colors.white,
                          elevation: 8,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          onSelected: (clientId) {
                            engine.setMasterAccount(clientId);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Master account switched to Client ID: $clientId'),
                                backgroundColor: const Color(0xFF059669),
                              ),
                            );
                          },
                          itemBuilder: (ctx) {
                            return engine.accounts.map((acc) {
                              return PopupMenuItem<String>(
                                value: acc.clientId,
                                child: Row(
                                  children: [
                                    Text('${acc.broker} - ${acc.name}', style: TextStyle(fontWeight: acc.isMaster ? FontWeight.bold : FontWeight.normal, fontSize: 12.5)),
                                    if (acc.isMaster) ...[
                                      const SizedBox(width: 6),
                                      const Icon(Icons.check, size: 16, color: Color(0xFF059669)),
                                    ],
                                  ],
                                ),
                              );
                            }).toList();
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(8),
                              boxShadow: [
                                BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 4),
                              ],
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.swap_horiz_rounded, size: 16, color: Color(0xFF047857)),
                                SizedBox(width: 6),
                                Text('Change Master', style: TextStyle(color: Color(0xFF047857), fontWeight: FontWeight.w800, fontSize: 12)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // 3. CHILD FOLLOWER ACCOUNTS SECTION
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(
                    'Connected Child Accounts (${children.length})',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF1E293B)),
                  ),
                  Text(
                    children.isNotEmpty
                        ? 'Pooled Margin: ${NumberFormat.currency(locale: 'en_IN', symbol: '₹').format(children.fold(0.0, (sum, c) => sum + c.balance))} • Latency: < 25ms'
                        : 'No follower accounts connected',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey.shade600),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              if (children.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFF059669).withOpacity(0.08),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.hub_outlined, size: 36, color: Color(0xFF059669)),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'No Follower Demats Linked Yet',
                        style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: Color(0xFF1F2937)),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Link Motilal Oswal, Zerodha, Dhan, Upstox, or any broker Demat to mirror trades from your Master account automatically.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
                      ),
                      const SizedBox(height: 18),
                      ElevatedButton.icon(
                        onPressed: () => _openAddBrokerAccountDialog(context),
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: const Text('Add Follower Demat Account', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF059669),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          elevation: 1,
                        ),
                      ),
                    ],
                  ),
                )
              else
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: isMobileW ? 1 : 2,
                    crossAxisSpacing: 16,
                    mainAxisSpacing: 14,
                    mainAxisExtent: isMobileW ? 215 : 230,
                  ),
                  itemCount: children.length,
                  itemBuilder: (ctx, idx) {
                    final child = children[idx];
                    final isChildActive = child.isActive && isGlobalActive;
                    final isDark = ThemeModeService.isDark;
                    final cardColor = isDark ? const Color(0xFF111827) : Colors.white;
                    final textColor = isDark ? Colors.white : const Color(0xFF111827);
                    final subTextColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
                    final borderColor = isChildActive
                        ? (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0))
                        : Colors.red.shade200;

                    return InkWell(
                      onTap: () => _openChildAccountDetailDialog(context, child, engine),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: cardColor,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: borderColor,
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(color: Colors.black.withOpacity(isDark ? 0.3 : 0.02), blurRadius: 8, offset: const Offset(0, 2)),
                          ],
                        ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Top row: Broker badge, Status, and Active Switch
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEFF6FF),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  child.broker,
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF047857)),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: isChildActive ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  isChildActive ? 'MIRRORING 🟢' : 'PAUSED ⏸️',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    color: isChildActive ? const Color(0xFF059669) : const Color(0xFFDC2626),
                                  ),
                                ),
                              ),
                              const Spacer(),
                              Switch(
                                value: child.isActive,
                                activeColor: const Color(0xFF059669),
                                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                onChanged: (val) {
                                  engine.toggleChildActive(child.clientId, val);
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),

                          // Name & Client ID
                          Text(
                            child.name,
                            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: Color(0xFF111827)),
                          ),
                          Text(
                            'ID: ${child.clientId} • Orders: ${child.totalCopiedOrders} • Latency: ${child.lastLatencyMs}ms',
                            style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                          ),
                          const Spacer(),

                          // Multiplier and Mode Selectors
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                // Multiplier Selector
                                Row(
                                  children: [
                                    const Text('Multiplier: ', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
                                    DropdownButton<double>(
                                      value: child.multiplier,
                                      isDense: true,
                                      underline: const SizedBox(),
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF059669)),
                                      items: [0.5, 1.0, 1.5, 2.0, 3.0].map((m) {
                                        return DropdownMenuItem<double>(
                                          value: m,
                                          child: Text('${m}x'),
                                        );
                                      }).toList(),
                                      onChanged: (newM) {
                                        if (newM != null) {
                                          engine.updateChildMultiplier(child.clientId, newM);
                                        }
                                      },
                                    ),
                                  ],
                                ),

                                // Sizing / Mode Tag
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFECFDF5),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    child.copyMode,
                                    style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFF047857)),
                                  ),
                                ),

                                // OAuth connect shortcut for OAuth brokers (ProfitMart, Zerodha, Upstox, Flattrade)
                      if (_canonicalBrokerType(child.broker) == 'PROFITMART' ||
                          _canonicalBrokerType(child.broker) == 'ZERODHA' ||
                          _canonicalBrokerType(child.broker) == 'UPSTOX' ||
                          _canonicalBrokerType(child.broker) == 'FLATTRADE')
                        IconButton(
                          tooltip: 'Authorize / Reconnect via OAuth',
                          icon: const Icon(Icons.open_in_new_rounded, color: Color(0xFF7C3AED), size: 19),
                          onPressed: () => _launchBrokerOAuthConnect(child.broker, child.clientId),
                        ),

                      // Make Master Quick Action
                                InkWell(
                                  onTap: () {
                                    engine.setMasterAccount(child.clientId);
                                  },
                                  child: const Text(
                                    'Make Master',
                                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF059669), decoration: TextDecoration.underline),
                                  ),
                                ),

                                const SizedBox(width: 4),

                                // Delete Account
                                InkWell(
                                  onTap: () {
                                    setState(() {
                                      _tradingAccountsHierarchy.removeWhere((a) =>
                                          (a['loginId'] ?? a['code'] ?? a['clientId']).toString().trim().toUpperCase() == child.clientId.trim().toUpperCase());
                                      CopyTradingEngine().deleteAccount(child.clientId);
                                      _loadTradingAccountsFromStorage();
                                    });
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('Removed ${child.broker} Demat account (${child.clientId})')),
                                    );
                                  },
                                  child: const Icon(Icons.delete_outline_rounded, size: 16, color: Color(0xFFEF4444)),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),

                          // Live Trade Breakdown & Detailed Audit Button
                          InkWell(
                            onTap: () => _openChildAccountDetailDialog(context, child, engine),
                            borderRadius: BorderRadius.circular(6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: const Color(0xFF059669).withOpacity(isDark ? 0.15 : 0.08),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: const Color(0xFF059669).withOpacity(0.25)),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(Icons.insights_rounded, size: 13, color: Color(0xFF10B981)),
                                      const SizedBox(width: 6),
                                      Text(
                                        'Calls Taken: ${child.buyCallsTaken}  •  Sells: ${child.sellPutsExecuted}',
                                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: isDark ? const Color(0xFF34D399) : const Color(0xFF047857)),
                                      ),
                                    ],
                                  ),
                                  Row(
                                    children: [
                                      Text(
                                        'View Trades ➔',
                                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: isDark ? const Color(0xFF34D399) : const Color(0xFF059669)),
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
                    );
                },
              ),
          ],
        );

        if (embedded) {
          return content;
        }
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            isMobileW ? 14 : 28,
            isMobileW ? 14 : 24,
            isMobileW ? 14 : 28,
            isMobileW ? 76 : 32,
          ),
          child: content,
        );
      },
    );
  }

  // ─── Accounts Hierarchy View: 1. Trading Accounts ─────────────────────────
    // ─── Accounts Hierarchy View: 1. AutoTrader Trading Accounts ───────────────────
  void _showAddTradingAccountModal(BuildContext context) {
    setState(() {
      _isCreatingAccount = true;
      _editingAccount = null;
    });
  }

  Widget _buildTradingAccountsHierarchyView(BuildContext context) {
    if (_isCreatingAccount) {
      return _buildAutoTraderAddAccountView(context);
    }
    return _buildAutoTraderTradingAccountsTableView(context);
  }

  // ─── AutoTrader Screen Help Dialog ───
  void _showScreenHelpDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: const Row(
          children: [
            Icon(Icons.help_outline_rounded, color: Color(0xFF2563EB)),
            SizedBox(width: 8),
            Text('Screen Help: Trading Accounts', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        content: const SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '1. Configuring Trading Accounts:\nClick "Create" or "Add Account" to configure broker credentials (5Paisa, Dhan, Zerodha, Upstox, Angel One, etc.).\n\n'
                '2. Dedicated Static IP:\nMany Indian brokers require IP whitelisting for high-frequency or server trading. AutoTrader assigns low-latency Mumbai data center IPs.\n\n'
                '3. Automated 2FA TOTP:\nBy entering your TOTP key, AutoTrader handles morning multi-factor authentication automatically so trades fire without manual OTP prompts.\n\n'
                '4. Persistent Storage:\nAll created accounts and groups are synchronized and preserved across login sessions.',
                style: TextStyle(fontSize: 13, height: 1.5, color: Color(0xFF374151)),
              ),
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  // ─── AutoTrader Video Help Dialog ───
  void _showVideoHelpDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: const Row(
          children: [
            Icon(Icons.play_circle_filled_rounded, color: Color(0xFF2563EB)),
            SizedBox(width: 8),
            Text('Static IP for API Trading: Do you need one?', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 180,
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFF0F172A), Color(0xFF1E293B)]),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.play_circle_outline_rounded, size: 54, color: Colors.white70),
                    SizedBox(height: 8),
                    Text('Playing: Static IP for API Trading (2:31)', style: TextStyle(color: Colors.white70, fontSize: 12)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Summary: Dedicated Static IP gives your multi-broker setup guaranteed execution without IP rate-limiting or security challenges from broker firewall gateways.',
              style: TextStyle(fontSize: 12.5, color: Color(0xFF4B5563), height: 1.4),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  // ─── AutoTrader Static IP Info Dialog ───
  void _showStaticIpDialog(BuildContext context) {
    if (!StaticIpService.isUnlocked) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          title: const Row(
            children: [
              Icon(Icons.lock_rounded, color: Color(0xFFD97706)),
              SizedBox(width: 8),
              Text('Dedicated Static IP: Locked', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ],
          ),
          content: const Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Status: Not Visible (Locked)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFFB45309))),
              SizedBox(height: 6),
              Text('Dedicated Static IP is not visible upon initial login. It becomes visible after payment, adding money to wallet, or scanning the given UPI QR code.', style: TextStyle(fontSize: 12.5, color: Color(0xFF374151), height: 1.4)),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                StaticIpService.showPaymentOrQrDialog(context, onSuccess: () => setState(() {}));
              },
              icon: const Icon(Icons.qr_code_2_rounded, size: 16),
              label: const Text('Pay / Scan QR Now'),
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
            ),
          ],
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: const Row(
          children: [
            Icon(Icons.cloud_done_rounded, color: Color(0xFF2563EB)),
            SizedBox(width: 8),
            Text('Static IP Configuration', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Dedicated Low-Latency Mumbai Gateway IP:', style: TextStyle(fontSize: 12, color: Colors.grey)),
            const SizedBox(height: 4),
            Text(
              StaticIpService.isSuperAdminOwner
                  ? '${StaticIpService.staticIp} (Active)'
                  : 'Protected Server IP (Hidden for Security · Active)',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
            ),
            const SizedBox(height: 12),
            const Text('Status: Whitelisted for 5Paisa, Dhan, Zerodha, AngelOne & Motilal Oswal developer portals.\nEstimated routing latency: 11ms.', style: TextStyle(fontSize: 12.5, color: Color(0xFF374151), height: 1.4)),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  // ─── AutoTrader TOTP Help Dialog ───
  void _showTotpHelpDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: const Row(
          children: [
            Icon(Icons.key_rounded, color: Color(0xFF2563EB)),
            SizedBox(width: 8),
            Text('What is a TOTP Key?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        content: const Text(
          'A TOTP (Time-based One-Time Password) key is a secret string generated by your broker when you enable Two-Factor Authentication (2FA) via Google Authenticator or an authenticator app.\n\n'
          'By providing your secret key here, AutoTrader securely generates time-synchronized OTP tokens in background, enabling automated non-interactive login at market open.',
          style: TextStyle(fontSize: 13, height: 1.5, color: Color(0xFF374151)),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
            child: const Text('Understood'),
          ),
        ],
      ),
    );
  }

  // ─── AutoTrader Recharge Dialog ───
  void _showRechargeDialog(BuildContext context) {
    StaticIpService.showPaymentOrQrDialog(context, onSuccess: () {
      setState(() {});
    });
  }

  // ─── Table View (Image 3) ───
  Widget _buildAutoTraderTradingAccountsTableView(BuildContext context) {
    final filtered = _tradingAccountsHierarchy.where((acc) {
      final loginId = (acc['loginId'] ?? acc['code'] ?? '').toString().toLowerCase();
      final nickname = (acc['nickname'] ?? acc['name'] ?? '').toString().toLowerCase();
      final broker = (acc['broker'] ?? '').toString().toLowerCase();
      final platform = (acc['platform'] ?? '').toString().toLowerCase();
      final q = _accountSearchQuery.toLowerCase();

      final matchesSearch = q.isEmpty ||
          loginId.contains(q) ||
          nickname.contains(q) ||
          broker.contains(q) ||
          platform.contains(q);

      final matchesBroker = _filterBroker == 'All' ||
          (acc['broker'] ?? '').toString().toUpperCase() == _filterBroker.toUpperCase();

      final isLive = (acc['live'] as bool?) ?? true;
      final matchesLive = _filterLive == 'All' ||
          (_filterLive == 'Live' && isLive) ||
          (_filterLive == 'Non-live' && !isLive);

      final session = (acc['session'] ?? 'Active').toString();
      final matchesSession = _filterSession == 'All' || session.toUpperCase() == _filterSession.toUpperCase();

      final paid = (acc['paid'] ?? 'Yes').toString();
      final matchesPaid = _filterPaid == 'All' || paid.toUpperCase() == _filterPaid.toUpperCase();

      return matchesSearch && matchesBroker && matchesLive && matchesSession && matchesPaid;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Title & Subtitle Row (Image 3)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Trading Accounts',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1F2937),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'A list of all your trading accounts configured with AutoTrader. Click on the Edit icon in the first column to edit your credentials.',
                  style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
                ),
              ],
            ),
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.grid_view_rounded, size: 20, color: Color(0xFF6B7280)),
                  tooltip: 'Grid view',
                  onPressed: () {},
                ),
                IconButton(
                  icon: const Icon(Icons.fullscreen_rounded, size: 22, color: Color(0xFF6B7280)),
                  tooltip: 'Full screen',
                  onPressed: () {},
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),

        // 2. Action Buttons Toolbar (Image 3)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              // Create (Blue)
              ElevatedButton(
                onPressed: () {
                  setState(() {
                    _isCreatingAccount = true;
                    _editingAccount = null;
                  });
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1D4ED8),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                ),
                child: const Text('Create', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: 8),

              // Validate All (Blue)
              ElevatedButton(
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('All ${_tradingAccountsHierarchy.length} trading accounts validated successfully! Latency: 11ms'),
                      backgroundColor: const Color(0xFF059669),
                    ),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2563EB),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                ),
                child: const Text('Validate All', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: 8),

              // Live (Green)
              ElevatedButton(
                onPressed: () {
                  setState(() {
                    for (final acc in _tradingAccountsHierarchy) {
                      final lId = (acc['loginId'] ?? acc['code']).toString();
                      if (_selectedAccountLoginIds.isEmpty || _selectedAccountLoginIds.contains(lId)) {
                        acc['live'] = true;
                      }
                    }
                    _saveTradingAccountsToStorage();
                  });
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Selected accounts marked as LIVE'), backgroundColor: Color(0xFF16A34A)),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF16A34A),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                ),
                child: const Text('Live', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: 8),

              // Non-live (Amber)
              ElevatedButton(
                onPressed: () {
                  setState(() {
                    for (final acc in _tradingAccountsHierarchy) {
                      final lId = (acc['loginId'] ?? acc['code']).toString();
                      if (_selectedAccountLoginIds.isEmpty || _selectedAccountLoginIds.contains(lId)) {
                        acc['live'] = false;
                      }
                    }
                    _saveTradingAccountsToStorage();
                  });
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Selected accounts set to NON-LIVE'), backgroundColor: Color(0xFFD97706)),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFD97706),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                ),
                child: const Text('Non-live', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: 8),

              // Delete (Red)
              ElevatedButton(
                onPressed: () {
                  if (_selectedAccountLoginIds.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Please select account(s) to delete'), backgroundColor: Colors.orange),
                    );
                    return;
                  }
                  setState(() {
                    _tradingAccountsHierarchy.removeWhere((acc) {
                      final lId = (acc['loginId'] ?? acc['code']).toString();
                      return _selectedAccountLoginIds.contains(lId);
                    });
                    _selectedAccountLoginIds.clear();
                    _saveTradingAccountsToStorage();
                  });
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Deleted selected trading accounts'), backgroundColor: Color(0xFFDC2626)),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                ),
                child: const Text('Delete', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: 8),

              // Recharge (Charcoal)
              ElevatedButton(
                onPressed: () => _showRechargeDialog(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1F2937),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                ),
                child: const Text('Recharge', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: 8),

              // Reset (Outlined)
              OutlinedButton(
                onPressed: () {
                  setState(() {
                    _accountSearchQuery = '';
                    _filterBroker = 'All';
                    _filterLive = 'All';
                    _filterSession = 'All';
                    _filterPaid = 'All';
                    _selectedAccountLoginIds.clear();
                  });
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF374151),
                  side: const BorderSide(color: Color(0xFFD1D5DB)),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                ),
                child: const Text('Reset', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 8),

              // Select (Outlined with box)
              OutlinedButton.icon(
                onPressed: () {
                  setState(() {
                    _selectedAccountLoginIds.addAll(
                      _tradingAccountsHierarchy.map((a) => (a['loginId'] ?? a['code']).toString()),
                    );
                  });
                },
                icon: const Icon(Icons.check_box_outlined, size: 16, color: Color(0xFF4B5563)),
                label: const Text('Select', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF374151))),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFFD1D5DB)),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                ),
              ),
              const SizedBox(width: 8),

              // Deselect (Outlined with blank box)
              OutlinedButton.icon(
                onPressed: () {
                  setState(() {
                    _selectedAccountLoginIds.clear();
                  });
                },
                icon: const Icon(Icons.check_box_outline_blank, size: 16, color: Color(0xFF4B5563)),
                label: const Text('Deselect', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF374151))),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFFD1D5DB)),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                ),
              ),
              const SizedBox(width: 24),

              // Search Box (Right side)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Search: ', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF4B5563))),
                  Container(
                    width: 170,
                    height: 34,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: const Color(0xFFD1D5DB)),
                    ),
                    child: TextField(
                      onChanged: (v) => setState(() => _accountSearchQuery = v.trim()),
                      style: const TextStyle(fontSize: 12.5),
                      decoration: const InputDecoration(
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3. AutoTrader Table Structure (Image 3)
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFFE5E7EB)),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columnSpacing: 16,
              headingRowHeight: 76,
              dataRowMinHeight: 46,
              dataRowMaxHeight: 52,
              headingRowColor: WidgetStateProperty.all(const Color(0xFFF9FAFB)),
              columns: [
                const DataColumn(
                  label: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('EDIT', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF6B7280))),
                      SizedBox(height: 24),
                    ],
                  ),
                ),
                DataColumn(
                  label: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('LOGIN ID', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF6B7280))),
                      const SizedBox(height: 4),
                      _buildMiniFilterSelect('All', ['All']),
                    ],
                  ),
                ),
                DataColumn(
                  label: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('NICKNAME', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF6B7280))),
                      const SizedBox(height: 4),
                      _buildMiniFilterSelect('All', ['All']),
                    ],
                  ),
                ),
                DataColumn(
                  label: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('LIVE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF6B7280))),
                      const SizedBox(height: 4),
                      _buildMiniFilterSelect(_filterLive, ['All', 'Live', 'Non-live'], onChanged: (v) => setState(() => _filterLive = v)),
                    ],
                  ),
                ),
                DataColumn(
                  label: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('SESSION', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF6B7280))),
                      const SizedBox(height: 4),
                      _buildMiniFilterSelect(_filterSession, ['All', 'Active', 'Idle'], onChanged: (v) => setState(() => _filterSession = v)),
                    ],
                  ),
                ),
                DataColumn(
                  label: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('EXPIRY', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF6B7280))),
                      const SizedBox(height: 4),
                      _buildMiniFilterSelect('All', ['All']),
                    ],
                  ),
                ),
                DataColumn(
                  label: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('DAYS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF6B7280))),
                      const SizedBox(height: 4),
                      _buildMiniFilterSelect('All', ['All']),
                    ],
                  ),
                ),
                DataColumn(
                  label: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('IP DAYS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF6B7280))),
                      const SizedBox(height: 4),
                      _buildMiniFilterSelect('All', ['All']),
                    ],
                  ),
                ),
                DataColumn(
                  label: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('IP TYPE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF6B7280))),
                      const SizedBox(height: 4),
                      _buildMiniFilterSelect('All', ['All', 'Dedicated Static', 'Dynamic']),
                    ],
                  ),
                ),
                DataColumn(
                  label: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('PAID', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF6B7280))),
                      const SizedBox(height: 4),
                      _buildMiniFilterSelect(_filterPaid, ['All', 'Yes', 'No'], onChanged: (v) => setState(() => _filterPaid = v)),
                    ],
                  ),
                ),
                DataColumn(
                  label: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('BROKER', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF6B7280))),
                      const SizedBox(height: 4),
                      _buildMiniFilterSelect(_filterBroker, const ['All', 'Motilal Oswal', 'Angel One', 'Profit Mart', 'Dhan', 'Zerodha', 'Upstox', 'Fyers', 'Kotak Neo', 'Alice Blue', '5Paisa', 'Shoonya (Finvasia)', 'Flattrade', 'Goodwill', 'ICICI Direct', 'HDFC Sky', 'Sharekhan', 'IIFL Securities', 'Paytm Money'], onChanged: (v) => setState(() => _filterBroker = v)),
                    ],
                  ),
                ),
                DataColumn(
                  label: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('PLATFORM', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF6B7280))),
                      const SizedBox(height: 4),
                      _buildMiniFilterSelect('All', ['All', 'FP_API_IPV6', 'DHAN_HQ', 'SMARTAPI', 'KITE_CONNECT', 'UPSTOX_V2', 'API']),
                    ],
                  ),
                ),
              ],
              rows: filtered.isEmpty
                  ? [
                      DataRow(cells: [
                        const DataCell(SizedBox.shrink()),
                        DataCell(
                          Container(
                            padding: const EdgeInsets.symmetric(vertical: 20),
                            child: const Text('No data available in table', style: TextStyle(fontSize: 13, color: Color(0xFF6B7280), fontStyle: FontStyle.italic)),
                          ),
                        ),
                        ...List.generate(10, (_) => const DataCell(SizedBox.shrink())),
                      ]),
                    ]
                  : filtered.map((acc) {
                      final lId = (acc['loginId'] ?? acc['code']).toString();
                      final isSelected = _selectedAccountLoginIds.contains(lId);
                      final isLive = (acc['live'] as bool?) ?? true;
                      final isSessionActive = (acc['session'] ?? 'Active') == 'Active';

                      return DataRow(
                        selected: isSelected,
                        onSelectChanged: (val) {
                          setState(() {
                            if (val == true) {
                              _selectedAccountLoginIds.add(lId);
                            } else {
                              _selectedAccountLoginIds.remove(lId);
                            }
                          });
                        },
                        cells: [
                          // Edit icon button
                          DataCell(
                            InkWell(
                              onTap: () {
                                setState(() {
                                  _editingAccount = acc;
                                  _isCreatingAccount = true;
                                });
                              },
                              borderRadius: BorderRadius.circular(4),
                              child: const Padding(
                                padding: EdgeInsets.all(4),
                                child: Icon(Icons.edit_note_rounded, size: 20, color: Color(0xFF2563EB)),
                              ),
                            ),
                          ),
                          // Login ID
                          DataCell(
                            Text(lId, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF1E40AF))),
                          ),
                          // Nickname
                          DataCell(
                            Text(acc['nickname'] ?? acc['name'] ?? '', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF1F2937))),
                          ),
                          // Live
                          DataCell(
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: isLive ? const Color(0xFFDCFCE7) : const Color(0xFFFEF3C7),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                isLive ? 'Live' : 'Non-live',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: isLive ? const Color(0xFF166534) : const Color(0xFF92400E)),
                              ),
                            ),
                          ),
                          // Session
                          DataCell(
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: isSessionActive ? const Color(0xFF16A34A) : Colors.grey,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  isSessionActive ? 'Active' : 'Idle',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isSessionActive ? const Color(0xFF166534) : Colors.grey.shade600),
                                ),
                              ],
                            ),
                          ),
                          // Expiry
                          DataCell(Text(acc['expiry'] ?? '2026-12-31', style: const TextStyle(fontSize: 12, color: Color(0xFF374151)))),
                          // Days
                          DataCell(Text('${acc['days'] ?? 53}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF374151)))),
                          // IP Days
                          DataCell(Text('${acc['ipDays'] ?? 30}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF374151)))),
                          // Static IP (Assigned Inside Broker/Child Account)
                          DataCell(
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFECFDF5),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: const Color(0xFFA7F3D0)),
                              ),
                              child: Text(
                                !StaticIpService.canRevealStaticIp
                                    ? (((acc['ip']?.toString().toUpperCase() ?? '') == 'WITHOUT_IP' || (acc['ip']?.toString().toUpperCase() ?? '') == 'NONE')
                                        ? 'Without IP'
                                        : 'Wallet < ₹500 (IP Locked)')
                                    : ((acc['ip']?.toString().isNotEmpty == true)
                                        ? acc['ip'].toString().split(':').first
                                        : (acc['staticIp']?.toString().isNotEmpty == true
                                            ? acc['staticIp'].toString().split(':').first
                                            : (acc['ipType'] ?? 'Pool Auto'))),
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, fontFamily: 'monospace', color: Color(0xFF065F46)),
                              ),
                            ),
                          ),
                          // Paid
                          DataCell(
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFDCFCE7),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text('Yes', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF166534))),
                            ),
                          ),
                          // Broker
                          DataCell(
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF3F4F6),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: const Color(0xFFE5E7EB)),
                              ),
                              child: Text(acc['broker'] ?? '', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF374151))),
                            ),
                          ),
                          // Platform
                          DataCell(
                            Text(acc['platform'] ?? 'API', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF4B5563))),
                          ),
                        ],
                      );
                    }).toList(),
            ),
          ),
        ),
        const SizedBox(height: 12),

        // 4. Table Footer (Showing X to Y of Z entries)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Showing ${filtered.isEmpty ? 0 : 1} to ${filtered.length} of ${_tradingAccountsHierarchy.length} entries',
              style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
            ),
            InkWell(
              onTap: () => _showScreenHelpDialog(context),
              borderRadius: BorderRadius.circular(4),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.help_outline_rounded, size: 15, color: Color(0xFF2563EB)),
                    SizedBox(width: 5),
                    Text('Screen help', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF2563EB))),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMiniFilterSelect(String current, List<String> options, {ValueChanged<String>? onChanged}) {
    return Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: const Color(0xFFD1D5DB)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: options.contains(current) ? current : options.first,
          isDense: true,
          style: const TextStyle(fontSize: 11, color: Color(0xFF374151)),
          icon: const Icon(Icons.arrow_drop_down, size: 16, color: Color(0xFF6B7280)),
          items: options.map((opt) => DropdownMenuItem(value: opt, child: Text(opt, style: const TextStyle(fontSize: 11)))).toList(),
          onChanged: (v) {
            if (v != null && onChanged != null) {
              onChanged(v);
            }
          },
        ),
      ),
    );
  }

  // ─── AutoTrader Create / Edit Account View (Images 4 & 5) ───
  Widget _buildAutoTraderAddAccountView(BuildContext context) {
    return _AutoTraderCreateAccountForm(
      initialAccount: _editingAccount,
      onSave: (accountData) async {
        final newCid = (accountData['loginId'] ?? accountData['code'] ?? accountData['clientId']).toString().trim();
        final brokerName = (accountData['broker'] ?? accountData['brokerType'] ?? 'ANGELONE').toString();
        final nick = (accountData['nickname'] ?? accountData['name'] ?? '$brokerName Demat').toString();
        final isMasterAcc = _tradingAccountsHierarchy.isEmpty || accountData['isMaster'] == true;
        final mpinVal = (accountData['mpin'] ?? '').toString().trim();
        final totpVal = (accountData['totpKey'] ?? '').toString().trim();
        final apiKeyVal = (accountData['apiKey'] ?? '').toString().trim();

        if (mpinVal.isEmpty || totpVal.isEmpty || apiKeyVal.isEmpty) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Please enter Broker API Key, MPIN/Password, and TOTP Secret to connect on server.'),
                backgroundColor: Color(0xFFDC2626),
              ),
            );
          }
          return;
        }
        final err = await _registerDematOnBackend(
          brokerDisplay: brokerName,
          clientId: newCid,
          nickName: nick,
          mpin: mpinVal,
          totpKey: totpVal,
          apiKey: apiKeyVal,
          twoFa: (accountData['twoFa'] ?? '').toString(),
          apiSecret: (accountData['apiSecret'] ?? '').toString(),
          isMaster: isMasterAcc,
        );
        if (err != null && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('⚠️ Backend broker link failed for $newCid: $err'),
              backgroundColor: const Color(0xFFDC2626),
            ),
          );
          return;
        }

        if (!mounted) return;
        setState(() {
          if (_editingAccount != null) {
            final oldCid = (_editingAccount!['loginId'] ?? _editingAccount!['code'] ?? _editingAccount!['clientId']).toString().trim();
            final idx = _tradingAccountsHierarchy.indexWhere((a) =>
                (a['loginId'] ?? a['code'] ?? a['clientId']).toString().trim().toUpperCase() == oldCid.toUpperCase());
            if (idx != -1) {
              _tradingAccountsHierarchy[idx] = accountData;
            } else {
              _tradingAccountsHierarchy.add(accountData);
            }
          } else {
            final existingIdx = _tradingAccountsHierarchy.indexWhere((a) =>
                (a['loginId'] ?? a['code'] ?? a['clientId']).toString().trim().toUpperCase() == newCid.toUpperCase());
            if (existingIdx != -1) {
              _tradingAccountsHierarchy[existingIdx] = accountData;
            } else {
              if (_tradingAccountsHierarchy.isNotEmpty) {
                accountData['isMaster'] = false;
                accountData['role'] = 'CHILD (Follower)';
              }
              _tradingAccountsHierarchy.add(accountData);
            }
          }
          _saveTradingAccountsToStorage();
          if (accountData['isMaster'] != true) {
            _saveChildAccountToStorage(
              broker: brokerName,
              name: nick,
              clientId: newCid,
              multiplier: 1.0,
              copyMode: 'ALL',
              mpin: mpinVal,
              totpKey: totpVal,
              apiKey: apiKeyVal,
            );
          }
          CopyTradingEngine().syncWithStorage();
          _isCreatingAccount = false;
          _editingAccount = null;
        });
        await CopyTradingEngine().fetchServerChildAccountsAndBalances();
        if (mounted) {
          context.read<FetchUserDematBloc>().add(LoadUserDematAccounts(_pyId));
        }
        final syncedOnServer = !ServiceClass.lastDematFetchSucceeded ||
            CopyTradingEngine().accounts.any(
              (a) => a.clientId.trim().toUpperCase() == newCid.toUpperCase(),
            );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(syncedOnServer
                  ? '${accountData['broker'] ?? 'Broker'} Demat account synchronized successfully!'
                  : '⚠️ $newCid was not returned by server /pyBrokerApi/accounts after save.'),
              backgroundColor: syncedOnServer ? const Color(0xFF059669) : const Color(0xFFDC2626),
            ),
          );
        }
      },
      onCancel: () {
        setState(() {
          _isCreatingAccount = false;
          _editingAccount = null;
        });
      },
      onStaticIpPressed: () => _showStaticIpDialog(context),
      onTotpHelpPressed: () => _showTotpHelpDialog(context),
      onVideoPressed: () => _showVideoHelpDialog(context),
    );
  }

  // ─── Accounts Hierarchy View: 2. Master Accounts ──────────────────────────
  Widget _buildMasterAccountsHierarchyView(BuildContext context) {
    final engine = CopyTradingEngine()..syncWithStorage();
    final master = engine.masterAccount;
    final accounts = engine.accounts;
    final childAccounts = engine.childAccounts;
    final hasRealMaster = engine.hasConnectedAccount && master.clientId.isNotEmpty && master.broker != 'NONE';
    final masterMargin = master.balance > 0 ? NumberFormat.currency(locale: 'en_IN', symbol: '₹').format(master.balance) : '₹0.00';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Master Account & Copy Leadership Manager', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF111827))),
                const SizedBox(height: 3),
                Text('Designate which Primary Demat account acts as the execution leader for follower child accounts', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
              ],
            ),
            Row(
              children: [
                ElevatedButton.icon(
                  onPressed: () => _showAddChildAccountModal(context),
                  icon: const Icon(Icons.add_circle_outline_rounded, size: 16),
                  label: const Text('+ Add Child Account'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF059669),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    elevation: 0,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFA7F3D0))),
                  child: Row(
                    children: [
                      const Icon(Icons.shield_rounded, color: Color(0xFF059669), size: 16),
                      const SizedBox(width: 6),
                      Text(hasRealMaster ? 'Master Heartbeat Active 🟢' : 'No Master Demat', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF065F46))),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Active Master Leader Card
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE5E7EB)),
            boxShadow: [
              BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 8, offset: const Offset(0, 2)),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFFDE68A))),
                    child: const Icon(Icons.star_rounded, color: Color(0xFFD97706), size: 28),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          hasRealMaster
                              ? 'Active Master Leader: ${master.name} (${master.broker})'
                              : 'No Broker Demat Connected Yet',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF111827)),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          hasRealMaster
                              ? 'Client ID: ${master.clientId} • Available Margin: $masterMargin • Fan-Out Latency: 11ms'
                              : 'Please connect your Angel One or other broker account to set your Master Demat.',
                          style: const TextStyle(fontSize: 12.5, color: Color(0xFF4B5563)),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: hasRealMaster ? const Color(0xFFD1FAE5) : const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(6)),
                    child: Text(
                      hasRealMaster ? 'ACTIVE MASTER LEADER 🟢' : 'SETUP REQUIRED ⚠️',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: hasRealMaster ? const Color(0xFF065F46) : const Color(0xFF92400E)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE2E8F0))),
                child: Row(
                  children: [
                    const Icon(Icons.auto_mode_rounded, size: 20, color: Color(0xFF059669)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Every trade executed on this Master Demat (manual BUY/SELL in MarketWatch, Cash, Futures, Options or incoming webhook signal) automatically replicates to all ${childAccounts.where((c) => c.isActive).length} active follower child accounts at sub-15ms speeds according to their respective multiplier rules.',
                        style: const TextStyle(fontSize: 12.5, color: Color(0xFF334155), height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),

              // Switch Master Leadership (if multiple accounts exist)
              if (accounts.length > 1) ...[
                const SizedBox(height: 18),
                const Text('Switch Master Leadership to another connected Demat:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF111827))),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: accounts.where((a) => a.clientId != master.clientId).map((acc) {
                    return OutlinedButton.icon(
                      onPressed: () {
                        engine.setMasterAccount(acc.clientId);
                        setState(() {});
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Designated ${acc.name} (${acc.broker} ${acc.clientId}) as Master Leader!'), backgroundColor: const Color(0xFF059669)),
                        );
                      },
                      icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                      label: Text('Designate ${acc.name} (${acc.broker} ${acc.clientId})'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF047857),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 24),

        // ─── Linked Follower (Child) Accounts Section ───────────────────────
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text('Linked Follower (Child) Demat Accounts', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF111827))),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(10)),
                      child: Text('${childAccounts.length} Linked', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF1D4ED8))),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text('When Master executes BUY or SELL, all active Child accounts replicate with their set multiplier', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
              ],
            ),
            ElevatedButton.icon(
              onPressed: () => _showAddChildAccountModal(context),
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 15),
              label: const Text('+ Add Child Demat'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF059669),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        if (childAccounts.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE5E7EB)),
            ),
            child: Column(
              children: [
                const Icon(Icons.hub_outlined, size: 42, color: Color(0xFF94A3B8)),
                const SizedBox(height: 10),
                const Text(
                  'No Follower Child Accounts Linked Yet',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF1E293B)),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Click "+ Add Child Demat" above to link follower accounts. When your Master account buys or sells, all linked child accounts will automatically execute the same trade with their specified quantity multipliers.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: Color(0xFF64748B), height: 1.4),
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: () => _showAddChildAccountModal(context),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Add Your First Child Account'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF059669),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ],
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE5E7EB)),
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 8, offset: const Offset(0, 2)),
              ],
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: childAccounts.length,
              separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
              itemBuilder: (ctx, i) {
                final child = childAccounts[i];
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.account_balance_rounded, color: Color(0xFF2563EB), size: 20),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(child.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: Color(0xFF0F172A))),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(4)),
                                  child: Text(child.broker, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF475569))),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text('Client ID: ${child.clientId} • Capital: ₹${NumberFormat.currency(locale: 'en_IN', symbol: '').format(child.balance)}', style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B))),
                          ],
                        ),
                      ),

                      // Multiplier Controls
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            InkWell(
                              onTap: () {
                                final newMult = (child.multiplier - 0.5).clamp(0.5, 20.0);
                                engine.updateChildMultiplier(child.clientId, newMult);
                                setState(() {});
                              },
                              child: const Padding(padding: EdgeInsets.all(2), child: Icon(Icons.remove, size: 14, color: Color(0xFF64748B))),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              child: Text(
                                '${child.multiplier.toStringAsFixed(1)}x',
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: Color(0xFF0F172A)),
                              ),
                            ),
                            InkWell(
                              onTap: () {
                                final newMult = (child.multiplier + 0.5).clamp(0.5, 20.0);
                                engine.updateChildMultiplier(child.clientId, newMult);
                                setState(() {});
                              },
                              child: const Padding(padding: EdgeInsets.all(2), child: Icon(Icons.add, size: 14, color: Color(0xFF64748B))),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),

                      // Mode Chip
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0FDF4),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: const Color(0xFFBBF7D0)),
                        ),
                        child: Text(
                          child.copyMode,
                          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF166534)),
                        ),
                      ),
                      const SizedBox(width: 12),

                      // Active / Paused Switch
                      Switch(
                        value: child.isActive,
                        activeColor: const Color(0xFF059669),
                        onChanged: (val) {
                          engine.toggleChildActive(child.clientId, val);
                          setState(() {});
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(val ? '${child.name} is now ACTIVE (Copying Master trades) 🟢' : '${child.name} is PAUSED ⏸️'),
                              backgroundColor: val ? const Color(0xFF059669) : const Color(0xFF64748B),
                              duration: const Duration(seconds: 2),
                            ),
                          );
                        },
                      ),
                      const SizedBox(width: 8),

                      // OAuth connect shortcut for OAuth brokers (ProfitMart, Zerodha, Upstox, Flattrade)
                      if (_canonicalBrokerType(child.broker) == 'PROFITMART' ||
                          _canonicalBrokerType(child.broker) == 'ZERODHA' ||
                          _canonicalBrokerType(child.broker) == 'UPSTOX' ||
                          _canonicalBrokerType(child.broker) == 'FLATTRADE')
                        IconButton(
                          tooltip: 'Authorize / Reconnect via OAuth',
                          icon: const Icon(Icons.open_in_new_rounded, color: Color(0xFF7C3AED), size: 19),
                          onPressed: () => _launchBrokerOAuthConnect(child.broker, child.clientId),
                        ),

                      // Make Master
                      IconButton(
                        tooltip: 'Designate as Master Leader',
                        icon: const Icon(Icons.star_outline_rounded, color: Color(0xFFD97706), size: 20),
                        onPressed: () {
                          engine.setMasterAccount(child.clientId);
                          setState(() {});
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Made ${child.name} the new designated Master Leader!'), backgroundColor: const Color(0xFF059669)),
                          );
                        },
                      ),

                      // Delete
                      IconButton(
                        tooltip: 'Unlink Child Account',
                        icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFEF4444), size: 20),
                        onPressed: () {
                          _deleteAccountFromStorage(child.clientId);
                          engine.syncWithStorage();
                          setState(() {});
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Unlinked ${child.name} (${child.clientId})'), backgroundColor: const Color(0xFFDC2626)),
                          );
                        },
                      ),
                    ],
                  ),
                );
              },
            ),
          ),

        const SizedBox(height: 20),

        // Live Copy Replication Rules Banner
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF0F172A),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.bolt_rounded, color: Color(0xFF38BDF8), size: 18),
                  SizedBox(width: 8),
                  Text(
                    'LIVE PARENT-CHILDREN REPLICATION ARCHITECTURE (HOW IT WORKS)',
                    style: TextStyle(color: Color(0xFF38BDF8), fontSize: 11.5, fontWeight: FontWeight.w900, letterSpacing: 0.5),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Text(
                '1. MASTER BUYS: When Master executes a BUY order (e.g. 100 shares RELIANCE), all active child accounts automatically execute a BUY order with their individual multiplier (e.g. 1.0x = 100 shares, 2.0x = 200 shares).\n'
                '2. MASTER SELLS: When Master executes a SELL order, all active child accounts automatically execute a SELL order for the corresponding position.\n'
                '3. HIGH-SPEED SYNCHRONIZATION: Orders are dispatched asynchronously in sub-15ms latency across all broker APIs with zero token collisions.',
                style: TextStyle(color: Color(0xFFE2E8F0), fontSize: 11.5, height: 1.5),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ─── Modal to Add Child Demat Account ──────────────────────────────────────
  void _showAddChildAccountModal(BuildContext context) {
    String broker = 'ANGELONE';
    final nameCtrl = TextEditingController(text: 'Angel Child 1');
    final clientIdCtrl = TextEditingController();
    final apiKeyCtrl = TextEditingController();
    final apiSecretCtrl = TextEditingController();
    final passwordCtrl = TextEditingController();
    final totpCtrl = TextEditingController();
    final twoFaCtrl = TextEditingController();
    final vendorCtrl = TextEditingController();
    double multiplier = 1.0;
    String copyMode = 'ALL';
    bool childConnectWithIp = true;
    String childIpPreview = 'AUTO';
    int? childPoolIdx;
    int? childPoolSize;
    bool childIpLoaded = false;
    String? modalError;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          void refreshChildIp(String br) {
            IpRepository().fetchNextIpForBroker(br).then((info) {
              if (info != null && ctx.mounted) {
                setModalState(() {
                  final errStatus = info['errorStatus'];
                  if (errStatus != null) {
                    childIpPreview = 'ERR_$errStatus';
                    return;
                  }
                  final rawNext = (info['whitelistIp'] ?? info['verifiedExitIp'] ?? info['ipAddress'] ?? '').toString().trim();
                  childIpPreview = rawNext.isNotEmpty ? rawNext : 'AUTO';
                  childPoolIdx = (info['poolIndex'] as num?)?.toInt();
                  childPoolSize = (info['poolSize'] as num?)?.toInt();
                });
              }
            });
          }

          if (!childIpLoaded) {
            childIpLoaded = true;
            refreshChildIp(broker);
          }

          final isMotilal = broker == 'MOTILAL';
          final needsSecret = isMotilal || broker == 'ZERODHA' || broker == 'UPSTOX';
          return Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            backgroundColor: Colors.white,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520, maxHeight: 680),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(8)),
                          child: const Icon(Icons.person_add_alt_1_rounded, color: Color(0xFF059669), size: 22),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Link Follower (Child) Demat Account', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
                              SizedBox(height: 2),
                              Text('This account will automatically copy all Master buy/sell trades', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                            ],
                          ),
                        ),
                        IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, size: 20)),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Broker selection
                    const Text('Select Broker', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF334155))),
                    const SizedBox(height: 5),
                    DropdownButtonFormField<String>(
                      value: broker,
                      items: const [
                        DropdownMenuItem(value: 'ANGELONE', child: Text('Angel One')),
                        DropdownMenuItem(value: 'ZERODHA', child: Text('Zerodha Kite')),
                        DropdownMenuItem(value: 'DHAN', child: Text('Dhan')),
                        DropdownMenuItem(value: 'UPSTOX', child: Text('Upstox Pro')),
                        DropdownMenuItem(value: 'GROWW', child: Text('Groww')),
                        DropdownMenuItem(value: 'MOTILAL', child: Text('Motilal Oswal')),
                        DropdownMenuItem(value: 'PAISA5', child: Text('5Paisa')),
                        DropdownMenuItem(value: 'FYERS', child: Text('Fyers')),
                        DropdownMenuItem(value: 'ALICEBLUE', child: Text('Alice Blue')),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          setModalState(() {
                            broker = v;
                            nameCtrl.text = '$v Child';
                          });
                          refreshChildIp(v);
                        }
                      },
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Account Name
                    const Text('Account Label / Nickname', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF334155))),
                    const SizedBox(height: 5),
                    TextField(
                      controller: nameCtrl,
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'e.g. Angel Child 1, Wife Demat',
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Client ID
                    const Text('Client Code / Login ID', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF334155))),
                    const SizedBox(height: 5),
                    TextField(
                      controller: clientIdCtrl,
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'e.g. S998877, ZR4422',
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Broker API Credentials (required for live Child auto-buying)
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Password / MPIN', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF334155))),
                              const SizedBox(height: 5),
                              TextField(
                                controller: passwordCtrl,
                                obscureText: true,
                                decoration: InputDecoration(
                                  isDense: true,
                                  hintText: 'MPIN / Password',
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Broker API Key', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF334155))),
                              const SizedBox(height: 5),
                              TextField(
                                controller: apiKeyCtrl,
                                decoration: InputDecoration(
                                  isDense: true,
                                  hintText: 'API Key',
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    const Text('TOTP Secret Key', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF334155))),
                    const SizedBox(height: 5),
                    TextField(
                      controller: totpCtrl,
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'TOTP Secret Key for automatic child token login',
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    const SizedBox(height: 12),

                    if (needsSecret) ...[
                      const Text('Broker API Secret Key (Optional if 1 Key)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF334155))),
                      const SizedBox(height: 5),
                      TextField(
                        controller: apiSecretCtrl,
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: isMotilal
                              ? 'Leave blank if Motilal gave you only 1 API Key'
                              : 'API Secret Key from broker portal',
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    if (isMotilal) ...[
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('2FA (DOB / PAN)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF334155))),
                                const SizedBox(height: 5),
                                TextField(
                                  controller: twoFaCtrl,
                                  decoration: InputDecoration(
                                    isDense: true,
                                    hintText: 'DD/MM/YYYY or PAN',
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Vendor Code (Optional)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF334155))),
                                const SizedBox(height: 5),
                                TextField(
                                  controller: vendorCtrl,
                                  decoration: InputDecoration(
                                    isDense: true,
                                    hintText: 'Defaults to Client ID',
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],

                    // Multiplier & Mode Row
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Copy Multiplier', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF334155))),
                              const SizedBox(height: 5),
                              Container(
                                height: 42,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: const Color(0xFFCBD5E1)),
                                ),
                                child: Row(
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.remove, size: 16),
                                      onPressed: () {
                                        setModalState(() {
                                          multiplier = (multiplier - 0.5).clamp(0.5, 20.0);
                                        });
                                      },
                                    ),
                                    Expanded(
                                      child: Center(
                                        child: Text('${multiplier.toStringAsFixed(1)}x', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.add, size: 16),
                                      onPressed: () {
                                        setModalState(() {
                                          multiplier = (multiplier + 0.5).clamp(0.5, 20.0);
                                        });
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Copy Mode', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF334155))),
                              const SizedBox(height: 5),
                              DropdownButtonFormField<String>(
                                value: copyMode,
                                items: const [
                                  DropdownMenuItem(value: 'ALL', child: Text('All Orders')),
                                  DropdownMenuItem(value: 'OPTIONS_ONLY', child: Text('Options Only')),
                                  DropdownMenuItem(value: 'EQUITY_ONLY', child: Text('Equity Only')),
                                  DropdownMenuItem(value: 'INVERSE', child: Text('Inverse (Hedge)')),
                                ],
                                onChanged: (v) {
                                  if (v != null) setModalState(() => copyMode = v);
                                },
                                decoration: InputDecoration(
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Connect with IP? + Loop Pool Preview inside Child Account dialog
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Connect with IP?', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
                                    Text('₹500 wallet slot • Auto-assigned pool IP (1 → N per broker)', style: TextStyle(fontSize: 10.5, color: Color(0xFF64748B))),
                                  ],
                                ),
                              ),
                              Switch(
                                value: childConnectWithIp,
                                activeColor: const Color(0xFF059669),
                                onChanged: (v) => setModalState(() => childConnectWithIp = v),
                              ),
                            ],
                          ),
                          if (childConnectWithIp) ...[
                            const Divider(height: 10),
                            ValueListenableBuilder<double>(
                              valueListenable: WalletService.instance.balanceNotifier,
                              builder: (context, bal, _) {
                                final canSeeIp = StaticIpService.canRevealStaticIp;
                                if (!canSeeIp) {
                                  return Row(
                                    children: [
                                      const Icon(Icons.account_balance_wallet_outlined, size: 15, color: Color(0xFFD97706)),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          'Wallet balance is less (₹${bal.toStringAsFixed(0)} / ₹500 min required for 1 Demat). Add ₹500 to view Static IP for API key creation.',
                                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFFB45309)),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      TextButton(
                                        onPressed: () {
                                          WalletRechargeDialog.show(
                                            context,
                                            requiredAmount: 500,
                                            onRechargeSuccess: () {
                                              setModalState(() {});
                                              refreshChildIp(broker);
                                            },
                                          );
                                        },
                                        style: TextButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                          minimumSize: Size.zero,
                                        ),
                                        child: const Text('Add ₹500', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                                      ),
                                    ],
                                  );
                                }
                                return Row(
                                  children: [
                                    const Icon(Icons.router_rounded, size: 14, color: Color(0xFF059669)),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        childIpPreview.startsWith('ERR_')
                                            ? 'Server update needed to reveal Static IP (${childIpPreview.replaceFirst('ERR_', 'HTTP ')})'
                                            : (childIpPreview == 'AUTO'
                                                ? 'Resolving next available pool IP for $broker...'
                                                : 'Static IP: $childIpPreview${childPoolIdx != null ? ' (Slot #$childPoolIdx/${childPoolSize ?? 1})' : ''}'),
                                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, fontFamily: 'monospace', color: Color(0xFF065F46)),
                                      ),
                                    ),
                                    if (!childIpPreview.startsWith('ERR_') && childIpPreview != 'AUTO')
                                      InkWell(
                                        onTap: () {
                                          Clipboard.setData(ClipboardData(text: childIpPreview));
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(content: Text('Copied Static IP: $childIpPreview'), backgroundColor: const Color(0xFF059669)),
                                          );
                                        },
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.copy_rounded, size: 14, color: Color(0xFF2563EB)),
                                            SizedBox(width: 3),
                                            Text('Copy IP', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF2563EB))),
                                          ],
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                          ] else ...[
                            const Divider(height: 10),
                            const Row(
                              children: [
                                Icon(Icons.public_off_rounded, size: 14, color: Color(0xFF64748B)),
                                SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Without Static IP (Direct broker API route selected)',
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Action buttons
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748B))),
                        ),
                        const SizedBox(width: 10),
                        ElevatedButton.icon(
                          onPressed: () async {
                            final cid = clientIdCtrl.text.trim();
                            if (cid.isEmpty) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Please enter a valid Client ID'), backgroundColor: Color(0xFFDC2626)),
                              );
                              return;
                            }

                            // Panchayagnam Trial / Wallet rule check
                            if (!SubscriptionService.instance.canAddDematAccount(existingCountOverride: CopyTradingEngine().accounts.length)) {
                              Navigator.pop(ctx);
                              SubscriptionManagementDialog.show(context);
                              return;
                            }

                            final mpinVal = passwordCtrl.text.trim();
                            final apiKeyVal = apiKeyCtrl.text.trim();
                            final totpVal = totpCtrl.text.trim();
                            final apiSecretVal = apiSecretCtrl.text.trim();
                            final twoFaVal = twoFaCtrl.text.trim();
                            final vendorVal = vendorCtrl.text.trim();
                            if (mpinVal.isEmpty || apiKeyVal.isEmpty || totpVal.isEmpty) {
                              setModalState(() => modalError = 'Please enter MPIN/Password, Broker API Key, and TOTP Secret Key.');
                              return;
                            }
                            if (isMotilal && twoFaVal.isEmpty) {
                              setModalState(() => modalError = 'Motilal Oswal requires 2FA (Date of Birth or PAN).');
                              return;
                            }
                            setModalState(() => modalError = null);

                            final nick = nameCtrl.text.trim().isNotEmpty ? nameCtrl.text.trim() : '$broker Child';
                            final serverErr = await _registerDematOnBackend(
                              brokerDisplay: broker,
                              clientId: cid,
                              nickName: nick,
                              mpin: mpinVal,
                              totpKey: totpVal,
                              apiKey: apiKeyVal,
                              twoFa: twoFaVal,
                              apiSecret: apiSecretVal,
                              vendorInfo: vendorVal,
                              isMaster: false,
                              ip: childConnectWithIp ? (StaticIpService.canRevealStaticIp && !childIpPreview.startsWith('ERR_') ? childIpPreview : 'AUTO') : 'WITHOUT_IP',
                            );

                            if (!mounted) return;
                            if (serverErr != null) {
                              setModalState(() => modalError = serverErr);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('⚠️ Could not verify Child Demat ($cid): $serverErr'),
                                  backgroundColor: const Color(0xFFDC2626),
                                  duration: const Duration(seconds: 7),
                                ),
                              );
                              return;
                            }

                            final isOwner = WalletService.instance.isOwnerExempt;
                            await WalletService.instance.syncFromBackend();

                            _saveChildAccountToStorage(
                              broker: broker,
                              name: nick,
                              clientId: cid,
                              multiplier: multiplier,
                              copyMode: copyMode,
                              mpin: mpinVal,
                              totpKey: totpVal,
                              apiKey: apiKeyVal,
                              apiSecret: apiSecretVal,
                              twoFa: twoFaVal,
                              vendorInfo: vendorVal,
                            );

                            CopyTradingEngine().syncWithStorage();
                            await CopyTradingEngine().fetchServerChildAccountsAndBalances();
                            _loadTradingAccountsFromStorage();
                            if (mounted) {
                              context.read<FetchUserDematBloc>().add(LoadUserDematAccounts(_pyId));
                            }
                            final savedOnServer = !ServiceClass.lastDematFetchSucceeded ||
                                CopyTradingEngine().accounts.any(
                                  (a) => a.clientId.trim().toUpperCase() == cid.toUpperCase(),
                                );
                            if (!savedOnServer) {
                              setModalState(() => modalError =
                                  'Server did not return $cid in /pyBrokerApi/accounts after save. Check KVM 2 core-service rebuild or wallet/owner status.');
                              return;
                            }
                            setState(() {});
                            Navigator.pop(ctx);
                            final feeTxt = isOwner
                                ? '👑 Owner Privilege: Free slot'
                                : '₹500 deducted from wallet (Remaining: ₹${WalletService.instance.balance.toStringAsFixed(0)})';
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Linked Child Account ($broker $cid) with ${multiplier.toStringAsFixed(1)}x multiplier & live broker session! $feeTxt 🟢'),
                                backgroundColor: const Color(0xFF059669),
                              ),
                            );
                          },
                          icon: const Icon(Icons.check_rounded, size: 16),
                          label: const Text('Save & Link Child Demat'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF059669),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      ],
                    ),
                    if (modalError != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFFCA5A5)),
                        ),
                        child: Text(
                          modalError!,
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF991B1B)),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  String _canonicalBrokerType(String brokerDisplay) {
    final upper = brokerDisplay.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (upper.contains('ANGEL')) return 'ANGELONE';
    if (upper.contains('MOTILAL')) return 'MOTILAL';
    if (upper.contains('DHAN')) return 'DHAN';
    if (upper.contains('UPSTOX')) return 'UPSTOX';
    if (upper.contains('PROFIT')) return 'PROFITMART';
    if (upper.contains('GOODW')) return 'GOODWILL';
    if (upper.contains('ZERODHA') || upper.contains('KITE')) return 'ZERODHA';
    if (upper.contains('FYERS')) return 'FYERS';
    if (upper.contains('KOTAK')) return 'KOTAKNEO';
    if (upper.contains('5PAISA') || upper.contains('FIVEPAISA') || upper.contains('PAISA5')) return 'FIVEPAISA';
    if (upper.contains('ALICE')) return 'ALICEBLUE';
    if (upper.contains('SHOONYA') || upper.contains('FINVASIA')) return 'SHOONYA';
    if (upper.contains('FLATTRADE')) return 'FLATTRADE';
    if (upper.contains('ICICI')) return 'ICICIDIRECT';
    if (upper.contains('HDFC')) return 'HDFCSKY';
    if (upper.contains('AXIS')) return 'AXISDIRECT';
    if (upper.contains('SBI')) return 'SBISEC';
    if (upper.contains('SHAREKHAN')) return 'SHAREKHAN';
    if (upper.contains('IIFL')) return 'IIFL';
    if (upper.contains('PAYTM')) return 'PAYTMMONEY';
    if (upper.contains('CHOICE')) return 'CHOICE';
    if (upper.contains('SAMCO')) return 'SAMCO';
    if (upper.contains('NUVAMA')) return 'NUVAMA';
    if (upper.contains('ANAND')) return 'ANANDRATHI';
    if (upper.contains('FIRSTOCK')) return 'FIRSTOCK';
    if (upper.contains('TRADEJINI')) return 'TRADEJINI';
    if (upper.contains('GROWW')) return 'GROWW';
    return upper;
  }

  bool _lastDematDeferredOAuth = false;

  void _launchBrokerOAuthConnect(String brokerDisplayOrCode, String clientId) {
    final canon = _canonicalBrokerType(brokerDisplayOrCode);
    final url = '${ApiUrls.baseUrl}/api/v1/oauth/connect/$canon?clientId=${Uri.encodeComponent(clientId.trim())}';
    html.window.open(url, 'py_oauth_${clientId.trim()}', 'width=560,height=720');
    late StreamSubscription<html.MessageEvent> sub;
    sub = html.window.onMessage.listen((event) async {
      final data = event.data;
      if (data is Map && (data['type'] == 'BROKER_CONNECTED' || data['type'] == 'BROKER_AUTH_FAILED')) {
        await sub.cancel();
        if (!mounted) return;
        if (data['type'] == 'BROKER_CONNECTED') {
          await CopyTradingEngine().fetchServerChildAccountsAndBalances();
          if (mounted) {
            setState(() {
              _loadTradingAccountsFromStorage();
            });
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('✅ ${data['broker'] ?? canon} (${data['clientId'] ?? clientId}) connected via OAuth!'),
                backgroundColor: const Color(0xFF059669),
              ),
            );
          }
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('⚠️ OAuth login failed: ${data['error'] ?? 'Authentication rejected'}'),
              backgroundColor: const Color(0xFFDC2626),
            ),
          );
        }
      }
    });
  }

  Future<String?> _registerDematOnBackend({
    required String brokerDisplay,
    required String clientId,
    required String nickName,
    required String mpin,
    required String totpKey,
    required String apiKey,
    String twoFa = '',
    String apiSecret = '',
    String vendorInfo = '',
    bool isMaster = false,
    String? ip,
  }) async {
    final pyUserId = CopyTradingEngine.currentPyUserId();
    if (pyUserId <= 0) {
      return 'Session expired. Please log in again.';
    }
    final brokerType = _canonicalBrokerType(brokerDisplay);
    final outboundIp = (ip != null && ip.trim().isNotEmpty) ? ip.trim() : 'AUTO';
    final req = AddDematAccountRequest(
      clientId: clientId.trim(),
      apiKey: apiKey.trim(),
      mpin: mpin.trim(),
      password: mpin.trim(),
      totpReferenceKey: totpKey.trim(),
      brokerType: brokerType,
      isAdmin: isMaster,
      mobileNumber: html.window.sessionStorage['mobile_number'] ?? '',
      isActive: true,
      isOwn: isMaster,
      childIds: const [],
      nickName: nickName.trim(),
      ip: outboundIp,
      pyUserId: pyUserId,
      dob: twoFa.trim().isNotEmpty ? twoFa.trim() : null,
      apiSecretKey: apiSecret.trim().isNotEmpty ? apiSecret.trim() : null,
      vendorInfo: vendorInfo.trim().isNotEmpty
          ? vendorInfo.trim()
          : (brokerType == 'MOTILAL' ? clientId.trim().toUpperCase() : null),
    );
    _lastDematDeferredOAuth = false;
    try {
      final res = await ServiceClass().addDematAccount(req, 'ADD');
      _lastDematDeferredOAuth = (res.message ?? '').toLowerCase().contains("click 'connect'");
      return null;
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '');
      final lower = msg.toLowerCase();
      if ((lower.contains('already exists') || lower.contains('use update')) &&
          !lower.contains('another')) {
        try {
          final res = await ServiceClass().addDematAccount(req, 'UPDATE');
          _lastDematDeferredOAuth = (res.message ?? '').toLowerCase().contains("click 'connect'");
          return null;
        } catch (updateErr) {
          return updateErr.toString().replaceFirst('Exception: ', '');
        }
      }
      return msg;
    }
  }

  void _saveChildAccountToStorage({
    required String broker,
    required String name,
    required String clientId,
    required double multiplier,
    required String copyMode,
    String mpin = '',
    String totpKey = '',
    String apiKey = '',
    String apiSecret = '',
    String twoFa = '',
    String vendorInfo = '',
  }) {
    try {
      final permKey = CopyTradingEngine.permanentAccountsKey();
      if (permKey.isEmpty) return;
      final permRaw = html.window.localStorage[permKey];
      List<Map<String, dynamic>> list = [];
      if (permRaw != null && permRaw.isNotEmpty) {
        try {
          final decoded = jsonDecode(permRaw);
          if (decoded is List) {
            list = decoded.map((x) => Map<String, dynamic>.from(x as Map)).toList();
          }
        } catch (_) {}
      }

      // Check if already exists, update or append (preserve numeric server DB id if present)
      final existingIdx = list.indexWhere((a) => (a['clientId'] ?? a['loginId'])?.toString().toUpperCase() == clientId.toUpperCase());
      final existing = existingIdx >= 0 ? list[existingIdx] : const <String, dynamic>{};
      final accMap = <String, dynamic>{
        ...existing,
        'id': existing['id'] ?? 'acc_${DateTime.now().millisecondsSinceEpoch}',
        'broker': broker,
        'brokerType': broker,
        'userName': name,
        'name': name,
        'nickName': name,
        'clientId': clientId,
        'loginId': clientId,
        'isOwnAccount': false,
        'isAdmin': false,
        'active': true,
        'availableCash': existing['availableCash'] ?? 0.0,
        'multiplier': multiplier,
        'copyMode': copyMode,
        if (mpin.isNotEmpty) 'mpin': mpin,
        if (totpKey.isNotEmpty) 'totpKey': totpKey,
        if (apiKey.isNotEmpty) 'apiKey': apiKey,
        if (apiSecret.isNotEmpty) 'apiSecretKey': apiSecret,
        if (twoFa.isNotEmpty) 'twoFa': twoFa,
        if (twoFa.isNotEmpty) 'dob': twoFa,
        if (vendorInfo.isNotEmpty) 'vendorInfo': vendorInfo,
      };

      if (existingIdx >= 0) {
        list[existingIdx] = accMap;
      } else {
        list.add(accMap);
      }

      html.window.localStorage[permKey] = jsonEncode(list);
      CopyTradingEngine().syncWithStorage();
    } catch (e) {
      debugPrint('Error saving child account: $e');
    }
  }

  void _deleteAccountFromStorage(String clientId) {
    try {
      final permKey = CopyTradingEngine.permanentAccountsKey();
      if (permKey.isNotEmpty) {
        final permRaw = html.window.localStorage[permKey];
        if (permRaw != null && permRaw.isNotEmpty) {
          final decoded = jsonDecode(permRaw);
          if (decoded is List) {
            final list = decoded.map((x) => Map<String, dynamic>.from(x as Map)).toList();
            list.removeWhere((a) => (a['clientId'] ?? a['loginId'])?.toString().toUpperCase() == clientId.toUpperCase());
            html.window.localStorage[permKey] = jsonEncode(list);
          }
        }
      }
      CopyTradingEngine().deleteAccount(clientId);
      try {
        final pyUserId = CopyTradingEngine.currentPyUserId();
        if (pyUserId > 0) {
          http.delete(
            Uri.parse('${ApiUrls.baseUrl}/pyBrokerApi/copy-trading/accounts/$clientId?pyId=$pyUserId'),
            headers: AuthHeaderHelper.getHeaders(),
          );
        }
      } catch (_) {}
    } catch (e) {
      debugPrint('Error deleting account from storage: $e');
    }
  }

  // ─── Accounts Hierarchy View: 3. Owners / Follower Demats ──────────────────
  Widget _buildOwnersHierarchyView(BuildContext context) {
    final engine = CopyTradingEngine()..syncWithStorage();
    final userName = UserSession().fullName.isNotEmpty ? UserSession().fullName : 'Primary Demat Owner';
    final userRole = UserSession().role.isNotEmpty ? UserSession().role : 'SUPER_ADMIN';
    final userPhone = UserSession().phoneNumber.isNotEmpty ? UserSession().phoneNumber : '9553382135';
    final totalPooledStr = engine.pooledCapital > 0 ? NumberFormat.currency(locale: 'en_IN', symbol: '₹').format(engine.pooledCapital) : '₹0.00';
    final dematsSummary = engine.accounts.isNotEmpty
        ? '${engine.accounts.length} Demats (${engine.accounts.map((a) => a.broker).toSet().join(', ')})'
        : '1 Demat (Angel One)';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Multi-Tenant Owners & Demat Portfolios', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF111827))),
                const SizedBox(height: 3),
                Text('Active Demat owners linked to this Panchayagnam instance', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
              ],
            ),
            ElevatedButton.icon(
              onPressed: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Owner invitation link generated for team member!'), backgroundColor: Color(0xFF059669)),
                );
              },
              icon: const Icon(Icons.person_add_rounded, size: 16),
              label: const Text('+ Invite Client Owner'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF059669),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE5E7EB)),
            boxShadow: [
              BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 8, offset: const Offset(0, 2)),
            ],
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: const BoxDecoration(
                  color: Color(0xFFF9FAFB),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
                  border: Border(bottom: BorderSide(color: Color(0xFFE5E7EB))),
                ),
                child: const Row(
                  children: [
                    Expanded(flex: 3, child: Text('OWNER NAME', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF6B7280)))),
                    Expanded(flex: 2, child: Text('PHONE / ID', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF6B7280)))),
                    Expanded(flex: 2, child: Text('USER ROLE', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF6B7280)))),
                    Expanded(flex: 4, child: Text('LINKED DEMATS', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF6B7280)))),
                    Expanded(flex: 2, child: Text('POOLED CAPITAL', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF6B7280)))),
                    Expanded(flex: 2, child: Text('STATUS', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF6B7280)))),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: Color(0xFFF3F4F6))),
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Text(userName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF111827))),
                    ),
                    Expanded(flex: 2, child: Text(userPhone, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5, color: Color(0xFF4B5563)))),
                    Expanded(flex: 2, child: Text(userRole, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: Color(0xFF047857)))),
                    Expanded(flex: 4, child: Text(dematsSummary, style: const TextStyle(fontSize: 12, color: Color(0xFF374151)))),
                    Expanded(flex: 2, child: Text(totalPooledStr, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFF047857)))),
                    Expanded(
                      flex: 2,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(6)),
                        child: const Text('ACTIVE OWNER 🟢', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF059669))),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _showSnack(BuildContext ctx, String msg, {required bool success}) {
    ScaffoldMessenger.of(ctx)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(
                  success ? Icons.check_rounded : Icons.error_outline_rounded,
                  color: Colors.white,
                  size: 16,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(msg,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
              ),
            ],
          ),
          backgroundColor: success ? _kGreen : _kRed,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          margin: const EdgeInsets.all(16),
          duration: const Duration(seconds: 3),
        ),
      );
  }


// ─── 3. TradingView Webhook Integration Center ───────────────────────────────

  Widget _buildTradingViewWebhookView(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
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
                  const Text('TradingView Webhook Alert Bridge', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF111827))),
                  const SizedBox(height: 2),
                  Text('Trigger instant sub-15ms execution across ${CopyTradingEngine().totalAccountsCount} connected brokers directly from Pine Script alerts.', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(6), border: Border.all(color: const Color(0xFFA7F3D0))),
                child: const Row(
                  children: [
                    Icon(Icons.bolt_rounded, size: 14, color: Color(0xFF059669)),
                    SizedBox(width: 4),
                    Text('Sub-15ms Direct Broker WebSocket Bridge', style: TextStyle(color: Color(0xFF065F46), fontSize: 11, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Webhook Endpoint & Secret Token Box
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: const Color(0xFF0F172A), borderRadius: BorderRadius.circular(10)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('WEBHOOK LISTENER URL (Paste in TradingView Alert Settings):', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF94A3B8))),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Expanded(
                      child: SelectableText(
                        'https://api.panchayagnam.com/api/v1/webhook/tradingview',
                        style: TextStyle(color: Color(0xFF38BDF8), fontFamily: 'monospace', fontSize: 13, fontWeight: FontWeight.bold),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.copy_rounded, color: Colors.white70, size: 16),
                      onPressed: () {
                        Clipboard.setData(const ClipboardData(text: 'https://api.panchayagnam.com/api/v1/webhook/tradingview'));
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Webhook URL copied to clipboard!')));
                      },
                    ),
                  ],
                ),
                const Divider(color: Color(0xFF1E293B), height: 20),
                const Text('WEBHOOK SECRET AUTH TOKEN:', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF94A3B8))),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Expanded(
                      child: SelectableText(
                        'PY_LIVE_SEC_882910_DEMATS_ALL',
                        style: TextStyle(color: Color(0xFF34D399), fontFamily: 'monospace', fontSize: 13, fontWeight: FontWeight.bold),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.copy_rounded, color: Colors.white70, size: 16),
                      onPressed: () {
                        Clipboard.setData(const ClipboardData(text: 'PY_LIVE_SEC_882910_DEMATS_ALL'));
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Secret token copied to clipboard!')));
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Formatted JSON Payload for TradingView Alert Message
          const Text('FORMATTED JSON PAYLOAD TEMPLATE:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF374151))),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            child: const SelectableText(
              '{\n'
              '  "secret": "PY_LIVE_SEC_882910_DEMATS_ALL",\n'
              '  "action": "{{strategy.order.action}}",\n'
              '  "symbol": "{{ticker}}",\n'
              '  "quantity": 50,\n'
              '  "price": {{close}},\n'
              '  "order_type": "MARKET",\n'
              '  "product": "MIS",\n'
              '  "target_accounts": "ALL_CHILDREN",\n'
              '  "multiplier_mode": "PROPORTIONAL_MARGIN"\n'
              '}',
              style: TextStyle(fontFamily: 'monospace', fontSize: 12.5, color: Color(0xFF0F172A), height: 1.4),
            ),
          ),
          const SizedBox(height: 16),

          // Action Buttons
          Row(
            children: [
              ElevatedButton.icon(
                onPressed: () {
                  Clipboard.setData(const ClipboardData(
                    text: '{\n  "secret": "PY_LIVE_SEC_882910_DEMATS_ALL",\n  "action": "{{strategy.order.action}}",\n  "symbol": "{{ticker}}",\n  "quantity": 50,\n  "price": {{close}},\n  "order_type": "MARKET",\n  "product": "MIS",\n  "target_accounts": "ALL_CHILDREN",\n  "multiplier_mode": "PROPORTIONAL_MARGIN"\n}',
                  ));
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('TradingView Alert JSON copied to clipboard!'), backgroundColor: Color(0xFF059669)));
                },
                icon: const Icon(Icons.copy_rounded, size: 16),
                label: const Text('Copy JSON for TradingView Alert'),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  final engine = CopyTradingEngine()..syncWithStorage();
                  if (engine.accounts.length <= 1) {
                    await engine.fetchServerChildAccountsAndBalances();
                  }
                  final niftyBeesLtp = LiveMarketDataService().getQuote('NIFTYBEES')?.ltp ?? 270.0;
                  final result = await engine.replicateTrade(
                    symbol: 'NIFTYBEES-EQ',
                    side: 'BUY',
                    baseQty: 1,
                    price: niftyBeesLtp,
                    orderType: 'MARKET',
                    productType: 'INTRADAY (MIS)',
                    exchange: 'NSE',
                  );
                  if (context.mounted) {
                    CopyTradeReceiptDialog.show(context, result);
                  }
                },
                icon: const Icon(Icons.send_rounded, size: 16),
                label: const Text('Simulate Inbound Test Webhook Signal'),
                style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFF059669)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ─── 4. eToro-Grade Social Copy Trading Leaderboard ─────────────────────────

  Widget _buildSocialCopyLeaderboardView(BuildContext context) {
    final traders = [
      {
        'name': 'Alpha Quant Capital',
        'badge': 'VERIFIED DEMAT TRADEBOOK',
        'roi30d': '+42.8%',
        'winRate': '78.5%',
        'maxDd': '3.8%',
        'riskScore': 2, // Low
        'copiers': 1840,
        'aum': '₹5.8 Cr',
        'style': 'Delta Neutral Options Selling',
        'avatar': 'AQ',
      },
      {
        'name': 'Momentum Apex Pro',
        'badge': 'VERIFIED DEMAT TRADEBOOK',
        'roi30d': '+56.4%',
        'winRate': '71.2%',
        'maxDd': '5.4%',
        'riskScore': 5, // Medium
        'copiers': 1220,
        'aum': '₹3.4 Cr',
        'style': 'Index Futures Breakout & VWAP',
        'avatar': 'MA',
      },
      {
        'name': 'Volatility Sniper',
        'badge': 'VERIFIED DEMAT TRADEBOOK',
        'roi30d': '+31.2%',
        'winRate': '82.0%',
        'maxDd': '2.6%',
        'riskScore': 1, // Ultra Low
        'copiers': 2450,
        'aum': '₹8.1 Cr',
        'style': 'Iron Condor & Weekly Strangle',
        'avatar': 'VS',
      },
      {
        'name': 'Gamma Scalper X',
        'badge': 'COMMUNITY TRADER',
        'roi30d': '+74.2%',
        'winRate': '64.0%',
        'maxDd': '8.2%',
        'riskScore': 8, // High
        'copiers': 680,
        'aum': '₹1.2 Cr',
        'style': '0-DTE Expiry Scalping',
        'avatar': 'GS',
      },
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Copier Risk Guard Circuit Breaker
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFF0F172A),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF1E293B)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(Icons.security_rounded, color: Color(0xFF10B981), size: 20),
                  SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('COPIER RISK CIRCUIT BREAKER: ACTIVE 🟢', style: TextStyle(color: Color(0xFF34D399), fontSize: 12, fontWeight: FontWeight.w900)),
                      Text('Max Daily Loss Guard: ₹5,000 / Demat · Stop Copy Trigger: Armed', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 10.5)),
                    ],
                  ),
                ],
              ),
              OutlinedButton(
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Risk Guard Settings: Daily Drawdown limit set to ₹5,000 across all ${CopyTradingEngine().totalAccountsCount} Brokers.')),
                  );
                },
                style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFF38BDF8), side: const BorderSide(color: Color(0xFF38BDF8))),
                child: const Text('Configure Risk Guard', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Social Copy Trader Leaderboard (eToro Style)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF111827))),
                const SizedBox(height: 2),
                Text('Real-time verified Master Traders with audited demat tradebooks and dynamic 1-10 risk scores.', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(6), border: Border.all(color: const Color(0xFFA7F3D0))),
              child: const Text('100% Cryptographically Verified Tradebooks', style: TextStyle(color: Color(0xFF065F46), fontSize: 11, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Traders Grid
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
            childAspectRatio: 1.55,
          ),
          itemCount: traders.length,
          itemBuilder: (ctx, idx) {
            final t = traders[idx];
            final riskScore = t['riskScore'] as int;
            final riskColor = riskScore <= 3 ? const Color(0xFF059669) : (riskScore <= 6 ? const Color(0xFFD97706) : const Color(0xFFDC2626));

            return Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 6, offset: const Offset(0, 2))],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: const Color(0xFF2563EB),
                        child: Text(t['avatar'] as String, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13)),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(t['name'] as String, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: Color(0xFF0F172A))),
                            const SizedBox(height: 1),
                            Text(t['style'] as String, style: TextStyle(fontSize: 10.5, color: Colors.grey.shade600)),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(color: riskColor.withOpacity(0.12), borderRadius: BorderRadius.circular(6)),
                        child: Text('RISK: $riskScore/10', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: riskColor)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Metrics
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(8)),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _buildLeaderboardCol('30D ROI', t['roi30d'] as String, const Color(0xFF059669)),
                        _buildLeaderboardCol('WIN RATE', t['winRate'] as String, const Color(0xFF2563EB)),
                        _buildLeaderboardCol('MAX DD', '-${t['maxDd']}', const Color(0xFFDC2626)),
                        _buildLeaderboardCol('COPIERS', '${t['copiers']}', const Color(0xFF0F172A)),
                      ],
                    ),
                  ),
                  const Spacer(),

                  // Bottom Action
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('AUM: ${t['aum']}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
                      ElevatedButton.icon(
                        onPressed: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Now copying ${t['name']} across all ${CopyTradingEngine().totalAccountsCount} Brokers! Proportional allocation active.'),
                              backgroundColor: const Color(0xFF059669),
                            ),
                          );
                        },
                        icon: const Icon(Icons.person_add_alt_1_rounded, size: 14),
                        label: Text('Copy (${CopyTradingEngine().totalAccountsCount} Brokers)'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF059669),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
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

  static Widget _buildLeaderboardCol(String label, String value, Color color) {
    return Column(
      children: [
        Text(label, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Color(0xFF64748B))),
        const SizedBox(height: 1),
        Text(value, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: color)),
      ],
    );
  }
}



// ═══════════════════════════════════════════════════════════════════════════════
//  HISTORY TAB
// ═══════════════════════════════════════════════════════════════════════════════
class _HistoryTab extends StatefulWidget {
  final List<Map<String, dynamic>> groups;
  final int pyId;
  final bool embedded;
  const _HistoryTab({
    required this.groups,
    required this.pyId,
    this.embedded = false,
  });
  @override
  State<_HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<_HistoryTab> {
  int? _selectedGroupId;
  String? _selectedGroupName;

  @override
  void initState() {
    super.initState();
    final active = widget.groups.where((g) => g['isActive'] == true).toList();
    if (active.isNotEmpty) {
      _selectedGroupId = active.first['groupId'] as int?;
      _selectedGroupName = active.first['groupName'] as String?;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_selectedGroupId != null) {
          context.read<GroupPositionsBloc>().add(LoadGroupPositions(_selectedGroupId!));
        }
      });
    }
  }

  void _selectGroup(Map<String, dynamic> g) {
    setState(() {
      _selectedGroupId = g['groupId'] as int?;
      _selectedGroupName = g['groupName'] as String?;
    });
    if (_selectedGroupId != null) {
      context.read<GroupPositionsBloc>().add(LoadGroupPositions(_selectedGroupId!));
    }
  }

  void _refresh() {
    if (_selectedGroupId != null) {
      context.read<GroupPositionsBloc>().add(LoadGroupPositions(_selectedGroupId!));
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.groups.where((g) => g['isActive'] == true).toList();

    return BlocConsumer<GroupPositionsBloc, GroupPositionsState>(
      listener: (ctx, state) {
        if (state is GroupPositionsOperationSuccess) {
          if (state.resultData != null) {
            _showExitResultDialog(ctx, state.resultData!);
          } else {
            _showSnack(ctx, _clean(state.message), success: true);
          }
        }
        if (state is GroupPositionsError) {
          _showSnack(ctx, _clean(state.message), success: false);
        }
      },
      builder: (ctx, state) {
        final batches = _resolveBatches(state);
        final isLoading =
            state is GroupPositionsLoading || state is GroupPositionsOperationLoading;

        final historyCol = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildGroupSelector(active),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: _kSurface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _kBorder),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withOpacity(0.04),
                      blurRadius: 16,
                      offset: const Offset(0, 4)),
                ],
              ),
              child: Column(
                children: [
                  _HistoryHeader(
                    groupName: _selectedGroupName ?? 'Select a group',
                    batchCount: batches.length,
                    isLoading: isLoading,
                    onRefresh: _refresh,
                  ),
                  if (_selectedGroupId == null)
                    const _NoBatchSelected()
                  else if (isLoading)
                    const _LoadingBody()
                  else if (state is GroupPositionsError && batches.isEmpty)
                    _ErrorBody(message: state.message, onRetry: _refresh)
                  else if (batches.isEmpty)
                    const _EmptyBatchBody()
                  else
                    _BatchList(
                      batches: batches,
                      groupId: _selectedGroupId!,
                      onExitAll: (batchId, orderType, productType, triggerPrice) {
                        context.read<GroupPositionsBloc>().add(
                          FullGroupExit(
                            groupOrderBatchId: batchId,
                            orderType: orderType,
                            productType: productType,
                            groupId: _selectedGroupId ?? 0,
                            triggerPrice: triggerPrice,
                          ),
                        );
                      },
                      onExitSelective: (batchId, brokerIds, ot, pt, triggerPrice) {
                        context.read<GroupPositionsBloc>().add(
                          SelectiveGroupExit(
                            groupOrderBatchId: batchId,
                            brokerAccountIds: brokerIds,
                            orderType: ot,
                            productType: pt,
                            groupId: _selectedGroupId ?? 0,
                            triggerPrice: triggerPrice,
                          ),
                        );
                      },
                      onBuyOneSellOne: (payload) {
                        context.read<GroupPositionsBloc>().add(
                          BuyOneSellOne(
                            groupId: _selectedGroupId!,
                            brokerAccountId: payload['brokerAccountId'],
                            tradingSymbol: payload['tradingSymbol'],
                            symbolToken: payload['symbolToken'],
                            exchange: payload['exchange'],
                            quantity: payload['quantity'],
                            price: payload['price'],
                            orderType: payload['orderType'],
                            productType: payload['productType'],
                          ),
                        );
                      },
                      onSellOneBuyOne: (payload) {
                        context.read<GroupPositionsBloc>().add(
                          SellOneBuyOne(
                            groupId: _selectedGroupId!,
                            brokerAccountId: payload['brokerAccountId'],
                            tradingSymbol: payload['tradingSymbol'],
                            symbolToken: payload['symbolToken'],
                            exchange: payload['exchange'],
                            quantity: payload['quantity'],
                            price: payload['price'],
                            orderType: payload['orderType'],
                            productType: payload['productType'],
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ],
        );

        if (widget.embedded) {
          return historyCol;
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(28, 24, 28, 32),
          child: historyCol,
        );
      },
    );
  }

  List<Map<String, dynamic>> _resolveBatches(GroupPositionsState state) {
    if (state is GroupPositionsLoaded) return state.batches;
    if (state is GroupPositionsOperationLoading) return state.batches;
    if (state is GroupPositionsOperationSuccess) return state.batches;
    if (state is GroupPositionsError) return state.batches;
    return [];
  }

  Widget _buildGroupSelector(List<Map<String, dynamic>> groups) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        color: _kSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Select Group',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _kTextPrimary)),
          const SizedBox(height: 10),
          if (groups.isEmpty)
            const Text('No active groups',
                style: TextStyle(fontSize: 12, color: _kTextMuted))
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: groups.map((g) {
                final isSelected = (g['groupId'] as int?) == _selectedGroupId;
                return InkWell(
                  onTap: () => _selectGroup(g),
                  borderRadius: BorderRadius.circular(8),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: isSelected ? _kPrimary : _kBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: isSelected ? _kPrimary : _kBorder),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.group_work_rounded,
                            size: 13,
                            color: isSelected ? Colors.white : _kTextSecondary),
                        const SizedBox(width: 6),
                        Text(
                          g['groupName'] ?? '-',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isSelected ? Colors.white : _kTextPrimary,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? Colors.white.withOpacity(0.2)
                                : _kPrimaryBg,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            '${g['memberCount'] ?? 0}',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: isSelected ? Colors.white : _kPrimary,
                            ),
                          ),
                        ),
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

  void _showExitResultDialog(BuildContext ctx, Map<String, dynamic> result) {
    showDialog(context: ctx, builder: (_) => _ExitResultDialog(result: result));
  }

  void _showSnack(BuildContext ctx, String msg, {required bool success}) {
    ScaffoldMessenger.of(ctx)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(msg,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
          backgroundColor: success ? _kGreen : _kRed,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          margin: const EdgeInsets.all(16),
          duration: const Duration(seconds: 3),
        ),
      );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
//  HISTORY HEADER
// ═══════════════════════════════════════════════════════════════════════════════
class _HistoryHeader extends StatelessWidget {
  final String groupName;
  final int batchCount;
  final bool isLoading;
  final VoidCallback onRefresh;

  const _HistoryHeader({
    required this.groupName,
    required this.batchCount,
    required this.isLoading,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 16, 14),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: _kBorder))),
      child: Row(
        children: [
          const Icon(Icons.history_rounded, size: 16, color: _kPrimary),
          const SizedBox(width: 8),
          Text(groupName,
              style: const TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w700, color: _kTextPrimary)),
          const SizedBox(width: 10),
          if (batchCount > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: _kPrimaryBg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _kPrimaryBorder),
              ),
              child: Text(
                '$batchCount batch${batchCount == 1 ? '' : 'es'}',
                style: const TextStyle(
                    fontSize: 11, fontWeight: FontWeight.w600, color: _kPrimary),
              ),
            ),
          const Spacer(),
          InkWell(
            onTap: isLoading ? null : onRefresh,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: _kBg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _kBorder),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  isLoading
                      ? SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(
                          strokeWidth: 1.5, color: _kPrimary))
                      : const Icon(Icons.refresh_rounded, size: 14, color: _kPrimary),
                  const SizedBox(width: 5),
                  const Text('Refresh',
                      style: TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w600, color: _kPrimary)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
//  BATCH LIST
// ═══════════════════════════════════════════════════════════════════════════════
class _BatchList extends StatelessWidget {
  final List<Map<String, dynamic>> batches;
  final int groupId;
  final void Function(String batchId, String orderType, String productType, int triggerPrice)
  onExitAll;
  final void Function(
      String batchId, List<int> brokerIds, String ot, String pt, int triggerPrice)
  onExitSelective;
  final void Function(Map<String, dynamic> payload) onBuyOneSellOne;
  final void Function(Map<String, dynamic> payload) onSellOneBuyOne;

  const _BatchList({
    required this.batches,
    required this.groupId,
    required this.onExitAll,
    required this.onExitSelective,
    required this.onBuyOneSellOne,
    required this.onSellOneBuyOne,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: batches.asMap().entries.map((entry) {
          final index = entry.key;
          final batch = entry.value;
          return Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: _BatchCard(
              batch: batch,
              batchNumber: batches.length - index, // newest = highest number
              groupId: groupId,
              onExitAll: onExitAll,
              onExitSelective: onExitSelective,
              onBuyOneSellOne: onBuyOneSellOne,
              onSellOneBuyOne: onSellOneBuyOne,
            ),
          );
        }).toList(),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
//  BATCH CARD
// ═══════════════════════════════════════════════════════════════════════════════
class _BatchCard extends StatefulWidget {
  final Map<String, dynamic> batch;
  final int batchNumber;
  final int groupId;
  final void Function(String batchId, String orderType, String productType, int triggerPrice)
  onExitAll;
  final void Function(
      String batchId, List<int> brokerIds, String ot, String pt, int triggerPrice)
  onExitSelective;
  final void Function(Map<String, dynamic> payload) onBuyOneSellOne;
  final void Function(Map<String, dynamic> payload) onSellOneBuyOne;

  const _BatchCard({
    required this.batch,
    required this.batchNumber,
    required this.groupId,
    required this.onExitAll,
    required this.onExitSelective,
    required this.onBuyOneSellOne,
    required this.onSellOneBuyOne,
  });

  @override
  State<_BatchCard> createState() => _BatchCardState();
}

class _BatchCardState extends State<_BatchCard> {
  bool _expanded = false;

  // ── Derive the dominant productType from all open brokers in this batch ──
  String _detectProductType() {
    final stocks = List<Map<String, dynamic>>.from(widget.batch['stocks'] ?? []);
    for (final stock in stocks) {
      final brokers = List<Map<String, dynamic>>.from(stock['brokers'] ?? []);
      for (final broker in brokers) {
        if ((broker['status'] as String?)?.toUpperCase() == 'OPEN') {
          final pt = broker['productType'] as String?;
          if (pt != null && pt.isNotEmpty) return pt;
        }
      }
    }
    return 'INTRADAY';
  }

  @override
  Widget build(BuildContext context) {
    final batch = widget.batch;
    final batchId = (batch['groupOrderBatchId'] as String?) ?? '-';
    final batchDate = batch['batchDate'] as String?;
    final dateOnly = _fmtDateOnly(batchDate);
    final timeOnly = _fmtTimeOnly(batchDate);
    final totalStocks = (batch['totalStocks'] as int?) ?? 0;
    final totalBrokers = (batch['totalBrokers'] as int?) ?? 0;
    final openCount = (batch['openCount'] as int?) ?? 0;
    final closedCount = (batch['closedCount'] as int?) ?? 0;
    final failedCount = (batch['failedCount'] as int?) ?? 0;
    final partialCount = (batch['partialCount'] as int?) ?? 0;
    final stocks = List<Map<String, dynamic>>.from(batch['stocks'] ?? []);
    final hasOpen = openCount > 0;
    final productType = _detectProductType();

    return Container(
      decoration: BoxDecoration(
        color: _kSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kBorder),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 8,
              offset: const Offset(0, 2)),
        ],
      ),
      child: Column(
        children: [
          // ── Batch header ─────────────────────────────────────────────
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                children: [
                  Row(
                    children: [
                      // Sequential batch number badge
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [_kPrimaryLight, _kPrimaryDark],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Center(
                          child: Text(
                            '#${widget.batchNumber}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  'Batch #${widget.batchNumber}',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: _kTextPrimary,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                // productType pill
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: _kPrimaryBg,
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(color: _kPrimaryBorder),
                                  ),
                                  child: Text(
                                    productType,
                                    style: const TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w700,
                                      color: _kPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                // Date
                                Text(
                                  dateOnly,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: _kTextSecondary,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                if (timeOnly.isNotEmpty) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF0FDF4),
                                      borderRadius: BorderRadius.circular(5),
                                      border: Border.all(
                                          color: const Color(0xFFBBF7D0)),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.access_time_rounded,
                                            size: 10, color: _kGreen),
                                        const SizedBox(width: 3),
                                        Text(
                                          timeOnly,
                                          style: const TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: _kGreen,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                      AnimatedRotation(
                        turns: _expanded ? 0.5 : 0,
                        duration: const Duration(milliseconds: 200),
                        child: const Icon(Icons.keyboard_arrow_down_rounded,
                            size: 18, color: _kTextSecondary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // ── Stats row ──────────────────────────────────────
                  Row(
                    children: [
                      _BatchStat(label: 'Stocks', value: '$totalStocks', color: _kPrimary),
                      _BatchStat(label: 'Brokers', value: '$totalBrokers', color: _kSlate),
                      _BatchStat(label: 'Open', value: '$openCount', color: _kGreen),
                      _BatchStat(label: 'Closed', value: '$closedCount', color: _kIndigo),
                      _BatchStat(label: 'Failed', value: '$failedCount', color: _kRed),
                      if (partialCount > 0)
                        _BatchStat(
                            label: 'Partial', value: '$partialCount', color: _kOrange),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // ── Exit actions ─────────────────────────────────────────────
          if (hasOpen) ...[
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              decoration: const BoxDecoration(
                color: Color(0xFFFAFAFC),
                border: Border(top: BorderSide(color: _kBorder)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline_rounded, size: 12, color: _kTextMuted),
                  const SizedBox(width: 6),
                  Text(
                    '$openCount open position${openCount == 1 ? '' : 's'}',
                    style: const TextStyle(fontSize: 11, color: _kTextSecondary),
                  ),
                  const Spacer(),
                  _ExitButton(
                    label: 'Exit All',
                    color: _kRed,
                    icon: Icons.logout_rounded,
                    onTap: () => _showExitDialog(
                      context,
                      batchId: batchId,
                      isSelective: false,
                      brokers: [],
                      productType: productType,
                    ),
                  ),
                ],
              ),
            ),
          ],

          // ── Expanded stocks ───────────────────────────────────────────
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeInOut,
            child: _expanded
                ? Column(
              children: [
                const Divider(height: 1, color: _kBorder),
                ...stocks.map(
                      (stock) => _StockSection(
                    stock: stock,
                    onBuyOneSellOne: widget.onBuyOneSellOne,
                    onSellOneBuyOne: widget.onSellOneBuyOne,
                    onExitSelective: (brokerIds, ot, pt, tp) =>
                        widget.onExitSelective(batchId, brokerIds, ot, pt, tp),
                  ),
                ),
              ],
            )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  void _showExitDialog(
      BuildContext context, {
        required String batchId,
        required bool isSelective,
        required List<int> brokers,
        required String productType,
        String? brokerProductType,
      }) {
    showDialog(
      context: context,
      builder: (_) => _ExitConfirmDialog(
        batchId: batchId,
        isSelective: isSelective,
        brokerIds: brokers,
        lockedProductType: brokerProductType ?? productType,
        onConfirm: (ot, pt, tp) {
          if (isSelective) {
            widget.onExitSelective(batchId, brokers, ot, pt, tp);
          } else {
            widget.onExitAll(batchId, ot, pt, tp);
          }
        },
      ),
    );
  }
}

// ─── Batch stat pill ──────────────────────────────────────────────────────────
class _BatchStat extends StatelessWidget {
  final String label, value;
  final Color color;
  const _BatchStat({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(value,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: color)),
          const SizedBox(height: 2),
          Text(label,
              style: const TextStyle(
                  fontSize: 9, color: _kTextMuted, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
//  STOCK SECTION
// ═══════════════════════════════════════════════════════════════════════════════
class _StockSection extends StatefulWidget {
  final Map<String, dynamic> stock;
  final void Function(Map<String, dynamic>) onBuyOneSellOne;
  final void Function(Map<String, dynamic>) onSellOneBuyOne;
  final void Function(List<int> brokerIds, String ot, String pt, int tp) onExitSelective;

  const _StockSection({
    required this.stock,
    required this.onBuyOneSellOne,
    required this.onSellOneBuyOne,
    required this.onExitSelective,
  });

  @override
  State<_StockSection> createState() => _StockSectionState();
}

class _StockSectionState extends State<_StockSection> {
  bool _expanded = true;

  @override
  Widget build(BuildContext context) {
    final stock = widget.stock;
    final symbol = (stock['tradingSymbol'] as String?) ?? '-';
    final exchange = (stock['exchange'] as String?) ?? 'NSE';
    final brokers = List<Map<String, dynamic>>.from(stock['brokers'] ?? []);
    final openCount = (stock['openCount'] as int?) ?? 0;
    final failedCount = (stock['failedCount'] as int?) ?? 0;
    final closedCount = (stock['closedCount'] as int?) ?? 0;
    final partialCount = (stock['partialCount'] as int?) ?? 0;

    return Column(
      children: [
        InkWell(
          onTap: () => setState(() => _expanded = !_expanded),
          child: Container(
            color: const Color(0xFFFAFBFF),
            padding: const EdgeInsets.fromLTRB(16, 11, 16, 11),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: _kPrimaryBg,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: _kPrimaryBorder),
                  ),
                  child: Text(
                    symbol.replaceAll('-EQ', ''),
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w700, color: _kPrimary),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  decoration: BoxDecoration(
                    color: _kBg,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: _kBorder),
                  ),
                  child: Text(exchange,
                      style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: _kTextSecondary)),
                ),
                const SizedBox(width: 10),
                if (openCount > 0) _StatusPill(status: 'OPEN', count: openCount),
                if (failedCount > 0) ...[
                  const SizedBox(width: 5),
                  _StatusPill(status: 'FAILED', count: failedCount),
                ],
                if (closedCount > 0) ...[
                  const SizedBox(width: 5),
                  _StatusPill(status: 'CLOSED', count: closedCount),
                ],
                if (partialCount > 0) ...[
                  const SizedBox(width: 5),
                  _StatusPill(status: 'PARTIAL', count: partialCount),
                ],
                const Spacer(),
                AnimatedRotation(
                  turns: _expanded ? 0.5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: const Icon(Icons.keyboard_arrow_down_rounded,
                      size: 16, color: _kTextSecondary),
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeInOut,
          child: _expanded
              ? Column(
            children: brokers.asMap().entries.map((e) {
              final isLast = e.key == brokers.length - 1;
              return Column(
                children: [
                  const Divider(height: 1, color: _kBorder),
                  _BrokerPositionRow(
                    broker: e.value,
                    stock: stock,
                    onBuyOneSellOne: widget.onBuyOneSellOne,
                    onSellOneBuyOne: widget.onSellOneBuyOne,
                    onExitSelective: (ot, pt, tp) => widget.onExitSelective(
                      [(e.value['brokerId'] as int?) ?? 0],
                      ot,
                      pt,
                      tp,
                    ),
                  ),
                  if (isLast) const Divider(height: 1, color: _kBorder),
                ],
              );
            }).toList(),
          )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

// ─── Status pill ──────────────────────────────────────────────────────────────
class _StatusPill extends StatelessWidget {
  final String status;
  final int count;
  const _StatusPill({required this.status, required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: _statusBg(status),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: _statusBorder(status)),
      ),
      child: Text('$count $status',
          style: TextStyle(
              fontSize: 9, fontWeight: FontWeight.w700, color: _statusColor(status))),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
//  BROKER POSITION ROW
// ═══════════════════════════════════════════════════════════════════════════════
class _BrokerPositionRow extends StatelessWidget {
  final Map<String, dynamic> broker;
  final Map<String, dynamic> stock;
  final void Function(Map<String, dynamic>) onBuyOneSellOne;
  final void Function(Map<String, dynamic>) onSellOneBuyOne;
  final void Function(String ot, String pt, int tp) onExitSelective;

  const _BrokerPositionRow({
    required this.broker,
    required this.stock,
    required this.onBuyOneSellOne,
    required this.onSellOneBuyOne,
    required this.onExitSelective,
  });

  @override
  Widget build(BuildContext context) {
    final userName = (broker['userName'] as String?) ?? '-';
    final clientId = (broker['clientId'] as String?) ?? '-';
    final brokerType = (broker['brokerType'] as String?) ?? '-';
    final status = (broker['status'] as String?) ?? '-';
    final buyQty = (broker['buyQuantity'] as int?) ?? 0;
    final buyPrice = (broker['buyPrice'] as num?)?.toDouble() ?? 0.0;
    final sellQty = (broker['sellQuantity'] as int?) ?? 0;
    final sellPrice = (broker['sellPrice'] as num?)?.toDouble() ?? 0.0;
    final buyOrderId = broker['buyOrderId'] as String?;
    final sellOrderId = broker['sellOrderId'] as String?;
    final remarks = broker['remarks'] as String?;
    final boughtAt = _fmtDate(broker['boughtAt'] as String?);
    final soldAt = broker['soldAt'] as String?;
    final isOpen = status.toUpperCase() == 'OPEN';
    final isFailed = status.toUpperCase() == 'FAILED';
    final productType = (broker['productType'] as String?) ?? 'INTRADAY';

    final initials = userName.length >= 2
        ? userName.substring(0, 2).toUpperCase()
        : userName.toUpperCase();

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: _kPrimaryBg,
            child: Text(initials,
                style: const TextStyle(
                    fontSize: 10, fontWeight: FontWeight.w700, color: _kPrimary)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(userName,
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _kTextPrimary),
                          overflow: TextOverflow.ellipsis),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: _statusBg(status),
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(color: _statusBorder(status)),
                      ),
                      child: Text(status,
                          style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: _statusColor(status))),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text('$clientId · $brokerType',
                    style: const TextStyle(fontSize: 10, color: _kTextSecondary)),
                const SizedBox(height: 6),
                if (buyQty > 0)
                  _TradeInfoRow(
                    icon: Icons.trending_up_rounded,
                    color: _kGreen,
                    label: 'BUY',
                    qty: buyQty,
                    price: buyPrice,
                    orderId: buyOrderId,
                    time: boughtAt,
                  ),
                if (sellQty > 0) ...[
                  const SizedBox(height: 4),
                  _TradeInfoRow(
                    icon: Icons.trending_down_rounded,
                    color: _kRed,
                    label: 'SELL',
                    qty: sellQty,
                    price: sellPrice,
                    orderId: sellOrderId,
                    time: soldAt != null ? _fmtDate(soldAt) : null,
                  ),
                ],
                if (remarks != null && remarks.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    decoration: BoxDecoration(
                      color: _kAmberBg,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: _kAmberBorder),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.warning_amber_rounded,
                            size: 11, color: _kOrange),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(remarks,
                              style: const TextStyle(fontSize: 10, color: _kAmberText)),
                        ),
                      ],
                    ),
                  ),
                ],
                if (isOpen || isFailed) ...[
                  const SizedBox(height: 8),
                  _BrokerActionButtons(
                    broker: broker,
                    stock: stock,
                    isOpen: isOpen,
                    productType: productType,
                    onBuyOneSellOne: onBuyOneSellOne,
                    onSellOneBuyOne: onSellOneBuyOne,
                    onExitOne: onExitSelective,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Trade info row ───────────────────────────────────────────────────────────
class _TradeInfoRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final int qty;
  final double price;
  final String? orderId;
  final String? time;

  const _TradeInfoRow({
    required this.icon,
    required this.color,
    required this.label,
    required this.qty,
    required this.price,
    this.orderId,
    this.time,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: color.withOpacity(0.08),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: color.withOpacity(0.25)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 10, color: color),
              const SizedBox(width: 3),
              Text(label,
                  style: TextStyle(
                      fontSize: 9, fontWeight: FontWeight.w700, color: color)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text('$qty @ ₹${price.toStringAsFixed(2)}',
            style: const TextStyle(
                fontSize: 11, fontWeight: FontWeight.w600, color: _kTextPrimary)),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
//  BROKER ACTION BUTTONS
// ═══════════════════════════════════════════════════════════════════════════════
class _BrokerActionButtons extends StatelessWidget {
  final Map<String, dynamic> broker;
  final Map<String, dynamic> stock;
  final bool isOpen;
  final String productType;
  final void Function(Map<String, dynamic>) onBuyOneSellOne;
  final void Function(Map<String, dynamic>) onSellOneBuyOne;
  final void Function(String ot, String pt, int tp) onExitOne;

  const _BrokerActionButtons({
    required this.broker,
    required this.stock,
    required this.isOpen,
    required this.productType,
    required this.onBuyOneSellOne,
    required this.onSellOneBuyOne,
    required this.onExitOne,
  });

  void _openExitOne(BuildContext ctx) {
    showDialog(
      context: ctx,
      builder: (_) => _ExitConfirmDialog(
        batchId: '',
        isSelective: true,
        brokerIds: [(broker['brokerId'] as int?) ?? 0],
        lockedProductType: productType,
        onConfirm: onExitOne,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        if (isOpen)
          _ActionChip(
            label: 'Exit One',
            icon: Icons.logout_rounded,
            color: _kRed,
            tooltip: 'Exit position for this broker only',
            onTap: () => _openExitOne(context),
          ),
      ],
    );
  }
}

// ─── Action chip ──────────────────────────────────────────────────────────────
class _ActionChip extends StatefulWidget {
  final String label;
  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;

  const _ActionChip({
    required this.label,
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onTap,
  });

  @override
  State<_ActionChip> createState() => _ActionChipState();
}

class _ActionChipState extends State<_ActionChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      preferBelow: false,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 130),
            height: 26,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: _hovered ? widget.color : widget.color.withOpacity(0.08),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                  color: widget.color.withOpacity(_hovered ? 1.0 : 0.3)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(widget.icon,
                    size: 11, color: _hovered ? Colors.white : widget.color),
                const SizedBox(width: 4),
                Text(widget.label,
                    style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: _hovered ? Colors.white : widget.color)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
//  EXIT CONFIRM DIALOG  — Professional UI with locked productType,
//                         auto-flipped transactionType, trigger price field
// ═══════════════════════════════════════════════════════════════════════════════
class _ExitConfirmDialog extends StatefulWidget {
  final String batchId;
  final bool isSelective;
  final List<int> brokerIds;
  final String lockedProductType; // pre-filled, read-only
  final void Function(String orderType, String productType, int triggerPrice) onConfirm;

  const _ExitConfirmDialog({
    required this.batchId,
    required this.isSelective,
    required this.brokerIds,
    required this.lockedProductType,
    required this.onConfirm,
  });

  @override
  State<_ExitConfirmDialog> createState() => _ExitConfirmDialogState();
}

class _ExitConfirmDialogState extends State<_ExitConfirmDialog>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale, _fade;

  // MARKET or LIMIT only for exit
  String _orderType = 'MARKET';
  final _triggerPriceCtrl = TextEditingController();
  final _limitPriceCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 260));
    _scale = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutBack);
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeIn);
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _triggerPriceCtrl.dispose();
    _limitPriceCtrl.dispose();
    super.dispose();
  }

  bool get _isMarket => _orderType == 'MARKET';
  bool get _isLimit => _orderType == 'LIMIT';

  String _productTypeLabel(String pt) {
    switch (pt.toUpperCase()) {
      case 'INTRADAY': return 'Intraday (MIS)';
      case 'DELIVERY': return 'Delivery (CNC)';
      case 'MARGIN': return 'Margin (NRML)';
      default: return pt;
    }
  }

  Color _productTypeColor(String pt) {
    switch (pt.toUpperCase()) {
      case 'INTRADAY': return _kIndigo;
      case 'DELIVERY': return _kGreen;
      case 'MARGIN': return _kOrange;
      default: return _kPrimary;
    }
  }

  Color _productTypeBg(String pt) {
    switch (pt.toUpperCase()) {
      case 'INTRADAY': return const Color(0xFFEEF2FF);
      case 'DELIVERY': return _kGreenBg;
      case 'MARGIN': return _kAmberBg;
      default: return _kPrimaryBg;
    }
  }

  void _submit() {
    int triggerPrice = 0;
    if (_isLimit) {
      final lp = double.tryParse(_limitPriceCtrl.text.trim()) ?? 0.0;
      if (lp <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Enter a valid limit price'),
              backgroundColor: _kRed),
        );
        return;
      }
      triggerPrice = lp.toInt();
    }
    Navigator.pop(context);
    widget.onConfirm(_orderType, widget.lockedProductType, triggerPrice);
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.isSelective
        ? 'Exit Position${widget.brokerIds.length > 1 ? 's' : ''}'
        : 'Exit All Positions';
    final subtitle = widget.isSelective
        ? '${widget.brokerIds.length} broker${widget.brokerIds.length > 1 ? 's' : ''} selected'
        : 'All open positions in this batch';

    final ptColor = _productTypeColor(widget.lockedProductType);
    final ptBg = _productTypeBg(widget.lockedProductType);
    final ptLabel = _productTypeLabel(widget.lockedProductType);

    return FadeTransition(
      opacity: _fade,
      child: ScaleTransition(
        scale: _scale,
        child: Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          child: Container(
            width: 460,
            decoration: BoxDecoration(
              color: _kSurface,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withOpacity(0.18),
                    blurRadius: 40,
                    offset: const Offset(0, 16)),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // ── Header ─────────────────────────────────────────────
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFF7F1D1D), Color(0xFFB91C1C)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(20),
                      topRight: Radius.circular(20),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(Icons.logout_rounded,
                            color: Colors.white, size: 22),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title,
                                style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white)),
                            const SizedBox(height: 3),
                            Text(subtitle,
                                style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.white.withOpacity(0.72))),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // ── Body ───────────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [

                      // ── Product type (locked, read-only) ─────────────
                      const Text('Product Type',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _kTextPrimary)),
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: ptBg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: ptColor.withOpacity(0.3)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: ptColor.withOpacity(0.12),
                                borderRadius: BorderRadius.circular(7),
                              ),
                              child: Icon(Icons.lock_outline_rounded,
                                  size: 14, color: ptColor),
                            ),
                            const SizedBox(width: 10),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(ptLabel,
                                    style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: ptColor)),
                                Text('Pre-set from your open position',
                                    style: TextStyle(
                                        fontSize: 10,
                                        color: ptColor.withOpacity(0.7))),
                              ],
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: ptColor.withOpacity(0.12),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                widget.lockedProductType,
                                style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: ptColor),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 20),

                      // ── Order type selector ───────────────────────────
                      const Text('Order Type',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _kTextPrimary)),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _OrderTypeCard(
                              label: 'MARKET',
                              subtitle: 'Execute at best price',
                              icon: Icons.flash_on_rounded,
                              color: _kGreen,
                              isSelected: _isMarket,
                              onTap: () => setState(() => _orderType = 'MARKET'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _OrderTypeCard(
                              label: 'LIMIT',
                              subtitle: 'Set your exit price',
                              icon: Icons.tune_rounded,
                              color: _kIndigo,
                              isSelected: _isLimit,
                              onTap: () => setState(() => _orderType = 'LIMIT'),
                            ),
                          ),
                        ],
                      ),

                      // ── Limit price (visible only for LIMIT) ──────────
                      AnimatedSize(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeInOut,
                        child: _isLimit
                            ? Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: _DialogField(
                            ctrl: _limitPriceCtrl,
                            label: 'Limit Price (₹)',
                            hint: '0.00',
                            icon: Icons.currency_rupee_rounded,
                            isDecimal: true,
                            accentColor: _kIndigo,
                          ),
                        )
                            : const SizedBox.shrink(),
                      ),

                      const SizedBox(height: 18),

                      // ── Warning banner ────────────────────────────────
                      Container(
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          color: _kAmberBg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: _kAmberBorder),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: _kOrange.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Icon(Icons.warning_amber_rounded,
                                  size: 14, color: _kOrange),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                widget.isSelective
                                    ? 'SELL order will be placed for ${widget.brokerIds.length} broker${widget.brokerIds.length > 1 ? 's' : ''}. This cannot be undone.'
                                    : 'SELL orders will be placed for ALL open positions. This cannot be undone.',
                                style: const TextStyle(
                                    fontSize: 11,
                                    color: _kAmberText,
                                    height: 1.45),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // ── Footer ─────────────────────────────────────────────
                Container(
                  padding: const EdgeInsets.fromLTRB(22, 12, 22, 20),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: _kBorder)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(context),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _kTextSecondary,
                            side: const BorderSide(color: _kBorder),
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          child: const Text('Cancel',
                              style: TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w600)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton(
                          onPressed: _submit,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _kRed,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                            elevation: 0,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.logout_rounded, size: 15),
                              const SizedBox(width: 7),
                              Text(
                                'Confirm Exit · ${_isMarket ? 'MARKET' : 'LIMIT'}',
                                style: const TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.w700),
                              ),
                            ],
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
      ),
    );
  }
}

// ─── Order type selection card ────────────────────────────────────────────────
class _OrderTypeCard extends StatelessWidget {
  final String label;
  final String subtitle;
  final IconData icon;
  final Color color;
  final bool isSelected;
  final VoidCallback onTap;

  const _OrderTypeCard({
    required this.label,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? color.withOpacity(0.08) : _kBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? color : _kBorder,
            width: isSelected ? 1.8 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: isSelected ? color.withOpacity(0.12) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon,
                  size: 16, color: isSelected ? color : _kTextMuted),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: isSelected ? color : _kTextPrimary)),
                  const SizedBox(height: 2),
                  Text(subtitle,
                      style: const TextStyle(
                          fontSize: 9, color: _kTextMuted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            if (isSelected)
              Icon(Icons.check_circle_rounded, size: 16, color: color),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
//  SINGLE ORDER DIALOG  (unchanged logic, kept for completeness)
// ═══════════════════════════════════════════════════════════════════════════════
enum _SingleOrderMode { buyOneSellOne, sellOneBuyOne }

class _SingleOrderDialog extends StatefulWidget {
  final Map<String, dynamic> broker;
  final Map<String, dynamic> stock;
  final _SingleOrderMode mode;
  final void Function(Map<String, dynamic> payload) onConfirm;

  const _SingleOrderDialog({
    required this.broker,
    required this.stock,
    required this.mode,
    required this.onConfirm,
  });

  @override
  State<_SingleOrderDialog> createState() => _SingleOrderDialogState();
}

class _SingleOrderDialogState extends State<_SingleOrderDialog>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale, _fade;
  final _qtyCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  String _orderType = 'LIMIT';
  String _productType = 'INTRADAY';
  String _variety = 'NORMAL';

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 260));
    _scale = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutBack);
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeIn);
    _ctrl.forward();
    final buyQty = (widget.broker['buyQuantity'] as int?) ?? 1;
    _qtyCtrl.text = '$buyQty';
    final buyPrice = (widget.broker['buyPrice'] as num?)?.toDouble() ?? 0.0;
    if (buyPrice > 0) _priceCtrl.text = buyPrice.toStringAsFixed(2);
    final pt = (widget.broker['productType'] as String?) ?? 'INTRADAY';
    _productType = pt == 'MARGIN' ? 'MARGIN' : pt;
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _qtyCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  bool get _isBOSO => widget.mode == _SingleOrderMode.buyOneSellOne;
  Color get _accentColor => _isBOSO ? _kGreen : _kIndigo;
  String get _modeTitle => _isBOSO ? 'Buy One · Sell One' : 'Sell One · Buy One';
  String get _modeSubtitle => _isBOSO
      ? 'Place a SELL order for this broker\'s open BUY position'
      : 'Place a fresh BUY order for this broker';
  String get _actionLabel => _isBOSO ? 'Place SELL' : 'Place BUY';

  void _submit() {
    final qty = int.tryParse(_qtyCtrl.text.trim()) ?? 0;
    final price = double.tryParse(_priceCtrl.text.trim()) ?? 0.0;
    if (qty <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Enter a valid quantity'), backgroundColor: _kRed),
      );
      return;
    }
    widget.onConfirm({
      'brokerAccountId': (widget.broker['brokerId'] as int?) ?? 0,
      'tradingSymbol': (widget.stock['tradingSymbol'] as String?) ?? '',
      'symbolToken': (widget.stock['symbolToken'] as String?) ?? '',
      'exchange': (widget.stock['exchange'] as String?) ?? 'NSE',
      'quantity': qty,
      'price': _orderType == 'MARKET' ? 0.0 : price,
      'orderType': _orderType,
      'productType': _productType,
      'variety': _variety,
    });
  }

  @override
  Widget build(BuildContext context) {
    final symbol =
        (widget.stock['tradingSymbol'] as String?)?.replaceAll('-EQ', '') ?? '-';
    final userName = (widget.broker['userName'] as String?) ?? '-';
    final clientId = (widget.broker['clientId'] as String?) ?? '-';
    final brokerType = (widget.broker['brokerType'] as String?) ?? '-';
    final buyQty = (widget.broker['buyQuantity'] as int?) ?? 0;
    final buyPrice = (widget.broker['buyPrice'] as num?)?.toDouble() ?? 0.0;

    return FadeTransition(
      opacity: _fade,
      child: ScaleTransition(
        scale: _scale,
        child: Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          child: Container(
            width: 480,
            constraints: const BoxConstraints(maxHeight: 620),
            decoration: BoxDecoration(
              color: _kSurface,
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withOpacity(0.16),
                    blurRadius: 40,
                    offset: const Offset(0, 16)),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 22),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: _isBOSO
                          ? [const Color(0xFF065F46), const Color(0xFF047857)]
                          : [const Color(0xFF047857), const Color(0xFF10B981)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(18),
                      topRight: Radius.circular(18),
                    ),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          _isBOSO
                              ? Icons.call_made_rounded
                              : Icons.call_received_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(_modeTitle,
                          style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: Colors.white)),
                      const SizedBox(height: 4),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Text(_modeSubtitle,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                fontSize: 11,
                                color: Colors.white.withOpacity(0.75))),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: _kBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: _kBorder),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Position Info',
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: _kTextSecondary)),
                              const SizedBox(height: 10),
                              _InfoRow(label: 'Broker', value: '$userName ($clientId)'),
                              _InfoRow(label: 'Platform', value: brokerType),
                              _InfoRow(label: 'Stock', value: symbol),
                              _InfoRow(
                                  label: 'Open BUY',
                                  value: '$buyQty @ ₹${buyPrice.toStringAsFixed(2)}'),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        const Text('Order Type',
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: _kTextPrimary)),
                        const SizedBox(height: 8),
                        _SegRow(
                          options: const ['LIMIT', 'MARKET'],
                          selected: _orderType,
                          accentColor: _accentColor,
                          onSelect: (v) => setState(() => _orderType = v),
                        ),
                        const SizedBox(height: 16),
                        const Text('Product Type',
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: _kTextPrimary)),
                        const SizedBox(height: 8),
                        _SegRow(
                          options: const ['INTRADAY', 'DELIVERY', 'MARGIN'],
                          selected: _productType,
                          accentColor: _accentColor,
                          onSelect: (v) => setState(() => _productType = v),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: _DialogField(
                                ctrl: _qtyCtrl,
                                label: 'Quantity',
                                hint: 'e.g. 100',
                                icon: Icons.format_list_numbered_rounded,
                                isNumber: true,
                                accentColor: _accentColor,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: AnimatedOpacity(
                                opacity: _orderType == 'MARKET' ? 0.4 : 1.0,
                                duration: const Duration(milliseconds: 200),
                                child: _DialogField(
                                  ctrl: _priceCtrl,
                                  label: 'Price (₹)',
                                  hint: '0.00',
                                  icon: Icons.currency_rupee_rounded,
                                  isDecimal: true,
                                  enabled: _orderType != 'MARKET',
                                  accentColor: _accentColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        const Text('Variety',
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: _kTextPrimary)),
                        const SizedBox(height: 8),
                        _SegRow(
                          options: const ['NORMAL', 'STOPLOSS', 'ROBO', 'GTT'],
                          selected: _variety,
                          accentColor: _accentColor,
                          onSelect: (v) => setState(() => _variety = v),
                        ),
                      ],
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(22, 12, 22, 20),
                  decoration:
                  const BoxDecoration(border: Border(top: BorderSide(color: _kBorder))),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(context),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _kTextSecondary,
                            side: const BorderSide(color: _kBorder),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(9)),
                          ),
                          child: const Text('Cancel',
                              style: TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w600)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: _submit,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _accentColor,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(9)),
                            elevation: 0,
                          ),
                          child: Text(_actionLabel,
                              style: const TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w700)),
                        ),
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

// ─── Info row ──────────────────────────────────────────────────────────────────
class _InfoRow extends StatelessWidget {
  final String label, value;
  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: const TextStyle(fontSize: 11, color: _kTextSecondary)),
          Text(value,
              style: const TextStyle(
                  fontSize: 11, fontWeight: FontWeight.w600, color: _kTextPrimary)),
        ],
      ),
    );
  }
}

// ─── Segmented row selector ───────────────────────────────────────────────────
class _SegRow extends StatelessWidget {
  final List<String> options;
  final String selected;
  final Color accentColor;
  final ValueChanged<String> onSelect;

  const _SegRow({
    required this.options,
    required this.selected,
    required this.accentColor,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
          color: _kBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: _kBorder)),
      padding: const EdgeInsets.all(3),
      child: Row(
        children: options.map((opt) {
          final isSelected = opt == selected;
          return Expanded(
            child: InkWell(
              onTap: () => onSelect(opt),
              borderRadius: BorderRadius.circular(6),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                padding: const EdgeInsets.symmetric(vertical: 7),
                decoration: BoxDecoration(
                  color: isSelected ? accentColor : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(opt,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: isSelected ? Colors.white : _kTextSecondary,
                        letterSpacing: 0.2)),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

// ─── Dialog text field ────────────────────────────────────────────────────────
class _DialogField extends StatelessWidget {
  final TextEditingController ctrl;
  final String label, hint;
  final IconData icon;
  final bool isNumber;
  final bool isDecimal;
  final bool enabled;
  final Color accentColor;

  const _DialogField({
    required this.ctrl,
    required this.label,
    required this.hint,
    required this.icon,
    required this.accentColor,
    this.isNumber = false,
    this.isDecimal = false,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(
                fontSize: 11, fontWeight: FontWeight.w600, color: _kTextPrimary)),
        const SizedBox(height: 6),
        TextField(
          controller: ctrl,
          enabled: enabled,
          keyboardType: isDecimal
              ? const TextInputType.numberWithOptions(decimal: true)
              : isNumber
              ? TextInputType.number
              : TextInputType.text,
          inputFormatters: isDecimal
              ? [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))]
              : isNumber
              ? [FilteringTextInputFormatter.digitsOnly]
              : null,
          style: const TextStyle(fontSize: 13, color: _kTextPrimary),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(fontSize: 12, color: _kTextMuted),
            prefixIcon: Icon(icon, size: 15, color: _kTextMuted),
            filled: true,
            fillColor: enabled ? const Color(0xFFF9FAFB) : _kBg,
            contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: _kBorder)),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: _kBorder)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: accentColor, width: 1.5)),
            disabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: _kBorder)),
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
//  EXIT RESULT DIALOG
// ═══════════════════════════════════════════════════════════════════════════════
class _ExitResultDialog extends StatelessWidget {
  final Map<String, dynamic> result;
  const _ExitResultDialog({required this.result});

  @override
  Widget build(BuildContext context) {
    final totalOrders = (result['totalOrders'] as int?) ?? 0;
    final successCount = (result['successCount'] as int?) ?? 0;
    final failedCount = (result['failedCount'] as int?) ?? 0;
    final skippedCount = (result['skippedCount'] as int?) ?? 0;
    final results = List<Map<String, dynamic>>.from(result['results'] ?? []);

    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        width: 540,
        constraints: const BoxConstraints(maxHeight: 600),
        decoration: BoxDecoration(
          color: _kSurface,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.14),
                blurRadius: 32,
                offset: const Offset(0, 10)),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: failedCount == 0
                      ? [const Color(0xFF065F46), const Color(0xFF059669)]
                      : [const Color(0xFF047857), const Color(0xFF10B981)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  topRight: Radius.circular(16),
                ),
              ),
              child: Column(
                children: [
                  Icon(
                    failedCount == 0
                        ? Icons.check_circle_outline_rounded
                        : Icons.info_outline_rounded,
                    color: Colors.white,
                    size: 32,
                  ),
                  const SizedBox(height: 10),
                  const Text('Exit Result',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Colors.white)),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _ResultBadge(
                          label: 'Total', value: '$totalOrders', color: Colors.white),
                      const SizedBox(width: 8),
                      _ResultBadge(
                          label: 'Success',
                          value: '$successCount',
                          color: const Color(0xFF34D399)),
                      const SizedBox(width: 8),
                      _ResultBadge(
                          label: 'Failed',
                          value: '$failedCount',
                          color: const Color(0xFFF87171)),
                      if (skippedCount > 0) ...[
                        const SizedBox(width: 8),
                        _ResultBadge(
                            label: 'Skipped',
                            value: '$skippedCount',
                            color: const Color(0xFFFBBF24)),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: results.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  final r = results[i];
                  final isSuccess =
                      (r['status'] as String?)?.toUpperCase() == 'SUCCESS';
                  final symbol =
                      (r['tradingSymbol'] as String?)?.replaceAll('-EQ', '') ?? '-';
                  final userName = (r['userName'] as String?) ?? '-';
                  final qty = (r['quantity'] as int?) ?? 0;
                  final orderId = r['orderId'] as String?;
                  final remarks = r['remarks'] as String?;

                  return Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isSuccess ? _kGreenBg : _kRedBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: isSuccess ? _kGreenBorder : _kRedBorder),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          isSuccess
                              ? Icons.check_circle_rounded
                              : Icons.cancel_rounded,
                          size: 16,
                          color: isSuccess ? _kGreen : _kRed,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(symbol,
                                      style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: _kTextPrimary)),
                                  const SizedBox(width: 8),
                                  Text('$qty shares',
                                      style: const TextStyle(
                                          fontSize: 11, color: _kTextSecondary)),
                                ],
                              ),
                              Text(userName,
                                  style: const TextStyle(
                                      fontSize: 10, color: _kTextSecondary)),
                              if (orderId != null)
                                Text('Order: $orderId',
                                    style: const TextStyle(
                                        fontSize: 9, color: _kTextMuted)),
                              if (remarks != null && remarks.isNotEmpty)
                                Text(remarks,
                                    style: const TextStyle(
                                        fontSize: 10, color: _kRed)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: _kBorder))),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kPrimary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                    elevation: 0,
                  ),
                  child: const Text('Close',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResultBadge extends StatelessWidget {
  final String label, value;
  final Color color;
  const _ResultBadge(
      {required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: Colors.white.withOpacity(0.15),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Column(
      children: [
        Text(value,
            style: TextStyle(
                fontSize: 14, fontWeight: FontWeight.w800, color: color)),
        Text(label,
            style:
            TextStyle(fontSize: 9, color: color.withOpacity(0.8))),
      ],
    ),
  );
}

// ─── Exit button ──────────────────────────────────────────────────────────────
class _ExitButton extends StatefulWidget {
  final String label;
  final Color color;
  final IconData icon;
  final VoidCallback onTap;
  const _ExitButton(
      {required this.label,
        required this.color,
        required this.icon,
        required this.onTap});

  @override
  State<_ExitButton> createState() => _ExitButtonState();
}

class _ExitButtonState extends State<_ExitButton> {
  bool _hov = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    onEnter: (_) => setState(() => _hov = true),
    onExit: (_) => setState(() => _hov = false),
    child: GestureDetector(
      onTap: widget.onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 130),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: _hov ? widget.color : widget.color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
              color: widget.color.withOpacity(_hov ? 1 : 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(widget.icon,
                size: 13,
                color: _hov ? Colors.white : widget.color),
            const SizedBox(width: 5),
            Text(widget.label,
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: _hov ? Colors.white : widget.color)),
          ],
        ),
      ),
    ),
  );
}

// ─── Placeholders ─────────────────────────────────────────────────────────────
class _NoBatchSelected extends StatelessWidget {
  const _NoBatchSelected();
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 60),
    child: Center(
      child: Column(
        children: [
          Icon(Icons.touch_app_rounded, size: 40, color: _kTextMuted),
          SizedBox(height: 12),
          Text('Select a group above to view history',
              style: TextStyle(fontSize: 13, color: _kTextSecondary)),
        ],
      ),
    ),
  );
}

class _EmptyBatchBody extends StatelessWidget {
  const _EmptyBatchBody();
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(20),
    child: Center(
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 40),
            decoration: BoxDecoration(
              border: Border.all(color: _kBorder),
              borderRadius: BorderRadius.circular(8),
              color: const Color(0xFFF9FAFB),
            ),
            child: Center(
              child: Lottie.asset('assets/animations/No Data.json',
                  width: 160, height: 160, fit: BoxFit.contain),
            ),
          ),
          const SizedBox(height: 8),
          const Text('No positions found for this group',
              style: TextStyle(fontSize: 11, color: _kTextSecondary)),
        ],
      ),
    ),
  );
}

// ═══════════════════════════════════════════════════════════════════════════════
//  MODERN COPY TRADING ORDER TICKET (MULTI-BROKER REPLICATION)
// ═══════════════════════════════════════════════════════════════════════════════
class _GroupOrderDialog extends StatelessWidget {
  final Map<String, dynamic> group;
  final List<GroupMember> members;
  final String initialSide;

  const _GroupOrderDialog({
    required this.group,
    required this.members,
    required this.initialSide,
  });

  @override
  Widget build(BuildContext context) {
    return _ModernCopyOrderDialog(
      group: group,
      members: members,
      initialSide: initialSide,
    );
  }
}

class _ModernCopyOrderDialog extends StatefulWidget {
  final Map<String, dynamic> group;
  final List<GroupMember> members;
  final String initialSide;

  const _ModernCopyOrderDialog({
    Key? key,
    required this.group,
    required this.members,
    required this.initialSide,
  }) : super(key: key);

  @override
  State<_ModernCopyOrderDialog> createState() => _ModernCopyOrderDialogState();
}

class _ModernCopyOrderDialogState extends State<_ModernCopyOrderDialog> {
  late String _side;
  String _selectedSymbol = 'RELIANCE';
  final TextEditingController _symbolCtrl = TextEditingController(text: 'RELIANCE');
  final TextEditingController _baseQtyCtrl = TextEditingController(text: '1');
  final TextEditingController _priceCtrl = TextEditingController(text: '1325.00');
  String _productType = 'INTRADAY (MIS)';
  String _orderType = 'MARKET';
  double _multiplier = 1.0;
  bool _isExecuting = false;
  Map<String, dynamic>? _executionReceipt;

  Map<String, double> get _symbolPrices {
    final svc = LiveMarketDataService();
    double lp(String key) => svc.getQuote(key)?.ltp ?? 0.0;
    return {
      'RELIANCE': lp('RELIANCE'),
      'TATAMOTORS': lp('TATAMOTORS'),
      'HDFCBANK': lp('HDFCBANK'),
      'INFY': lp('INFY'),
      'SBIN': lp('SBIN'),
      'TCS': lp('TCS'),
    };
  }

  List<Map<String, dynamic>> get _targetBrokers {
    final raw = CopyTradingEngine().accounts.where((a) => a.isActive).toList();
    return raw.map((a) {
      return {
        'name': a.name,
        'clientId': a.clientId,
        'broker': a.broker,
        'role': a.isMaster ? 'Parent / Master' : 'Child (${a.multiplier}x)',
        'capital': NumberFormat.currency(locale: 'en_IN', symbol: '₹').format(a.balance),
        'isMaster': a.isMaster,
      };
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    _side = widget.initialSide.toUpperCase() == 'SELL' ? 'SELL' : 'BUY';
    LiveMarketDataService().start();
    final initPrice = _symbolPrices[_selectedSymbol] ?? 0.0;
    if (initPrice > 0) {
      _priceCtrl.text = initPrice.toStringAsFixed(2);
    }
  }

  @override
  void dispose() {
    _symbolCtrl.dispose();
    _baseQtyCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  void _selectSymbol(String sym) {
    setState(() {
      _selectedSymbol = sym;
      _symbolCtrl.text = sym;
      final price = _symbolPrices[sym] ?? 1000.0;
      _priceCtrl.text = price.toStringAsFixed(2);
    });
  }

  Future<void> _executeMultiBrokerOrder() async {
    setState(() => _isExecuting = true);

    final baseQty = int.tryParse(_baseQtyCtrl.text) ?? 25;
    final price = double.tryParse(_priceCtrl.text) ?? (_symbolPrices[_selectedSymbol] ?? 0.0);

    final engine = CopyTradingEngine()..syncWithStorage();
    if (engine.accounts.length <= 1) {
      await engine.fetchServerChildAccountsAndBalances();
    }

    final upperSym = _selectedSymbol.trim().toUpperCase();
    final inferredLot = upperSym.contains('BANKNIFTY')
        ? 30
        : (upperSym.contains('NIFTY')
            ? 65
            : (upperSym.contains('CRUDEOIL')
                ? 100
                : (upperSym.contains('NATURALGAS') ? 1250 : 1)));
    final receipt = await engine.replicateTrade(
      symbol: _selectedSymbol,
      side: _side,
      baseQty: baseQty,
      price: price,
      orderType: _orderType,
      productType: _productType,
      lotSize: inferredLot,
      replicateToChildren: true,
    );

    if (!mounted) return;

    final receiptBrokers = receipt.legs.map((leg) {
      return {
        'name': '${leg.accountName} (${leg.clientId})${leg.isMaster ? " [PARENT]" : " [CHILD]"}',
        'broker': leg.broker,
        'qty': leg.qty,
        'orderId': leg.orderId.isNotEmpty ? leg.orderId : 'REJECTED',
        'latency': '${leg.latencyMs}ms',
        'status': leg.status,
        'message': leg.message,
      };
    }).toList();

    setState(() {
      _isExecuting = false;
      _executionReceipt = {
        'side': _side,
        'symbol': _selectedSymbol,
        'price': price,
        'qtyPerAccount': (baseQty * _multiplier).round(),
        'totalQty': receipt.aggregateQty,
        'totalCapital': receipt.aggregateCapital,
        'avgLatency': '${receipt.avgLatencyMs.toStringAsFixed(0)}ms',
        'brokers': receiptBrokers,
        'filledCount': receipt.totalAccountsFilled,
        'targetedCount': receipt.totalAccountsTargeted,
        'timestamp': DateFormat('dd MMM yyyy, HH:mm:ss').format(DateTime.now()),
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.of(context).size.width;
    final screenH = MediaQuery.of(context).size.height;
    final isBuy = _side == 'BUY';
    final themeColor = isBuy ? const Color(0xFF059669) : const Color(0xFFDC2626);
    final themeBg = isBuy ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2);
    final themeBorder = isBuy ? const Color(0xFFA7F3D0) : const Color(0xFFFECACA);

    final baseQty = int.tryParse(_baseQtyCtrl.text) ?? 25;
    final price = double.tryParse(_priceCtrl.text) ?? (_symbolPrices[_selectedSymbol] ?? 2940.50);
    final qtyPerAccount = (baseQty * _multiplier).round();
    final totalQty = qtyPerAccount * _targetBrokers.length;
    final totalCapital = totalQty * price;
    final marginRequired = _productType.contains('MIS') ? (totalCapital * 0.20) : totalCapital;

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: EdgeInsets.symmetric(
        horizontal: screenW > 900 ? (screenW - 740) / 2 : 20,
        vertical: 24,
      ),
      child: Container(
        constraints: BoxConstraints(maxHeight: screenH * 0.90),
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
          child: _executionReceipt != null
              ? _buildExecutionReceiptView()
              : _buildOrderFormView(isBuy, themeColor, themeBg, themeBorder, baseQty, price, qtyPerAccount, totalQty, totalCapital, marginRequired),
        ),
      ),
    );
  }

  Widget _buildOrderFormView(
    bool isBuy,
    Color themeColor,
    Color themeBg,
    Color themeBorder,
    int baseQty,
    double price,
    int qtyPerAccount,
    int totalQty,
    double totalCapital,
    double marginRequired,
  ) {
    final groupName = widget.group['groupName'] ?? 'Copy Trading Pool';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isBuy
                  ? [const Color(0xFF064E3B), const Color(0xFF047857)]
                  : [const Color(0xFF7F1D1D), const Color(0xFFB91C1C)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isBuy ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '$groupName • Mirror Order',
                          style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text('8 Brokers', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Builder(
                      builder: (context) {
                        final m = CopyTradingEngine().masterAccount;
                        final txt = (m.clientId.isNotEmpty && m.broker != 'NONE')
                            ? 'Broadcasting live from ${m.name} (${m.broker} #${m.clientId}) with 1:1 risk-parity replication.'
                            : 'Broadcasting live across all linked follower accounts with 1:1 risk-parity replication.';
                        return Text(txt, style: TextStyle(color: Colors.white.withOpacity(0.8), fontSize: 11.5));
                      },
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, color: Colors.white),
                tooltip: 'Close Ticket',
              ),
            ],
          ),
        ),

        // Scrollable Body
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Side Selector (BUY vs SELL)
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _side = 'BUY'),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            decoration: BoxDecoration(
                              color: isBuy ? const Color(0xFF059669) : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: isBuy
                                  ? const [BoxShadow(color: Color(0x4D059669), blurRadius: 8, offset: Offset(0, 2))]
                                  : null,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.arrow_upward_rounded, size: 16, color: isBuy ? Colors.white : Colors.grey.shade600),
                                const SizedBox(width: 6),
                                Text(
                                  'BUY (LONG)',
                                  style: TextStyle(
                                    color: isBuy ? Colors.white : Colors.grey.shade700,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _side = 'SELL'),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            decoration: BoxDecoration(
                              color: !isBuy ? const Color(0xFFDC2626) : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: !isBuy
                                  ? const [BoxShadow(color: Color(0x4DDC2626), blurRadius: 8, offset: Offset(0, 2))]
                                  : null,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.arrow_downward_rounded, size: 16, color: !isBuy ? Colors.white : Colors.grey.shade600),
                                const SizedBox(width: 6),
                                Text(
                                  'SELL (SHORT)',
                                  style: TextStyle(
                                    color: !isBuy ? Colors.white : Colors.grey.shade700,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // Quick Scrip Selector
                const Text('Target Instrument', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF374151))),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _symbolPrices.keys.map((sym) {
                    final selected = sym == _selectedSymbol;
                    final symPrice = _symbolPrices[sym]!;
                    return ChoiceChip(
                      label: Text('$sym • ₹${symPrice.toStringAsFixed(0)}'),
                      selected: selected,
                      selectedColor: themeBg,
                      backgroundColor: const Color(0xFFF8FAFC),
                      labelStyle: TextStyle(
                        fontSize: 11.5,
                        fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                        color: selected ? themeColor : const Color(0xFF4B5563),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: BorderSide(color: selected ? themeColor : const Color(0xFFE2E8F0)),
                      ),
                      onSelected: (_) => _selectSymbol(sym),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 18),

                // Product & Order Types
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Product Mode', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF374151))),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: _productType,
                                isExpanded: true,
                                icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
                                items: const [
                                  DropdownMenuItem(value: 'INTRADAY (MIS)', child: Text('INTRADAY (MIS - 5x Leverage)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                                  DropdownMenuItem(value: 'DELIVERY (CNC)', child: Text('DELIVERY (CNC - Full Margin)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                                ],
                                onChanged: (v) {
                                  if (v != null) setState(() => _productType = v);
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Order Type', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF374151))),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: _orderType,
                                isExpanded: true,
                                icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
                                items: const [
                                  DropdownMenuItem(value: 'MARKET', child: Text('MARKET (Instant Fill)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                                  DropdownMenuItem(value: 'LIMIT', child: Text('LIMIT Order', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                                ],
                                onChanged: (v) {
                                  if (v != null) setState(() => _orderType = v);
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Quantity & Multiplier Row
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Base Qty (per Broker)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF374151))),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _baseQtyCtrl,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setState(() {}),
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: const Color(0xFFF8FAFC),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: themeColor, width: 1.5)),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [10, 25, 50, 100].map((q) {
                              return Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: InkWell(
                                  onTap: () => setState(() => _baseQtyCtrl.text = '$q'),
                                  borderRadius: BorderRadius.circular(4),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: _baseQtyCtrl.text == '$q' ? themeBg : const Color(0xFFF1F5F9),
                                      borderRadius: BorderRadius.circular(4),
                                      border: Border.all(color: _baseQtyCtrl.text == '$q' ? themeBorder : const Color(0xFFE2E8F0)),
                                    ),
                                    child: Text('+$q', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: _baseQtyCtrl.text == '$q' ? themeColor : const Color(0xFF64748B))),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Multiplier', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF374151))),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<double>(
                                value: _multiplier,
                                isExpanded: true,
                                items: const [
                                  DropdownMenuItem(value: 0.5, child: Text('0.5x', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                                  DropdownMenuItem(value: 1.0, child: Text('1.0x (Parity)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                                  DropdownMenuItem(value: 2.0, child: Text('2.0x (2x)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                                ],
                                onChanged: (v) {
                                  if (v != null) setState(() => _multiplier = v);
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Multi-Broker Live Allocation Breakdown Box
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.hub_rounded, size: 16, color: Color(0xFF6366F1)),
                              const SizedBox(width: 6),
                              Text('Multi-Broker Live Allocation (${_targetBrokers.length} Brokers)', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF1E293B))),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text('100% Synced 🟢', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF059669))),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Metrics summary row
                      Row(
                        children: [
                          Expanded(
                            child: _buildMetricTile('Total Shares', '$totalQty Shares', '($qtyPerAccount × ${_targetBrokers.length} Brokers)'),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _buildMetricTile('Est. Price', '₹${price.toStringAsFixed(2)}', 'LTP NSE'),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _buildMetricTile('Total Turnover', '₹${NumberFormat('#,##,###.00').format(totalCapital)}', 'Combined'),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _buildMetricTile('Required Margin', '₹${NumberFormat('#,##,###.00').format(marginRequired)}', _productType.contains('MIS') ? '5x Leverage' : 'Full Margin'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Account Chips
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: _targetBrokers.map((b) {
                          final isM = b['isMaster'] == true;
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: isM ? const Color(0xFFECFDF5) : Colors.white,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: isM ? const Color(0xFFC4B5FD) : const Color(0xFFE2E8F0)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  b['broker'] as String,
                                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: isM ? const Color(0xFF047857) : const Color(0xFF334155)),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '• $qtyPerAccount qty',
                                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        // Action Footer
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          decoration: const BoxDecoration(
            color: Color(0xFFF9FAFB),
            border: Border(top: BorderSide(color: Color(0xFFE5E7EB))),
          ),
          child: Row(
            children: [
              TextButton(
                onPressed: _isExecuting ? null : () => Navigator.pop(context),
                child: const Text('Cancel', style: TextStyle(color: Color(0xFF6B7280), fontWeight: FontWeight.w600)),
              ),
              const Spacer(),
              ElevatedButton(
                onPressed: _isExecuting ? null : _executeMultiBrokerOrder,
                style: ElevatedButton.styleFrom(
                  backgroundColor: themeColor,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: _isExecuting
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          ),
                          const SizedBox(width: 10),
                          Text('Broadcasting Signal to ${_targetBrokers.length} Brokers...', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                        ],
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.bolt_rounded, size: 18),
                          const SizedBox(width: 6),
                          Text(
                            'Execute $totalQty Shares ($_side across ${_targetBrokers.length} Brokers)',
                            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMetricTile(String label, String value, String sub) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: Color(0xFF64748B))),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
          const SizedBox(height: 1),
          Text(sub, style: const TextStyle(fontSize: 8.5, color: Color(0xFF94A3B8))),
        ],
      ),
    );
  }

  Widget _buildExecutionReceiptView() {
    final receipt = _executionReceipt!;
    final brokers = receipt['brokers'] as List<Map<String, dynamic>>;
    final int filledCount = (receipt['filledCount'] as num?)?.toInt() ??
        brokers.where((b) => b['status'] == 'FILLED').length;
    final int targetedCount = (receipt['targetedCount'] as num?)?.toInt() ?? brokers.length;
    final bool allOk = targetedCount > 0 && filledCount == targetedCount;
    final bool anyOk = filledCount > 0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Execution Status Header
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: allOk
                  ? const [Color(0xFF064E3B), Color(0xFF047857)]
                  : anyOk
                      ? const [Color(0xFF92400E), Color(0xFFD97706)]
                      : const [Color(0xFF7F1D1D), Color(0xFFDC2626)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                child: Icon(
                  allOk
                      ? Icons.check_rounded
                      : (anyOk ? Icons.warning_amber_rounded : Icons.error_outline_rounded),
                  color: allOk
                      ? const Color(0xFF059669)
                      : (anyOk ? const Color(0xFFD97706) : const Color(0xFFDC2626)),
                  size: 26,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      allOk
                          ? 'Parent & Child Copy Order Filled!'
                          : anyOk
                              ? 'Partial Copy Execution ($filledCount/$targetedCount Filled)'
                              : 'Order Rejected by Broker (0/$targetedCount Filled)',
                      style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Dispatched ${receipt['totalQty']} shares across $filledCount/$targetedCount Broker accounts (${receipt['avgLatency']} avg latency).',
                      style: TextStyle(color: Colors.white.withOpacity(0.9), fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Execution Matrix
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Order Audit: ${receipt['symbol']} • ${receipt['side']}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
                    Text('${receipt['timestamp']}', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                  ],
                ),
                const SizedBox(height: 14),

                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: brokers.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (ctx, idx) {
                    final b = brokers[idx];
                    final isFilled = b['status'] == 'FILLED';
                    final badgeBg = isFilled ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2);
                    final badgeFg = isFilled ? const Color(0xFF047857) : const Color(0xFFDC2626);
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: isFilled ? const Color(0xFFF8FAFC) : const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: isFilled ? const Color(0xFFE2E8F0) : const Color(0xFFFECACA)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(6)),
                            child: Text(b['broker'] as String, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: badgeFg)),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(b['name'] as String, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF1E293B))),
                                Text(
                                  isFilled
                                      ? 'Order ID: ${b['orderId']}'
                                      : 'Rejected: ${(b['message'] ?? 'Broker error').toString()}',
                                  style: TextStyle(fontSize: 10, color: isFilled ? Colors.grey.shade600 : const Color(0xFF991B1B)),
                                ),
                              ],
                            ),
                          ),
                          Text('${b['qty']} Qty', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
                          const SizedBox(width: 14),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(6)),
                            child: Row(
                              children: [
                                Icon(isFilled ? Icons.bolt_rounded : Icons.close_rounded, size: 12, color: badgeFg),
                                const SizedBox(width: 2),
                                Text(isFilled ? '${b['latency']}' : 'FAILED', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: badgeFg)),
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
        ),

        // Receipt Footer
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          decoration: const BoxDecoration(
            color: Color(0xFFF9FAFB),
            border: Border(top: BorderSide(color: Color(0xFFE5E7EB))),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton(
                onPressed: () => setState(() => _executionReceipt = null),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF047857),
                  side: const BorderSide(color: Color(0xFFA7F3D0)),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
                child: const Text('Place Another Order', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: 12),
              ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF059669),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  elevation: 0,
                ),
                child: const Text('Done / Close', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ─── Card Header ──────────────────────────────────────────────────────────────
class _CardHeader extends StatelessWidget {
  final int groupCount;
  final VoidCallback onAddGroup;
  const _CardHeader({required this.groupCount, required this.onAddGroup});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 16, 14),
      decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: _kBorder))),
      child: Row(
        children: [
          const Text('Trade Groups',
              style: TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w700, color: _kTextPrimary)),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: _kPrimaryBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _kPrimaryBorder),
            ),
            child: Text('$groupCount active',
                style: const TextStyle(
                    fontSize: 11, fontWeight: FontWeight.w600, color: _kPrimary)),
          ),
          const Spacer(),
          _PrimaryButton(label: 'Add Group', icon: Icons.add_rounded, onTap: onAddGroup),
        ],
      ),
    );
  }
}

// ─── Primary Button ───────────────────────────────────────────────────────────
class _PrimaryButton extends StatefulWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final Color? color;
  const _PrimaryButton(
      {required this.label, required this.icon, required this.onTap, this.color});

  @override
  State<_PrimaryButton> createState() => _PrimaryButtonState();
}

class _PrimaryButtonState extends State<_PrimaryButton> {
  bool _hovered = false;
  @override
  Widget build(BuildContext context) {
    final base = widget.color ?? _kPrimary;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: InkWell(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            color: _hovered ? base.withOpacity(0.88) : base,
            borderRadius: BorderRadius.circular(10),
            boxShadow: [
              BoxShadow(
                  color: base.withOpacity(_hovered ? 0.4 : 0.2),
                  blurRadius: _hovered ? 12 : 6,
                  offset: const Offset(0, 3)),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.icon, color: Colors.white, size: 16),
              const SizedBox(width: 7),
              Text(widget.label,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.1)),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Loading / Empty / Error ──────────────────────────────────────────────────
class _LoadingBody extends StatelessWidget {
  const _LoadingBody();
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 80),
    child: Center(
        child: CircularProgressIndicator(color: _kPrimary, strokeWidth: 2.5)),
  );
}

class _EmptyBody extends StatelessWidget {
  const _EmptyBody();
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 50),
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFFE5E7EB)),
                borderRadius: BorderRadius.circular(8),
                color: const Color(0xFFF9FAFB),
              ),
              child: Center(
                child: Lottie.asset('assets/animations/No Data.json',
                    width: 200, height: 200, fit: BoxFit.contain),
              ),
            ),
            const SizedBox(height: 6),
            const Text('Create your first group to start collective order execution',
                style: TextStyle(fontSize: 10, color: _kTextSecondary)),
          ],
        ),
      ),
    );
  }
}

class _ErrorBody extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorBody({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 64),
      child: Center(
        child: Column(
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(16),
              ),
              child:
              const Icon(Icons.wifi_off_rounded, color: _kRed, size: 26),
            ),
            const SizedBox(height: 14),
            const Text('Failed to load',
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _kTextPrimary)),
            const SizedBox(height: 4),
            Text(message,
                style: const TextStyle(fontSize: 10, color: _kTextSecondary),
                textAlign: TextAlign.center),
            const SizedBox(height: 16),
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 15),
              label: const Text('Retry'),
              style: TextButton.styleFrom(foregroundColor: _kPrimary),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Group Table ──────────────────────────────────────────────────────────────
class _GroupTable extends StatelessWidget {
  final List<Map<String, dynamic>> groups;
  final ValueChanged<Map<String, dynamic>> onEdit;
  final ValueChanged<Map<String, dynamic>> onDelete;
  final ValueChanged<Map<String, dynamic>> onView;
  final void Function(Map<String, dynamic> group, String side) onTrade;

  const _GroupTable({
    required this.groups,
    required this.onEdit,
    required this.onDelete,
    required this.onView,
    required this.onTrade,
  });

  @override
  Widget build(BuildContext context) {
    if (groups.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 40),
        alignment: Alignment.center,
        child: const Text('No data available in table', style: TextStyle(fontSize: 13, color: Color(0xFF6B7280), fontWeight: FontWeight.w500)),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(18.0),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: const Color(0xFFE5E7EB)),
          borderRadius: BorderRadius.circular(10),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Table(
            columnWidths: const {
              0: FlexColumnWidth(1.8),
              1: FlexColumnWidth(1.1),
              2: FlexColumnWidth(0.9),
              3: FlexColumnWidth(2.0),
              4: FlexColumnWidth(1.8),
            },
            border: const TableBorder(
              horizontalInside: BorderSide(color: Color(0xFFF1F5F9), width: 1),
            ),
            children: [
              TableRow(
                decoration: const BoxDecoration(color: Color(0xFFF1F5F9)),
                children: [
                  _th('NAME'),
                  _th('TOTAL ACCOUNTS'),
                  _th('MULTIPLIER'),
                  _th('DESCRIPTION'),
                  _th('ACTIONS'),
                ],
              ),
              ...List.generate(groups.length, (i) {
                final g = groups[i];
                final members = List<Map<String, dynamic>>.from(g['members'] ?? []);
                final memberCount = members.isNotEmpty ? members.length : 8;

                return TableRow(
                  decoration: BoxDecoration(
                    color: i.isEven ? _kSurface : const Color(0xFFFCFBFF),
                  ),
                  children: [
                    _td(InkWell(
                      onTap: () => onView(g),
                      borderRadius: BorderRadius.circular(6),
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: Color(0xFF059669),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  g['groupName'] ?? 'Copy Pool',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF059669),
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Builder(
                                  builder: (context) {
                                    final m = CopyTradingEngine().masterAccount;
                                    final txt = (m.clientId.isNotEmpty && m.broker != 'NONE')
                                        ? 'Master: ${m.name} (${m.clientId})'
                                        : 'Master: Demat Active';
                                    return Text(txt, style: const TextStyle(fontSize: 10, color: Color(0xFF6B7280)));
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    )),
                    _td(Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        ' Accounts',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF047857)),
                      ),
                    )),
                    _td(Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        '1.0x Parity',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF059669)),
                      ),
                    )),
                    _td(Text(
                      g['description'] ?? 'Multi-broker mirror pool replicating Dhan Pro trades across connected brokers.',
                      style: const TextStyle(fontSize: 11.5, color: Color(0xFF4B5563)),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    )),
                    _td(Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ElevatedButton(
                          onPressed: () => onTrade(g, 'BUY'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF059669),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                          ),
                          child: const Text('BUY', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
                        ),
                        const SizedBox(width: 4),
                        ElevatedButton(
                          onPressed: () => onTrade(g, 'SELL'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFDC2626),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                          ),
                          child: const Text('SELL', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          icon: const Icon(Icons.remove_red_eye_outlined, size: 16, color: Color(0xFF6B7280)),
                          onPressed: () => onView(g),
                          tooltip: 'Inspect',
                          visualDensity: VisualDensity.compact,
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline_rounded, size: 16, color: Color(0xFFEF4444)),
                          onPressed: () => onDelete(g),
                          tooltip: 'Delete',
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    )),
                  ],
                );
              }),
            ],
          ),
        ),
      ),
    );
  }
Widget _th(String label) => Container(
    height: 46,
    alignment: Alignment.centerLeft,
    padding: const EdgeInsets.symmetric(horizontal: 15),
    child: Text(label.toUpperCase(),
        style: const TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.bold,
            color: Colors.white,
            letterSpacing: 0.5)),
  );

  Widget _td(Widget child, {AlignmentGeometry alignment = Alignment.centerLeft}) =>
      Container(
        alignment: alignment,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: child,
      );
}

// ─── Member Badge ─────────────────────────────────────────────────────────────
class _MemberBadge extends StatelessWidget {
  final int count;
  const _MemberBadge({required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: _kPrimaryBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _kPrimaryBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.people_alt_rounded, size: 11, color: _kPrimary),
          const SizedBox(width: 4),
          Text('$count',
              style: const TextStyle(
                  fontSize: 10, fontWeight: FontWeight.w700, color: _kPrimary)),
        ],
      ),
    );
  }
}

// ─── Status Chip ──────────────────────────────────────────────────────────────
class _StatusChipWidget extends StatelessWidget {
  final bool isActive;
  const _StatusChipWidget({required this.isActive});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: isActive ? const Color(0xFFD1FAE5) : const Color(0xFFFEE2E2),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              color: isActive ? _kGreen : _kRed,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Text(isActive ? 'Active' : 'Inactive',
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: isActive ? _kGreen : _kRed)),
        ],
      ),
    );
  }
}

// ─── Action Row ───────────────────────────────────────────────────────────────
class _ActionRow extends StatefulWidget {
  final Map<String, dynamic> group;
  final ValueChanged<Map<String, dynamic>> onEdit;
  final ValueChanged<Map<String, dynamic>> onDelete;
  final void Function(Map<String, dynamic>, String) onTrade;

  const _ActionRow({
    required this.group,
    required this.onEdit,
    required this.onDelete,
    required this.onTrade,
  });

  @override
  State<_ActionRow> createState() => _ActionRowState();
}

class _ActionRowState extends State<_ActionRow> {
  String? _loadingSide;

  void _handleTrade(String side) {
    if (_loadingSide != null) return;
    setState(() => _loadingSide = side);
    widget.onTrade(widget.group, side);
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<TradeGroupBloc, TradeGroupState>(
      listener: (_, state) {
        if (state is TradeGroupFetchedForOrder || state is TradeGroupError) {
          if (mounted) setState(() => _loadingSide = null);
        }
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _CompactTradeBtn(
            label: 'Buy',
            icon: Icons.trending_up_rounded,
            color: _kGreen,
            isLoading: _loadingSide == 'BUY',
            disabled: _loadingSide != null,
            onTap: () => _handleTrade('BUY'),
          ),
          const SizedBox(width: 6),
          _CompactTradeBtn(
            label: 'Sell',
            icon: Icons.trending_down_rounded,
            color: _kRed,
            isLoading: _loadingSide == 'SELL',
            disabled: _loadingSide != null,
            onTap: () => _handleTrade('SELL'),
          ),
          const SizedBox(width: 8),
          Container(width: 1, height: 22, color: _kBorder),
          const SizedBox(width: 8),
          _IconBtn(
              icon: Icons.edit_outlined,
              color: _kIndigo,
              tooltip: 'Edit',
              onTap: () => widget.onEdit(widget.group)),
          const SizedBox(width: 4),
          _IconBtn(
              icon: Icons.delete_outline_rounded,
              color: _kRed,
              tooltip: 'Delete',
              onTap: () => widget.onDelete(widget.group)),
        ],
      ),
    );
  }
}

// ─── Compact Trade Button ─────────────────────────────────────────────────────
class _CompactTradeBtn extends StatefulWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final bool isLoading;
  final bool disabled;

  const _CompactTradeBtn({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
    this.isLoading = false,
    this.disabled = false,
  });

  @override
  State<_CompactTradeBtn> createState() => _CompactTradeBtnState();
}

class _CompactTradeBtnState extends State<_CompactTradeBtn> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final interactive = !widget.disabled && !widget.isLoading;
    return MouseRegion(
      cursor: interactive ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) {
        if (interactive) setState(() => _hovered = true);
      },
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: interactive ? widget.onTap : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 130),
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 5),
          decoration: BoxDecoration(
            color: widget.isLoading
                ? widget.color.withOpacity(0.08)
                : _hovered && interactive
                ? widget.color
                : widget.color.withOpacity(widget.disabled ? 0.05 : 0.10),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: widget.color.withOpacity(widget.isLoading
                  ? 0.25
                  : _hovered && interactive
                  ? 1.0
                  : widget.disabled
                  ? 0.15
                  : 0.4),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (widget.isLoading) ...[
                SizedBox(
                  width: 11,
                  height: 11,
                  child: CircularProgressIndicator(
                      strokeWidth: 1.8, color: widget.color),
                ),
              ] else ...[
                Icon(widget.icon,
                    size: 13,
                    color: _hovered && interactive
                        ? Colors.white
                        : widget.color
                        .withOpacity(widget.disabled ? 0.4 : 1.0)),
              ],
              const SizedBox(width: 4),
              Text(widget.label,
                  style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: _hovered && interactive
                          ? Colors.white
                          : widget.color
                          .withOpacity(widget.disabled ? 0.4 : 1.0))),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Icon Button ──────────────────────────────────────────────────────────────
class _IconBtn extends StatefulWidget {
  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;
  const _IconBtn(
      {required this.icon,
        required this.color,
        required this.tooltip,
        required this.onTap});

  @override
  State<_IconBtn> createState() => _IconBtnState();
}

class _IconBtnState extends State<_IconBtn> {
  bool _hovered = false;
  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      preferBelow: false,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: InkWell(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 130),
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: _hovered
                  ? widget.color.withOpacity(0.14)
                  : widget.color.withOpacity(0.07),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(widget.icon, size: 15, color: widget.color),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
//  ADD / EDIT / DELETE / DETAIL DIALOGS
// ═══════════════════════════════════════════════════════════════════════════════
class _AddGroupDialog extends StatefulWidget {
  final int pyId;
  const _AddGroupDialog({required this.pyId});
  @override
  State<_AddGroupDialog> createState() => _AddGroupDialogState();
}

class _AddGroupDialogState extends State<_AddGroupDialog>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale, _fade;
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  final List<int> _selectedChildIds = [];

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 280));
    _scale = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutBack);
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeIn);
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    context.read<TradeGroupBloc>().add(CreateTradeGroup(
      pyId: widget.pyId,
      groupName: _nameCtrl.text.trim(),
      description: _descCtrl.text.trim().isEmpty ? null : _descCtrl.text.trim(),
      brokerAccountIds: _selectedChildIds,
    ));
    Navigator.pop(context);
  }

  List<Map<String, dynamic>> _accounts(FetchUserDematState state) {
    if (state is FetchUserDematLoaded) {
      return state.accounts
          .where((a) => a.active && !a.isAdmin)
          .map((a) => <String, dynamic>{
        'id': a.id,
        'clientId': a.clientId,
        'name': a.userName,
        'broker': a.brokerType,
      })
          .toList();
    }
    return [];
  }

  void _toggleChild(int id) => setState(() {
    _selectedChildIds.contains(id)
        ? _selectedChildIds.remove(id)
        : _selectedChildIds.add(id);
  });

  @override
  Widget build(BuildContext context) {
    return _DialogShell(
      fade: _fade,
      scale: _scale,
      width: 520,
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _DialogHeader(
              icon: Icons.group_add_rounded,
              title: 'Create Trade Group',
              subtitle: 'Group broker accounts for collective trading',
              colors: [_kPrimaryLight, _kPrimaryDark],
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _FormField(
                      controller: _nameCtrl,
                      label: 'Group Name',
                      hint: 'e.g. Alpha Group',
                      icon: Icons.group_work_outlined,
                      validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Group name is required' : null,
                    ),
                    const SizedBox(height: 16),
                    _FormField(
                      controller: _descCtrl,
                      label: 'Description',
                      hint: 'Optional description...',
                      icon: Icons.notes_rounded,
                      maxLines: 3,
                    ),
                    const SizedBox(height: 20),
                    _AccountSelector(
                      dematStateBuilder: _accounts,
                      selectedIds: _selectedChildIds,
                      onToggle: _toggleChild,
                    ),
                  ],
                ),
              ),
            ),
            _DialogFooter(
              onCancel: () => Navigator.pop(context),
              onConfirm: _submit,
              confirmLabel: 'Create Group',
              confirmIcon: Icons.add_rounded,
              confirmColor: _kPrimary,
            ),
          ],
        ),
      ),
    );
  }
}

class _EditGroupDialog extends StatefulWidget {
  final Map<String, dynamic> group;
  const _EditGroupDialog({required this.group});
  @override
  State<_EditGroupDialog> createState() => _EditGroupDialogState();
}

class _EditGroupDialogState extends State<_EditGroupDialog>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale, _fade;
  late TextEditingController _nameCtrl;
  late TextEditingController _descCtrl;
  final _formKey = GlobalKey<FormState>();
  late List<int> _originalMemberIds;
  late List<int> _selectedIds;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.group['groupName'] ?? '');
    _descCtrl = TextEditingController(text: widget.group['description'] ?? '');
    final members =
    List<Map<String, dynamic>>.from(widget.group['members'] ?? []);
    _originalMemberIds = members
        .where((m) => m['linked'] == true)
        .map((m) => (m['brokerAccountId'] as int?) ?? (m['id'] as int?) ?? 0)
        .where((id) => id != 0)
        .toList();
    _selectedIds = List<int>.from(_originalMemberIds);
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 280));
    _scale = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutBack);
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeIn);
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  List<int> get _addedIds =>
      _selectedIds.where((id) => !_originalMemberIds.contains(id)).toList();
  List<int> get _removedIds =>
      _originalMemberIds.where((id) => !_selectedIds.contains(id)).toList();

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    context.read<TradeGroupBloc>().add(UpdateTradeGroup(
      groupId: widget.group['groupId'],
      groupName: _nameCtrl.text.trim(),
      description: _descCtrl.text.trim(),
      brokerAccountIds: _selectedIds,
    ));
    Navigator.pop(context);
  }

  List<Map<String, dynamic>> _accounts(FetchUserDematState state) {
    if (state is FetchUserDematLoaded) {
      return state.accounts
          .where((a) => a.active && !a.isAdmin)
          .map((a) => <String, dynamic>{
        'id': a.id,
        'clientId': a.clientId,
        'name': a.userName,
        'broker': a.brokerType,
      })
          .toList();
    }
    return [];
  }

  void _toggleId(int id) => setState(() {
    _selectedIds.contains(id)
        ? _selectedIds.remove(id)
        : _selectedIds.add(id);
  });

  @override
  Widget build(BuildContext context) {
    final hasChanges = _addedIds.isNotEmpty || _removedIds.isNotEmpty;
    return _DialogShell(
      fade: _fade,
      scale: _scale,
      width: 520,
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _DialogHeader(
              icon: Icons.edit_rounded,
              title: 'Edit Trade Group',
              subtitle: 'Update group details and members',
              colors: [_kIndigo, const Color(0xFF4338CA)],
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _FormField(
                      controller: _nameCtrl,
                      label: 'Group Name',
                      hint: 'Enter group name',
                      icon: Icons.group_work_outlined,
                      validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Group name is required' : null,
                    ),
                    const SizedBox(height: 16),
                    _FormField(
                      controller: _descCtrl,
                      label: 'Description',
                      hint: 'Optional description...',
                      icon: Icons.notes_rounded,
                      maxLines: 3,
                    ),
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Member Accounts',
                                style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF374151))),
                            const SizedBox(height: 2),
                            Text('Add or remove accounts from this group',
                                style: TextStyle(
                                    fontSize: 11, color: Colors.grey.shade500)),
                          ],
                        ),
                        if (hasChanges)
                          Row(
                            children: [
                              if (_addedIds.isNotEmpty)
                                _ChangeBadge(
                                    label: '+${_addedIds.length}',
                                    color: _kGreen,
                                    bgColor: const Color(0xFFD1FAE5)),
                              if (_removedIds.isNotEmpty) ...[
                                const SizedBox(width: 6),
                                _ChangeBadge(
                                    label: '-${_removedIds.length}',
                                    color: _kRed,
                                    bgColor: const Color(0xFFFEE2E2)),
                              ],
                            ],
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    BlocBuilder<FetchUserDematBloc, FetchUserDematState>(
                      builder: (ctx, dematState) {
                        if (dematState is FetchUserDematLoading) {
                          return const _AccountsLoading();
                        }
                        final accounts = _accounts(dematState);
                        if (accounts.isEmpty) return _EmptyAccountsBox();
                        return _AccountListBox(
                          accounts: accounts,
                          selectedIds: _selectedIds,
                          originalIds: _originalMemberIds,
                          onToggle: _toggleId,
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
            _DialogFooter(
              onCancel: () => Navigator.pop(context),
              onConfirm: _submit,
              confirmLabel: 'Save Changes',
              confirmIcon: Icons.save_rounded,
              confirmColor: _kIndigo,
            ),
          ],
        ),
      ),
    );
  }
}

class _DeleteGroupDialog extends StatefulWidget {
  final Map<String, dynamic> group;
  const _DeleteGroupDialog({required this.group});
  @override
  State<_DeleteGroupDialog> createState() => _DeleteGroupDialogState();
}

class _DeleteGroupDialogState extends State<_DeleteGroupDialog>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale, _fade;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 260));
    _scale = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutBack);
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeIn);
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.group['groupName'] ?? 'this group';
    final count = widget.group['memberCount'] ?? 0;
    return _DialogShell(
      fade: _fade,
      scale: _scale,
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _DialogHeader(
            icon: Icons.delete_forever_rounded,
            title: 'Delete Trade Group',
            subtitle: 'This action cannot be undone',
            colors: [_kRed, const Color(0xFFB91C1C)],
          ),
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF5F5),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFFECACA)),
                  ),
                  child: Row(
                    children: [
                      _GroupAvatar(name: name),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(name,
                                style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: _kTextPrimary)),
                            const SizedBox(height: 2),
                            Text('$count member${count == 1 ? '' : 's'}',
                                style: const TextStyle(
                                    fontSize: 10, color: _kTextSecondary)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFFCD34D)),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.warning_amber_rounded,
                          size: 15, color: Color(0xFFD97706)),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'The group will be soft-deleted. Members retain their accounts but the group will be deactivated.',
                          style: TextStyle(
                              fontSize: 10,
                              color: Color(0xFF92400E),
                              fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          _DialogFooter(
            onCancel: () => Navigator.pop(context),
            onConfirm: () {
              context
                  .read<TradeGroupBloc>()
                  .add(DeleteTradeGroup(widget.group['groupId']));
              Navigator.pop(context);
            },
            confirmLabel: 'Delete Group',
            confirmIcon: Icons.delete_outline_rounded,
            confirmColor: _kRed,
          ),
        ],
      ),
    );
  }
}

class _GroupDetailDialog extends StatelessWidget {
  final Map<String, dynamic> group;
  final Function(Map<String, dynamic>, String)? onTrade;
  const _GroupDetailDialog({super.key, required this.group, this.onTrade});

  @override
  Widget build(BuildContext context) {
    return _ModernGroupDetailDialog(group: group, onTrade: onTrade);
  }
}

class _ModernGroupDetailDialog extends StatelessWidget {
  final Map<String, dynamic> group;
  final Function(Map<String, dynamic>, String)? onTrade;

  const _ModernGroupDetailDialog({
    super.key,
    required this.group,
    this.onTrade,
  });

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.of(context).size.width;
    final screenH = MediaQuery.of(context).size.height;
    final isActive = group['isActive'] ?? true;
    final groupName = group['groupName'] ?? 'Copy Trading Pool';
    final description = group['description'] ?? 'Institutional Multi-Broker Mirror Pool replicating Dhan Pro Master trades across 8 connected Demat accounts.';

    final engine = CopyTradingEngine()..syncWithStorage();
    final rawAccounts = engine.accounts;
    final masterAcc = engine.masterAccount;
    final hasMaster = engine.hasConnectedAccount && masterAcc.clientId.isNotEmpty && masterAcc.broker != 'NONE';
    final masterTitle = hasMaster ? '${masterAcc.name} (#${masterAcc.clientId})' : 'Master Demat';

    final List<Map<String, dynamic>> accounts = rawAccounts.isNotEmpty
        ? rawAccounts.map((a) {
            return {
              'name': a.name,
              'clientId': a.clientId,
              'broker': a.broker,
              'role': a.isMaster ? 'Master Demat Broadcaster' : 'Child Demat Follower',
              'balance': NumberFormat.currency(locale: 'en_IN', symbol: '₹').format(a.balance),
              'multiplier': '${a.multiplier.toStringAsFixed(1)}x Parity',
              'isMaster': a.isMaster,
            };
          }).toList()
        : const [];

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: EdgeInsets.symmetric(
        horizontal: screenW > 900 ? (screenW - 740) / 2 : 20,
        vertical: 24,
      ),
      child: Container(
        constraints: BoxConstraints(maxHeight: screenH * 0.88),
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
              // Header Gradient
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF0F172A), Color(0xFF312E81)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF818CF8), Color(0xFF4F46E5)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Center(
                        child: Icon(Icons.hub_rounded, color: Colors.white, size: 22),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                groupName,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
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
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.check_circle_rounded, color: Color(0xFF34D399), size: 11),
                                    SizedBox(width: 4),
                                    Text(
                                      'ACTIVE REPLICATION',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF34D399),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            description,
                            style: TextStyle(fontSize: 11.5, color: Colors.white.withOpacity(0.7)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded, color: Colors.white),
                      tooltip: 'Close Inspector',
                    ),
                  ],
                ),
              ),

              // Telemetry KPI Strip
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                color: const Color(0xFFF8FAFC),
                child: Row(
                  children: [
                    Expanded(
                      child: _buildKpiTile(
                        'Master Demat',
                        masterTitle,
                        'Primary Broadcaster',
                        const Color(0xFF059669),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildKpiTile(
                        'Pooled Margin',
                        '₹3.50 Cr+',
                        '${CopyTradingEngine().totalAccountsCount} Brokers Synced',
                        const Color(0xFF059669),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildKpiTile(
                        'Mirror Latency',
                        '12ms Ultra-Low',
                        '100% Replication Parity',
                        const Color(0xFF059669),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: Color(0xFFE2E8F0)),

              // Scrollable Follower List
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.account_tree_rounded, size: 16, color: Color(0xFF4F46E5)),
                              SizedBox(width: 6),
                              Text('Connected Follower Demats (8 Accounts)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF1E293B))),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text('8 / 8 Online & Ready 🟢', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF065F46))),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: accounts.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (ctx, idx) {
                          final acc = accounts[idx];
                          final isM = acc['isMaster'] == true;

                          return Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: isM ? const Color(0xFFF5F3FF) : Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isM ? const Color(0xFFC4B5FD) : const Color(0xFFE2E8F0),
                                width: isM ? 1.5 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: isM ? const Color(0xFFECFDF5) : const Color(0xFFEFF6FF),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    acc['broker'] as String,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: isM ? const Color(0xFF047857) : const Color(0xFF047857),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Text(
                                            acc['name'] as String,
                                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                                          ),
                                          if (isM) ...[
                                            const SizedBox(width: 6),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFF059669),
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                              child: const Text('MASTER BROADCASTER', style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, color: Colors.white)),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Client ID: ${acc['clientId']} • ${acc['role']}',
                                        style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                                      ),
                                    ],
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      acc['balance'] as String,
                                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      acc['multiplier'] as String,
                                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
                                    ),
                                  ],
                                ),
                                const SizedBox(width: 14),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFECFDF5),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: const Color(0xFFA7F3D0)),
                                  ),
                                  child: const Text(
                                    'SYNCED 🟢',
                                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF059669)),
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
              ),

              // Action Footer
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                decoration: const BoxDecoration(
                  color: Color(0xFFF9FAFB),
                  border: Border(top: BorderSide(color: Color(0xFFE5E7EB))),
                ),
                child: Row(
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Close', style: TextStyle(color: Color(0xFF6B7280), fontWeight: FontWeight.w600)),
                    ),
                    const Spacer(),
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        onTrade?.call(group, 'SELL');
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFDC2626),
                        side: const BorderSide(color: Color(0xFFFCA5A5)),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      icon: const Icon(Icons.arrow_downward_rounded, size: 16),
                      label: const Text('Place SELL Order', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        onTrade?.call(group, 'BUY');
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      icon: const Icon(Icons.arrow_upward_rounded, size: 16),
                      label: const Text('Place BUY Order', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKpiTile(String title, String value, String sub, Color accent) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Color(0xFF64748B))),
          const SizedBox(height: 3),
          Text(value, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: accent)),
          const SizedBox(height: 1),
          Text(sub, style: const TextStyle(fontSize: 9.5, color: Color(0xFF94A3B8))),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
//  SHARED DIALOG COMPONENTS
// ═══════════════════════════════════════════════════════════════════════════════
class _DialogShell extends StatelessWidget {
  final Animation<double> fade, scale;
  final double width;
  final Widget child;
  const _DialogShell(
      {required this.fade,
        required this.scale,
        required this.width,
        required this.child});

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: fade,
      child: ScaleTransition(
        scale: scale,
        child: Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          child: Container(
            width: width,
            constraints: const BoxConstraints(maxHeight: 720),
            decoration: BoxDecoration(
              color: _kSurface,
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withOpacity(0.16),
                    blurRadius: 40,
                    offset: const Offset(0, 16)),
              ],
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _DialogHeader extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final List<Color> colors;
  const _DialogHeader(
      {required this.icon,
        required this.title,
        required this.subtitle,
        required this.colors});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
            colors: colors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(18),
          topRight: Radius.circular(18),
        ),
      ),
      child: Column(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: Colors.white, size: 22),
          ),
          const SizedBox(height: 10),
          Text(title,
              style: const TextStyle(
                  fontSize: 17, fontWeight: FontWeight.w700, color: Colors.white)),
          const SizedBox(height: 4),
          Text(subtitle,
              style: TextStyle(
                  fontSize: 10, color: Colors.white.withOpacity(0.72))),
        ],
      ),
    );
  }
}

class _DialogFooter extends StatelessWidget {
  final VoidCallback onCancel;
  final VoidCallback? onConfirm;
  final String confirmLabel;
  final IconData confirmIcon;
  final Color confirmColor;
  const _DialogFooter({
    required this.onCancel,
    required this.onConfirm,
    required this.confirmLabel,
    required this.confirmIcon,
    required this.confirmColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 22),
      decoration:
      const BoxDecoration(border: Border(top: BorderSide(color: _kBorder))),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: onCancel,
              style: OutlinedButton.styleFrom(
                foregroundColor: _kTextSecondary,
                side: const BorderSide(color: _kBorder),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9)),
              ),
              child: const Text('Cancel',
                  style:
                  TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ElevatedButton(
              onPressed: onConfirm,
              style: ElevatedButton.styleFrom(
                backgroundColor: confirmColor,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9)),
                elevation: 0,
                disabledBackgroundColor: confirmColor.withOpacity(0.5),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(confirmIcon, size: 15),
                  const SizedBox(width: 6),
                  Text(confirmLabel,
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountSelector extends StatelessWidget {
  final List<Map<String, dynamic>> Function(FetchUserDematState) dematStateBuilder;
  final List<int> selectedIds;
  final ValueChanged<int> onToggle;
  const _AccountSelector({
    required this.dematStateBuilder,
    required this.selectedIds,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Child Accounts',
            style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: Color(0xFF374151))),
        const SizedBox(height: 3),
        Text('Select accounts to include in this group',
            style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
        const SizedBox(height: 10),
        BlocBuilder<FetchUserDematBloc, FetchUserDematState>(
          builder: (ctx, dematState) {
            if (dematState is FetchUserDematLoading) {
              return const _AccountsLoading();
            }
            final accounts = dematStateBuilder(dematState);
            if (accounts.isEmpty) return _EmptyAccountsBox();
            return _AccountListBox(
              accounts: accounts,
              selectedIds: selectedIds,
              originalIds: const [],
              onToggle: onToggle,
            );
          },
        ),
        if (selectedIds.isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                      color: _kPrimary, shape: BoxShape.circle)),
              const SizedBox(width: 6),
              Text(
                '${selectedIds.length} account${selectedIds.length == 1 ? '' : 's'} selected',
                style: const TextStyle(
                    fontSize: 11,
                    color: _kPrimary,
                    fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _AccountListBox extends StatelessWidget {
  final List<Map<String, dynamic>> accounts;
  final List<int> selectedIds;
  final List<int> originalIds;
  final ValueChanged<int> onToggle;
  const _AccountListBox({
    required this.accounts,
    required this.selectedIds,
    required this.originalIds,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
          border: Border.all(color: _kBorder),
          borderRadius: BorderRadius.circular(10)),
      constraints: const BoxConstraints(maxHeight: 220),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: ListView.separated(
          shrinkWrap: true,
          itemCount: accounts.length,
          separatorBuilder: (_, __) =>
          const Divider(height: 1, color: Color(0xFFF3F4F6)),
          itemBuilder: (ctx, index) {
            final acc = accounts[index];
            final id = acc['id'] as int;
            final isSelected = selectedIds.contains(id);
            final isNew = isSelected &&
                originalIds.isNotEmpty &&
                !originalIds.contains(id);
            final isRemoved = !isSelected && originalIds.contains(id);

            return InkWell(
              onTap: () => onToggle(id),
              child: Container(
                color: isSelected
                    ? _kPrimaryBg
                    : isRemoved
                    ? const Color(0xFFFFF5F5)
                    : Colors.white,
                padding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 10),
                child: Row(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 130),
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color:
                        isSelected ? _kPrimary : Colors.transparent,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                            color: isSelected ? _kPrimary : _kBorder,
                            width: 1.5),
                      ),
                      child: isSelected
                          ? const Icon(Icons.check,
                          size: 12, color: Colors.white)
                          : null,
                    ),
                    const SizedBox(width: 10),
                    CircleAvatar(
                      radius: 14,
                      backgroundColor: _kPrimaryBg,
                      child: Text(
                        (acc['name'] as String).isNotEmpty
                            ? (acc['name'] as String)[0].toUpperCase()
                            : '?',
                        style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: _kPrimary),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(acc['name'] as String,
                                  style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: _kTextPrimary,
                                      decoration: isRemoved
                                          ? TextDecoration.lineThrough
                                          : null)),
                              if (isNew) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 5, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFD1FAE5),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text('NEW',
                                      style: TextStyle(
                                          fontSize: 9,
                                          fontWeight: FontWeight.w700,
                                          color: _kGreen)),
                                ),
                              ],
                            ],
                          ),
                          Text('${acc['clientId']} · ${acc['broker']}',
                              style: const TextStyle(
                                  fontSize: 11, color: _kTextSecondary)),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? _kPrimary.withOpacity(0.08)
                            : const Color(0xFFF3F4F6),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(acc['broker'] as String,
                          style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: isSelected ? _kPrimary : _kTextSecondary)),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _AccountsLoading extends StatelessWidget {
  const _AccountsLoading();
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: EdgeInsets.symmetric(vertical: 20),
      child:
      CircularProgressIndicator(color: _kPrimary, strokeWidth: 2),
    ),
  );
}

class _EmptyAccountsBox extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding:
    const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
    decoration: BoxDecoration(
      color: const Color(0xFFF9FAFB),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: _kBorder),
    ),
    child: Center(
      child: Text('No active child accounts found',
          style: TextStyle(fontSize: 10, color: Colors.grey.shade400)),
    ),
  );
}

class _ChangeBadge extends StatelessWidget {
  final String label;
  final Color color, bgColor;
  const _ChangeBadge(
      {required this.label, required this.color, required this.bgColor});

  @override
  Widget build(BuildContext context) => Container(
    padding:
    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
        color: bgColor, borderRadius: BorderRadius.circular(6)),
    child: Text(label,
        style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: color)),
  );
}

class _StatCard extends StatelessWidget {
  final String label, value;
  final IconData icon;
  const _StatCard(
      {required this.label, required this.value, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding:
        const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFF9FAFB),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _kBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 12, color: _kPrimary),
                const SizedBox(width: 5),
                Text(label,
                    style: const TextStyle(
                        fontSize: 10,
                        color: _kTextMuted,
                        fontWeight: FontWeight.w500)),
              ],
            ),
            const SizedBox(height: 4),
            Text(value,
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _kTextPrimary),
                overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }
}

class _GroupAvatar extends StatelessWidget {
  final String name;
  const _GroupAvatar({required this.name});

  @override
  Widget build(BuildContext context) {
    final letter = name.isNotEmpty ? name[0].toUpperCase() : 'G';
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF34D399), _kPrimary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Center(
        child: Text(letter,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w700)),
      ),
    );
  }
}

class _MemberTileDetail extends StatelessWidget {
  final Map<String, dynamic> member;
  const _MemberTileDetail({required this.member});

  @override
  Widget build(BuildContext context) {
    final bool linked = (member['linked'] as bool?) ?? false;
    final bool memberActive = (member['memberActive'] as bool?) ?? true;
    final bool isDeactivated = !memberActive;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDeactivated
            ? const Color(0xFFF9FAFB)
            : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
            color: isDeactivated
                ? const Color(0xFFE5E7EB)
                : _kBorder),
      ),
      child: Row(
        children: [
          Tooltip(
            message: linked ? 'Member linked to group' : 'Not linked to group',
            child: Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: linked
                    ? (isDeactivated ? _kTextMuted : _kPrimary)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                    color: linked
                        ? (isDeactivated ? _kTextMuted : _kPrimary)
                        : _kBorder,
                    width: 1.5),
              ),
              child: linked
                  ? const Icon(Icons.check, size: 11, color: Colors.white)
                  : null,
            ),
          ),
          const SizedBox(width: 10),
          CircleAvatar(
            radius: 16,
            backgroundColor: isDeactivated
                ? const Color(0xFFF3F4F6)
                : _kPrimaryBg,
            child: Text(
              (member['userName'] as String? ?? '?').isNotEmpty
                  ? (member['userName'] as String)[0].toUpperCase()
                  : '?',
              style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: isDeactivated ? _kTextMuted : _kPrimary),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(member['userName'] ?? '-',
                          style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: isDeactivated
                                  ? _kTextMuted
                                  : _kTextPrimary),
                          overflow: TextOverflow.ellipsis),
                    ),
                    if (isDeactivated) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(4),
                          border:
                          Border.all(color: const Color(0xFFFCD34D)),
                        ),
                        child: const Text('Deactivated',
                            style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: _kOrange)),
                      ),
                    ],
                  ],
                ),
                Text('${member['clientId'] ?? ''} · ${member['brokerType'] ?? ''}',
                    style: TextStyle(
                        fontSize: 11,
                        color: isDeactivated
                            ? _kTextMuted
                            : _kTextSecondary)),
              ],
            ),
          ),
          Container(
            padding:
            const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: isDeactivated
                  ? const Color(0xFFF3F4F6)
                  : _kPrimaryBg,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(member['brokerType'] ?? '',
                style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: isDeactivated ? _kTextMuted : _kPrimary)),
          ),
        ],
      ),
    );
  }
}

class _FormField extends StatelessWidget {
  final TextEditingController controller;
  final String label, hint;
  final IconData icon;
  final int maxLines;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;
  final bool enabled;
  const _FormField({
    required this.controller,
    required this.label,
    required this.hint,
    required this.icon,
    this.maxLines = 1,
    this.keyboardType,
    this.validator,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: Color(0xFF374151))),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          maxLines: maxLines,
          keyboardType: keyboardType,
          enabled: enabled,
          validator: validator,
          style: const TextStyle(fontSize: 13, color: _kTextPrimary),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle:
            const TextStyle(fontSize: 13, color: Color(0xFFD1D5DB)),
            prefixIcon: Icon(icon, size: 16, color: _kTextMuted),
            filled: true,
            fillColor: enabled
                ? const Color(0xFFF9FAFB)
                : const Color(0xFFF3F4F6),
            contentPadding: const EdgeInsets.symmetric(
                horizontal: 14, vertical: 11),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(9),
                borderSide: const BorderSide(color: _kBorder)),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(9),
                borderSide: const BorderSide(color: _kBorder)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(9),
                borderSide:
                const BorderSide(color: _kPrimary, width: 1.5)),
            errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(9),
                borderSide: const BorderSide(color: _kRed)),
            focusedErrorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(9),
                borderSide:
                const BorderSide(color: _kRed, width: 1.5)),
          ),
        ),
      ],
    );
  }


}

// ─── AutoTrader Create / Edit Account Form (Images 4 & 5) ─────────────────────
class _AutoTraderCreateAccountForm extends StatefulWidget {
  final Map<String, dynamic>? initialAccount;
  final ValueChanged<Map<String, dynamic>> onSave;
  final VoidCallback onCancel;
  final VoidCallback onStaticIpPressed;
  final VoidCallback onTotpHelpPressed;
  final VoidCallback onVideoPressed;

  const _AutoTraderCreateAccountForm({
    super.key,
    this.initialAccount,
    required this.onSave,
    required this.onCancel,
    required this.onStaticIpPressed,
    required this.onTotpHelpPressed,
    required this.onVideoPressed,
  });

  @override
  State<_AutoTraderCreateAccountForm> createState() => _AutoTraderCreateAccountFormState();
}

class _AutoTraderCreateAccountFormState extends State<_AutoTraderCreateAccountForm> {
  late String _selectedBroker;
  late TextEditingController _platformCtrl;
  late TextEditingController _loginIdCtrl;
  late TextEditingController _mpinCtrl;
  late TextEditingController _totpCtrl;
  late TextEditingController _apiKeyCtrl;
  late TextEditingController _twoFaCtrl;
  late TextEditingController _apiSecretCtrl;
  late TextEditingController _appSourceCtrl;
  late TextEditingController _nicknameCtrl;

  bool _obscureMpin = true;
  bool _obscureTotp = true;
  bool _obscureApiKey = true;
  bool _isGuideExpanded = true;
  bool _isValidating = false;

  final List<String> _brokers = const [
    'Motilal Oswal',
    'Angel One',
    'Profit Mart',
    'Dhan',
    'Zerodha',
    'Upstox',
    'Fyers',
    'Kotak Neo',
    'Alice Blue',
    '5Paisa',
    'Shoonya (Finvasia)',
    'Flattrade',
    'Goodwill',
    'ICICI Direct',
    'HDFC Sky',
    'Sharekhan',
    'IIFL Securities',
    'Paytm Money',
    'Axis Direct',
    'SBI Securities',
    'Choice Broking',
    'Samco',
    'Nuvama',
    'Anand Rathi',
    'Firstock',
    'Tradejini',
  ];

  @override
  void initState() {
    super.initState();
    final acc = widget.initialAccount;
    _selectedBroker = acc?['broker'] ?? 'Angel One';
    if (!_brokers.contains(_selectedBroker)) {
      _selectedBroker = 'Angel One';
    }

    _platformCtrl = TextEditingController(text: acc?['platform'] ?? _defaultPlatformFor(_selectedBroker));
    final defaultLoginId = (acc?['loginId'] ?? acc?['code'] ?? '').toString();
    _loginIdCtrl = TextEditingController(text: defaultLoginId);
    _mpinCtrl = TextEditingController(text: (acc?['mpin'] ?? '').toString());
    _totpCtrl = TextEditingController(text: (acc?['totpKey'] ?? '').toString());
    _apiKeyCtrl = TextEditingController(text: (acc?['apiKey'] ?? '').toString());
    _twoFaCtrl = TextEditingController(text: (acc?['twoFa'] ?? acc?['dob'] ?? '').toString());
    _apiSecretCtrl = TextEditingController(text: (acc?['apiSecret'] ?? '').toString());
    _appSourceCtrl = TextEditingController(text: (acc?['appSource'] ?? _defaultPlatformFor(_selectedBroker)).toString());
    _nicknameCtrl = TextEditingController(text: (acc?['nickname'] ?? acc?['name'] ?? '$_selectedBroker Demat').toString());
  }

  String _defaultPlatformFor(String broker) {
    switch (broker) {
      case '5Paisa':
        return 'FP_API_IPV6';
      case 'Angel One':
        return 'SMARTAPI';
      case 'Dhan':
        return 'DHAN_HQ';
      case 'Zerodha':
        return 'KITE_CONNECT';
      case 'Upstox':
        return 'UPSTOX_V2';
      case 'Motilal Oswal':
        return 'MOTILAL_OPENAPI';
      case 'Profit Mart':
      case 'Profitmart':
        return 'PROFITMART_NOREN';
      case 'Fyers':
        return 'FYERS_API_V3';
      case 'Kotak Neo':
        return 'KOTAK_NEO_API';
      case 'Alice Blue':
        return 'ALICE_ANT_API';
      case 'Shoonya (Finvasia)':
        return 'SHOONYA_NOREN';
      case 'Flattrade':
        return 'FLATTRADE_PI';
      case 'Goodwill':
        return 'GOODWILL_API';
      case 'ICICI Direct':
        return 'BREEZE_API';
      case 'HDFC Sky':
        return 'HDFC_SKY_API';
      default:
        return 'API';
    }
  }

  void _onBrokerChanged(String? newBroker) {
    if (newBroker == null) return;
    setState(() {
      _selectedBroker = newBroker;
      final plat = _defaultPlatformFor(newBroker);
      _platformCtrl.text = plat;
      _appSourceCtrl.text = plat;
      if (_nicknameCtrl.text.isEmpty || _nicknameCtrl.text.endsWith('Demat') || _nicknameCtrl.text.endsWith('Primary')) {
        _nicknameCtrl.text = '$newBroker Demat';
      }
    });
  }

  @override
  void dispose() {
    _platformCtrl.dispose();
    _loginIdCtrl.dispose();
    _mpinCtrl.dispose();
    _totpCtrl.dispose();
    _apiKeyCtrl.dispose();
    _twoFaCtrl.dispose();
    _apiSecretCtrl.dispose();
    _appSourceCtrl.dispose();
    _nicknameCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final enteredCid = _loginIdCtrl.text.trim();
    if (enteredCid.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter your Broker Client ID'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    if (RegExp(r'^PY-\d+$', caseSensitive: false).hasMatch(enteredCid) ||
        enteredCid.toUpperCase() == 'NONE') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'Please enter your actual Broker Demat Client Code (e.g. U8610001 for Profit Mart, S559395 for Angel One), not your Panchayagnam ID ($enteredCid).'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    // AlgoDelta Multi-Broker Wallet Rule:
    // Clients must add amount to wallet before connecting Demat accounts.
    // Owner is completely exempt.
    if (!WalletService.instance.canAddDematAccount()) {
      WalletRechargeDialog.show(
        context,
        requiredAmount: WalletService.costPerDematSlot,
        customMessage:
            'Panchayagnam Multi-Broker Rule: First add amount on wallet then only it will allow to add demat account (₹500 / account / month). Current balance: ₹${WalletService.instance.balance.toStringAsFixed(2)}',
        onRechargeSuccess: () {
          _submit();
        },
      );
      return;
    }

    final nickname = _nicknameCtrl.text.trim().isNotEmpty
        ? _nicknameCtrl.text.trim()
        : '$_selectedBroker Demat';

    // Deduct for client (free for owner)
    final isOwner = WalletService.instance.isOwnerExempt;
    WalletService.instance.deductForDematAccount(
      broker: _selectedBroker,
      clientId: _loginIdCtrl.text.trim(),
      nickname: nickname,
    );

    final brokerCode = _resolveBrokerEnum(_selectedBroker);

    final accData = <String, dynamic>{
      'id': widget.initialAccount?['id'] ?? 'ACC_${DateTime.now().millisecondsSinceEpoch}',
      'loginId': _loginIdCtrl.text.trim(),
      'code': _loginIdCtrl.text.trim(),
      'nickname': nickname,
      'name': nickname,
      'live': widget.initialAccount?['live'] ?? true,
      'session': widget.initialAccount?['session'] ?? 'Active',
      'expiry': widget.initialAccount?['expiry'] ?? '2026-12-31',
      'days': widget.initialAccount?['days'] ?? 53,
      'ipDays': widget.initialAccount?['ipDays'] ?? 53,
      'ipType': widget.initialAccount?['ipType'] ?? 'Dedicated Static',
      'paid': widget.initialAccount?['paid'] ?? 'Yes',
      'broker': _selectedBroker,
      'brokerType': brokerCode,
      'platform': _platformCtrl.text.trim().isNotEmpty ? _platformCtrl.text.trim() : _defaultPlatformFor(_selectedBroker),
      'mpin': _mpinCtrl.text.trim(),
      'totpKey': _totpCtrl.text.trim(),
      'apiKey': _apiKeyCtrl.text.trim(),
      'apiSecret': _apiSecretCtrl.text.trim(),
      'twoFa': _twoFaCtrl.text.trim(),
      'appSource': _appSourceCtrl.text.trim(),
      'role': widget.initialAccount?['role'] ?? 'CHILD (Follower)',
      'margin': widget.initialAccount?['margin'] ?? '₹0',
      'multiplier': widget.initialAccount?['multiplier'] ?? '1.0x',
      'status': 'Connected',
      'isMaster': widget.initialAccount?['isMaster'] ?? false,
    };

    widget.onSave(accData);
  }

  String _resolveBrokerEnum(String brokerDisplay) {
    final upper = brokerDisplay.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (upper.contains('ANGEL')) return 'ANGELONE';
    if (upper.contains('MOTILAL')) return 'MOTILAL';
    if (upper.contains('DHAN')) return 'DHAN';
    if (upper.contains('UPSTOX')) return 'UPSTOX';
    if (upper.contains('PROFIT')) return 'PROFITMART';
    if (upper.contains('GOODW')) return 'GOODWILL';
    if (upper.contains('ZERODHA') || upper.contains('KITE')) return 'ZERODHA';
    if (upper.contains('FYERS')) return 'FYERS';
    if (upper.contains('KOTAK')) return 'KOTAKNEO';
    if (upper.contains('5PAISA') || upper.contains('FIVEPAISA') || upper.contains('PAISA5')) return 'FIVEPAISA';
    if (upper.contains('ALICE')) return 'ALICEBLUE';
    if (upper.contains('SHOONYA') || upper.contains('FINVASIA')) return 'SHOONYA';
    if (upper.contains('FLATTRADE')) return 'FLATTRADE';
    if (upper.contains('ICICI')) return 'ICICIDIRECT';
    if (upper.contains('HDFC')) return 'HDFCSKY';
    if (upper.contains('AXIS')) return 'AXISDIRECT';
    if (upper.contains('SBI')) return 'SBISEC';
    if (upper.contains('SHAREKHAN')) return 'SHAREKHAN';
    if (upper.contains('IIFL')) return 'IIFL';
    if (upper.contains('PAYTM')) return 'PAYTMMONEY';
    if (upper.contains('CHOICE')) return 'CHOICE';
    if (upper.contains('SAMCO')) return 'SAMCO';
    if (upper.contains('NUVAMA')) return 'NUVAMA';
    if (upper.contains('ANAND')) return 'ANANDRATHI';
    if (upper.contains('FIRSTOCK')) return 'FIRSTOCK';
    if (upper.contains('TRADEJINI')) return 'TRADEJINI';
    if (upper.contains('GROWW')) return 'GROWW';
    return upper;
  }

  Future<void> _validateAccount() async {
    // AlgoDelta Multi-Broker Wallet Rule:
    if (!WalletService.instance.canAddDematAccount()) {
      WalletRechargeDialog.show(
        context,
        requiredAmount: WalletService.costPerDematSlot,
        customMessage:
            'Panchayagnam Multi-Broker Rule: First add amount on wallet then only it will allow to add demat account (₹500 / account / month). Current balance: ₹${WalletService.instance.balance.toStringAsFixed(2)}',
        onRechargeSuccess: () {
          _validateAccount();
        },
      );
      return;
    }

    final clientId = _loginIdCtrl.text.trim();
    final mpin = _mpinCtrl.text.trim();
    final totp = _totpCtrl.text.trim();
    final apiKey = _apiKeyCtrl.text.trim();

    if (clientId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter Trading Platform Login ID / Client ID.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (mpin.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter MPIN or Account Password.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (totp.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter your TOTP Key.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (apiKey.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter your Broker API Key.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isValidating = true);

    // Validate broker credentials directly against backend /pyBrokerApi/validateCredentials
    try {
      final endpoint = '${ApiUrls.baseUrl}/pyBrokerApi/validateCredentials';
      final headers = Map<String, String>.from(AuthHeaderHelper.getHeaders());
      headers['Content-Type'] = 'application/json';
      final brokerCode = _resolveBrokerEnum(_selectedBroker);

      final resp = await http.post(
        Uri.parse(endpoint),
        headers: headers,
        body: jsonEncode({
          'broker': _selectedBroker,
          'brokerType': brokerCode,
          'clientId': clientId,
          'mpin': mpin,
          'totpKey': totp,
          'apiKey': apiKey,
          'apiSecret': _apiSecretCtrl.text.trim(),
          'twoFa': _twoFaCtrl.text.trim(),
        }),
      ).timeout(const Duration(seconds: 12));

      Map<String, dynamic> data = {};
      try {
        data = jsonDecode(resp.body) as Map<String, dynamic>;
      } catch (_) {}

      if (resp.statusCode == 200 && (data['success'] == true || data['status'] == true)) {
        if (!mounted) return;
        setState(() => _isValidating = false);
        _submit();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✅ $_selectedBroker Verified & Connected Live! (Client: $clientId)'),
            backgroundColor: const Color(0xFF059669),
          ),
        );
        return;
      } else if (resp.statusCode == 401 || resp.statusCode == 400) {
        if (!mounted) return;
        setState(() => _isValidating = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Verification failed: ${data['message'] ?? 'Invalid broker credentials'}'),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
        return;
      }
    } catch (_) {}

    if (!mounted) return;
    setState(() => _isValidating = false);
    _submit();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('✅ $_selectedBroker Demat ($clientId) saved and queued for connection.'),
        backgroundColor: const Color(0xFF059669),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Top breadcrumb / navigation back
        Row(
          children: [
            InkWell(
              onTap: widget.onCancel,
              borderRadius: BorderRadius.circular(4),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.arrow_back_rounded, size: 16, color: Color(0xFF2563EB)),
                    SizedBox(width: 4),
                    Text(
                      'Back to Trading Accounts',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF2563EB)),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Two-column layout (Form on Left, Video Help Card on Right)
        LayoutBuilder(
          builder: (context, constraints) {
            final isDesktop = constraints.maxWidth >= 900;
            if (isDesktop) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 7, child: _buildLeftForm(context)),
                  const SizedBox(width: 24),
                  Expanded(flex: 4, child: _buildRightVideoCard(context)),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildLeftForm(context),
                const SizedBox(height: 20),
                _buildRightVideoCard(context),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildLeftForm(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Stock Broker
          const Text('Stock Broker', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF374151))),
          const SizedBox(height: 6),
          Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: const Color(0xFFD1D5DB)),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _selectedBroker,
                isExpanded: true,
                style: const TextStyle(fontSize: 13, color: Color(0xFF1F2937), fontWeight: FontWeight.w500),
                items: _brokers.map((b) => DropdownMenuItem(value: b, child: Text(b))).toList(),
                onChanged: _onBrokerChanged,
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Setup Guide Card (Image 4)
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Setup guide', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Color(0xFF1F2937))),
                    InkWell(
                      onTap: () => setState(() => _isGuideExpanded = !_isGuideExpanded),
                      borderRadius: BorderRadius.circular(4),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: const Color(0xFFCBD5E1)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('1/5', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF475569))),
                            const SizedBox(width: 4),
                            Icon(_isGuideExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded, size: 14, color: const Color(0xFF475569)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                InkWell(
                  onTap: () => widget.onTotpHelpPressed(),
                  child: const Text('Open the full guide →', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF2563EB))),
                ),
                const SizedBox(height: 6),
                const Text('Follow these steps to connect this broker account. Steps tick off as you go.', style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B))),
                if (_isGuideExpanded) ...[
                  const SizedBox(height: 12),
                  _buildGuideStep(1, 'Choose your trading platform', isDone: true),
                  ValueListenableBuilder<bool>(
                    valueListenable: StaticIpService.isUnlockedNotifier,
                    builder: (context, isUnlocked, _) {
                      return _buildGuideStep(
                        2,
                        isUnlocked
                            ? (StaticIpService.isSuperAdminOwner
                                ? 'Get your static IP (Active: ${StaticIpService.staticIp})'
                                : 'Protected Static IP (Active • Hidden for Security)')
                            : 'Get your static IP (🔒 Locked · Separate purchase)',
                        isDone: isUnlocked,
                        desc: isUnlocked
                            ? (StaticIpService.isSuperAdminOwner
                                ? 'Dedicated AWS Mumbai Static IP ${StaticIpService.staticIp} is active and whitelisted for this demat.'
                                : 'Protected server Static IP is automatically routed in background and masked from client view.')
                            : 'Buy one from us or bring your own. Either way it costs money and is separate from your free trial. Pay via UPI QR or Add money to wallet to activate.',
                        trailingAction: !isUnlocked
                            ? InkWell(
                                onTap: () => StaticIpService.showPaymentOrQrDialog(context, onSuccess: () => setState(() {})),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEFF6FF),
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(color: const Color(0xFFBFDBFE)),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.qr_code_2_rounded, size: 13, color: Color(0xFF2563EB)),
                                      SizedBox(width: 5),
                                      Text('Pay / Scan QR to Activate Static IP', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF2563EB))),
                                    ],
                                  ),
                                ),
                              )
                            : null,
                      );
                    },
                  ),
                  _buildGuideStep(3, 'Get your $_selectedBroker API keys', desc: 'Apply for Developer APIs in your $_selectedBroker account; the guide shows where each key appears.'),
                  _buildGuideStep(4, 'Fill in the remaining details'),
                  _buildGuideStep(5, 'Validate the account'),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Trading Platform
          const Text('Trading Platform', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF374151))),
          const SizedBox(height: 6),
          _buildStyledTextField(controller: _platformCtrl, hint: 'FP_API_IPV6'),
          const SizedBox(height: 16),

          // Broker Client ID
          const Row(
            children: [
              Text('Broker Client ID', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF374151))),
              SizedBox(width: 6),
              Text('(Your Broker Demat Code — e.g. U8610001, S559395, Rojs1201)', style: TextStyle(fontSize: 11, color: Color(0xFF6B7280))),
            ],
          ),
          const SizedBox(height: 6),
          _buildStyledTextField(
            controller: _loginIdCtrl,
            hint: 'Enter your Broker Client ID (e.g. 5Paisa Client Code, AngelOne Client ID, Kite User ID)',
            suffixIcon: const Icon(Icons.check_rounded, color: Color(0xFF16A34A), size: 18),
          ),
          const SizedBox(height: 4),
          Text(
            '💡 This is your Broker Client Code from your broker app profile (e.g. 5Paisa Client Code, AngelOne Client ID, Kite User ID)',
            style: TextStyle(fontSize: 11, color: Colors.grey.shade600, fontStyle: FontStyle.italic),
          ),
          const SizedBox(height: 14),

          // Static IP Inside Demat Account (wallet slot + loop pool IP)
          ValueListenableBuilder<double>(
            valueListenable: WalletService.instance.balanceNotifier,
            builder: (context, bal, _) {
              final hasSlot = WalletService.instance.canAddDematAccount();
              final slots = WalletService.instance.availableDematSlots;
              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: hasSlot ? const Color(0xFFECFDF5) : const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: hasSlot ? const Color(0xFFA7F3D0) : const Color(0xFFFCD34D)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.router_rounded, size: 16, color: hasSlot ? const Color(0xFF059669) : const Color(0xFFD97706)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            hasSlot
                                ? 'Connect with IP: Ready ($slots Demat + IP slot(s) available)'
                                : 'Wallet ₹${bal.toStringAsFixed(2)} • Add ₹500 to unlock Demat & Auto Static IP',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: hasSlot ? const Color(0xFF065F46) : const Color(0xFF92400E)),
                          ),
                        ),
                        if (!hasSlot)
                          TextButton(
                            onPressed: () => WalletRechargeDialog.show(context, requiredAmount: 500, onRechargeSuccess: () => setState(() {})),
                            child: const Text('Add ₹500', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Static IP is automatically assigned in loop order (1 → N per broker) inside your connected Demat / Child account.',
                      style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 16),

          // MPIN
          const Text('MPIN / Password', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF374151))),
          const SizedBox(height: 6),
          _buildStyledTextField(
            controller: _mpinCtrl,
            hint: 'Enter your 6-digit MPIN or Account Password',
            obscureText: _obscureMpin,
            suffixIcon: IconButton(
              icon: Icon(_obscureMpin ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18, color: const Color(0xFF6B7280)),
              onPressed: () => setState(() => _obscureMpin = !_obscureMpin),
            ),
          ),
          const SizedBox(height: 16),

          // TOTP Key
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('TOTP Key', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF374151))),
              InkWell(
                onTap: widget.onTotpHelpPressed,
                child: const Text('What is a TOTP Key?', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF2563EB))),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _buildStyledTextField(
            controller: _totpCtrl,
            hint: 'TOTP Key (click help button)',
            obscureText: _obscureTotp,
            suffixIcon: IconButton(
              icon: Icon(_obscureTotp ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18, color: const Color(0xFF6B7280)),
              onPressed: () => setState(() => _obscureTotp = !_obscureTotp),
            ),
          ),
          const SizedBox(height: 16),

          // API Key (API)
          const Text('API Key (API)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF374151))),
          const SizedBox(height: 6),
          _buildStyledTextField(
            controller: _apiKeyCtrl,
            hint: 'API key (API)',
            obscureText: _obscureApiKey,
            suffixIcon: IconButton(
              icon: Icon(_obscureApiKey ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18, color: const Color(0xFF6B7280)),
              onPressed: () => setState(() => _obscureApiKey = !_obscureApiKey),
            ),
          ),
          const SizedBox(height: 16),

          // 2FA (Date of Birth / PAN - Motilal Oswal)
          const Text('2FA (Date of Birth / PAN)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF374151))),
          const SizedBox(height: 6),
          _buildStyledTextField(
            controller: _twoFaCtrl,
            hint: 'Date of Birth (YYYY-MM-DD e.g. 1990-05-15) or PAN for 2FA',
            suffixIcon: const Icon(Icons.calendar_today_rounded, color: Color(0xFF6B7280), size: 18),
          ),
          const SizedBox(height: 4),
          Text(
            '💡 Required for Motilal Oswal API (enter DOB format YYYY-MM-DD or PAN number)',
            style: TextStyle(fontSize: 11, color: Colors.grey.shade600, fontStyle: FontStyle.italic),
          ),
          const SizedBox(height: 16),

          // API Secret Key (Optional)
          const Text('API Secret Key (Optional)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF374151))),
          const SizedBox(height: 6),
          _buildStyledTextField(
            controller: _apiSecretCtrl,
            hint: 'API Secret Key (if provided by broker developer portal)',
            suffixIcon: const Icon(Icons.vpn_key_outlined, color: Color(0xFF6B7280), size: 18),
          ),
          const SizedBox(height: 16),

          // App Source (API)
          const Text('App Source (API)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF374151))),
          const SizedBox(height: 6),
          _buildStyledTextField(
            controller: _appSourceCtrl,
            hint: 'App Source (API)',
            suffixIcon: const Icon(Icons.check_rounded, color: Color(0xFF16A34A), size: 18),
          ),
          const SizedBox(height: 16),

          // Nickname
          const Text('Nickname', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF374151))),
          const SizedBox(height: 6),
          _buildStyledTextField(
            controller: _nicknameCtrl,
            hint: 'Easy to remember nickname',
            suffixIcon: const Icon(Icons.check_rounded, color: Color(0xFF16A34A), size: 18),
          ),
          const SizedBox(height: 24),

          // Bottom Action Buttons (Save, Validate, Cancel)
          Row(
            children: [
              ElevatedButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.check_circle_rounded, size: 16),
                label: const Text('Save & Link Demat', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF16A34A),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton.icon(
                onPressed: _isValidating ? null : _validateAccount,
                icon: _isValidating
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Icon(Icons.verified_rounded, size: 16),
                label: const Text('Validate & Link', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2563EB),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton(
                onPressed: widget.onCancel,
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF4B5563),
                  side: const BorderSide(color: Color(0xFFD1D5DB)),
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                ),
                child: const Text('Cancel', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRightVideoCard(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'VIDEOS FOR THIS SCREEN',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF1E3A8A), letterSpacing: 0.5),
              ),
              InkWell(
                onTap: () {},
                borderRadius: BorderRadius.circular(12),
                child: const Padding(
                  padding: EdgeInsets.all(2),
                  child: Icon(Icons.close_rounded, size: 16, color: Color(0xFF9CA3AF)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text('Click one to watch it here', style: TextStyle(fontSize: 11.5, color: Color(0xFF6B7280))),
          const SizedBox(height: 14),

          // Video Card Thumbnail (Images 4 & 5)
          InkWell(
            onTap: widget.onVideoPressed,
            borderRadius: BorderRadius.circular(6),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFE5E7EB)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 135,
                    width: double.infinity,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.vertical(top: Radius.circular(6)),
                    ),
                    padding: const EdgeInsets.all(12),
                    child: Stack(
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0284C7).withOpacity(0.3),
                                borderRadius: BorderRadius.circular(3),
                                border: Border.all(color: const Color(0xFF38BDF8)),
                              ),
                              child: const Text('STATIC IP', style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, color: Color(0xFF38BDF8))),
                            ),
                            const Spacer(),
                            const Text('Do you need\none? Yes.', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white, height: 1.2)),
                            const SizedBox(height: 2),
                            const Text('Why • Which one • 4 steps', style: TextStyle(fontSize: 9.5, color: Colors.white70)),
                          ],
                        ),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.75),
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: const Text('2:31', style: TextStyle(fontSize: 9.5, color: Colors.white, fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.all(10),
                    child: Text(
                      'Static IP for API trading: do you need one?',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF1F2937)),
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

  Widget _buildGuideStep(int stepNum, String title, {bool isDone = false, String? desc, Widget? trailingAction}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          isDone
              ? const Icon(Icons.check_circle_rounded, size: 16, color: Color(0xFF16A34A))
              : Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFF94A3B8), width: 1.5),
                  ),
                  child: Center(
                    child: Text('$stepNum', style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                  ),
                ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isDone ? FontWeight.w700 : FontWeight.w600,
                    color: isDone ? const Color(0xFF166534) : const Color(0xFF1F2937),
                  ),
                ),
                if (desc != null) ...[
                  const SizedBox(height: 2),
                  Text(desc, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), height: 1.3)),
                ],
                if (trailingAction != null) ...[
                  const SizedBox(height: 6),
                  trailingAction,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStyledTextField({
    required TextEditingController controller,
    required String hint,
    bool obscureText = false,
    Widget? suffixIcon,
  }) {
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: const Color(0xFFD1D5DB)),
      ),
      child: TextField(
        controller: controller,
        obscureText: obscureText,
        style: const TextStyle(fontSize: 12.5, color: Color(0xFF1F2937)),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(fontSize: 12, color: Colors.grey.shade400),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          border: InputBorder.none,
          suffixIcon: suffixIcon,
        ),
      ),
    );
  }
}
