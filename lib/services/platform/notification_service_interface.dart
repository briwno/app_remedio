import '../../models/notification_settings.dart';
import '../../models/registro.dart';
import '../../models/remedio.dart';
import '../../repositories/remedio_repository.dart';

class WebPushStatus {
  final bool supported;
  final bool standalone;
  final bool isIosBrowser;
  final String permissionState;
  final bool subscribed;

  const WebPushStatus({
    this.supported = false,
    this.standalone = false,
    this.isIosBrowser = false,
    this.permissionState = 'unsupported',
    this.subscribed = false,
  });
}

abstract class PlatformNotificationService {
  bool get supportsLocalScheduling;
  bool get supportsWebPush;

  Future<void> init();

  Future<void> agendarNotificacoesRemedios(
    List<Remedio> remedios, {
    NotificationSettings settings = const NotificationSettings(),
    List<Registro> registrosHoje = const [],
  });

  Future<bool> enviarNotificacaoTeste();

  Future<void> agendarNotificacaoEm5Segundos();

  Future<WebPushStatus> obterStatusWebPush();

  /// Retorna `null` em caso de sucesso ou uma mensagem amigável de erro.
  Future<String?> ativarWebPush({
    required RemedioRepository repository,
    required NotificationSettings settings,
    required List<Remedio> remedios,
  });

  Future<bool> desativarWebPush({
    required RemedioRepository repository,
  });

  Future<void> sincronizarWebPushSeInscrito({
    required RemedioRepository repository,
    required NotificationSettings settings,
    required List<Remedio> remedios,
  });
}
