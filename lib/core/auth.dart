import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'api_client.dart';
import 'models.dart';
import 'query.dart';

final auth = Auth();

/// The signed-in session. One at a time: a buyer or an organizer account, which decides which half
/// of the app opens (the web runs them as two sites).
class Auth extends ChangeNotifier {
  static const _key = 'eventpass.auth';
  static const _storage = FlutterSecureStorage();

  J? _session;

  /// Why the server ended the session (e.g. signed in on another device); shown once on the login screen.
  String? _flash;

  String? get accessToken => _session?['accessToken'] as String?;
  String? get refreshToken => _session?['refreshToken'] as String?;
  bool get isAuthenticated => _session != null;
  J get _user => asJ(_session?['user']);
  String? get userId => toStr(_user['id']);
  String? get role => toStr(_user['role']);
  String get email => _user['email'] ?? '';
  String get fullName => _user['fullName'] ?? '';
  bool get isOrganizer => role == 'ORGANIZER';

  /// The buyers' pages treat only a buyer account as signed in.
  bool get isCustomer => role == 'CUSTOMER';

  Future<void> load() async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw != null) _session = asJ(jsonDecode(raw));
    } catch (_) {
      _session = null; // unreadable (e.g. restored on another device): sign in again
    }
  }

  Future<void> save(J session, {bool refreshed = false}) async {
    _session = session;
    await _persist();
    if (refreshed) return; // same person, new tokens: nothing on screen changes
    queries.invalidateAll();
    notifyListeners();
  }

  Future<void> clear({String? flash}) async {
    _session = null;
    _flash = flash;
    await _persist();
    queries.reset();
    notifyListeners();
  }

  Future<void> _persist() async {
    try {
      if (_session == null) {
        await _storage.delete(key: _key);
      } else {
        await _storage.write(key: _key, value: jsonEncode(_session));
      }
    } catch (e) {
      debugPrint('Could not store the session: $e');
    }
  }

  String? takeFlash() {
    final f = _flash;
    _flash = null;
    return f;
  }

  /// [area] is the kind of account expected, as the web's four sites send it.
  Future<void> login(String email, String password, String area) async {
    final res = await api.postAnonymous('/user/auth/login', {'email': email, 'password': password, 'area': area});
    await save(asJ(res));
  }

  /// Signs out locally right away; the server-side revocation goes out in the background.
  Future<void> logout() async {
    final token = refreshToken;
    await clear();
    if (token != null) {
      unawaited(api.postAnonymous('/user/auth/logout', {'refreshToken': token}).then((_) {}, onError: (_) {}));
    }
  }
}
