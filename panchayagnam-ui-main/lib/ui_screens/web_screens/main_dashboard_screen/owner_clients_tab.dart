import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import '../../../constants/api_url_constants.dart';
import '../../../constants/auth_header_helper.dart';
import '../../../service/wallet_service.dart';

class OwnerClientsTab extends StatefulWidget {
  const OwnerClientsTab({super.key});

  @override
  State<OwnerClientsTab> createState() => _OwnerClientsTabState();
}

class _OwnerClientsTabState extends State<OwnerClientsTab> {
  final TextEditingController _searchCtrl = TextEditingController();
  final NumberFormat _inrFmt = NumberFormat('#,##,##0.##', 'en_IN');

  bool _isLoading = true;
  bool _isBusyAction = false;
  String? _errorMsg;
  String _selectedFilter = 'ALL';
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _clients = [];

  @override
  void initState() {
    super.initState();
    _loadOverview();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadOverview() async {
    setState(() {
      _isLoading = true;
      _errorMsg = null;
    });
    try {
      final resp = await http
          .get(
            Uri.parse('${ApiUrls.baseUrl}/api/v1/owner/clients'),
            headers: AuthHeaderHelper.getHeaders(),
          )
          .timeout(const Duration(seconds: 15));
      if (!mounted) return;
      final decoded = jsonDecode(resp.body);
      if (resp.statusCode == 200 && decoded is Map && decoded['data'] is Map) {
        final data = Map<String, dynamic>.from(decoded['data'] as Map);
        final summary = data['summary'] is Map
            ? Map<String, dynamic>.from(data['summary'] as Map)
            : <String, dynamic>{};
        final rawClients = data['clients'] is List
            ? (data['clients'] as List)
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
            : <Map<String, dynamic>>[];
        setState(() {
          _summary = summary;
          _clients = rawClients;
          _isLoading = false;
        });
      } else {
        setState(() {
          _errorMsg = (decoded is Map ? decoded['message'] : null)?.toString() ??
              'Unable to load Owner directory (HTTP ${resp.statusCode})';
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMsg = 'Failed to load clients overview: $e';
        _isLoading = false;
      });
    }
  }

  List<String> get _poolIps {
    final raw = _summary['poolIps'];
    if (raw is List) {
      return raw.map((e) => e.toString().split(':').first.trim()).where((s) => s.isNotEmpty).toList();
    }
    return const [];
  }

  List<Map<String, dynamic>> get _filteredClients {
    final q = _searchCtrl.text.trim().toLowerCase();
    return _clients.where((c) {
      final isActive = c['isActive'] == true;
      final role = (c['role'] ?? 'USER').toString().toUpperCase();
      final ips = (c['assignedIps'] is List) ? List<String>.from((c['assignedIps'] as List).map((e) => e.toString())) : <String>[];
      final pendingUtrs = (c['pendingUtrCount'] as num?)?.toInt() ?? 0;
      final bal = (c['walletBalance'] as num?)?.toDouble() ?? 0.0;
      final dematCount = (c['dematCount'] as num?)?.toInt() ?? 0;

      if (_selectedFilter == 'ACTIVE' && !isActive) return false;
      if (_selectedFilter == 'BLOCKED' && isActive) return false;
      if (_selectedFilter == 'HAS_IP' && ips.isEmpty) return false;
      if (_selectedFilter == 'HAS_DEMAT' && dematCount == 0) return false;
      if (_selectedFilter == 'PENDING_UTR' && pendingUtrs == 0) return false;
      if (_selectedFilter == 'FUNDED' && bal < 500) return false;
      if (_selectedFilter == 'ADMINS' && role != 'ADMIN' && role != 'SUPER_ADMIN') return false;

      if (q.isEmpty) return true;
      final name = (c['fullName'] ?? '').toString().toLowerCase();
      final phone = (c['phoneNumber'] ?? '').toString().toLowerCase();
      final email = (c['email'] ?? '').toString().toLowerCase();
      final pyCode = (c['pyCode'] ?? '').toString().toLowerCase();
      final ipText = ips.join(' ').toLowerCase();
      final accText = (c['accounts'] is List)
          ? (c['accounts'] as List).map((a) => '${a['clientId'] ?? ''} ${a['brokerType'] ?? ''}').join(' ').toLowerCase()
          : '';
      return name.contains(q) ||
          phone.contains(q) ||
          email.contains(q) ||
          pyCode.contains(q) ||
          ipText.contains(q) ||
          accText.contains(q);
    }).toList();
  }

  Future<Map<String, dynamic>> _postAction(String path, Map<String, dynamic> body) async {
    try {
      final resp = await http
          .post(
            Uri.parse('${ApiUrls.baseUrl}$path'),
            headers: AuthHeaderHelper.getHeaders(),
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 12));
      Map<String, dynamic> decoded = {};
      try {
        final raw = jsonDecode(resp.body);
        if (raw is Map<String, dynamic>) decoded = raw;
      } catch (_) {}
      return {
        'success': resp.statusCode == 200,
        'message': (decoded['message'] ?? decoded['error'] ?? 'HTTP ${resp.statusCode}').toString(),
      };
    } catch (e) {
      return {'success': false, 'message': 'Error: $e'};
    }
  }

  Future<Map<String, dynamic>> _deleteAction(String path) async {
    try {
      final resp = await http
          .delete(
            Uri.parse('${ApiUrls.baseUrl}$path'),
            headers: AuthHeaderHelper.getHeaders(),
          )
          .timeout(const Duration(seconds: 12));
      Map<String, dynamic> decoded = {};
      try {
        final raw = jsonDecode(resp.body);
        if (raw is Map<String, dynamic>) decoded = raw;
      } catch (_) {}
      return {
        'success': resp.statusCode == 200,
        'message': (decoded['message'] ?? decoded['error'] ?? 'HTTP ${resp.statusCode}').toString(),
      };
    } catch (e) {
      return {'success': false, 'message': 'Error: $e'};
    }
  }

  Future<void> _showAddClientDialog() async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final mpinCtrl = TextEditingController(text: '1234');
    final walletCtrl = TextEditingController(text: '0');
    final subDaysCtrl = TextEditingController(text: '30');
    String role = 'USER';
    String? err;
    bool busy = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: const Row(
            children: [
              Icon(Icons.person_add_alt_1_rounded, color: Color(0xFF047857)),
              SizedBox(width: 8),
              Text('Add New Client Account', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ],
          ),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Full Name *', border: OutlineInputBorder(), isDense: true),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'Mobile Number (10 digits) *', border: OutlineInputBorder(), isDense: true),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'Email (Optional)', border: OutlineInputBorder(), isDense: true),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: mpinCtrl,
                          maxLength: 6,
                          decoration: const InputDecoration(counterText: '', labelText: '4-Digit MPIN *', border: OutlineInputBorder(), isDense: true),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: role,
                          decoration: const InputDecoration(labelText: 'Role', border: OutlineInputBorder(), isDense: true),
                          items: const [
                            DropdownMenuItem(value: 'USER', child: Text('Client (USER)')),
                            DropdownMenuItem(value: 'ADMIN', child: Text('Group Admin')),
                          ],
                          onChanged: (v) => setDlg(() => role = v ?? 'USER'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: walletCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Initial Wallet ₹', border: OutlineInputBorder(), isDense: true),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: subDaysCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Plan Days', border: OutlineInputBorder(), isDense: true),
                        ),
                      ),
                    ],
                  ),
                  if (err != null) ...[
                    const SizedBox(height: 10),
                    Text(err!, style: const TextStyle(color: Color(0xFFDC2626), fontSize: 12, fontWeight: FontWeight.w600)),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: busy ? null : () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton.icon(
              onPressed: busy
                  ? null
                  : () async {
                      if (nameCtrl.text.trim().isEmpty || phoneCtrl.text.trim().length < 10 || mpinCtrl.text.trim().length < 4) {
                        setDlg(() => err = 'Enter Name, 10-digit Phone Number, and 4-digit MPIN');
                        return;
                      }
                      setDlg(() {
                        busy = true;
                        err = null;
                      });
                      final res = await _postAction('/api/v1/owner/clients/create', {
                        'fullName': nameCtrl.text.trim(),
                        'phoneNumber': phoneCtrl.text.trim(),
                        'email': emailCtrl.text.trim(),
                        'mpin': mpinCtrl.text.trim(),
                        'role': role,
                        'initialWallet': double.tryParse(walletCtrl.text.trim()) ?? 0.0,
                        'subscriptionDays': int.tryParse(subDaysCtrl.text.trim()) ?? 30,
                      });
                      if (res['success'] == true) {
                        if (ctx.mounted) Navigator.pop(ctx);
                        _showSnack(res['message']?.toString() ?? 'Client added', true);
                        _loadOverview();
                      } else {
                        setDlg(() {
                          busy = false;
                          err = res['message']?.toString() ?? 'Unable to add client';
                        });
                      }
                    },
              icon: const Icon(Icons.check_rounded, size: 16),
              label: Text(busy ? 'Saving...' : 'Create Client'),
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF047857), foregroundColor: Colors.white),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _removeClient(Map<String, dynamic> client) async {
    final int uid = (client['userId'] as num?)?.toInt() ?? 0;
    final String name = (client['fullName'] ?? 'Client').toString();
    if (uid <= 0 || client['isOwner'] == true || _isBusyAction) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Row(
          children: [
            Icon(Icons.delete_forever_rounded, color: Color(0xFFDC2626)),
            SizedBox(width: 8),
            Text('Remove Client Permanently?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ],
        ),
        content: Text(
          'Remove $name (PY-$uid)?\n\nThis will delete their account, disconnect their Demat accounts (${client['dematCount'] ?? 0}), release all assigned Static IPs, and revoke platform access immediately.',
          style: const TextStyle(fontSize: 13, height: 1.45),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
            child: const Text('Yes, Remove Client'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isBusyAction = true);
    final res = await _deleteAction('/api/v1/owner/clients/$uid');
    if (!mounted) return;
    setState(() => _isBusyAction = false);
    _showSnack(res['message']?.toString() ?? 'Removed', res['success'] == true);
    await _loadOverview();
  }

  Future<void> _toggleAccess(Map<String, dynamic> client, bool newActive) async {
    final uid = (client['userId'] as num?)?.toInt() ?? 0;
    if (uid <= 0 || _isBusyAction) return;
    setState(() => _isBusyAction = true);
    final res = await _postAction('/api/v1/owner/clients/$uid/access', {'active': newActive});
    if (!mounted) return;
    setState(() => _isBusyAction = false);
    _showSnack(res['message']?.toString() ?? 'Updated', res['success'] == true);
    await _loadOverview();
  }

  Future<void> _updateRole(int uid, String role) async {
    if (_isBusyAction) return;
    setState(() => _isBusyAction = true);
    final res = await _postAction('/api/v1/owner/clients/$uid/role', {'role': role});
    if (!mounted) return;
    setState(() => _isBusyAction = false);
    _showSnack(res['message']?.toString() ?? 'Role updated', res['success'] == true);
    await _loadOverview();
  }

  Future<void> _grantSubscription(int uid, int days) async {
    if (_isBusyAction) return;
    setState(() => _isBusyAction = true);
    final res = days == 30
        ? await _postAction('/api/v1/subscription/admin/users/$uid/activate-30d', {'amount': 500})
        : await _postAction('/api/v1/owner/clients/$uid/subscription', {'days': days});
    if (!mounted) return;
    setState(() => _isBusyAction = false);
    _showSnack(res['message']?.toString() ?? 'Subscription updated', res['success'] == true);
    await _loadOverview();
  }

  Future<void> _directCreditClient(int uid, String fullName, {double defaultAmt = 500}) async {
    final amtCtrl = TextEditingController(text: defaultAmt.toStringAsFixed(0));
    final utrCtrl = TextEditingController(text: 'OWNER_VERIFIED');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text('Credit Wallet · $fullName (PY-$uid)', style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amtCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Amount (₹)', border: OutlineInputBorder(), isDense: true),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: utrCtrl,
                decoration: const InputDecoration(labelText: 'UPI UTR / Reference Note', border: OutlineInputBorder(), isDense: true),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
            child: const Text('Credit Now'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final amt = double.tryParse(amtCtrl.text.trim()) ?? 0;
    if (amt <= 0) {
      _showSnack('Enter a valid amount', false);
      return;
    }
    setState(() => _isBusyAction = true);
    final res = await _postAction('/api/v1/wallet/admin/credit-user', {
      'userId': uid,
      'amount': amt,
      'utr': utrCtrl.text.trim().isNotEmpty ? utrCtrl.text.trim() : 'OWNER_VERIFIED',
    });
    if (!mounted) return;
    setState(() => _isBusyAction = false);
    _showSnack(res['message']?.toString() ?? 'Wallet credited', res['success'] == true);
    await _loadOverview();
  }

  Future<void> _editAccountIp(int uid, int accId, String clientId, String currentIp) async {
    final pool = _poolIps;
    final ipCtrl = TextEditingController(text: currentIp);
    String mode = currentIp.isEmpty ? 'WITHOUT_IP' : 'CUSTOM';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: Text('Assign Static IP · $clientId', style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<String>(
                  value: mode,
                  decoration: const InputDecoration(labelText: 'Static IP Action', border: OutlineInputBorder(), isDense: true),
                  items: const [
                    DropdownMenuItem(value: 'AUTO', child: Text('Auto-Assign Next Pool IP (1→N)')),
                    DropdownMenuItem(value: 'CUSTOM', child: Text('Pick / Type Specific IP')),
                    DropdownMenuItem(value: 'WITHOUT_IP', child: Text('Remove Static IP (Without IP)')),
                  ],
                  onChanged: (v) => setDlg(() => mode = v ?? 'AUTO'),
                ),
                if (mode == 'CUSTOM') ...[
                  const SizedBox(height: 10),
                  if (pool.isNotEmpty) ...[
                    const Text('Quick Pick from Pool:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF64748B))),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: pool.map((p) {
                        return ActionChip(
                          label: Text(p, style: const TextStyle(fontSize: 11, fontFamily: 'monospace')),
                          onPressed: () => setDlg(() => ipCtrl.text = p),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 8),
                  ],
                  TextField(
                    controller: ipCtrl,
                    decoration: const InputDecoration(labelText: 'IPv4 Address', hintText: 'e.g. 200.97.177.140', border: OutlineInputBorder(), isDense: true),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF047857), foregroundColor: Colors.white),
              child: const Text('Save IP'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final payloadIp = mode == 'CUSTOM' ? ipCtrl.text.trim() : mode;
    final res = await _postAction('/api/v1/owner/clients/$uid/broker-accounts/$accId/ip', {'ip': payloadIp});
    _showSnack(res['message']?.toString() ?? 'IP updated', res['success'] == true);
    await _loadOverview();
  }

  void _showSnack(String msg, bool ok) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: ok ? const Color(0xFF059669) : const Color(0xFFDC2626),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _openClientInspector(Map<String, dynamic> client) {
    final int uid = (client['userId'] as num?)?.toInt() ?? 0;
    final bool isOwner = client['isOwner'] == true;
    final bool isActive = client['isActive'] == true;
    final String role = (client['role'] ?? 'USER').toString().toUpperCase();
    final String name = (client['fullName'] ?? 'Client').toString();
    final double bal = (client['walletBalance'] as num?)?.toDouble() ?? 0.0;
    final double totalCred = (client['totalCredited'] as num?)?.toDouble() ?? 0.0;
    final double totalSpent = (client['totalSpent'] as num?)?.toDouble() ?? 0.0;
    final String subStatus = (client['subscriptionStatus'] ?? 'NONE').toString();
    final int daysLeft = (client['daysRemaining'] as num?)?.toInt() ?? 0;
    final accounts = (client['accounts'] is List)
        ? (client['accounts'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : <Map<String, dynamic>>[];
    final reqs = (client['rechargeRequests'] is List)
        ? (client['rechargeRequests'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : <Map<String, dynamic>>[];
    final txns = (client['transactions'] is List)
        ? (client['transactions'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : <Map<String, dynamic>>[];

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: Colors.white,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860, maxHeight: 760),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                decoration: const BoxDecoration(
                  color: Color(0xFF0F172A),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: const Color(0xFF059669),
                      child: Text(name.isNotEmpty ? name[0].toUpperCase() : 'C', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(name, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(5)),
                                child: Text('PY-$uid • $role', style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 10.5, fontWeight: FontWeight.w700)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${client['phoneNumber'] ?? ''} • ${client['email'] ?? ''} • Joined ${client['joinedDate'] ?? ''}',
                            style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close, color: Colors.white70)),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          ElevatedButton.icon(
                            onPressed: () {
                              Navigator.pop(ctx);
                              _directCreditClient(uid, name);
                            },
                            icon: const Icon(Icons.account_balance_wallet_rounded, size: 15),
                            label: const Text('Add Wallet ₹'),
                            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
                          ),
                          if (!isOwner)
                            OutlinedButton.icon(
                              onPressed: () {
                                Navigator.pop(ctx);
                                _grantSubscription(uid, 30);
                              },
                              icon: const Icon(Icons.calendar_month_rounded, size: 15),
                              label: const Text('+30 Days Plan'),
                            ),
                          if (!isOwner)
                            OutlinedButton.icon(
                              onPressed: () {
                                Navigator.pop(ctx);
                                _updateRole(uid, role == 'ADMIN' ? 'USER' : 'ADMIN');
                              },
                              icon: const Icon(Icons.admin_panel_settings_outlined, size: 15),
                              label: Text(role == 'ADMIN' ? 'Make Client (USER)' : 'Make Group Admin'),
                            ),
                          if (!isOwner)
                            ElevatedButton.icon(
                              onPressed: () {
                                Navigator.pop(ctx);
                                _toggleAccess(client, !isActive);
                              },
                              icon: Icon(isActive ? Icons.block_rounded : Icons.check_circle_rounded, size: 15),
                              label: Text(isActive ? 'Block Access' : 'Enable Access'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: isActive ? const Color(0xFFD97706) : const Color(0xFF059669),
                                foregroundColor: Colors.white,
                              ),
                            ),
                          if (!isOwner)
                            ElevatedButton.icon(
                              onPressed: () {
                                Navigator.pop(ctx);
                                _removeClient(client);
                              },
                              icon: const Icon(Icons.delete_forever_rounded, size: 15),
                              label: const Text('Remove Client'),
                              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          _miniTile('Wallet Balance', '₹${_inrFmt.format(bal)}', '${client['availableSlots'] ?? 0} slot(s) available', const Color(0xFF059669)),
                          const SizedBox(width: 10),
                          _miniTile('Total Paid / Spent', '₹${_inrFmt.format(totalCred)}', 'Spent: ₹${_inrFmt.format(totalSpent)}', const Color(0xFF2563EB)),
                          const SizedBox(width: 10),
                          _miniTile('Subscription', subStatus, daysLeft > 0 ? '$daysLeft days left' : 'No active plan', const Color(0xFF7C3AED)),
                          const SizedBox(width: 10),
                          _miniTile('Demats Connected', '${accounts.length}', 'Access: ${isActive ? "ACTIVE" : "BLOCKED"}', isActive ? const Color(0xFF059669) : const Color(0xFFDC2626)),
                        ],
                      ),
                      const SizedBox(height: 18),
                      const Text('Connected Demat Accounts & Assigned Static IPs', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
                      const SizedBox(height: 8),
                      if (accounts.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE2E8F0))),
                          child: const Text('This client has not connected any Demat accounts yet.', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                        )
                      else
                        Container(
                          width: double.infinity,
                          decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE2E8F0))),
                          child: Column(
                            children: accounts.map((a) {
                              final ip = (a['ip'] ?? '').toString();
                              final hasIp = ip.isNotEmpty;
                              final accActive = a['active'] == true;
                              final accId = (a['id'] as num?)?.toInt() ?? 0;
                              final cid = (a['clientId'] ?? '').toString();
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9)))),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                      decoration: BoxDecoration(color: const Color(0xFFEEF2FF), borderRadius: BorderRadius.circular(5)),
                                      child: Text('${a['brokerType'] ?? ''}', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF4338CA))),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('${a['userName'] ?? ''} ($cid)', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                                          Text(
                                            'Session: ${a['lastLoginStatus'] ?? 'UNKNOWN'} • ${a['isOwn'] == true ? 'Master' : 'Child'}',
                                            style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                                          ),
                                        ],
                                      ),
                                    ),
                                    InkWell(
                                      onTap: hasIp
                                          ? () {
                                              Clipboard.setData(ClipboardData(text: ip));
                                              _showSnack('Copied IP: $ip', true);
                                            }
                                          : null,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: hasIp ? const Color(0xFFECFDF5) : const Color(0xFFF1F5F9),
                                          borderRadius: BorderRadius.circular(5),
                                          border: Border.all(color: hasIp ? const Color(0xFFA7F3D0) : const Color(0xFFCBD5E1)),
                                        ),
                                        child: Text(
                                          hasIp ? 'IP: $ip' : 'Without IP',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontFamily: 'monospace',
                                            fontWeight: FontWeight.w700,
                                            color: hasIp ? const Color(0xFF065F46) : const Color(0xFF475569),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    OutlinedButton(
                                      onPressed: accId <= 0
                                          ? null
                                          : () {
                                              Navigator.pop(ctx);
                                              _editAccountIp(uid, accId, cid, ip);
                                            },
                                      style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), minimumSize: Size.zero),
                                      child: const Text('Set IP', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                    ),
                                    const SizedBox(width: 6),
                                    OutlinedButton(
                                      onPressed: accId <= 0
                                          ? null
                                          : () async {
                                              Navigator.pop(ctx);
                                              final res = await _postAction('/api/v1/owner/clients/$uid/broker-accounts/$accId/toggle', {'active': !accActive});
                                              _showSnack(res['message']?.toString() ?? 'Updated', res['success'] == true);
                                              _loadOverview();
                                            },
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: accActive ? const Color(0xFFD97706) : const Color(0xFF059669),
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        minimumSize: Size.zero,
                                      ),
                                      child: Text(accActive ? 'Pause' : 'Enable', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                    ),
                                    const SizedBox(width: 6),
                                    OutlinedButton(
                                      onPressed: accId <= 0
                                          ? null
                                          : () async {
                                              Navigator.pop(ctx);
                                              final res = await _deleteAction('/api/v1/owner/clients/$uid/broker-accounts/$accId');
                                              _showSnack(res['message']?.toString() ?? 'Removed Demat', res['success'] == true);
                                              _loadOverview();
                                            },
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: const Color(0xFFDC2626),
                                        side: const BorderSide(color: Color(0xFFFCA5A5)),
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        minimumSize: Size.zero,
                                      ),
                                      child: const Text('Remove', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      const SizedBox(height: 18),
                      const Text('UPI Payment UTR Requests & Wallet Ledger', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
                      const SizedBox(height: 8),
                      if (reqs.isEmpty && txns.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE2E8F0))),
                          child: const Text('No payment requests or wallet transactions yet.', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                        )
                      else ...[
                        ...reqs.map((r) {
                          final st = (r['status'] ?? 'PENDING').toString().toUpperCase();
                          final reqId = (r['id'] as num?)?.toInt() ?? 0;
                          return Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: st == 'PENDING' ? const Color(0xFFFFFBEB) : const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(7),
                              border: Border.all(color: st == 'PENDING' ? const Color(0xFFFCD34D) : const Color(0xFFE2E8F0)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.qr_code_2_rounded, size: 16, color: Color(0xFF7C3AED)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'UTR: ${r['utr'] ?? '-'} • ₹${r['amount'] ?? 0} • ${r['date'] ?? ''}',
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                                  ),
                                ),
                                if (st == 'PENDING' && reqId > 0) ...[
                                  ElevatedButton(
                                    onPressed: () async {
                                      Navigator.pop(ctx);
                                      final res = await WalletService.instance.approveWalletRequest(reqId);
                                      _showSnack(res['message']?.toString() ?? 'Approved', res['success'] == true);
                                      _loadOverview();
                                    },
                                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white, minimumSize: Size.zero, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6)),
                                    child: const Text('Approve & Credit', style: TextStyle(fontSize: 11)),
                                  ),
                                  const SizedBox(width: 6),
                                  OutlinedButton(
                                    onPressed: () async {
                                      Navigator.pop(ctx);
                                      final res = await WalletService.instance.rejectWalletRequest(reqId, remarks: 'Rejected by Owner');
                                      _showSnack(res['message']?.toString() ?? 'Rejected', res['success'] == true);
                                      _loadOverview();
                                    },
                                    style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFDC2626), minimumSize: Size.zero, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6)),
                                    child: const Text('Reject', style: TextStyle(fontSize: 11)),
                                  ),
                                ] else
                                  Text(st, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: st == 'APPROVED' ? const Color(0xFF059669) : const Color(0xFFDC2626))),
                              ],
                            ),
                          );
                        }),
                        ...txns.map((t) {
                          final isCredit = (t['type'] ?? '').toString().toUpperCase() == 'CREDIT';
                          return Container(
                            margin: const EdgeInsets.only(bottom: 5),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(7), border: Border.all(color: const Color(0xFFE2E8F0))),
                            child: Row(
                              children: [
                                Icon(isCredit ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded, size: 15, color: isCredit ? const Color(0xFF059669) : const Color(0xFFD97706)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text('${t['title'] ?? ''} (${t['date'] ?? ''})', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                                ),
                                if ((t['assignedIp']?.toString() ?? '').isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 10),
                                    child: Text('IP: ${t['assignedIp']}', style: const TextStyle(fontSize: 10.5, fontFamily: 'monospace', color: Color(0xFF475569))),
                                  ),
                                Text(
                                  '${isCredit ? '+' : '-'}₹${_inrFmt.format((t['amount'] as num?)?.toDouble() ?? 0.0)}',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: isCredit ? const Color(0xFF059669) : const Color(0xFFDC2626)),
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
          ),
        ),
      ),
    );
  }

  Widget _miniTile(String label, String val, String sub, Color col) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE2E8F0))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF64748B))),
            const SizedBox(height: 3),
            Text(val, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: col)),
            const SizedBox(height: 2),
            Text(sub, style: const TextStyle(fontSize: 10, color: Color(0xFF64748B))),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible = _filteredClients;
    final totalClients = (_summary['totalClients'] as num?)?.toInt() ?? 0;
    final activeClients = (_summary['activeClients'] as num?)?.toInt() ?? 0;
    final blockedClients = (_summary['blockedClients'] as num?)?.toInt() ?? 0;
    final walletLiq = (_summary['totalWalletLiquidity'] as num?)?.toDouble() ?? 0.0;
    final totalPaid = (_summary['totalPaidCredited'] as num?)?.toDouble() ?? 0.0;
    final pendingCnt = (_summary['pendingUtrCount'] as num?)?.toInt() ?? 0;
    final pendingAmt = (_summary['pendingUtrAmount'] as num?)?.toDouble() ?? 0.0;
    final totalDemats = (_summary['totalDematsConnected'] as num?)?.toInt() ?? 0;
    final withIp = (_summary['dematsWithStaticIp'] as num?)?.toInt() ?? 0;
    final withoutIp = (_summary['dematsWithoutIp'] as num?)?.toInt() ?? 0;
    final poolIps = (_summary['poolTotalIps'] as num?)?.toInt() ?? 0;

    return Container(
      color: const Color(0xFFF3F4F8),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Owner Heading Banner with Add Client + Refresh
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFF064E3B), Color(0xFF0F172A)]),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(10)),
                  child: const Icon(Icons.supervisor_account_rounded, color: Color(0xFFFCD34D), size: 24),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('OWNER CONTROL CENTER · All Clients, Payments & Issued IPs', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Colors.white)),
                      SizedBox(height: 2),
                      Text(
                        'Pin-to-pin visibility of every client, PhonePe payments & UTRs, assigned Static IPs, Demat connections — easily Add, Remove, or Block access.',
                        style: TextStyle(fontSize: 11.5, color: Color(0xFFCBD5E1)),
                      ),
                    ],
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _isLoading ? null : _loadOverview,
                  icon: const Icon(Icons.refresh_rounded, size: 16, color: Colors.white),
                  label: const Text('Refresh', style: TextStyle(color: Colors.white)),
                  style: OutlinedButton.styleFrom(side: const BorderSide(color: Color(0xFF475569))),
                ),
                const SizedBox(width: 10),
                ElevatedButton.icon(
                  onPressed: _showAddClientDialog,
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
                  label: const Text('Add Client'),
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF59E0B), foregroundColor: Colors.black, textStyle: const TextStyle(fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _kpi('Signed-Up Clients', '$totalClients', '$activeClients Active · $blockedClients Blocked', const Color(0xFF0F172A)),
              const SizedBox(width: 10),
              _kpi('Wallet Liquidity', '₹${_inrFmt.format(walletLiq)}', 'Current client balances', const Color(0xFF059669)),
              const SizedBox(width: 10),
              _kpi('Verified Payments', '₹${_inrFmt.format(totalPaid)}', 'Owner-approved credits', const Color(0xFF2563EB)),
              const SizedBox(width: 10),
              _kpi('Pending UTR Checks', '$pendingCnt', '₹${_inrFmt.format(pendingAmt)} awaiting approval', pendingCnt > 0 ? const Color(0xFFD97706) : const Color(0xFF64748B)),
              const SizedBox(width: 10),
              _kpi('Demats Connected', '$totalDemats', '$withIp With IP · $withoutIp Without IP', const Color(0xFF7C3AED)),
              const SizedBox(width: 10),
              _kpi('Static IP Pool', '$poolIps IPs', '1→N per broker rotation', const Color(0xFF0284C7)),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFE2E8F0))),
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final f in [
                          ['ALL', 'All Clients'],
                          ['ACTIVE', 'Active'],
                          ['BLOCKED', 'Blocked'],
                          ['HAS_IP', 'Has Static IP'],
                          ['HAS_DEMAT', 'Has Demat'],
                          ['PENDING_UTR', 'Pending UTR'],
                          ['FUNDED', 'Wallet >= ₹500'],
                          ['ADMINS', 'Admins'],
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(f[1], style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                              selected: _selectedFilter == f[0],
                              onSelected: (_) => setState(() => _selectedFilter = f[0]),
                              selectedColor: const Color(0xFFECFDF5),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 270,
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      hintText: 'Search name, phone, PY-ID, client ID, IP...',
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
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFE2E8F0))),
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _errorMsg != null
                      ? Center(child: Text(_errorMsg!, style: const TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.w600)))
                      : visible.isEmpty
                          ? const Center(child: Text('No clients match this filter.', style: TextStyle(color: Color(0xFF64748B))))
                          : SingleChildScrollView(
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: DataTable(
                                  headingRowColor: WidgetStateProperty.all(const Color(0xFFF8FAFC)),
                                  dataRowMinHeight: 54,
                                  dataRowMaxHeight: 72,
                                  columnSpacing: 20,
                                  columns: const [
                                    DataColumn(label: Text('Client / PY-ID', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12))),
                                    DataColumn(label: Text('Phone / Email', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12))),
                                    DataColumn(label: Text('Role & Plan', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12))),
                                    DataColumn(label: Text('Wallet & Payments', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12))),
                                    DataColumn(label: Text('Demats & Issued Static IPs', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12))),
                                    DataColumn(label: Text('Access', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12))),
                                    DataColumn(label: Text('Add / Remove / Control', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12))),
                                  ],
                                  rows: visible.map((c) {
                                    final int uid = (c['userId'] as num?)?.toInt() ?? 0;
                                    final isOwner = c['isOwner'] == true;
                                    final isActive = c['isActive'] == true;
                                    final role = (c['role'] ?? 'USER').toString();
                                    final name = (c['fullName'] ?? 'Client').toString();
                                    final bal = (c['walletBalance'] as num?)?.toDouble() ?? 0.0;
                                    final paid = (c['totalCredited'] as num?)?.toDouble() ?? 0.0;
                                    final pendCnt = (c['pendingUtrCount'] as num?)?.toInt() ?? 0;
                                    final dematCount = (c['dematCount'] as num?)?.toInt() ?? 0;
                                    final ips = (c['assignedIps'] is List) ? List<String>.from((c['assignedIps'] as List).map((e) => e.toString())) : <String>[];
                                    final subStatus = (c['subscriptionStatus'] ?? 'NONE').toString();
                                    final daysLeft = (c['daysRemaining'] as num?)?.toInt() ?? 0;

                                    return DataRow(
                                      cells: [
                                        DataCell(
                                          InkWell(
                                            onTap: () => _openClientInspector(c),
                                            child: Column(
                                              mainAxisAlignment: MainAxisAlignment.center,
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: Color(0xFF0F172A))),
                                                Text('${c['pyCode'] ?? ''} · Joined ${c['joinedDate'] ?? ''}', style: const TextStyle(fontSize: 10.5, color: Color(0xFF64748B))),
                                              ],
                                            ),
                                          ),
                                        ),
                                        DataCell(
                                          Column(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text('${c['phoneNumber'] ?? '-'}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                              Text('${c['email'] ?? '-'}', style: const TextStyle(fontSize: 10.5, color: Color(0xFF64748B))),
                                            ],
                                          ),
                                        ),
                                        DataCell(
                                          Column(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(role, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: role == 'SUPER_ADMIN' ? const Color(0xFF047857) : const Color(0xFF334155))),
                                              Text(
                                                isOwner
                                                    ? 'Owner Unlimited'
                                                    : (c['isLegacyUser'] == true
                                                        ? 'Standard Legacy Plan (Unrestricted)'
                                                        : '${c['planName'] ?? subStatus} (${c['cycleDay'] ?? 1}/${c['totalCycleDays'] ?? 5}) · ${c['paymentStatus'] ?? ''}${daysLeft > 0 ? ' · ${daysLeft}d left' : ''}'),
                                                style: TextStyle(
                                                  fontSize: 10.5,
                                                  color: subStatus == 'EXPIRED' ? const Color(0xFFDC2626) : const Color(0xFF64748B),
                                                  fontWeight: subStatus == 'EXPIRED' ? FontWeight.w700 : FontWeight.normal,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        DataCell(
                                          Column(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text('Bal: ₹${_inrFmt.format(bal)} (${c['availableSlots'] ?? 0} slot)', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF065F46))),
                                              Text(
                                                'Paid: ₹${_inrFmt.format(paid)}${pendCnt > 0 ? ' · ⏳ $pendCnt Pending UTR' : ''}',
                                                style: TextStyle(fontSize: 10.5, fontWeight: pendCnt > 0 ? FontWeight.w700 : FontWeight.normal, color: pendCnt > 0 ? const Color(0xFFD97706) : const Color(0xFF64748B)),
                                              ),
                                            ],
                                          ),
                                        ),
                                        DataCell(
                                          Column(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text('$dematCount Demat(s)', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                                              Text(
                                                ips.isNotEmpty ? ips.join(', ') : (dematCount > 0 ? 'Without IP' : 'No IP issued'),
                                                style: TextStyle(fontSize: 10.5, fontFamily: ips.isNotEmpty ? 'monospace' : null, color: ips.isNotEmpty ? const Color(0xFF047857) : const Color(0xFF64748B)),
                                              ),
                                            ],
                                          ),
                                        ),
                                        DataCell(
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: isActive ? const Color(0xFFD1FAE5) : const Color(0xFFFEE2E2),
                                              borderRadius: BorderRadius.circular(5),
                                            ),
                                            child: Text(
                                              isActive ? 'ACTIVE' : 'BLOCKED',
                                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: isActive ? const Color(0xFF065F46) : const Color(0xFF991B1B)),
                                            ),
                                          ),
                                        ),
                                        DataCell(
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              ElevatedButton(
                                                onPressed: () => _openClientInspector(c),
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor: const Color(0xFF0F172A),
                                                  foregroundColor: Colors.white,
                                                  minimumSize: Size.zero,
                                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                                ),
                                                child: const Text('Pin-to-Pin Details', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                              ),
                                              const SizedBox(width: 6),
                                              OutlinedButton(
                                                onPressed: _isBusyAction ? null : () => _directCreditClient(uid, name),
                                                style: OutlinedButton.styleFrom(
                                                  foregroundColor: const Color(0xFF2563EB),
                                                  side: const BorderSide(color: Color(0xFF93C5FD)),
                                                  minimumSize: Size.zero,
                                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                                                ),
                                                child: const Text('+₹', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                                              ),
                                              if (!isOwner) ...[
                                                const SizedBox(width: 6),
                                                OutlinedButton(
                                                  onPressed: _isBusyAction ? null : () => _toggleAccess(c, !isActive),
                                                  style: OutlinedButton.styleFrom(
                                                    foregroundColor: isActive ? const Color(0xFFD97706) : const Color(0xFF059669),
                                                    side: BorderSide(color: isActive ? const Color(0xFFFCD34D) : const Color(0xFFA7F3D0)),
                                                    minimumSize: Size.zero,
                                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                                                  ),
                                                  child: Text(isActive ? 'Block' : 'Allow', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                                ),
                                                const SizedBox(width: 6),
                                                OutlinedButton(
                                                  onPressed: _isBusyAction ? null : () => _removeClient(c),
                                                  style: OutlinedButton.styleFrom(
                                                    foregroundColor: const Color(0xFFDC2626),
                                                    side: const BorderSide(color: Color(0xFFFCA5A5)),
                                                    minimumSize: Size.zero,
                                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                                                  ),
                                                  child: const Text('Remove', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ],
                                    );
                                  }).toList(),
                                ),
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
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFE2E8F0))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF64748B))),
            const SizedBox(height: 4),
            Text(val, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: col)),
            const SizedBox(height: 2),
            Text(sub, style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8))),
          ],
        ),
      ),
    );
  }
}
