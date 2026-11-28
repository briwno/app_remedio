import 'package:flutter/material.dart';
import 'platform/permission_service_interface.dart';

/// Implementação Web de permissões.
///
/// No navegador/PWA não existem permissões de alarmes exatos do Android e não
/// exibimos diálogo bloqueante na inicialização. A permissão de Web Push é
/// solicitada apenas por ação explícita do usuário na tela de Ajustes.
class WebPermissionService implements PlatformPermissionService {
  @override
  Future<bool> verificarPermissoes() async => true;

  @override
  Future<void> verificarEMostrarDialog(BuildContext context) async {
    // Intencionalmente vazio no Web para não bloquear a inicialização.
  }
}

PlatformPermissionService createPermissionService() => WebPermissionService();
