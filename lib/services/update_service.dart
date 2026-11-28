import 'package:flutter/material.dart';
import 'platform/update_service_interface.dart';
import 'update_service_web.dart'
    if (dart.library.io) 'update_service_mobile.dart' as impl;

class UpdateService {
  static final PlatformUpdateService _delegate = impl.createUpdateService();

  static Future<void> verificarAtualizacao(BuildContext context) =>
      _delegate.verificarAtualizacao(context);
}
