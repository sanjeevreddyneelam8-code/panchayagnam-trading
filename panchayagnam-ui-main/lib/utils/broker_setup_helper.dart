import '../constants/api_url_constants.dart';

/// Guided setup metadata & cheat-sheet details for each supported broker.
class BrokerSetupGuide {
  final String brokerCode;
  final String displayName;
  final bool usesOAuthPopup;
  final String portalLabel;
  final List<String> quickSteps;
  final List<String> commonMistakes;
  final String? callbackUrl;

  const BrokerSetupGuide({
    required this.brokerCode,
    required this.displayName,
    required this.usesOAuthPopup,
    required this.portalLabel,
    required this.quickSteps,
    required this.commonMistakes,
    this.callbackUrl,
  });
}

/// Shared onboarding guides, pre-submit field validators, and plain-English
/// broker error translations used by the Add/Edit Account & OAuth dialogs.
class BrokerSetupHelper {
  BrokerSetupHelper._();

  static const Set<String> oauthBrokerCodes = {
    'PROFITMART',
    'ZERODHA',
    'UPSTOX',
    'FYERS',
    'FLATTRADE',
    'ALICEBLUE',
    'FIVEPAISA',
    'KOTAKNEO',
    'ICICIDIRECT',
    'HDFCSKY',
    'PAYTMMONEY',
    'GOODWILL',
  };

  static bool isOAuthBroker(String brokerCode) =>
      oauthBrokerCodes.contains(brokerCode.trim().toUpperCase());

  static String callbackUrlFor(String brokerCode) =>
      '${ApiUrls.baseUrl}/api/v1/oauth/callback/${brokerCode.trim().toUpperCase()}';

  static BrokerSetupGuide guideFor({
    required String brokerDisplayName,
    required String brokerCode,
  }) {
    final code = brokerCode.trim().toUpperCase();
    final isOAuth = isOAuthBroker(code);
    final callback = isOAuth ? callbackUrlFor(code) : null;

    switch (code) {
      case 'ANGELONE':
        return const BrokerSetupGuide(
          brokerCode: 'ANGELONE',
          displayName: 'Angel One',
          usesOAuthPopup: false,
          portalLabel: 'smartapi.angelbroking.com -> My Apps',
          quickSteps: [
            'Create an app in SmartAPI -> My Apps and paste ONLY your assigned Static IP.',
            'Go to SmartAPI -> Enable TOTP -> copy the long Secret Key (letters & numbers, not 6 digits).',
            'Enter your 4-digit Angel One login MPIN and SmartAPI Key below.',
          ],
          commonMistakes: [
            'Do NOT paste a 6-digit live OTP code into TOTP Key — it expires every 30 seconds.',
            'Do NOT enter your password in MPIN — use your 4-digit Angel One app PIN.',
            'Repeated wrong MPIN attempts lock Angel One login for 10-12 minutes.',
          ],
        );

      case 'PROFITMART':
        return BrokerSetupGuide(
          brokerCode: 'PROFITMART',
          displayName: 'Profit Mart',
          usesOAuthPopup: true,
          portalLabel: 'profitmax.profitmart.in -> Profile -> API Key',
          callbackUrl: callback,
          quickSteps: [
            'Open ProfitMax -> Profile -> API Key, paste ONLY the Static IP shown below, and click Update.',
            'Copy the exact Redirect URL below (no extra spaces) into the ProfitMax URL field.',
            'Paste the Secret Code shown on ProfitMax Profile -> API Key below (NOT your TOTP key).',
            'Save and complete the 1-click OAuth popup login (or enter TOTP Key + Password for faster reconnect).',
          ],
          commonMistakes: [
            'Do NOT mix up Secret Code (from ProfitMax API Key page) with TOTP Key.',
            'If ProfitMax popup shows "Access Restricted for API Only Users", contact ProfitMart support (020 49119119) to enable Web/OAuth login on your _U ID.',
            'Static IP in ProfitMax must match our server Exit IP exactly or INVALID_IP occurs.',
          ],
        );

      case 'MOTILAL':
        return const BrokerSetupGuide(
          brokerCode: 'MOTILAL',
          displayName: 'Motilal Oswal',
          usesOAuthPopup: false,
          portalLabel: 'invest.motilaloswal.com -> Trading API',
          quickSteps: [
            'Generate API Key & API Secret Key in Motilal Oswal Trading API portal.',
            'Paste ONLY your assigned Static IP in the Motilal API IP field.',
            'Enter Client ID, Password, Base32 TOTP Secret Key, and DOB (dd/MM/yyyy) below.',
          ],
          commonMistakes: [
            'Enter your Motilal Trading Password (not a 4-digit PIN) and exact DOB as on PAN/KYC.',
            'Paste the permanent Base32 TOTP Secret Key, not the 6-digit authenticator code.',
          ],
        );

      case 'DHAN':
        return const BrokerSetupGuide(
          brokerCode: 'DHAN',
          displayName: 'Dhan',
          usesOAuthPopup: false,
          portalLabel: 'web.dhan.co -> Profile -> DhanHQ Trading APIs',
          quickSteps: [
            'Enable TOTP inside DhanHQ Trading APIs and copy your permanent TOTP Secret Key.',
            'Whitelist ONLY your assigned Static IP inside DhanHQ static IP settings.',
            'Enter your Dhan Client ID, 6-digit Dhan PIN, and TOTP Secret Key below.',
          ],
          commonMistakes: [
            'Paste the permanent TOTP Secret Key, not a 6-digit one-time OTP.',
            'Make sure your Dhan 6-digit PIN matches what you use on web.dhan.co.',
          ],
        );

      case 'ZERODHA':
        return BrokerSetupGuide(
          brokerCode: 'ZERODHA',
          displayName: 'Zerodha',
          usesOAuthPopup: true,
          portalLabel: 'developers.kite.trade -> My Apps -> Create App',
          callbackUrl: callback,
          quickSteps: [
            'Open Kite Connect Developer portal -> create an app and paste the Redirect URL below.',
            'If Zerodha asks for Static IP, paste ONLY the assigned Static IP shown below.',
            'Enter your Kite User ID (e.g. AB1234), API Key, and API Secret, then complete OAuth login.',
          ],
          commonMistakes: [
            'Redirect URL must match character-for-character with no trailing space.',
            'Do not paste your API Key into the API Secret box (both keys look similar).',
          ],
        );

      case 'UPSTOX':
        return BrokerSetupGuide(
          brokerCode: 'UPSTOX',
          displayName: 'Upstox',
          usesOAuthPopup: true,
          portalLabel: 'account.upstox.com/developer/apps',
          callbackUrl: callback,
          quickSteps: [
            'Create an app at Upstox Developer Apps and paste the Redirect URL below.',
            'Enter your Primary/Static IP if requested in Upstox app settings.',
            'Paste API Key & API Secret below, save, and sign in via the OAuth popup.',
          ],
          commonMistakes: [
            'Redirect URL must match the exact HTTPS callback link below.',
            'Enter your Upstox UCC / Client ID (not your Panchayagnam PY-ID).',
          ],
        );

      case 'GOODWILL':
        return BrokerSetupGuide(
          brokerCode: 'GOODWILL',
          displayName: 'Good Well',
          usesOAuthPopup: true,
          portalLabel: 'giga.gwcindia.in / Goodwill Developer Portal',
          callbackUrl: callback,
          quickSteps: [
            'Create your API app in Goodwill Developer Portal and paste Redirect URL + Static IP.',
            'Enter Goodwill Client Code, Password/MPIN, App Key, Secret Key, and Base32 TOTP Key.',
          ],
          commonMistakes: [
            'Ensure App Key and Secret Key are not swapped.',
            'Paste the Base32 TOTP Secret Key, not a temporary 6-digit code.',
          ],
        );

      default:
        return BrokerSetupGuide(
          brokerCode: code,
          displayName: brokerDisplayName,
          usesOAuthPopup: isOAuth,
          portalLabel: '$brokerDisplayName Developer API Portal',
          callbackUrl: callback,
          quickSteps: [
            'Open $brokerDisplayName Developer Portal and create your trading API app.',
            if (isOAuth) 'Paste the exact Redirect URL below in your broker app settings.',
            'Whitelist ONLY your assigned Static IP shown below and copy API Key & Secret.',
          ],
          commonMistakes: [
            'Do NOT enter your Panchayagnam PY-ID in the Broker Client ID field.',
            'Remove extra spaces when copying API Key / API Secret.',
          ],
        );
    }
  }

  // ── Instant Pre-Save Validators ────────────────────────────────────────────

  static String? validateBrokerClientId(
    String? value, {
    String brokerLabel = 'Broker',
  }) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Please enter $brokerLabel Client ID';
    }
    if (RegExp(r'^PY-\d+$', caseSensitive: false).hasMatch(trimmed) ||
        trimmed.toUpperCase() == 'NONE') {
      return 'Enter your $brokerLabel Client Code (e.g. U8610001), not your PY-ID';
    }
    if (trimmed.contains(' ')) {
      return 'Client ID cannot contain spaces';
    }
    if (trimmed.length < 3) {
      return 'Client ID looks too short (minimum 3 characters)';
    }
    return null;
  }

  static String? validatePhoneNumber(
    String? value, {
    required bool isUpdate,
    String existingMaskedMobile = '',
  }) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      if (isUpdate && existingMaskedMobile.isNotEmpty) {
        return null;
      }
      return 'Please enter a 10-digit mobile number';
    }
    if (!RegExp(r'^\d{10}$').hasMatch(trimmed)) {
      return 'Phone number must be exactly 10 digits';
    }
    return null;
  }

  static String? validateTotpSecret(
    String? value, {
    required bool required,
    bool isUpdate = false,
    bool hasExisting = false,
  }) {
    final raw = value?.trim() ?? '';
    if (raw.isEmpty) {
      if (!required || (isUpdate && hasExisting)) return null;
      return 'Please enter TOTP Secret Key';
    }

    final compact = raw.replaceAll(RegExp(r'\s+'), '');
    if (RegExp(r'^\d{4,8}$').hasMatch(compact)) {
      return 'You entered a ${compact.length}-digit OTP code. Paste your permanent Base32 TOTP Secret Key (letters & digits from "Enable TOTP").';
    }
    if (compact.toLowerCase().startsWith('http')) {
      return 'Please paste only the Base32 TOTP Secret Key, not a URL.';
    }
    if (!RegExp(r'^[A-Za-z2-7=]+$').hasMatch(compact)) {
      return 'Invalid TOTP Secret format. Only Base32 letters (A-Z) and digits (2-7) are allowed.';
    }
    if (compact.replaceAll('=', '').length < 10) {
      return 'TOTP Secret Key looks too short (usually 16-32 characters).';
    }
    return null;
  }

  static String? validateBrokerMpin(
    String? value, {
    required String brokerCode,
    required bool required,
    bool isUpdate = false,
    bool hasExisting = false,
  }) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      if (!required || (isUpdate && hasExisting)) return null;
      final label = brokerCode == 'MOTILAL'
          ? 'Password'
          : (brokerCode == 'GOODWILL' ? 'Password / MPIN' : 'MPIN');
      return 'Please enter $label';
    }

    if (brokerCode == 'ANGELONE') {
      if (!RegExp(r'^\d{4}$').hasMatch(trimmed)) {
        return 'Angel One MPIN must be exactly 4 digits (e.g. 1234)';
      }
    } else if (brokerCode == 'DHAN') {
      if (!RegExp(r'^\d{4,8}$').hasMatch(trimmed)) {
        return 'Dhan PIN must be 4 to 8 digits';
      }
    } else if (brokerCode != 'MOTILAL' &&
        brokerCode != 'GOODWILL' &&
        brokerCode != 'PROFITMART') {
      // Optional universal PIN
      if (!RegExp(r'^\d{4,8}$').hasMatch(trimmed)) {
        return 'PIN must be 4 to 8 digits';
      }
    }
    return null;
  }

  static String? validateBrokerSecretValue(
    String? value, {
    required String fieldLabel,
    required bool required,
    bool isUpdate = false,
    bool hasExisting = false,
    String? clientIdToCompare,
  }) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      if (!required || (isUpdate && hasExisting)) return null;
      return 'Please enter $fieldLabel';
    }
    if (RegExp(r'\s').hasMatch(trimmed)) {
      return '$fieldLabel cannot contain spaces — check for accidental blank spaces';
    }
    if (trimmed.toLowerCase().startsWith('http')) {
      return 'Do not paste a URL into $fieldLabel — paste only the key itself';
    }
    if (RegExp(r'^\d{6}$').hasMatch(trimmed)) {
      return 'Looks like a 6-digit OTP code. Paste your actual $fieldLabel.';
    }
    if (trimmed.length < 6) {
      return '$fieldLabel looks too short (minimum 6 characters)';
    }
    if (clientIdToCompare != null &&
        clientIdToCompare.trim().isNotEmpty &&
        trimmed.toUpperCase() == clientIdToCompare.trim().toUpperCase()) {
      return '$fieldLabel cannot be the same as your Client ID';
    }
    return null;
  }

  // ── Plain-English Connection Error Translator ──────────────────────────────

  static String formatBrokerConnectionError(
    String rawError, {
    String? brokerCode,
  }) {
    var cleaned = rawError
        .replaceFirst(RegExp(r'^Exception:\s*', caseSensitive: false), '')
        .replaceAll(RegExp(r'^\s*Auth error:\s*', caseSensitive: false), '')
        .trim();

    if (cleaned.isEmpty) {
      return 'Unable to connect right now. Please verify your broker details and try again.';
    }

    final lower = cleaned.toLowerCase();
    final rawBroker = (brokerCode ?? '').toUpperCase().replaceAll(' ', '');
    final broker = rawBroker.contains('PROFITMART')
        ? 'PROFITMART'
        : (rawBroker.contains('ANGEL') ? 'ANGELONE' : rawBroker);

    if (lower.contains('invalid_ip') ||
        lower.contains('ag7002') ||
        lower.contains('not a registered ip') ||
        (lower.contains('invalid') && lower.contains('ip'))) {
      final ipMatch = RegExp(r'(\d{1,3}(?:\.\d{1,3}){3})').firstMatch(cleaned);
      final ipHint = ipMatch != null ? ' (${ipMatch.group(1)})' : '';
      return 'Static IP Mismatch$ipHint: Whitelist ONLY the exact Static IP shown in Panchayagnam${ipMatch != null ? ' (${ipMatch.group(1)})' : ''} inside your broker API portal (remove old/server IPs), then retry.';
    }

    if (lower.contains('mpin attempts exceeded') ||
        lower.contains('reset your mpin')) {
      return 'Broker MPIN Locked: Too many wrong MPIN attempts. Wait 10-12 minutes or reset your MPIN in the broker app, then update it in Edit Account.';
    }

    if (lower.contains('exceeding access rate') ||
        lower.contains('rate limit') ||
        lower.contains('too many requests') ||
        lower.contains('429')) {
      return 'Broker Rate Limit: Too many login requests in a few seconds. Wait 1-2 minutes and try again.';
    }

    if (lower.contains('access restricted for api only')) {
      return 'ProfitMart API-Only Account Restriction: Contact ProfitMart Support (020 49119119) to enable Web/OAuth login for your _U ID, or save TOTP Key + Password for auto-login.';
    }

    if (lower.contains('ab1007') ||
        lower.contains('amx error')) {
      return 'Angel One Rejected Login (AB1007): Usually caused by wrong MPIN/TOTP Secret Key or temporary Angel One server glitch. Wait 2 minutes and verify MPIN (4 digits) + Base32 TOTP Key in Edit Account.';
    }

    if (lower.contains('invalid totp') ||
        lower.contains('totp')) {
      return 'Invalid TOTP Key: Check that you saved your permanent Base32 TOTP Secret Key (not a 6-digit code) in Edit Account.';
    }

    if (lower.contains('insufficient wallet') ||
        lower.contains('wallet balance') ||
        lower.contains('add ₹500')) {
      return cleaned;
    }

    if (lower.contains('already exists') ||
        lower.contains('already connected')) {
      return cleaned;
    }

    if (broker == 'PROFITMART' &&
        (lower.contains('redirect') ||
            lower.contains('secret') ||
            lower.contains('code'))) {
      return 'ProfitMart OAuth Rejected: Check ProfitMax -> Profile -> API Key has exact Redirect URL (${callbackUrlFor('PROFITMART')}) and valid API Secret Code, then retry.';
    }

    return cleaned;
  }
}
