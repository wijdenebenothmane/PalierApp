import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'i18n.dart';
import 'links.dart';

const _configuredUrl = String.fromEnvironment('API_URL');

/// `--dart-define=API_URL=https://...`. Without it, the web app talks to the server it came from.
String get apiUrl {
  if (_configuredUrl.isNotEmpty) return _configuredUrl;
  if (kIsWeb) return Uri.base.origin;
  return defaultTargetPlatform == TargetPlatform.android ? 'http://10.0.2.2:5180' : 'http://localhost:5180';
}

class ApiException implements Exception {
  ApiException(this.message, {this.status = 0});

  final String message;
  final int status;

  /// The server could not be reached, as opposed to having refused the request.
  bool get isOffline => status == 0;

  @override
  String toString() => message;
}

/// JSON over HTTP, or a file as bytes, with the session attached. Concurrent 401s share a single token refresh.
class ApiClient {
  ApiClient({http.Client? client}) : _http = client ?? http.Client();

  static const _file = 'application/octet-stream';

  /// What a linked account may look at. Everything else is always about whoever is signed in.
  static final _training = RegExp(r'^/api/(board|stats|workouts|plan|exercises|cardio)\b');

  /// Whose training is on screen. Null is one's own, the only one that can be changed.
  Link? viewed;

  final http.Client _http;
  String? accessToken;
  Future<String?> Function()? onRefresh;
  Future<String?>? _refreshing;

  Future<dynamic> get(String path) => _send('GET', path, whose: _whose(path));
  Future<dynamic> post(String path, [Object? body]) => _send('POST', path, body: body ?? const {}, whose: _whose(path));
  Future<dynamic> put(String path, Object body) => _send('PUT', path, body: body, whose: _whose(path));
  Future<dynamic> delete(String path) => _send('DELETE', path, whose: _whose(path));

  Link? _whose(String path) => _training.hasMatch(path) ? viewed : null;

  Future<dynamic> _send(String method, String path, {Object? body, Link? whose, bool retried = false}) async {
    // The server would refuse as well. Said here, it never lands on one's own account by mistake.
    if (whose != null && method != 'GET') {
      throw ApiException(t('Only ${whose.name} can change their profile.', '${whose.name} est la seule personne à pouvoir modifier son profil.'), status: 403);
    }
    final request = http.Request(method, Uri.parse('$apiUrl$path'));
    request.headers['Accept-Language'] = I18n.instance.lang;
    if (accessToken != null) request.headers['Authorization'] = 'Bearer $accessToken';
    if (whose != null) request.headers['X-Profile'] = whose.userId;
    if (body is Uint8List) {
      request.headers['Content-Type'] = _file;
      request.bodyBytes = body;
    } else if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final http.Response response;
    try {
      // Generous: a free host can take the best part of a minute to wake up.
      response = await http.Response.fromStream(await _http.send(request).timeout(const Duration(seconds: 70)));
    } catch (_) {
      throw ApiException(t('Cannot reach the server. It may be waking up: try again in a moment.',
          'Serveur injoignable. Il est peut-être en train de démarrer : réessayez dans un instant.'));
    }

    if (response.statusCode == 401 && !retried && onRefresh != null && !path.startsWith('/api/auth/')) {
      _refreshing ??= onRefresh!().whenComplete(() => _refreshing = null);
      if (await _refreshing != null) return _send(method, path, body: body, whose: whose, retried: true);
    }
    final kind = response.headers['content-type'] ?? '';
    if (response.statusCode < 300 && kind.contains(_file)) return response.bodyBytes;
    final text = utf8.decode(response.bodyBytes);
    if (response.statusCode >= 300) throw ApiException(_message(response.statusCode, text), status: response.statusCode);
    if (text.isEmpty) return null;
    return kind.contains('json') ? jsonDecode(text) : text;
  }

  static String _message(int status, String text) {
    if (status == 429) return t('Too many attempts. Wait a minute.', 'Trop de tentatives. Patientez une minute.');
    try {
      final body = jsonDecode(text) as Map<String, dynamic>;
      if (body['errors'] case final Map errors when errors.isNotEmpty) {
        return errors.values.expand((v) => v is List ? v : [v]).join(' ');
      }
      if (body['detail'] ?? body['title'] case final String message) return message;
    } catch (_) {}
    return t('Something went wrong.', 'Une erreur est survenue.');
  }
}
