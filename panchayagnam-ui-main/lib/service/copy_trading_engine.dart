import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:http/http.dart' as http;
import '../constants/api_url_constants.dart';
import '../constants/auth_header_helper.dart';
import 'live_market_data_service.dart';
import 'service_class.dart';

enum CopySizingMode { lotMultiplier, capitalRatio, fixedQty }


class ChildAccountOrderRecord {
  final String orderId;
  final String timestamp;
  final String symbol;
  final String side; // 'BUY' or 'SELL'
  final String callPutType; // 'CALL / BUY' or 'PUT / SELL'
  final int qty;
  final double price;
  final double totalAmount;
  final String status;
  final int latencyMs;
  final String broker;

  ChildAccountOrderRecord({
    required this.orderId,
    required this.timestamp,
    required this.symbol,
    required this.side,
    required this.callPutType,
    required this.qty,
    required this.price,
    required this.totalAmount,
    required this.status,
    required this.latencyMs,
    required this.broker,
  });
}


class LiveOrderResult {
  final bool success;
  final String orderId;
  final String message;

  const LiveOrderResult({required this.success, required this.orderId, required this.message});
}

class ChildAccountConfig {
  final String id;
  final String name;
  final String broker;
  final String clientId;
  bool isMaster;
  double multiplier;
  bool isActive;
  String copyMode; // 'ALL', 'OPTIONS_ONLY', 'EQUITY_ONLY', 'INVERSE'
  double maxDailyLoss;
  double currentPnl;
  double balance;
  String status; // 'ONLINE', 'PAUSED', 'SYNCED'
  String? lastOrderId;
  int lastLatencyMs;
  int totalCopiedOrders;
  int buyCallsTaken;
  int sellPutsExecuted;
  List<ChildAccountOrderRecord> orderHistory;

  ChildAccountConfig({
    required this.id,
    required this.name,
    required this.broker,
    required this.clientId,
    this.isMaster = false,
    this.multiplier = 1.0,
    this.isActive = true,
    this.copyMode = 'ALL',
    this.maxDailyLoss = 15000.0,
    this.currentPnl = 0.0,
    this.balance = 0.0,
    this.status = 'ONLINE',
    this.lastOrderId,
    this.lastLatencyMs = 12,
    this.totalCopiedOrders = 0,
    this.buyCallsTaken = 0,
    this.sellPutsExecuted = 0,
    List<ChildAccountOrderRecord>? orderHistory,
  }) : orderHistory = orderHistory ?? [];

  void seedSampleHistoryIfEmpty() {
    // Intentionally left empty: never inject synthetic/fake order history.
  }

  ChildAccountConfig copyWith({
    String? id,
    bool? isMaster,
    double? multiplier,
    bool? isActive,
    String? copyMode,
    double? maxDailyLoss,
    double? currentPnl,
    double? balance,
    String? status,
    String? lastOrderId,
    int? lastLatencyMs,
    int? totalCopiedOrders,
    int? buyCallsTaken,
    int? sellPutsExecuted,
    List<ChildAccountOrderRecord>? orderHistory,
  }) {
    return ChildAccountConfig(
      id: id ?? this.id,
      name: name,
      broker: broker,
      clientId: clientId,
      isMaster: isMaster ?? this.isMaster,
      multiplier: multiplier ?? this.multiplier,
      isActive: isActive ?? this.isActive,
      copyMode: copyMode ?? this.copyMode,
      maxDailyLoss: maxDailyLoss ?? this.maxDailyLoss,
      currentPnl: currentPnl ?? this.currentPnl,
      balance: balance ?? this.balance,
      status: status ?? this.status,
      lastOrderId: lastOrderId ?? this.lastOrderId,
      lastLatencyMs: lastLatencyMs ?? this.lastLatencyMs,
      totalCopiedOrders: totalCopiedOrders ?? this.totalCopiedOrders,
      buyCallsTaken: buyCallsTaken ?? this.buyCallsTaken,
      sellPutsExecuted: sellPutsExecuted ?? this.sellPutsExecuted,
      orderHistory: orderHistory ?? this.orderHistory,
    );
  }
}

class ReplicationLegResult {
  final String accountName;
  final String broker;
  final String clientId;
  final bool isMaster;
  final String side;
  final int qty;
  final double price;
  final double totalAmount;
  final String orderId;
  final int latencyMs;
  final String status;
  final String message;

  ReplicationLegResult({
    required this.accountName,
    required this.broker,
    required this.clientId,
    required this.isMaster,
    required this.side,
    required this.qty,
    required this.price,
    required this.totalAmount,
    required this.orderId,
    required this.latencyMs,
    required this.status,
    required this.message,
  });
}

class CopyExecutionReceipt {
  final String tradeId;
  final String symbol;
  final String masterSide;
  final int masterQty;
  final double executionPrice;
  final String orderType;
  final String productType;
  final DateTime timestamp;
  final int totalAccountsTargeted;
  final int totalAccountsFilled;
  final int aggregateQty;
  final double aggregateCapital;
  final double avgLatencyMs;
  final List<ReplicationLegResult> legs;

  CopyExecutionReceipt({
    required this.tradeId,
    required this.symbol,
    required this.masterSide,
    required this.masterQty,
    required this.executionPrice,
    required this.orderType,
    required this.productType,
    required this.timestamp,
    required this.totalAccountsTargeted,
    required this.totalAccountsFilled,
    required this.aggregateQty,
    required this.aggregateCapital,
    required this.avgLatencyMs,
    required this.legs,
  });
}

class EmergencyKillSwitchResult {
  final int targetedLegs;
  final int squaredCount;
  final int cancelledOrdersCount;
  final List<String> failedMessages;

  const EmergencyKillSwitchResult({
    required this.targetedLegs,
    required this.squaredCount,
    required this.cancelledOrdersCount,
    required this.failedMessages,
  });
}

class CopyTradingEngine extends ChangeNotifier {
  static final CopyTradingEngine _instance = CopyTradingEngine._internal();
  factory CopyTradingEngine() => _instance;

  /// Registered by StrategyEngineService to freeze/pause algos & mark manual square-offs.
  static void Function()? onEmergencyKillSwitchHook;
  static void Function(String symbol, String reason)? onSymbolSquaredOffHook;

  CopyTradingEngine._internal() {
    _initDefaultAccounts();
    syncWithStorage();
    fetchServerChildAccountsAndBalances();
  }

  static bool isRealBrokerAccount(dynamic rawCid) {
    if (rawCid == null) return false;
    final cid = rawCid.toString().trim().toUpperCase();
    if (cid.isEmpty || cid == 'NONE') return false;
    if (RegExp(r'^PY-\d+$').hasMatch(cid)) return false;
    if (cid.contains('DEMO') || cid.contains('MOCK') || cid.contains('SAMPLE') || cid.contains('_SEED')) {
      return false;
    }
    const blockedExact = {
      '1100345678', 'FP9876543', 'AG789012', 'ZR123456', 'ZR442190',
      'UP654321', 'UP662910', 'MO554433', 'PM998877', 'GW332211',
      'GR887766', 'GR88766'
    };
    if (blockedExact.contains(cid)) return false;
    return true;
  }

  void syncWithStorage({bool notify = true}) {
    try {
      final Map<String, ChildAccountConfig> merged = {};

      purgeLegacyUnscopedAccountStorage();
      final permKey = permanentAccountsKey();
      if (permKey.isEmpty) {
        _accounts.clear();
        if (notify) notifyListeners();
        return;
      }
      // 1. Read from per-user py_permanent_demat_accounts_v3_<userId>
      final permRaw = html.window.localStorage[permKey];
      if (permRaw != null && permRaw.isNotEmpty) {
        try {
          final decoded = List<Map<String, dynamic>>.from(
            (jsonDecode(permRaw) as List).map((x) => Map<String, dynamic>.from(x as Map)),
          );
          final realAccounts = decoded.where((a) => isRealBrokerAccount(a['clientId'] ?? a['loginId'])).toList();

          for (final a in realAccounts) {
            final cid = (a['clientId'] ?? a['loginId'] ?? '').toString().trim();
            final normKey = cid.toUpperCase();
            final broker = (a['brokerType'] ?? a['broker'] ?? 'ANGELONE').toString().toUpperCase();
            final name = (a['userName'] ?? a['nickName'] ?? a['name'] ?? '$broker Demat').toString();
            final isMaster = a['isOwnAccount'] == true || a['isAdmin'] == true;
            final bal = (a['availableCash'] as num?)?.toDouble() ?? 0.0;
            final mult = (a['multiplier'] as num?)?.toDouble() ?? 1.0;
            final active = a['active'] != false;
            final copyMode = (a['copyMode'] ?? 'ALL').toString();
            final maxLoss = (a['maxDailyLoss'] as num?)?.toDouble() ?? 15000.0;

            merged[normKey] = ChildAccountConfig(
              id: (a['id'] ?? 'acc_${DateTime.now().millisecondsSinceEpoch}_$cid').toString(),
              name: name,
              broker: broker,
              clientId: cid,
              isMaster: isMaster,
              multiplier: mult,
              isActive: active,
              balance: bal,
              status: active ? 'ONLINE' : 'PAUSED',
              copyMode: copyMode,
              maxDailyLoss: maxLoss,
            );
          }
        } catch (e) {
          debugPrint('Error parsing py_permanent_demat_accounts_v2: $e');
        }
      }

      // 2. Read from per-user trading accounts & sessionStorage
      final tradeKey = tradingAccountsKey();
      final customKey = customTradingAccountsSessionKey();
      final saved = (tradeKey.isNotEmpty ? html.window.localStorage[tradeKey] : null) ??
          (customKey.isNotEmpty ? html.window.sessionStorage[customKey] : null);
      if (saved != null && saved.isNotEmpty) {
        try {
          final decoded = List<Map<String, dynamic>>.from(
            (jsonDecode(saved) as List).map((x) => Map<String, dynamic>.from(x as Map)),
          );
          final customOnly = decoded.where((a) => isRealBrokerAccount(a['loginId'] ?? a['code'] ?? a['clientId'])).toList();

          for (final a in customOnly) {
            final cid = (a['loginId'] ?? a['code'] ?? a['clientId'] ?? '').toString().trim();
            final normKey = cid.toUpperCase();
            final broker = (a['broker'] ?? a['brokerType'] ?? 'ANGELONE').toString().toUpperCase();
            final name = (a['nickname'] ?? a['name'] ?? '$broker Demat').toString();
            final isMaster = a['isMaster'] == true || (a['role']?.toString().contains('MASTER') ?? false);
            final rawBal = a['margin']?.toString().replaceAll(RegExp(r'[^0-9.]'), '') ?? '0';
            final bal = double.tryParse(rawBal) ?? 0.0;
            final rawMult = a['multiplier']?.toString().replaceAll('x', '') ?? '1.0';
            final mult = double.tryParse(rawMult) ?? 1.0;
            final active = a['live'] != false && a['status'] != 'Paused';

            if (merged.containsKey(normKey)) {
              final existing = merged[normKey]!;
              merged[normKey] = ChildAccountConfig(
                id: existing.id,
                name: (name.isNotEmpty && !name.contains('Demat')) ? name : existing.name,
                broker: (broker.isNotEmpty && broker != 'NONE') ? broker : existing.broker,
                clientId: cid,
                isMaster: isMaster || existing.isMaster,
                multiplier: mult > 0 ? mult : existing.multiplier,
                isActive: active,
                balance: existing.balance > 0 ? existing.balance : bal,
                status: active ? 'ONLINE' : 'PAUSED',
                copyMode: existing.copyMode,
                maxDailyLoss: existing.maxDailyLoss,
                lastOrderId: existing.lastOrderId,
                lastLatencyMs: existing.lastLatencyMs,
                totalCopiedOrders: existing.totalCopiedOrders,
                buyCallsTaken: existing.buyCallsTaken,
                sellPutsExecuted: existing.sellPutsExecuted,
                orderHistory: existing.orderHistory,
              );
            } else {
              merged[normKey] = ChildAccountConfig(
                id: (a['id'] ?? 'acc_${DateTime.now().millisecondsSinceEpoch}_$cid').toString(),
                name: name,
                broker: broker,
                clientId: cid,
                isMaster: isMaster,
                multiplier: mult,
                isActive: active,
                balance: bal,
                status: active ? 'ONLINE' : 'PAUSED',
              );
            }
          }
        } catch (e) {
          debugPrint('Error parsing panchayagnam_trading_accounts: $e');
        }
      }

      _accounts.clear();
      _accounts.addAll(merged.values);

      // Ensure exactly one master account per login (honor user's saved Master choice first)
      if (_accounts.isNotEmpty) {
        final mKey = masterClientIdKey();
        final savedMasterCid = (mKey.isNotEmpty ? html.window.localStorage[mKey] : null)?.trim().toUpperCase() ?? '';
        if (savedMasterCid.isNotEmpty &&
            _accounts.any((a) => a.clientId.trim().toUpperCase() == savedMasterCid)) {
          for (final acc in _accounts) {
            acc.isMaster = (acc.clientId.trim().toUpperCase() == savedMasterCid);
          }
        } else if (!_accounts.any((a) => a.isMaster)) {
          _accounts.first.isMaster = true;
        } else {
          // If multiple accounts are marked master, keep only the first one
          bool foundFirstMaster = false;
          for (final acc in _accounts) {
            if (acc.isMaster) {
              if (!foundFirstMaster) {
                foundFirstMaster = true;
              } else {
                acc.isMaster = false;
              }
            }
          }
        }
      }

      // Persist the combined consistent set to local storage only (never blindly overwrite server on passive sync)
      _syncMergedToStorage(pushToServer: false);

      if (notify) {
        if (WidgetsBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
          WidgetsBinding.instance.addPostFrameCallback((_) => notifyListeners());
        } else {
          notifyListeners();
        }
      }
    } catch (e) {
      debugPrint('Error syncing CopyTradingEngine with storage: $e');
    }
  }

  void _syncMergedToStorage({bool pushToServer = true}) {
    try {
      // Preserve any existing sensitive credentials stored in localStorage by clientId
      final existingCreds = <String, Map<String, dynamic>>{};
      for (final rawKey in [
        html.window.localStorage[permanentAccountsKey()],
        html.window.localStorage[tradingAccountsKey()],
      ]) {
        if (rawKey != null && rawKey.isNotEmpty) {
          try {
            for (final item in (jsonDecode(rawKey) as List)) {
              if (item is Map) {
                final cid = (item['clientId'] ?? item['loginId'] ?? '').toString().trim().toUpperCase();
                if (cid.isEmpty) continue;
                final prev = existingCreds[cid] ?? <String, dynamic>{};
                for (final k in ['mpin', 'apiKey', 'totpKey', 'password', 'apiSecretKey', 'apiSecret', 'vendorInfo', 'dob', 'twoFa']) {
                  if (item[k] != null && item[k].toString().isNotEmpty) {
                    prev[k] = item[k];
                  }
                }
                existingCreds[cid] = prev;
              }
            }
          } catch (_) {}
        }
      }

      final permKey = permanentAccountsKey();
      final tradeKey = tradingAccountsKey();
      final customKey = customTradingAccountsSessionKey();
      if (permKey.isEmpty || tradeKey.isEmpty || customKey.isEmpty) {
        return;
      }

      // 1. Save to per-user py_permanent_demat_accounts_v3_<userId>
      final permList = _accounts.map((a) {
        final creds = existingCreds[a.clientId.trim().toUpperCase()] ?? const <String, dynamic>{};
        return {
          'id': int.tryParse(a.id) ?? a.id,
          'broker': a.broker,
          'brokerType': a.broker,
          'userName': a.name,
          'name': a.name,
          'nickName': a.name,
          'clientId': a.clientId,
          'loginId': a.clientId,
          'isOwnAccount': a.isMaster,
          'isAdmin': a.isMaster,
          'active': a.isActive,
          'availableCash': a.balance,
          'multiplier': a.multiplier,
          'copyMode': a.copyMode,
          'maxDailyLoss': a.maxDailyLoss,
          ...creds,
        };
      }).toList();
      html.window.localStorage[permKey] = jsonEncode(permList);

      // Persist the user-chosen master clientId scoped to this login
      final masterCidKey = masterClientIdKey();
      final chosenMaster = _accounts.where((a) => a.isMaster).toList();
      if (masterCidKey.isNotEmpty) {
        if (chosenMaster.isNotEmpty) {
          html.window.localStorage[masterCidKey] = chosenMaster.first.clientId.trim().toUpperCase();
        } else {
          html.window.localStorage.remove(masterCidKey);
        }
      }

      // 2. Save to per-user trading accounts & sessionStorage
      final customList = _accounts.map((a) {
        final creds = existingCreds[a.clientId.trim().toUpperCase()] ?? const <String, dynamic>{};
        return {
          'id': a.id,
          'loginId': a.clientId,
          'code': a.clientId,
          'clientId': a.clientId,
          'nickname': a.name,
          'name': a.name,
          'broker': a.broker,
          'brokerType': a.broker,
          'platform': a.broker.contains('MOTILAL') ? 'MOTILAL_OPENAPI' : 'API',
          'role': a.isMaster ? 'PARENT / MASTER LEADER' : 'CHILD (Follower)',
          'isMaster': a.isMaster,
          'multiplier': '${a.multiplier}x',
          'live': a.isActive,
          'status': a.isActive ? 'Connected' : 'Paused',
          'margin': '₹${a.balance.toStringAsFixed(0)}',
          ...creds,
        };
      }).toList();
      final customEncoded = jsonEncode(customList);
      html.window.localStorage[tradeKey] = customEncoded;
      html.window.sessionStorage[customKey] = customEncoded;

      // Push accounts to server PostgreSQL database only on explicit mutations!
      if (pushToServer) {
        _pushAccountsToServer();
      }
    } catch (e) {
      debugPrint('Error syncing merged accounts to storage: $e');
    }
  }

  // ── Per-Login Account & Master Isolation Helpers ───────────────────────────
  static int currentPyUserId() {
    try {
      final token = (html.window.sessionStorage['auth_token'] ?? '').trim();
      final parts = token.split('.');
      if (parts.length == 3) {
        final normalized = base64Url.normalize(parts[1]);
        final payloadJson = utf8.decode(base64Url.decode(normalized));
        final claims = jsonDecode(payloadJson);
        if (claims is Map && claims['userId'] != null) {
          final jwtUid = int.tryParse(claims['userId'].toString()) ?? 0;
          if (jwtUid > 0) {
            final stored = (html.window.sessionStorage['user_id'] ?? '').trim();
            if (stored != jwtUid.toString()) {
              html.window.sessionStorage['user_id'] = jwtUid.toString();
            }
            return jwtUid;
          }
        }
      }
    } catch (_) {}
    return int.tryParse((html.window.sessionStorage['user_id'] ?? '').trim()) ?? 0;
  }

  static String permanentAccountsKey([int? userId]) {
    final uid = userId ?? currentPyUserId();
    return uid > 0 ? 'py_permanent_demat_accounts_v3_$uid' : '';
  }

  static String tradingAccountsKey([int? userId]) {
    final uid = userId ?? currentPyUserId();
    return uid > 0 ? 'panchayagnam_trading_accounts_v3_$uid' : '';
  }

  static String customTradingAccountsSessionKey([int? userId]) {
    final uid = userId ?? currentPyUserId();
    return uid > 0 ? 'custom_trading_accounts_v3_$uid' : '';
  }

  static String masterClientIdKey([int? userId]) {
    final uid = userId ?? currentPyUserId();
    return uid > 0 ? 'py_master_cid_v3_$uid' : '';
  }

  /// Removes legacy un-scoped account keys that previously leaked Bhaskar's
  /// master/demat accounts across different logins on the same browser.
  static void purgeLegacyUnscopedAccountStorage() {
    html.window.localStorage.remove('py_permanent_demat_accounts_v2');
    html.window.localStorage.remove('panchayagnam_trading_accounts');
    html.window.localStorage.remove('custom_trading_accounts');
    html.window.sessionStorage.remove('custom_trading_accounts');
    html.window.localStorage.remove('py_master_cid');
  }

  /// Clears all in-memory & legacy shared browser state when logging out.
  void resetForLogout() {
    purgeLegacyUnscopedAccountStorage();
    _accounts.clear();
    _executionHistory.clear();
    notifyListeners();
  }

  /// Reloads scoped local + server DB accounts whenever a user logs in or switches login.
  Future<void> syncForCurrentUser() async {
    purgeLegacyUnscopedAccountStorage();
    _accounts.clear();
    _executionHistory.clear();
    if (currentPyUserId() <= 0) {
      notifyListeners();
      return;
    }
    syncWithStorage(notify: true);
    await fetchServerChildAccountsAndBalances();
  }

  Future<void> _pushAccountsToServer() async {
    try {
      final pyUserId = currentPyUserId();
      if (pyUserId <= 0) return;
      final payload = _accounts.where((a) => !a.isMaster && isRealBrokerAccount(a.clientId)).map((a) => {
        'clientId': a.clientId,
        'name': a.name,
        'broker': a.broker,
        'multiplier': a.multiplier,
        'copyMode': a.copyMode,
        'active': a.isActive,
        'balance': a.balance,
        'maxDailyLoss': a.maxDailyLoss,
      }).toList();

      if (payload.isEmpty) return;

      final url = Uri.parse('${ApiUrls.baseUrl}/pyBrokerApi/copy-trading/accounts/sync?pyId=$pyUserId');
      await http.post(
        url,
        headers: AuthHeaderHelper.getHeaders(),
        body: jsonEncode(payload),
      ).timeout(const Duration(seconds: 10));
    } catch (_) {}
  }

  Future<void> fetchServerChildAccountsAndBalances() async {
    try {
      final pyUserId = currentPyUserId();
      if (pyUserId <= 0) {
        _accounts.clear();
        notifyListeners();
        return;
      }

      // 1. Authoritative sync from server PostgreSQL database:
      // Fetches master Demat + linked child Demats across all laptops!
      Set<String>? verifiedServerCids;
      final Map<String, String> cidToServerId = {};
      try {
        final serverAccounts = await ServiceClass().fetchDematAccountsApi(pyUserId);
        for (final srv in serverAccounts) {
          final scid = srv.clientId.trim().toUpperCase();
          if (scid.isNotEmpty && srv.id > 0) {
            cidToServerId[scid] = srv.id.toString();
          }
        }
        if (ServiceClass.lastDematFetchSucceeded) {
          verifiedServerCids = serverAccounts
              .map((a) => (a.clientId ?? '').trim().toUpperCase())
              .where((c) => c.isNotEmpty)
              .toSet();
          syncWithStorage(notify: false);
          final beforeLen = _accounts.length;
          _accounts.removeWhere((a) => !verifiedServerCids!.contains(a.clientId.trim().toUpperCase()));
          for (int i = 0; i < _accounts.length; i++) {
            final srvId = cidToServerId[_accounts[i].clientId.trim().toUpperCase()];
            if (srvId != null && _accounts[i].id != srvId) {
              _accounts[i] = _accounts[i].copyWith(id: srvId);
            }
          }
          if (_accounts.length != beforeLen) {
            _syncMergedToStorage(pushToServer: false);
          }
          notifyListeners();
        } else if (serverAccounts.isNotEmpty) {
          syncWithStorage(notify: true);
        }
      } catch (_) {}

      // 2. Fetch persistent copy trading config (multipliers, copy modes, active state)
      final url = Uri.parse('${ApiUrls.baseUrl}/pyBrokerApi/copy-trading/accounts?pyId=$pyUserId');
      final res = await http.get(url, headers: AuthHeaderHelper.getHeaders()).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        final list = (decoded is Map && decoded['data'] is List)
            ? decoded['data'] as List
            : (decoded is List ? decoded : []);
        if (list.isNotEmpty) {
          bool addedAny = false;
          for (final raw in list) {
            if (raw is Map) {
              final cid = (raw['clientId'] ?? '').toString().trim();
              if (cid.isEmpty) continue;
              final cidUpper = cid.toUpperCase();
              if (!isRealBrokerAccount(cid) ||
                  (verifiedServerCids != null && !verifiedServerCids.contains(cidUpper))) {
                unawaited(http.delete(
                  Uri.parse('${ApiUrls.baseUrl}/pyBrokerApi/copy-trading/accounts/${Uri.encodeComponent(cid)}?pyId=$pyUserId'),
                  headers: AuthHeaderHelper.getHeaders(),
                ).timeout(const Duration(seconds: 5)).catchError((_) => http.Response('', 500)));
                continue;
              }
              final existingIdx = _accounts.indexWhere((a) => a.clientId.toUpperCase() == cidUpper);
              final mult = (raw['multiplier'] as num?)?.toDouble() ?? 1.0;
              final active = raw['active'] == true;
              final mode = (raw['copyMode'] ?? 'ALL').toString();
              final bal = (raw['balance'] as num?)?.toDouble() ?? 0.0;
              final broker = (raw['broker'] ?? 'ANGELONE').toString();
              final name = (raw['name'] ?? '$broker Demat').toString();
              final realServerId = cidToServerId[cidUpper];

              if (existingIdx >= 0) {
                final lockUntil = _pendingLocalOverrideUntil[cidUpper];
                if (lockUntil != null && DateTime.now().isBefore(lockUntil)) {
                  continue;
                }
                if (realServerId != null && _accounts[existingIdx].id != realServerId) {
                  _accounts[existingIdx] = _accounts[existingIdx].copyWith(id: realServerId);
                }
                _accounts[existingIdx].multiplier = mult;
                _accounts[existingIdx].isActive = active;
                _accounts[existingIdx].copyMode = mode;
                _accounts[existingIdx].status = active ? 'ONLINE' : 'PAUSED';
              } else {
                _accounts.add(ChildAccountConfig(
                  id: realServerId ?? 'copy_${raw['id'] ?? cid}_${DateTime.now().millisecondsSinceEpoch}',
                  name: name,
                  broker: broker,
                  clientId: cid,
                  isMaster: false,
                  multiplier: mult,
                  isActive: active,
                  copyMode: mode,
                  balance: bal,
                  status: active ? 'ONLINE' : 'PAUSED',
                ));
                addedAny = true;
              }
            }
          }
          if (addedAny) {
            _syncMergedToStorage(pushToServer: false);
            notifyListeners();
          }
        }
      }
    } catch (_) {}

    // Pull real funds for all accounts directly from the broker!
    await refreshAccountBalances();
  }

  Future<void> refreshAccountBalances() async {
    bool changed = false;
    for (final acc in _accounts) {
      if (acc.clientId.isNotEmpty && isRealBrokerAccount(acc.clientId)) {
        try {
          final realFunds = await LiveMarketDataService().fetchLiveFunds(clientId: acc.clientId);
          if (realFunds != null && (acc.balance - realFunds).abs() > 0.01) {
            acc.balance = realFunds;
            changed = true;
          }
        } catch (_) {}
      }
    }
    if (changed) {
      _syncMergedToStorage();
      notifyListeners();
    }
  }

  bool _isCopyTradingActive = true;
  bool get isCopyTradingActive => _isCopyTradingActive;

  final Map<String, DateTime> _pendingLocalOverrideUntil = {};
  final List<ChildAccountConfig> _accounts = [];
  List<ChildAccountConfig> get accounts => List.unmodifiable(_accounts);

  final List<CopyExecutionReceipt> _executionHistory = [];
  List<CopyExecutionReceipt> get executionHistory => List.unmodifiable(_executionHistory);

  ChildAccountConfig get masterAccount =>
      _accounts.firstWhere(
        (a) => a.isMaster,
        orElse: () => _accounts.isNotEmpty
            ? _accounts.first
            : ChildAccountConfig(
                id: 'none',
                name: 'No Broker Connected',
                broker: 'NONE',
                clientId: '',
                isMaster: true,
                isActive: false,
                balance: 0.0,
              ),
      );

  List<ChildAccountConfig> get childAccounts =>
      _accounts.where((a) => !a.isMaster && a.id != 'none').toList();

  List<ChildAccountConfig> get activeChildAccounts =>
      _accounts.where((a) => !a.isMaster && a.isActive && a.id != 'none').toList();

  int get totalAccountsCount => _accounts.where((a) => a.id != 'none' && a.clientId.isNotEmpty).length;
  int get activeFollowersCount => activeChildAccounts.length;
  bool get hasConnectedAccount => _accounts.any((a) => a.id != 'none' && a.clientId.isNotEmpty && a.broker != 'NONE');

  double get pooledCapital =>
      _accounts.fold(0.0, (sum, a) => sum + a.balance);

  double get pooledPnl =>
      _accounts.fold(0.0, (sum, a) => sum + a.currentPnl);

  void _initDefaultAccounts() {
    _accounts.clear();
  }

  void toggleGlobalCopyTrading(bool active) {
    _isCopyTradingActive = active;
    notifyListeners();
  }

  void setMasterAccount(String clientId) {
    final target = clientId.trim().toUpperCase();
    for (var acc in _accounts) {
      acc.isMaster = (acc.clientId.trim().toUpperCase() == target);
    }
    final mKey = masterClientIdKey();
    if (mKey.isNotEmpty) {
      html.window.localStorage[mKey] = target;
    }
    _syncMergedToStorage();
    notifyListeners();

    try {
      final pyUserId = currentPyUserId();
      if (pyUserId > 0 && target.isNotEmpty) {
        unawaited(http.post(
          Uri.parse('${ApiUrls.baseUrl}/pyBrokerApi/copy-trading/accounts/set-master?pyId=$pyUserId&clientId=${Uri.encodeComponent(target)}'),
          headers: AuthHeaderHelper.getHeaders(),
          body: jsonEncode({'clientId': target}),
        ).timeout(const Duration(seconds: 8)).catchError((_) => http.Response('', 500)));
      }
    } catch (_) {}
  }

  void deleteAccount(String clientId) {
    final target = clientId.trim().toUpperCase();
    final matched = _accounts.where((a) => a.clientId.trim().toUpperCase() == target).toList();
    final brokerType = matched.isNotEmpty ? matched.first.broker : 'ANGELONE';

    _accounts.removeWhere((a) => a.clientId.trim().toUpperCase() == target);
    if (!_accounts.any((a) => a.isMaster) && _accounts.isNotEmpty) {
      _accounts.first.isMaster = true;
    }
    _syncMergedToStorage();
    notifyListeners();

    // Remove from both copy-trading storage and broker account DB on server
    try {
      final pyUserId = currentPyUserId();
      if (pyUserId <= 0) return;
      unawaited(http.delete(
        Uri.parse('${ApiUrls.baseUrl}/pyBrokerApi/copy-trading/accounts/${Uri.encodeComponent(clientId.trim())}?pyId=$pyUserId'),
        headers: AuthHeaderHelper.getHeaders(),
      ).timeout(const Duration(seconds: 8)).catchError((_) => http.Response('', 500)));

      unawaited(http.post(
        Uri.parse('${ApiUrls.baseUrl}/pyBrokerApi/brokerAccOperations?actionType=DELETE'),
        headers: AuthHeaderHelper.getHeaders(),
        body: jsonEncode({
          'clientId': clientId.trim(),
          'brokerType': brokerType.toUpperCase().replaceAll(' ', ''),
          'pyUserId': pyUserId,
          'isActive': false,
        }),
      ).timeout(const Duration(seconds: 8)).catchError((_) => http.Response('', 500)));
    } catch (_) {}
  }

  void _pushSingleChildToggle(ChildAccountConfig acc) {
    try {
      final pyUserId = currentPyUserId();
      if (pyUserId <= 0 || !isRealBrokerAccount(acc.clientId)) return;
      final url = Uri.parse('${ApiUrls.baseUrl}/pyBrokerApi/copy-trading/accounts/toggle?pyId=$pyUserId');
      unawaited(http.post(
        url,
        headers: AuthHeaderHelper.getHeaders(),
        body: jsonEncode({
          'clientId': acc.clientId.trim().toUpperCase(),
          'active': acc.isActive,
          'multiplier': acc.multiplier,
          'copyMode': acc.copyMode,
        }),
      ).timeout(const Duration(seconds: 8)).catchError((_) => http.Response('', 500)));
    } catch (_) {}
  }

  void updateChildMultiplier(String clientId, double multiplier) {
    final target = clientId.trim().toUpperCase();
    final idx = _accounts.indexWhere((a) => a.clientId.trim().toUpperCase() == target);
    if (idx < 0) return;
    _pendingLocalOverrideUntil[target] = DateTime.now().add(const Duration(seconds: 10));
    _accounts[idx].multiplier = multiplier;
    _syncMergedToStorage();
    _pushSingleChildToggle(_accounts[idx]);
    notifyListeners();
  }

  void toggleChildActive(String clientId, bool active) {
    final target = clientId.trim().toUpperCase();
    final idx = _accounts.indexWhere((a) => a.clientId.trim().toUpperCase() == target);
    if (idx < 0) return;
    _pendingLocalOverrideUntil[target] = DateTime.now().add(const Duration(seconds: 10));
    _accounts[idx].isActive = active;
    _accounts[idx].status = active ? 'ONLINE' : 'PAUSED';
    _syncMergedToStorage();
    _pushSingleChildToggle(_accounts[idx]);
    notifyListeners();
  }

  void updateChildCopyMode(String clientId, String mode) {
    final target = clientId.trim().toUpperCase();
    final idx = _accounts.indexWhere((a) => a.clientId.trim().toUpperCase() == target);
    if (idx < 0) return;
    _pendingLocalOverrideUntil[target] = DateTime.now().add(const Duration(seconds: 10));
    _accounts[idx].copyMode = mode;
    _syncMergedToStorage();
    _pushSingleChildToggle(_accounts[idx]);
    notifyListeners();
  }

  void updateChildMaxLoss(String clientId, double maxLoss) {
    final target = clientId.trim().toUpperCase();
    final idx = _accounts.indexWhere((a) => a.clientId.trim().toUpperCase() == target);
    if (idx < 0) return;
    _accounts[idx].maxDailyLoss = maxLoss;
    _syncMergedToStorage();
    notifyListeners();
  }

  int _inferContractLotSize(String symbol, int providedLotSize) {
    final up = symbol.toUpperCase().replaceAll(' ', '');
    final bool isMcx = up.startsWith('CRUDEOIL') ||
        up.startsWith('GOLD') ||
        up.startsWith('SILVER') ||
        up.startsWith('NATURALGAS') ||
        up.startsWith('NATGAS') ||
        up.startsWith('COPPER') ||
        up.startsWith('ZINC') ||
        up.startsWith('ALUMINIUM') ||
        up.startsWith('LEAD') ||
        up.startsWith('NICKEL');
    // SmartAPI expects MCX order quantity in LOTS (1 = 1 lot), NEVER raw grams/barrels (100/2500)!
    if (isMcx) return 1;
    if (providedLotSize > 1) return providedLotSize;
    final isDeriv = RegExp(r'(?:CE|PE|FUT)$').hasMatch(up) ||
        RegExp(r'\d+[CP]\d+$').hasMatch(up) ||
        up.contains('-OPT') ||
        up.contains('-FUT');
    if (!isDeriv) return 1;
    if (up.startsWith('BANKNIFTY')) return 30;
    if (up.startsWith('FINNIFTY')) return 60;
    if (up.startsWith('MIDCPNIFTY')) return 120;
    if (up.startsWith('NIFTY')) return 65;
    if (up.startsWith('SENSEX')) return 20;
    if (up.startsWith('BANKEX')) return 15;
    return 1;
  }

  int calculateLotSnappedQty(int baseQty, double multiplier, int lotSize) {
    if (lotSize <= 1) {
      return math.max(1, (baseQty * multiplier).round());
    }
    final rawQty = baseQty * multiplier;
    final lots = (rawQty / lotSize).round();
    final snappedLots = math.max(1, lots);
    return snappedLots * lotSize;
  }

  Future<CopyExecutionReceipt> replicateTrade({
    required String symbol,
    required String side,
    required int baseQty,
    required double price,
    String orderType = 'MARKET',
    String productType = 'INTRADAY (MIS)',
    int lotSize = 1,
    String? exchange,
    String? symbolToken,
    ChildAccountConfig? specificAccount,
    bool replicateToChildren = true,
    bool skipMaster = false,
    String? preExecutedMasterOrderId,
    bool isAmo = false,
  }) async {
    final tradeId = 'ORD-${DateTime.now().millisecondsSinceEpoch % 1000000}';
    // Hard MCX lot-vs-unit guard: SmartAPI MCX takes quantity in LOTS (1 = 1 lot), NEVER contract units (10/100/250/1250)!
    final String upSymMcx = symbol.toUpperCase().replaceAll(' ', '');
    final bool isMcxOrder = (exchange ?? '').toUpperCase() == 'MCX' ||
        upSymMcx.startsWith('CRUDEOIL') ||
        upSymMcx.startsWith('GOLD') ||
        upSymMcx.startsWith('SILVER') ||
        upSymMcx.startsWith('NATURALGAS') ||
        upSymMcx.startsWith('NATGAS') ||
        upSymMcx.startsWith('COPPER') ||
        upSymMcx.startsWith('ZINC') ||
        upSymMcx.startsWith('ALUMINIUM') ||
        upSymMcx.startsWith('LEAD') ||
        upSymMcx.startsWith('NICKEL');
    baseQty = math.max(1, baseQty);
    if (isMcxOrder) {
      if (lotSize > 1 && baseQty >= lotSize && baseQty % lotSize == 0) {
        baseQty = math.max(1, (baseQty / lotSize).round());
      } else if (lotSize <= 1 && (upSymMcx.startsWith('NATGAS') || upSymMcx.startsWith('NATURALGAS')) && baseQty >= 250 && baseQty % 250 == 0) {
        baseQty = math.max(1, (baseQty / 250).round());
      } else if (lotSize <= 1 && (upSymMcx.startsWith('CRUDEOIL') || upSymMcx.startsWith('GOLD')) && baseQty >= 100 && baseQty % 100 == 0) {
        baseQty = math.max(1, (baseQty / 100).round());
      }
      lotSize = 1;
    }
    if (_accounts.length <= 1 || _accounts.any((a) => a.isActive && (resolveNumericAccId(a) ?? 0) <= 0)) {
      await fetchServerChildAccountsAndBalances();
    }
    if (!hasConnectedAccount && specificAccount == null) {
      return CopyExecutionReceipt(
        tradeId: 'ERR-NO-BROKER',
        symbol: symbol,
        masterSide: side,
        masterQty: baseQty,
        executionPrice: price,
        orderType: orderType,
        productType: productType,
        timestamp: DateTime.now(),
        totalAccountsTargeted: 0,
        totalAccountsFilled: 0,
        aggregateQty: 0,
        aggregateCapital: 0.0,
        avgLatencyMs: 0.0,
        legs: [],
      );
    }

    final List<ReplicationLegResult> legs = [];

    // 1. Execute Selected Account Leg (Master first, unless Master was already executed by caller)
    final master = specificAccount ?? masterAccount;
    final masterAmount = baseQty * price;
    final masterSw = Stopwatch()..start();

    final LiveOrderResult masterResult;
    if (skipMaster) {
      masterResult = LiveOrderResult(
        success: true,
        orderId: (preExecutedMasterOrderId != null && preExecutedMasterOrderId.isNotEmpty)
            ? preExecutedMasterOrderId
            : 'EXECUTED',
        message: 'Executed on Master (${master.broker})',
      );
    } else {
      masterResult = await _dispatchLiveOrderWithRetry(
        account: master,
        symbol: symbol,
        side: side,
        qty: baseQty,
        price: price,
        orderType: orderType,
        productType: productType,
        exchangeOverride: exchange,
        symbolTokenOverride: symbolToken,
        isAmo: isAmo,
      );
    }
    masterSw.stop();
    final masterLatency = masterSw.elapsedMilliseconds;
    final masterOrderId = masterResult.success ? masterResult.orderId : '';

    legs.add(ReplicationLegResult(
      accountName: master.name,
      broker: master.broker,
      clientId: master.clientId,
      isMaster: true,
      side: side,
      qty: baseQty,
      price: price,
      totalAmount: masterAmount,
      orderId: masterOrderId,
      latencyMs: masterLatency,
      status: masterResult.success ? 'FILLED' : 'REJECTED',
      message: masterResult.message,
    ));

    master.lastOrderId = masterOrderId.isNotEmpty ? masterOrderId : null;
    master.lastLatencyMs = masterLatency;
    if (masterResult.success) {
      master.totalCopiedOrders++;
    }
    final formattedTime = DateFormat('hh:mm:ss a').format(DateTime.now());
    final isBuy = side.toUpperCase() == 'BUY' || symbol.toUpperCase().contains('CE');
    if (masterResult.success) {
      if (isBuy) {
        master.buyCallsTaken++;
      } else {
        master.sellPutsExecuted++;
      }
    }
    master.orderHistory.insert(0, ChildAccountOrderRecord(
      orderId: masterOrderId.isNotEmpty ? masterOrderId : 'FAILED',
      timestamp: formattedTime,
      symbol: symbol,
      side: side,
      callPutType: isBuy ? 'CALL / BUY' : 'PUT / SELL',
      qty: baseQty,
      price: price,
      totalAmount: masterAmount,
      status: masterResult.success ? 'FILLED' : 'REJECTED',
      latencyMs: masterLatency,
      broker: master.broker,
    ));

    // 2. Execute Active Child Legs in parallel (when Copy Trading Active & enabled)
    int totalQty = masterResult.success ? baseQty : 0;
    double totalCapital = masterResult.success ? masterAmount : 0.0;
    int latencySum = masterLatency;

    final childrenToCopy = activeChildAccounts
        .where((c) => c.clientId.trim().toUpperCase() != master.clientId.trim().toUpperCase())
        .toList();

    final effLotSize = _inferContractLotSize(symbol, lotSize);

    if (_isCopyTradingActive && replicateToChildren && childrenToCopy.isNotEmpty) {
      final childFutures = List.generate(childrenToCopy.length, (idx) async {
        if (idx > 0) {
          await Future.delayed(Duration(milliseconds: idx * 60));
        }
        final child = childrenToCopy[idx];
        String childSide = side;
        if (child.copyMode == 'INVERSE') {
          childSide = (side == 'BUY') ? 'SELL' : 'BUY';
        }

        final childQty = calculateLotSnappedQty(baseQty, child.multiplier, effLotSize);
        final childAmount = childQty * price;
        final childSw = Stopwatch()..start();

        final childResult = await _dispatchLiveOrderWithRetry(
          account: child,
          symbol: symbol,
          side: childSide,
          qty: childQty,
          price: price,
          orderType: orderType,
          productType: productType,
          exchangeOverride: exchange,
          symbolTokenOverride: child.broker.toUpperCase() == master.broker.toUpperCase() ? symbolToken : null,
          isAmo: isAmo,
        );
        childSw.stop();
        final childLatency = childSw.elapsedMilliseconds;
        final resolvedChildOrderId = childResult.success ? childResult.orderId : '';

        return (child, childSide, childQty, childAmount, childLatency, childResult, resolvedChildOrderId);
      });

      final childOutcomes = await Future.wait(childFutures);
      for (final o in childOutcomes) {
        final child = o.$1;
        final childSide = o.$2;
        final childQty = o.$3;
        final childAmount = o.$4;
        final childLatency = o.$5;
        final childResult = o.$6;
        final resolvedChildOrderId = o.$7;

        legs.add(ReplicationLegResult(
          accountName: child.name,
          broker: child.broker,
          clientId: child.clientId,
          isMaster: false,
          side: childSide,
          qty: childQty,
          price: price,
          totalAmount: childAmount,
          orderId: resolvedChildOrderId,
          latencyMs: childLatency,
          status: childResult.success ? 'FILLED' : 'REJECTED',
          message: childResult.message,
        ));

        child.lastOrderId = resolvedChildOrderId.isNotEmpty ? resolvedChildOrderId : null;
        child.lastLatencyMs = childLatency;
        if (childResult.success) {
          child.totalCopiedOrders++;
          final isChildBuy = childSide.toUpperCase() == 'BUY' || symbol.toUpperCase().contains('CE');
          if (isChildBuy) {
            child.buyCallsTaken++;
          } else {
            child.sellPutsExecuted++;
          }
          totalQty += childQty;
          totalCapital += childAmount;
        }
        child.orderHistory.insert(0, ChildAccountOrderRecord(
          orderId: resolvedChildOrderId.isNotEmpty ? resolvedChildOrderId : 'FAILED',
          timestamp: formattedTime,
          symbol: symbol,
          side: childSide,
          callPutType: (childSide.toUpperCase() == 'BUY' || symbol.toUpperCase().contains('CE')) ? 'CALL / BUY' : 'PUT / SELL',
          qty: childQty,
          price: price,
          totalAmount: childAmount,
          status: childResult.success ? 'FILLED' : 'REJECTED',
          latencyMs: childLatency,
          broker: child.broker,
        ));
        latencySum += childLatency;
      }
    }

    final avgLatency = legs.isEmpty ? 0.0 : latencySum / legs.length;

    final receipt = CopyExecutionReceipt(
      tradeId: tradeId,
      symbol: symbol,
      masterSide: side,
      masterQty: baseQty,
      executionPrice: price,
      orderType: orderType,
      productType: productType,
      timestamp: DateTime.now(),
      totalAccountsTargeted: legs.length,
      totalAccountsFilled: legs.where((l) => l.status == 'FILLED').length,
      aggregateQty: totalQty,
      aggregateCapital: totalCapital,
      avgLatencyMs: avgLatency,
      legs: legs,
    );

    _executionHistory.insert(0, receipt);
    if (_executionHistory.length > 50) {
      _executionHistory.removeLast();
    }

    notifyListeners();
    return receipt;
  }

  int? resolveNumericAccId(ChildAccountConfig account) {
    int? accId = int.tryParse(account.id);
    if (accId != null && accId > 0) return accId;
    try {
      final pKey = permanentAccountsKey();
      final tKey = tradingAccountsKey();
      final permRaw = (pKey.isNotEmpty ? html.window.localStorage[pKey] : null) ??
          (tKey.isNotEmpty ? html.window.localStorage[tKey] : null);
      if (permRaw != null) {
        final decoded = jsonDecode(permRaw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) {
              final c = (item['clientId'] ?? item['loginId'] ?? '').toString().trim().toUpperCase();
              if (c == account.clientId.trim().toUpperCase() && item['id'] != null) {
                accId = int.tryParse(item['id'].toString());
                if (accId != null && accId > 0) return accId;
              }
            }
          }
        }
      }
    } catch (_) {}
    return null;
  }

  Future<LiveOrderResult> _dispatchLiveOrderWithRetry({
    required ChildAccountConfig account,
    required String symbol,
    required String side,
    required int qty,
    required double price,
    required String orderType,
    required String productType,
    String? exchangeOverride,
    String? symbolTokenOverride,
    bool isAmo = false,
  }) async {
    LiveOrderResult res = await _dispatchLiveOrder(
      account: account,
      symbol: symbol,
      side: side,
      qty: qty,
      price: price,
      orderType: orderType,
      productType: productType,
      exchangeOverride: exchangeOverride,
      symbolTokenOverride: symbolTokenOverride,
      isAmo: isAmo,
    );
    if (res.success) return res;

    for (int attempt = 1; attempt <= 2; attempt++) {
      final err = res.message.toLowerCase();
      final isTransient = err.contains('429') ||
          err.contains('rate') ||
          err.contains('limit') ||
          err.contains('timeout') ||
          err.contains('timed out') ||
          err.contains('ab1004') ||
          err.contains('too many') ||
          err.contains('socket') ||
          err.contains('http 5') ||
          err.contains('temporarily') ||
          err.contains('session') ||
          err.contains('token');
      if (!isTransient) break;
      await Future.delayed(Duration(milliseconds: 250 * attempt));
      res = await _dispatchLiveOrder(
        account: account,
        symbol: symbol,
        side: side,
        qty: qty,
        price: price,
        orderType: orderType,
        productType: productType,
        exchangeOverride: exchangeOverride,
        symbolTokenOverride: symbolTokenOverride,
        isAmo: isAmo,
      );
      if (res.success) return res;
    }
    return res;
  }

  Future<LiveOrderResult> _dispatchLiveOrder({
    required ChildAccountConfig account,
    required String symbol,
    required String side,
    required int qty,
    required double price,
    required String orderType,
    required String productType,
    String? exchangeOverride,
    String? symbolTokenOverride,
    bool allowRetry = true,
    bool isAmo = false,
  }) async {
    try {
      final endpoint = side.toUpperCase() == 'BUY'
          ? '${ApiUrls.baseUrl}/pyBrokerApi/order/buy'
          : '${ApiUrls.baseUrl}/pyBrokerApi/order/sell';
      final int? accId = resolveNumericAccId(account);

      final copyIdemKey = 'COPY-${account.clientId}-${DateTime.now().millisecondsSinceEpoch}';
      final headers = Map<String, String>.from(AuthHeaderHelper.getHeaders());
      headers['Idempotency-Key'] = copyIdemKey;

      final cleanProd = productType.contains('INTRADAY') || productType.contains('MIS')
          ? 'INTRADAY'
          : (productType.contains('MARGIN') || productType.contains('PAY_LATER')
              ? 'MARGIN'
              : (productType.contains('CARRYFORWARD') || productType.contains('NRML')
                  ? 'CARRYFORWARD'
                  : 'DELIVERY'));

      // Clean and map symbol (strict regex prevents RELIANCE/BAJFINANCE/PETRONET matching CE/PE)
      String resolvedSymbol = symbol.trim().toUpperCase();
      String resolvedExchange = (exchangeOverride != null && exchangeOverride.trim().isNotEmpty)
          ? exchangeOverride.trim().toUpperCase()
          : 'NSE';

      final bool isOptionSym = RegExp(r'(?:^|\s|\d)(CE|PE)$').hasMatch(resolvedSymbol) ||
          RegExp(r'\d+(CE|PE)$').hasMatch(resolvedSymbol) ||
          RegExp(r'^([A-Z&-]+?)(\d{1,2}[A-Z]{3}\d{2,4})([CP])(\d+(?:\.\d+)?)$').hasMatch(resolvedSymbol);
      final bool isFutureSym = resolvedSymbol.endsWith('FUT') ||
          RegExp(r'\bFUT\b').hasMatch(resolvedSymbol);
      final bool isMcxUnderlying = resolvedSymbol.startsWith('CRUDE') ||
          resolvedSymbol.startsWith('GOLD') ||
          resolvedSymbol.startsWith('SILVER') ||
          resolvedSymbol.startsWith('NATURALGAS') ||
          resolvedSymbol.startsWith('NATGAS') ||
          resolvedSymbol.startsWith('COPPER') ||
          resolvedSymbol.startsWith('ZINC') ||
          resolvedSymbol.startsWith('ALUMINIUM') ||
          resolvedSymbol.startsWith('LEAD') ||
          resolvedSymbol.startsWith('NICKEL');

      if (isOptionSym || isFutureSym) {
        if (exchangeOverride == null || exchangeOverride.trim().isEmpty) {
          resolvedExchange = (resolvedSymbol.startsWith('SENSEX') || resolvedSymbol.startsWith('BANKEX'))
              ? 'BFO'
              : (isMcxUnderlying ? 'MCX' : 'NFO');
        }
      } else if (resolvedSymbol == 'NIFTY 50' || resolvedSymbol == 'NIFTY') {
        resolvedSymbol = 'NIFTYBEES-EQ';
        resolvedExchange = 'NSE';
      } else if (resolvedSymbol == 'BANK NIFTY' || resolvedSymbol == 'BANKNIFTY') {
        resolvedSymbol = 'BANKBEES-EQ';
        resolvedExchange = 'NSE';
      } else if (resolvedSymbol == 'FIN NIFTY' || resolvedSymbol == 'FINNIFTY') {
        resolvedSymbol = 'FINIETF-EQ';
        resolvedExchange = 'NSE';
      } else if (resolvedExchange == 'NSE' || resolvedExchange == 'BSE') {
        const eqAliases = <String, String>{
          'REC': 'RECLTD',
          'TATAMOTORS': 'TMPV',
          'ZOMATO': 'ETERNAL',
          'LTIM': 'LTM',
        };
        final bare = resolvedSymbol.replaceAll('-EQ', '').trim();
        final canonical = eqAliases[bare] ?? bare;
        if (!resolvedSymbol.endsWith('-BE')) {
          resolvedSymbol = '$canonical-EQ';
        }
      }

      final isOpt = isOptionSym;
      final resolvedOrderType = isOpt
          ? 'LIMIT'
          : (orderType.toUpperCase().contains('MARKET') ? 'MARKET' : 'LIMIT');
      final isMotilal = account.broker.toUpperCase().contains('MOTILAL');
      final double rawPrice = (resolvedOrderType == 'MARKET' && !isMotilal) ? 0.0 : price;
      final resolvedPrice = (resolvedOrderType == 'LIMIT' && (isOpt || isFutureSym || isMcxUnderlying) && rawPrice > 0)
          ? ((rawPrice * 20.0).round() / 20.0)
          : rawPrice;

      final resp = await http.post(
        Uri.parse(endpoint),
        headers: headers,
        body: jsonEncode({
          if (accId != null && accId > 0) 'accId': accId,
          'clientId': account.clientId.trim().toUpperCase(),
          'tradingSymbol': resolvedSymbol,
          if (symbolTokenOverride != null && symbolTokenOverride.isNotEmpty) 'symbolToken': symbolTokenOverride,
          'exchange': resolvedExchange,
          'quantity': qty,
          'orderType': resolvedOrderType,
          'price': resolvedPrice,
          'productType': cleanProd,
          'variety': isAmo ? 'AMO' : 'NORMAL',
          'amo': isAmo ? 'Y' : 'N',
          'idempotencyKey': copyIdemKey,
        }),
      ).timeout(const Duration(seconds: 45));

      dynamic dec;
      try {
        dec = jsonDecode(resp.body);
      } catch (_) {}
      if (resp.statusCode == 200 || resp.statusCode == 201) {
        if (dec is Map) {
          final isErr = dec['status'] == false ||
              dec['status']?.toString().toUpperCase() == 'ERROR' ||
              (dec['error'] != null && dec['error'] != false);
          if (isErr) {
            return LiveOrderResult(success: false, orderId: '', message: (dec['message'] ?? 'Broker rejected order').toString());
          }
          final orderId = (dec['orderId'] ?? dec['uniqueOrderId'] ?? (dec['data'] is Map ? dec['data']['orderId'] : null))?.toString();
          if (orderId != null && orderId.isNotEmpty) {
            return LiveOrderResult(success: true, orderId: orderId, message: 'Order filled on ${account.broker}');
          }
        }
        return LiveOrderResult(
          success: false,
          orderId: '',
          message: 'Broker did not return an Order ID for ${account.clientId}',
        );
      } else {
        String errMsg = 'Broker rejected order (HTTP ${resp.statusCode})';
        if (dec is Map && dec['message'] != null) {
          errMsg = dec['message'].toString();
        }
        final lowerErr = errMsg.toLowerCase();
        if (allowRetry &&
            (lowerErr.contains('token unavailable') ||
                lowerErr.contains('session unavailable') ||
                lowerErr.contains('session expired') ||
                lowerErr.contains('invalid session') ||
                lowerErr.contains('not connected') ||
                lowerErr.contains('token expired') ||
                lowerErr.contains('ag800') ||
                lowerErr.contains('mo800') ||
                lowerErr.contains('deactivated'))) {
          final rec = await ServiceClass().refreshOrResyncAccountSession(
            clientId: account.clientId,
            accId: accId,
          );
          if (rec['success'] == true) {
            return await _dispatchLiveOrder(
              account: account,
              symbol: symbol,
              side: side,
              qty: qty,
              price: price,
              orderType: orderType,
              productType: productType,
              exchangeOverride: exchangeOverride,
              symbolTokenOverride: symbolTokenOverride,
              allowRetry: false,
              isAmo: isAmo,
            );
          }
          if (rec['message'] != null && rec['message'].toString().isNotEmpty) {
            errMsg = '$errMsg (${rec['message']})';
          }
        }
        return LiveOrderResult(success: false, orderId: '', message: errMsg);
      }
    } catch (e) {
      debugPrint('Error dispatching copy trade to ${account.clientId}: $e');
      return LiveOrderResult(success: false, orderId: '', message: e.toString());
    }
  }

  final Map<int, List<Map<String, dynamic>>> _lastGoodLegsByAcc = {};
  final Map<int, List<Map<String, dynamic>>> _lastGoodAllLegsByAcc = {};
  bool lastAnyAccountFailed = false;

  static double _inferMcxPnlFactor(
    String tsym,
    String exchange,
    int absQty,
    double buyAmt,
    double sellAmt,
    int buyQty,
    int sellQty,
    double buyAvg,
    double sellAvg,
    Map item,
  ) {
    final explicitMult = double.tryParse((item['multiplier'] ?? '0').toString()) ?? 0.0;
    if (explicitMult > 1.0 && absQty > 0 && absQty < explicitMult) {
      // Broker reports qty in lots (e.g. GOLDM qty=1, multiplier=10)
      return explicitMult;
    }
    if (buyQty > 0 && buyAvg > 0 && buyAmt > 0) {
      final ratio = buyAmt / (buyQty * buyAvg);
      if (ratio >= 1.5 && ratio <= 5000.0) return ratio;
    }
    if (sellQty > 0 && sellAvg > 0 && sellAmt > 0) {
      final ratio = sellAmt / (sellQty * sellAvg);
      if (ratio >= 1.5 && ratio <= 5000.0) return ratio;
    }
    final up = tsym.toUpperCase().replaceAll(' ', '');
    if (exchange == 'MCX' || up.startsWith('GOLD') || up.startsWith('SILVER')) {
      // GOLDM 1 lot = 100g, quoted per 10g -> 0.1x of gram qty (e.g. qty=100 -> factor=0.1, total=10) or qty=1 -> 10
      if (up.startsWith('GOLDM')) {
        return absQty >= 100 ? 0.1 : (absQty == 1 ? 10.0 : 1.0);
      }
      if (up.startsWith('SILVERM') && absQty == 1) return 5.0;
    }
    return 1.0;
  }

  /// Fetches every active account's non-zero open broker position legs.
  Future<List<Map<String, dynamic>>> fetchAllOpenPositionLegs() =>
      fetchAllPositionLegs(includeClosed: false);

  /// Fetches active account broker positions; when [includeClosed] is true,
  /// includes today's closed (netQty == 0) rows with broker-settled realised P&L.
  Future<List<Map<String, dynamic>>> fetchAllPositionLegs({bool includeClosed = false}) async {
    lastAnyAccountFailed = false;
    final headers = Map<String, String>.from(AuthHeaderHelper.getHeaders());
    if (_accounts.isEmpty || _accounts.any((a) => a.isActive && (resolveNumericAccId(a) ?? 0) <= 0)) {
      await fetchServerChildAccountsAndBalances();
    }
    final activeAccs = _accounts.where((a) => a.isActive && a.clientId.isNotEmpty).toList();
    final perAccFutures = activeAccs.map((acc) async {
      final int? accId = resolveNumericAccId(acc);
      if (accId == null || accId <= 0) {
        lastAnyAccountFailed = true;
        final cached = includeClosed ? _lastGoodAllLegsByAcc[accId ?? -1] : _lastGoodLegsByAcc[accId ?? -1];
        return List<Map<String, dynamic>>.from(cached ?? const []);
      }
      try {
        final posResp = await http
            .get(Uri.parse('${ApiUrls.baseUrl}/pyBrokerApi/order/positions?accId=$accId'), headers: headers)
            .timeout(const Duration(seconds: 15));
        if (posResp.statusCode != 200) {
          lastAnyAccountFailed = true;
          final cached = includeClosed ? _lastGoodAllLegsByAcc[accId] : _lastGoodLegsByAcc[accId];
          return List<Map<String, dynamic>>.from(cached ?? const []);
        }
        final decoded = jsonDecode(posResp.body);
        if (decoded is Map) {
          final st = (decoded['status'] ?? '').toString().toUpperCase();
          if (st == 'ERROR' || st == 'FAILED') {
            lastAnyAccountFailed = true;
            final cached = includeClosed ? _lastGoodAllLegsByAcc[accId] : _lastGoodLegsByAcc[accId];
            return List<Map<String, dynamic>>.from(cached ?? const []);
          }
        }
        final List<dynamic> list = decoded is Map && decoded['data'] is List
            ? decoded['data'] as List
            : (decoded is List ? decoded : const []);
        final openOut = <Map<String, dynamic>>[];
        final allOut = <Map<String, dynamic>>[];
        for (final item in list) {
          if (item is! Map) continue;
          final rawNet = int.tryParse((item['netqty'] ?? item['netQty'] ?? '0').toString()) ?? 0;
          final buyQty = int.tryParse((item['buyqty'] ?? item['daybuyqty'] ?? item['cfbuyqty'] ?? '0').toString()) ?? 0;
          final sellQty = int.tryParse((item['sellqty'] ?? item['daysellqty'] ?? item['cfsellqty'] ?? '0').toString()) ?? 0;
          final netQty = rawNet != 0 ? rawNet : (buyQty - sellQty);
          final bool isClosed = netQty == 0;
          if (isClosed && buyQty == 0 && sellQty == 0) continue;
          if (isClosed && !includeClosed) continue;
          final tsym = (item['tradingsymbol'] ?? item['tradingSymbol'] ?? item['tsym'] ?? '').toString().trim();
          if (tsym.isEmpty) continue;
          final ex = (item['exchange'] ?? item['exch'] ?? 'NSE').toString().toUpperCase();
          final rawProd = (item['producttype'] ?? item['productType'] ?? item['prd'] ?? 'INTRADAY').toString().toUpperCase();
          final prod = rawProd == 'I'
              ? 'INTRADAY'
              : (rawProd == 'C' ? 'DELIVERY' : (rawProd == 'M' ? 'CARRYFORWARD' : rawProd));
          final symTok = (item['symboltoken'] ?? item['symbolToken'] ?? item['token'] ?? '').toString();
          final buyAvg = double.tryParse((item['buyavgprice'] ?? item['daybuyavgprc'] ?? '0').toString()) ?? 0.0;
          final sellAvg = double.tryParse((item['sellavgprice'] ?? item['daysellavgprc'] ?? '0').toString()) ?? 0.0;
          final genAvg = double.tryParse((item['avgprice'] ?? item['netavgprc'] ?? item['averageprice'] ?? '0').toString()) ?? 0.0;
          final buyAmt = double.tryParse((item['buyamount'] ?? item['daybuyamt'] ?? '0').toString()) ?? 0.0;
          final sellAmt = double.tryParse((item['sellamount'] ?? item['daysellamt'] ?? '0').toString()) ?? 0.0;
          final avg = netQty < 0
              ? (sellAvg > 0 ? sellAvg : (genAvg > 0 ? genAvg : buyAvg))
              : (buyAvg > 0 ? buyAvg : (genAvg > 0 ? genAvg : sellAvg));
          final ltp = double.tryParse((item['ltp'] ?? item['lp'] ?? '0').toString()) ?? 0.0;
          final rawPnl = double.tryParse((item['pnl'] ?? '').toString());
          final rawM2m = double.tryParse((item['m2m'] ?? '').toString());
          final rawUnrealised = double.tryParse((item['unrealised'] ?? item['urmtom'] ?? '').toString());
          final rawRealised = double.tryParse((item['realised'] ?? item['rpnl'] ?? '').toString());
          final double effectiveLtp = ltp > 0 ? ltp : avg;
          final double factor = _inferMcxPnlFactor(
            tsym, ex, netQty.abs(), buyAmt, sellAmt, buyQty, sellQty, buyAvg, sellAvg, item,
          );
          final int closedQty = math.min(buyQty, sellQty) > 0 ? math.min(buyQty, sellQty) : (buyQty > 0 ? buyQty : sellQty);
          final double fallbackCalc = isClosed
              ? ((sellAmt > 0 && buyAmt > 0)
                  ? (sellAmt - buyAmt)
                  : ((sellAvg > 0 && buyAvg > 0 && closedQty > 0) ? ((sellAvg - buyAvg) * closedQty * factor) : 0.0))
              : ((effectiveLtp > 0 && avg > 0) ? ((effectiveLtp - avg) * netQty * factor) : 0.0);

          // Angel One frequently returns "pnl": "0.00" on closed rows (netqty==0) while actual P&L is in realised / m2m / sellAmt-buyAmt.
          final double totalPnl = isClosed
              ? ((rawRealised != null && rawRealised != 0.0)
                  ? rawRealised
                  : ((rawPnl != null && rawPnl != 0.0)
                      ? rawPnl
                      : ((rawM2m != null && rawM2m != 0.0) ? rawM2m : fallbackCalc)))
              : ((rawPnl != null && (rawPnl != 0.0 || ((rawUnrealised ?? 0.0) == 0.0 && (rawM2m ?? 0.0) == 0.0)))
                  ? rawPnl
                  : ((rawUnrealised != null || rawRealised != null)
                      ? ((rawUnrealised ?? 0.0) + (rawRealised ?? 0.0))
                      : (rawM2m ?? fallbackCalc)));
          final double openM2mPnl = isClosed
              ? 0.0
              : (rawUnrealised != null
                  ? ((rawUnrealised != 0.0 || (rawRealised != null && rawRealised != 0.0)) ? rawUnrealised : totalPnl)
                  : totalPnl);
          final double realisedPnl = (rawRealised != null && rawRealised != 0.0)
              ? rawRealised
              : (isClosed ? totalPnl : (rawRealised ?? 0.0));
          final bool hasBrokerPnl = rawPnl != null || rawUnrealised != null || rawM2m != null || rawRealised != null || (isClosed && fallbackCalc != 0.0);

          final row = <String, dynamic>{
            'account': acc,
            'accId': accId,
            'clientId': acc.clientId,
            'broker': acc.broker,
            'symbol': tsym,
            'exchange': ex,
            'symbolToken': symTok,
            'productType': prod,
            'netQty': netQty,
            'buyQty': buyQty,
            'sellQty': sellQty,
            'isClosed': isClosed,
            'avgPrice': avg,
            'buyAvg': buyAvg,
            'sellAvg': sellAvg,
            'ltp': effectiveLtp,
            // For open leg monitoring, use openM2mPnl so prior closed trades on same symbol don't skew SL/Target
            'pnl': isClosed ? totalPnl : openM2mPnl,
            'totalSymbolPnl': totalPnl,
            'realised': realisedPnl,
            'unrealised': rawUnrealised ?? openM2mPnl,
            'hasBrokerPnl': hasBrokerPnl,
          };
          allOut.add(row);
          if (!isClosed) {
            openOut.add(row);
          }
        }
        _lastGoodLegsByAcc[accId] = List<Map<String, dynamic>>.from(openOut);
        _lastGoodAllLegsByAcc[accId] = List<Map<String, dynamic>>.from(allOut);
        return includeClosed ? allOut : openOut;
      } catch (_) {
        lastAnyAccountFailed = true;
        final cached = includeClosed ? _lastGoodAllLegsByAcc[accId] : _lastGoodLegsByAcc[accId];
        return List<Map<String, dynamic>>.from(cached ?? const []);
      }
    }).toList();

    final nested = await Future.wait(perAccFutures);
    return nested.expand((e) => e).toList();
  }

  /// Squares off a list of open broker position legs cleanly in parallel with retry & marketable price buffers.
  Future<(int okCount, List<String> failedMessages)> squareOffPositionLegs(
    List<Map<String, dynamic>> legs,
  ) async {
    if (legs.isEmpty) return (0, <String>[]);
    final outcomes = await Future.wait(List.generate(legs.length, (idx) async {
      if (idx > 0) {
        await Future.delayed(Duration(milliseconds: idx * 60));
      }
      final leg = legs[idx];
      final int netQty = (leg['netQty'] as num).toInt();
      if (netQty == 0) return (true, '');
      ChildAccountConfig? acc = leg['account'] is ChildAccountConfig ? leg['account'] as ChildAccountConfig : null;
      final cid = (leg['clientId'] ?? '').toString();
      acc ??= _accounts.where((a) => a.clientId.toUpperCase() == cid.toUpperCase()).firstOrNull;
      if (acc == null) {
        final accId = (leg['accId'] as num?)?.toInt();
        acc = ChildAccountConfig(
          id: accId?.toString() ?? cid,
          name: cid,
          broker: (leg['broker'] ?? 'ANGELONE').toString(),
          clientId: cid,
        );
      }
      final tsym = (leg['symbol'] ?? '').toString();
      final ex = (leg['exchange'] ?? 'NSE').toString();
      final prod = (leg['productType'] ?? 'INTRADAY').toString();
      final symTok = (leg['symbolToken'] ?? '').toString();
      double ltp = (leg['ltp'] as num?)?.toDouble() ?? 0.0;
      if (ltp <= 0) {
        final q = LiveMarketDataService().getQuote(tsym);
        if (q != null && q.ltp > 0) ltp = q.ltp;
      }
      final exitSide = netQty > 0 ? 'SELL' : 'BUY';
      final upperTsym = tsym.toUpperCase().replaceAll(' ', '');
      final isOpt = RegExp(r'(?:^|\s|\d)(CE|PE)$').hasMatch(upperTsym) ||
          RegExp(r'^([A-Z&-]+?)(\d{1,2}[A-Z]{3}\d{2,4})?([CP])(\d+(?:\.\d+)?)$').hasMatch(upperTsym);
      final double bufferedOptPrice = isOpt && ltp > 0
          ? (((exitSide == 'SELL' ? math.max(0.05, ltp * 0.975) : ltp * 1.025) * 20.0).round() / 20.0)
          : 0.0;
      final res = await _dispatchLiveOrderWithRetry(
        account: acc,
        symbol: tsym,
        side: exitSide,
        qty: netQty.abs(),
        price: (isOpt && bufferedOptPrice > 0) ? bufferedOptPrice : 0.0,
        orderType: (isOpt && bufferedOptPrice > 0) ? 'LIMIT' : 'MARKET',
        productType: prod,
        exchangeOverride: ex,
        symbolTokenOverride: symTok,
      );
      if (res.success) {
        acc.lastOrderId = res.orderId;
        return (true, '');
      }
      return (false, '${acc.broker} ${acc.clientId} ($tsym): ${res.message}');
    }));

    int okCount = 0;
    final failed = <String>[];
    for (final o in outcomes) {
      if (o.$1) {
        okCount++;
      } else if (o.$2.isNotEmpty) {
        failed.add(o.$2);
      }
    }
    notifyListeners();
    return (okCount, failed);
  }

  Future<int> emergencySquareOffAll() async {
    final detailed = await emergencySquareOffDetailed();
    return detailed.squaredCount;
  }

  Future<EmergencyKillSwitchResult> emergencySquareOffDetailed() async {
    // 1. Freeze Auto-Execute & pause all running strategies FIRST so nothing re-fires during exit
    try {
      onEmergencyKillSwitchHook?.call();
    } catch (_) {}

    final headers = Map<String, String>.from(AuthHeaderHelper.getHeaders());
    if (_accounts.isEmpty || _accounts.any((a) => a.isActive && (resolveNumericAccId(a) ?? 0) <= 0)) {
      await fetchServerChildAccountsAndBalances();
    }
    final activeAccs = _accounts.where((a) => a.isActive && a.clientId.isNotEmpty).toList();

    // 2. Best-effort cancel any open/pending orders across active accounts
    int cancelledOrders = 0;
    final cancelCounts = await Future.wait(activeAccs.map((acc) async {
      final int? accId = resolveNumericAccId(acc);
      if (accId == null || accId <= 0) return 0;
      int accCancelled = 0;
      try {
        final histResp = await http
            .get(Uri.parse('${ApiUrls.baseUrl}/pyBrokerApi/order/history?accId=$accId'), headers: headers)
            .timeout(const Duration(seconds: 10));
        if (histResp.statusCode == 200) {
          final dec = jsonDecode(histResp.body);
          final List<dynamic> orders = dec is Map && dec['data'] is List
              ? dec['data'] as List
              : (dec is List ? dec : const []);
          for (final o in orders) {
            if (o is! Map) continue;
            final st = (o['status'] ?? o['orderstatus'] ?? '').toString().toUpperCase();
            final isPending = st == 'OPEN' || st == 'PENDING' || st == 'TRIGGER PENDING' || st == 'AFTER MARKET ORDER REQ RECEIVED';
            if (!isPending) continue;
            final oid = (o['orderid'] ?? o['orderId'] ?? o['norenordno'] ?? o['uniqueorderid'] ?? '').toString().trim();
            if (oid.isEmpty) continue;
            final variety = (o['variety'] ?? 'NORMAL').toString().trim();
            try {
              final cResp = await http
                  .post(
                    Uri.parse('${ApiUrls.baseUrl}/pyBrokerApi/cancelOrder'),
                    headers: headers,
                    body: jsonEncode({'accId': accId, 'orderId': oid, 'variety': variety}),
                  )
                  .timeout(const Duration(seconds: 8));
              if (cResp.statusCode == 200) accCancelled++;
            } catch (_) {}
          }
        }
      } catch (_) {}
      return accCancelled;
    }).toList());
    for (final c in cancelCounts) {
      cancelledOrders += c;
    }

    // 3. Fetch ALL non-zero open legs across active accounts and square off in parallel
    final openLegs = await fetchAllOpenPositionLegs();
    final outcome = await squareOffPositionLegs(openLegs);
    notifyListeners();
    return EmergencyKillSwitchResult(
      targetedLegs: openLegs.length,
      squaredCount: outcome.$1,
      cancelledOrdersCount: cancelledOrders,
      failedMessages: outcome.$2,
    );
  }
}
