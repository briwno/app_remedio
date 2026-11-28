/// Configuração de build para o cliente Flutter (Web, Android, iOS).
///
/// Nunca armazena credenciais de banco de dados ou chaves privadas.
/// Configure em tempo de compilação com `--dart-define`:
/// - `API_BASE_URL`: URL base da API HTTP (ex: https://api.seudominio.com)
/// - `WEB_PUSH_VAPID_PUBLIC_KEY`: chave pública VAPID para Web Push
class AppConfig {
  static const String _rawApiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '',
  );

  static const String webPushVapidPublicKey = String.fromEnvironment(
    'WEB_PUSH_VAPID_PUBLIC_KEY',
    defaultValue: '',
  );

  static String get apiBaseUrl {
    final trimmed = _rawApiBaseUrl.trim();
    if (trimmed.endsWith('/')) {
      return trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  static bool get hasRemoteApi => apiBaseUrl.isNotEmpty;

  static bool get hasWebPushConfig =>
      hasRemoteApi && webPushVapidPublicKey.trim().isNotEmpty;
}
