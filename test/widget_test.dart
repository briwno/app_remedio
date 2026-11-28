import 'dart:convert';
import 'package:app_remedio/main.dart';
import 'package:app_remedio/models/notification_settings.dart';
import 'package:app_remedio/models/registro.dart';
import 'package:app_remedio/models/remedio.dart';
import 'package:app_remedio/repositories/http_remedio_repository.dart';
import 'package:app_remedio/repositories/local_remedio_repository.dart';
import 'package:app_remedio/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
  });

  group('StorageService (fallback local)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('cria remédios padrão na primeira inicialização', () async {
      final storage = StorageService(repository: LocalRemedioRepository());
      await storage.init();

      final remedios = storage.carregarRemedios();
      expect(remedios.length, 3);
      expect(remedios.map((r) => r.nome), contains('Anticoncepcional'));
      expect(storage.isRemoteConnected, isFalse);
    });

    test('adiciona, marca como tomado e desmarca registro', () async {
      final storage = StorageService(repository: LocalRemedioRepository());
      await storage.init();

      final novo = Remedio(
        id: 'vitamina-d',
        nome: 'Vitamina D',
        horarios: ['08:00'],
        diario: true,
      );
      await storage.adicionarRemedio(novo);
      expect(
        storage.carregarRemedios().any((r) => r.id == 'vitamina-d'),
        isTrue,
      );

      final hoje = DateTime.now();
      await storage.registrarTomado(Registro(
        remedioId: 'vitamina-d',
        dataHora: hoje,
        horarioPrevisto: '08:00',
      ));
      expect(storage.foiTomado('vitamina-d', hoje, '08:00'), isTrue);

      await storage.removerRegistro('vitamina-d', hoje, '08:00');
      expect(storage.foiTomado('vitamina-d', hoje, '08:00'), isFalse);
    });

    test('salva e carrega NotificationSettings localmente', () async {
      final storage = StorageService(repository: LocalRemedioRepository());
      await storage.init();

      const custom = NotificationSettings(
        lembreteAntes: false,
        minutosAntes: 15,
        lembreteNaHora: true,
        lembreteDepois: true,
        minutosDepois: 45,
      );
      await storage.salvarNotificationSettings(custom);

      final loaded = storage.carregarNotificationSettings();
      expect(loaded.lembreteAntes, isFalse);
      expect(loaded.minutosAntes, 15);
      expect(loaded.minutosDepois, 45);
    });
  });

  group('HttpRemedioRepository', () {
    test('conecta ao /api/health e carrega remédios e mensagem', () async {
      final client = MockClient((request) async {
        if (request.url.path == '/api/health') {
          return http.Response(jsonEncode({'ok': true}), 200);
        }
        if (request.url.path == '/api/mensagem-do-dia') {
          return http.Response(
              jsonEncode({'mensagem': 'Bom dia, Nanay!'}), 200);
        }
        if (request.url.path == '/api/remedios') {
          return http.Response(
            jsonEncode([
              {
                'id': 'med-1',
                'nome': 'Dipirona',
                'dosagem': '500mg',
                'horarios': ['09:00'],
                'diario': true,
                'ativo': true,
              }
            ]),
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      final repo = HttpRemedioRepository(
        baseUrl: 'https://api.exemplo.local',
        client: client,
      );
      await repo.init();

      expect(repo.isConnected, isTrue);
      expect(await repo.carregarMensagemDoDia(), 'Bom dia, Nanay!');
      final meds = await repo.carregarRemedios();
      expect(meds.length, 1);
      expect(meds.first.nome, 'Dipirona');
    });
  });

  group('AppRemedio UI', () {
    testWidgets('renderiza tela inicial com navegação e remédios padrão',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService(repository: LocalRemedioRepository());
      await storage.init();

      await tester.pumpWidget(AppRemedio(storage: storage));
      await tester.pumpAndSettle();

      expect(find.text('Hoje'), findsOneWidget);
      expect(find.text('Histórico'), findsOneWidget);
      expect(find.text('Remédios'), findsOneWidget);
      expect(find.text('Ajustes'), findsOneWidget);
      expect(find.text('Anticoncepcional'), findsOneWidget);
    });
  });
}
