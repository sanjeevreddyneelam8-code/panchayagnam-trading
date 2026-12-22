import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../service/copy_trading_engine.dart';
import '../service/subscription_service.dart';
import '../service/wallet_service.dart';
import 'wallet_recharge_dialog.dart';

class SubscriptionManagementDialog extends StatelessWidget {
  const SubscriptionManagementDialog({super.key});

  static Future<void> show(BuildContext context) async {
    await SubscriptionService.instance.syncFromBackend();
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        backgroundColor: Colors.white,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 740, maxHeight: 720),
          child: const SubscriptionManagementContent(isDialog: true),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return const SubscriptionManagementContent(isDialog: false);
  }
}

class SubscriptionManagementContent extends StatefulWidget {
  final bool isDialog;

  const SubscriptionManagementContent({
    super.key,
    this.isDialog = false,
  });

  @override
  State<SubscriptionManagementContent> createState() =>
      _SubscriptionManagementContentState();
}

class _SubscriptionManagementContentState
    extends State<SubscriptionManagementContent> {
  final TextEditingController _utrCtrl = TextEditingController();
  final NumberFormat _inrFmt = NumberFormat('#,##,##0.00', 'en_IN');

  String _paymentTab = 'WALLET'; // WALLET or UPI_UTR
  int _selectedRenewCycles = 1; // 1 = ₹500 (30d), 2 = ₹1,000 (60d), 3 = ₹1,500 (90d)
  bool _busy = false;
  String? _statusFeedback;
  bool _feedbackIsError = false;

  @override
  void initState() {
    super.initState();
    SubscriptionService.instance.syncFromBackend();
    WalletService.instance.syncFromBackend();
  }

  @override
  void dispose() {
    _utrCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleWalletRenew(double fee) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _statusFeedback = null;
    });

    final res = await SubscriptionService.instance.renewViaWallet(amount: fee);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _feedbackIsError = res['success'] != true;
      _statusFeedback = res['message']?.toString();
    });

    if (res['success'] == true) {
      await CopyTradingEngine().syncForCurrentUser();
    }
  }

  Future<void> _handleUpiSubmit(double fee) async {
    if (_busy) return;
    final utr = _utrCtrl.text.trim();
    if (utr.length < 8) {
      setState(() {
        _feedbackIsError = true;
        _statusFeedback =
            'Please scan the UPI QR code, complete payment of ₹${fee.toStringAsFixed(0)}, and enter a valid UPI UTR (minimum 8 characters).';
      });
      return;
    }

    setState(() {
      _busy = true;
      _statusFeedback = null;
    });

    final res = await SubscriptionService.instance.submitUpiRenewal(
      amount: fee,
      utr: utr,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _feedbackIsError = res['success'] != true;
      _statusFeedback = res['message']?.toString();
      if (res['success'] == true) {
        _utrCtrl.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<SubscriptionStatusInfo?>(
      valueListenable: SubscriptionService.instance.statusNotifier,
      builder: (context, info, _) {
        final st = info;
        final isTrial = st?.isTrial ?? true;
        final isExpired = st?.expired ?? false;
        final isOwner = st?.isOwnerExempt ?? WalletService.instance.isOwnerExempt;
        final fee = st?.monthlyFee ?? 500.0;
        final totalDays = st?.totalCycleDays ?? (isTrial ? 5 : 30);
        final cycleDay = st?.cycleDay ?? 1;
        final progress = (cycleDay / (totalDays > 0 ? totalDays : 1)).clamp(0.0, 1.0);

        final Color headerBg = isExpired
            ? const Color(0xFF991B1B)
            : (st?.notificationLevel == 'WARNING'
                ? const Color(0xFF92400E)
                : const Color(0xFF064E3B));

        final Color statusColor = isExpired
            ? const Color(0xFFDC2626)
            : (isTrial ? const Color(0xFF0284C7) : const Color(0xFF059669));

        final String paymentStatusLabel = _humanPaymentStatus(st?.paymentStatus ?? 'NO_PAYMENT_REQUIRED');

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
              decoration: BoxDecoration(
                color: headerBg,
                borderRadius: widget.isDialog
                    ? const BorderRadius.only(
                        topLeft: Radius.circular(18),
                        topRight: Radius.circular(18),
                      )
                    : BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      isExpired
                          ? Icons.lock_clock_rounded
                          : Icons.workspace_premium_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Panchayagnam Plan & Subscription',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isOwner
                              ? 'Platform Owner • Unlimited Demat & Execution Access'
                              : (isTrial
                                  ? '5-Day Free Trial (Max 2 Demats • No Payment Required)'
                                  : '30-Day Billing Cycle • Auto-Pause on Expiry'),
                          style: const TextStyle(color: Color(0xFFD1FAE5), fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  if (widget.isDialog)
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded, color: Colors.white),
                    ),
                ],
              ),
            ),

            // Body
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Day 4 / Day 29 / Day 5 / Day 30 Notification Alert
                    if (st != null && st.notificationMessage.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: isExpired ? const Color(0xFFFEF2F2) : const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isExpired ? const Color(0xFFFCA5A5) : const Color(0xFFFCD34D),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              isExpired ? Icons.error_rounded : Icons.notifications_active_rounded,
                              color: isExpired ? const Color(0xFFDC2626) : const Color(0xFFD97706),
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isExpired
                                        ? (isTrial ? 'Free Trial Expired (Day 5)' : 'Subscription Expired (Day 30)')
                                        : (isTrial ? 'Free Trial Ending Tomorrow (Day 4 Reminder)' : 'Subscription Expiry Reminder (Day 29)'),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: isExpired ? const Color(0xFF991B1B) : const Color(0xFF92400E),
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    st.notificationMessage,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: isExpired ? const Color(0xFF7F1D1D) : const Color(0xFF78350F),
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // Plan Summary Grid (Current Plan, Payment Status, Start Date, Expiry Date)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  st?.planName ?? '5-Day Free Trial',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: statusColor.withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: statusColor.withOpacity(0.4)),
                                ),
                                child: Text(
                                  st?.status ?? 'TRIAL',
                                  style: TextStyle(
                                    color: statusColor,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: [
                              _metaTile('Payment Status', paymentStatusLabel,
                                  st?.paymentStatus == 'FAILED'
                                      ? const Color(0xFFDC2626)
                                      : (st?.paymentStatus == 'PAID'
                                          ? const Color(0xFF059669)
                                          : const Color(0xFF1E293B))),
                              _metaTile('Start Date', st?.startDateFormatted ?? '-', const Color(0xFF0F172A)),
                              _metaTile('Expiry Date', st?.endDateFormatted ?? '-',
                                  isExpired ? const Color(0xFFDC2626) : const Color(0xFF0F172A)),
                              _metaTile(
                                'Demat Accounts',
                                isOwner
                                    ? '${st?.currentDematCount ?? 0} Connected'
                                    : (isTrial
                                        ? '${st?.currentDematCount ?? 0} / ${st?.maxDematAccounts ?? 2} Trial Limit'
                                        : '${st?.activeDematCount ?? 0} Active • ${st?.pausedAccountCount ?? 0} Paused'),
                                (st?.pausedAccountCount ?? 0) > 0
                                    ? const Color(0xFFD97706)
                                    : const Color(0xFF0F172A),
                              ),
                            ],
                          ),
                          if (!isOwner) ...[
                            const SizedBox(height: 14),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Billing Cycle Progress: Day $cycleDay of $totalDays',
                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF475569)),
                                ),
                                Text(
                                  isExpired ? 'Expired' : '${st?.daysRemaining ?? 0} day(s) remaining',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: isExpired ? const Color(0xFFDC2626) : const Color(0xFF059669),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 8,
                                backgroundColor: const Color(0xFFE2E8F0),
                                color: statusColor,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    if (!isOwner) ...[
                      const SizedBox(height: 18),

                      // Renew Subscription Section (30-Day Paid Cycle)
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFCBD5E1)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.autorenew_rounded, color: Color(0xFF059669), size: 20),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Renew Subscription • 30-Day Pro Plan (₹${fee.toStringAsFixed(0)} / 30 days)',
                                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              (st?.pausedAccountCount ?? 0) > 0
                                  ? 'Successful payment activates a 30-day cycle and automatically reactivates your ${st!.pausedAccountCount} paused Demat account(s). Failed payments never reactivate accounts.'
                                  : 'Activate or extend a 30-day billing cycle with uninterrupted trading and Demat automation.',
                              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B), height: 1.4),
                            ),
                            const SizedBox(height: 12),

                            // Payment Method Switch
                            SegmentedButton<String>(
                              segments: const [
                                ButtonSegment(value: 'WALLET', icon: Icon(Icons.account_balance_wallet_rounded, size: 15), label: Text('Wallet Balance')),
                                ButtonSegment(value: 'UPI_UTR', icon: Icon(Icons.qr_code_2_rounded, size: 15), label: Text('UPI QR + UTR')),
                              ],
                              selected: {_paymentTab},
                              onSelectionChanged: (s) => setState(() {
                                _paymentTab = s.first;
                                _statusFeedback = null;
                              }),
                            ),
                            const SizedBox(height: 14),

                            if (_paymentTab == 'WALLET') ...[
                              ValueListenableBuilder<double>(
                                valueListenable: WalletService.instance.balanceNotifier,
                                builder: (context, bal, _) {
                                  final double selectedFee = _selectedRenewCycles * fee;
                                  final hasEnough = bal >= selectedFee;
                                  return Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        children: [1, 2, 3].map((cycles) {
                                          final amt = cycles * fee;
                                          final isSel = _selectedRenewCycles == cycles;
                                          return ChoiceChip(
                                            selected: isSel,
                                            selectedColor: const Color(0xFFECFDF5),
                                            label: Text(
                                              '₹${amt.toStringAsFixed(0)} · $cycles ${cycles > 1 ? "Active Renewals" : "Renewal"} (${cycles * 30}d)',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w800,
                                                color: isSel ? const Color(0xFF065F46) : const Color(0xFF334155),
                                              ),
                                            ),
                                            onSelected: (_) => setState(() => _selectedRenewCycles = cycles),
                                          );
                                        }).toList(),
                                      ),
                                      const SizedBox(height: 10),
                                      Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: hasEnough ? const Color(0xFFF0FDF4) : const Color(0xFFFEF2F2),
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(color: hasEnough ? const Color(0xFFBBF7D0) : const Color(0xFFFECACA)),
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(
                                              hasEnough ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
                                              color: hasEnough ? const Color(0xFF059669) : const Color(0xFFDC2626),
                                              size: 18,
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                'Wallet Balance: ₹${_inrFmt.format(bal)} • Selected: ₹${selectedFee.toStringAsFixed(0)} ($_selectedRenewCycles ${ _selectedRenewCycles > 1 ? "Active Renewals" : "Renewal"} · ${_selectedRenewCycles * 30} Days)',
                                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                                              ),
                                            ),
                                            if (!hasEnough)
                                              TextButton(
                                                onPressed: () async {
                                                  await WalletRechargeDialog.show(context, requiredAmount: selectedFee);
                                                },
                                                child: const Text('Add Wallet Funds', style: TextStyle(fontWeight: FontWeight.w800)),
                                              ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      ElevatedButton.icon(
                                        onPressed: _busy ? null : () => _handleWalletRenew(selectedFee),
                                        icon: _busy
                                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                            : const Icon(Icons.verified_rounded, size: 18),
                                        label: Text(
                                          _busy ? 'Processing Renewal...' : 'Renew $_selectedRenewCycles ${_selectedRenewCycles > 1 ? "Cycles" : "Cycle"} (${_selectedRenewCycles * 30} Days) — ₹${selectedFee.toStringAsFixed(0)}',
                                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                                        ),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: const Color(0xFF059669),
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(vertical: 13),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ] else ...[
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: Image.asset(
                                      'assets/images/phonepe_qr.jpeg',
                                      width: 118,
                                      height: 118,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Container(
                                        width: 118,
                                        height: 118,
                                        color: const Color(0xFFF1F5F9),
                                        alignment: Alignment.center,
                                        child: const Icon(Icons.qr_code_2_rounded, size: 48, color: Color(0xFF475569)),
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
                                            const Text(
                                              'Scan & Pay ₹500 via UPI',
                                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                                            ),
                                            const SizedBox(width: 6),
                                            InkWell(
                                              onTap: () {
                                                Clipboard.setData(const ClipboardData(text: '9553382135@ybl'));
                                                ScaffoldMessenger.of(context).showSnackBar(
                                                  const SnackBar(content: Text('UPI ID copied'), duration: Duration(seconds: 2)),
                                                );
                                              },
                                              child: const Text('Copy UPI', style: TextStyle(fontSize: 11, color: Color(0xFF2563EB), fontWeight: FontWeight.w700)),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        TextField(
                                          controller: _utrCtrl,
                                          decoration: const InputDecoration(
                                            labelText: '12-Digit UPI UTR / Transaction Ref *',
                                            hintText: 'e.g. 431829019284',
                                            border: OutlineInputBorder(),
                                            isDense: true,
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        SizedBox(
                                          width: double.infinity,
                                          child: ElevatedButton.icon(
                                            onPressed: _busy ? null : () => _handleUpiSubmit(fee),
                                            icon: const Icon(Icons.autorenew_rounded, size: 17),
                                            label: Text(
                                              _busy ? 'Submitting...' : 'Renew Subscription via UTR',
                                              style: const TextStyle(fontWeight: FontWeight.w800),
                                            ),
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: const Color(0xFF2563EB),
                                              foregroundColor: Colors.white,
                                              padding: const EdgeInsets.symmetric(vertical: 11),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],

                            if (_statusFeedback != null) ...[
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.all(11),
                                decoration: BoxDecoration(
                                  color: _feedbackIsError ? const Color(0xFFFEF2F2) : const Color(0xFFECFDF5),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: _feedbackIsError ? const Color(0xFFFCA5A5) : const Color(0xFFA7F3D0)),
                                ),
                                child: Text(
                                  _statusFeedback!,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: _feedbackIsError ? const Color(0xFFB91C1C) : const Color(0xFF065F46),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],

                    // Billing History
                    if (st != null && st.billingHistory.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      const Text(
                        'Subscription Billing History',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                      ),
                      const SizedBox(height: 8),
                      ...st.billingHistory.take(8).map((entry) {
                        final badgeColor = entry.status == 'PAID'
                            ? const Color(0xFF059669)
                            : (entry.status == 'FAILED' ? const Color(0xFFDC2626) : const Color(0xFFD97706));
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${entry.planName} (${entry.billingCycleDays}d) • ₹${entry.amount.toStringAsFixed(0)}',
                                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                                    ),
                                    Text(
                                      '${entry.method} • Ref: ${entry.utr.isEmpty ? '-' : entry.utr} • ${entry.date}',
                                      style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: badgeColor.withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  entry.status,
                                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: badgeColor),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _metaTile(String label, String value, Color valueColor) {
    return Container(
      width: 155,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.toUpperCase(), style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFF64748B))),
          const SizedBox(height: 3),
          Text(value, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: valueColor)),
        ],
      ),
    );
  }

  static String _humanPaymentStatus(String raw) {
    switch (raw.toUpperCase()) {
      case 'NO_PAYMENT_REQUIRED':
        return 'Free Trial (₹0)';
      case 'PAID':
        return 'PAID';
      case 'PENDING':
        return 'Pending Approval';
      case 'FAILED':
        return 'Payment Failed';
      case 'EXPIRED':
        return 'Expired';
      case 'OWNER_EXEMPT':
        return 'Owner Exempt';
      default:
        return raw;
    }
  }
}
