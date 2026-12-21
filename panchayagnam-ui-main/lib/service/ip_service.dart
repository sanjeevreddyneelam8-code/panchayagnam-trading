import 'dart:convert';
import 'package:http/http.dart' as http;
import '../constants/api_url_constants.dart';
import '../constants/auth_header_helper.dart';
import '../models/ip_model.dart';

class IpRepository {
  String _baseUrl = ApiUrls.baseUrl;

  Future<SaveIpResponse> saveIps(List<String> ips) async {
    final uri = Uri.parse('$_baseUrl/pyconfig/ip/save');
    final response = await http.post(
      uri,
      headers: AuthHeaderHelper.getHeaders(),
      body: jsonEncode(ips),
    );
    if (response.statusCode == 200) {
      return SaveIpResponse.fromJson(jsonDecode(response.body));
    }
    throw Exception('Failed to save IPs: ${response.statusCode}');
  }

  // ── Fetch All IPs ───────────────────────────────────────────────────────────
  Future<FetchAllIpsResponse> fetchAllIps() async {
    final uri = Uri.parse('$_baseUrl/pyconfig/ip/all');
    final response = await http.get(uri, headers: AuthHeaderHelper.getHeaders());
    if (response.statusCode == 200) {
      return FetchAllIpsResponse.fromJson(jsonDecode(response.body));
    }
    throw Exception('Failed to fetch IPs: ${response.statusCode}');
  }

  // ── IP Report ───────────────────────────────────────────────────────────────
  Future<IpReportResponse> fetchIpReport() async {
    final uri = Uri.parse('$_baseUrl/pyconfig/ip/report');
    final response = await http.get(uri, headers: AuthHeaderHelper.getHeaders());
    if (response.statusCode == 200) {
      return IpReportResponse.fromJson(jsonDecode(response.body));
    }
    throw Exception('Failed to fetch IP report: ${response.statusCode}');
  }

  // ── Per-Broker Looping Next Static IP ───────────────────────────────────────
  Future<Map<String, dynamic>?> fetchNextIpForBroker(String brokerType, {String? clientId}) async {
    try {
      final cleanBroker = brokerType.trim().isEmpty ? 'ANGELONE' : brokerType.trim().toUpperCase();
      final clientQuery = (clientId != null && clientId.trim().isNotEmpty)
          ? '&clientId=${Uri.encodeComponent(clientId.trim())}'
          : '';
      final uri = Uri.parse('$_baseUrl/pyconfig/ip/next?brokerType=${Uri.encodeComponent(cleanBroker)}$clientQuery');
      final response = await http
          .get(uri, headers: AuthHeaderHelper.getHeaders())
          .timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map && decoded['data'] is Map) {
          return Map<String, dynamic>.from(decoded['data'] as Map);
        }
      }
      return {
        'errorStatus': response.statusCode,
        'ipAddress': '',
      };
    } catch (_) {}
    return null;
  }

  Future<Map<String, dynamic>?> fetchBrokerAllocations() async {
    try {
      final uri = Uri.parse('$_baseUrl/pyconfig/ip/allocations');
      final response = await http
          .get(uri, headers: AuthHeaderHelper.getHeaders())
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map && decoded['data'] is Map) {
          return Map<String, dynamic>.from(decoded['data'] as Map);
        }
      }
    } catch (_) {}
    return null;
  }

  Future<Map<String, dynamic>> verifyProxyCompat({
    required String ipAddress,
    String? brokerType,
    String? expectedWhitelistIp,
  }) async {
    final uri = Uri.parse('$_baseUrl/pyconfig/ip/verify');
    final response = await http
        .post(
          uri,
          headers: AuthHeaderHelper.getHeaders(),
          body: jsonEncode({
            'ipAddress': ipAddress.trim(),
            if (brokerType != null && brokerType.trim().isNotEmpty) 'brokerType': brokerType.trim(),
            if (expectedWhitelistIp != null && expectedWhitelistIp.trim().isNotEmpty)
              'expectedWhitelistIp': expectedWhitelistIp.trim(),
          }),
        )
        .timeout(const Duration(seconds: 20));
    final decoded = jsonDecode(response.body);
    if (decoded is Map) {
      return Map<String, dynamic>.from(decoded);
    }
    throw Exception('Verification failed (${response.statusCode})');
  }

  // ── Delete IP from Pool ─────────────────────────────────────────────────────
  Future<bool> deleteIp(String ip) async {
    try {
      final uri = Uri.parse('$_baseUrl/pyconfig/ip/delete?ip=${Uri.encodeComponent(ip)}');
      final response = await http
          .delete(uri, headers: AuthHeaderHelper.getHeaders())
          .timeout(const Duration(seconds: 8));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> cleanupDuplicateIps() async {
    final uri = Uri.parse('$_baseUrl/pyconfig/ip/cleanup');
    final response = await http
        .post(uri, headers: AuthHeaderHelper.getHeaders())
        .timeout(const Duration(seconds: 15));
    final decoded = jsonDecode(response.body);
    if (response.statusCode == 200 && decoded is Map) {
      return Map<String, dynamic>.from(decoded);
    }
    throw Exception(decoded is Map ? (decoded['message'] ?? 'Cleanup failed') : 'Cleanup failed');
  }

  Future<Map<String, dynamic>> assignIpToClient({
    required String brokerType,
    required String clientId,
    required String ipAddress,
  }) async {
    final uri = Uri.parse('$_baseUrl/pyconfig/ip/allocate');
    final response = await http
        .post(
          uri,
          headers: AuthHeaderHelper.getHeaders(),
          body: jsonEncode({
            'brokerType': brokerType.trim().toUpperCase(),
            'clientId': clientId.trim(),
            'connectionKey': clientId.trim(),
            'ipAddress': ipAddress.trim(),
            'verifyLive': false,
          }),
        )
        .timeout(const Duration(seconds: 12));
    final decoded = jsonDecode(response.body);
    if (response.statusCode == 200 && decoded is Map) {
      return Map<String, dynamic>.from(decoded);
    }
    throw Exception(decoded is Map ? (decoded['message'] ?? 'Assignment failed (${response.statusCode})') : 'Assignment failed (${response.statusCode})');
  }

  // ── Website Proxy Configuration (for Proxy-Seller / 62.93.164.201) ──────────
  Future<Map<String, dynamic>?> fetchIpProxies() async {
    try {
      final uri = Uri.parse('$_baseUrl/pyconfig/ip/proxies');
      final response = await http
          .get(uri, headers: AuthHeaderHelper.getHeaders())
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map && decoded['data'] is Map) {
          return Map<String, dynamic>.from(decoded['data'] as Map);
        }
      }
    } catch (_) {}
    return null;
  }

  Future<Map<String, dynamic>> saveIpProxy({
    required String ipAddress,
    int? proxyPort,
    required String proxyUsername,
    required String proxyPassword,
    required String proxyType,
  }) async {
    final uri = Uri.parse('$_baseUrl/pyconfig/ip/proxy/save');
    final response = await http
        .post(
          uri,
          headers: AuthHeaderHelper.getHeaders(),
          body: jsonEncode({
            'ipAddress': ipAddress.trim(),
            'proxyPort': proxyPort,
            'proxyUsername': proxyUsername.trim(),
            'proxyPassword': proxyPassword,
            'proxyType': proxyType,
          }),
        )
        .timeout(const Duration(seconds: 20));
    final decoded = jsonDecode(response.body);
    if (response.statusCode == 200 && decoded is Map) {
      return Map<String, dynamic>.from(decoded);
    }
    throw Exception(decoded is Map ? (decoded['message'] ?? 'Failed (${response.statusCode})') : 'Failed (${response.statusCode})');
  }

  // ── IP Health ───────────────────────────────────────────────────────────────
  Future<IpHealthResponse> checkIpHealth(List<String> ips) async {
    final uri = Uri.parse('$_baseUrl/pyconfig/ip/health');
    final response = await http.post(
      uri,
      headers: AuthHeaderHelper.getHeaders(),
      body: jsonEncode(ips),
    );
    if (response.statusCode == 200) {
      return IpHealthResponse.fromJson(jsonDecode(response.body));
    }
    throw Exception('Failed to check IP health: ${response.statusCode}');
  }
}
