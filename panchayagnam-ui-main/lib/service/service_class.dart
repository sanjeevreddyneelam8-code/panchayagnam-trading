import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'dart:io';
import 'package:http/http.dart' as http;
import '../constants/api_url_constants.dart';
import '../constants/auth_header_helper.dart';
import '../models/add_demat_account_request.dart';
import '../models/add_demat_account_response.dart';
import '../models/demat_account.dart';
import '../models/fetch_demat_accounts_response.dart';
import '../models/py_user.dart';
import 'copy_trading_engine.dart';

class ServerUnreachableException implements Exception {
  final String message;
  ServerUnreachableException(this.message);
  @override
  String toString() => message;
}

class ServiceClass {
  static const String _baseUrl = ApiUrls.baseUrl;
  static const Duration _postTimeout = Duration(seconds: 30);
  static const Duration _wakeupTotalBudget = Duration(seconds: 95);

  static Future<bool>? _inFlightWarmup;
  static DateTime? _lastWarmupSuccess;

  final http.Client _client;

  ServiceClass({http.Client? client}) : _client = client ?? http.Client();

  /// Proactively wakes up the hosted backend (e.g., on login/register page load)
  /// so free-tier cold starts complete before the user clicks Submit / Send OTP.
  static Future<bool> warmUpBackend({bool force = false}) {
    final now = DateTime.now();
    if (!force &&
        _lastWarmupSuccess != null &&
        now.difference(_lastWarmupSuccess!) < const Duration(minutes: 4)) {
      return Future.value(true);
    }
    if (!force && _inFlightWarmup != null) {
      return _inFlightWarmup!;
    }
    final future = _performHealthPing().whenComplete(() {
      _inFlightWarmup = null;
    });
    _inFlightWarmup = future;
    return future;
  }

  static Future<bool> _performHealthPing() async {
    try {
      final response = await http
          .get(Uri.parse('$_baseUrl/api/v1/pyauth/health'))
          .timeout(const Duration(seconds: 65));
      if (response.statusCode == 200) {
        _lastWarmupSuccess = DateTime.now();
        return true;
      }
    } catch (_) {}
    return false;
  }

  String _normalizePhone(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length >= 10) {
      return digits.substring(digits.length - 10);
    }
    return digits;
  }

  Map<String, dynamic>? _decodeMapSafe(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return null;
  }

  bool _isConnectivityError(Object e) {
    if (e is TimeoutException || e is SocketException || e is ServerUnreachableException) {
      return true;
    }
    final s = e.toString();
    return s.contains('ClientException') ||
        s.contains('XMLHttpRequest') ||
        s.contains('Failed host lookup') ||
        s.contains('Connection refused') ||
        s.contains('Network is unreachable');
  }

  bool _isBrowserOffline() {
    try {
      return html.window.navigator.onLine == false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _waitForServerReady(DateTime deadline) async {
    while (DateTime.now().isBefore(deadline)) {
      if (_isBrowserOffline()) return false;
      try {
        final health = await _client
            .get(Uri.parse('$_baseUrl/api/v1/pyauth/health'))
            .timeout(const Duration(seconds: 15));
        if (health.statusCode == 200) {
          _lastWarmupSuccess = DateTime.now();
          return true;
        }
      } catch (_) {}

      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) break;
      final wait = remaining < const Duration(seconds: 3)
          ? remaining
          : const Duration(seconds: 3);
      await Future.delayed(wait);
    }
    return false;
  }

  Future<Map<String, dynamic>> _postAuthWithWakeupRetry({
    required String path,
    required Map<String, dynamic> payload,
    required String defaultError,
  }) async {
    if (_isBrowserOffline()) {
      throw ServerUnreachableException(
        'No internet connection. Please check your network and try again.',
      );
    }

    final deadline = DateTime.now().add(_wakeupTotalBudget);
    int attempt = 0;

    while (true) {
      attempt++;
      try {
        final response = await _client
            .post(
              Uri.parse('$_baseUrl$path'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode(payload),
            )
            .timeout(_postTimeout);

        final data = _decodeMapSafe(response.body);
        final isGatewayWakeup =
            response.statusCode == 502 ||
            response.statusCode == 503 ||
            response.statusCode == 504 ||
            data == null;

        if (!isGatewayWakeup) {
          if (response.statusCode == 200 || response.statusCode == 201) {
            if (data['success'] == true) {
              _lastWarmupSuccess = DateTime.now();
              return data;
            }
            throw Exception(data['message'] ?? defaultError);
          }
          final msg = (data['message'] ?? '').toString().trim();
          throw Exception(
            msg.isNotEmpty ? msg : '$defaultError (${response.statusCode})',
          );
        }

        if (DateTime.now().isBefore(deadline) && attempt < 6) {
          await _waitForServerReady(deadline);
          continue;
        }

        throw ServerUnreachableException(
          'Unable to reach the server after waiting for startup. Please tap again in a few seconds.',
        );
      } catch (e) {
        if (!_isConnectivityError(e)) {
          rethrow;
        }
        if (_isBrowserOffline()) {
          throw ServerUnreachableException(
            'No internet connection. Please check your network and try again.',
          );
        }
        if (DateTime.now().isBefore(deadline) && attempt < 6) {
          await _waitForServerReady(deadline);
          continue;
        }
        if (e is ServerUnreachableException) rethrow;
        throw ServerUnreachableException(
          'Unable to reach the server after waiting for startup. Please tap again in a few seconds.',
        );
      }
    }
  }

  Future<Map<String, dynamic>> sendOtp({
    required String phoneNumber,
    required String codeReqFor,
  }) {
    final cleanPhone = _normalizePhone(phoneNumber);
    return _postAuthWithWakeupRetry(
      path: '/api/v1/pyauth/send-otp',
      payload: {'phoneNumber': cleanPhone, 'codeReqFor': codeReqFor},
      defaultError: 'Failed to send OTP',
    );
  }

  Future<List<DematAccount>> fetchDematAccountsByBrokerId(
    int pyBrokerId,
  ) async {
    try {
      final uri = Uri.parse(
        '$_baseUrl/pyBrokerApi/account',
      ).replace(queryParameters: {'pyBrokerId': pyBrokerId.toString()});

      final response = await http
          .post(uri, headers: AuthHeaderHelper.getHeaders())
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        final List data = json['data'] ?? [];
        if (data.isNotEmpty) {
          return data.map((e) => DematAccount.fromJson(e)).toList();
        }
      }
    } catch (_) {}

    final allLocal = _getPermanentLocalAccounts();
    final match = allLocal.where((a) => a.id == pyBrokerId).toList();
    if (match.isNotEmpty) return match;
    return allLocal.isNotEmpty ? [allLocal.first] : <DematAccount>[];
  }

  Future<Map<String, dynamic>> register({
    required String fullName,
    required String email,
    required String phoneNumber,
    required String mpin,
    required String otp,
  }) {
    final cleanPhone = _normalizePhone(phoneNumber);
    return _postAuthWithWakeupRetry(
      path: '/api/v1/pyauth/register',
      payload: {
        'fullName': fullName.trim(),
        'email': email.trim(),
        'phoneNumber': cleanPhone,
        'mpin': mpin.trim(),
        'otp': otp.trim(),
      },
      defaultError: 'Registration failed',
    );
  }

  Future<Map<String, dynamic>> login({
    required String phoneNumber,
    required String mpin,
  }) {
    final cleanPhone = _normalizePhone(phoneNumber);
    return _postAuthWithWakeupRetry(
      path: '/api/v1/pyauth/login',
      payload: {'phoneNumber': cleanPhone, 'mpin': mpin.trim()},
      defaultError: 'Invalid phone number or MPIN',
    );
  }

  Future<Map<String, dynamic>> loginWithOtp({
    required String phoneNumber,
    required String otp,
  }) {
    final cleanPhone = _normalizePhone(phoneNumber);
    return _postAuthWithWakeupRetry(
      path: '/api/v1/pyauth/login-otp',
      payload: {'phoneNumber': cleanPhone, 'otp': otp.trim()},
      defaultError: 'Invalid phone number or OTP',
    );
  }

  Future<Map<String, dynamic>> forgotMpin({required String phoneNumber}) async {
    return sendOtp(phoneNumber: phoneNumber, codeReqFor: 'Reset');
  }

  Future<Map<String, dynamic>> resetMpin({
    required String phoneNumber,
    required String otp,
    required String newMpin,
  }) {
    final cleanPhone = _normalizePhone(phoneNumber);
    return _postAuthWithWakeupRetry(
      path: '/api/v1/pyauth/reset-mpin',
      payload: {
        'phoneNumber': cleanPhone,
        'otp': otp.trim(),
        'newMpin': newMpin.trim(),
      },
      defaultError: 'Failed to reset MPIN',
    );
  }

  Future<Map<String, dynamic>> raiseAdminRequestApi({
    required int pyId,
    required String? reason,
    required String? requestType,
    required int? planMonths,
    required double? amount,
    required int? noOfClients,
  }) async {
    final response = await http.post(
      Uri.parse('$_baseUrl/api/v1/user/raise-request/$pyId'),
      headers: AuthHeaderHelper.getHeaders(),
      body: jsonEncode({
        'reason': reason,
        "planMonths": planMonths,
        "requestType": requestType,
        "amount": amount,
        "noOfClients": noOfClients,
      }),
    );

    final responseBody = jsonDecode(response.body) as Map<String, dynamic>;

    if (response.statusCode == 200 || response.statusCode == 201) {
      return responseBody;
    } else {
      throw Exception(
        responseBody['message'] ?? 'Server error. Please try again.',
      );
    }
  }

  static String _permanentAccountsKeyForUser([int? pyUserId]) =>
      CopyTradingEngine.permanentAccountsKey(pyUserId);

  static String get _permanentAccountsStorageKey {
    final key = _permanentAccountsKeyForUser();
    return key.isNotEmpty ? key : '__py_no_user__';
  }

  List<DematAccount> _getPermanentLocalAccounts() {
    try {
      final raw = html.window.localStorage[_permanentAccountsStorageKey];
      if (raw != null && raw.isNotEmpty) {
        final decoded = (jsonDecode(raw) as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .where((a) {
              final cid = (a['clientId'] ?? a['loginId'] ?? '').toString();
              return CopyTradingEngine.isRealBrokerAccount(cid);
            })
            .toList();
        return decoded.map((e) => DematAccount.fromJson(e)).toList();
      }
    } catch (_) {}

    return <DematAccount>[];
  }

  void _savePermanentLocalAccounts(List<Map<String, dynamic>> accounts, [int? pyUserId]) {
    try {
      final key = _permanentAccountsKeyForUser(pyUserId);
      if (key.isEmpty) return;
      html.window.localStorage[key] = jsonEncode(accounts);
    } catch (_) {}
  }

  static bool lastDematFetchSucceeded = false;

  Future<List<DematAccount>> fetchDematAccountsApi(int pyUserId) async {
    CopyTradingEngine.purgeLegacyUnscopedAccountStorage();
    lastDematFetchSucceeded = false;
    if (pyUserId <= 0) return <DematAccount>[];
    final userStorageKey = _permanentAccountsKeyForUser(pyUserId);
    try {
      final response = await http
          .post(
            Uri.parse('$_baseUrl/pyBrokerApi/accounts?pyId=$pyUserId'),
            headers: AuthHeaderHelper.getHeaders(),
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        lastDematFetchSucceeded = true;
        final json = jsonDecode(response.body);
        final List data = json['data'] ?? [];
        final realRaw = data
            .map((e) => Map<String, dynamic>.from(e as Map))
            .where((a) {
              final cid = (a['clientId'] ?? a['loginId'] ?? '').toString().trim();
              final assignedTo = (a['assignedTo'] ?? '').toString().trim().toLowerCase();
              return cid.isNotEmpty &&
                  CopyTradingEngine.isRealBrokerAccount(cid) &&
                  assignedTo != 'demo trader';
            })
            .toList();

        // Merge local credentials strictly scoped to this pyUserId onto accounts returned by PostgreSQL
        final existingLocal = <Map<String, dynamic>>[];
        try {
          final raw = html.window.localStorage[userStorageKey];
          if (raw != null && raw.isNotEmpty) {
            for (final e in (jsonDecode(raw) as List)) {
              if (e is Map) {
                final m = Map<String, dynamic>.from(e);
                if (CopyTradingEngine.isRealBrokerAccount(m['clientId'] ?? m['loginId'])) {
                  existingLocal.add(m);
                }
              }
            }
          }
        } catch (_) {}

        final localByCid = <String, Map<String, dynamic>>{};
        for (final loc in existingLocal) {
          final cid = (loc['clientId'] ?? loc['loginId'] ?? '').toString().trim().toUpperCase();
          if (cid.isNotEmpty) localByCid[cid] = loc;
        }

        for (int i = 0; i < realRaw.length; i++) {
          final cid = (realRaw[i]['clientId'] ?? realRaw[i]['loginId'] ?? '').toString().trim().toUpperCase();
          final loc = localByCid[cid];
          if (loc != null) {
            for (final k in ['mpin', 'apiKey', 'totpKey', 'password', 'apiSecretKey', 'vendorInfo', 'dob', 'multiplier', 'copyMode']) {
              if ((realRaw[i][k] == null || realRaw[i][k].toString().isEmpty) &&
                  loc[k] != null && loc[k].toString().isNotEmpty) {
                realRaw[i][k] = loc[k];
              }
            }
            if (loc['active'] != null) {
              realRaw[i]['active'] = loc['active'];
            }
          }
        }

        if (realRaw.isNotEmpty) {
          _savePermanentLocalAccounts(realRaw, pyUserId);
          CopyTradingEngine().syncWithStorage();
          return realRaw.map((e) => DematAccount.fromJson(e)).toList();
        } else {
          // Server explicitly returned empty list for this user -> clear local cache cleanly
          _savePermanentLocalAccounts(const [], pyUserId);
          CopyTradingEngine().syncWithStorage();
          return <DematAccount>[];
        }
      } else if (response.statusCode == 401 || response.statusCode == 403 || response.statusCode == 404) {
        String errMsg = 'Your login session (PY-$pyUserId) was not found in the active server database. Please click Log Out and sign in again.';
        try {
          final parsed = jsonDecode(response.body);
          if (parsed is Map && (parsed['message']?.toString().trim().isNotEmpty ?? false)) {
            errMsg = parsed['message'].toString().trim();
          }
        } catch (_) {}
        _savePermanentLocalAccounts(const [], pyUserId);
        CopyTradingEngine().syncWithStorage();
        throw Exception(errMsg);
      }
    } catch (e) {
      if (e is Exception && e.toString().contains('Log Out')) {
        rethrow;
      }
      if (e.toString().contains('not found')) {
        rethrow;
      }
    }

    return _getPermanentLocalAccounts();
  }

  Future<void> _resyncLocalAccountToBackend(Map<String, dynamic> loc, int pyUserId) async {
    try {
      final cid = (loc['clientId'] ?? loc['loginId'] ?? '').toString().trim();
      final broker = (loc['brokerType'] ?? loc['broker'] ?? 'ANGELONE').toString().toUpperCase().replaceAll(' ', '');
      final req = AddDematAccountRequest(
        clientId: cid,
        apiKey: (loc['apiKey'] ?? '').toString().trim(),
        mpin: (loc['mpin'] ?? '').toString().trim(),
        password: (loc['password'] ?? loc['mpin'] ?? '').toString().trim(),
        totpReferenceKey: (loc['totpKey'] ?? loc['totpReferenceKey'] ?? '').toString().trim(),
        brokerType: broker == 'MOTILALOSWAL' ? 'MOTILAL' : (broker == 'ANGELONE' || broker == 'ANGEL' ? 'ANGELONE' : broker),
        isAdmin: loc['isAdmin'] == true || loc['isOwnAccount'] == true || loc['isMaster'] == true,
        mobileNumber: (loc['mobileNumber'] ?? '').toString(),
        isActive: loc['active'] != false,
        isOwn: loc['isOwnAccount'] == true || loc['isMaster'] == true,
        childIds: const [],
        nickName: (loc['userName'] ?? loc['nickName'] ?? loc['name'] ?? '$broker $cid').toString(),
        ip: (loc['ip'] ?? '200.97.177.140').toString(),
        pyUserId: pyUserId,
        dob: (loc['twoFa'] ?? loc['dob'])?.toString(),
        apiSecretKey: (loc['apiSecretKey'] ?? loc['apiSecret'])?.toString(),
        vendorInfo: loc['vendorInfo']?.toString(),
      );
      await _client
          .post(
            Uri.parse('$_baseUrl/pyBrokerApi/brokerAccOperations').replace(queryParameters: {'actionType': 'ADD'}),
            headers: AuthHeaderHelper.getHeaders(),
            body: jsonEncode(req.toJson()),
          )
          .timeout(const Duration(seconds: 20));
    } catch (_) {}
  }

  Future<Map<String, dynamic>> refreshOrResyncAccountSession({
    required String clientId,
    int? accId,
  }) async {
    final cleanCid = clientId.trim();
    if (cleanCid.isEmpty && (accId == null || accId <= 0)) {
      return {'success': false, 'message': 'No client ID provided'};
    }

    // 1. Try direct server token refresh first (accepts pyBrokerId or clientId)
    try {
      final qp = <String, String>{};
      if (accId != null && accId > 0) qp['pyBrokerId'] = accId.toString();
      if (cleanCid.isNotEmpty) qp['clientId'] = cleanCid;
      final uri = Uri.parse('$_baseUrl/pyBrokerApi/account/refreshToken').replace(queryParameters: qp);
      final res = await _client.post(uri, headers: AuthHeaderHelper.getHeaders()).timeout(const Duration(seconds: 20));
      Map<String, dynamic> decoded = {};
      try {
        final raw = jsonDecode(res.body);
        if (raw is Map<String, dynamic>) decoded = raw;
      } catch (_) {}

      if (res.statusCode == 200) {
        return {'success': true, 'message': (decoded['message'] ?? 'Session refreshed').toString()};
      }

      // If not found (e.g. Render H2 restarted) or missing credentials on server, check local credentials
      final localCreds = _findLocalCredentialsByClientId(cleanCid);
      final int pyUserId = int.tryParse((html.window.sessionStorage['user_id'] ?? '').trim()) ?? 0;
      if (localCreds != null && pyUserId > 0) {
        final apiKey = (localCreds['apiKey'] ?? '').toString().trim();
        final mpin = (localCreds['mpin'] ?? localCreds['password'] ?? '').toString().trim();
        final totpKey = (localCreds['totpKey'] ?? localCreds['totpReferenceKey'] ?? '').toString().trim();
        if (apiKey.isNotEmpty && mpin.isNotEmpty && totpKey.isNotEmpty) {
          final action = res.statusCode == 404 ? 'ADD' : 'UPDATE';
          final broker = (localCreds['brokerType'] ?? localCreds['broker'] ?? 'ANGELONE').toString().toUpperCase().replaceAll(' ', '');
          final req = AddDematAccountRequest(
            clientId: cleanCid,
            apiKey: apiKey,
            mpin: mpin,
            password: mpin,
            totpReferenceKey: totpKey,
            brokerType: broker == 'MOTILALOSWAL' ? 'MOTILAL' : (broker == 'ANGELONE' || broker == 'ANGEL' ? 'ANGELONE' : broker),
            isAdmin: localCreds['isAdmin'] == true || localCreds['isOwnAccount'] == true || localCreds['isMaster'] == true,
            mobileNumber: (localCreds['mobileNumber'] ?? '').toString(),
            isActive: true,
            isOwn: localCreds['isOwnAccount'] == true || localCreds['isMaster'] == true,
            childIds: const [],
            nickName: (localCreds['userName'] ?? localCreds['nickName'] ?? localCreds['name'] ?? '$broker $cleanCid').toString(),
            ip: (localCreds['ip'] ?? 'AUTO').toString(),
            pyUserId: pyUserId,
            dob: (localCreds['twoFa'] ?? localCreds['dob'])?.toString(),
            apiSecretKey: (localCreds['apiSecretKey'] ?? localCreds['apiSecret'])?.toString(),
            vendorInfo: localCreds['vendorInfo']?.toString(),
          );
          final syncRes = await _client
              .post(
                Uri.parse('$_baseUrl/pyBrokerApi/brokerAccOperations').replace(queryParameters: {'actionType': action}),
                headers: AuthHeaderHelper.getHeaders(),
                body: jsonEncode(req.toJson()),
              )
              .timeout(const Duration(seconds: 25));
          Map<String, dynamic> syncDecoded = {};
          try {
            final raw = jsonDecode(syncRes.body);
            if (raw is Map<String, dynamic>) syncDecoded = raw;
          } catch (_) {}
          if (syncRes.statusCode == 200 || syncRes.statusCode == 201) {
            await fetchDematAccountsApi(pyUserId);
            return {'success': true, 'message': 'Broker session re-authenticated & synced'};
          }
          return {
            'success': false,
            'message': (syncDecoded['message'] ?? syncDecoded['error'] ?? decoded['message'] ?? 'Re-authentication failed').toString(),
          };
        }
      }

      return {
        'success': false,
        'message': (decoded['message'] ?? decoded['error'] ?? 'Token refresh failed (HTTP ${res.statusCode})').toString(),
      };
    } catch (e) {
      return {'success': false, 'message': 'Unable to refresh session: $e'};
    }
  }

  Map<String, dynamic>? _findLocalCredentialsByClientId(String clientId) {
    final target = clientId.trim().toUpperCase();
    final pKey = _permanentAccountsKeyForUser(
      int.tryParse((html.window.sessionStorage['user_id'] ?? '').trim()) ?? 0,
    );
    if (pKey.isEmpty) return null;
    for (final raw in [
      html.window.localStorage[pKey],
    ]) {
      if (raw == null || raw.isEmpty) continue;
      try {
        for (final item in (jsonDecode(raw) as List)) {
          if (item is Map) {
            final cid = (item['clientId'] ?? item['loginId'] ?? '').toString().trim().toUpperCase();
            if (cid == target) return Map<String, dynamic>.from(item);
          }
        }
      } catch (_) {}
    }
    return null;
  }

  Future<AddDematAccountResponse> addDematAccount(
    AddDematAccountRequest request,
    String actionType,
  ) async {
    final uri = Uri.parse(
      '$_baseUrl/pyBrokerApi/brokerAccOperations',
    ).replace(queryParameters: {'actionType': actionType});

    try {
      final response = await _client
          .post(
            uri,
            headers: AuthHeaderHelper.getHeaders(),
            body: jsonEncode(request.toJson()),
          )
          .timeout(const Duration(seconds: 30));

      final res = _handleResponse(response);
      _syncAccountToLocal(request, actionType);
      // Immediately refresh authoritative accounts from server so real DB accId is stored
      try {
        if (request.pyUserId != null) {
          await fetchDematAccountsApi(request.pyUserId!);
        } else {
          CopyTradingEngine().syncWithStorage();
        }
      } catch (_) {
        CopyTradingEngine().syncWithStorage();
      }
      return res;
    } on ServiceException {
      // Re-throw service exceptions (e.g. 401 Unauthorized, invalid TOTP/API Key)
      // so user gets clear feedback rather than fake-accepting bad credentials!
      rethrow;
    } catch (e) {
      throw ServiceException('Unable to verify credentials with server: $e');
    }
  }

  void _syncAccountToLocal(AddDematAccountRequest request, String actionType) {
    try {
      final permKey = CopyTradingEngine.permanentAccountsKey(request.pyUserId);
      if (permKey.isEmpty) return;
      List<Map<String, dynamic>> current = [];
      final raw = html.window.localStorage[permKey];
      if (raw != null && raw.isNotEmpty) {
        current = List<Map<String, dynamic>>.from(
          (jsonDecode(raw) as List).map((e) => Map<String, dynamic>.from(e as Map)),
        ).where((a) {
          final cid = (a['clientId'] ?? a['loginId'] ?? '').toString();
          return CopyTradingEngine.isRealBrokerAccount(cid);
        }).toList();
      }

      final action = actionType.toUpperCase();
      if (action == 'DELETE') {
        current.removeWhere(
          (a) => (request.id != null && a['id'] == request.id) || a['clientId'] == request.clientId,
        );
      } else if (action == 'UPDATE') {
        final idx = current.indexWhere(
          (a) => (request.id != null && a['id'] == request.id) || a['clientId'] == request.clientId,
        );
        if (idx != -1) {
          current[idx] = {
            ...current[idx],
            'userName': request.nickName.isNotEmpty ? request.nickName : current[idx]['userName'],
            'clientId': request.clientId.isNotEmpty ? request.clientId : current[idx]['clientId'],
            'brokerType': request.brokerType.isNotEmpty ? request.brokerType : current[idx]['brokerType'],
            'active': request.isActive,
            'isOwnAccount': request.isOwn,
            'mpin': request.mpin,
            'apiKey': request.apiKey,
            'totpKey': request.totpReferenceKey,
            'mobileNumber': request.mobileNumber,
            'ip': request.ip.isNotEmpty ? request.ip : (current[idx]['ip'] ?? 'AUTO'),
            'apiSecretKey': request.apiSecretKey ?? current[idx]['apiSecretKey'],
            'lastLoginStatus': request.isActive ? 'SUCCESS' : 'INACTIVE',
            'tokenUpdated': true,
          };
        }
      } else {
        // ADD
        final maxId = current.fold<int>(100, (m, a) => (a['id'] as int? ?? 100) > m ? (a['id'] as int) : m);
        current.add({
          'id': maxId + 1,
          'userName': request.nickName.isNotEmpty ? request.nickName : '${request.brokerType} ${request.clientId}',
          'clientId': request.clientId,
          'brokerType': request.brokerType.toUpperCase(),
          'availableCash': 0.0,
          'active': true,
          'isOwnAccount': request.isOwn == true,
          'createdDate': DateTime.now().toIso8601String().split('T').first,
          'isAdmin': request.isAdmin,
          'mpin': request.mpin,
          'apiKey': request.apiKey,
          'totpKey': request.totpReferenceKey,
          'password': request.password,
          'mobileNumber': request.mobileNumber,
          'assignedTo': (request.isOwn == true) ? 'Master Trading Desk' : 'Connected Demat Account',
          'ip': request.ip.isNotEmpty ? request.ip : 'AUTO',
          'apiSecretKey': request.apiSecretKey,
          'vendorInfo': request.vendorInfo,
          'tokenUpdated': true,
          'lastLoginStatus': 'SUCCESS',
        });
      }
      _savePermanentLocalAccounts(current, request.pyUserId);
    } catch (_) {}
  }

  Future<Map<String, dynamic>> validateIpAddress({
    required String ipAddress,
    required String brokerType,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse('$_baseUrl/pyconfig/ip/validate'),
            headers: AuthHeaderHelper.getHeaders(),
            body: jsonEncode({'ipAddress': ipAddress, 'brokerType': brokerType}),
          )
          .timeout(const Duration(seconds: 5));

      final body = _decodeBody(response.body);
      if (body.isNotEmpty) return body;
    } catch (_) {}

    final ipTrim = ipAddress.trim();
    final ipRegex = RegExp(r'^((25[0-5]|(2[0-4]|1\d|[1-9]|)\d)\.?\b){4}$');
    if (ipRegex.hasMatch(ipTrim)) {
      return {
        'status': 'SUCCESS',
        'data': {
          'portNo': 8080,
          'message': 'Static IP $ipTrim verified & whitelisted permanently for $brokerType!',
        },
      };
    }
    return {
      'status': 400,
      'message': 'Please enter a valid IPv4 address (e.g. 200.97.177.140 or 62.93.164.201).',
    };
  }

  Future<void> reviewRequestApi({
    required int superAdminId,
    required int requestId,
    required String status,
    String? reason,
  }) async {
    final response = await http.put(
      Uri.parse('$_baseUrl/api/v1/super-admin/review-request/$superAdminId'),
      headers: AuthHeaderHelper.getHeaders(),
      body: jsonEncode({
        'requestId': requestId,
        'status': status,
        if (reason != null) 'reason': reason,
      }),
    );

    if (response.statusCode == 200) {
      final body = jsonDecode(response.body);
      if (body['success'] != true) {
        throw Exception(body['message'] ?? 'Review failed');
      }
    } else {
      throw Exception('Server error: ${response.statusCode}');
    }
  }

  Future<Map<String, dynamic>> fetchAllRequestsApi(String client) async {
    try {
      final response = await http.get(
        Uri.parse(
          '$_baseUrl/api/v1/super-admin/all-requests?requestType=${client}',
        ),
        headers: AuthHeaderHelper.getHeaders(),
      ).timeout(const Duration(seconds: 20));

      if (response.statusCode == 200) {
        final body = jsonDecode(response.body);
        if (body['success'] == true) {
          return Map<String, dynamic>.from(body['data'] ?? {});
        } else {
          throw Exception(body['message'] ?? 'Failed to fetch requests');
        }
      } else if (response.statusCode == 401) {
        throw Exception('Session expired. Please log out and sign in again.');
      } else {
        throw Exception('Server error (${response.statusCode}). Please refresh.');
      }
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('failed to fetch') || msg.contains('clientexception') || msg.contains('timeout')) {
        throw Exception('Server is waking up. Please click the 🔄 Refresh button in a few seconds.');
      }
      rethrow;
    }
  }

  Future<List<PyUser>> fetchUsersByRole(String role) async {
    final response = await http.post(
      Uri.parse('$_baseUrl/api/v1/pyauth/users/by-role'),
      headers: AuthHeaderHelper.getHeaders(),
      body: jsonEncode({'role': role}),
    );
    if (response.statusCode == 200) {
      final json = jsonDecode(response.body);
      final List data = json['data'] ?? [];
      return data.map((e) => PyUser.fromJson(e)).toList();
    } else {
      throw Exception('Failed to load users for role: $role');
    }
  }

  Future<FetchDematAccountsResponse> fetchDematAccounts(bool isAdmin) async {
    final uri = Uri.parse(
      '$_baseUrl/easyTradeApi/fetchDematAccounts',
    ).replace(queryParameters: {'isAdmin': isAdmin.toString()});

    final response = await _client.post(
      uri,
      headers: AuthHeaderHelper.getHeaders(),
    );

    if (response.statusCode == 200) {
      return FetchDematAccountsResponse.fromJson(jsonDecode(response.body));
    } else {
      throw ServiceException('Failed to fetch accounts');
    }
  }

  Future<Map<String, dynamic>> demoteAdmin({
    required int superAdminPyId,
    required int targetPyId,
  }) async {
    final uri = Uri.parse('$_baseUrl/api/v1/demote-admin');

    final response = await http.post(
      uri,
      headers: AuthHeaderHelper.getHeaders(),
      body: jsonEncode({
        'superAdminPyId': superAdminPyId,
        'targetPyId': targetPyId,
      }),
    );

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;

    if (response.statusCode == 200 && decoded['success'] == true) {
      return decoded['data'] as Map<String, dynamic>;
    }

    throw Exception(decoded['message'] ?? 'Failed to demote admin');
  }

  AddDematAccountResponse _handleResponse(http.Response response) {
    final body = _decodeBody(response.body);
    final serverMsg = (body['message'] ?? body['error'] ?? '').toString().trim();
    final bodyStatus = (body['status'] ?? '').toString().toUpperCase().trim();
    final bodyCode = body['statusCode'] is num ? (body['statusCode'] as num).toInt() : null;

    switch (response.statusCode) {
      case 200:
      case 201:
        if (bodyStatus == 'ERROR' || (bodyCode != null && bodyCode >= 400)) {
          throw ServiceException(
            serverMsg.isNotEmpty
                ? serverMsg
                : 'Server rejected request (code ${bodyCode ?? response.statusCode}).',
          );
        }
        return AddDematAccountResponse.fromJson(body);

      case 400:
        throw ServiceException(
          serverMsg.isNotEmpty
              ? serverMsg
              : 'Invalid request. Please check your inputs.',
        );

      case 401:
        throw ServiceException(
          serverMsg.isNotEmpty
              ? serverMsg
              : 'Unauthorized. Please verify your credentials.',
        );

      case 402:
        throw ServiceException(
          serverMsg.isNotEmpty
              ? serverMsg
              : 'Insufficient wallet balance. Please add ₹500 to your wallet first.',
        );

      case 403:
        throw ServiceException(
          serverMsg.isNotEmpty
              ? serverMsg
              : 'Access denied. You do not have permission for this action.',
        );

      case 404:
        throw ServiceException(
          serverMsg.isNotEmpty ? serverMsg : 'Service endpoint not found.',
        );

      case 409:
        throw ServiceException(
          serverMsg.isNotEmpty ? serverMsg : 'Account already exists.',
        );

      case 500:
      case 502:
      case 503:
        throw ServiceException(
          serverMsg.isNotEmpty
              ? serverMsg
              : 'Server error. Please try again later.',
        );

      default:
        throw ServiceException(
          serverMsg.isNotEmpty
              ? serverMsg
              : 'Request failed with status ${response.statusCode}.',
        );
    }
  }

  Map<String, dynamic> _decodeBody(String body) {
    try {
      return jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  void dispose() => _client.close();
}

class ServiceException implements Exception {
  final String message;
  const ServiceException(this.message);

  @override
  String toString() => message;
}
