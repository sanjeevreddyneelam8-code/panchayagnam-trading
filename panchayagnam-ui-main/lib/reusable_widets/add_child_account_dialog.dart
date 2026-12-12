import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../bloc/add_demat_account/add_demat_bloc.dart';
import '../constants/api_url_constants.dart';
import '../constants/colors.dart';
import '../service/copy_trading_engine.dart';
import '../service/ip_service.dart';
import '../service/service_class.dart';
import '../service/wallet_service.dart';
import '../service/subscription_service.dart';
import 'subscription_management_dialog.dart';
import 'wallet_recharge_dialog.dart';

enum AccountDialogAction { add, update }

// ── IP Validation State ────────────────────────────────────────────────────────
enum IpValidationStatus {
  idle,
  loading,
  valid,
  invalid,
  notFound,
  alreadyAssigned,
}

class AddChildAccountDialog extends StatefulWidget {
  Function callBack;
  final List<dynamic> nonAdminAccounts;
  final AccountDialogAction actionType;
  final Map<String, dynamic>? existingAccount;
  final void Function(String broker, String clientId)? onOAuthRequired;

  AddChildAccountDialog({
    super.key,
    required this.nonAdminAccounts,
    required this.callBack,
    this.actionType = AccountDialogAction.add,
    this.existingAccount,
    this.onOAuthRequired,
  });

  @override
  State<AddChildAccountDialog> createState() => _AddChildAccountDialogState();
}

class _AddChildAccountDialogState extends State<AddChildAccountDialog>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();

  // ── Common controllers ─────────────────────────────────────────────────────
  final _pseudoNameController = TextEditingController();
  final _loginIdController = TextEditingController();
  final _mpinController = TextEditingController();
  final _apiKeyController = TextEditingController();

  // ── Phone Number ───────────────────────────────────────────────────────────
  final _phoneNumberController = TextEditingController();

  // ── AngelOne-specific ──────────────────────────────────────────────────────
  final _totpKeyAngelController = TextEditingController();

  // ── Motilal-specific ───────────────────────────────────────────────────────
  final _totpKeyMotilalController = TextEditingController();
  final _apiSecretKeyController = TextEditingController();

  // ── Dhan-specific ─────────────────────────────────────────────────────────
  final _totpKeyDhanController = TextEditingController();

  // ── Profit Mart-specific ───────────────────────────────────────────────────
  final _totpKeyProfitMartController = TextEditingController();

  // ── Good Well-specific ────────────────────────────────────────────────────
  final _totpKeyGoodWellController = TextEditingController();

  // ── IP Address ─────────────────────────────────────────────────────────────
  final _ipController = TextEditingController();
  IpValidationStatus _ipStatus = IpValidationStatus.idle;
  String _ipStatusMessage = '';
  int? _validatedPort;
  bool _connectWithIp = true;
  int? _ipPoolIndex;
  int? _ipPoolSize;
  int _ipFetchSeq = 0;

  // ── DOB — manual text input + picker ──────────────────────────────────────
  final _dobTextController = TextEditingController();
  DateTime? _selectedDob;
  bool _dobError = false;
  String _dobErrMsg = 'Please enter or select Date of Birth';

  // ── Visibility toggles ─────────────────────────────────────────────────────
  bool _showMpin = false;
  bool _showTotpAngel = false;
  bool _showApiKey = false;
  bool _showTotpMotilal = false;
  bool _showApiSecretKey = false;
  bool _showTotpDhan = false;
  bool _showTotpProfitMart = false;
  bool _showApiKeyProfitMart = false;
  bool _showTotpGoodWell = false;
  bool _showApiKeyGoodWell = false;

  bool _useLoginAsNickname = false;
  String? _selectedBroker;

  // ── Own Account ────────────────────────────────────────────────────────────
  bool? _ownAccount;
  bool _ownAccountError = false;

  int? _recordId;
  bool _showReviewScreen = false;

  // ── Animation ──────────────────────────────────────────────────────────────
  late AnimationController _animController;
  late Animation<double> _fadeAnim;

  bool get _isUpdate => widget.actionType == AccountDialogAction.update;
  bool get _isMotilal => _selectedBroker == 'Motilal Oswal';
  bool get _isDhan => _selectedBroker == 'Dhan';
  bool get _isProfitMart => _selectedBroker == 'Profit Mart';
  bool get _isGoodWell => _selectedBroker == 'Good Well';
  bool get _isUpstox => _selectedBroker == 'Upstox';
  bool get _isGroww => _selectedBroker == 'Groww';
  bool get _isZerodha => _selectedBroker == 'Zerodha';
  bool get _isUnsupportedBroker => false;

  static const Map<String, List<String>> _brokerCatalog = {
    'Angel One': ['ANGELONE', 'SMART_API'],
    'Zerodha': ['ZERODHA', 'KITE_CONNECT_API'],
    'Dhan': ['DHAN', 'DHAN_API'],
    'Upstox': ['UPSTOX', 'UPSTOX_V2_API'],
    'Fyers': ['FYERS', 'FYERS_API_V3'],
    'Motilal Oswal': ['MOTILAL', 'MOTILAL_API'],
    'Kotak Neo': ['KOTAKNEO', 'KOTAK_NEO_API'],
    'Alice Blue': ['ALICEBLUE', 'ALICE_ANT_API'],
    'Groww': ['GROWW', 'GROWW_OPEN_API'],
    'Profit Mart': ['PROFITMART', 'PROFITMART_API'],
    'Good Well': ['GOODWILL', 'GOODWILL_API'],
    '5Paisa': ['FIVEPAISA', '5PAISA_XSTREAM_API'],
    'ICICI Direct': ['ICICIDIRECT', 'BREEZE_API'],
    'HDFC Sky': ['HDFCSKY', 'HDFC_SKY_API'],
    'Axis Direct': ['AXISDIRECT', 'AXIS_OPEN_API'],
    'SBI Securities': ['SBISEC', 'SBI_SMART_API'],
    'Sharekhan': ['SHAREKHAN', 'SHAREKHAN_ESP_API'],
    'IIFL Securities': ['IIFL', 'IIFL_BLAZE_API'],
    'Paytm Money': ['PAYTMMONEY', 'PAYTM_OPEN_API'],
    'Shoonya (Finvasia)': ['SHOONYA', 'SHOONYA_NORD_API'],
    'Flattrade': ['FLATTRADE', 'PI_FLATTRADE_API'],
    'Nuvama': ['NUVAMA', 'NUVAMA_WEALTHTECH_API'],
    'Anand Rathi': ['ANANDRATHI', 'TRADE_XPRESS_API'],
    'Choice Broking': ['CHOICE', 'JIFY_PRO_API'],
    'Samco': ['SAMCO', 'SAMCO_STOCKNOTE_API'],
    'Espresso': ['ESPRESSO', 'ESPRESSO_FAST_API'],
    'Firstock': ['FIRSTOCK', 'FIRSTOCK_CONNECT_API'],
    'Tradejini': ['TRADEJINI', 'CUBEPLUS_API'],
    'Jainam': ['JAINAM', 'DUCK_PRO_API'],
    'MasterTrust': ['MASTERTRUST', 'MASTERSWIFT_API'],
    'SMC Global': ['SMCGLOBAL', 'SMC_ACE_API'],
    'Bajaj Broking': ['BAJAJ', 'BAJAJ_CONNECT_API'],
    'RMoney': ['RMONEY', 'QUICKSO_API'],
    'Aditya Birla Money': ['ADITYABIRLA', 'ABC_TRADE_API'],
    'Stoxkart': ['STOXKART', 'STOXKART_PRO_API'],
  };

  static const Set<String> _customFieldBrokers = {
    'Angel One',
    'Motilal Oswal',
    'Dhan',
    'Profit Mart',
    'Good Well',
    'Zerodha',
    'Upstox',
  };

  // ── IP validation ──────────────────────────────────────────────────────────
  String _brokerApiKey(String? broker) {
    if (broker == null) return '';
    if (broker == 'Goodwill') return 'GOODWILL';
    return _brokerCatalog[broker]?[0] ?? broker.toUpperCase().replaceAll(' ', '');
  }

  String _brokerPlatformCode(String? broker) {
    if (broker == null) return '';
    return _brokerCatalog[broker]?[1] ?? '${_brokerApiKey(broker)}_API';
  }

  Future<void> _validateIp() async {
    final ip = _ipController.text.trim();
    if (ip.isEmpty) {
      setState(() {
        _ipStatus = IpValidationStatus.invalid;
        _ipStatusMessage = 'Please enter an IP address';
      });
      return;
    }
    if (_selectedBroker == null) {
      setState(() {
        _ipStatus = IpValidationStatus.invalid;
        _ipStatusMessage = 'Please select a broker first';
      });
      return;
    }

    setState(() {
      _ipStatus = IpValidationStatus.loading;
      _ipStatusMessage = '';
    });

    try {
      final service = ServiceClass();
      final result = await service.validateIpAddress(
        ipAddress: ip,
        brokerType: _brokerApiKey(_selectedBroker),
      );

      if (result['status'] == "SUCCESS") {
        // Parse the nested data string
        final dataRaw = result['data'];
        Map<String, dynamic>? dataMap;
        if (dataRaw is String) {
          try {
            dataMap = jsonDecode(dataRaw) as Map<String, dynamic>;
          } catch (_) {}
        } else if (dataRaw is Map) {
          dataMap = Map<String, dynamic>.from(dataRaw);
        }

        setState(() {
          _ipStatus = IpValidationStatus.valid;
          _validatedPort = dataMap?['portNo'] as int?;
          _ipStatusMessage =
              dataMap?['message'] as String? ?? 'IP is valid and available';
        });
      } else {
        final status = result['status'] as int? ?? 0;
        final msgRaw = result['message'] as String? ?? '';

        // Try to parse inner JSON message for ALREADY_ASSIGNED case
        String displayMsg = msgRaw;
        try {
          final inner = jsonDecode(msgRaw) as Map<String, dynamic>;
          displayMsg = inner['message'] as String? ?? msgRaw;
        } catch (_) {}

        setState(() {
          _validatedPort = null;
          if (status == 404) {
            _ipStatus = IpValidationStatus.notFound;
            _ipStatusMessage = msgRaw;
          } else if (status == 409) {
            _ipStatus = IpValidationStatus.alreadyAssigned;
            _ipStatusMessage = displayMsg;
          } else {
            _ipStatus = IpValidationStatus.invalid;
            _ipStatusMessage = displayMsg;
          }
        });
      }
    } catch (e) {
      setState(() {
        _ipStatus = IpValidationStatus.invalid;
        _ipStatusMessage = 'Validation failed. Please try again.';
        _validatedPort = null;
      });
    }
  }

  // ── Lifecycle ──────────────────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _fadeAnim = CurvedAnimation(parent: _animController, curve: Curves.easeOut);
    _animController.forward();

    if (_isUpdate && widget.existingAccount != null) {
      _prefillFromExisting(widget.existingAccount!);
    } else if (_selectedBroker != null) {
      _refreshAutoAllocatedIpForBroker(_selectedBroker!);
    } else {
      _ipController.clear();
      _ipStatus = IpValidationStatus.idle;
      _ipStatusMessage = WalletService.instance.canAddDematAccount()
          ? 'Select a broker above to view your assigned non-repeated Static IP.'
          : 'Wallet balance is less (₹${WalletService.instance.balance.toStringAsFixed(0)} / ₹500 min required). Add ₹500 to unlock Static IP.';
    }
  }

  Future<void> _refreshAutoAllocatedIpForBroker(String brokerDisplay) async {
    final fetchToken = ++_ipFetchSeq;
    final brokerApi = _brokerApiKey(brokerDisplay);
    final hasWalletForIp = WalletService.instance.canAddDematAccount();
    if (!hasWalletForIp) {
      if (!mounted || fetchToken != _ipFetchSeq) return;
      setState(() {
        _ipController.clear();
        _ipStatus = IpValidationStatus.idle;
        _ipStatusMessage =
            'Wallet balance is less (₹${WalletService.instance.balance.toStringAsFixed(0)} / ₹500 min required). Add ₹500 to view your Static IP.';
      });
      return;
    }
    final info = await IpRepository().fetchNextIpForBroker(brokerApi);
    if (!mounted || fetchToken != _ipFetchSeq) return;
    setState(() {
      if (!_connectWithIp) {
        _ipController.text = 'WITHOUT_IP';
        _ipStatus = IpValidationStatus.valid;
        _ipStatusMessage = 'Connecting without Static IP (direct broker route).';
        return;
      }
      final stillHasWallet = WalletService.instance.canAddDematAccount();
      final poolIdx = (info?['poolIndex'] as num?)?.toInt() ?? 1;
      final poolSize = (info?['poolSize'] as num?)?.toInt() ?? 1;
      _ipPoolIndex = poolIdx;
      _ipPoolSize = poolSize;
      _validatedPort = (info?['portNo'] as num?)?.toInt() ?? 8082;

      if (!stillHasWallet || info?['protected'] == true || info?['insufficientWallet'] == true) {
        _ipController.clear();
        _ipStatus = IpValidationStatus.idle;
        _ipStatusMessage =
            'Wallet balance is less (₹${WalletService.instance.balance.toStringAsFixed(0)} / ₹500 min required). Add ₹500 to unlock Static IP.';
      } else if (info?['exhausted'] == true) {
        _ipController.clear();
        _ipStatus = IpValidationStatus.alreadyAssigned;
        _ipStatusMessage = (info?['message']?.toString().trim().isNotEmpty == true)
            ? info!['message'].toString()
            : 'All pool IPs for $brokerApi are already assigned (no repeat allowed). Add a new IP in IP Manager.';
      } else if (info != null && (info['ipAddress']?.toString().trim().isNotEmpty == true)) {
        final nextIp = info['ipAddress'].toString().trim();
        final whitelistIp = (info['whitelistIp'] ?? info['verifiedExitIp'] ?? nextIp).toString().trim();
        final effectiveIp = whitelistIp.isNotEmpty ? whitelistIp : nextIp;
        _ipController.text = effectiveIp;
        _ipStatus = IpValidationStatus.valid;
        _ipStatusMessage =
            'Static IP #$poolIdx of $poolSize ($effectiveIp) for $brokerApi — non-repeated IP ready, paste ONLY $effectiveIp in your broker portal';
      } else {
        _ipController.clear();
        _ipStatus = IpValidationStatus.idle;
        _ipStatusMessage =
            'Unable to preview next Static IP for $brokerApi right now. Please tap Validate or retry.';
      }
    });
  }

  void _prefillFromExisting(Map<String, dynamic> data) {
    _recordId = data['id'];

    final brokerRaw = (data['broker'] ?? '').toString().toUpperCase();
    if (brokerRaw == 'ANGELONE') {
      _selectedBroker = 'Angel One';
    } else if (brokerRaw == 'MOTILAL') {
      _selectedBroker = 'Motilal Oswal';
    } else if (brokerRaw == 'DHAN') {
      _selectedBroker = 'Dhan';
    } else if (brokerRaw == 'PROFITMART') {
      _selectedBroker = 'Profit Mart';
    } else if (brokerRaw == 'GOODWILL' || brokerRaw == 'GOODWELL' || brokerRaw == 'GOOD WELL') {
      _selectedBroker = 'Good Well';
    } else if (brokerRaw == 'ZERODHA') {
      _selectedBroker = 'Zerodha';
    } else if (brokerRaw == 'UPSTOX') {
      _selectedBroker = 'Upstox';
    } else {
      for (final entry in _brokerCatalog.entries) {
        if (entry.value[0] == brokerRaw) {
          _selectedBroker = entry.key;
          break;
        }
      }
    }

    _loginIdController.text = data['clientId'] ?? '';
    _pseudoNameController.text = data['nickName'] ?? '';
    _mpinController.text = data['mpin'] ?? '';
    _apiKeyController.text = data['apiKey'] ?? '';
    _dobTextController.text = data['dob'] ?? '';

    // Pre-fill phone number (ignore masked **** strings so update preserves stored secret)
    final rawMobile = (data['mobileNumber'] ?? '').toString();
    _phoneNumberController.text = rawMobile.startsWith('****') ? '' : rawMobile;

    _totpKeyAngelController.text =
        data['totpKey'] ?? data['totpReferenceKey'] ?? '';
    _totpKeyMotilalController.text =
        data['totpKey'] ?? data['totpReferenceKey'] ?? '';
    _totpKeyDhanController.text =
        data['totpKey'] ?? data['totpReferenceKey'] ?? '';
    _totpKeyProfitMartController.text =
        data['totpKey'] ?? data['totpReferenceKey'] ?? '';
    _totpKeyGoodWellController.text =
        data['totpKey'] ?? data['totpReferenceKey'] ?? '';
    final existingApiSec = data['apiSecretKey']?.toString() ?? '';
    final existingApiKey = data['apiKey']?.toString() ?? '';
    final cleanApiSec = existingApiSec.startsWith('****') ? '' : existingApiSec;
    final cleanApiKey = existingApiKey.startsWith('****') ? '' : existingApiKey;
    if (cleanApiKey.isEmpty && existingApiKey.startsWith('****')) {
      _apiKeyController.text = '';
    }
    _apiSecretKeyController.text = cleanApiSec.isNotEmpty
        ? cleanApiSec
        : (brokerRaw == 'PROFITMART' ? cleanApiKey : '');

    // Pre-fill IP if present
    _ipController.text = data['ip'] ?? '';
    if (_ipController.text.isNotEmpty) {
      _ipStatus = IpValidationStatus.valid;
      _ipStatusMessage = 'Previously validated IP address';
      _validatedPort = data['portNo'] as int?;
    }

    if (data['ownAccount'] != null) {
      _ownAccount = data['ownAccount'] as bool;
    }

    final dobStr = data['dob'] as String?;
    if (dobStr != null && dobStr.isNotEmpty) {
      final parts = dobStr.split('-');
      if (parts.length == 3) {
        _selectedDob = DateTime(
          int.tryParse(parts[0]) ?? 1990,
          int.tryParse(parts[1]) ?? 1,
          int.tryParse(parts[2]) ?? 1,
        );
        _dobTextController.text = _formatDob(_selectedDob!);
      }
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    _pseudoNameController.dispose();
    _loginIdController.dispose();
    _mpinController.dispose();
    _apiKeyController.dispose();
    _totpKeyAngelController.dispose();
    _totpKeyMotilalController.dispose();
    _apiSecretKeyController.dispose();
    _totpKeyDhanController.dispose();
    _totpKeyProfitMartController.dispose();
    _totpKeyGoodWellController.dispose();
    _dobTextController.dispose();
    _ipController.dispose();
    _phoneNumberController.dispose();
    super.dispose();
  }

  // ── Helpers ────────────────────────────────────────────────────────────────
  void _onBrokerChanged(String? value) {
    setState(() {
      _selectedBroker = value;
      _loginIdController.clear();
      _phoneNumberController.clear();
      _mpinController.clear();
      _apiKeyController.clear();
      _totpKeyAngelController.clear();
      _totpKeyMotilalController.clear();
      _totpKeyDhanController.clear();
      _totpKeyProfitMartController.clear();
      _totpKeyGoodWellController.clear();
      _apiSecretKeyController.clear();
      _dobTextController.clear();
      _selectedDob = null;
      _dobError = false;
      _dobErrMsg = 'Please enter or select Date of Birth';
      _pseudoNameController.clear();
      _useLoginAsNickname = !_isUpdate;
      _ownAccount = null;
      _ownAccountError = false;
      _ipController.clear();
      _ipStatus = IpValidationStatus.loading;
      _ipStatusMessage = 'Checking next non-repeated pool IP for ${value ?? 'broker'}...';
      _validatedPort = 8082;
      _showMpin = _showTotpAngel = _showApiKey = false;
      _showTotpMotilal = _showApiSecretKey = _showTotpDhan = false;
      _showTotpProfitMart = _showApiKeyProfitMart = false;
      _showTotpGoodWell = _showApiKeyGoodWell = false;
    });
    if (value != null && !_isUpdate) {
      _refreshAutoAllocatedIpForBroker(value);
    }
  }

  String _formatDob(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  String _dobForApi(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  DateTime? _parseDobText(String text) {
    final trimmed = text.trim();
    if (trimmed.length != 10) return null;
    final parts = trimmed.split('/');
    if (parts.length != 3) return null;
    final day = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final year = int.tryParse(parts[2]);
    if (day == null || month == null || year == null) return null;
    if (month < 1 || month > 12) return null;
    if (day < 1 || day > 31) return null;
    if (year < 1900 || year > DateTime.now().year - 18) return null;
    try {
      final dt = DateTime(year, month, day);
      if (dt.day != day || dt.month != month) return null;
      return dt;
    } catch (_) {
      return null;
    }
  }

  void _onDobTextChanged(String value) {
    final parsed = _parseDobText(value);
    setState(() {
      _selectedDob = parsed;
      if (parsed != null) _dobError = false;
    });
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDob ?? DateTime(1990, 1, 1),
      firstDate: DateTime(1900),
      lastDate: DateTime(now.year - 18, now.month, now.day),
      helpText: 'Select Date of Birth',
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: ColorScheme.light(
            primary: AppColors.primaryBlue,
            onPrimary: Colors.white,
            surface: Colors.white,
            onSurface: const Color(0xFF111827),
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        _selectedDob = picked;
        _dobTextController.text = _formatDob(picked);
        _dobError = false;
      });
    }
  }

  bool _validateDob() {
    if (!_isMotilal) return true;
    final text = _dobTextController.text.trim();
    if (text.isEmpty) {
      _dobError = true;
      _dobErrMsg = 'Please enter or select Date of Birth';
      return false;
    }
    final parsed = _parseDobText(text);
    if (parsed == null) {
      _dobError = true;
      _dobErrMsg = 'Invalid date. Use dd/MM/yyyy (must be 18+ years ago)';
      return false;
    }
    _selectedDob = parsed;
    _dobError = false;
    return true;
  }

  bool _validateIpField() {
    if (!_connectWithIp) {
      _ipController.text = 'WITHOUT_IP';
      return true;
    }
    if (!WalletService.instance.canAddDematAccount()) {
      _ipController.text = 'AUTO';
      return true;
    }
    final raw = _ipController.text.trim();
    if (raw.isEmpty && _ipStatus == IpValidationStatus.alreadyAssigned) {
      return false;
    }
    if (raw.isEmpty) {
      _ipController.text = 'AUTO';
      setState(() {
        _ipStatus = IpValidationStatus.valid;
        _ipStatusMessage = 'Auto Static IP will be assigned from server pool';
      });
      return true;
    }
    if (raw.toUpperCase() == 'AUTO' || raw.toUpperCase() == 'WITHOUT_IP') {
      return true;
    }
    final ipOnly = raw.split(':').first.trim();
    final isIpv4 = RegExp(r'^((25[0-5]|(2[0-4]|1\d|[1-9]|)\d)\.?){4}$').hasMatch(ipOnly);
    if (_ipStatus != IpValidationStatus.valid && isIpv4) {
      setState(() {
        _ipStatus = IpValidationStatus.valid;
        _ipStatusMessage = 'Server Static IP verified';
      });
      return true;
    }
    if (_ipStatus != IpValidationStatus.valid) {
      setState(() {
        _ipStatus = IpValidationStatus.invalid;
        _ipStatusMessage = 'Please enter a valid IPv4 address or clear to use Auto IP';
      });
      return false;
    }
    return true;
  }

  void _showReviewDetails() {
    if (!_isUpdate &&
        !SubscriptionService.instance.canAddDematAccount(existingCountOverride: widget.nonAdminAccounts.length)) {
      if (SubscriptionService.instance.isExpired || SubscriptionService.instance.isTrialActive) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(SubscriptionService.instance.dematBlockReason(existingCountOverride: widget.nonAdminAccounts.length)),
            backgroundColor: const Color(0xFFDC2626),
            behavior: SnackBarBehavior.floating,
          ),
        );
        SubscriptionManagementDialog.show(context);
      } else {
        WalletRechargeDialog.show(
          context,
          requiredAmount: WalletService.costPerDematSlot,
          customMessage:
              'Panchayagnam Wallet Rule: ₹500 wallet balance is required per additional Demat account & Static IP slot beyond 2. Current wallet: ₹${WalletService.instance.balance.toStringAsFixed(2)}.',
          onRechargeSuccess: () {
            if (mounted) setState(() {});
          },
        );
      }
      return;
    }

    final dobOk = _validateDob();
    final ipOk = _validateIpField();

    if (!dobOk || !ipOk) {
      setState(() {});
      _formKey.currentState?.validate();
      return;
    }
    if (_ownAccount == null) {
      setState(() => _ownAccountError = true);
      _formKey.currentState?.validate();
      return;
    }
    if (_formKey.currentState!.validate()) {
      setState(() {
        _showReviewScreen = true;
        _dobError = false;
        _ownAccountError = false;
      });
    }
  }

  // ── Submit methods ─────────────────────────────────────────────────────────
  String? _validateBrokerClientId(String? v) {
    final trimmed = v?.trim() ?? '';
    if (trimmed.isEmpty) return 'Please enter Broker Client ID';
    if (RegExp(r'^PY-\d+$', caseSensitive: false).hasMatch(trimmed) ||
        trimmed.toUpperCase() == 'NONE') {
      return 'Enter your Broker Client Code (e.g. U8610001), not your PY-ID';
    }
    return null;
  }

  void _submitAngelOne(BuildContext context) {
    context.read<AddDematBloc>().add(
      AddDematAccountEvent(
        id: _isUpdate ? _recordId : null,
        clientId: _loginIdController.text.trim(),
        broker: 'ANGELONE',
        mobileNumber: _phoneNumberController.text.trim(),
        apiKey: _apiKeyController.text.trim(),
        mpin: _mpinController.text.trim(),
        password: '',
        totpReferenceKey: _totpKeyAngelController.text.trim(),
        dob: null,
        isAdmin: false,
        childIds: [],
        nickName: _pseudoNameController.text.trim(),
        actionType: _isUpdate ? 'UPDATE' : 'ADD',
        isOwn: _ownAccount == true,
        apiSecretKey: null,
        vendorInfo: null,
        ip: _ipController.text.trim(),
      ),
    );
  }

  void _submitMotilal(BuildContext context) {
    final clientId = _loginIdController.text.trim();
    context.read<AddDematBloc>().add(
      AddDematAccountEvent(
        id: _isUpdate ? _recordId : null,
        clientId: clientId,
        broker: 'MOTILAL',
        mobileNumber: _phoneNumberController.text.trim(),
        apiKey: _apiKeyController.text.trim(),
        mpin: _mpinController.text.trim(),
        password: '',
        totpReferenceKey: _totpKeyMotilalController.text.trim(),
        dob: _selectedDob != null ? _dobForApi(_selectedDob!) : null,
        isAdmin: false,
        childIds: [],
        nickName: _pseudoNameController.text.trim(),
        actionType: _isUpdate ? 'UPDATE' : 'ADD',
        isOwn: _ownAccount == true,
        apiSecretKey: _apiSecretKeyController.text.trim(),
        vendorInfo: clientId,
        ip: _ipController.text.trim(),
      ),
    );
  }

  void _submitDhan(BuildContext context) {
    context.read<AddDematBloc>().add(
      AddDematAccountEvent(
        id: _isUpdate ? _recordId : null,
        clientId: _loginIdController.text.trim(),
        broker: 'DHAN',
        mobileNumber: _phoneNumberController.text.trim(),
        apiKey: '',
        mpin: _mpinController.text.trim(),
        password: '',
        totpReferenceKey: _totpKeyDhanController.text.trim(),
        dob: null,
        isAdmin: false,
        childIds: [],
        nickName: _pseudoNameController.text.trim(),
        actionType: _isUpdate ? 'UPDATE' : 'ADD',
        isOwn: _ownAccount == true,
        apiSecretKey: null,
        vendorInfo: null,
        ip: _ipController.text.trim(),
      ),
    );
  }

  void _submitProfitMart(BuildContext context) {
    final cid = _loginIdController.text.trim();
    final apiSec = _apiSecretKeyController.text.trim();
    final resolvedKey = apiSec.isNotEmpty ? apiSec : _apiKeyController.text.trim();
    context.read<AddDematBloc>().add(
      AddDematAccountEvent(
        id: _isUpdate ? _recordId : null,
        clientId: cid,
        broker: 'PROFITMART',
        mobileNumber: _phoneNumberController.text.trim(),
        apiKey: resolvedKey,
        mpin: _mpinController.text.trim(),
        password: _mpinController.text.trim(),
        totpReferenceKey: _totpKeyProfitMartController.text.trim(),
        dob: null,
        isAdmin: false,
        childIds: [],
        nickName: _pseudoNameController.text.trim(),
        actionType: _isUpdate ? 'UPDATE' : 'ADD',
        isOwn: _ownAccount == true,
        apiSecretKey: resolvedKey.isNotEmpty ? resolvedKey : null,
        vendorInfo: null,
        ip: _ipController.text.trim(),
      ),
    );
  }

  void _submitGoodWell(BuildContext context) {
    context.read<AddDematBloc>().add(
      AddDematAccountEvent(
        id: _isUpdate ? _recordId : null,
        clientId: _loginIdController.text.trim(),
        broker: 'GOODWILL',
        mobileNumber: _phoneNumberController.text.trim(),
        apiKey: _apiKeyController.text.trim(),
        mpin: _mpinController.text.trim(),
        password: _mpinController.text.trim(),
        totpReferenceKey: _totpKeyGoodWellController.text.trim(),
        dob: null,
        isAdmin: false,
        childIds: [],
        nickName: _pseudoNameController.text.trim(),
        actionType: _isUpdate ? 'UPDATE' : 'ADD',
        isOwn: _ownAccount == true,
        apiSecretKey: _apiSecretKeyController.text.trim(),
        vendorInfo: null,
        ip: _ipController.text.trim(),
      ),
    );
  }

  void _submitZerodha(BuildContext context) {
    context.read<AddDematBloc>().add(
      AddDematAccountEvent(
        id: _isUpdate ? _recordId : null,
        clientId: _loginIdController.text.trim(),
        broker: 'ZERODHA',
        mobileNumber: _phoneNumberController.text.trim(),
        apiKey: _apiKeyController.text.trim(),
        mpin: '',
        password: '',
        totpReferenceKey: '',
        dob: null,
        isAdmin: false,
        childIds: [],
        nickName: _pseudoNameController.text.trim(),
        actionType: _isUpdate ? 'UPDATE' : 'ADD',
        isOwn: _ownAccount == true,
        apiSecretKey: _apiSecretKeyController.text.trim(),
        vendorInfo: null,
        ip: _ipController.text.trim(),
      ),
    );
  }

  void _submitUpstox(BuildContext context) {
    context.read<AddDematBloc>().add(
      AddDematAccountEvent(
        id: _isUpdate ? _recordId : null,
        clientId: _loginIdController.text.trim(),
        broker: 'UPSTOX',
        mobileNumber: _phoneNumberController.text.trim(),
        apiKey: _apiKeyController.text.trim(),
        mpin: '',
        password: '',
        totpReferenceKey: '',
        dob: null,
        isAdmin: false,
        childIds: [],
        nickName: _pseudoNameController.text.trim(),
        actionType: _isUpdate ? 'UPDATE' : 'ADD',
        isOwn: _ownAccount == true,
        apiSecretKey: _apiSecretKeyController.text.trim(),
        vendorInfo: null,
        ip: _ipController.text.trim(),
      ),
    );
  }

  void _submitGenericBroker(BuildContext context, String brokerCode) {
    context.read<AddDematBloc>().add(
      AddDematAccountEvent(
        id: _isUpdate ? _recordId : null,
        clientId: _loginIdController.text.trim(),
        broker: brokerCode,
        mobileNumber: _phoneNumberController.text.trim(),
        apiKey: _apiKeyController.text.trim(),
        mpin: _mpinController.text.trim(),
        password: '',
        totpReferenceKey: '',
        dob: null,
        isAdmin: false,
        childIds: [],
        nickName: _pseudoNameController.text.trim(),
        actionType: _isUpdate ? 'UPDATE' : 'ADD',
        isOwn: _ownAccount == true,
        apiSecretKey: _apiSecretKeyController.text.trim(),
        vendorInfo: null,
        ip: _connectWithIp ? _ipController.text.trim() : 'WITHOUT_IP',
      ),
    );
  }

  // ── Build ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => AddDematBloc(),
      child: BlocListener<AddDematBloc, AddDematAccountState>(
        listener: (context, state) {
          if (state is AddDematAccountSuccess) {
            WalletService.instance.syncFromBackend();
            CopyTradingEngine().fetchServerChildAccountsAndBalances();
            final brokerCode = _brokerApiKey(_selectedBroker);
            final brokerLabel = _selectedBroker ?? brokerCode;
            final cid = _loginIdController.text.trim();
            final msgLower = state.message.toLowerCase();
            const oauthBrokers = {
              'PROFITMART',
              'ZERODHA',
              'UPSTOX',
              'FYERS',
              'FLATTRADE',
              'ALICEBLUE',
              'FIVEPAISA',
              'ICICIDIRECT',
              'HDFCSKY',
              'PAYTMMONEY',
            };
            final needsOAuthLaunch = oauthBrokers.contains(brokerCode) &&
                (msgLower.contains('connect') ||
                    msgLower.contains('oauth') ||
                    msgLower.contains('credentials saved') ||
                    !_isUpdate);
            Navigator.pop(context);
            widget.callBack();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  needsOAuthLaunch
                      ? '$brokerLabel ($cid) saved! Complete broker sign-in in the popup window.'
                      : (_isUpdate
                          ? '$brokerLabel ($cid) updated & connected successfully'
                          : '$brokerLabel ($cid) connected successfully'),
                ),
                backgroundColor: Colors.green,
                behavior: SnackBarBehavior.floating,
              ),
            );
            if (needsOAuthLaunch && cid.isNotEmpty) {
              widget.onOAuthRequired?.call(brokerCode, cid);
            }
          } else if (state is AddDematAccountFailure) {
            final cleanErr = state.error
                .replaceFirst(RegExp(r'^Exception:\s*'), '')
                .trim();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(cleanErr.isNotEmpty ? cleanErr : 'Unable to connect broker account. Please verify your details.'),
                backgroundColor: const Color(0xFFDC2626),
                behavior: SnackBarBehavior.floating,
                duration: const Duration(seconds: 6),
              ),
            );
          }
        },
        child: FadeTransition(
          opacity: _fadeAnim,
          child: Dialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            elevation: 0,
            child: Container(
              width: 700,
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.92,
              ),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.12),
                    blurRadius: 40,
                    offset: const Offset(0, 16),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // ── Coloured top bar ──────────────────────────────────
                    _buildDialogHeader(),
                    // ── Scrollable body ───────────────────────────────────
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(28, 24, 28, 28),
                        child: Form(
                          key: _formKey,
                          child: _showReviewScreen
                              ? _buildReviewScreen(context)
                              : _buildFormScreen(context),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Coloured header banner ─────────────────────────────────────────────────
  Widget _buildDialogHeader() {
    final isReview = _showReviewScreen;
    final Color gradStart = _isUpdate
        ? const Color(0xFF047857)
        : const Color(0xFF0F766E);
    final Color gradEnd = _isUpdate
        ? const Color(0xFF10B981)
        : const Color(0xFF14B8A6);

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isReview
              ? [const Color(0xFF1E293B), const Color(0xFF334155)]
              : [gradStart, gradEnd],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              isReview
                  ? Icons.fact_check_outlined
                  : _isUpdate
                  ? Icons.edit_outlined
                  : Icons.person_add_outlined,
              size: 20,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isReview
                      ? (_isUpdate
                      ? 'Review Changes'
                      : 'Review Account Details')
                      : (_isUpdate ? 'Edit Account' : 'Add New Account'),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                Text(
                  isReview
                      ? 'Please verify the details before confirming'
                      : _isUpdate
                      ? 'Update the details below'
                      : 'Link a new trading account to your profile',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.white.withOpacity(0.75),
                  ),
                ),
              ],
            ),
          ),
          InkWell(
            onTap: () => Navigator.pop(context),
            borderRadius: BorderRadius.circular(8),
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.close, size: 17, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormScreen(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!_isUpdate)
          ValueListenableBuilder<double>(
            valueListenable: WalletService.instance.balanceNotifier,
            builder: (context, bal, _) {
              final isOwner = WalletService.instance.isOwnerExempt;
              final slots = WalletService.instance.availableDematSlots;
              final hasCredit = WalletService.instance.canAddDematAccount();
              return Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: isOwner
                      ? const Color(0xFFFFFBEB)
                      : (hasCredit ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2)),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isOwner
                        ? const Color(0xFFFCD34D)
                        : (hasCredit ? const Color(0xFFA7F3D0) : const Color(0xFFFCA5A5)),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      isOwner ? Icons.stars_rounded : Icons.account_balance_wallet_rounded,
                      size: 18,
                      color: isOwner
                          ? const Color(0xFFB45309)
                          : (hasCredit ? const Color(0xFF059669) : const Color(0xFFDC2626)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        isOwner
                            ? 'Owner Mode: Unlimited Demat Accounts & Static IPs Allowed'
                            : (hasCredit
                                ? 'Wallet: ₹${bal.toStringAsFixed(0)} • $slots Demat + Static IP slot(s) available (₹500 / account)'
                                : 'Wallet: ₹${bal.toStringAsFixed(2)} • Add ₹500 per Demat account to unlock auto-assigned Static IP'),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: isOwner
                              ? const Color(0xFF92400E)
                              : (hasCredit ? const Color(0xFF065F46) : const Color(0xFF991B1B)),
                        ),
                      ),
                    ),
                    if (!isOwner)
                      TextButton.icon(
                        onPressed: () {
                          WalletRechargeDialog.show(
                            context,
                            requiredAmount: WalletService.costPerDematSlot,
                            onRechargeSuccess: () {
                              if (mounted) setState(() {});
                            },
                          );
                        },
                        icon: const Icon(Icons.add_circle_outline_rounded, size: 14),
                        label: const Text('Add Credit', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                        style: TextButton.styleFrom(
                          foregroundColor: hasCredit ? const Color(0xFF059669) : const Color(0xFFDC2626),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        _sectionLabel('Step 1 · Select Stock Broker'),
        const SizedBox(height: 8),
        if (!_isUpdate) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: const [
              'Angel One',
              'Motilal Oswal',
              'Profit Mart',
              'Dhan',
              'Zerodha',
              'Upstox',
              'Good Well',
            ].map((brokerName) {
              final selected = _selectedBroker == brokerName;
              return ChoiceChip(
                label: Text(
                  brokerName,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected ? Colors.white : const Color(0xFF1F2937),
                  ),
                ),
                selected: selected,
                selectedColor: AppColors.primaryBlue,
                backgroundColor: const Color(0xFFF3F4F6),
                side: BorderSide(
                  color: selected ? AppColors.primaryBlue : const Color(0xFFD1D5DB),
                ),
                onSelected: (_) => _onBrokerChanged(brokerName),
              );
            }).toList(),
          ),
          const SizedBox(height: 10),
        ],
        DropdownButtonFormField<String>(
          value: _selectedBroker,
          validator: (v) => v == null ? 'Please select a broker' : null,
          decoration: _inputDecoration('Or choose from all 35 supported brokers'),
          dropdownColor: Colors.white,
          borderRadius: BorderRadius.circular(8),
          onChanged: _isUpdate ? null : _onBrokerChanged,
          items: _brokerCatalog.keys
              .map(
                (brokerName) => DropdownMenuItem<String>(
                  value: brokerName,
                  child: Text(brokerName),
                ),
              )
              .toList(),
        ),

        if (_selectedBroker != null) ...[
          const SizedBox(height: 14),
          _buildGuidedBrokerCard(_selectedBroker!),
          const SizedBox(height: 16),
        ],

        if (_selectedBroker == 'Angel One') ..._buildAngelOneFields(),
        if (_selectedBroker == 'Motilal Oswal') ..._buildMotilalFields(),
        if (_selectedBroker == 'Dhan') ..._buildDhanFields(),
        if (_selectedBroker == 'Profit Mart') ..._buildProfitMartFields(),
        if (_selectedBroker == 'Good Well') ..._buildGoodWellFields(),
        if (_selectedBroker == 'Zerodha') ..._buildZerodhaFields(),
        if (_selectedBroker == 'Upstox') ..._buildUpstoxFields(),
        if (_selectedBroker != null && !_customFieldBrokers.contains(_selectedBroker))
          ..._buildUniversalBrokerFields(_selectedBroker!),

        const SizedBox(height: 28),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  side: const BorderSide(color: Color(0xFFD1D5DB)),
                  foregroundColor: const Color(0xFF374151),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text('Cancel'),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _isUnsupportedBroker ? null : _showReviewDetails,
                icon: const Icon(Icons.arrow_forward, size: 16),
                label: Text(
                  _isUpdate ? 'Review Changes' : 'Review Details',
                  style: const TextStyle(fontSize: 14),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _isUnsupportedBroker ? const Color(0xFF9CA3AF) : AppColors.primaryBlue,
                  disabledBackgroundColor: const Color(0xFF9CA3AF),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── Unsupported / Coming Soon Broker Banner ───────────────────────────────
  List<Widget> _buildUnsupportedBrokerBanner() {
    return [
      Container(
        padding: const EdgeInsets.all(16),
        margin: const EdgeInsets.only(top: 8, bottom: 16),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF3C7),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFF59E0B)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: const [
                Icon(Icons.warning_amber_rounded, color: Color(0xFFB45309), size: 22),
                SizedBox(width: 8),
                Text(
                  'Groww — No Official Trading API',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Color(0xFF92400E)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Groww does not provide a public trading API for retail algorithmic trading. Web scraping or unofficial login attempts violate SEBI regulations and broker terms of service.',
              style: TextStyle(fontSize: 13, color: Color(0xFF78350F)),
            ),
            const SizedBox(height: 8),
            const Text(
              'To connect an account and place trades, please select one of the 7 supported brokers: Angel One, Motilal Oswal, Dhan, Profit Mart, Goodwill, Zerodha, or Upstox.',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF92400E)),
            ),
          ],
        ),
      ),
    ];
  }

  // ── Phone Number Field ─────────────────────────────────────────────────────
  List<Widget> _buildPhoneNumberField() {
    return [
      _sectionLabel('Phone Number'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _phoneNumberController,
        keyboardType: TextInputType.phone,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(10),
        ],
        validator: (v) {
          if (v == null || v.trim().isEmpty) {
            return 'Please enter a phone number';
          }
          if (v.trim().length != 10) {
            return 'Phone number must be 10 digits';
          }
          return null;
        },
        decoration: _inputDecorationWithSuffix(
          'Enter 10-digit mobile number',
          const Icon(Icons.phone_outlined, color: Color(0xFF9CA3AF), size: 18),
        ),
      ),
    ];
  }

  // ── IP Address Field ───────────────────────────────────────────────────────
  List<Widget> _buildIpAddressField() {
    final bool isValid = _ipStatus == IpValidationStatus.valid;
    final bool isLoading = _ipStatus == IpValidationStatus.loading;
    final bool isError =
        _ipStatus == IpValidationStatus.invalid ||
            _ipStatus == IpValidationStatus.notFound ||
            _ipStatus == IpValidationStatus.alreadyAssigned;

    Color borderColor = const Color(0xFFD1D5DB);
    if (isValid) borderColor = const Color(0xFF059669);
    if (isError) borderColor = const Color(0xFFDC2626);

    return [
      // "Connect with IP?" Switch inside Add Demat / Broker Account
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text(
                        'Connect with IP?',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF111827),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (_ipPoolIndex != null && _ipPoolSize != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFDCFCE7),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: const Color(0xFF86EFAC)),
                          ),
                          child: Text(
                            'Loop Slot #$_ipPoolIndex/$_ipPoolSize',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF065F46),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Do you want to connect your account using an IP-based connection? (Auto-assigned 1→N per broker)',
                    style: TextStyle(fontSize: 11, color: Color(0xFF6B7280)),
                  ),
                ],
              ),
            ),
            Switch(
              value: _connectWithIp,
              activeColor: const Color(0xFF059669),
              onChanged: (val) {
                setState(() {
                  _connectWithIp = val;
                  if (!val) {
                    _ipController.text = 'WITHOUT_IP';
                    _ipStatus = IpValidationStatus.valid;
                    _ipStatusMessage = 'Connecting without Static IP (direct broker route).';
                  } else {
                    _ipController.clear();
                    if (_selectedBroker != null) {
                      _refreshAutoAllocatedIpForBroker(_selectedBroker!);
                    } else {
                      _ipStatus = IpValidationStatus.idle;
                      _ipStatusMessage = WalletService.instance.canAddDematAccount()
                          ? 'Select a broker above to view your assigned non-repeated Static IP.'
                          : 'Wallet balance is less (₹${WalletService.instance.balance.toStringAsFixed(0)} / ₹500 min required). Add ₹500 to unlock Static IP.';
                    }
                  }
                });
              },
            ),
          ],
        ),
      ),
      if (!_connectWithIp) ...[
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: const Row(
            children: [
              Icon(Icons.public_off_rounded, size: 16, color: Color(0xFF64748B)),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Without Static IP: Account will connect directly without binding a dedicated pool IP.',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF475569)),
                ),
              ),
            ],
          ),
        ),
      ] else if (!WalletService.instance.canAddDematAccount()) ...[
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFBEB),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFFCD34D)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.account_balance_wallet_outlined, size: 16, color: Color(0xFFD97706)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Wallet Balance is Less (₹${WalletService.instance.balance.toStringAsFixed(0)} / ₹500 Min Required)',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF92400E)),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      WalletRechargeDialog.show(
                        context,
                        requiredAmount: 500,
                        onRechargeSuccess: () => _refreshAutoAllocatedIpForBroker(_selectedBroker ?? 'Angel One'),
                      );
                    },
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      minimumSize: Size.zero,
                    ),
                    child: const Text('Add ₹500', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Minimum 1 Demat amount (₹500) in your wallet is required to view the assigned Static IP for broker API key creation.',
                style: TextStyle(fontSize: 11, color: Color(0xFFB45309), height: 1.35),
              ),
            ],
          ),
        ),
      ] else if (_connectWithIp) ...[
        const SizedBox(height: 10),
        Row(
          children: [
            _sectionLabel('Static IP Address'),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: const Color(0xFFA7F3D0)),
              ),
              child: const Text(
                'Auto-Assigned Pool IP',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF065F46),
                ),
              ),
            ),
            const Spacer(),
            if (_ipController.text.trim().isNotEmpty)
              InkWell(
                onTap: () {
                  final copyVal = _ipController.text.trim();
                  Clipboard.setData(ClipboardData(text: copyVal));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Static IP copied: $copyVal'),
                      backgroundColor: const Color(0xFF059669),
                    ),
                  );
                },
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.copy_rounded, size: 13, color: Color(0xFF2563EB)),
                    SizedBox(width: 4),
                    Text('Copy IP', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF2563EB))),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // IP input
          Expanded(
            child: TextFormField(
              controller: _ipController,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              onChanged: (_) {
                if (_ipStatus != IpValidationStatus.idle) {
                  setState(() {
                    _ipStatus = IpValidationStatus.idle;
                    _ipStatusMessage = '';
                    _validatedPort = null;
                  });
                }
              },
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF111827),
                fontFamily: 'monospace',
                letterSpacing: 0.5,
              ),
              decoration: InputDecoration(
                hintText: 'e.g. 192.168.1.100',
                hintStyle: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF9CA3AF),
                  fontFamily: 'monospace',
                ),
                filled: true,
                fillColor: isValid
                    ? const Color(0xFFF0FDF4)
                    : isError
                    ? const Color(0xFFFFF5F5)
                    : Colors.white,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
                prefixIcon: Padding(
                  padding: const EdgeInsets.only(left: 12, right: 8),
                  child: Icon(
                    Icons.dns_outlined,
                    size: 18,
                    color: isValid
                        ? const Color(0xFF059669)
                        : isError
                        ? const Color(0xFFDC2626)
                        : const Color(0xFF9CA3AF),
                  ),
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 0,
                  minHeight: 0,
                ),
                suffixIcon: isValid
                    ? const Padding(
                  padding: EdgeInsets.only(right: 12),
                  child: Icon(
                    Icons.check_circle_rounded,
                    size: 18,
                    color: Color(0xFF059669),
                  ),
                )
                    : isError
                    ? const Padding(
                  padding: EdgeInsets.only(right: 12),
                  child: Icon(
                    Icons.error_outline_rounded,
                    size: 18,
                    color: Color(0xFFDC2626),
                  ),
                )
                    : null,
                suffixIconConstraints: const BoxConstraints(
                  minWidth: 0,
                  minHeight: 0,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: borderColor),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(
                    color: borderColor,
                    width: (isValid || isError) ? 1.5 : 1,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(
                    color: isValid
                        ? const Color(0xFF059669)
                        : isError
                        ? const Color(0xFFDC2626)
                        : AppColors.primaryBlue,
                    width: 1.5,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          // ── Validate button ───────────────────────────────────────────
          SizedBox(
            height: 50,
            child: ElevatedButton(
              onPressed: (isLoading || isValid) ? null : _validateIp,
              style: ElevatedButton.styleFrom(
                backgroundColor: isValid
                    ? const Color(0xFF059669)
                    : AppColors.primaryBlue,
                disabledBackgroundColor: isValid
                    ? const Color(0xFF059669).withOpacity(0.7)
                    : AppColors.primaryBlue.withOpacity(0.5),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: isLoading
                  ? SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2,
                ),
              )
                  : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isValid
                        ? Icons.verified_rounded
                        : Icons.wifi_tethering_rounded,
                    size: 15,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    isValid ? 'Verified' : 'Validate',
                    style: const TextStyle(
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
      const SizedBox(height: 8),
      // Status banner
      _buildIpStatusBanner(),
      ],
    ];
  }

  Widget _buildIpStatusBanner() {
    if (_ipStatus == IpValidationStatus.idle ||
        _ipStatus == IpValidationStatus.loading) {
      return const SizedBox.shrink();
    }

    final bool isValid = _ipStatus == IpValidationStatus.valid;
    final bool isAlreadyAssigned =
        _ipStatus == IpValidationStatus.alreadyAssigned;
    final bool isNotFound = _ipStatus == IpValidationStatus.notFound;

    Color bgColor, borderColor, iconColor, textColor;
    IconData icon;

    if (isValid) {
      bgColor = const Color(0xFFECFDF5);
      borderColor = const Color(0xFFA7F3D0);
      iconColor = const Color(0xFF059669);
      textColor = const Color(0xFF065F46);
      icon = Icons.check_circle_outline_rounded;
    } else if (isAlreadyAssigned) {
      bgColor = const Color(0xFFFFF7ED);
      borderColor = const Color(0xFFFED7AA);
      iconColor = const Color(0xFFD97706);
      textColor = const Color(0xFF92400E);
      icon = Icons.warning_amber_rounded;
    } else if (isNotFound) {
      bgColor = const Color(0xFFF0F9FF);
      borderColor = const Color(0xFFBAE6FD);
      iconColor = const Color(0xFF059669);
      textColor = const Color(0xFF0C4A6E);
      icon = Icons.info_outline_rounded;
    } else {
      bgColor = const Color(0xFFFFF5F5);
      borderColor = const Color(0xFFFECACA);
      iconColor = const Color(0xFFDC2626);
      textColor = const Color(0xFF991B1B);
      icon = Icons.error_outline_rounded;
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 15, color: iconColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _ipStatusMessage,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: textColor,
                  ),
                ),
              ),
            ],
          ),
          if (isValid && _validatedPort != null) ...[const SizedBox(height: 6)],
        ],
      ),
    );
  }

  // ── AngelOne fields ────────────────────────────────────────────────────────
  List<Widget> _buildAngelOneFields() {
    return [
      _sectionLabel('Trading Platform Login ID'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _loginIdController,
        readOnly: _isUpdate,
        validator: _validateBrokerClientId,
        decoration: _inputDecorationWithSuffix(
          'Trading Platform Login ID',
          const Icon(Icons.badge_outlined, color: Color(0xFF9CA3AF), size: 18),
        ),
        onChanged: (v) {
          if (_useLoginAsNickname) {
            setState(() => _pseudoNameController.text = v);
          }
        },
      ),
      const SizedBox(height: 16),
      ..._buildPhoneNumberField(),
      const SizedBox(height: 16),
      _sectionLabel('Enter your MPIN'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _mpinController,
        obscureText: !_showMpin,
        keyboardType: TextInputType.number,
        validator: (v) => v == null || v.isEmpty ? 'Please enter MPIN' : null,
        decoration: _inputDecorationWithSuffix(
          'MPIN',
          _eyeToggle(_showMpin, () => setState(() => _showMpin = !_showMpin)),
        ),
      ),
      const SizedBox(height: 16),
      _sectionLabel('TOTP Key'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _totpKeyAngelController,
        obscureText: !_showTotpAngel,
        validator: (v) =>
        v == null || v.isEmpty ? 'Please enter TOTP Key' : null,
        decoration: _inputDecorationWithSuffix(
          'TOTP Key',
          _eyeToggle(
            _showTotpAngel,
                () => setState(() => _showTotpAngel = !_showTotpAngel),
          ),
        ),
      ),
      const SizedBox(height: 16),
      _sectionLabel('API Key'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _apiKeyController,
        obscureText: !_showApiKey,
        validator: (v) =>
        v == null || v.isEmpty ? 'Please enter API Key' : null,
        decoration: _inputDecorationWithSuffix(
          'Trading Platform API Key',
          _eyeToggle(
            _showApiKey,
                () => setState(() => _showApiKey = !_showApiKey),
          ),
        ),
      ),
      const SizedBox(height: 16),
      if (!_isUpdate) ..._buildIpAddressField(),
      if (!_isUpdate) const SizedBox(height: 16),
      ..._buildOwnAccountField(),
      const SizedBox(height: 16),
      ..._buildPseudoNameFields(),
    ];
  }

  // ── Motilal fields ─────────────────────────────────────────────────────────
  List<Widget> _buildMotilalFields() {
    return [
      _sectionLabel('Trading Platform Login ID'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _loginIdController,
        readOnly: _isUpdate,
        validator: _validateBrokerClientId,
        decoration: _inputDecorationWithSuffix(
          'Trading Platform Login ID',
          const Icon(Icons.badge_outlined, color: Color(0xFF9CA3AF), size: 18),
        ),
        onChanged: (v) {
          if (_useLoginAsNickname) {
            setState(() => _pseudoNameController.text = v);
          }
        },
      ),
      const SizedBox(height: 16),
      ..._buildPhoneNumberField(),
      const SizedBox(height: 16),
      _sectionLabel('Password'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _mpinController,
        obscureText: !_showMpin,
        validator: (v) =>
        v == null || v.isEmpty ? 'Please enter Password' : null,
        decoration: _inputDecorationWithSuffix(
          'Trading Platform Password',
          _eyeToggle(_showMpin, () => setState(() => _showMpin = !_showMpin)),
        ),
      ),
      const SizedBox(height: 16),
      _sectionLabel('TOTP Key'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _totpKeyMotilalController,
        obscureText: !_showTotpMotilal,
        validator: (v) =>
        v == null || v.isEmpty ? 'Please enter TOTP Key' : null,
        decoration: _inputDecorationWithSuffix(
          'TOTP Key',
          _eyeToggle(
            _showTotpMotilal,
                () => setState(() => _showTotpMotilal = !_showTotpMotilal),
          ),
        ),
      ),
      const SizedBox(height: 16),
      _sectionLabel('API Key'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _apiKeyController,
        obscureText: !_showApiKey,
        validator: (v) =>
        v == null || v.isEmpty ? 'Please enter API Key' : null,
        decoration: _inputDecorationWithSuffix(
          'API Key',
          _eyeToggle(
            _showApiKey,
                () => setState(() => _showApiKey = !_showApiKey),
          ),
        ),
      ),
      const SizedBox(height: 16),
      _sectionLabel('API Secret Key'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _apiSecretKeyController,
        obscureText: !_showApiSecretKey,
        validator: (v) =>
        v == null || v.isEmpty ? 'Please enter API Secret Key' : null,
        decoration: _inputDecorationWithSuffix(
          'e.g. d7c64c9e-cef3-4eae-a382-82d9fa64efc0',
          _eyeToggle(
            _showApiSecretKey,
                () => setState(() => _showApiSecretKey = !_showApiSecretKey),
          ),
        ),
      ),
      const SizedBox(height: 16),
      _sectionLabel('Date of Birth (2FA)'),
      const SizedBox(height: 8),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextFormField(
              controller: _dobTextController,
              keyboardType: TextInputType.number,
              inputFormatters: [_DobInputFormatter()],
              onChanged: _onDobTextChanged,
              validator: (_) {
                if (!_dobError) return null;
                return _dobErrMsg;
              },
              style: const TextStyle(fontSize: 13, color: Color(0xFF111827)),
              decoration: InputDecoration(
                hintText: 'dd/MM/yyyy',
                hintStyle: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF9CA3AF),
                ),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(
                    color: _dobError
                        ? const Color(0xFFDC2626)
                        : const Color(0xFFD1D5DB),
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(
                    color: _dobError
                        ? const Color(0xFFDC2626)
                        : const Color(0xFFD1D5DB),
                    width: _dobError ? 1.5 : 1,
                  ),
                ),
                errorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(
                    color: Color(0xFFDC2626),
                    width: 1.5,
                  ),
                ),
                focusedErrorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(
                    color: Color(0xFFDC2626),
                    width: 1.5,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            onTap: _pickDob,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              height: 50,
              width: 50,
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(
                  color: _dobError
                      ? const Color(0xFFDC2626)
                      : const Color(0xFFD1D5DB),
                  width: _dobError ? 1.5 : 1,
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.calendar_month_outlined,
                size: 20,
                color: _dobError
                    ? const Color(0xFFDC2626)
                    : AppColors.primaryBlue,
              ),
            ),
          ),
        ],
      ),
      if (_dobError) ...[
        const SizedBox(height: 6),
        Text(
          _dobErrMsg,
          style: const TextStyle(fontSize: 12, color: Color(0xFFDC2626)),
        ),
      ] else ...[
        const SizedBox(height: 4),
        const Text(
          'Type manually or tap 📅 to pick from calendar',
          style: TextStyle(fontSize: 11, color: Color(0xFF9CA3AF)),
        ),
      ],
      const SizedBox(height: 16),
      if (!_isUpdate) ..._buildIpAddressField(),
      if (!_isUpdate) const SizedBox(height: 16),
      ..._buildOwnAccountField(),
      const SizedBox(height: 16),
      ..._buildPseudoNameFields(),
    ];
  }

  // ── Dhan fields ────────────────────────────────────────────────────────────
  List<Widget> _buildDhanFields() {
    return [
      _sectionLabel('Client ID'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _loginIdController,
        readOnly: _isUpdate,
        validator: (v) =>
        v == null || v.isEmpty ? 'Please enter Client ID' : null,
        decoration: _inputDecorationWithSuffix(
          'Dhan Client ID',
          const Icon(Icons.badge_outlined, color: Color(0xFF9CA3AF), size: 18),
        ),
        onChanged: (v) {
          if (_useLoginAsNickname) {
            setState(() => _pseudoNameController.text = v);
          }
        },
      ),
      const SizedBox(height: 16),
      ..._buildPhoneNumberField(),
      const SizedBox(height: 16),
      _sectionLabel('MPIN'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _mpinController,
        obscureText: !_showMpin,
        keyboardType: TextInputType.number,
        validator: (v) => v == null || v.isEmpty ? 'Please enter MPIN' : null,
        decoration: _inputDecorationWithSuffix(
          'MPIN',
          _eyeToggle(_showMpin, () => setState(() => _showMpin = !_showMpin)),
        ),
      ),
      const SizedBox(height: 16),
      _sectionLabel('TOTP Key'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _totpKeyDhanController,
        obscureText: !_showTotpDhan,
        validator: (v) =>
        v == null || v.isEmpty ? 'Please enter TOTP Key' : null,
        decoration: _inputDecorationWithSuffix(
          'TOTP Key',
          _eyeToggle(
            _showTotpDhan,
                () => setState(() => _showTotpDhan = !_showTotpDhan),
          ),
        ),
      ),
      const SizedBox(height: 16),
      if (!_isUpdate) ..._buildIpAddressField(),
      if (!_isUpdate) const SizedBox(height: 16),
      ..._buildOwnAccountField(),
      const SizedBox(height: 16),
      ..._buildPseudoNameFields(),
    ];
  }

  // ── Profit Mart fields ─────────────────────────────────────────────────────
  List<Widget> _buildProfitMartFields() {
    const redirectUri = 'https://api.panchayagnam.com/api/v1/oauth/callback/PROFITMART';
    return [
      _sectionLabel('Trading Platform Login ID'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _loginIdController,
        readOnly: _isUpdate,
        validator: _validateBrokerClientId,
        decoration: _inputDecorationWithSuffix(
          'Trading Platform Login ID',
          const Icon(Icons.badge_outlined, color: Color(0xFF9CA3AF), size: 18),
        ),
        onChanged: (v) {
          if (_useLoginAsNickname) {
            setState(() => _pseudoNameController.text = v);
          }
        },
      ),
      const SizedBox(height: 16),
      ..._buildPhoneNumberField(),
      const SizedBox(height: 16),
      _sectionLabel('TOTP Key (Optional — if using TOTP instead of DOB 2FA)'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _totpKeyProfitMartController,
        obscureText: !_showTotpProfitMart,
        decoration: _inputDecorationWithSuffix(
          _isUpdate ? 'Leave blank to keep saved TOTP Key' : 'TOTP Key (optional — sign in via ProfitMax OAuth)',
          _eyeToggle(
            _showTotpProfitMart,
                () => setState(
                    () => _showTotpProfitMart = !_showTotpProfitMart),
          ),
        ),
      ),
      const SizedBox(height: 16),
      _sectionLabel('Trading Password (Optional — ProfitMax OAuth prompts in popup)'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _mpinController,
        obscureText: !_showMpin,
        decoration: _inputDecorationWithSuffix(
          'Profitmart Password (optional — else enter in OAuth popup)',
          _eyeToggle(_showMpin, () => setState(() => _showMpin = !_showMpin)),
        ),
      ),
      const SizedBox(height: 16),
      _sectionLabel('Broker API Key / Secret Code (from ProfitMax Profile → API Key, NOT TOTP key)'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _apiSecretKeyController,
        obscureText: !_showApiSecretKey,
        validator: (v) {
          if (!_isUpdate && (v == null || v.trim().isEmpty)) {
            return 'Please paste API Key / Secret Code from ProfitMax → Profile → API Key';
          }
          return null;
        },
        decoration: _inputDecorationWithSuffix(
          _isUpdate
              ? 'Leave blank to keep existing API Secret Code'
              : 'Paste active ProfitMax API Key / Secret Code',
          _eyeToggle(_showApiSecretKey, () => setState(() => _showApiSecretKey = !_showApiSecretKey)),
        ),
      ),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFFF0FDF4),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFBBF7D0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'ProfitMax Setup Rule (Profile → API Key):',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF166534)),
            ),
            const SizedBox(height: 4),
            const Text(
              '1. Set Static IP & API Secret Code (NOT TOTP key).\n'
              '2. Set Redirect URL below in ProfitMax with NO extra spaces.\n'
              '3. In OAuth popup, log in with User ID, Password & DOB (DDMMYYYY) / TOTP.',
              style: TextStyle(fontSize: 10.5, color: Color(0xFF14532D), height: 1.35),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                const Expanded(
                  child: SelectableText(
                    redirectUri,
                    style: TextStyle(fontSize: 10.5, fontFamily: 'monospace', color: Color(0xFF065F46)),
                  ),
                ),
                InkWell(
                  onTap: () {
                    Clipboard.setData(const ClipboardData(text: redirectUri));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Copied ProfitMax Redirect URL'),
                        duration: Duration(seconds: 2),
                      ),
                    );
                  },
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Icon(Icons.copy_rounded, size: 15, color: Color(0xFF059669)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      if (!_isUpdate) ..._buildIpAddressField(),
      if (!_isUpdate) const SizedBox(height: 16),
      ..._buildOwnAccountField(),
      const SizedBox(height: 16),
      ..._buildPseudoNameFields(),
    ];
  }

  // ── Goodwill fields ────────────────────────────────────────────────────────
  List<Widget> _buildGoodWellFields() {
    return [
      _sectionLabel('Trading Platform Login ID (Client Code)'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _loginIdController,
        readOnly: _isUpdate,
        validator: _validateBrokerClientId,
        decoration: _inputDecorationWithSuffix(
          'Goodwill Client Code',
          const Icon(Icons.badge_outlined, color: Color(0xFF9CA3AF), size: 18),
        ),
        onChanged: (v) {
          if (_useLoginAsNickname) {
            setState(() => _pseudoNameController.text = v);
          }
        },
      ),
      const SizedBox(height: 16),
      ..._buildPhoneNumberField(),
      const SizedBox(height: 16),
      _sectionLabel('Password / MPIN'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _mpinController,
        obscureText: !_showMpin,
        validator: (v) => v == null || v.isEmpty ? 'Please enter Password / MPIN' : null,
        decoration: _inputDecorationWithSuffix(
          'Password / MPIN',
          _eyeToggle(_showMpin, () => setState(() => _showMpin = !_showMpin)),
        ),
      ),
      const SizedBox(height: 16),
      _sectionLabel('API Key (App Key)'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _apiKeyController,
        obscureText: !_showApiKeyGoodWell,
        validator: (v) =>
        v == null || v.isEmpty ? 'Please enter API Key' : null,
        decoration: _inputDecorationWithSuffix(
          'Goodwill App Key',
          _eyeToggle(
            _showApiKeyGoodWell,
                () => setState(() => _showApiKeyGoodWell = !_showApiKeyGoodWell),
          ),
        ),
      ),
      const SizedBox(height: 16),
      _sectionLabel('API Secret Key'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _apiSecretKeyController,
        obscureText: !_showApiSecretKey,
        validator: (v) =>
        v == null || v.isEmpty ? 'Please enter API Secret Key' : null,
        decoration: _inputDecorationWithSuffix(
          'Goodwill Secret Key',
          _eyeToggle(
            _showApiSecretKey,
                () => setState(() => _showApiSecretKey = !_showApiSecretKey),
          ),
        ),
      ),
      const SizedBox(height: 16),
      _sectionLabel('TOTP Key'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _totpKeyGoodWellController,
        obscureText: !_showTotpGoodWell,
        validator: (v) =>
        v == null || v.isEmpty ? 'Please enter TOTP Key' : null,
        decoration: _inputDecorationWithSuffix(
          'TOTP Key',
          _eyeToggle(
            _showTotpGoodWell,
                () => setState(() => _showTotpGoodWell = !_showTotpGoodWell),
          ),
        ),
      ),
      const SizedBox(height: 16),
      if (!_isUpdate) ..._buildIpAddressField(),
      if (!_isUpdate) const SizedBox(height: 16),
      ..._buildOwnAccountField(),
      const SizedBox(height: 16),
      ..._buildPseudoNameFields(),
    ];
  }

  // ── Zerodha fields ─────────────────────────────────────────────────────────
  List<Widget> _buildZerodhaFields() {
    return [
      _sectionLabel('Kite User ID (Client ID)'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _loginIdController,
        readOnly: _isUpdate,
        validator: (v) =>
        v == null || v.isEmpty ? 'Please enter Kite User ID' : null,
        decoration: _inputDecorationWithSuffix(
          'e.g. AB1234',
          const Icon(Icons.badge_outlined, color: Color(0xFF9CA3AF), size: 18),
        ),
        onChanged: (v) {
          if (_useLoginAsNickname) {
            setState(() => _pseudoNameController.text = v);
          }
        },
      ),
      const SizedBox(height: 16),
      ..._buildPhoneNumberField(),
      const SizedBox(height: 16),
      _sectionLabel('Kite API Key'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _apiKeyController,
        obscureText: !_showApiKey,
        validator: (v) =>
        v == null || v.isEmpty ? 'Please enter Kite API Key' : null,
        decoration: _inputDecorationWithSuffix(
          'API Key from Kite Developer console',
          _eyeToggle(_showApiKey, () => setState(() => _showApiKey = !_showApiKey)),
        ),
      ),
      const SizedBox(height: 16),
      _sectionLabel('Kite API Secret'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _apiSecretKeyController,
        obscureText: !_showApiSecretKey,
        validator: (v) =>
        v == null || v.isEmpty ? 'Please enter Kite API Secret' : null,
        decoration: _inputDecorationWithSuffix(
          'API Secret from Kite Developer console',
          _eyeToggle(_showApiSecretKey, () => setState(() => _showApiSecretKey = !_showApiSecretKey)),
        ),
      ),
      const SizedBox(height: 16),
      if (!_isUpdate) ..._buildIpAddressField(),
      if (!_isUpdate) const SizedBox(height: 16),
      ..._buildOwnAccountField(),
      const SizedBox(height: 16),
      ..._buildPseudoNameFields(),
    ];
  }

  // ── Upstox fields ──────────────────────────────────────────────────────────
  List<Widget> _buildUpstoxFields() {
    return [
      _sectionLabel('Upstox UCC / Client ID'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _loginIdController,
        readOnly: _isUpdate,
        validator: (v) =>
        v == null || v.isEmpty ? 'Please enter Client ID / UCC' : null,
        decoration: _inputDecorationWithSuffix(
          'e.g. 6WAABC',
          const Icon(Icons.badge_outlined, color: Color(0xFF9CA3AF), size: 18),
        ),
        onChanged: (v) {
          if (_useLoginAsNickname) {
            setState(() => _pseudoNameController.text = v);
          }
        },
      ),
      const SizedBox(height: 16),
      ..._buildPhoneNumberField(),
      const SizedBox(height: 16),
      _sectionLabel('Upstox API Key'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _apiKeyController,
        obscureText: !_showApiKey,
        validator: (v) =>
        v == null || v.isEmpty ? 'Please enter Upstox API Key' : null,
        decoration: _inputDecorationWithSuffix(
          'API Key from Upstox Developer portal',
          _eyeToggle(_showApiKey, () => setState(() => _showApiKey = !_showApiKey)),
        ),
      ),
      const SizedBox(height: 16),
      _sectionLabel('Upstox API Secret Key'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _apiSecretKeyController,
        obscureText: !_showApiSecretKey,
        validator: (v) =>
        v == null || v.isEmpty ? 'Please enter Upstox API Secret' : null,
        decoration: _inputDecorationWithSuffix(
          'API Secret from Upstox Developer portal',
          _eyeToggle(_showApiSecretKey, () => setState(() => _showApiSecretKey = !_showApiSecretKey)),
        ),
      ),
      const SizedBox(height: 16),
      if (!_isUpdate) ..._buildIpAddressField(),
      if (!_isUpdate) const SizedBox(height: 16),
      ..._buildOwnAccountField(),
      const SizedBox(height: 16),
      ..._buildPseudoNameFields(),
    ];
  }

  List<Widget> _buildUniversalBrokerFields(String brokerName) {
    return [
      _sectionLabel('$brokerName Client / Login ID'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _loginIdController,
        readOnly: _isUpdate,
        validator: (v) => v == null || v.isEmpty ? 'Please enter $brokerName Client ID' : null,
        decoration: _inputDecorationWithSuffix(
          'Enter $brokerName Client ID',
          const Icon(Icons.badge_outlined, color: Color(0xFF9CA3AF), size: 18),
        ),
        onChanged: (v) {
          if (_useLoginAsNickname) {
            setState(() => _pseudoNameController.text = v);
          }
        },
      ),
      const SizedBox(height: 16),
      ..._buildPhoneNumberField(),
      const SizedBox(height: 16),
      _sectionLabel('$brokerName API Key / App ID'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _apiKeyController,
        obscureText: !_showApiKey,
        validator: (v) => v == null || v.isEmpty ? 'Please enter API Key / App ID' : null,
        decoration: _inputDecorationWithSuffix(
          'API Key from $brokerName Developer Portal',
          _eyeToggle(_showApiKey, () => setState(() => _showApiKey = !_showApiKey)),
        ),
      ),
      const SizedBox(height: 16),
      _sectionLabel('$brokerName API Secret / Access Token'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _apiSecretKeyController,
        obscureText: !_showApiSecretKey,
        validator: (v) => v == null || v.isEmpty ? 'Please enter API Secret / Token' : null,
        decoration: _inputDecorationWithSuffix(
          'API Secret or Permanent Token',
          _eyeToggle(_showApiSecretKey, () => setState(() => _showApiSecretKey = !_showApiSecretKey)),
        ),
      ),
      const SizedBox(height: 16),
      _sectionLabel('MPIN / PIN (Optional)'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _mpinController,
        obscureText: !_showMpin,
        keyboardType: TextInputType.number,
        decoration: _inputDecorationWithSuffix(
          '4 or 6 digit PIN',
          _eyeToggle(_showMpin, () => setState(() => _showMpin = !_showMpin)),
        ),
      ),
      const SizedBox(height: 16),
      if (!_isUpdate) ..._buildIpAddressField(),
      if (!_isUpdate) const SizedBox(height: 16),
      ..._buildOwnAccountField(),
      const SizedBox(height: 16),
      ..._buildPseudoNameFields(),
    ];
  }

  List<Widget> _buildPseudoNameFields() {
    return [
      _sectionLabel('Pseudo Name (Nickname)'),
      const SizedBox(height: 8),
      TextFormField(
        controller: _pseudoNameController,
        enabled: !_useLoginAsNickname,
        validator: (v) {
          if (_useLoginAsNickname) return null;
          if (v == null || v.trim().isEmpty) return 'Please enter a Pseudo Name';
          return null;
        },
        decoration: _inputDecorationWithSuffix(
          'Easy to remember nickname',
          const Icon(Icons.tag_outlined, color: Color(0xFF9CA3AF), size: 18),
        ),
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: Checkbox(
              value: _useLoginAsNickname,
              activeColor: AppColors.primaryBlue,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(3),
              ),
              onChanged: (v) {
                setState(() {
                  _useLoginAsNickname = v ?? false;
                  if (_useLoginAsNickname) {
                    _pseudoNameController.text = _loginIdController.text.trim();
                  }
                });
              },
            ),
          ),
          const SizedBox(width: 8),
          const Text(
            'Use trading account login id as nickname',
            style: TextStyle(fontSize: 12, color: Color(0xFF4B5563)),
          ),
        ],
      ),
    ];
  }

  // ── Own Account ────────────────────────────────────────────────────────────
  List<Widget> _buildOwnAccountField() {
    return [
      _sectionLabel('Own Account'),
      const SizedBox(height: 4),
      const Text(
        'Is this your own trading account?',
        style: TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: _ownAccountOption(
              true,
              'Yes',
              Icons.person_rounded,
              const Color(0xFF047857),
              const Color(0xFFEFF6FF),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _ownAccountOption(
              false,
              'No',
              Icons.people_alt_outlined,
              const Color(0xFFF97316),
              const Color(0xFFFFF7ED),
            ),
          ),
        ],
      ),
      if (_ownAccountError) ...[
        const SizedBox(height: 6),
        const Text(
          'Please select whether this is your own account',
          style: TextStyle(fontSize: 12, color: Color(0xFFDC2626)),
        ),
      ],
    ];
  }

  Widget _ownAccountOption(
      bool value,
      String label,
      IconData icon,
      Color activeColor,
      Color activeBg,
      ) {
    final selected = _ownAccount == value;
    return InkWell(
      onTap: () => setState(() {
        _ownAccount = value;
        _ownAccountError = false;
      }),
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected ? activeBg : Colors.white,
          border: Border.all(
            color: selected
                ? activeColor
                : _ownAccountError
                ? const Color(0xFFDC2626)
                : const Color(0xFFD1D5DB),
            width: selected ? 1.5 : 1,
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_off,
              size: 16,
              color: selected ? activeColor : const Color(0xFF9CA3AF),
            ),
            const SizedBox(width: 6),
            Icon(
              icon,
              size: 15,
              color: selected ? activeColor : const Color(0xFF9CA3AF),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: selected ? activeColor : const Color(0xFF374151),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Review screen ──────────────────────────────────────────────────────────
  Widget _buildReviewScreen(BuildContext context) {
    return BlocBuilder<AddDematBloc, AddDematAccountState>(
      builder: (context, state) {
        final isLoading = state is AddDematAccountLoading;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildReviewCard(
              title: 'Account Info',
              icon: Icons.account_circle_outlined,
              rows: [
                _reviewRow('Account Type', 'Individual Client'),
                _reviewRow('Own Account', _ownAccount == true ? 'Yes' : 'No'),
              ],
            ),
            const SizedBox(height: 14),
            _buildReviewCard(
              title: 'Broker Details',
              icon: Icons.business_center_outlined,
              rows: [
                _reviewRow('Stock Broker', _selectedBroker ?? ''),
                _reviewRow(
                  'Trading Platform',
                  _brokerPlatformCode(_selectedBroker),
                ),
                _reviewRow('Login ID', _loginIdController.text),
                _reviewRow('Phone Number', _phoneNumberController.text.trim()),
                if (_selectedBroker == 'Angel One') ...[
                  _reviewRow('MPIN', '•' * _mpinController.text.length),
                  _reviewRow(
                    'TOTP Key',
                    '•' * _totpKeyAngelController.text.length,
                  ),
                  _reviewRow('API Key', '•' * _apiKeyController.text.length),
                ],
                if (_selectedBroker == 'Motilal Oswal') ...[
                  _reviewRow('Password', '•' * _mpinController.text.length),
                  _reviewRow(
                    'TOTP Key',
                    '•' * _totpKeyMotilalController.text.length,
                  ),
                  _reviewRow('API Key', '•' * _apiKeyController.text.length),
                  _reviewRow(
                    'API Secret Key',
                    '•' * _apiSecretKeyController.text.length,
                  ),
                  _reviewRow(
                    'Date of Birth (2FA)',
                    _selectedDob != null ? _formatDob(_selectedDob!) : '',
                  ),
                ],
                if (_selectedBroker == 'Dhan') ...[
                  _reviewRow('MPIN', '•' * _mpinController.text.length),
                  _reviewRow(
                    'TOTP Key',
                    '•' * _totpKeyDhanController.text.length,
                  ),
                ],
                if (_selectedBroker == 'Profit Mart') ...[
                  _reviewRow(
                    'TOTP Key',
                    '•' * _totpKeyProfitMartController.text.length,
                  ),
                  _reviewRow('API Key', '•' * _apiKeyController.text.length),
                  if (_mpinController.text.trim().isNotEmpty)
                    _reviewRow('Password', '•' * _mpinController.text.length),
                  if (_apiSecretKeyController.text.trim().isNotEmpty)
                    _reviewRow('API Secret', '•' * _apiSecretKeyController.text.length),
                ],
                if (_selectedBroker == 'Good Well') ...[
                  _reviewRow('Password / MPIN', '•' * _mpinController.text.length),
                  _reviewRow('API Key (App Key)', '•' * _apiKeyController.text.length),
                  _reviewRow('API Secret Key', '•' * _apiSecretKeyController.text.length),
                  _reviewRow('TOTP Key', '•' * _totpKeyGoodWellController.text.length),
                ],
                if (_selectedBroker == 'Zerodha') ...[
                  _reviewRow('Kite API Key', '•' * _apiKeyController.text.length),
                  _reviewRow('Kite API Secret', '•' * _apiSecretKeyController.text.length),
                ],
                if (_selectedBroker == 'Upstox') ...[
                  _reviewRow('Upstox API Key', '•' * _apiKeyController.text.length),
                  _reviewRow('Upstox API Secret', '•' * _apiSecretKeyController.text.length),
                ],
                if (_selectedBroker != null && !_customFieldBrokers.contains(_selectedBroker)) ...[
                  _reviewRow('API Key', '•' * _apiKeyController.text.length),
                  _reviewRow('API Secret', '•' * _apiSecretKeyController.text.length),
                ],
                _reviewRow('Pseudo Name', _pseudoNameController.text),
              ],
            ),
            const SizedBox(height: 14),
            if (!_isUpdate)
              _buildReviewCard(
                title: 'Server Configuration',
                icon: Icons.dns_outlined,
                rows: [
                  _reviewRow(
                    'IP Address',
                    !_connectWithIp
                        ? 'Without Static IP'
                        : (WalletService.instance.canAddDematAccount()
                            ? (_ipController.text.trim().isNotEmpty
                                ? _ipController.text.trim()
                                : 'Auto-assigned from Pool')
                            : 'Wallet Balance Less (< ₹500) · IP Locked'),
                  ),
                  _reviewRowWithBadge(
                    'IP Status',
                    !_connectWithIp
                        ? 'Without IP'
                        : (WalletService.instance.canAddDematAccount() ? 'Ready' : 'Locked'),
                    !_connectWithIp
                        ? const Color(0xFF4B5563)
                        : (WalletService.instance.canAddDematAccount()
                            ? const Color(0xFF059669)
                            : const Color(0xFFDC2626)),
                    !_connectWithIp
                        ? const Color(0xFFF3F4F6)
                        : (WalletService.instance.canAddDematAccount()
                            ? const Color(0xFFD1FAE5)
                            : const Color(0xFFFEE2E2)),
                  ),
                ],
              ),
            const SizedBox(height: 28),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: isLoading
                        ? null
                        : () => setState(() => _showReviewScreen = false),
                    icon: const Icon(Icons.arrow_back, size: 15),
                    label: const Text('Back & Edit'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      side: const BorderSide(color: Color(0xFFD1D5DB)),
                      foregroundColor: const Color(0xFF374151),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: ElevatedButton(
                    onPressed: isLoading
                        ? null
                        : () {
                      if (_isUpdate && _recordId == null) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Unable to update: account ID is missing',
                            ),
                            backgroundColor: Color(0xFFDC2626),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                        return;
                      }
                      if (_selectedBroker == 'Angel One') {
                        _submitAngelOne(context);
                      } else if (_selectedBroker == 'Motilal Oswal') {
                        _submitMotilal(context);
                      } else if (_selectedBroker == 'Dhan') {
                        _submitDhan(context);
                      } else if (_selectedBroker == 'Profit Mart') {
                        _submitProfitMart(context);
                      } else if (_selectedBroker == 'Good Well') {
                        _submitGoodWell(context);
                      } else if (_selectedBroker == 'Zerodha') {
                        _submitZerodha(context);
                      } else if (_selectedBroker == 'Upstox') {
                        _submitUpstox(context);
                      } else if (_selectedBroker != null) {
                        _submitGenericBroker(context, _brokerApiKey(_selectedBroker));
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _isUpdate
                          ? AppColors.primaryBlue
                          : const Color(0xFF059669),
                      disabledBackgroundColor:
                      (_isUpdate
                          ? AppColors.primaryBlue
                          : const Color(0xFF059669))
                          .withOpacity(0.55),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: isLoading
                        ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                        : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _isUpdate
                              ? Icons.save_outlined
                              : Icons.check_circle_outline,
                          size: 16,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _isUpdate ? 'Save Changes' : 'Confirm & Add',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  // ── Widget helpers ─────────────────────────────────────────────────────────
  Widget _eyeToggle(bool visible, VoidCallback onTap) => InkWell(
    onTap: onTap,
    child: Icon(
      visible ? Icons.visibility : Icons.visibility_off,
      color: const Color(0xFF9CA3AF),
      size: 18,
    ),
  );

  Widget _buildGuidedBrokerCard(String broker) {
    final apiCode = _brokerApiKey(broker);
    final isOAuth = {
      'PROFITMART',
      'ZERODHA',
      'UPSTOX',
      'FYERS',
      'FLATTRADE',
      'ALICEBLUE',
      'FIVEPAISA',
      'KOTAKNEO',
      'GROWW',
    }.contains(apiCode);

    final portalHint = switch (apiCode) {
      'ANGELONE' => 'smartapi.angelbroking.com -> My Apps',
      'MOTILAL' => 'invest.motilaloswal.com -> Trading API',
      'PROFITMART' => 'profitmax.profitmart.in -> Profile -> API Key',
      'DHAN' => 'web.dhan.co -> DhanHQ Trading APIs (TOTP Auto)',
      'ZERODHA' => 'developers.kite.trade -> My Apps',
      'UPSTOX' => 'account.upstox.com/developer/apps',
      'GOODWILL' => 'giga.gwcindia.in / Goodwill Developer Portal',
      _ => '$broker Developer API Portal',
    };

    final callbackUrl = '${ApiUrls.baseUrl}/api/v1/oauth/callback/$apiCode';
    final assignedIp = _ipController.text.trim();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFBBF7D0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.verified_outlined, size: 16, color: Color(0xFF047857)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  isOAuth
                      ? '$broker · 1-Click OAuth Setup Guide'
                      : '$broker · Auto TOTP Setup Guide',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF065F46),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFD1FAE5),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  isOAuth ? 'OAuth Popup' : 'Auto Login',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF065F46),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '1. API Portal: $portalHint',
            style: const TextStyle(fontSize: 11.5, color: Color(0xFF1F2937)),
          ),
          if (isOAuth) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: SelectableText(
                    '2. Redirect URL: $callbackUrl',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF065F46),
                    ),
                  ),
                ),
                InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: callbackUrl));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Redirect URL copied! Paste it in broker API settings.'),
                        duration: Duration(seconds: 2),
                      ),
                    );
                  },
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Icon(Icons.copy_rounded, size: 14, color: Color(0xFF047857)),
                  ),
                ),
              ],
            ),
          ],
          if (!_isUpdate && _connectWithIp && !WalletService.instance.canAddDematAccount()) ...[
            const SizedBox(height: 6),
            Text(
              '${isOAuth ? '3' : '2'}. Whitelist IP: Locked — Add minimum ₹500 to your wallet to view your assigned Static IP.',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Color(0xFFB45309),
              ),
            ),
          ] else if (!_isUpdate && _connectWithIp && assignedIp.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${isOAuth ? '3' : '2'}. Whitelist IP: $assignedIp${_ipStatusMessage.isNotEmpty ? ' · $_ipStatusMessage' : ''}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1E3A8A),
                    ),
                  ),
                ),
                InkWell(
                  onTap: () {
                    final cleanIp = assignedIp.split(':').first.trim();
                    Clipboard.setData(ClipboardData(text: cleanIp));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Whitelist IP $cleanIp copied!'),
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  },
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Icon(Icons.copy_rounded, size: 14, color: Color(0xFF1D4ED8)),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _readOnlyField(String text) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    decoration: BoxDecoration(
      color: const Color(0xFFF3F4F6),
      border: Border.all(color: const Color(0xFFD1D5DB)),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 14,
        color: Color(0xFF374151),
        fontWeight: FontWeight.w500,
      ),
    ),
  );

  Widget _buildReviewCard({
    required String title,
    required IconData icon,
    required List<Widget> rows,
  }) {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0xFFE5E7EB)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const BoxDecoration(
              color: Color(0xFFF9FAFB),
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(10),
                topRight: Radius.circular(10),
              ),
            ),
            child: Row(
              children: [
                Icon(icon, size: 14, color: const Color(0xFF6366F1)),
                const SizedBox(width: 6),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF374151),
                  ),
                ),
              ],
            ),
          ),
          ...rows.map(
                (row) => Column(
              children: [
                const Divider(height: 1, color: Color(0xFFE5E7EB)),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  child: row,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _reviewRow(String label, String value) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Text(
        label,
        style: const TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
      ),
      const SizedBox(width: 12),
      Flexible(
        child: Text(
          value,
          textAlign: TextAlign.right,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Color(0xFF111827),
          ),
        ),
      ),
    ],
  );

  Widget _reviewRowWithBadge(
      String label,
      String badgeText,
      Color textColor,
      Color bgColor,
      ) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Text(
        label,
        style: const TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
      ),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: textColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
            Text(
              badgeText,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _sectionLabel(String text) => Text(
    text,
    style: const TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w500,
      color: Color(0xFF374151),
    ),
  );

  InputDecoration _inputDecoration(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF9CA3AF)),
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
    ),
  );

  InputDecoration _inputDecorationWithSuffix(String hint, Widget suffix) =>
      InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF9CA3AF)),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        suffixIcon: Padding(
          padding: const EdgeInsets.only(right: 12),
          child: suffix,
        ),
        suffixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
        ),
      );
}

// ── DOB auto-formatter ─────────────────────────────────────────────────────────
class _DobInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue,
      TextEditingValue newValue,
      ) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    final buffer = StringBuffer();
    for (int i = 0; i < digits.length && i < 8; i++) {
      if (i == 2 || i == 4) buffer.write('/');
      buffer.write(digits[i]);
    }
    final formatted = buffer.toString();
    return newValue.copyWith(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}