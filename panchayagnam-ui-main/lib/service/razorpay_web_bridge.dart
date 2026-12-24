import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;

class RazorpayCheckoutResult {
  final bool ok;
  final bool cancelled;
  final String orderId;
  final String paymentId;
  final String signature;
  final String error;

  const RazorpayCheckoutResult({
    required this.ok,
    this.cancelled = false,
    this.orderId = '',
    this.paymentId = '',
    this.signature = '',
    this.error = '',
  });
}

/// Bridges Flutter Web to checkout.razorpay.com (loaded in web/index.html)
/// using standard DOM CustomEvents with zero external package dependencies.
class RazorpayWebBridge {
  static Future<RazorpayCheckoutResult> openCheckout({
    required String keyId,
    required String orderId,
    required int amountInPaise,
    required String name,
    required String description,
    String customerName = '',
    String customerEmail = '',
    String customerContact = '',
  }) {
    final completer = Completer<RazorpayCheckoutResult>();
    StreamSubscription<html.Event>? sub;
    Timer? guardTimer;

    void finish(RazorpayCheckoutResult res) {
      if (completer.isCompleted) return;
      guardTimer?.cancel();
      sub?.cancel();
      completer.complete(res);
    }

    sub = html.window.on['py:razorpay:result'].listen((event) {
      try {
        final raw = (event as html.CustomEvent).detail;
        final map = raw is String
            ? Map<String, dynamic>.from(jsonDecode(raw) as Map)
            : (raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{});
        final ok = map['ok'] == true;
        finish(RazorpayCheckoutResult(
          ok: ok,
          cancelled: map['cancelled'] == true,
          orderId: (map['orderId'] ?? orderId).toString(),
          paymentId: (map['paymentId'] ?? '').toString(),
          signature: (map['signature'] ?? '').toString(),
          error: (map['error'] ?? '').toString(),
        ));
      } catch (e) {
        finish(RazorpayCheckoutResult(ok: false, error: 'Checkout callback parse error: $e'));
      }
    });

    guardTimer = Timer(const Duration(minutes: 10), () {
      finish(const RazorpayCheckoutResult(
        ok: false,
        cancelled: true,
        error: 'Payment checkout timed out.',
      ));
    });

    final payload = jsonEncode({
      'key': keyId,
      'order_id': orderId,
      'amount': amountInPaise,
      'currency': 'INR',
      'name': name,
      'description': description,
      'prefill': {
        if (customerName.isNotEmpty) 'name': customerName,
        if (customerEmail.isNotEmpty) 'email': customerEmail,
        if (customerContact.isNotEmpty) 'contact': customerContact,
      },
      'theme': {'color': '#059669'},
    });

    html.window.dispatchEvent(html.CustomEvent('py:razorpay:open', detail: payload));
    return completer.future;
  }
}
