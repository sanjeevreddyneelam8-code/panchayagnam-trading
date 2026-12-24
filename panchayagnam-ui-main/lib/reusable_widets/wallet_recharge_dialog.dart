import 'dart:async';
import 'dart:html' as html;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../app_route/user_session.dart';
import '../service/razorpay_web_bridge.dart';
import '../service/subscription_service.dart';
import '../service/wallet_service.dart';

class WalletRechargeDialog extends StatefulWidget {
  final double requiredAmount;
  final VoidCallback? onRechargeSuccess;
  final String? customMessage;

  const WalletRechargeDialog({
    super.key,
    this.requiredAmount = 500.0,
    this.onRechargeSuccess,
    this.customMessage,
  });

  static Future<bool> show(
    BuildContext context, {
    double requiredAmount = 500.0,
    VoidCallback? onRechargeSuccess,
    String? customMessage,
  }) async {
    final res = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => WalletRechargeDialog(
        requiredAmount: requiredAmount,
        onRechargeSuccess: onRechargeSuccess,
        customMessage: customMessage,
      ),
    );
    return res ?? false;
  }

  @override
  State<WalletRechargeDialog> createState() => _WalletRechargeDialogState();
}

class _WalletRechargeDialogState extends State<WalletRechargeDialog> {
  late double _selectedAmount;
  final TextEditingController _customAmountCtrl = TextEditingController();
  final TextEditingController _utrCtrl = TextEditingController();
  bool _isProcessing = false;
  bool _isRazorpayLoading = false;
  String? _razorpayNotice;
  bool _submittedPending = false;
  String _submittedUtr = '';
  int _qrCountdown = 299; // 5 mins
  Timer? _countdownTimer;

  final List<int> _presetDemats = [1, 2, 3, 5, 10];

  @override
  void initState() {
    super.initState();
    _selectedAmount = widget.requiredAmount > 0 ? widget.requiredAmount : 500.0;
    _customAmountCtrl.text = _selectedAmount.toStringAsFixed(0);

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (mounted) {
        setState(() {
          if (_qrCountdown > 0) {
            _qrCountdown--;
          } else {
            _qrCountdown = 299;
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _customAmountCtrl.dispose();
    _utrCtrl.dispose();
    super.dispose();
  }

  void _onSelectDematCount(int count) {
    setState(() {
      _selectedAmount = count * WalletService.costPerDematSlot;
      _customAmountCtrl.text = _selectedAmount.toStringAsFixed(0);
    });
  }

  Future<void> _payViaRazorpay() async {
    if (_selectedAmount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a valid amount first.'), backgroundColor: Colors.red),
      );
      return;
    }
    setState(() {
      _isRazorpayLoading = true;
      _razorpayNotice = null;
    });

    final orderRes = await WalletService.instance.createRazorpayOrder(
      _selectedAmount,
      plan: 'Wallet Auto-Renew Pack',
    );
    if (!mounted) return;

    if (orderRes['success'] != true) {
      setState(() {
        _isRazorpayLoading = false;
        _razorpayNotice = orderRes['message']?.toString() ?? 'Unable to start Razorpay order.';
      });
      return;
    }

    if (orderRes['configured'] != true) {
      setState(() {
        _isRazorpayLoading = false;
        _razorpayNotice = orderRes['message']?.toString() ??
            'Razorpay KYC keys are not configured on server yet. Complete payment using the Manual UPI QR + 12-Digit UTR option below.';
      });
      return;
    }

    final data = Map<String, dynamic>.from(orderRes['data'] as Map);
    final checkoutRes = await RazorpayWebBridge.openCheckout(
      keyId: (data['keyId'] ?? '').toString(),
      orderId: (data['orderId'] ?? '').toString(),
      amountInPaise: (data['amountInPaise'] as num?)?.toInt() ?? (_selectedAmount * 100).round(),
      name: 'Panchayagnam Investments',
      description: 'Wallet Top-up & Auto-Renewals (₹${NumberFormat('#,##,##0').format(_selectedAmount)})',
      customerName: (data['userName'] ?? '').toString(),
      customerEmail: (data['userEmail'] ?? '').toString(),
      customerContact: (data['userPhone'] ?? '').toString(),
    );

    if (!mounted) return;
    if (!checkoutRes.ok) {
      setState(() {
        _isRazorpayLoading = false;
        _razorpayNotice = checkoutRes.cancelled
            ? 'Razorpay popup closed. You can retry or pay using UPI QR below.'
            : (checkoutRes.error.isNotEmpty ? checkoutRes.error : 'Payment could not be completed.');
      });
      return;
    }

    final verifyRes = await WalletService.instance.verifyAndCreditRazorpayPayment(
      orderId: checkoutRes.orderId,
      paymentId: checkoutRes.paymentId,
      signature: checkoutRes.signature,
      plan: 'Wallet Auto-Renew Pack',
    );
    if (!mounted) return;
    setState(() => _isRazorpayLoading = false);

    if (verifyRes['success'] != true) {
      setState(() {
        _razorpayNotice = verifyRes['message']?.toString() ?? 'Signature verification failed.';
      });
      return;
    }

    Navigator.pop(context, true);
    await SubscriptionService.instance.syncFromBackend();
    widget.onRechargeSuccess?.call();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('✅ Razorpay Payment Verified! ₹${NumberFormat('#,##,##0').format(_selectedAmount)} credited instantly to your Wallet.'),
        backgroundColor: const Color(0xFF059669),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
      ),
    );
  }

  void _processRecharge() async {
    if (_selectedAmount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select or enter a valid recharge amount'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final utr = _utrCtrl.text.trim();
    if (!WalletService.instance.isOwnerExempt && utr.length < 8) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please scan the UPI QR code, complete payment, and enter your valid UPI UTR Reference Number (minimum 8 characters).'),
          backgroundColor: Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isProcessing = true);

    final res = await WalletService.instance.addFunds(
      _selectedAmount,
      method: 'PhonePe UPI QR',
      utr: utr.isNotEmpty ? utr : 'OWNER_TOPUP',
    );

    if (!mounted) return;
    setState(() => _isProcessing = false);

    if (res['success'] != true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message']?.toString() ?? 'Unable to verify payment request'),
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 5),
        ),
      );
      return;
    }

    final bool pendingApproval = res['pendingApproval'] == true;
    if (pendingApproval) {
      setState(() {
        _submittedPending = true;
        _submittedUtr = utr;
      });
      return;
    }

    Navigator.pop(context, true);
    await SubscriptionService.instance.syncFromBackend();
    widget.onRechargeSuccess?.call();

    final renewalCycles = (_selectedAmount / WalletService.costPerDematSlot).floor();
    final renewedDays = renewalCycles * 30;
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                renewalCycles >= 1
                    ? '✅ ₹${NumberFormat('#,##,##0').format(_selectedAmount)} added! Auto-renewed $renewalCycles active renewal${renewalCycles > 1 ? 's' : ''} ($renewedDays Days).'
                    : '✅ ₹${NumberFormat('#,##,##0').format(_selectedAmount)} added to wallet!',
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF059669),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
      ),
    );
  }

  Widget _buildPendingSubmittedView() {
    final formattedAmt = NumberFormat('#,##,##0').format(_selectedAmount);
    final clientName = UserSession().fullName.isNotEmpty
        ? UserSession().fullName
        : (html.window.sessionStorage['user_fullName'] ?? 'Client');
    final clientPhone = UserSession().phoneNumber.isNotEmpty
        ? UserSession().phoneNumber
        : (html.window.sessionStorage['user_phoneNumber'] ?? '');

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 24,
      backgroundColor: Colors.white,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFFDE68A), width: 2),
                ),
                child: const Icon(Icons.hourglass_top_rounded, color: Color(0xFFD97706), size: 38),
              ),
              const SizedBox(height: 14),
              const Text(
                'Payment UTR Submitted!',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
              ),
              const SizedBox(height: 6),
              const Text(
                'Owner has been alerted automatically via Email & Live Owner Panel. You can also send an instant WhatsApp ping below for faster approval.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: Color(0xFF475569), height: 1.45),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Amount Paid', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                        Text('₹$formattedAmt', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF059669))),
                      ],
                    ),
                    const Divider(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('12-Digit UPI UTR', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                        InkWell(
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: _submittedUtr));
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Copied UTR: $_submittedUtr')));
                          },
                          child: Row(
                            children: [
                              Text(_submittedUtr, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, fontFamily: 'monospace')),
                              const SizedBox(width: 4),
                              const Icon(Icons.copy_rounded, size: 13, color: Color(0xFF2563EB)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 14),
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Status', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                        Text('PENDING OWNER CONFIRMATION', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFFD97706))),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    final msg = Uri.encodeComponent(
                      'Hello Panchayagnam Owner, I paid ₹$formattedAmt on PhonePe UPI to add wallet funds.\n'
                      'Client: $clientName ($clientPhone)\n'
                      'UTR: $_submittedUtr\n'
                      'Please approve my wallet credit.',
                    );
                    html.window.open('https://wa.me/919390076827?text=$msg', '_blank');
                  },
                  icon: const Icon(Icons.chat_rounded, size: 18, color: Colors.white),
                  label: const Text('Notify Owner on WhatsApp Now', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: Colors.white)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF16A34A),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Close & Wait for Credit', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF475569))),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_submittedPending) return _buildPendingSubmittedView();
    final mins = (_qrCountdown ~/ 60).toString().padLeft(2, '0');
    final secs = (_qrCountdown % 60).toString().padLeft(2, '0');
    final isOwner = WalletService.isOwner;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 24,
      backgroundColor: Colors.white,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780, maxHeight: 660),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.account_balance_wallet_rounded, color: Color(0xFF059669), size: 24),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text(
                              'Add Money to Wallet',
                              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEFF6FF),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: const Color(0xFFBFDBFE)),
                              ),
                              child: const Text(
                                'Panchayagnam Wallet Rule',
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF1D4ED8)),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          widget.customMessage ??
                              'Demat accounts require sufficient wallet balance on Panchayagnam. One client can connect multiple accounts by adding ₹500 / account / month.',
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context, false),
                    icon: const Icon(Icons.close_rounded, color: Color(0xFF64748B)),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Owner Exemption Banner (if user is Owner)
              if (isOwner)
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFFFEF3C7), Color(0xFFFDE68A)]),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFF59E0B)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.stars_rounded, color: Color(0xFFB45309), size: 22),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          '👑 Owner Mode (Bhaskar S): You have unlimited Demat accounts with ZERO wallet restriction! You can add accounts freely or test wallet recharge below.',
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF92400E)),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          Navigator.pop(context, true);
                          widget.onRechargeSuccess?.call();
                        },
                        style: TextButton.styleFrom(
                          backgroundColor: const Color(0xFFB45309),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        ),
                        child: const Text('Bypass as Owner', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ),

              // Current Wallet Balance & Required Fee Notice
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    ValueListenableBuilder<double>(
                      valueListenable: WalletService.instance.balanceNotifier,
                      builder: (context, balance, _) {
                        return Row(
                          children: [
                            const Text('Current Wallet Balance: ', style: TextStyle(fontSize: 13, color: Color(0xFF64748B), fontWeight: FontWeight.w600)),
                            Text(
                              '₹${NumberFormat('#,##,##0.00').format(balance)}',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                color: balance >= 500 ? const Color(0xFF059669) : const Color(0xFFDC2626),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFFFECACA)),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.lock_clock_rounded, size: 14, color: Color(0xFFDC2626)),
                          SizedBox(width: 4),
                          Text('Rate: ₹500.00 / Demat / Month', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFFB91C1C))),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // Subscription Auto-Renewal Packs Selector
              const Text('Select Pack (Auto-Renews Subscription Based on Amount — ₹500 = 1 Renewal / 30 Days):', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF334155))),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _presetDemats.map((count) {
                    final packAmount = count * WalletService.costPerDematSlot;
                    final isSel = _selectedAmount == packAmount;
                    return Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: InkWell(
                        onTap: () => _onSelectDematCount(count),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          width: 145,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: isSel ? const Color(0xFFECFDF5) : Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isSel ? const Color(0xFF059669) : const Color(0xFFCBD5E1),
                              width: isSel ? 1.8 : 1.0,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '$count ${count > 1 ? "Active Renewals" : "Renewal"}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: isSel ? const Color(0xFF065F46) : const Color(0xFF1E293B),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '₹${NumberFormat('#,##,##0').format(packAmount)}',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                  color: isSel ? const Color(0xFF059669) : const Color(0xFF475569),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${count * 30} Days Active Auto-Renew',
                                style: TextStyle(fontSize: 9.5, color: isSel ? const Color(0xFF047857) : Colors.grey.shade500),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 14),

              // ⚡ Option 1: Automated Instant Payment Gateway (Razorpay UPI / Cards / NetBanking)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF064E3B), Color(0xFF047857)]),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '⚡ INSTANT RAZORPAY CHECKOUT (AUTO-CREDIT)',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFFA7F3D0)),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Pay seamlessly via GPay, PhonePe, Paytm UPI, Cards, or NetBanking — instant wallet credit & subscription renewal.',
                                style: TextStyle(fontSize: 11, color: Colors.white),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        ElevatedButton.icon(
                          onPressed: _isRazorpayLoading ? null : _payViaRazorpay,
                          icon: _isRazorpayLoading
                              ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF064E3B)))
                              : const Icon(Icons.bolt_rounded, size: 17),
                          label: Text(
                            _isRazorpayLoading
                                ? 'Opening...'
                                : 'Pay ₹${NumberFormat('#,##,##0').format(_selectedAmount)} Instantly',
                            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: const Color(0xFF064E3B),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      ],
                    ),
                    if (_razorpayNotice != null && _razorpayNotice!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          _razorpayNotice!,
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF92400E)),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Two-column layout: Manual UPI QR Fallback on Left, UTR Verification on Right
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // QR Box
                  Container(
                    width: 190,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF6739B7), width: 1.5),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.asset(
                            'assets/images/panchayagnam_payment_qr.jpg',
                            width: 174,
                            height: 210,
                            fit: BoxFit.contain,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.timer_outlined, size: 12, color: Color(0xFFEF4444)),
                            const SizedBox(width: 4),
                            Text(
                              '$mins:$secs remaining',
                              style: const TextStyle(fontSize: 10, color: Color(0xFFFCA5A5), fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 20),

                  // Payment Controls & UTR Verification
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF6739B7).withOpacity(0.08),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.verified_rounded, size: 15, color: Color(0xFF7C3AED)),
                              SizedBox(width: 6),
                              Text('PANCHA YAGNAM INVESTMENTS', style: TextStyle(color: Color(0xFF6D28D9), fontSize: 11, fontWeight: FontWeight.w900)),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Scan QR code with PhonePe, Google Pay, Paytm, or BHIM to pay ₹${NumberFormat('#,##,##0').format(_selectedAmount)}.',
                          style: const TextStyle(fontSize: 12, color: Color(0xFF334155), height: 1.35),
                        ),
                        const SizedBox(height: 14),

                        // UTR Input (Required for Owner PhonePe verification unless Owner)
                        Text(
                          WalletService.instance.isOwnerExempt
                              ? '12-Digit UPI UTR Reference Number (Optional for Owner):'
                              : '12-Digit UPI UTR / Reference Number (Required after QR Payment):',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF475569)),
                        ),
                        const SizedBox(height: 5),
                        TextField(
                          controller: _utrCtrl,
                          maxLength: 24,
                          decoration: InputDecoration(
                            counterText: '',
                            hintText: 'e.g. 431829019284 (after paying via PhonePe / GPay)',
                            hintStyle: TextStyle(fontSize: 12, color: Colors.grey.shade400),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                          ),
                        ),
                        if (!WalletService.instance.isOwnerExempt) ...[
                          const SizedBox(height: 6),
                          const Text(
                            'Note: Your wallet balance updates only after Owner confirms receipt of your payment on PhonePe.',
                            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Color(0xFFB45309)),
                          ),
                        ],
                        const SizedBox(height: 16),

                        // Action Buttons
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: _isProcessing ? null : _processRecharge,
                                icon: _isProcessing
                                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                                    : Icon(
                                        WalletService.instance.isOwnerExempt
                                            ? Icons.check_circle_rounded
                                            : Icons.verified_user_rounded,
                                        size: 16,
                                      ),
                                label: Text(
                                  _isProcessing
                                      ? 'Submitting...'
                                      : (WalletService.instance.isOwnerExempt
                                          ? 'Add ₹${NumberFormat('#,##,##0').format(_selectedAmount)} to Wallet'
                                          : 'Submit UTR for ₹${NumberFormat('#,##,##0').format(_selectedAmount)} Approval'),
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF059669),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
