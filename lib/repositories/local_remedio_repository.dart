import '../models/notification_settings.dart';
import '../models/registro.dart';
import '../models/remedio.dart';
import 'remedio_repository.dart';

/// Fallback local usado quando `API_BASE_URL` não está configurada.
///
/// Com `isConnected == false`, o `StorageService` opera integralmente
/// usando `shared_preferences` no dispositivo/navegador.
class LocalRemedioRepository implements RemedioRepository {
  @override
  bool get isConnected => false;

  @override
  Future<void> init() async {}

  @override
  Future<String?> carregarMensagemDoDia() async => null;

  @override
  Future<List<Remedio>> carregarRemedios() async => [];

  @override
  Future<void> salvarRemedio(Remedio remedio) async {}

  @override
  Future<void> removerRemedio(String id) async {}

  @override
  Future<List<Registro>> carregarRegistros() async => [];

  @override
  Future<void> adicionarRegistro(Registro registro) async {}

  @override
  Future<void> removerRegistro(
    String remedioId,
    DateTime data,
    String? horarioPrevisto,
  ) async {}

  @override
  Future<void> removerRegistroEspecifico(Registro registro) async {}

  @override
  Future<NotificationSettings> carregarNotificationSettings() async =>
      const NotificationSettings();

  @override
  Future<void> salvarNotificationSettings(
      NotificationSettings settings) async {}

  @override
  Future<bool> salvarPushSubscription({
    required Map<String, dynamic> subscription,
    required String timezone,
    required NotificationSettings settings,
    required List<Remedio> remedios,
  }) async =>
      false;

  @override
  Future<bool> removerPushSubscription(String endpoint) async => false;
}
