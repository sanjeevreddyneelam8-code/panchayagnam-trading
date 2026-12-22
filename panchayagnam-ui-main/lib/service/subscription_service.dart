import 'dart:convert';
import 'dart:html' as html;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../constants/api_url_constants.dart';
import '../constants/auth_header_helper.dart';
import 'static_ip_service.dart';
import 'wallet_service.dart';

class SubscriptionBillingEntry {
  final int id;
  final String planName;
  final int billingCycleDays;
  final double amount;
  final String method;
  final String utr;
  final String status; // PAID, PENDING, FAILED
  final String remarks;
  final String date;

  SubscriptionBillingEntry({
    required this.id,
    required this.planName,
    required this.billingCycleDays,
    required this.amount,
    required this.method,
    required this.utr,
    required this.status,
    required this.remarks,
    required this.date,
  });

  factory SubscriptionBillingEntry.fromJson(Map<String, dynamic> m) {
    return SubscriptionBillingEntry(
      id: (m['id'] as num?)?.toInt() ?? 0,
      planName: (m['planName'] ?? 'Panchayagnam 30-Day Pro').toString(),
      billingCycleDays: (m['billingCycleDays'] as num?)?.toInt() ?? 30,
      amount: (m['amount'] as num?)?.toDouble() ?? 500.0,
      method: (m['method'] ?? '').toString(),
      utr: (m['utr'] ?? '').toString(),
      status: (m['status'] ?? 'PENDING').toString().toUpperCase(),
      remarks: (m['remarks'] ?? '').toString(),
      date: (m['date'] ?? '').toString(),
    );
  }
}

class SubscriptionStatusInfo {
  final int subscriptionId;
  final int userId;
  final String fullName;
  final String planName;
  final String status; // TRIAL, ACTIVE, EXPIRED
  final bool isTrial;
  final String paymentStatus; // NO_PAYMENT_REQUIRED, PAID, PENDING, FAILED, EXPIRED
  final double amountPaid;
  final double monthlyFee;
  final String startDateFormatted;
  final String endDateFormatted;
  final int cycleDay;
  final int totalCycleDays;
  final int daysRemaining;
  final bool expired;
  final bool tradingAllowed;
  final int maxDematAccounts;
  final int currentDematCount;
  final int activeDematCount;
  final int pausedAccountCount;
  final String notificationLevel; // NONE, WARNING, EXPIRED
  final String notificationMessage;
  final bool canRenew;
  final bool isOwnerExempt;
  final bool isLegacyUser;
  final int activeRenewalsCount;
  final List<SubscriptionBillingEntry> billingHistory;

  const SubscriptionStatusInfo({
    required this.subscriptionId,
    required this.userId,
    required this.fullName,
    required this.planName,
    required this.status,
    required this.isTrial,
    required this.paymentStatus,
    required this.amountPaid,
    required this.monthlyFee,
    required this.startDateFormatted,
    required this.endDateFormatted,
    required this.cycleDay,
    required this.totalCycleDays,
    required this.daysRemaining,
    required this.expired,
    required this.tradingAllowed,
    required this.maxDematAccounts,
    required this.currentDematCount,
    required this.activeDematCount,
    required this.pausedAccountCount,
    required this.notificationLevel,
    required this.notificationMessage,
    required this.canRenew,
    required this.isOwnerExempt,
    this.isLegacyUser = false,
    this.activeRenewalsCount = 1,
    required this.billingHistory,
  });

  factory SubscriptionStatusInfo.fromJson(Map<String, dynamic> m) {
    final rawHist = m['billingHistory'];
    final history = <SubscriptionBillingEntry>[];
    if (rawHist is List) {
      for (final item in rawHist) {
        if (item is Map) {
          history.add(SubscriptionBillingEntry.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    return SubscriptionStatusInfo(
      subscriptionId: (m['subscriptionId'] as num?)?.toInt() ?? 0,
      userId: (m['userId'] as num?)?.toInt() ?? 0,
      fullName: (m['fullName'] ?? '').toString(),
      planName: (m['planName'] ?? '5-Day Free Trial').toString(),
      status: (m['status'] ?? 'TRIAL').toString().toUpperCase(),
      isTrial: m['isTrial'] == true,
      paymentStatus: (m['paymentStatus'] ?? 'NO_PAYMENT_REQUIRED').toString().toUpperCase(),
      amountPaid: (m['amountPaid'] as num?)?.toDouble() ?? 0.0,
      monthlyFee: (m['monthlyFee'] as num?)?.toDouble() ?? 500.0,
      startDateFormatted: (m['startDateFormatted'] ?? '-').toString(),
      endDateFormatted: (m['endDateFormatted'] ?? '-').toString(),
      cycleDay: (m['cycleDay'] as num?)?.toInt() ?? 1,
      totalCycleDays: (m['totalCycleDays'] as num?)?.toInt() ?? 5,
      daysRemaining: (m['daysRemaining'] as num?)?.toInt() ?? 0,
      expired: m['expired'] == true,
      tradingAllowed: m['tradingAllowed'] != false,
      maxDematAccounts: (m['maxDematAccounts'] as num?)?.toInt() ?? 2,
      currentDematCount: (m['currentDematCount'] as num?)?.toInt() ?? 0,
      activeDematCount: (m['activeDematCount'] as num?)?.toInt() ?? 0,
      pausedAccountCount: (m['pausedAccountCount'] as num?)?.toInt() ?? 0,
      notificationLevel: (m['notificationLevel'] ?? 'NONE').toString().toUpperCase(),
      notificationMessage: (m['notificationMessage'] ?? '').toString(),
      canRenew: m['canRenew'] != false,
      isOwnerExempt: m['isOwnerExempt'] == true,
      isLegacyUser: m['isLegacyUser'] == true,
      activeRenewalsCount: (m['activeRenewalsCount'] as num?)?.toInt() ??
          (m['isTrial'] == true ? 0 : (((m['totalCycleDays'] as num?)?.toInt() ?? 30) / 30).round()),
      billingHistory: history,
    );
  }
}

class SubscriptionService {
  static final SubscriptionService _instance = SubscriptionService._internal();
  factory SubscriptionService() => _instance;
  static SubscriptionService get instance => _instance;

  SubscriptionService._internal();

  final ValueNotifier<SubscriptionStatusInfo?> statusNotifier =
      ValueNotifier<SubscriptionStatusInfo?>(null);

  bool _isSyncing = false;

  SubscriptionStatusInfo? get current => statusNotifier.value;

  bool get isOwnerExempt => WalletService.instance.isOwnerExempt || (current?.isOwnerExempt == true);

  bool get isLegacyUser => current?.isLegacyUser == true;

  bool get isExpired {
    if (isOwnerExempt || isLegacyUser) return false;
    final st = current;
    if (st != null) return st.expired;
    return html.window.sessionStorage['expiredFlag'] == 'true';
  }

  bool get isTradingAllowed {
    if (isOwnerExempt || isLegacyUser) return true;
    final st = current;
    if (st != null) return st.tradingAllowed;
    return !isExpired;
  }

  bool get isTrialActive {
    final st = current;
    if (st == null || st.isLegacyUser) return false;
    return st.isTrial && !st.expired;
  }

  /// Checks whether adding another Demat account is permitted right now.
  /// Old/legacy users keep the classic ₹500/slot wallet rule;
  /// New users in 5-day Free Trial get up to 2 Demat accounts without payment.
  bool canAddDematAccount({int? existingCountOverride}) {
    if (isOwnerExempt) return true;
    final st = current;
    if (st == null || st.isLegacyUser) {
      return WalletService.instance.canAddDematAccount();
    }
    if (st.expired) return false;
    final count = existingCountOverride ?? st.currentDematCount;
    if (st.isTrial) {
      return count < st.maxDematAccounts;
    }
    if (count < 2) return true;
    return WalletService.instance.canAddDematAccount();
  }

  String dematBlockReason({int? existingCountOverride}) {
    final st = current;
    if (st == null) {
      return 'Add ₹500 to your wallet to connect a Demat account.';
    }
    final count = existingCountOverride ?? st.currentDematCount;
    if (st.expired) {
      return st.notificationMessage.isNotEmpty
          ? st.notificationMessage
          : 'Your subscription has expired. Please renew your subscription to continue.';
    }
    if (st.isTrial && count >= st.maxDematAccounts) {
      return 'Free trial limit reached: Maximum ${st.maxDematAccounts} Demat accounts allowed during the 5-day free trial. Renew to the 30-day Pro plan to add more.';
    }
    return 'Wallet balance is required for additional Demat slots beyond 2 (₹500 / account / month).';
  }

  Future<SubscriptionStatusInfo?> syncForCurrentUser() async {
    return await syncFromBackend();
  }

  void resetForLogout() {
    statusNotifier.value = null;
  }

  Future<SubscriptionStatusInfo?> syncFromBackend() async {
    if (_isSyncing) return statusNotifier.value;
    final token = (html.window.sessionStorage['auth_token'] ?? '').trim();
    if (token.isEmpty) return null;

    _isSyncing = true;
    try {
      final resp = await http
          .get(
            Uri.parse('${ApiUrls.baseUrl}/api/v1/subscription/me'),
            headers: AuthHeaderHelper.getHeaders(),
          )
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map && decoded['data'] is Map) {
          final info = SubscriptionStatusInfo.fromJson(
            Map<String, dynamic>.from(decoded['data'] as Map),
          );
          statusNotifier.value = info;
          _syncSessionStorageAndStaticIp(info);
          return info;
        }
      }
    } catch (_) {
    } finally {
      _isSyncing = false;
    }
    return statusNotifier.value;
  }

  void _syncSessionStorageAndStaticIp(SubscriptionStatusInfo info) {
    try {
      html.window.sessionStorage['expiredFlag'] = info.expired.toString();
      html.window.sessionStorage['expiresInDays'] = info.daysRemaining.toString();
      if (info.isOwnerExempt || info.tradingAllowed) {
        StaticIpService.unlock(plan: info.planName);
      } else {
        StaticIpService.lock();
      }
    } catch (_) {}
  }

  Future<Map<String, dynamic>> renewViaWallet({double amount = 500.0}) async {
    try {
      final resp = await http
          .post(
            Uri.parse('${ApiUrls.baseUrl}/api/v1/subscription/renew'),
            headers: AuthHeaderHelper.getHeaders(),
            body: jsonEncode({
              'paymentMethod': 'WALLET',
              'amount': amount,
            }),
          )
          .timeout(const Duration(seconds: 12));
      final decoded = jsonDecode(resp.body);
      final data = (decoded is Map && decoded['data'] is Map)
          ? Map<String, dynamic>.from(decoded['data'] as Map)
          : null;
      if (resp.statusCode == 200 && data != null) {
        final info = SubscriptionStatusInfo.fromJson(data);
        statusNotifier.value = info;
        _syncSessionStorageAndStaticIp(info);
        await WalletService.instance.syncFromBackend();
        return {
          'success': true,
          'message': decoded['message']?.toString() ?? 'Subscription renewed for 30 days!',
          'reactivatedAccountsCount': (data['reactivatedAccountsCount'] as num?)?.toInt() ?? 0,
        };
      }
      await syncFromBackend();
      return {
        'success': false,
        'message': (decoded is Map ? decoded['message'] : null)?.toString() ??
            'Payment failed. Subscription was not activated and paused accounts remain paused.',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Subscription renewal error: $e',
      };
    }
  }

  Future<Map<String, dynamic>> submitUpiRenewal({
    double amount = 500.0,
    required String utr,
  }) async {
    try {
      final resp = await http
          .post(
            Uri.parse('${ApiUrls.baseUrl}/api/v1/subscription/renew'),
            headers: AuthHeaderHelper.getHeaders(),
            body: jsonEncode({
              'paymentMethod': 'UPI_UTR',
              'amount': amount,
              'utr': utr.trim(),
            }),
          )
          .timeout(const Duration(seconds: 12));
      final decoded = jsonDecode(resp.body);
      final data = (decoded is Map && decoded['data'] is Map)
          ? Map<String, dynamic>.from(decoded['data'] as Map)
          : null;
      if (resp.statusCode == 200 && data != null) {
        final info = SubscriptionStatusInfo.fromJson(data);
        statusNotifier.value = info;
        _syncSessionStorageAndStaticIp(info);
        return {
          'success': true,
          'pendingApproval': true,
          'message': decoded['message']?.toString() ??
              'UTR submitted for Owner confirmation before 30-day activation.',
        };
      }
      await syncFromBackend();
      return {
        'success': false,
        'message': (decoded is Map ? decoded['message'] : null)?.toString() ??
            'Unable to verify UPI UTR submission.',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'UPI subscription submission error: $e',
      };
    }
  }

  Future<List<Map<String, dynamic>>> fetchAdminSubscriptionPayments() async {
    try {
      final resp = await http
          .get(
            Uri.parse('${ApiUrls.baseUrl}/api/v1/subscription/admin/payments'),
            headers: AuthHeaderHelper.getHeaders(),
          )
          .timeout(const Duration(seconds: 10));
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
    return const [];
  }

  Future<Map<String, dynamic>> approveAdminPayment(int paymentId) async {
    try {
      final resp = await http
          .post(
            Uri.parse('${ApiUrls.baseUrl}/api/v1/subscription/admin/payments/$paymentId/approve'),
            headers: AuthHeaderHelper.getHeaders(),
            body: jsonEncode({'remarks': 'Approved by Owner via Dashboard'}),
          )
          .timeout(const Duration(seconds: 12));
      final decoded = jsonDecode(resp.body);
      return {
        'success': resp.statusCode == 200,
        'message': (decoded is Map ? decoded['message'] : null)?.toString() ?? 'Processed',
      };
    } catch (e) {
      return {'success': false, 'message': 'Error: $e'};
    }
  }

  Future<Map<String, dynamic>> rejectAdminPayment(int paymentId, {String? remarks}) async {
    try {
      final resp = await http
          .post(
            Uri.parse('${ApiUrls.baseUrl}/api/v1/subscription/admin/payments/$paymentId/reject'),
            headers: AuthHeaderHelper.getHeaders(),
            body: jsonEncode({'remarks': remarks ?? 'Payment verification failed'}),
          )
          .timeout(const Duration(seconds: 12));
      final decoded = jsonDecode(resp.body);
      return {
        'success': resp.statusCode == 200,
        'message': (decoded is Map ? decoded['message'] : null)?.toString() ?? 'Processed',
      };
    } catch (e) {
      return {'success': false, 'message': 'Error: $e'};
    }
  }
}
