import 'dart:convert';
import 'dart:js_interop';
import 'package:flutter/foundation.dart';
import '../config/app_config.dart';
import '../models/notification_settings.dart';
import '../models/registro.dart';
import '../models/remedio.dart';
import '../repositories/remedio_repository.dart';
import 'platform/notification_service_interface.dart';

@JS('nanayWebPush')
external _NanayWebPush? get _nanayWebPush;

@JS('Intl.DateTimeFormat')
extension type _IntlDateTimeFormat._(JSObject _) implements JSObject {
  external factory _IntlDateTimeFormat();
  external _ResolvedOptions resolvedOptions();
}

extension type _ResolvedOptions._(JSObject _) implements JSObject {
  external String? get timeZone;
}

extension type _NanayWebPush._(JSObject _) implements JSObject {
  external bool isSupported();
  external bool isStandalone();
  external bool isIosBrowser();
  external String getPermissionState();
  external JSPromise<JSString> requestPermissionAndSubscribe(
      String vapidPublicKey);
  external JSPromise<JSString> getExistingSubscription();
  external JSPromise<JSBoolean> unsubscribe();
  external JSPromise<JSAny?> showTestNotification(String title, String body);
}

/// Implementação Web de notificações via Web Push (Service Worker + Backend).
///
/// IMPORTANTE:
/// - Navegadores (especialmente Safari no iPhone) NÃO suportam "alarmes exatos"
///   locais quando o PWA está fechado.
/// - Lembretes automáticos em segundo plano exigem **Web Push** agendado pelo
///   backend (endpoint `/api/push/subscribe`) e enviado via Service Worker
///   (`web/push-sw.js`).
/// - No iOS/iPadOS, o Web Push só fica disponível após instalar o app pela
///   opção "Adicionar à Tela de Início" (modo standalone, iOS 16.4+).
class WebNotificationService implements PlatformNotificationService {
  @override
  bool get supportsLocalScheduling => false;

  @override
  bool get supportsWebPush => _nanayWebPush?.isSupported() ?? false;

  @override
  Future<void> init() async {
    // No Web não há agendamento local em segundo plano nem timezone nativo para inicializar.
  }

  @override
  Future<void> agendarNotificacoesRemedios(
    List<Remedio> remedios, {
    NotificationSettings settings = const NotificationSettings(),
    List<Registro> registrosHoje = const [],
  }) async {
    // No navegador, lembretes com o app fechado não são agendados localmente.
    // A sincronização de agenda ocorre no backend quando há assinatura Web Push ativa.
  }

  @override
  Future<bool> enviarNotificacaoTeste() async {
    final bridge = _nanayWebPush;
    if (bridge == null || !bridge.isSupported()) {
      return false;
    }

    try {
      await bridge
          .showTestNotification(
            '🧪 Teste - Remédios da Nanay',
            'As notificações Web estão funcionando! 💜',
          )
          .toDart;
      return true;
    } catch (e) {
      debugPrint('WebNotificationService.enviarNotificacaoTeste: $e');
      return false;
    }
  }

  @override
  Future<void> agendarNotificacaoEm5Segundos() async {
    // Não suportado no Web: alarmes exatos locais são exclusivos do Android.
  }

  @override
  Future<WebPushStatus> obterStatusWebPush() async {
    final bridge = _nanayWebPush;
    if (bridge == null) {
      return const WebPushStatus();
    }

    final supported = bridge.isSupported();
    final standalone = bridge.isStandalone();
    final isIos = bridge.isIosBrowser();
    final permission = bridge.getPermissionState();
    var subscribed = false;

    if (supported && permission == 'granted') {
      try {
        final raw = (await bridge.getExistingSubscription().toDart).toDart;
        subscribed = raw.isNotEmpty;
      } catch (_) {
        subscribed = false;
      }
    }

    return WebPushStatus(
      supported: supported,
      standalone: standalone,
      isIosBrowser: isIos,
      permissionState: permission,
      subscribed: subscribed,
    );
  }

  @override
  Future<String?> ativarWebPush({
    required RemedioRepository repository,
    required NotificationSettings settings,
    required List<Remedio> remedios,
  }) async {
    final bridge = _nanayWebPush;
    if (bridge == null) {
      return 'Ponte Web Push indisponível.';
    }
    if (bridge.isIosBrowser() && !bridge.isStandalone()) {
      return 'No iPhone, instale o app via "Adicionar à Tela de Início" no Safari para ativar notificações.';
    }
    if (!bridge.isSupported()) {
      return 'Este navegador não suporta Web Push.';
    }
    if (!AppConfig.hasWebPushConfig || !repository.isConnected) {
      return 'Configure API_BASE_URL e WEB_PUSH_VAPID_PUBLIC_KEY e conecte o backend para agendar Web Push.';
    }

    try {
      final rawSub = (await bridge
              .requestPermissionAndSubscribe(AppConfig.webPushVapidPublicKey)
              .toDart)
          .toDart;
      final subMap = jsonDecode(rawSub) as Map<String, dynamic>;
      final ok = await repository.salvarPushSubscription(
        subscription: subMap,
        timezone: _browserTimeZone(),
        settings: settings,
        remedios: remedios,
      );
      if (!ok) {
        return 'Não foi possível registrar a assinatura no backend.';
      }
      return null;
    } catch (e) {
      return 'Não foi possível ativar notificações Web: $e';
    }
  }

  @override
  Future<bool> desativarWebPush({
    required RemedioRepository repository,
  }) async {
    final bridge = _nanayWebPush;
    if (bridge == null || !bridge.isSupported()) return false;

    try {
      final raw = (await bridge.getExistingSubscription().toDart).toDart;
      if (raw.isNotEmpty) {
        final subMap = jsonDecode(raw) as Map<String, dynamic>;
        final endpoint = subMap['endpoint'] as String?;
        if (endpoint != null && endpoint.isNotEmpty && repository.isConnected) {
          await repository.removerPushSubscription(endpoint);
        }
      }
      return (await bridge.unsubscribe().toDart).toDart;
    } catch (e) {
      debugPrint('WebNotificationService.desativarWebPush: $e');
      return false;
    }
  }

  @override
  Future<void> sincronizarWebPushSeInscrito({
    required RemedioRepository repository,
    required NotificationSettings settings,
    required List<Remedio> remedios,
  }) async {
    final bridge = _nanayWebPush;
    if (bridge == null || !bridge.isSupported() || !repository.isConnected) {
      return;
    }
    if (bridge.getPermissionState() != 'granted') return;

    try {
      final raw = (await bridge.getExistingSubscription().toDart).toDart;
      if (raw.isEmpty) return;
      final subMap = jsonDecode(raw) as Map<String, dynamic>;
      await repository.salvarPushSubscription(
        subscription: subMap,
        timezone: _browserTimeZone(),
        settings: settings,
        remedios: remedios,
      );
    } catch (e) {
      debugPrint('WebNotificationService.sincronizarWebPushSeInscrito: $e');
    }
  }

  String _browserTimeZone() {
    try {
      return _IntlDateTimeFormat().resolvedOptions().timeZone ??
          'America/Sao_Paulo';
    } catch (_) {
      return 'America/Sao_Paulo';
    }
  }
}

PlatformNotificationService createNotificationService() =>
    WebNotificationService();
