import 'package:flutter/material.dart';
import 'platform/update_service_interface.dart';

/// Implementação Web de atualização.
///
/// No Web/PWA, atualizações são distribuídas pelo servidor HTTP/Service Worker,
/// sem download ou instalação de APK.
class WebUpdateService implements PlatformUpdateService {
  @override
  Future<void> verificarAtualizacao(BuildContext context) async {
    // Sem atualização por APK no Web.
  }
}

PlatformUpdateService createUpdateService() => WebUpdateService();
