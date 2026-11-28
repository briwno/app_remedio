import 'package:flutter/material.dart';

abstract class PlatformUpdateService {
  Future<void> verificarAtualizacao(BuildContext context);
}
