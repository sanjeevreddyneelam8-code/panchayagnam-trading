import 'dart:html' as html;
import 'package:flutter/material.dart';
import '../reusable_widets/payment_gateway_dialog.dart';
import 'wallet_service.dart';

/// Centralized state manager for Dedicated Static IP unlock and payment status.
/// Static IP is NOT visible upon initial login.
/// It becomes visible and active only AFTER payment, adding money to wallet,
/// or scanning the UPI QR code.
class StaticIpService {
  static const String staticIp = '200.97.177.140';
  static const String storageKey = 'has_paid_static_ip';

  static bool get isSuperAdminOwner {
    try {
      final role = (html.window.sessionStorage['user_role'] ?? '').toUpperCase();
      final uid = (html.window.sessionStorage['user_id'] ?? '').trim();
      final cleanPhone = (html.window.sessionStorage['user_phoneNumber'] ??
              html.window.sessionStorage['user_phone'] ??
              '')
          .replaceAll(RegExp(r'\D'), '');
      return role == 'SUPER_ADMIN' ||
          cleanPhone.endsWith('9553382135') ||
          cleanPhone.endsWith('9390076827') ||
          (role != 'USER' && (uid == '1' || uid == '2'));
    } catch (_) {
      return false;
    }
  }

  static String get visibleStaticIp =>
      isSuperAdminOwner ? staticIp : 'Protected Pool IP';

  /// Min 1 Demat slot (₹500) in wallet (or Owner) is required to view assigned Static IP
  /// so unpaid logins cannot copy and resell pool IPs while paid clients can create broker API keys.
  static bool get canRevealStaticIp =>
      isSuperAdminOwner || WalletService.instance.canAddDematAccount();

  static final ValueNotifier<bool> isUnlockedNotifier =
      ValueNotifier<bool>(_checkIsUnlocked());

  static void _purgeLegacyLocalStorage() {
    try {
      html.window.localStorage.remove(storageKey);
      html.window.localStorage.remove('static_ip_unlocked');
      html.window.localStorage.remove('static_ip_days');
      html.window.localStorage.remove('static_ip_plan');
      html.window.localStorage.remove('static_ip_txn_id');
    } catch (_) {}
  }

  static bool _checkIsUnlocked() {
    _purgeLegacyLocalStorage();
    try {
      final role = (html.window.sessionStorage['user_role'] ?? '').toUpperCase();
      final uid = (html.window.sessionStorage['user_id'] ?? '').trim();
      final cleanPhone = (html.window.sessionStorage['user_phoneNumber'] ??
              html.window.sessionStorage['user_phone'] ??
              '')
          .replaceAll(RegExp(r'\D'), '');

      // Strictly Owner only
      final isOwner = role == 'SUPER_ADMIN' ||
          cleanPhone.endsWith('9553382135') ||
          cleanPhone.endsWith('9390076827') ||
          (role != 'USER' && (uid == '1' || uid == '2'));
      if (isOwner) {
        return true;
      }

      // For regular clients:
      // Only unlock if subscription was approved by owner and is active
      final expiredFlag = html.window.sessionStorage['expiredFlag'];
      final expiresInDays =
          int.tryParse(html.window.sessionStorage['expiresInDays'] ?? '0') ?? 0;
      if (expiredFlag == 'false' && expiresInDays > 0) {
        return true;
      }

      // For regular clients: never unlock from local storage flags!
      // Must be confirmed by backend server approval.
      try {
        html.window.sessionStorage.remove(storageKey);
        html.window.sessionStorage.remove('static_ip_unlocked');
        html.window.sessionStorage.remove('static_ip_days');
        html.window.sessionStorage.remove('static_ip_plan');
        html.window.sessionStorage.remove('static_ip_txn_id');
      } catch (_) {}
      return false;
    } catch (_) {
      return false;
    }
  }

  static bool get isUnlocked => isUnlockedNotifier.value;

  static int get daysRemaining {
    try {
      final days = html.window.sessionStorage['static_ip_days'];
      if (days != null && int.tryParse(days) != null) {
        return int.parse(days);
      }
    } catch (_) {}
    return isUnlocked ? 30 : 0;
  }

  /// Mark Dedicated Static IP as unlocked for the active browser session only.
  static void unlock({String plan = 'Dedicated Static IP', String? txnId}) {
    _purgeLegacyLocalStorage();
    try {
      html.window.sessionStorage[storageKey] = 'true';
      html.window.sessionStorage['static_ip_days'] = '30';
      html.window.sessionStorage['static_ip_plan'] = plan;
      if (txnId != null) {
        html.window.sessionStorage['static_ip_txn_id'] = txnId;
      }
    } catch (_) {}
    isUnlockedNotifier.value = true;
  }

  /// Lock Dedicated Static IP (used on logout, test mode, or reset).
  static void lock() {
    _purgeLegacyLocalStorage();
    try {
      html.window.sessionStorage.remove(storageKey);
      html.window.sessionStorage.remove('static_ip_unlocked');
      html.window.sessionStorage.remove('static_ip_days');
      html.window.sessionStorage.remove('static_ip_plan');
      html.window.sessionStorage.remove('static_ip_txn_id');
    } catch (_) {}
    isUnlockedNotifier.value = false;
  }

  /// Open Payment / QR Code / Wallet dialog to activate Dedicated Static IP
  static Future<void> showPaymentOrQrDialog(
    BuildContext context, {
    VoidCallback? onSuccess,
  }) async {
    await PaymentGatewayDialog.show(
      context,
      initialPlan: 'Dedicated Static IP',
      initialAmount: 1500.0,
      onPaymentSuccess: (amount, plan, txnId) {
        unlock(plan: plan, txnId: txnId);
        onSuccess?.call();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Payment verified ($txnId)! Dedicated Static IP ${visibleStaticIp} is now unlocked and active.',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            backgroundColor: const Color(0xFF059669),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
          ),
        );
      },
    );
  }
}
