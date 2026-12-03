import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/state/state.dart';
import 'package:mobile_app/transport/mock_bluetooth_transport.dart';
import 'package:mobile_app/ui/ui.dart';

void main() {
  group('TemperatureThresholdScreen', () {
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

    Widget createTestScreen({ApplianceStateNotifier? customNotifier}) {
      final activeNotifier = customNotifier ?? notifier;
      return MaterialApp(
        theme: AppTheme.lightTheme,
        home: AppScope(
          notifier: activeNotifier,
          transport: transport,
          isMockTransport: true,
          child: TemperatureThresholdScreen(notifier: activeNotifier),
        ),
      );
    }

    Future<void> connectWithState({
      double temp = 24.5,
      int limit = 30,
    }) async {
      transport.currentTemp = temp;
      transport.currentLimit = limit;
      await notifier.connect('00:14:03:05:5A:B1');
    }

    testWidgets(
        'displays fallback temp and current limit when disconnected, and gates controls',
        (tester) async {
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('temperature_threshold_screen')),
        findsOneWidget,
      );
      expect(find.text('Temperature Threshold'), findsOneWidget);
      expect(find.text('Current temp.'), findsOneWidget);
      expect(find.text('--.- °C'), findsOneWidget);
      expect(find.text('Current limit'), findsOneWidget);
      expect(find.text('30 °C'), findsWidgets);
      expect(
        find.byKey(const Key('temperature_limit_value')),
        findsOneWidget,
      );

      final setLimitBtn = tester.widget<ElevatedButton>(
        find.byKey(const Key('set_limit_button')),
      );
      expect(setLimitBtn.onPressed, isNull);

      // Tapping the dial while disconnected must not change the draft value
      final dialFinder = find.byKey(const Key('temperature_limit_dial'));
      final dialCenter = tester.getCenter(dialFinder);
      await tester.tapAt(Offset(dialCenter.dx, dialCenter.dy - 60));
      await tester.pumpAndSettle();

      final limitText = tester.widget<Text>(
        find.byKey(const Key('temperature_limit_value')),
      );
      expect(limitText.data, '30 °C');
    });

    testWidgets('connected state displays live current temp and current limit',
        (tester) async {
      await connectWithState(temp: 26.8, limit: 32);
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      expect(find.text('26.8 °C'), findsOneWidget);
      expect(find.text('32 °C'), findsWidgets);

      final setLimitBtn = tester.widget<ElevatedButton>(
        find.byKey(const Key('set_limit_button')),
      );
      expect(setLimitBtn.onPressed, isNotNull);
    });

    testWidgets(
        'rotary dial tap and drag update temperature_limit_value with dead-zone clamping',
        (tester) async {
      await connectWithState(temp: 25.0, limit: 30);
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      final dialFinder = find.byKey(const Key('temperature_limit_dial'));
      final center = tester.getCenter(dialFinder);

      // Tap top (12 o'clock = 270 deg => midpoint 32.5 -> 33 °C)
      await tester.tapAt(Offset(center.dx, center.dy - 70));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const Key('temperature_limit_value'))).data,
        '33 °C',
      );

      // Tap left bottom dead-zone (7 o'clock = 120 deg => clamps to 15 °C)
      await tester.tapAt(Offset(center.dx - 35, center.dy + 60));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const Key('temperature_limit_value'))).data,
        '15 °C',
      );

      // Tap right bottom dead-zone (5 o'clock = 60 deg => clamps to 50 °C)
      await tester.tapAt(Offset(center.dx + 35, center.dy + 60));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const Key('temperature_limit_value'))).data,
        '50 °C',
      );

      // Drag from top (12 o'clock) to 3 o'clock (0 deg -> rel 210/240 -> ~46 °C)
      await tester.dragFrom(
        Offset(center.dx, center.dy - 70),
        const Offset(70, 70),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const Key('temperature_limit_value'))).data,
        '46 °C',
      );
    });

    testWidgets(
        'set_limit_button dispatches LIMIT:<N>, shows set_limit_spinner while in flight, and stays on-screen',
        (tester) async {
      await connectWithState(temp: 25.0, limit: 30);
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      transport.autoAck = false;
      transport.clearSentLines();

      // Tap top-right (~2 o'clock = 330 deg => rel 180/240 = 0.75 => 41 °C)
      final dialFinder = find.byKey(const Key('temperature_limit_dial'));
      final center = tester.getCenter(dialFinder);
      await tester.tapAt(Offset(center.dx + 60, center.dy - 35));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const Key('temperature_limit_value'))).data,
        '41 °C',
      );

      expect(find.byKey(const Key('set_limit_spinner')), findsNothing);

      final setLimitBtnFinder = find.byKey(const Key('set_limit_button'));
      await tester.ensureVisible(setLimitBtnFinder);
      await tester.tap(setLimitBtnFinder);
      await tester.pump();

      expect(notifier.state.isLimitInFlight, isTrue);
      expect(find.byKey(const Key('set_limit_spinner')), findsOneWidget);
      expect(
        tester.widget<ElevatedButton>(setLimitBtnFinder).onPressed,
        isNull,
      );
      expect(transport.sentLines, contains('LIMIT:41'));

      // Acknowledge from board
      transport.emitIncomingLine('ACK:LIMIT:41');
      await tester.pumpAndSettle();

      expect(notifier.state.isLimitInFlight, isFalse);
      expect(notifier.state.temperatureLimit, 41);
      expect(find.byKey(const Key('set_limit_spinner')), findsNothing);
      // Stays on screen
      expect(
        find.byKey(const Key('temperature_threshold_screen')),
        findsOneWidget,
      );
      expect(find.text('41 °C'), findsWidgets);
    });

    testWidgets('displays alarm banner when alarm is active', (tester) async {
      await connectWithState(temp: 45.0, limit: 30);
      transport.emitIncomingLine('ALARM:1');
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('alarm_alert_banner')), findsOneWidget);
      expect(find.byKey(const Key('alarm_alert_text')), findsOneWidget);
    });

    testWidgets('displays threshold_error_banner on error and dismisses on tap',
        (tester) async {
      await connectWithState(temp: 25.0, limit: 30);
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      transport.autoAck = false;
      final setLimitBtnFinder = find.byKey(const Key('set_limit_button'));
      await tester.ensureVisible(setLimitBtnFinder);
      await tester.tap(setLimitBtnFinder);
      await tester.pump();

      // Wait for commandTimeout (100ms) to trigger an error message
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('threshold_error_banner')), findsOneWidget);
      expect(notifier.state.errorMessage, isNotNull);
      expect(find.text(notifier.state.errorMessage!), findsOneWidget);

      // Tap close icon to dismiss
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('threshold_error_banner')),
          matching: find.byIcon(Icons.close),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('threshold_error_banner')), findsNothing);
      expect(notifier.state.errorMessage, isNull);
    });

    testWidgets(
        'remote LIMIT:<N> updates synchronize temperature_limit_value when not in flight',
        (tester) async {
      await connectWithState(temp: 25.0, limit: 30);
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const Key('temperature_limit_value'))).data,
        '30 °C',
      );

      // Remote update while not in flight should sync both readout and dial value
      transport.emitIncomingLine('LIMIT:38');
      await tester.pumpAndSettle();

      expect(notifier.state.temperatureLimit, 38);
      expect(
        tester.widget<Text>(find.byKey(const Key('temperature_limit_value'))).data,
        '38 °C',
      );
    });
  });
}
