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
  final ValueNotifier<double> pendingAmountNotifier = ValueNotifier<double>(0.0);
  final ValueNotifier<int> pendingApprovalsCountNotifier = ValueNotifier<int>(0);
  final ValueNotifier<List<Map<String, dynamic>>> pendingApprovalsListNotifier =
      ValueNotifier<List<Map<String, dynamic>>>(const []);
  final List<WalletTransaction> _transactions = [];
  final List<Map<String, dynamic>> _pendingRequests = [];

  List<Map<String, dynamic>> get pendingRequests => List.unmodifiable(_pendingRequests);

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

  static bool _isOwnerPhone(String rawPhone) {
    final digits = rawPhone.replaceAll(RegExp(r'\D'), '');
    return digits.endsWith('9553382135') || digits.endsWith('9390076827');
  }

  /// Strictly checks if the active session belongs to the OWNER (Bhaskar S / Super Admin)
  static bool get isOwner {
    try {
      final role = (html.window.sessionStorage['user_role'] ?? '').toUpperCase().trim();
      final uid = (html.window.sessionStorage['user_id'] ?? '').trim();
      final rawPhone = (html.window.sessionStorage['user_phoneNumber'] ??
              html.window.sessionStorage['user_phone'] ??
              '')
          .trim();
      final name = (html.window.sessionStorage['user_fullName'] ?? '').toLowerCase();

      if (_isOwnerPhone(rawPhone)) return true;
      if (html.window.sessionStorage['py_server_owner_exempt_$_currentUserScope'] == 'true') return true;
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
    _pendingRequests.clear();
    balanceNotifier.value = 0.0;
    pendingAmountNotifier.value = 0.0;
    _loadFromStorage();
    await syncFromBackend();
  }

  /// Called on logout so the next user signing in NEVER inherits previous wallet state.
  void resetForLogout() {
    _purgeLegacySharedStorage();
    _transactions.clear();
    _pendingRequests.clear();
    balanceNotifier.value = 0.0;
    pendingAmountNotifier.value = 0.0;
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
          if (data['isOwnerExempt'] == true) {
            html.window.sessionStorage['py_server_owner_exempt_$_currentUserScope'] = 'true';
          }
          final serverBal = (data['balance'] as num?)?.toDouble() ?? 0.0;
          balanceNotifier.value = serverBal;
          pendingAmountNotifier.value = (data['pendingAmount'] as num?)?.toDouble() ?? 0.0;
          final rawPending = data['pendingRequests'];
          if (rawPending is List) {
            _pendingRequests
              ..clear()
              ..addAll(rawPending.whereType<Map>().map((e) => Map<String, dynamic>.from(e)));
          }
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

  /// Panchayagnam Wallet Rule Check:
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

  /// Submits wallet recharge UTR for Owner verification (or direct-credits ONLY if Owner).
  /// Never increases client balance locally without backend Owner approval.
  Future<Map<String, dynamic>> addFunds(
    double amount, {
    String method = 'PhonePe UPI QR',
    String? utr,
  }) async {
    final token = (html.window.sessionStorage['auth_token'] ?? '').trim();
    if (token.isEmpty) {
      return {
        'success': false,
        'pendingApproval': false,
        'message': 'Please log in again before submitting a wallet recharge.',
      };
    }

    try {
      final uri = Uri.parse('${ApiUrls.baseUrl}/api/v1/wallet/recharge');
      final resp = await http
          .post(
            uri,
            headers: AuthHeaderHelper.getHeaders(),
            body: jsonEncode({
              'amount': amount,
              'method': method,
              if (utr != null && utr.trim().isNotEmpty) 'utr': utr.trim(),
            }),
          )
          .timeout(const Duration(seconds: 12));

      Map<String, dynamic> decoded = {};
      try {
        final raw = jsonDecode(resp.body);
        if (raw is Map<String, dynamic>) decoded = raw;
      } catch (_) {}

      if (resp.statusCode == 200 && decoded['data'] is Map) {
        final data = Map<String, dynamic>.from(decoded['data'] as Map);
        balanceNotifier.value = (data['balance'] as num?)?.toDouble() ?? balanceNotifier.value;
        pendingAmountNotifier.value = (data['pendingAmount'] as num?)?.toDouble() ?? 0.0;
        final rawPending = data['pendingRequests'];
        if (rawPending is List) {
          _pendingRequests
            ..clear()
            ..addAll(rawPending.whereType<Map>().map((e) => Map<String, dynamic>.from(e)));
        }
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
        final isPending = (data['approvalStatus']?.toString().toUpperCase() ?? '') == 'PENDING_APPROVAL';
        return {
          'success': true,
          'pendingApproval': isPending,
          'message': (decoded['message'] ?? (isPending ? 'UTR submitted! Awaiting Owner approval.' : 'Wallet credited successfully')).toString(),
        };
      }

      return {
        'success': false,
        'pendingApproval': false,
        'message': (decoded['message'] ?? decoded['error'] ?? 'Payment verification request rejected (HTTP ${resp.statusCode})').toString(),
      };
    } catch (e) {
      return {
        'success': false,
        'pendingApproval': false,
        'message': 'Unable to contact wallet server: $e',
      };
    }
  }

  Future<Map<String, dynamic>> createRazorpayOrder(double amount, {String plan = 'Wallet Recharge'}) async {
    try {
      final resp = await http
          .post(
            Uri.parse('${ApiUrls.baseUrl}/api/v1/wallet/razorpay/create-order'),
            headers: AuthHeaderHelper.getHeaders(),
            body: jsonEncode({'amount': amount, 'plan': plan}),
          )
          .timeout(const Duration(seconds: 15));
      Map<String, dynamic> decoded = {};
      try {
        final raw = jsonDecode(resp.body);
        if (raw is Map<String, dynamic>) decoded = raw;
      } catch (_) {}
      final data = decoded['data'] is Map ? Map<String, dynamic>.from(decoded['data'] as Map) : <String, dynamic>{};
      if (resp.statusCode == 200) {
        return {
          'success': true,
          'configured': data['configured'] == true,
          'data': data,
          'message': (data['message'] ?? decoded['message'] ?? '').toString(),
        };
      }
      return {
        'success': false,
        'configured': false,
        'message': (decoded['message'] ?? decoded['error'] ?? 'Order creation failed (HTTP ${resp.statusCode})').toString(),
      };
    } catch (e) {
      return {'success': false, 'configured': false, 'message': 'Unable to contact Razorpay order API: $e'};
    }
  }

  Future<Map<String, dynamic>> verifyAndCreditRazorpayPayment({
    required String orderId,
    required String paymentId,
    required String signature,
    String plan = 'Wallet Recharge',
  }) async {
    try {
      final resp = await http
          .post(
            Uri.parse('${ApiUrls.baseUrl}/api/v1/wallet/razorpay/verify'),
            headers: AuthHeaderHelper.getHeaders(),
            body: jsonEncode({
              'razorpayOrderId': orderId,
              'razorpayPaymentId': paymentId,
              'razorpaySignature': signature,
              'plan': plan,
            }),
          )
          .timeout(const Duration(seconds: 20));
      Map<String, dynamic> decoded = {};
      try {
        final raw = jsonDecode(resp.body);
        if (raw is Map<String, dynamic>) decoded = raw;
      } catch (_) {}
      if (resp.statusCode == 200 && decoded['data'] is Map) {
        final data = Map<String, dynamic>.from(decoded['data'] as Map);
        balanceNotifier.value = (data['balance'] as num?)?.toDouble() ?? balanceNotifier.value;
        pendingAmountNotifier.value = (data['pendingAmount'] as num?)?.toDouble() ?? 0.0;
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
        return {
          'success': true,
          'data': data,
          'message': (decoded['message'] ?? 'Payment verified & wallet credited').toString(),
        };
      }
      return {
        'success': false,
        'message': (decoded['message'] ?? decoded['error'] ?? 'Verification failed (HTTP ${resp.statusCode})').toString(),
      };
    } catch (e) {
      return {'success': false, 'message': 'Unable to verify payment: $e'};
    }
  }

  Future<void> refreshOwnerPendingSummary() async {
    if (!isOwnerExempt) return;
    try {
      final resp = await http
          .get(
            Uri.parse('${ApiUrls.baseUrl}/api/v1/wallet/admin/pending-summary'),
            headers: AuthHeaderHelper.getHeaders(),
          )
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map && decoded['data'] is Map) {
          final data = Map<String, dynamic>.from(decoded['data'] as Map);
          final cnt = (data['pendingCount'] as num?)?.toInt() ?? 0;
          final rawLatest = data['latest'] is List
              ? (data['latest'] as List)
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList()
              : <Map<String, dynamic>>[];
          pendingApprovalsCountNotifier.value = cnt;
          pendingApprovalsListNotifier.value = rawLatest;
        }
      }
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> fetchAdminWalletRequests() async {
    try {
      final resp = await http
          .get(
            Uri.parse('${ApiUrls.baseUrl}/api/v1/wallet/admin/requests'),
            headers: AuthHeaderHelper.getHeaders(),
          )
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map && decoded['data'] is List) {
          return (decoded['data'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      }
    } catch (_) {}
    return [];
  }

  Future<Map<String, dynamic>> approveWalletRequest(int requestId, {String? remarks}) async {
    try {
      final resp = await http
          .post(
            Uri.parse('${ApiUrls.baseUrl}/api/v1/wallet/admin/requests/$requestId/approve'),
            headers: AuthHeaderHelper.getHeaders(),
            body: jsonEncode({if (remarks != null && remarks.isNotEmpty) 'remarks': remarks}),
          )
          .timeout(const Duration(seconds: 12));
      final decoded = jsonDecode(resp.body);
      if (resp.statusCode == 200) {
        await refreshOwnerPendingSummary();
      }
      return {
        'success': resp.statusCode == 200,
        'message': (decoded is Map ? (decoded['message'] ?? decoded['error']) : null)?.toString() ?? 'Request processed',
      };
    } catch (e) {
      return {'success': false, 'message': 'Approval error: $e'};
    }
  }

  Future<Map<String, dynamic>> rejectWalletRequest(int requestId, {String? remarks}) async {
    try {
      final resp = await http
          .post(
            Uri.parse('${ApiUrls.baseUrl}/api/v1/wallet/admin/requests/$requestId/reject'),
            headers: AuthHeaderHelper.getHeaders(),
            body: jsonEncode({if (remarks != null && remarks.isNotEmpty) 'remarks': remarks}),
          )
          .timeout(const Duration(seconds: 12));
      final decoded = jsonDecode(resp.body);
      if (resp.statusCode == 200) {
        await refreshOwnerPendingSummary();
      }
      return {
        'success': resp.statusCode == 200,
        'message': (decoded is Map ? (decoded['message'] ?? decoded['error']) : null)?.toString() ?? 'Request rejected',
      };
    } catch (e) {
      return {'success': false, 'message': 'Rejection error: $e'};
    }
  }

  static String _formatCurrentDate() {
    final now = DateTime.now();
    return '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
  }
}
