import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/main.dart';
import 'package:mobile_app/state/state.dart';
import 'package:mobile_app/transport/mock_bluetooth_transport.dart';
import 'package:mobile_app/ui/ui.dart';
import 'package:mobile_app/voice/speech_to_text_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NoOpSpeechService implements SpeechToTextService {
  int initializeCallCount = 0;
  int startListeningCallCount = 0;

  @override
  bool get isListening => false;

  @override
  Future<SpeechInitStatus> initialize({
    SpeechServiceErrorCallback? onError,
    SpeechServiceStatusCallback? onStatus,
  }) async {
    initializeCallCount++;
    return SpeechInitStatus.ready;
  }

  @override
  Future<void> startListening({
    required SpeechTranscriptCallback onFinalResult,
    SpeechTranscriptCallback? onPartialResult,
  }) async {
    startListeningCallCount++;
  }

  @override
  Future<void> stopListening() async {}

  @override
  Future<void> cancelListening() async {}
}

void main() {
  group('HomeScreen & BottomNavigationBar Navigation', () {
    late MockBluetoothTransport transport;
    late ApplianceStateNotifier notifier;

    setUp(() {
      transport = MockBluetoothTransport(autoAck: true);
      notifier = ApplianceStateNotifier(
        transport: transport,
        commandTimeout: const Duration(milliseconds: 100),
        syncTimeout: const Duration(milliseconds: 100),
      );
    });

    tearDown(() async {
      notifier.dispose();
      await transport.dispose();
    });

    Widget createTestApp({int initialIndex = 0}) {
      return AppScope(
        notifier: notifier,
        transport: transport,
        isMockTransport: true,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: HomeScreen(initialIndex: initialIndex),
        ),
      );
    }

    testWidgets('initial view renders Smart home dashboard without bottom nav bar',
        (tester) async {
      await tester.pumpWidget(createTestApp());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('controls_sensors_screen')), findsOneWidget);
      expect(find.byKey(const Key('door_logs_screen')), findsNothing);
      expect(find.byKey(const Key('bluetooth_settings_screen')), findsNothing);
      expect(find.byKey(const Key('bottom_navigation_bar')), findsNothing);

      // Verify AppBar title and centered larger mic button
      expect(find.text('Smart home'), findsOneWidget);
      final micSize = tester.getSize(find.byKey(const Key('voice_command_button')));
      expect(micSize.width, 64);
      expect(micSize.height, 64);

      final micMaterial = tester.widget<Material>(
        find.descendant(
          of: find.byKey(const Key('voice_command_button')),
          matching: find.byType(Material),
        ),
      );
      expect(
        micMaterial.shape,
        const CircleBorder(side: BorderSide(color: Colors.white, width: 3)),
      );
    });

    testWidgets('tapping Door Contact card opens Door Logs screen',
        (tester) async {
      await tester.pumpWidget(createTestApp());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('door_status_card')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('door_logs_screen')), findsOneWidget);
      expect(find.widgetWithText(AppBar, 'Door Event Logs'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('controls_sensors_screen')), findsOneWidget);
    });

    testWidgets('tapping Bluetooth badge opens Bluetooth Settings screen',
        (tester) async {
      await tester.pumpWidget(createTestApp());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('app_bar_connection_badge')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('bluetooth_settings_screen')), findsOneWidget);
      expect(find.widgetWithText(AppBar, 'Bluetooth Settings'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('controls_sensors_screen')), findsOneWidget);
      expect(find.text('Smart home'), findsOneWidget);
    });

    testWidgets('AppBar connection badge updates when connection state changes',
        (tester) async {
      await tester.pumpWidget(createTestApp());
      await tester.pumpAndSettle();

      // Initially disconnected
      expect(find.byKey(const Key('app_bar_connection_badge')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('app_bar_connection_badge')),
          matching: find.text('DISCONNECTED'),
        ),
        findsOneWidget,
      );

      // Connect transport to mock address
      final connectFuture = notifier.connect('00:14:03:05:5A:B1');
      await tester.pump();

      // Status should transition to connecting / syncing
      expect(
        find.textContaining(RegExp(r'CONNECTING|SYNCING|CONNECTED')),
        findsWidgets,
      );

      await connectFuture;
      await tester.pumpAndSettle();

      expect(find.text('CONNECTED'), findsWidgets);
    });

    testWidgets(
        'tapping Door Contact card opens Door Logs without triggering voice listening',
        (tester) async {
      final speechService = _NoOpSpeechService();
      await tester.pumpWidget(
        AppScope(
          notifier: notifier,
          transport: transport,
          isMockTransport: true,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: HomeScreen(speechService: speechService),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('door_status_card')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('door_logs_screen')), findsOneWidget);
      expect(find.widgetWithText(AppBar, 'Door Event Logs'), findsOneWidget);
      expect(speechService.initializeCallCount, 0);
      expect(speechService.startListeningCallCount, 0);
      expect(find.byKey(const Key('voice_status_banner')), findsNothing);
    });

    testWidgets(
        'theme mode menu switches between Light, Dark, and System and persists selection',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        HomeAppliancesApp(
          initialTransport: transport,
          initialNotifier: notifier,
          initialSpeechService: _NoOpSpeechService(),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.system,
      );

      await tester.tap(find.byKey(const Key('theme_mode_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('theme_mode_option_dark')));
      await tester.pumpAndSettle();

      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );

      await tester.tap(find.byKey(const Key('theme_mode_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('theme_mode_option_light')));
      await tester.pumpAndSettle();

      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.light,
      );

      await tester.tap(find.byKey(const Key('theme_mode_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('theme_mode_option_system')));
      await tester.pumpAndSettle();

      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.system,
      );

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('app_theme_mode'), 'system');
    });
  });
}
