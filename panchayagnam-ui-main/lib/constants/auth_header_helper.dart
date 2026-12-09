import 'dart:html' as html;
import '../app_route/user_session.dart';

class AuthHeaderHelper {
  /// Returns standard headers including Authorization: Bearer <token> if available.
  static Map<String, String> getHeaders({Map<String, String>? extraHeaders}) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

    String token = '';
    try {
      token = (html.window.sessionStorage['auth_token'] ?? '').trim();
    } catch (_) {
      // Fallback for non-web environments or storage unavailability
    }
    if (token.isEmpty) {
      token = UserSession().token.trim();
    }

    if (token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    if (extraHeaders != null) {
      headers.addAll(extraHeaders);
    }

    return headers;
  }
}
