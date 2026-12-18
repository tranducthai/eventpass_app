/// Build-time settings, the Flutter counterpart of the web's VITE_* variables.
///
/// Production (default): everything hangs off one domain.
///   flutter run
///   flutter run --dart-define=DOMAIN=example.com
/// Local backend:
///   flutter run --dart-define-from-file=env/local.json
class Config {
  static const domain = String.fromEnvironment('DOMAIN', defaultValue: 'eventpass.ap.vn');

  static const _api = String.fromEnvironment('API_BASE_URL');
  static const _wsNotify = String.fromEnvironment('NOTIFICATION_WS_URL');
  static const _wsEvent = String.fromEnvironment('EVENT_WS_URL');
  static const _web = String.fromEnvironment('CUSTOMER_URL');

  /// The api-gateway, without a trailing slash.
  static String get apiBase => _api.isNotEmpty ? _api : 'https://$domain/api';

  /// Socket.io servers: not proxied by the gateway, reached directly (like the web does).
  static String get notificationWs => _wsNotify.isNotEmpty ? _wsNotify : 'https://ws-notify.$domain';
  static String get eventWs => _wsEvent.isNotEmpty ? _wsEvent : 'https://ws-event.$domain';

  /// The buyers' website.
  static String get customerUrl => _web.isNotEmpty ? _web : 'https://$domain';

  static const oauthScheme = 'eventpass';

  static const supportEmail = 'support@eventpass.vn';
  static const supportPhone = '1900 0000';

  /// The server keeps uploaded images as paths (/event/media/files/…), which a browser completes with the site's
  /// own address. A local backend keeps http://localhost:4000/… instead, which a phone can't open. Both are read
  /// from the host the API is on.
  static String mediaUrl(String url) {
    final u = Uri.tryParse(url);
    if (u == null) return url;
    final api = Uri.parse(apiBase);
    if (!u.hasScheme) return api.resolve(url).toString();
    if (u.host != 'localhost' && u.host != '127.0.0.1') return url;
    return u.replace(scheme: api.scheme, host: api.host, port: api.hasPort ? api.port : null).toString();
  }
}
