import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/state/state.dart';
import 'package:mobile_app/transport/mock_bluetooth_transport.dart';
import 'package:mobile_app/ui/ui.dart';

void main() {
  group('ControlsSensorsScreen - Dashboard & Telemetry', () {
    late MockBluetoothTransport transport;
    late ApplianceStateNotifier notifier;
    int vibrationCount = 0;

    setUp(() {
      vibrationCount = 0;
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

    Widget createTestScreen({
      ApplianceStateNotifier? customNotifier,
      VoidCallback? onVibrate,
    }) {
      final activeNotifier = customNotifier ?? notifier;
      return MaterialApp(
        theme: AppTheme.lightTheme,
        home: AppScope(
          notifier: activeNotifier,
          transport: transport,
          isMockTransport: true,
          child: ControlsSensorsScreen(
            notifier: activeNotifier,
            onVibrate: onVibrate ?? () => vibrationCount++,
          ),
        ),
      );
    }

    Future<void> connectWithState({
      double temp = 24.5,
      int limit = 30,
      bool lamp = false,
      bool plug = false,
      String door = 'CLOSED',
    }) async {
      transport.currentTemp = temp;
      transport.currentLimit = limit;
      transport.lampState = lamp;
      transport.plugState = plug;
      transport.doorState = door;
      await notifier.connect('00:14:03:05:5A:B1');
    }

    testWidgets(
        'initial disconnected state displays fallback --.- °C and unknown door state',
        (tester) async {
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('controls_sensors_screen')), findsOneWidget);
      expect(find.byKey(const Key('temperature_readout')), findsOneWidget);
      expect(find.text('--.- °C'), findsOneWidget);
      expect(find.byKey(const Key('door_state_text')), findsOneWidget);
      expect(find.text('UNKNOWN'), findsOneWidget);
      expect(find.byKey(const Key('alarm_alert_banner')), findsNothing);
      expect(
          find.byKey(const Key('disconnected_gating_banner')), findsOneWidget);
    });

    testWidgets('controls are disabled when disconnected or syncing',
        (tester) async {
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      // Retired slider card must not exist on the dashboard
      expect(find.byKey(const Key('temperature_limit_card')), findsNothing);
      expect(find.byKey(const Key('temperature_limit_slider')), findsNothing);

      // In disconnected state, relay switches should be disabled
      final lampSwitch =
          tester.widget<Switch>(find.byKey(const Key('lamp_switch')));
      expect(lampSwitch.onChanged, isNull);

      final plugSwitch =
          tester.widget<Switch>(find.byKey(const Key('plug_switch')));
      expect(plugSwitch.onChanged, isNull);

      // Tapping temperature_card opens TemperatureThresholdScreen with Set Limit disabled
      await tester.tap(find.byKey(const Key('temperature_card')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('temperature_threshold_screen')),
        findsOneWidget,
      );
      final setLimitBtn = tester
          .widget<ElevatedButton>(find.byKey(const Key('set_limit_button')));
      expect(setLimitBtn.onPressed, isNull);
    });

    testWidgets('connected state displays live telemetry and enables controls',
        (tester) async {
      await connectWithState(temp: 26.8, door: 'CLOSED', limit: 32);
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('disconnected_gating_banner')), findsNothing);
      expect(find.text('DEVICES'), findsOneWidget);
      expect(find.text('26.8 °C'), findsOneWidget);
      expect(find.text('CLOSED'), findsOneWidget);
      expect(find.text('PA2'), findsOneWidget);
      expect(find.text('PA3'), findsOneWidget);

      final lampSwitch =
          tester.widget<Switch>(find.byKey(const Key('lamp_switch')));
      expect(lampSwitch.onChanged, isNotNull);
      expect(lampSwitch.value, isFalse);

      final plugSwitch =
          tester.widget<Switch>(find.byKey(const Key('plug_switch')));
      expect(plugSwitch.onChanged, isNotNull);
      expect(plugSwitch.value, isFalse);

      // Tap temperature_card to navigate to TemperatureThresholdScreen
      await tester.tap(find.byKey(const Key('temperature_card')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('temperature_threshold_screen')),
        findsOneWidget,
      );
      expect(find.text('32 °C'), findsWidgets);

      final setLimitBtn = tester
          .widget<ElevatedButton>(find.byKey(const Key('set_limit_button')));
      expect(setLimitBtn.onPressed, isNotNull);
    });

    testWidgets(
        'alarm banner appears and vibration triggers on ALARM:1 edge transition',
        (tester) async {
      await connectWithState(temp: 28.0, limit: 30);
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('alarm_alert_banner')), findsNothing);
      expect(vibrationCount, 0);

      // Trigger ALARM:1 edge
      transport.emitIncomingLine('ALARM:1');
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('alarm_alert_banner')), findsOneWidget);
      expect(find.textContaining('Temperature exceeded safety limit'),
          findsOneWidget);
      expect(vibrationCount, 1);

      // Subsequent ALARM:1 while already active should not re-trigger edge vibration
      transport.emitIncomingLine('ALARM:1');
      await tester.pump();
      await tester.pumpAndSettle();
      expect(vibrationCount, 1);

      // Clear alarm (ALARM:0) -> banner disappears
      transport.emitIncomingLine('ALARM:0');
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('alarm_alert_banner')), findsNothing);
    });

    testWidgets('door contact badge reflects OPEN and CLOSED state',
        (tester) async {
      await connectWithState(door: 'CLOSED');
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      expect(find.text('CLOSED'), findsOneWidget);

      transport.emitIncomingLine('DOOR:OPEN');
      await tester.pumpAndSettle();

      expect(find.text('OPEN'), findsOneWidget);

      transport.emitIncomingLine('DOOR:CLOSED');
      await tester.pumpAndSettle();

      expect(find.text('CLOSED'), findsOneWidget);
    });

    testWidgets(
        'lamp relay card toggles lamp and displays loading spinner while in-flight',
        (tester) async {
      await connectWithState(lamp: false);
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      // Disable autoAck to test in-flight state deterministically
      transport.autoAck = false;
      transport.clearSentLines();

      expect(find.byKey(const Key('lamp_in_flight_spinner')), findsNothing);
      final lampSwitchFinder = find.byKey(const Key('lamp_switch'));
      expect(tester.widget<Switch>(lampSwitchFinder).value, isFalse);

      // Tap lamp switch to turn ON
      await tester.tap(lampSwitchFinder);
      await tester.pump();

      // In flight: switch disabled and spinner visible
      expect(notifier.state.isLampInFlight, isTrue);
      expect(find.byKey(const Key('lamp_in_flight_spinner')), findsOneWidget);
      expect(tester.widget<Switch>(lampSwitchFinder).onChanged, isNull);
      expect(transport.sentLines, contains('LAMP:1'));

      // ACK arrives from board
      transport.emitIncomingLine('ACK:LAMP:1');
      await tester.pumpAndSettle();

      expect(notifier.state.isLampInFlight, isFalse);
      expect(notifier.state.isLampOn, isTrue);
      expect(find.byKey(const Key('lamp_in_flight_spinner')), findsNothing);
      expect(tester.widget<Switch>(lampSwitchFinder).value, isTrue);
      expect(tester.widget<Switch>(lampSwitchFinder).onChanged, isNotNull);
    });

    testWidgets(
        'power plug card toggles plug and displays loading spinner while in-flight',
        (tester) async {
      await connectWithState(plug: false);
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      // Disable autoAck to test in-flight state deterministically
      transport.autoAck = false;
      transport.clearSentLines();

      expect(find.byKey(const Key('plug_in_flight_spinner')), findsNothing);
      final plugSwitchFinder = find.byKey(const Key('plug_switch'));
      expect(tester.widget<Switch>(plugSwitchFinder).value, isFalse);

      // Tap plug switch to turn ON
      await tester.tap(plugSwitchFinder);
      await tester.pump();

      // In flight: switch disabled and spinner visible
      expect(notifier.state.isPlugInFlight, isTrue);
      expect(find.byKey(const Key('plug_in_flight_spinner')), findsOneWidget);
      expect(tester.widget<Switch>(plugSwitchFinder).onChanged, isNull);
      expect(transport.sentLines, contains('PLUG:1'));

      // ACK arrives from board
      transport.emitIncomingLine('ACK:PLUG:1');
      await tester.pumpAndSettle();

      expect(notifier.state.isPlugInFlight, isFalse);
      expect(notifier.state.isPlugOn, isTrue);
      expect(find.byKey(const Key('plug_in_flight_spinner')), findsNothing);
      expect(tester.widget<Switch>(plugSwitchFinder).value, isTrue);
      expect(tester.widget<Switch>(plugSwitchFinder).onChanged, isNotNull);
    });

    testWidgets(
        'tapping temperature_card opens dial screen and Set Limit dispatches LIMIT:<N>',
        (tester) async {
      await connectWithState(limit: 30);
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      // Navigate to TemperatureThresholdScreen
      await tester.tap(find.byKey(const Key('temperature_card')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('temperature_threshold_screen')),
        findsOneWidget,
      );

      // Disable autoAck to test in-flight state deterministically
      transport.autoAck = false;
      transport.clearSentLines();

      final dialFinder = find.byKey(const Key('temperature_limit_dial'));
      final setLimitBtnFinder = find.byKey(const Key('set_limit_button'));

      expect(find.byKey(const Key('set_limit_spinner')), findsNothing);

      // Tap right bottom dead-zone of the dial (clamps to 50 °C)
      final center = tester.getCenter(dialFinder);
      await tester.tapAt(Offset(center.dx + 35, center.dy + 60));
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const Key('temperature_limit_value'))).data,
        '50 °C',
      );

      // Tap Set Limit button
      await tester.tap(setLimitBtnFinder);
      await tester.pump();

      expect(notifier.state.isLimitInFlight, isTrue);
      expect(find.byKey(const Key('set_limit_spinner')), findsOneWidget);
      expect(transport.sentLines, contains('LIMIT:50'));

      // ACK arrives
      transport.emitIncomingLine('ACK:LIMIT:50');
      await tester.pumpAndSettle();

      expect(notifier.state.isLimitInFlight, isFalse);
      expect(notifier.state.temperatureLimit, 50);
      expect(find.byKey(const Key('set_limit_spinner')), findsNothing);
    });

    testWidgets(
        'DEVICES 2-column grid renders without overflow on narrow screens',
        (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await connectWithState(temp: 25.0, limit: 30, lamp: true, plug: false);
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('temperature_card')), findsOneWidget);
      expect(find.byKey(const Key('door_status_card')), findsOneWidget);
      expect(find.byKey(const Key('lamp_relay_card')), findsOneWidget);
      expect(find.byKey(const Key('plug_relay_card')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
