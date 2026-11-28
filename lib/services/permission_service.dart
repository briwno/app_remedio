import 'package:flutter/material.dart';
import 'platform/permission_service_interface.dart';
import 'permission_service_web.dart'
    if (dart.library.io) 'permission_service_mobile.dart' as impl;

class PermissionService {
  static final PlatformPermissionService _delegate =
      impl.createPermissionService();

  static Future<bool> verificarPermissoes() => _delegate.verificarPermissoes();

  static Future<void> verificarEMostrarDialog(BuildContext context) =>
      _delegate.verificarEMostrarDialog(context);
}
