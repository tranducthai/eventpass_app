import 'dart:async';
import 'dart:convert';
import 'dart:io' show HandshakeException, SocketException;

import 'package:http/http.dart' as http;

import 'auth.dart';
import 'config.dart';
import 'i18n.dart';
import 'validation.dart';

class ApiException implements Exception {
  final int status;
  final Object? data;
  ApiException(this.status, this.data);

  /// NestJS answers `message` as one string or a list of them.
  String? get message {
    final d = data;
    if (d is! Map) return null;
    final m = d['message'];
    if (m is List) return m.join(', ');
    return m is String ? m : null;
  }

  String? get code {
    final d = data;
    return d is Map && d['code'] is String ? d['code'] as String : null;
  }

  @override
  String toString() => 'ApiException($status, $message)';
}

/// The message to show for a failed action (web: api/client.ts apiErrorMessage).
String errorText(Object? err, [String? fallback]) {
  if (err is FormError) return err.message;
  if (err is ApiException && err.message != null) return err.message!;
  // Never reached the server: "wrong password" would send people looking in the wrong place.
  if (err is http.ClientException || err is SocketException || err is TimeoutException || err is HandshakeException) {
    return tr('Không kết nối được máy chủ — kiểm tra mạng rồi thử lại.');
  }
  return fallback ?? tr('Đã có lỗi xảy ra, vui lòng thử lại.');
}

final api = ApiClient();

class ApiClient {
  final http.Client _http = http.Client();
  static const _timeout = Duration(seconds: 40);

  Future<dynamic> get(String path, [Map<String, Object?> query = const {}]) => _send('GET', path, query: query);
  Future<dynamic> post(String path, [Object? body]) => _send('POST', path, body: body);
  Future<dynamic> patch(String path, [Object? body]) => _send('PATCH', path, body: body);
  Future<dynamic> put(String path, [Object? body]) => _send('PUT', path, body: body);
  Future<dynamic> delete(String path) => _send('DELETE', path);

  /// A request that must not carry the session or trigger a refresh (token exchange, logout).
  Future<dynamic> postAnonymous(String path, Object body) async =>
      _decode(await _http.post(_uri(path, const {}), headers: _headers(null), body: jsonEncode(body)).timeout(_timeout));

  Uri _uri(String path, Map<String, Object?> query) {
    final q = <String, String>{
      for (final e in query.entries)
        if (e.value != null) e.key: '${e.value}',
    };
    final uri = Uri.parse('${Config.apiBase}$path');
    return q.isEmpty ? uri : uri.replace(queryParameters: q);
  }

  Map<String, String> _headers(String? token) => {
        'accept': 'application/json',
        'content-type': 'application/json',
        if (token != null) 'authorization': 'Bearer $token',
      };

  Future<dynamic> _send(String method, String path, {Map<String, Object?> query = const {}, Object? body}) {
    return _withRefresh((token) async {
      final req = http.Request(method, _uri(path, query))..headers.addAll(_headers(token));
      if (body != null) req.body = jsonEncode(body);
      return http.Response.fromStream(await _http.send(req).timeout(_timeout));
    });
  }

  /// multipart/form-data: file + kind. Resolves to the public URL.
  Future<String> uploadImage(List<int> bytes, String filename, String kind) async {
    final res = await _withRefresh((token) async {
      final req = http.MultipartRequest('POST', _uri('/event/media/images', const {}))
        ..fields['kind'] = kind
        ..files.add(http.MultipartFile.fromBytes('file', bytes, filename: filename));
      if (token != null) req.headers['authorization'] = 'Bearer $token';
      return http.Response.fromStream(await _http.send(req).timeout(const Duration(minutes: 2)));
    });
    return (res as Map)['url'] as String;
  }

  Future<dynamic> _withRefresh(Future<http.Response> Function(String? token) call) async {
    final token = auth.accessToken;
    var res = await call(token);
    if (res.statusCode == 401 && auth.isAuthenticated) {
      final fresh = await _refresh(token);
      if (fresh != null) res = await call(fresh);
    }
    return _decode(res);
  }

  dynamic _decode(http.Response res) {
    Object? data;
    if (res.bodyBytes.isNotEmpty) {
      final text = utf8.decode(res.bodyBytes, allowMalformed: true);
      try {
        data = jsonDecode(text);
      } on FormatException {
        data = null;
      }
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return data;
    throw ApiException(res.statusCode, data);
  }

  Future<String?>? _refreshing;

  /// Single flight: refresh tokens are single-use (the server treats a re-used one as theft), so
  /// concurrent 401s must share one refresh.
  Future<String?> _refresh(String? failedToken) {
    if (failedToken != null && auth.accessToken != failedToken) return Future.value(auth.accessToken);
    return _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);
  }

  Future<String?> _doRefresh() async {
    final refreshToken = auth.refreshToken;
    if (refreshToken == null) return null;
    try {
      final res = await postAnonymous('/user/auth/refresh', {'refreshToken': refreshToken});
      await auth.save(Map<String, dynamic>.from(res as Map), refreshed: true);
      return auth.accessToken;
    } on ApiException catch (e) {
      // Only a definitive answer ends the session: a 5xx or 429 must not log the user out.
      if (e.status >= 400 && e.status < 500 && e.status != 429) {
        await auth.clear(flash: e.code == 'SESSION_REPLACED' ? e.message : null);
      }
      return null;
    } catch (_) {
      return null; // offline: keep the session
    }
  }
}
