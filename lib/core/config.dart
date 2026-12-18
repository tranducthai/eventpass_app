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

  /// Google sign-in needs a small backend change first (see README, "Đăng nhập Google").
  static const googleLogin = bool.fromEnvironment('GOOGLE_LOGIN');
  static const oauthScheme = 'eventpass';

  static const supportEmail = 'support@eventpass.vn';
  static const supportPhone = '1900 0000';

  /// Images uploaded by a local backend are stored as http://localhost:4000/…, which a phone or an
  /// emulator can't open: point them at the host the API is reached on.
  static String mediaUrl(String url) {
    final u = Uri.tryParse(url);
    if (u == null || (u.host != 'localhost' && u.host != '127.0.0.1')) return url;
    final api = Uri.parse(apiBase);
    return u.replace(scheme: api.scheme, host: api.host, port: api.hasPort ? api.port : null).toString();
  }
}
