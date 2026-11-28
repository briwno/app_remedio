import '../models/notification_settings.dart';
import '../models/registro.dart';
import '../models/remedio.dart';

/// Contrato de persistência remota/sincronização para o app.
///
/// Substitui o acesso direto ao PostgreSQL no cliente, permitindo
/// alternar entre API HTTP e fallback local (`shared_preferences`).
abstract class RemedioRepository {
  bool get isConnected;

  Future<void> init();

  Future<String?> carregarMensagemDoDia();

  Future<List<Remedio>> carregarRemedios();
  Future<void> salvarRemedio(Remedio remedio);
  Future<void> removerRemedio(String id);

  Future<List<Registro>> carregarRegistros();
  Future<void> adicionarRegistro(Registro registro);
  Future<void> removerRegistro(
    String remedioId,
    DateTime data,
    String? horarioPrevisto,
  );
  Future<void> removerRegistroEspecifico(Registro registro);

  Future<NotificationSettings> carregarNotificationSettings();
  Future<void> salvarNotificationSettings(NotificationSettings settings);

  Future<bool> salvarPushSubscription({
    required Map<String, dynamic> subscription,
    required String timezone,
    required NotificationSettings settings,
    required List<Remedio> remedios,
  });

  Future<bool> removerPushSubscription(String endpoint);
}
