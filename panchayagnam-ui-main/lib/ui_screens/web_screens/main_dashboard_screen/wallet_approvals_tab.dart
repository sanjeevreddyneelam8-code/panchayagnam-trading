import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import '../../../constants/api_url_constants.dart';
import '../../../constants/auth_header_helper.dart';
import '../../../service/subscription_service.dart';
import '../../../service/wallet_service.dart';

class WalletApprovalsTab extends StatefulWidget {
  const WalletApprovalsTab({super.key});

  @override
  State<WalletApprovalsTab> createState() => _WalletApprovalsTabState();
}

class _WalletApprovalsTabState extends State<WalletApprovalsTab> {
  final TextEditingController _searchCtrl = TextEditingController();
  final NumberFormat _inrFmt = NumberFormat('#,##,##0.00', 'en_IN');

  bool _isLoading = true;
  bool _isSubmittingAction = false;
  String? _errorMsg;
  String _selectedStatus = 'PENDING';
  List<Map<String, dynamic>> _requests = [];
  List<Map<String, dynamic>> _subPayments = [];

  @override
  void initState() {
    super.initState();
    _fetchRequests();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchRequests() async {
    setState(() {
      _isLoading = true;
      _errorMsg = null;
    });
    final list = await WalletService.instance.fetchAdminWalletRequests();
    final subPays = await SubscriptionService.instance.fetchAdminSubscriptionPayments();
    if (!mounted) return;
    setState(() {
      _requests = list;
      _subPayments = subPays;
      _isLoading = false;
    });
  }

  List<Map<String, dynamic>> get _filteredRequests {
    final q = _searchCtrl.text.trim().toLowerCase();
    return _requests.where((r) {
      final status = (r['status'] ?? '').toString().toUpperCase();
      if (_selectedStatus != 'ALL' && status != _selectedStatus) return false;
      if (q.isEmpty) return true;
      final name = (r['userFullName'] ?? '').toString().toLowerCase();
      final phone = (r['userPhone'] ?? '').toString().toLowerCase();
      final utr = (r['utr'] ?? '').toString().toLowerCase();
      final uid = 'py-${r['pyUserId'] ?? ''}'.toLowerCase();
      return name.contains(q) || phone.contains(q) || utr.contains(q) || uid.contains(q);
    }).toList();
  }

  Future<void> _handleApprove(Map<String, dynamic> req) async {
    final id = (req['id'] as num?)?.toInt() ?? 0;
    if (id <= 0 || _isSubmittingAction) return;
    final amount = (req['amount'] as num?)?.toDouble() ?? 0.0;
    final name = (req['userFullName'] ?? 'Client').toString();
    final utr = (req['utr'] ?? '').toString();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Row(
          children: [
            Icon(Icons.verified_rounded, color: Color(0xFF059669)),
            SizedBox(width: 8),
            Text('Confirm Payment & Credit Wallet', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ],
        ),
        content: Text(
          'Confirm that you received ₹${_inrFmt.format(amount)} on PhonePe / Bank from $name (UTR: $utr)?\n\nOnce confirmed, ₹${_inrFmt.format(amount)} will immediately be credited to their live wallet.',
          style: const TextStyle(fontSize: 13, height: 1.45),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
            child: const Text('Yes, Credit Wallet'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isSubmittingAction = true);
    final res = await WalletService.instance.approveWalletRequest(id);
    if (!mounted) return;
    setState(() => _isSubmittingAction = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res['message']?.toString() ?? 'Processed'),
        backgroundColor: res['success'] == true ? const Color(0xFF059669) : const Color(0xFFDC2626),
        behavior: SnackBarBehavior.floating,
      ),
    );
    await _fetchRequests();
  }

  Future<void> _handleReject(Map<String, dynamic> req) async {
    final id = (req['id'] as num?)?.toInt() ?? 0;
    if (id <= 0 || _isSubmittingAction) return;
    final remarksCtrl = TextEditingController();

    final submit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Row(
          children: [
            Icon(Icons.cancel_rounded, color: Color(0xFFDC2626)),
            SizedBox(width: 8),
            Text('Reject Wallet Request', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('UTR: ${req['utr'] ?? '-'} • Amount: ₹${req['amount'] ?? 0}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            TextField(
              controller: remarksCtrl,
              decoration: const InputDecoration(
                labelText: 'Reason / Remarks',
                hintText: 'e.g. Payment not received / invalid UTR',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
            child: const Text('Reject Request'),
          ),
        ],
      ),
    );
    if (submit != true) return;

    setState(() => _isSubmittingAction = true);
    final res = await WalletService.instance.rejectWalletRequest(
      id,
      remarks: remarksCtrl.text.trim().isNotEmpty ? remarksCtrl.text.trim() : 'Payment not received in PhonePe / Bank',
    );
    if (!mounted) return;
    setState(() => _isSubmittingAction = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res['message']?.toString() ?? 'Rejected'),
        backgroundColor: res['success'] == true ? const Color(0xFFD97706) : const Color(0xFFDC2626),
        behavior: SnackBarBehavior.floating,
      ),
    );
    await _fetchRequests();
  }

  Future<void> _showDirectTopUpDialog() async {
    final uidCtrl = TextEditingController();
    final amtCtrl = TextEditingController(text: '500');
    final utrCtrl = TextEditingController();
    String? err;
    bool busy = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: const Row(
            children: [
              Icon(Icons.account_balance_wallet_rounded, color: Color(0xFF047857)),
              SizedBox(width: 8),
              Text('Direct Credit Client Wallet', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ],
          ),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: uidCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Client User ID (number after PY-)',
                    hintText: 'e.g. 5',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amtCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Credit Amount (₹)',
                    hintText: '500',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: utrCtrl,
                  decoration: const InputDecoration(
                    labelText: 'UPI UTR / Reference Note',
                    hintText: 'e.g. 431829019284',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                if (err != null) ...[
                  const SizedBox(height: 8),
                  Text(err!, style: const TextStyle(color: Color(0xFFDC2626), fontSize: 12)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: busy ? null : () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: busy
                  ? null
                  : () async {
                      final uid = int.tryParse(uidCtrl.text.trim()) ?? 0;
                      final amt = double.tryParse(amtCtrl.text.trim()) ?? 0;
                      if (uid <= 0 || amt <= 0) {
                        setDlg(() => err = 'Enter a valid numeric Client User ID and ₹ amount');
                        return;
                      }
                      setDlg(() {
                        busy = true;
                        err = null;
                      });
                      try {
                        final resp = await http
                            .post(
                              Uri.parse('${ApiUrls.baseUrl}/api/v1/wallet/admin/credit-user'),
                              headers: AuthHeaderHelper.getHeaders(),
                              body: jsonEncode({
                                'userId': uid,
                                'amount': amt,
                                'utr': utrCtrl.text.trim().isNotEmpty ? utrCtrl.text.trim() : 'OWNER_VERIFIED',
                              }),
                            )
                            .timeout(const Duration(seconds: 10));
                        final body = jsonDecode(resp.body);
                        if (resp.statusCode == 200) {
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Credited ₹${_inrFmt.format(amt)} to PY-$uid wallet!'),
                                backgroundColor: const Color(0xFF059669),
                              ),
                            );
                          }
                          _fetchRequests();
                        } else {
                          setDlg(() {
                            busy = false;
                            err = (body is Map ? body['message'] : null)?.toString() ?? 'Failed (HTTP ${resp.statusCode})';
                          });
                        }
                      } catch (e) {
                        setDlg(() {
                          busy = false;
                          err = 'Error: $e';
                        });
                      }
                    },
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
              child: busy
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Text('Credit Now'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pendingList = _requests.where((r) => (r['status'] ?? '').toString().toUpperCase() == 'PENDING').toList();
    final approvedList = _requests.where((r) => (r['status'] ?? '').toString().toUpperCase() == 'APPROVED').toList();
    final rejectedList = _requests.where((r) => (r['status'] ?? '').toString().toUpperCase() == 'REJECTED').toList();
    final pendingSum = pendingList.fold<double>(0.0, (s, r) => s + ((r['amount'] as num?)?.toDouble() ?? 0.0));
    final visible = _filteredRequests;

    return Container(
      color: const Color(0xFFF3F4F8),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.verified_user_rounded, color: Color(0xFF047857), size: 24),
              const SizedBox(width: 10),
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Owner Wallet UTR Approvals', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Color(0xFF111827))),
                  Text(
                    'Verify PhonePe / UPI UTR payments before ₹ wallet credits unlock Demat & Static IP slots.',
                    style: TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
                  ),
                ],
              ),
              const Spacer(),
              OutlinedButton.icon(
                onPressed: _fetchRequests,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Refresh'),
              ),
              const SizedBox(width: 10),
              ElevatedButton.icon(
                onPressed: _showDirectTopUpDialog,
                icon: const Icon(Icons.add_card_rounded, size: 16),
                label: const Text('Direct Credit Client'),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF047857), foregroundColor: Colors.white),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _kpi('Pending Verification', '${pendingList.length}', 'Awaiting PhonePe check', const Color(0xFFD97706)),
              const SizedBox(width: 12),
              _kpi('Pending Amount', '₹${_inrFmt.format(pendingSum)}', 'Not yet credited', const Color(0xFF2563EB)),
              const SizedBox(width: 12),
              _kpi('Approved', '${approvedList.length}', 'Credited to client wallets', const Color(0xFF059669)),
              const SizedBox(width: 12),
              _kpi('Rejected', '${rejectedList.length}', 'Unverified / invalid UTR', const Color(0xFFDC2626)),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE5E7EB)),
            ),
            child: Row(
              children: [
                for (final st in ['PENDING', 'APPROVED', 'REJECTED', 'ALL']) ...[
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(st, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                      selected: _selectedStatus == st,
                      onSelected: (_) => setState(() => _selectedStatus = st),
                      selectedColor: const Color(0xFFECFDF5),
                    ),
                  ),
                ],
                const Spacer(),
                SizedBox(
                  width: 280,
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      hintText: 'Search client, phone, UTR, PY-ID...',
                      prefixIcon: Icon(Icons.search_rounded, size: 18),
                      isDense: true,
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (_subPayments.any((p) => (p['status'] ?? '').toString().toUpperCase() == 'PENDING')) ...[
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFCD34D)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.workspace_premium_rounded, color: Color(0xFFB45309), size: 18),
                      SizedBox(width: 8),
                      Text(
                        'Pending 30-Day Subscription Renewal Approvals',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Color(0xFF92400E)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ..._subPayments
                      .where((p) => (p['status'] ?? '').toString().toUpperCase() == 'PENDING')
                      .map((p) {
                    final payId = (p['id'] as num?)?.toInt() ?? 0;
                    final amt = (p['amount'] as num?)?.toDouble() ?? 500.0;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFFDE68A)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${p['userFullName'] ?? 'Client'} (${p['userPhone'] ?? '-'}) • ₹${amt.toStringAsFixed(0)} • UTR: ${p['utr'] ?? '-'} • ${p['date'] ?? ''}',
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                            ),
                          ),
                          ElevatedButton(
                            onPressed: _isSubmittingAction
                                ? null
                                : () async {
                                    setState(() => _isSubmittingAction = true);
                                    final res = await SubscriptionService.instance.approveAdminPayment(payId);
                                    if (!mounted) return;
                                    setState(() => _isSubmittingAction = false);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(res['message']?.toString() ?? 'Approved'),
                                        backgroundColor: res['success'] == true ? const Color(0xFF059669) : const Color(0xFFDC2626),
                                      ),
                                    );
                                    await _fetchRequests();
                                  },
                            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white, minimumSize: Size.zero, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6)),
                            child: const Text('Activate 30D', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                          ),
                          const SizedBox(width: 6),
                          OutlinedButton(
                            onPressed: _isSubmittingAction
                                ? null
                                : () async {
                                    setState(() => _isSubmittingAction = true);
                                    final res = await SubscriptionService.instance.rejectAdminPayment(payId);
                                    if (!mounted) return;
                                    setState(() => _isSubmittingAction = false);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(res['message']?.toString() ?? 'Rejected'),
                                        backgroundColor: const Color(0xFFDC2626),
                                      ),
                                    );
                                    await _fetchRequests();
                                  },
                            style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFDC2626), side: const BorderSide(color: Color(0xFFFCA5A5)), minimumSize: Size.zero, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6)),
                            child: const Text('Fail / Reject', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE5E7EB)),
              ),
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _errorMsg != null
                      ? Center(child: Text(_errorMsg!, style: const TextStyle(color: Color(0xFFDC2626))))
                      : visible.isEmpty
                          ? const Center(child: Text('No wallet requests match this filter.', style: TextStyle(color: Color(0xFF6B7280))))
                          : SingleChildScrollView(
                              child: DataTable(
                                headingRowColor: WidgetStateProperty.all(const Color(0xFFF8FAFC)),
                                columns: const [
                                  DataColumn(label: Text('Client', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12))),
                                  DataColumn(label: Text('Phone / User ID', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12))),
                                  DataColumn(label: Text('Amount', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12))),
                                  DataColumn(label: Text('UPI UTR Reference', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12))),
                                  DataColumn(label: Text('Submitted', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12))),
                                  DataColumn(label: Text('Status', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12))),
                                  DataColumn(label: Text('Owner Action', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12))),
                                ],
                                rows: visible.map((r) {
                                  final st = (r['status'] ?? 'PENDING').toString().toUpperCase();
                                  final isPending = st == 'PENDING';
                                  final utr = (r['utr'] ?? '-').toString();
                                  final amt = (r['amount'] as num?)?.toDouble() ?? 0.0;
                                  return DataRow(
                                    cells: [
                                      DataCell(Text((r['userFullName'] ?? 'Client').toString(), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                                      DataCell(Text('${r['userPhone'] ?? '-'} (PY-${r['pyUserId'] ?? ''})', style: const TextStyle(fontSize: 12))),
                                      DataCell(Text('₹${_inrFmt.format(amt)}', style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF065F46), fontSize: 12.5))),
                                      DataCell(
                                        InkWell(
                                          onTap: () {
                                            Clipboard.setData(ClipboardData(text: utr));
                                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Copied UTR: $utr')));
                                          },
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(utr, style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700, fontSize: 12)),
                                              const SizedBox(width: 4),
                                              const Icon(Icons.copy_rounded, size: 13, color: Color(0xFF2563EB)),
                                            ],
                                          ),
                                        ),
                                      ),
                                      DataCell(Text((r['date'] ?? '').toString(), style: const TextStyle(fontSize: 11.5, color: Color(0xFF6B7280)))),
                                      DataCell(_statusChip(st)),
                                      DataCell(
                                        isPending
                                            ? Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  ElevatedButton(
                                                    onPressed: _isSubmittingAction ? null : () => _handleApprove(r),
                                                    style: ElevatedButton.styleFrom(
                                                      backgroundColor: const Color(0xFF059669),
                                                      foregroundColor: Colors.white,
                                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                                      minimumSize: Size.zero,
                                                    ),
                                                    child: const Text('Approve & Credit', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  OutlinedButton(
                                                    onPressed: _isSubmittingAction ? null : () => _handleReject(r),
                                                    style: OutlinedButton.styleFrom(
                                                      foregroundColor: const Color(0xFFDC2626),
                                                      side: const BorderSide(color: Color(0xFFFCA5A5)),
                                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                                      minimumSize: Size.zero,
                                                    ),
                                                    child: const Text('Reject', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                                  ),
                                                ],
                                              )
                                            : Text(
                                                (r['adminRemarks'] ?? st).toString(),
                                                style: const TextStyle(fontSize: 11, color: Color(0xFF6B7280)),
                                              ),
                                      ),
                                    ],
                                  );
                                }).toList(),
                              ),
                            ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _kpi(String title, String val, String sub, Color col) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFE5E7EB)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF6B7280))),
            const SizedBox(height: 4),
            Text(val, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: col)),
            const SizedBox(height: 2),
            Text(sub, style: const TextStyle(fontSize: 10.5, color: Color(0xFF9CA3AF))),
          ],
        ),
      ),
    );
  }

  Widget _statusChip(String st) {
    Color bg = const Color(0xFFFEF3C7);
    Color fg = const Color(0xFFB45309);
    if (st == 'APPROVED') {
      bg = const Color(0xFFD1FAE5);
      fg = const Color(0xFF065F46);
    } else if (st == 'REJECTED') {
      bg = const Color(0xFFFEE2E2);
      fg = const Color(0xFF991B1B);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(5)),
      child: Text(st, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: fg)),
    );
  }
}
