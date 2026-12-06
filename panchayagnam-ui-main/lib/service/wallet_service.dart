import 'dart:convert';
import 'dart:html' as html;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../constants/api_url_constants.dart';
import '../constants/auth_header_helper.dart';

class WalletTransaction {
  final String id;
  final String title;
  final String type; // 'CREDIT' or 'DEBIT'
  final double amount;
  final String date;
  final String status;
  final String? utr;
  final String? assignedIp;

  WalletTransaction({
    required this.id,
    required this.title,
    required this.type,
    required this.amount,
    required this.date,
    this.status = 'COMPLETED',
    this.utr,
    this.assignedIp,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'type': type,
        'amount': amount,
        'date': date,
        'status': status,
        if (utr != null) 'utr': utr,
        if (assignedIp != null) 'assignedIp': assignedIp,
      };

  factory WalletTransaction.fromJson(Map<String, dynamic> map) =>
      WalletTransaction(
        id: (map['id'] ?? '').toString(),
        title: (map['title'] ?? '').toString(),
        type: (map['type'] ?? 'CREDIT').toString(),
        amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
        date: (map['date'] ?? '').toString(),
        status: (map['status'] ?? 'COMPLETED').toString(),
        utr: map['utr']?.toString(),
        assignedIp: map['assignedIp']?.toString(),
      );
}

class WalletService {
  static final WalletService _instance = WalletService._internal();
  factory WalletService() => _instance;
  static WalletService get instance => _instance;

  static const double costPerDematSlot = 500.0;
  static const String _legacyKeyBalance = 'py_wallet_balance_v3';
  static const String _legacyKeyTxns = 'py_wallet_txns_v3';
  static const String _storageKeySimClient = 'py_wallet_sim_client_mode';

  final ValueNotifier<double> balanceNotifier = ValueNotifier<double>(0.0);
  final List<WalletTransaction> _transactions = [];

  bool _isSimulatedClientMode = false;
  bool _isSyncing = false;

  WalletService._internal() {
    _purgeLegacySharedStorage();
    _loadFromStorage();
  }

  static void _purgeLegacySharedStorage() {
    try {
      // Remove un-scoped legacy keys so balances NEVER leak across new logins/numbers
      html.window.localStorage.remove(_legacyKeyBalance);
      html.window.localStorage.remove(_legacyKeyTxns);
    } catch (_) {}
  }

  static String get _currentUserScope {
    try {
      final uid = (html.window.sessionStorage['user_id'] ?? '').trim();
      if (uid.isNotEmpty && uid != '0') return uid;
      final phone = (html.window.sessionStorage['user_phoneNumber'] ??
              html.window.sessionStorage['user_phone'] ??
              '')
          .replaceAll(RegExp(r'\D'), '');
      if (phone.isNotEmpty) return phone;
    } catch (_) {}
    return 'guest';
  }

  String get _scopedBalanceKey => 'py_wallet_balance_v4_$_currentUserScope';
  String get _scopedTxnsKey => 'py_wallet_txns_v4_$_currentUserScope';

  /// Whether simulated client mode is active (allows owner to test client wallet restriction)
  bool get isSimulatedClientMode => _isSimulatedClientMode;
  set isSimulatedClientMode(bool val) {
    _isSimulatedClientMode = val;
    try {
      html.window.localStorage[_storageKeySimClient] = val.toString();
    } catch (_) {}
  }

  /// Strictly checks if the active session belongs to the OWNER (Bhaskar S / Super Admin)
  static bool get isOwner {
    try {
      final role = (html.window.sessionStorage['user_role'] ?? '').toUpperCase().trim();
      final uid = (html.window.sessionStorage['user_id'] ?? '').trim();
      final cleanPhone = (html.window.sessionStorage['user_phoneNumber'] ??
              html.window.sessionStorage['user_phone'] ??
              '')
          .replaceAll(RegExp(r'\D'), '');
      final name = (html.window.sessionStorage['user_fullName'] ?? '').toLowerCase();

      if (cleanPhone.endsWith('9553382135') || cleanPhone.contains('9553382135')) return true;
      if (name.contains('bhaskar')) return true;
      if (role == 'SUPER_ADMIN' || role == 'OWNER') return true;
      if (role != 'USER' && (uid == '1' || uid == '2')) return true;
    } catch (_) {}
    return false;
  }

  /// Returns true if the user is treated as Owner for wallet exemption (unless simulating client mode)
  bool get isOwnerExempt => isOwner && !_isSimulatedClientMode;

  double get balance => balanceNotifier.value;
  List<WalletTransaction> get transactions => List.unmodifiable(_transactions);

  void _loadFromStorage() {
    try {
      _isSimulatedClientMode =
          html.window.localStorage[_storageKeySimClient] == 'true';

      final scope = _currentUserScope;
      if (scope == 'guest') {
        balanceNotifier.value = 0.0;
        _transactions.clear();
        return;
      }

      final storedBalance = html.window.localStorage[_scopedBalanceKey];
      if (storedBalance != null && double.tryParse(storedBalance) != null) {
        balanceNotifier.value = double.parse(storedBalance);
      } else {
        // Brand-new users ALWAYS start strictly at ₹0.00 until money is added
        balanceNotifier.value = 0.0;
      }

      _transactions.clear();
      final storedTxns = html.window.localStorage[_scopedTxnsKey];
      if (storedTxns != null) {
        final decoded = jsonDecode(storedTxns);
        if (decoded is List) {
          for (final t in decoded) {
            if (t is Map) {
              _transactions.add(WalletTransaction.fromJson(Map<String, dynamic>.from(t)));
            }
          }
        }
      }
    } catch (_) {}
  }

  void _saveToStorage() {
    try {
      if (_currentUserScope == 'guest') return;
      html.window.localStorage[_scopedBalanceKey] = balanceNotifier.value.toString();
      final encoded = jsonEncode(_transactions.map((t) => t.toJson()).toList());
      html.window.localStorage[_scopedTxnsKey] = encoded;
    } catch (_) {}
  }

  /// Called immediately after login/registration or dashboard init to load THIS user's real DB wallet.
  Future<void> syncForCurrentUser() async {
    _purgeLegacySharedStorage();
    _transactions.clear();
    balanceNotifier.value = 0.0;
    _loadFromStorage();
    await syncFromBackend();
  }

  /// Called on logout so the next user signing in NEVER inherits previous wallet state.
  void resetForLogout() {
    _purgeLegacySharedStorage();
    _transactions.clear();
    balanceNotifier.value = 0.0;
  }

  Future<void> syncFromBackend() async {
    if (_isSyncing) return;
    final token = (html.window.sessionStorage['auth_token'] ?? '').trim();
    if (token.isEmpty) return;

    _isSyncing = true;
    try {
      final uri = Uri.parse('${ApiUrls.baseUrl}/api/v1/wallet/me');
      final resp = await http
          .get(uri, headers: AuthHeaderHelper.getHeaders())
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map && decoded['data'] is Map) {
          final data = Map<String, dynamic>.from(decoded['data'] as Map);
          final serverBal = (data['balance'] as num?)?.toDouble() ?? 0.0;
          balanceNotifier.value = serverBal;
          final rawTxns = data['transactions'];
          if (rawTxns is List) {
            _transactions.clear();
            for (final item in rawTxns) {
              if (item is Map) {
                _transactions.add(WalletTransaction.fromJson(Map<String, dynamic>.from(item)));
              }
            }
          }
          _saveToStorage();
        }
      }
    } catch (_) {
    } finally {
      _isSyncing = false;
    }
  }

  /// AlgoDelta Rule Check:
  /// Owner can add unlimited Demat accounts without adding money to wallet.
  /// Regular clients MUST have at least ₹500 in their wallet to add a Demat account + get Static IP.
  bool canAddDematAccount() {
    if (isOwnerExempt) {
      return true;
    }
    return balanceNotifier.value >= costPerDematSlot;
  }

  /// Calculates how many Demat accounts + Static IP slots the client can currently add (₹500 each)
  int get availableDematSlots {
    if (isOwnerExempt) return 999;
    return (balanceNotifier.value / costPerDematSlot).floor();
  }

  /// Deducts ₹500 from client's wallet locally (also enforced atomically on backend addAccount).
  bool deductForDematAccount({
    required String broker,
    required String clientId,
    String? nickname,
    String? assignedIp,
  }) {
    if (isOwnerExempt) {
      return true;
    }

    if (balanceNotifier.value >= costPerDematSlot) {
      balanceNotifier.value -= costPerDematSlot;
      final label = nickname != null && nickname.isNotEmpty ? nickname : '$broker $clientId';
      final txn = WalletTransaction(
        id: 'DEBIT_${DateTime.now().millisecondsSinceEpoch}',
        title: 'Demat + Static IP Slot: $label',
        type: 'DEBIT',
        amount: costPerDematSlot,
        date: _formatCurrentDate(),
        status: 'CONFIRMED',
        assignedIp: assignedIp,
      );
      _transactions.insert(0, txn);
      _saveToStorage();
      return true;
    }
    return false;
  }

  /// Adds funds to wallet and persists to backend PostgreSQL DB when authenticated.
  Future<void> addFunds(
    double amount, {
    String method = 'PhonePe UPI QR',
    String? utr,
  }) async {
    final token = (html.window.sessionStorage['auth_token'] ?? '').trim();
    if (token.isNotEmpty) {
      try {
        final uri = Uri.parse('${ApiUrls.baseUrl}/api/v1/wallet/recharge');
        final resp = await http
            .post(
              uri,
              headers: AuthHeaderHelper.getHeaders(),
              body: jsonEncode({
                'amount': amount,
                'method': method,
                if (utr != null && utr.isNotEmpty) 'utr': utr,
              }),
            )
            .timeout(const Duration(seconds: 8));
        if (resp.statusCode == 200) {
          final decoded = jsonDecode(resp.body);
          if (decoded is Map && decoded['data'] is Map) {
            final data = Map<String, dynamic>.from(decoded['data'] as Map);
            balanceNotifier.value = (data['balance'] as num?)?.toDouble() ?? (balanceNotifier.value + amount);
            final rawTxns = data['transactions'];
            if (rawTxns is List) {
              _transactions.clear();
              for (final item in rawTxns) {
                if (item is Map) {
                  _transactions.add(WalletTransaction.fromJson(Map<String, dynamic>.from(item)));
                }
              }
            }
            _saveToStorage();
            return;
          }
        }
      } catch (_) {}
    }

    // Fallback when offline
    balanceNotifier.value += amount;
    final txn = WalletTransaction(
      id: 'CREDIT_${DateTime.now().millisecondsSinceEpoch}',
      title: 'Panchayagnam Wallet Deposit via $method',
      type: 'CREDIT',
      amount: amount,
      date: _formatCurrentDate(),
      status: 'CONFIRMED',
      utr: utr,
    );
    _transactions.insert(0, txn);
    _saveToStorage();
  }

  static String _formatCurrentDate() {
    final now = DateTime.now();
    return '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
  }
}
