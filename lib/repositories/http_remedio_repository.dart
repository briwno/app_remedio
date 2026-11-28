import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/notification_settings.dart';
import '../models/registro.dart';
import '../models/remedio.dart';
import 'remedio_repository.dart';

/// Implementação HTTP do repositório de remédios, registros, configurações,
/// mensagem do dia e assinatura Web Push.
class HttpRemedioRepository implements RemedioRepository {
  final String baseUrl;
  final http.Client _client;
  final Duration _timeout;

  bool _connected = false;

  HttpRemedioRepository({
    required this.baseUrl,
    http.Client? client,
    Duration timeout = const Duration(seconds: 8),
  })  : _client = client ?? http.Client(),
        _timeout = timeout;

  @override
  bool get isConnected => _connected;

  Uri _uri(String path, [Map<String, String>? queryParameters]) {
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$baseUrl$normalizedPath')
        .replace(queryParameters: queryParameters);
  }

  Map<String, String> get _jsonHeaders => const {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      };

  @override
  Future<void> init() async {
    if (baseUrl.isEmpty) {
      _connected = false;
      return;
    }

    try {
      final response = await _client
          .get(_uri('/api/health'), headers: const {'Accept': 'application/json'})
          .timeout(_timeout);
      _connected = response.statusCode >= 200 && response.statusCode < 300;
    } catch (e) {
      debugPrint('HttpRemedioRepository: backend indisponível: $e');
      _connected = false;
    }
  }

  @override
  Future<String?> carregarMensagemDoDia() async {
    try {
      final response = await _client
          .get(_uri('/api/mensagem-do-dia'), headers: _jsonHeaders)
          .timeout(_timeout);
      if (response.statusCode != 200) return null;
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return data['mensagem'] as String?;
    } catch (e) {
      debugPrint('HttpRemedioRepository.carregarMensagemDoDia: $e');
      return null;
    }
  }

  @override
  Future<List<Remedio>> carregarRemedios() async {
    try {
      final response = await _client
          .get(_uri('/api/remedios'), headers: _jsonHeaders)
          .timeout(_timeout);
      if (response.statusCode != 200) return [];
      final list = jsonDecode(response.body) as List<dynamic>;
      return list
          .map((e) => Remedio.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('HttpRemedioRepository.carregarRemedios: $e');
      return [];
    }
  }

  @override
  Future<void> salvarRemedio(Remedio remedio) async {
    try {
      await _client
          .put(
            _uri('/api/remedios/${Uri.encodeComponent(remedio.id)}'),
            headers: _jsonHeaders,
            body: jsonEncode(remedio.toJson()),
          )
          .timeout(_timeout);
    } catch (e) {
      debugPrint('HttpRemedioRepository.salvarRemedio: $e');
    }
  }

  @override
  Future<void> removerRemedio(String id) async {
    try {
      await _client
          .delete(
            _uri('/api/remedios/${Uri.encodeComponent(id)}'),
            headers: _jsonHeaders,
          )
          .timeout(_timeout);
    } catch (e) {
      debugPrint('HttpRemedioRepository.removerRemedio: $e');
    }
  }

  @override
  Future<List<Registro>> carregarRegistros() async {
    try {
      final response = await _client
          .get(_uri('/api/registros'), headers: _jsonHeaders)
          .timeout(_timeout);
      if (response.statusCode != 200) return [];
      final list = jsonDecode(response.body) as List<dynamic>;
      return list
          .map((e) => Registro.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('HttpRemedioRepository.carregarRegistros: $e');
      return [];
    }
  }

  @override
  Future<void> adicionarRegistro(Registro registro) async {
    try {
      await _client
          .post(
            _uri('/api/registros'),
            headers: _jsonHeaders,
            body: jsonEncode(registro.toJson()),
          )
          .timeout(_timeout);
    } catch (e) {
      debugPrint('HttpRemedioRepository.adicionarRegistro: $e');
    }
  }

  @override
  Future<void> removerRegistro(
    String remedioId,
    DateTime data,
    String? horarioPrevisto,
  ) async {
    try {
      final diaIso =
          '${data.year.toString().padLeft(4, '0')}-${data.month.toString().padLeft(2, '0')}-${data.day.toString().padLeft(2, '0')}';
      final query = <String, String>{
        'remedioId': remedioId,
        'data': diaIso,
      };
      if (horarioPrevisto != null) {
        query['horarioPrevisto'] = horarioPrevisto;
      }

      await _client
          .delete(_uri('/api/registros', query), headers: _jsonHeaders)
          .timeout(_timeout);
    } catch (e) {
      debugPrint('HttpRemedioRepository.removerRegistro: $e');
    }
  }

  @override
  Future<void> removerRegistroEspecifico(Registro registro) async {
    try {
      await _client
          .delete(
            _uri('/api/registros/especifico', {
              'remedioId': registro.remedioId,
              'dataHora': registro.dataHora.toUtc().toIso8601String(),
            }),
            headers: _jsonHeaders,
          )
          .timeout(_timeout);
    } catch (e) {
      debugPrint('HttpRemedioRepository.removerRegistroEspecifico: $e');
    }
  }

  @override
  Future<NotificationSettings> carregarNotificationSettings() async {
    try {
      final response = await _client
          .get(_uri('/api/notification-settings'), headers: _jsonHeaders)
          .timeout(_timeout);
      if (response.statusCode != 200) return const NotificationSettings();
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return NotificationSettings.fromJson(data);
    } catch (e) {
      debugPrint('HttpRemedioRepository.carregarNotificationSettings: $e');
      return const NotificationSettings();
    }
  }

  @override
  Future<void> salvarNotificationSettings(NotificationSettings settings) async {
    try {
      await _client
          .put(
            _uri('/api/notification-settings'),
            headers: _jsonHeaders,
            body: jsonEncode(settings.toJson()),
          )
          .timeout(_timeout);
    } catch (e) {
      debugPrint('HttpRemedioRepository.salvarNotificationSettings: $e');
    }
  }

  @override
  Future<bool> salvarPushSubscription({
    required Map<String, dynamic> subscription,
    required String timezone,
    required NotificationSettings settings,
    required List<Remedio> remedios,
  }) async {
    try {
      final response = await _client
          .post(
            _uri('/api/push/subscribe'),
            headers: _jsonHeaders,
            body: jsonEncode({
              'subscription': subscription,
              'timezone': timezone,
              'settings': settings.toJson(),
              'remedios': remedios.map((r) => r.toJson()).toList(),
            }),
          )
          .timeout(_timeout);
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (e) {
      debugPrint('HttpRemedioRepository.salvarPushSubscription: $e');
      return false;
    }
  }

  @override
  Future<bool> removerPushSubscription(String endpoint) async {
    try {
      final response = await _client
          .post(
            _uri('/api/push/unsubscribe'),
            headers: _jsonHeaders,
            body: jsonEncode({'endpoint': endpoint}),
          )
          .timeout(_timeout);
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (e) {
      debugPrint('HttpRemedioRepository.removerPushSubscription: $e');
      return false;
    }
  }
}
