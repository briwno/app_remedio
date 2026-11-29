import 'dart:async';
import 'dart:developer' as dev;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'screens/configuracoes_screen.dart';
import 'screens/historico_screen.dart';
import 'screens/home_screen.dart';
import 'screens/remedios_screen.dart';
import 'services/notification_service.dart';
import 'services/permission_service.dart';
import 'services/storage_service.dart';
import 'services/update_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final storage = StorageService();
  try {
    await storage.init().timeout(const Duration(seconds: 8));
  } catch (e, st) {
    dev.log(
      'main: storage.init demorou/falhou, iniciando com cache local',
      error: e,
      stackTrace: st,
    );
  }

  try {
    await NotificationService.init().timeout(const Duration(seconds: 5));
  } catch (e, st) {
    dev.log(
      'main: NotificationService.init falhou, app seguirá sem bloquear inicializacao',
      error: e,
      stackTrace: st,
    );
  }

  runApp(AppRemedio(storage: storage));
  unawaited(_agendarNotificacoesIniciais(storage));
}

Future<void> _agendarNotificacoesIniciais(StorageService storage) async {
  final remedios = storage.carregarRemedios();
  final notifSettings = storage.carregarNotificationSettings();
  final registrosHoje = storage.registrosDoDia(DateTime.now());
  try {
    await NotificationService.agendarNotificacoesRemedios(
      remedios,
      settings: notifSettings,
      registrosHoje: registrosHoje,
    ).timeout(const Duration(seconds: 5));
    await NotificationService.sincronizarWebPushSeInscrito(
      repository: storage.repository,
      settings: notifSettings,
      remedios: remedios,
    ).timeout(const Duration(seconds: 5));
  } catch (e, st) {
    dev.log(
      'main: agendamento inicial de notificacoes falhou',
      error: e,
      stackTrace: st,
    );
  }
}

class AppRemedio extends StatelessWidget {
  final StorageService storage;
  const AppRemedio({super.key, required this.storage});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Remédios da Nanay',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF44B4A6),
        useMaterial3: true,
        fontFamily: 'Roboto',
        scaffoldBackgroundColor: const Color(0xFFF0EBE3),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: Colors.white,
          indicatorColor: const Color(0xFF44B4A6).withValues(alpha: 0.15),
          labelTextStyle: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF44B4A6),
              );
            }
            return TextStyle(fontSize: 12, color: Colors.grey[500]);
          }),
          iconTheme: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return const IconThemeData(color: Color(0xFF44B4A6));
            }
            return IconThemeData(color: Colors.grey[400]);
          }),
        ),
      ),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('pt', 'BR')],
      locale: const Locale('pt', 'BR'),
      home: MainNavigation(storage: storage),
    );
  }
}

class MainNavigation extends StatefulWidget {
  final StorageService storage;
  const MainNavigation({super.key, required this.storage});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation>
    with WidgetsBindingObserver {
  int _currentIndex = 0;
  Timer? _syncTimer;

  late final List<Widget> _screens;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _screens = [
      HomeScreen(storage: widget.storage),
      HistoricoScreen(storage: widget.storage),
      RemediosScreen(storage: widget.storage),
      ConfiguracoesScreen(storage: widget.storage),
    ];

    _syncTimer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (mounted) {
        unawaited(widget.storage.sincronizarAgora());
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await PermissionService.verificarEMostrarDialog(context);
      if (!mounted) return;

      Future.delayed(const Duration(seconds: 3), () {
        if (!mounted) return;
        unawaited(UpdateService.verificarAtualizacao(context));
      });
    });
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(widget.storage.sincronizarAgora());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: _screens,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (i) {
          setState(() => _currentIndex = i);
          unawaited(widget.storage.sincronizarAgora());
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Hoje',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month),
            label: 'Histórico',
          ),
          NavigationDestination(
            icon: Icon(Icons.medication_outlined),
            selectedIcon: Icon(Icons.medication),
            label: 'Remédios',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Ajustes',
          ),
        ],
      ),
    );
  }
}
