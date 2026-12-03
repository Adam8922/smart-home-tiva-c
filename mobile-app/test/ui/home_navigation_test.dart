import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/state/state.dart';
import 'package:mobile_app/transport/mock_bluetooth_transport.dart';
import 'package:mobile_app/ui/ui.dart';
import 'package:mobile_app/voice/speech_to_text_service.dart';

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

    testWidgets('initial view renders Tab 0 (Controls & Sensors)', (tester) async {
      await tester.pumpWidget(createTestApp());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('controls_sensors_screen')), findsOneWidget);
      expect(find.byKey(const Key('door_logs_screen')), findsNothing);
      expect(find.byKey(const Key('bluetooth_settings_screen')), findsNothing);

      // Verify AppBar title for tab 0
      expect(find.text('Controls & Sensors'), findsOneWidget);

      // Verify bottom navigation bar has 3 items
      final navBar = tester.widget<BottomNavigationBar>(
        find.byKey(const Key('bottom_navigation_bar')),
      );
      expect(navBar.items.length, 3);
      expect(navBar.currentIndex, 0);
    });

    testWidgets('tapping Door Logs tab switches active view to Tab 1', (tester) async {
      await tester.pumpWidget(createTestApp());
      await tester.pumpAndSettle();

      // Tap tab 1 (Door Logs)
      await tester.tap(find.text('Door Logs'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('door_logs_screen')), findsOneWidget);
      expect(find.widgetWithText(AppBar, 'Door Event Logs'), findsOneWidget);

      final navBar = tester.widget<BottomNavigationBar>(
        find.byKey(const Key('bottom_navigation_bar')),
      );
      expect(navBar.currentIndex, 1);
    });

    testWidgets('tapping Bluetooth tab switches active view to Tab 2', (tester) async {
      await tester.pumpWidget(createTestApp());
      await tester.pumpAndSettle();

      // Tap tab 2 (Bluetooth)
      await tester.tap(find.text('Bluetooth'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('bluetooth_settings_screen')), findsOneWidget);
      expect(find.text('Bluetooth Settings'), findsOneWidget);

      final navBar = tester.widget<BottomNavigationBar>(
        find.byKey(const Key('bottom_navigation_bar')),
      );
      expect(navBar.currentIndex, 2);
    });

    testWidgets('switching tabs preserves state across IndexedStack', (tester) async {
      await tester.pumpWidget(createTestApp());
      await tester.pumpAndSettle();

      // Switch to tab 2
      await tester.tap(find.text('Bluetooth'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('bluetooth_settings_screen')), findsOneWidget);

      // Switch back to tab 0
      await tester.tap(find.text('Controls'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('controls_sensors_screen')), findsOneWidget);
      expect(find.text('Controls & Sensors'), findsOneWidget);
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

    testWidgets('tapping Door Logs icon switches to Tab 1 without triggering voice listening',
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

      await tester.tap(find.byIcon(Icons.history_outlined));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('door_logs_screen')), findsOneWidget);
      expect(find.widgetWithText(AppBar, 'Door Event Logs'), findsOneWidget);
      expect(speechService.initializeCallCount, 0);
      expect(speechService.startListeningCallCount, 0);
      expect(find.byKey(const Key('voice_status_banner')), findsNothing);

      final navBar = tester.widget<BottomNavigationBar>(
        find.byKey(const Key('bottom_navigation_bar')),
      );
      expect(navBar.currentIndex, 1);
    });

    testWidgets('renders correctly when starting directly at initialIndex = 2',
        (tester) async {
      await tester.pumpWidget(createTestApp(initialIndex: 2));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('bluetooth_settings_screen')), findsOneWidget);
      expect(find.text('Bluetooth Settings'), findsOneWidget);

      final navBar = tester.widget<BottomNavigationBar>(
        find.byKey(const Key('bottom_navigation_bar')),
      );
      expect(navBar.currentIndex, 2);
    });
  });
}
