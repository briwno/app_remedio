import 'dart:async';
import 'dart:convert';
import 'dart:developer' as dev;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_config.dart';
import '../models/notification_settings.dart';
import '../models/registro.dart';
import '../models/remedio.dart';
import '../repositories/http_remedio_repository.dart';
import '../repositories/local_remedio_repository.dart';
import '../repositories/remedio_repository.dart';

class StorageService extends ChangeNotifier {
  static const _remediosKey = 'remedios';
  static const _registrosKey = 'registros';
  static const _inicializadoKey = 'inicializado';
  static const _notifSettingsKey = 'notification_settings';
  static const _mensagemKey = 'mensagem_do_dia';
  static const _mensagemPadrao = 'Cuide-se bem, Nanay! 💜';
  static const _frasePublicaUrl =
      'https://briwno.github.io/app_remedio/frase.json';

  final RemedioRepository _repository;
  late SharedPreferences _prefs;
  String _mensagemDoDia = _mensagemPadrao;
  bool _syncing = false;

  StorageService({RemedioRepository? repository})
      : _repository = repository ??
            (AppConfig.hasRemoteApi
                ? HttpRemedioRepository(baseUrl: AppConfig.apiBaseUrl)
                : LocalRemedioRepository());

  String get mensagemDoDia => _mensagemDoDia;
  bool get isRemoteConnected => _repository.isConnected;
  RemedioRepository get repository => _repository;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final msgSalva = _prefs.getString(_mensagemKey);
    if (msgSalva != null && msgSalva.isNotEmpty) {
      _mensagemDoDia = msgSalva;
    }

    await _repository.init();

    if (_repository.isConnected) {
      await _sincronizarComBanco();
      await atualizarMensagemDoDia();
    } else {
      if (!(_prefs.getBool(_inicializadoKey) ?? false)) {
        await _criarRemediosPadrao();
        await _prefs.setBool(_inicializadoKey, true);
      }
      unawaited(atualizarMensagemDoDia());
    }
  }

  /// Sincroniza dados entre a API HTTP remota e o cache local (`shared_preferences`).
  /// Se o backend tem dados, usa eles (fonte da verdade).
  /// Se o backend está vazio e há dados locais, envia para o backend.
  Future<void> _sincronizarComBanco() async {
    try {
      final remediosLocal = carregarRemedios();
      final registrosLocal = carregarRegistros();
      final settingsLocal = carregarNotificationSettings();

      final resultados = await Future.wait<dynamic>([
        _repository.carregarRemedios(),
        _repository.carregarRegistros(),
        _repository.carregarNotificationSettings(),
      ]);

      final remediosDb = resultados[0] as List<Remedio>;
      final registrosDb = resultados[1] as List<Registro>;
      final settingsDb = resultados[2] as NotificationSettings;

      // --- Remédios ---
      if (remediosDb.isNotEmpty) {
        await _salvarRemediosLocal(remediosDb);
        dev.log('Sync: ${remediosDb.length} remédios baixados da API');
      } else if (remediosLocal.isNotEmpty) {
        for (final r in remediosLocal) {
          await _repository.salvarRemedio(r);
        }
        dev.log('Sync: ${remediosLocal.length} remédios enviados à API');
      } else {
        await _criarRemediosPadrao();
        final padrao = carregarRemedios();
        for (final r in padrao) {
          await _repository.salvarRemedio(r);
        }
      }

      // --- Registros ---
      if (registrosDb.isNotEmpty) {
        await _salvarRegistrosLocal(registrosDb);
        dev.log('Sync: ${registrosDb.length} registros baixados da API');
      } else if (registrosLocal.isNotEmpty) {
        for (final r in registrosLocal) {
          await _repository.adicionarRegistro(r);
        }
        dev.log('Sync: ${registrosLocal.length} registros enviados à API');
      }

      // --- Notification Settings ---
      const defaultSettings = NotificationSettings();

      if (settingsDb.minutosAntes != defaultSettings.minutosAntes ||
          settingsDb.minutosDepois != defaultSettings.minutosDepois ||
          settingsDb.lembreteAntes != defaultSettings.lembreteAntes ||
          settingsDb.lembreteNaHora != defaultSettings.lembreteNaHora ||
          settingsDb.lembreteDepois != defaultSettings.lembreteDepois) {
        await _salvarNotificationSettingsLocal(settingsDb);
      } else if (settingsLocal.minutosAntes != defaultSettings.minutosAntes ||
          settingsLocal.minutosDepois != defaultSettings.minutosDepois) {
        await _repository.salvarNotificationSettings(settingsLocal);
      }

      await _prefs.setBool(_inicializadoKey, true);
      dev.log('Sync: sincronização concluída');
    } catch (e) {
      dev.log('Sync: erro na sincronização: $e');
    }
  }

  /// Atualiza os dados locais a partir do backend remoto sem precisar
  /// recarregar a página. Dispara `notifyListeners()` se algo mudou.
  Future<void> sincronizarAgora() async {
    if (_syncing) return;
    _syncing = true;
    try {
      if (!_repository.isConnected) {
        if (!AppConfig.hasRemoteApi) {
          await atualizarMensagemDoDia();
          return;
        }
        await _repository.init();
        if (!_repository.isConnected) return;
      }

      final resultados = await Future.wait<dynamic>([
        _repository.carregarRemedios(),
        _repository.carregarRegistros(),
        _repository.carregarNotificationSettings(),
        _repository.carregarMensagemDoDia(),
      ]);

      final remediosDb = resultados[0] as List<Remedio>;
      final registrosDb = resultados[1] as List<Registro>;
      final settingsDb = resultados[2] as NotificationSettings;
      final msgDb = resultados[3] as String?;

      var mudou = false;

      final remediosNovos = jsonEncode(remediosDb.map((r) => r.toJson()).toList());
      if (remediosNovos != (_prefs.getString(_remediosKey) ?? '')) {
        await _prefs.setString(_remediosKey, remediosNovos);
        mudou = true;
      }

      final registrosNovos =
          jsonEncode(registrosDb.map((r) => r.toJson()).toList());
      if (registrosNovos != (_prefs.getString(_registrosKey) ?? '')) {
        await _prefs.setString(_registrosKey, registrosNovos);
        mudou = true;
      }

      final settingsNovos = jsonEncode(settingsDb.toJson());
      if (settingsNovos != (_prefs.getString(_notifSettingsKey) ?? '')) {
        await _prefs.setString(_notifSettingsKey, settingsNovos);
        mudou = true;
      }

      if (msgDb != null && msgDb.isNotEmpty && msgDb != _mensagemDoDia) {
        _mensagemDoDia = msgDb;
        await _prefs.setString(_mensagemKey, msgDb);
        mudou = true;
      }

      if (mudou) {
        notifyListeners();
      }
    } catch (e) {
      dev.log('Sync: erro ao atualizar em segundo plano: $e');
    } finally {
      _syncing = false;
    }
  }

  Future<void> atualizarMensagemDoDia() async {
    String? msg;
    if (_repository.isConnected) {
      msg = await _repository.carregarMensagemDoDia();
    } else {
      msg = await _carregarFrasePublica();
    }
    if (msg != null && msg.isNotEmpty && msg != _mensagemDoDia) {
      _mensagemDoDia = msg;
      await _prefs.setString(_mensagemKey, msg);
      notifyListeners();
    }
  }

  Future<String?> _carregarFrasePublica() async {
    try {
      final ts = DateTime.now().millisecondsSinceEpoch;
      final uri = Uri.parse('$_frasePublicaUrl?t=$ts');
      final res = await http.get(uri).timeout(const Duration(seconds: 5));
      if (res.statusCode != 200) return null;
      final data = jsonDecode(utf8.decode(res.bodyBytes));
      if (data is Map<String, dynamic>) {
        final msg = data['mensagem'];
        if (msg is String && msg.trim().isNotEmpty) {
          return msg.trim();
        }
      }
    } catch (e) {
      dev.log('StorageService._carregarFrasePublica: $e');
    }
    return null;
  }

  Future<void> _criarRemediosPadrao() async {
    final remediosPadrao = [
      Remedio(
        id: 'anticoncepcional',
        nome: 'Anticoncepcional',
        horarios: ['12:00'],
        diario: true,
      ),
      Remedio(
        id: 'quetiapina',
        nome: 'Quetiapina',
        horarios: ['22:00'],
        diario: true,
      ),
      Remedio(
        id: 'alprazolam',
        nome: 'Alprazolam',
        dosagem: 'Quando precisar',
        horarios: [],
        diario: false,
      ),
    ];
    await _salvarRemediosLocal(remediosPadrao);
  }

  // ==========================================
  // Remédios
  // ==========================================

  List<Remedio> carregarRemedios() {
    final json = _prefs.getString(_remediosKey);
    if (json == null) return [];
    final list = jsonDecode(json) as List;
    return list
        .map((e) => Remedio.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> _salvarRemediosLocal(List<Remedio> remedios) async {
    final json = jsonEncode(remedios.map((e) => e.toJson()).toList());
    await _prefs.setString(_remediosKey, json);
  }

  Future<void> salvarRemedios(List<Remedio> remedios) async {
    await _salvarRemediosLocal(remedios);
    notifyListeners();
    if (_repository.isConnected) {
      for (final r in remedios) {
        await _repository.salvarRemedio(r);
      }
    }
  }

  Future<void> adicionarRemedio(Remedio remedio) async {
    final lista = carregarRemedios();
    lista.add(remedio);
    await _salvarRemediosLocal(lista);
    notifyListeners();
    if (_repository.isConnected) {
      await _repository.salvarRemedio(remedio);
    }
  }

  Future<void> atualizarRemedio(Remedio remedio) async {
    final lista = carregarRemedios();
    final index = lista.indexWhere((r) => r.id == remedio.id);
    if (index >= 0) {
      lista[index] = remedio;
      await _salvarRemediosLocal(lista);
      notifyListeners();
      if (_repository.isConnected) {
        await _repository.salvarRemedio(remedio);
      }
    }
  }

  Future<void> removerRemedio(String id) async {
    final lista = carregarRemedios();
    lista.removeWhere((r) => r.id == id);
    await _salvarRemediosLocal(lista);

    final registros = carregarRegistros();
    registros.removeWhere((r) => r.remedioId == id);
    await _salvarRegistrosLocal(registros);

    notifyListeners();
    if (_repository.isConnected) {
      await _repository.removerRemedio(id);
    }
  }

  // ==========================================
  // Registros
  // ==========================================

  List<Registro> carregarRegistros() {
    final json = _prefs.getString(_registrosKey);
    if (json == null) return [];
    final list = jsonDecode(json) as List;
    return list
        .map((e) => Registro.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> _salvarRegistrosLocal(List<Registro> registros) async {
    final json = jsonEncode(registros.map((e) => e.toJson()).toList());
    await _prefs.setString(_registrosKey, json);
  }

  Future<void> registrarTomado(Registro registro) async {
    final lista = carregarRegistros();
    lista.add(registro);
    await _salvarRegistrosLocal(lista);
    notifyListeners();
    if (_repository.isConnected) {
      await _repository.adicionarRegistro(registro);
    }
  }

  Future<void> removerRegistro(
      String remedioId, DateTime data, String? horarioPrevisto) async {
    final lista = carregarRegistros();
    lista.removeWhere((r) =>
        r.remedioId == remedioId &&
        r.data == DateTime(data.year, data.month, data.day) &&
        r.horarioPrevisto == horarioPrevisto);
    await _salvarRegistrosLocal(lista);
    if (_repository.isConnected) {
      await _repository.removerRegistro(remedioId, data, horarioPrevisto);
    }
    notifyListeners();
  }

  Future<void> removerRegistroEspecifico(Registro registro) async {
    final lista = carregarRegistros();
    lista.removeWhere((r) =>
        r.remedioId == registro.remedioId &&
        r.dataHora.isAtSameMomentAs(registro.dataHora));
    await _salvarRegistrosLocal(lista);
    if (_repository.isConnected) {
      await _repository.removerRegistroEspecifico(registro);
    }
    notifyListeners();
  }

  List<Registro> registrosDoDia(DateTime dia) {
    final diaLimpo = DateTime(dia.year, dia.month, dia.day);
    return carregarRegistros().where((r) => r.data == diaLimpo).toList();
  }

  bool foiTomado(String remedioId, DateTime dia, String? horarioPrevisto) {
    final registros = registrosDoDia(dia);
    return registros.any((r) =>
        r.remedioId == remedioId && r.horarioPrevisto == horarioPrevisto);
  }

  // ==========================================
  // Configurações de Notificação
  // ==========================================

  NotificationSettings carregarNotificationSettings() {
    final json = _prefs.getString(_notifSettingsKey);
    if (json == null) return const NotificationSettings();
    return NotificationSettings.fromJson(
        jsonDecode(json) as Map<String, dynamic>);
  }

  Future<void> _salvarNotificationSettingsLocal(
      NotificationSettings settings) async {
    final json = jsonEncode(settings.toJson());
    await _prefs.setString(_notifSettingsKey, json);
  }

  Future<void> salvarNotificationSettings(
      NotificationSettings settings) async {
    await _salvarNotificationSettingsLocal(settings);
    notifyListeners();
    if (_repository.isConnected) {
      await _repository.salvarNotificationSettings(settings);
    }
  }
}
