import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../bloc/ip_based_bloc/ip_bloc.dart';
import '../../../models/ip_model.dart';
import '../../../service/ip_service.dart';
import 'ip_theme_colors.dart';

class SaveIpScreen extends StatefulWidget {
  const SaveIpScreen({super.key});

  @override
  State<SaveIpScreen> createState() => _SaveIpScreenState();
}

class _SaveIpScreenState extends State<SaveIpScreen>
    with SingleTickerProviderStateMixin {
  final List<TextEditingController> _controllers = [];
  final List<GlobalKey<FormFieldState>> _fieldKeys = [];
  final _formKey = GlobalKey<FormState>();
  List<String> _savedPoolIps = [];
  List<Map<String, dynamic>> _proxyItems = [];
  final Map<String, Map<String, dynamic>> _proxyMetaByIp = {};
  bool _loadingPool = false;

  final _bulkPasteCtrl = TextEditingController();
  final _quickPasteCtrl = TextEditingController();
  final _proxyIpCtrl = TextEditingController();
  final _proxyPortCtrl = TextEditingController();
  final _proxyUserCtrl = TextEditingController();
  final _proxyPassCtrl = TextEditingController();
  final _assignClientCtrl = TextEditingController();
  String _assignBroker = 'ANGELONE';
  String _assignIp = '200.97.177.140';
  bool _assigningIp = false;
  bool _cleaningPool = false;
  String _proxyType = 'HTTP';
  bool _savingProxy = false;
  bool _proxyActive = false;
  String? _probedOutboundIp;
  bool? _whitelistCompatible;
  String? _proxyStatusMsg;
  List<Map<String, dynamic>> _brokerAllocations = [];
  List<IpDetail> _reportDetails = [];

  late final AnimationController _pageController;
  late final Animation<double> _pageFade;
  late final Animation<Offset> _pageSlide;

  @override
  void initState() {
    super.initState();
    _pageController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _pageFade = CurvedAnimation(
        parent: _pageController, curve: Curves.easeOut);
    _pageSlide = Tween<Offset>(
      begin: const Offset(0, 0.04),
      end: Offset.zero,
    ).animate(
        CurvedAnimation(parent: _pageController, curve: Curves.easeOutCubic));
    _pageController.forward();
    _addField();
    _loadSavedPool();
  }

  Future<void> _loadSavedPool() async {
    setState(() => _loadingPool = true);
    try {
      final resp = await IpRepository().fetchAllIps();
      final proxyMeta = await IpRepository().fetchIpProxies();
      final allocMeta = await IpRepository().fetchBrokerAllocations();
      IpReportResponse? reportMeta;
      try {
        reportMeta = await IpRepository().fetchIpReport();
      } catch (_) {}
      if (mounted) {
        setState(() {
          _savedPoolIps = List<String>.from(resp.data);
          _reportDetails = reportMeta?.data.details ?? [];
          if (proxyMeta != null) {
            _proxyActive = proxyMeta['profitmartProxyActive'] == true;
            _probedOutboundIp = proxyMeta['profitmartOutboundIp']?.toString();
            final list = proxyMeta['proxies'] as List?;
            _proxyMetaByIp.clear();
            _proxyItems = [];
            bool filledProxyFields = false;
            if (list != null) {
              for (final item in list) {
                if (item is Map) {
                  final entry = Map<String, dynamic>.from(item);
                  _proxyItems.add(entry);
                  if (entry['ipAddress'] != null) {
                    final rawItemIp = entry['ipAddress'].toString().split(':').first.trim();
                    _proxyMetaByIp.putIfAbsent(rawItemIp, () => entry);
                  }
                  if (entry['verifiedExitIp'] != null) {
                    _proxyMetaByIp[entry['verifiedExitIp'].toString().trim()] = entry;
                  }
                  if (!filledProxyFields && entry['proxyPort'] != null) {
                    filledProxyFields = true;
                    _proxyIpCtrl.text = (entry['ipAddress'] ?? '62.93.164.201').toString();
                    _proxyPortCtrl.text = entry['proxyPort'].toString();
                    _proxyUserCtrl.text = (entry['proxyUsername'] ?? '').toString();
                    _proxyType = (entry['proxyType'] ?? 'HTTP').toString().toUpperCase().startsWith('SOCKS') ? 'SOCKS' : 'HTTP';
                    if (entry['verifiedExitIp'] != null) {
                      _probedOutboundIp = entry['verifiedExitIp'].toString();
                    }
                    if (entry['whitelistCompatible'] is bool) {
                      _whitelistCompatible = entry['whitelistCompatible'] as bool;
                    }
                    if (entry['verificationMessage'] != null && _proxyStatusMsg == null) {
                      _proxyStatusMsg = entry['verificationMessage'].toString();
                    }
                  }
                }
              }
            }
          }
          if (allocMeta != null) {
            _brokerAllocations = (allocMeta['allocations'] as List? ?? [])
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
          }
          _loadingPool = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingPool = false);
    }
  }

  void _applyQuickPaste(String raw) {
    final v = raw.trim();
    if (v.isEmpty) return;
    if (v.contains('://') || v.contains('@')) {
      final candidate = v.contains('://') ? v : 'http://$v';
      final uri = Uri.tryParse(candidate);
      if (uri != null && uri.host.isNotEmpty) {
        setState(() {
          if (uri.scheme.toLowerCase().startsWith('socks')) {
            _proxyType = 'SOCKS';
          } else if (uri.scheme.toLowerCase().startsWith('http')) {
            _proxyType = 'HTTP';
          }
          _proxyIpCtrl.text = uri.host;
          if (uri.hasPort && uri.port > 0) {
            _proxyPortCtrl.text = uri.port.toString();
          }
          if (uri.userInfo.contains(':')) {
            final idx = uri.userInfo.indexOf(':');
            _proxyUserCtrl.text = Uri.decodeComponent(uri.userInfo.substring(0, idx));
            _proxyPassCtrl.text = Uri.decodeComponent(uri.userInfo.substring(idx + 1));
          } else if (uri.userInfo.isNotEmpty) {
            _proxyUserCtrl.text = Uri.decodeComponent(uri.userInfo);
          }
        });
        return;
      }
    }
    final parts = v.split(':');
    if (parts.length >= 2) {
      setState(() {
        _proxyIpCtrl.text = parts[0].trim();
        if (int.tryParse(parts[1].trim()) != null) {
          _proxyPortCtrl.text = parts[1].trim();
        }
        if (parts.length >= 3 && parts[2].trim().isNotEmpty) {
          _proxyUserCtrl.text = parts[2].trim();
        }
        if (parts.length >= 4) {
          _proxyPassCtrl.text = parts.sublist(3).join(':').trim();
        }
      });
    }
  }

  Future<void> _disableProxyUseServerIp() async {
    final ip = _proxyIpCtrl.text.trim().isNotEmpty ? _proxyIpCtrl.text.trim() : '62.93.164.201';
    setState(() {
      _savingProxy = true;
      _proxyStatusMsg = null;
    });
    try {
      final res = await IpRepository().saveIpProxy(
        ipAddress: ip,
        proxyPort: null,
        proxyUsername: '',
        proxyPassword: '',
        proxyType: 'HTTP',
      );
      if (mounted) {
        setState(() {
          _proxyActive = false;
          _probedOutboundIp = '200.97.177.140';
          _proxyPortCtrl.clear();
          _proxyPassCtrl.clear();
          _quickPasteCtrl.clear();
          _proxyStatusMsg = 'Proxy disabled — ProfitMart now uses server IP 200.97.177.140 directly.';
          _savingProxy = false;
        });
        await _loadSavedPool();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text((res['message'] ?? _proxyStatusMsg!).toString()),
            backgroundColor: const Color(0xFF059669),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _savingProxy = false;
          _proxyStatusMsg = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  Future<void> _saveProxyConfig() async {
    final ip = _proxyIpCtrl.text.trim();
    final port = int.tryParse(_proxyPortCtrl.text.trim());
    if (ip.isEmpty || port == null || port <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter Proxy IP (e.g. 62.93.164.201) and valid Port from Proxy-Seller'), backgroundColor: Color(0xFFDC2626)),
      );
      return;
    }
    setState(() {
      _savingProxy = true;
      _proxyStatusMsg = null;
    });
    try {
      final res = await IpRepository().saveIpProxy(
        ipAddress: ip,
        proxyPort: port,
        proxyUsername: _proxyUserCtrl.text.trim(),
        proxyPassword: _proxyPassCtrl.text,
        proxyType: _proxyType,
      );
      final data = res['data'] is Map ? Map<String, dynamic>.from(res['data'] as Map) : <String, dynamic>{};
      final active = data['profitmartProxyActive'] == true;
      final probed = (data['verifiedExitIp'] ?? data['profitmartOutboundIp'])?.toString();
      final compat = data['whitelistCompatible'] as bool?;
      final msg = (res['message'] ?? 'Proxy updated').toString();
      if (mounted) {
        setState(() {
          _proxyActive = active;
          _probedOutboundIp = probed;
          _whitelistCompatible = compat;
          _proxyStatusMsg = msg;
          _savingProxy = false;
        });
        await _loadSavedPool();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg),
            backgroundColor: (compat == true || (probed != null && probed == ip))
                ? const Color(0xFF059669)
                : const Color(0xFFD97706),
          ),
        );
      }
      } catch (e) {
      if (mounted) {
        setState(() {
          _savingProxy = false;
          _proxyStatusMsg = e.toString().replaceFirst('Exception: ', '');
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_proxyStatusMsg!), backgroundColor: const Color(0xFFDC2626)),
        );
      }
    }
  }

  Future<void> _verifyCurrentProxy() async {
    final ip = _proxyIpCtrl.text.trim();
    if (ip.isEmpty) return;
    setState(() {
      _savingProxy = true;
      _proxyStatusMsg = null;
    });
    try {
      final res = await IpRepository().verifyProxyCompat(ipAddress: ip);
      final data = res['data'] is Map ? Map<String, dynamic>.from(res['data'] as Map) : <String, dynamic>{};
      final exitIp = data['verifiedExitIp']?.toString();
      final compat = data['whitelistCompatible'] == true;
      final msg = (res['message'] ?? data['message'] ?? 'Verification complete').toString();
      if (mounted) {
        setState(() {
          _probedOutboundIp = exitIp ?? _probedOutboundIp;
          _whitelistCompatible = compat;
          _proxyStatusMsg = msg;
          _savingProxy = false;
        });
        await _loadSavedPool();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg),
            backgroundColor: compat ? const Color(0xFF059669) : const Color(0xFFD97706),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _savingProxy = false;
          _proxyStatusMsg = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  Future<void> _deleteSavedIp(String ip) async {
    final ok = await IpRepository().deleteIp(ip);
    if (ok && mounted) {
      await _loadSavedPool();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Removed $ip from Static IP pool')),
      );
    }
  }

  void _addField() {
    setState(() {
      _controllers.add(TextEditingController());
      _fieldKeys.add(GlobalKey<FormFieldState>());
    });
  }

  void _removeField(int index) {
    if (_controllers.length == 1) return;
    setState(() {
      _controllers[index].dispose();
      _controllers.removeAt(index);
      _fieldKeys.removeAt(index);
    });
  }

  List<String> _parseBulkLines(String raw) {
    return raw
        .split(RegExp(r'[\r\n,;]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  void _applyBulkToFields() {
    final parsed = _parseBulkLines(_bulkPasteCtrl.text);
    if (parsed.isEmpty) return;
    setState(() {
      if (_controllers.length == 1 && _controllers.first.text.trim().isEmpty) {
        _controllers.first.text = parsed.first;
        for (int i = 1; i < parsed.length; i++) {
          _controllers.add(TextEditingController(text: parsed[i]));
          _fieldKeys.add(GlobalKey<FormFieldState>());
        }
      } else {
        final existing = _controllers.map((c) => c.text.trim()).toSet();
        for (final line in parsed) {
          if (!existing.contains(line)) {
            _controllers.add(TextEditingController(text: line));
            _fieldKeys.add(GlobalKey<FormFieldState>());
            existing.add(line);
          }
        }
      }
      _bulkPasteCtrl.clear();
    });
  }

  void _save() {
    final bulkIps = _parseBulkLines(_bulkPasteCtrl.text);
    final fieldIps = _controllers
        .map((c) => c.text.trim())
        .where((t) => t.isNotEmpty)
        .toList();
    if (bulkIps.isNotEmpty) {
      final invalid = <String>[];
      for (final item in [...bulkIps, ...fieldIps]) {
        if (_validateIp(item) != null) invalid.add(item);
      }
      if (invalid.isNotEmpty) {
        _showErrorSnackbar(
            context, 'Invalid IP/proxy line: ${invalid.first} (use IP or IP:PORT:USER:PASS)');
        return;
      }
      final combined = <String>{...bulkIps, ...fieldIps}.toList();
      context.read<IpBloc>().add(SaveIpsEvent(combined));
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    if (fieldIps.isEmpty) return;
    context.read<IpBloc>().add(SaveIpsEvent(fieldIps));
  }

  String? _validateIp(String? value) {
    if (value == null || value.trim().isEmpty) return 'IP address is required';
    final trimmed = value.trim();
    final ipPattern = RegExp(r'^\d{1,3}(\.\d{1,3}){3}(:\d+)?$');
    final proxyCredPattern = RegExp(r'^\d{1,3}(\.\d{1,3}){3}:\d+:[^:]+:.+$');
    final proxyUriPattern = RegExp(r'^(https?|socks5?)://([^@]+@)?\d{1,3}(\.\d{1,3}){3}:\d+/?$', caseSensitive: false);
    if (!ipPattern.hasMatch(trimmed) &&
        !proxyCredPattern.hasMatch(trimmed) &&
        !proxyUriPattern.hasMatch(trimmed)) {
      return 'Enter valid IP (e.g. 200.97.177.140 or 0.0.0.0:port)';
    }
    return null;
  }

  @override
  void dispose() {
    for (final c in _controllers) c.dispose();
    _bulkPasteCtrl.dispose();
    _quickPasteCtrl.dispose();
    _proxyIpCtrl.dispose();
    _proxyPortCtrl.dispose();
    _proxyUserCtrl.dispose();
    _proxyPassCtrl.dispose();
    _assignClientCtrl.dispose();
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _cleanupPoolDuplicates() async {
    setState(() => _cleaningPool = true);
    try {
      final res = await IpRepository().cleanupDuplicateIps();
      await _loadSavedPool();
      if (!mounted) return;
      context.read<IpBloc>().add(FetchIpReportEvent());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text((res['message'] ?? 'Pool cleaned successfully').toString()),
          backgroundColor: const Color(0xFF059669),
        ),
      );
    } catch (e) {
      if (mounted) _showErrorSnackbar(context, e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _cleaningPool = false);
    }
  }

  Future<void> _assignManualIpToClient() async {
    final cid = _assignClientCtrl.text.trim();
    if (cid.isEmpty) {
      _showErrorSnackbar(context, 'Enter a Client ID (e.g. rojs1201 or S559395)');
      return;
    }
    setState(() => _assigningIp = true);
    try {
      final res = await IpRepository().assignIpToClient(
        brokerType: _assignBroker,
        clientId: cid,
        ipAddress: _assignIp,
      );
      _assignClientCtrl.clear();
      await _loadSavedPool();
      if (!mounted) return;
      context.read<IpBloc>().add(FetchIpReportEvent());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text((res['message'] ?? 'Assigned $_assignIp to $cid ($_assignBroker)').toString()),
          backgroundColor: const Color(0xFF059669),
        ),
      );
    } catch (e) {
      if (mounted) _showErrorSnackbar(context, e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _assigningIp = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<IpBloc, IpState>(
      listener: (context, state) {
        if (state.saveResponse != null) {
          _bulkPasteCtrl.clear();
          _loadSavedPool();
          _showResultSheet(context, state);
        }
        if (state.saveError != null) {
          _showErrorSnackbar(context, state.saveError!);
        }
      },
      builder: (context, state) {
        return FadeTransition(
          opacity: _pageFade,
          child: SlideTransition(
            position: _pageSlide,
            child: Scaffold(
              backgroundColor: AppTheme.background,
              body: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 120),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildHeader(),
                    const SizedBox(height: 18),
                    _buildSavedPoolCard(),
                    const SizedBox(height: 18),
                    _buildBrokerAllocationsCard(),
                    const SizedBox(height: 20),
                    _buildIpFieldsCard(state),
                    const SizedBox(height: 20),
                    _buildSaveButton(state),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildProxySellerCard() {
    final isVerifiedMatch = _proxyActive && _probedOutboundIp == _proxyIpCtrl.text.trim();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isVerifiedMatch ? const Color(0xFF10B981) : AppTheme.divider,
          width: isVerifiedMatch ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.vpn_lock_rounded, color: Color(0xFF059669), size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Per-Client Proxy Setup (Fixed Server IP: 200.97.177.140 stays Untouched)',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isVerifiedMatch ? const Color(0xFFD1FAE5) : const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  isVerifiedMatch
                      ? 'LIVE: $_probedOutboundIp (Whitelist OK)'
                      : (_proxyActive
                          ? (_probedOutboundIp != null && _probedOutboundIp!.isNotEmpty
                              ? 'Whitelist Exit IP: $_probedOutboundIp (Proxy ${_proxyIpCtrl.text.trim()})'
                              : 'Configured (Unverified)')
                          : 'Not Configured'),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: (isVerifiedMatch || _whitelistCompatible == true)
                        ? const Color(0xFF065F46)
                        : const Color(0xFF92400E),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Server IP 200.97.177.140 is fixed and never changed. Configure Proxy-Seller details here only for individual client IPs (e.g. 62.93.164.201 or 100 client IPs). Only accounts assigned to that IP use its proxy.',
            style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _quickPasteCtrl,
            onChanged: _applyQuickPaste,
            decoration: const InputDecoration(
              labelText: 'Quick Paste Proxy-Seller Line (IP:PORT:USER:PASS or http://USER:PASS@IP:PORT)',
              hintText: '62.93.164.201:PORT:4egsdNzu_1:PASSWORD',
              border: OutlineInputBorder(),
              isDense: true,
              prefixIcon: Icon(Icons.content_paste_go_rounded, size: 18),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              SizedBox(
                width: 170,
                child: TextField(
                  controller: _proxyIpCtrl,
                  decoration: const InputDecoration(labelText: 'Proxy IP', border: OutlineInputBorder(), isDense: true),
                ),
              ),
              SizedBox(
                width: 110,
                child: TextField(
                  controller: _proxyPortCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'HTTP/SOCKS Port', border: OutlineInputBorder(), isDense: true),
                ),
              ),
              SizedBox(
                width: 170,
                child: TextField(
                  controller: _proxyUserCtrl,
                  decoration: const InputDecoration(labelText: 'Proxy Username', border: OutlineInputBorder(), isDense: true),
                ),
              ),
              SizedBox(
                width: 170,
                child: TextField(
                  controller: _proxyPassCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Proxy Password', border: OutlineInputBorder(), isDense: true),
                ),
              ),
              DropdownButton<String>(
                value: _proxyType,
                items: const [
                  DropdownMenuItem(value: 'HTTP', child: Text('HTTP / HTTPS')),
                  DropdownMenuItem(value: 'SOCKS', child: Text('SOCKS5')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _proxyType = v);
                },
              ),
              ElevatedButton.icon(
                onPressed: _savingProxy ? null : _saveProxyConfig,
                icon: _savingProxy
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.check_circle_outline, size: 16),
                label: Text(_savingProxy ? 'Testing...' : 'Save & Test Proxy'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF059669),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _savingProxy ? null : _verifyCurrentProxy,
                icon: const Icon(Icons.verified_user_outlined, size: 16),
                label: const Text('Verify Outgoing IP'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF059669),
                  side: const BorderSide(color: Color(0xFF10B981)),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _savingProxy ? null : _disableProxyUseServerIp,
                icon: const Icon(Icons.public_rounded, size: 16),
                label: const Text('Use 200.97.177.140 (No Proxy)'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF0F172A),
                  side: const BorderSide(color: Color(0xFFCBD5E1)),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
              ),
            ],
          ),
          if (_proxyStatusMsg != null) ...[
            const SizedBox(height: 8),
            Text(
              _proxyStatusMsg!,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isVerifiedMatch ? const Color(0xFF059669) : const Color(0xFFD97706),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSavedPoolCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.divider, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.hub_rounded, color: AppTheme.primary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Active Multi-Broker Static IP Pool (${_proxyItems.isNotEmpty ? _proxyItems.length : _savedPoolIps.length} Unique IPs)',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _cleaningPool ? null : _cleanupPoolDuplicates,
                icon: _cleaningPool
                    ? const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.cleaning_services_rounded, size: 14),
                label: Text(_cleaningPool ? 'Cleaning...' : 'Clean Duplicates'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.primary,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  visualDensity: VisualDensity.compact,
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                onPressed: _loadSavedPool,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                tooltip: 'Refresh Pool',
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Rule: Each IP supports 1 account per broker (1 AngelOne + 1 Motilal + 1 ProfitMart + 1 Zerodha + 1 Upstox). Same broker accounts never share an IP.',
            style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 12),
          if (_loadingPool)
            const LinearProgressIndicator(minHeight: 2)
          else if (_proxyItems.isEmpty && _savedPoolIps.isEmpty)
            const Text(
              'No pool IPs saved yet. Add 1 or more static IPs below.',
              style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
            )
          else if (_proxyItems.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: List.generate(_proxyItems.length, (i) {
                final item = _proxyItems[i];
                final ip = (item['ipAddress'] ?? '').toString().trim();
                final port = item['proxyPort']?.toString().trim() ?? '';
                final user = item['proxyUsername']?.toString().trim() ?? '';
                final exitIp = item['verifiedExitIp']?.toString().trim() ?? '';
                final idVal = item['id'];
                final entryLabel = port.isNotEmpty
                    ? (user.isNotEmpty ? '$ip:$port ($user)' : '$ip:$port')
                    : ip;
                final chipText = (exitIp.isNotEmpty && exitIp != ip)
                    ? '#${i + 1} · $entryLabel → Exit: $exitIp'
                    : '#${i + 1} · $entryLabel';
                final deleteKey = idVal != null
                    ? 'id:$idVal'
                    : (exitIp.isNotEmpty ? exitIp : ip);
                return Chip(
                  backgroundColor: AppTheme.primaryLight,
                  label: Text(
                    chipText,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      fontFamily: 'monospace',
                      color: AppTheme.primary,
                    ),
                  ),
                  deleteIcon: const Icon(Icons.close_rounded, size: 16),
                  onDeleted: () => _deleteSavedIp(deleteKey),
                );
              }),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: List.generate(_savedPoolIps.length, (i) {
                final ip = _savedPoolIps[i];
                final cleanKey = ip.split(':').first.trim();
                final meta = _proxyMetaByIp[cleanKey];
                final exitIp = meta?['verifiedExitIp']?.toString().trim() ?? '';
                final chipText = (exitIp.isNotEmpty && exitIp != cleanKey)
                    ? '#${i + 1} · $ip → Exit: $exitIp'
                    : '#${i + 1} · $ip';
                return Chip(
                  backgroundColor: AppTheme.primaryLight,
                  label: Text(
                    chipText,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      fontFamily: 'monospace',
                      color: AppTheme.primary,
                    ),
                  ),
                  deleteIcon: const Icon(Icons.close_rounded, size: 16),
                  onDeleted: () => _deleteSavedIp(ip),
                );
              }),
            ),
        ],
      ),
    );
  }

  Widget _buildBrokerAllocationsCard() {
    const trackedBrokers = ['ANGELONE', 'PROFITMART', 'MOTILAL', 'ZERODHA', 'UPSTOX'];
    final Map<String, Map<String, String>> matrix = {};
    final List<String> orderedIps = [];

    void ensureIp(String ip) {
      final clean = ip.split(':').first.trim();
      if (clean.isEmpty) return;
      if (!matrix.containsKey(clean)) {
        matrix[clean] = {};
        orderedIps.add(clean);
      }
    }

    for (final item in _proxyItems) {
      final exit = (item['verifiedExitIp'] ?? item['whitelistIp'] ?? item['ipAddress'] ?? '').toString().trim();
      ensureIp(exit);
    }
    for (final d in _reportDetails) {
      ensureIp(d.ipAddress);
      final clean = d.ipAddress.split(':').first.trim();
      for (final acc in d.accounts) {
        final b = (acc.brokerType ?? '').toUpperCase();
        final cid = acc.clientId ?? '';
        if (b.isNotEmpty && cid.isNotEmpty) {
          matrix[clean]![b] = matrix[clean]![b] == null ? cid : '${matrix[clean]![b]}, $cid';
        }
      }
    }
    for (final a in _brokerAllocations) {
      final exitIp = (a['verifiedExitIp'] ?? a['proxyIp'] ?? '').toString().trim();
      ensureIp(exitIp);
      final clean = exitIp.split(':').first.trim();
      final b = (a['brokerType'] ?? '').toString().toUpperCase();
      final cid = (a['clientId'] ?? a['connectionKey'] ?? '').toString();
      if (clean.isNotEmpty && b.isNotEmpty && cid.isNotEmpty) {
        matrix[clean]!.putIfAbsent(b, () => cid);
      }
    }
    if (orderedIps.isNotEmpty && !orderedIps.contains(_assignIp)) {
      _assignIp = orderedIps.first;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.divider, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.grid_view_rounded, color: AppTheme.primary, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Per-IP Multi-Broker Slot Arrangement (1 Account per Broker per IP)',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
                ),
              ),
              IconButton(
                onPressed: _loadSavedPool,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                tooltip: 'Refresh Arrangement',
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (orderedIps.isEmpty)
            const Text(
              'No pool IPs loaded yet.',
              style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowHeight: 36,
                dataRowMinHeight: 40,
                dataRowMaxHeight: 48,
                columnSpacing: 16,
                columns: [
                  const DataColumn(label: Text('Static IP', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700))),
                  ...trackedBrokers.map((b) => DataColumn(
                    label: Text(b, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                  )),
                ],
                rows: orderedIps.map((ip) {
                  final isServer = ip == '200.97.177.140';
                  final slots = matrix[ip] ?? {};
                  return DataRow(cells: [
                    DataCell(Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(ip, style: const TextStyle(fontSize: 12, fontFamily: 'monospace', fontWeight: FontWeight.w700)),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: isServer ? const Color(0xFFDBEAFE) : const Color(0xFFECFDF5),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            isServer ? 'SERVER' : 'PROXY',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              color: isServer ? const Color(0xFF1D4ED8) : const Color(0xFF047857),
                            ),
                          ),
                        ),
                      ],
                    )),
                    ...trackedBrokers.map((b) {
                      final cid = slots[b];
                      final used = cid != null && cid.isNotEmpty;
                      return DataCell(Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: used ? const Color(0xFFD1FAE5) : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          used ? cid : 'Free',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: used ? FontWeight.w700 : FontWeight.w500,
                            fontFamily: used ? 'monospace' : null,
                            color: used ? const Color(0xFF065F46) : const Color(0xFF64748B),
                          ),
                        ),
                      ));
                    }),
                  ]);
                }).toList(),
              ),
            ),
          const Divider(height: 24),
          const Text(
            'Quick Assign Specific IP to Client ID',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 170,
                child: TextField(
                  controller: _assignClientCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Client ID (e.g. rojs1201)',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              SizedBox(
                width: 145,
                child: DropdownButtonFormField<String>(
                  value: _assignBroker,
                  isDense: true,
                  decoration: const InputDecoration(
                    labelText: 'Broker',
                    border: OutlineInputBorder(),
                  ),
                  items: const ['ANGELONE', 'PROFITMART', 'MOTILAL', 'ZERODHA', 'UPSTOX', 'FYERS', 'DHAN']
                      .map((b) => DropdownMenuItem(value: b, child: Text(b, style: const TextStyle(fontSize: 12))))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _assignBroker = v);
                  },
                ),
              ),
              SizedBox(
                width: 185,
                child: DropdownButtonFormField<String>(
                  value: (orderedIps.contains(_assignIp) ? _assignIp : (orderedIps.isNotEmpty ? orderedIps.first : null)),
                  isDense: true,
                  decoration: const InputDecoration(
                    labelText: 'Target IP',
                    border: OutlineInputBorder(),
                  ),
                  items: (orderedIps.isNotEmpty ? orderedIps : ['200.97.177.140'])
                      .map((ip) => DropdownMenuItem(value: ip, child: Text(ip, style: const TextStyle(fontSize: 12, fontFamily: 'monospace'))))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _assignIp = v);
                  },
                ),
              ),
              ElevatedButton.icon(
                onPressed: _assigningIp ? null : _assignManualIpToClient,
                icon: _assigningIp
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.link_rounded, size: 16),
                label: Text(_assigningIp ? 'Assigning...' : 'Assign IP'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: AppTheme.primaryLight,
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(
            Icons.save_rounded,
            color: AppTheme.primary,
            size: 22,
          ),
        ),
        const SizedBox(width: 14),
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Save IP Addresses',
              style: TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.6,
              ),
            ),
            SizedBox(height: 2),
            Text(
              'Paste Proxy-Seller IPs (ip:port:user:pass) — backend auto-detects the Exit IP and shows ONLY that single IP to clients.',
              style: TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildIpFieldsCard(IpState state) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.divider, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  RichText(
                    text: TextSpan(
                      children: [
                        const TextSpan(
                          text: 'IP Addresses ',
                          style: TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        TextSpan(
                          text: '(${_controllers.length})',
                          style: const TextStyle(
                            color: AppTheme.primary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap: _addField,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryLight,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color: AppTheme.primary.withOpacity(0.2),
                            width: 1),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.add_rounded,
                              color: AppTheme.primary, size: 16),
                          SizedBox(width: 4),
                          Text(
                            'Add IP',
                            style: TextStyle(
                              color: AppTheme.primary,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F9FF),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFBAE6FD)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.playlist_add_check_rounded, size: 18, color: Color(0xFF0369A1)),
                        const SizedBox(width: 6),
                        const Expanded(
                          child: Text(
                            'Bulk Paste 1 to 100+ Proxy-Seller Lines (One Click)',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF0C4A6E)),
                          ),
                        ),
                        if (_parseBulkLines(_bulkPasteCtrl.text).isNotEmpty)
                          TextButton.icon(
                            onPressed: _applyBulkToFields,
                            icon: const Icon(Icons.splitscreen_rounded, size: 15),
                            label: Text('Split (${_parseBulkLines(_bulkPasteCtrl.text).length})'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Copy all IPs from Proxy-Seller (IP:PORT:USER:PASS), paste below, and click Save once. Backend probes every Exit IP automatically and assigns #1, #2... to clients automatically.',
                      style: TextStyle(fontSize: 11, color: Color(0xFF0369A1)),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _bulkPasteCtrl,
                      minLines: 3,
                      maxLines: 7,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(fontSize: 12, fontFamily: 'monospace', color: AppTheme.textPrimary),
                      decoration: InputDecoration(
                        hintText:
                            '62.93.164.201:50101:user1:pass1\n62.93.164.202:50101:user2:pass2\n... (paste 10 or 100 lines at once)',
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.all(12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            AnimatedSize(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                itemCount: _controllers.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) => _buildIpField(index),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIpField(int index) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 10 * (1 - value)),
          child: child,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 50,
            alignment: Alignment.center,
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: AppTheme.primaryLight,
                borderRadius: BorderRadius.circular(6),
              ),
              alignment: Alignment.center,
              child: Text(
                '${index + 1}',
                style: const TextStyle(
                  color: AppTheme.primary,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextFormField(
              key: _fieldKeys[index],
              controller: _controllers[index],
              validator: _validateIp,
              style: const TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 15,
                fontFamily: 'SF Mono',
                letterSpacing: 0.3,
              ),
              decoration: InputDecoration(
                hintText: '0.0.0.0:8082',
                prefixIcon: const Icon(
                  Icons.dns_rounded,
                  color: AppTheme.textTertiary,
                  size: 18,
                ),
                suffixIcon: _controllers[index].text.isNotEmpty
                    ? IconButton(
                  icon: const Icon(Icons.clear_rounded, size: 16),
                  color: AppTheme.textTertiary,
                  onPressed: () {
                    setState(() => _controllers[index].clear());
                  },
                )
                    : null,
              ),
              onChanged: (_) => setState(() {}),
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.next,
            ),
          ),
          if (_controllers.length > 1) ...[
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () => _removeField(index),
              child: Container(
                width: 42,
                height: 50,
                alignment: Alignment.center,
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: AppTheme.errorLight,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.remove_rounded,
                    color: AppTheme.error,
                    size: 16,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSaveButton(IpState state) {
    final bulkCount = _parseBulkLines(_bulkPasteCtrl.text).length;
    final fieldCount = _controllers.where((c) => c.text.trim().isNotEmpty).length;
    final totalCount = bulkCount > 0 ? (bulkCount + fieldCount) : _controllers.length;
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: ElevatedButton(
        onPressed: state.isSaving ? null : _save,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppTheme.primary,
          disabledBackgroundColor: AppTheme.primary.withOpacity(0.4),
          elevation: 0,
          shadowColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: state.isSaving
              ? const SizedBox(
            key: ValueKey('loading'),
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          )
              : Row(
            key: const ValueKey('label'),
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.cloud_upload_rounded,
                  size: 20, color: Colors.white),
              const SizedBox(width: 8),
              Text(
                'Save $totalCount IP${totalCount > 1 ? 's' : ''}',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                  letterSpacing: -0.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showResultSheet(BuildContext context, IpState state) {
    final r = state.saveResponse!;
    final hasNew = r.data.isNotEmpty;
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AppTheme.divider,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 24),
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: AppTheme.successLight,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_rounded,
                color: AppTheme.success,
                size: 32,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              r.message,
              style: const TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
              textAlign: TextAlign.center,
            ),
            if (hasNew) ...[
              const SizedBox(height: 20),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Newly saved IPs:',
                  style: TextStyle(
                      color: AppTheme.textSecondary, fontSize: 13),
                ),
              ),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: r.data.map((ip) => _ipChip(ip)).toList(),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(context);
                  context.read<IpBloc>().add(ClearSaveStateEvent());
                },
                child: const Text('Done'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _ipChip(String ip) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.surfaceCard,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.divider, width: 1),
      ),
      child: Row(
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: AppTheme.success,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          Text(
            ip,
            style: const TextStyle(
              color: AppTheme.textPrimary,
              fontSize: 14,
              fontFamily: 'SF Mono',
            ),
          ),
        ],
      ),
    );
  }

  void _showErrorSnackbar(BuildContext context, String error) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppTheme.error,
        behavior: SnackBarBehavior.floating,
        shape:
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Row(
          children: [
            const Icon(Icons.error_rounded, color: Colors.white, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(error,
                  style: const TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }
}