import '../models/notification_settings.dart';
import '../models/registro.dart';
import '../models/remedio.dart';
import '../repositories/remedio_repository.dart';
import 'notification_service_web.dart'
    if (dart.library.io) 'notification_service_mobile.dart' as impl;
import 'platform/notification_service_interface.dart';

export 'platform/notification_service_interface.dart' show WebPushStatus;

class NotificationService {
  static final PlatformNotificationService _delegate =
      impl.createNotificationService();

  static bool get supportsLocalScheduling => _delegate.supportsLocalScheduling;
  static bool get supportsWebPush => _delegate.supportsWebPush;

  static Future<void> init() => _delegate.init();

  static Future<void> agendarNotificacoesRemedios(
    List<Remedio> remedios, {
    NotificationSettings settings = const NotificationSettings(),
    List<Registro> registrosHoje = const [],
  }) =>
      _delegate.agendarNotificacoesRemedios(
        remedios,
        settings: settings,
        registrosHoje: registrosHoje,
      );

  static Future<bool> enviarNotificacaoTeste() =>
      _delegate.enviarNotificacaoTeste();

  static Future<void> agendarNotificacaoEm5Segundos() =>
      _delegate.agendarNotificacaoEm5Segundos();

  static Future<WebPushStatus> obterStatusWebPush() =>
      _delegate.obterStatusWebPush();

  static Future<String?> ativarWebPush({
    required RemedioRepository repository,
    required NotificationSettings settings,
    required List<Remedio> remedios,
  }) =>
      _delegate.ativarWebPush(
        repository: repository,
        settings: settings,
        remedios: remedios,
      );

  static Future<bool> desativarWebPush({
    required RemedioRepository repository,
  }) =>
      _delegate.desativarWebPush(repository: repository);

  static Future<void> sincronizarWebPushSeInscrito({
    required RemedioRepository repository,
    required NotificationSettings settings,
    required List<Remedio> remedios,
  }) =>
      _delegate.sincronizarWebPushSeInscrito(
        repository: repository,
        settings: settings,
        remedios: remedios,
      );
}
