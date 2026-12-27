import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_timezone/flutter_timezone.dart';

import 'api.dart';
import 'i18n.dart';
import 'models.dart';

/// Who is signed in, and their preferences.
class Auth extends ChangeNotifier {
  Auth(this._api) {
    _api.onRefresh = _refresh;
  }

  static const _tokenKey = 'palier.refresh';
  final ApiClient _api;
  final _storage = const FlutterSecureStorage();

  User? user;
  bool ready = false;
  String? _refreshToken;

  /// The session exists but the server did not answer: cached data can still be shown.
  bool offline = false;
  /// The account was created a moment ago: its questions come first.
  bool isNew = false;
  bool get signedIn => user != null || offline;

  Future<void> restore() async {
    try {
      _refreshToken = await _storage.read(key: _tokenKey);
    } catch (_) {}
    if (_refreshToken != null) await _loadUser();
    ready = true;
    notifyListeners();
  }

  Future<void> _loadUser() async {
    try {
      if (_api.accessToken == null && await _refresh() == null) return;
      _apply(User.fromJson(await _api.get('/api/me')));
      offline = false;
    } on ApiException catch (e) {
      offline = e.isOffline;
    }
  }

  /// Called again when the connection may be back.
  Future<void> retry() async {
    if (!offline) return;
    await _loadUser();
    notifyListeners();
  }

  Future<void> signIn(String email, String password) => _open('/api/auth/login', {'email': email, 'password': password});

  Future<void> register(String name, String email, String password) async {
    String? zone;
    try {
      zone = (await FlutterTimezone.getLocalTimezone()).identifier;
    } catch (_) {}
    isNew = true;
    try {
      await _open('/api/auth/register', {
        'displayName': name, 'email': email, 'password': password, 'language': I18n.instance.lang, 'timeZone': ?zone,
      });
    } catch (_) {
      isNew = false;
      rethrow;
    }
  }

  Future<void> _open(String path, Json body) async {
    _api.accessToken = null;
    await _store(await _api.post(path, body));
    offline = false;
    notifyListeners();
  }

  Future<String?> _refresh() async {
    // Another tab may have renewed the session since: always start from the latest token.
    try {
      _refreshToken = await _storage.read(key: _tokenKey) ?? _refreshToken;
    } catch (_) {}
    final token = _refreshToken;
    if (token == null) return null;
    try {
      _api.accessToken = null;
      await _store(await _api.post('/api/auth/refresh', {'refreshToken': token}));
      return _api.accessToken;
    } on ApiException catch (e) {
      // Only a refusal ends the session; a dead connection must not sign anyone out.
      if (e.isOffline) rethrow;
      if (e.status == 401) await _clear();
      return null;
    }
  }

  Future<void> update(Json changes) async {
    if (changes['language'] case final String lang) await I18n.instance.set(lang);
    _apply(User.fromJson(await _api.put('/api/me', changes)));
    notifyListeners();
  }

  /// The file of the 3D figure they brought. The server gives it to nobody else.
  Future<Uint8List> figure() async => await _api.get('/api/me/figure') as Uint8List;

  /// Puts it in the place of the one before, and says what [User.figure] is now.
  Future<String> keepFigure(Uint8List file) async {
    _apply(User.fromJson(await _api.put('/api/me/figure', file)));
    notifyListeners();
    return user!.figure!;
  }

  Future<void> dropFigure() async {
    _apply(User.fromJson(await _api.delete('/api/me/figure')));
    notifyListeners();
  }

  Future<void> changePassword(String current, String next) async {
    final email = user!.email;
    await _api.post('/api/auth/change-password', {'currentPassword': current, 'newPassword': next});
    // Every session was closed, this one included.
    await signIn(email, next);
  }

  Future<void> signOut() async {
    try {
      if (_refreshToken != null) await _api.post('/api/auth/logout', {'refreshToken': _refreshToken});
    } catch (_) {}
    await _clear();
  }

  Future<void> _store(dynamic response) async {
    _api.accessToken = response['accessToken'];
    _refreshToken = response['refreshToken'];
    _apply(User.fromJson(response['user']));
    try {
      await _storage.write(key: _tokenKey, value: _refreshToken);
    } catch (_) {}
  }

  void _apply(User u) {
    user = u;
    I18n.instance.set(u.language);
  }

  Future<void> _clear() async {
    _api.accessToken = _refreshToken = user = null;
    offline = false;
    try {
      await _storage.delete(key: _tokenKey);
    } catch (_) {}
    notifyListeners();
  }
}
