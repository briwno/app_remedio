import 'package:flutter/material.dart';

abstract class PlatformPermissionService {
  Future<bool> verificarPermissoes();
  Future<void> verificarEMostrarDialog(BuildContext context);
}
