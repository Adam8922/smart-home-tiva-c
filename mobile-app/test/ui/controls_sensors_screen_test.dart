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
      bool securityMode = false,
      bool buzzer = false,
      bool motionEnabled = true,
    }) async {
      transport.currentTemp = temp;
      transport.currentLimit = limit;
      transport.lampState = lamp;
      transport.plugState = plug;
      transport.doorState = door;
      transport.securityMode = securityMode;
      transport.buzzerState = buzzer;
      transport.motionSensorEnabled = motionEnabled;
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

      // Retired slider card and Switch controls must not exist on the dashboard
      expect(find.byKey(const Key('temperature_limit_card')), findsNothing);
      expect(find.byKey(const Key('temperature_limit_slider')), findsNothing);
      expect(find.byType(Switch), findsNothing);

      // In disconnected state, tapping relay cards does not send commands
      transport.clearSentLines();
      await tester.tap(find.byKey(const Key('lamp_relay_card')));
      await tester.tap(find.byKey(const Key('plug_relay_card')));
      await tester.pump();
      expect(transport.sentLines, isEmpty);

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
      expect(find.text('Room Lamp'), findsOneWidget);
      expect(find.text('220V Lamp'), findsNothing);
      expect(find.text('ON/OFF Switch'), findsOneWidget);
      expect(find.text('Wall outlet'), findsOneWidget);
      expect(find.text('Door sensor'), findsOneWidget);
      expect(find.text('Motion Sensor'), findsOneWidget);
      expect(find.text('Window'), findsOneWidget);
      expect(find.text('PA2'), findsNothing);
      expect(find.text('PA3'), findsNothing);
      expect(find.text('Reed sensor (PB2)'), findsNothing);

      expect(find.text('OFF'), findsNWidgets(3));
      final lampBox = tester
          .widget<Container>(find.byKey(const Key('lamp_relay_card')))
          .decoration as BoxDecoration;
      final plugBox = tester
          .widget<Container>(find.byKey(const Key('plug_relay_card')))
          .decoration as BoxDecoration;
      expect(lampBox.color, AppTheme.lightSurface);
      expect(plugBox.color, AppTheme.lightSurface);

      // All six dashboard controls have identical width and height
      final tempSize = tester.getSize(find.byKey(const Key('temperature_card')));
      final doorSize = tester.getSize(find.byKey(const Key('door_status_card')));
      final lampSize = tester.getSize(find.byKey(const Key('lamp_relay_card')));
      final plugSize = tester.getSize(find.byKey(const Key('plug_relay_card')));
      final motionSize =
          tester.getSize(find.byKey(const Key('motion_sensor_card')));
      final windowSize =
          tester.getSize(find.byKey(const Key('window_navigation_card')));
      expect(doorSize, tempSize);
      expect(lampSize, tempSize);
      expect(plugSize, tempSize);
      expect(motionSize, tempSize);
      expect(windowSize, tempSize);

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
        'motion control toggles and window card opens dedicated controls',
        (tester) async {
      await connectWithState();
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      transport.autoAck = false;
      transport.clearSentLines();

      final motionCard = find.byKey(const Key('motion_sensor_card'));
      await tester.ensureVisible(motionCard);
      await tester.tap(motionCard);
      await tester.pump();

      expect(transport.sentLines, ['MOTION:0']);
      expect(notifier.state.isMotionSensorInFlight, isTrue);
      expect(notifier.state.isMotionSensorEnabled, isTrue);
      transport.emitIncomingLine('ACK:MOTION:0');
      await tester.pumpAndSettle();
      expect(notifier.state.isMotionSensorEnabled, isFalse);

      final windowCard = find.byKey(const Key('window_navigation_card'));
      await tester.ensureVisible(windowCard);
      await tester.tap(windowCard);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('window_control_screen')), findsOneWidget);
      expect(find.byKey(const Key('window_open_button')), findsOneWidget);
      expect(find.byKey(const Key('window_stop_button')), findsOneWidget);
      expect(find.byKey(const Key('window_close_button')), findsOneWidget);
      expect(find.byKey(const Key('window_position_slider')), findsOneWidget);

      await tester.tap(find.byKey(const Key('window_open_button')));
      await tester.pump();
      expect(transport.sentLines, ['MOTION:0', 'MOTOR:OPEN']);
      transport.emitIncomingLine('ACK:MOTOR:OPEN');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('window_stop_button')));
      await tester.pump();
      expect(transport.sentLines, ['MOTION:0', 'MOTOR:OPEN', 'MOTOR:STOP']);
      transport.emitIncomingLine('ACK:MOTOR:STOP');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('window_close_button')));
      await tester.pump();
      expect(
        transport.sentLines,
        ['MOTION:0', 'MOTOR:OPEN', 'MOTOR:STOP', 'MOTOR:CLOSE'],
      );
      transport.emitIncomingLine('ACK:MOTOR:CLOSE');
      await tester.pumpAndSettle();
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
      final lampCardFinder = find.byKey(const Key('lamp_relay_card'));
      expect(
        (tester.widget<Container>(lampCardFinder).decoration as BoxDecoration)
            .color,
        AppTheme.lightSurface,
      );

      // Tap lamp card to turn ON
      await tester.tap(lampCardFinder);
      await tester.pump();

      // In flight: spinner visible and additional taps ignored
      expect(notifier.state.isLampInFlight, isTrue);
      expect(find.byKey(const Key('lamp_in_flight_spinner')), findsOneWidget);
      expect(transport.sentLines, contains('LAMP:1'));

      // ACK arrives from board -> card turns vibrant blue
      transport.emitIncomingLine('ACK:LAMP:1');
      await tester.pumpAndSettle();

      expect(notifier.state.isLampInFlight, isFalse);
      expect(notifier.state.isLampOn, isTrue);
      expect(find.byKey(const Key('lamp_in_flight_spinner')), findsNothing);
      expect(
        (tester.widget<Container>(lampCardFinder).decoration as BoxDecoration)
            .color,
        AppTheme.primarySeed,
      );
      expect(
        find.descendant(of: lampCardFinder, matching: find.text('ON')),
        findsOneWidget,
      );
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
      final plugCardFinder = find.byKey(const Key('plug_relay_card'));
      expect(
        (tester.widget<Container>(plugCardFinder).decoration as BoxDecoration)
            .color,
        AppTheme.lightSurface,
      );

      // Tap plug card to turn ON
      await tester.tap(plugCardFinder);
      await tester.pump();

      // In flight: spinner visible
      expect(notifier.state.isPlugInFlight, isTrue);
      expect(find.byKey(const Key('plug_in_flight_spinner')), findsOneWidget);
      expect(transport.sentLines, contains('PLUG:1'));

      // ACK arrives from board -> card turns vibrant blue
      transport.emitIncomingLine('ACK:PLUG:1');
      await tester.pumpAndSettle();

      expect(notifier.state.isPlugInFlight, isFalse);
      expect(notifier.state.isPlugOn, isTrue);
      expect(find.byKey(const Key('plug_in_flight_spinner')), findsNothing);
      expect(
        (tester.widget<Container>(plugCardFinder).decoration as BoxDecoration)
            .color,
        AppTheme.primarySeed,
      );
      expect(
        find.descendant(of: plugCardFinder, matching: find.text('ON')),
        findsOneWidget,
      );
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
      expect(find.byKey(const Key('close_all_button')), findsOneWidget);

      final headerRect = tester.getRect(find.byKey(const Key('smart_home_header')));
      final tempRect = tester.getRect(find.byKey(const Key('temperature_card')));
      final doorRect = tester.getRect(find.byKey(const Key('door_status_card')));
      expect(headerRect.bottom, greaterThan(tempRect.top));
      expect(headerRect.bottom, greaterThan(doorRect.top));
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'SmartHomeHeader renders and sits built onto upper Temp and Door cards',
        (tester) async {
      await connectWithState(temp: 24.0, limit: 30, lamp: false, plug: false);
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      final headerFinder = find.byKey(const Key('smart_home_header'));
      expect(headerFinder, findsOneWidget);
      expect(find.text('Welcome Home'), findsOneWidget);
      expect(find.text('Team 27 \'s Smart Home'), findsOneWidget);

      final titleRect = tester.getRect(find.text('Team 27 \'s Smart Home'));
      final closeAllRect = tester.getRect(find.byKey(const Key('close_all_button')));
      final devicesRect = tester.getRect(find.text('DEVICES'));
      expect(closeAllRect.top, greaterThanOrEqualTo(titleRect.bottom));
      expect(devicesRect.top, greaterThanOrEqualTo(closeAllRect.bottom));

      final headerRect = tester.getRect(headerFinder);
      final tempRect = tester.getRect(find.byKey(const Key('temperature_card')));
      final doorRect = tester.getRect(find.byKey(const Key('door_status_card')));

      // Header base tucks slightly behind the top edge of both upper cards
      expect(headerRect.top, lessThan(tempRect.top));
      expect(headerRect.bottom, greaterThan(tempRect.top));
      expect(headerRect.bottom, greaterThan(doorRect.top));
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'Close All button gating reflects connection, relay states, and in-flight flags',
        (tester) async {
      // Disconnected: disabled
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      FilledButton closeAllBtn() =>
          tester.widget<FilledButton>(find.byKey(const Key('close_all_button')));

      expect(closeAllBtn().onPressed, isNull);

      // Connected, both OFF: disabled
      await connectWithState(lamp: false, plug: false);
      await tester.pumpAndSettle();
      expect(closeAllBtn().onPressed, isNull);

      // Connected, Lamp ON, Plug OFF: enabled
      transport.emitIncomingLine('LAMP:1');
      await tester.pumpAndSettle();
      expect(closeAllBtn().onPressed, isNotNull);

      // While Lamp is in flight, Close All is disabled
      transport.autoAck = false;
      await tester.tap(find.byKey(const Key('lamp_relay_card')));
      await tester.pump();
      expect(notifier.state.isLampInFlight, isTrue);
      expect(closeAllBtn().onPressed, isNull);

      transport.emitIncomingLine('ACK:LAMP:1');
      await tester.pumpAndSettle();

      // Lamp OFF, Plug ON: enabled
      transport.emitIncomingLine('LAMP:0');
      transport.emitIncomingLine('PLUG:1');
      await tester.pumpAndSettle();
      expect(closeAllBtn().onPressed, isNotNull);

      // While Plug is in flight, Close All is disabled
      await tester.tap(find.byKey(const Key('plug_relay_card')));
      await tester.pump();
      expect(notifier.state.isPlugInFlight, isTrue);
      expect(closeAllBtn().onPressed, isNull);

      transport.emitIncomingLine('ACK:PLUG:0');
      await tester.pumpAndSettle();
      expect(closeAllBtn().onPressed, isNull);
    });

    testWidgets(
        'tapping Close All locks both relays upfront, dispatches sequentially, and ignores mid-sequence card taps',
        (tester) async {
      await connectWithState(lamp: true, plug: true);
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      transport.autoAck = false;
      transport.clearSentLines();

      await tester.tap(find.byKey(const Key('close_all_button')));
      await tester.pump();

      // Both spinners appear upfront and only LAMP:0 has been sent
      expect(find.byKey(const Key('lamp_in_flight_spinner')), findsOneWidget);
      expect(find.byKey(const Key('plug_in_flight_spinner')), findsOneWidget);
      expect(transport.sentLines, ['LAMP:0']);

      // Mid-sequence tap on Plug card is ignored while Plug is locked
      await tester.tap(find.byKey(const Key('plug_relay_card')));
      await tester.pump();
      expect(transport.sentLines, ['LAMP:0']);

      // ACK LAMP:0 -> Lamp turns OFF, PLUG:0 dispatches
      transport.emitIncomingLine('ACK:LAMP:0');
      await tester.pump();

      expect(notifier.state.isLampOn, isFalse);
      expect(find.byKey(const Key('lamp_in_flight_spinner')), findsNothing);
      expect(find.byKey(const Key('plug_in_flight_spinner')), findsOneWidget);
      expect(transport.sentLines, ['LAMP:0', 'PLUG:0']);

      // ACK PLUG:0 -> Plug turns OFF, Close All becomes disabled
      transport.emitIncomingLine('ACK:PLUG:0');
      await tester.pumpAndSettle();

      expect(notifier.state.isLampOn, isFalse);
      expect(notifier.state.isPlugOn, isFalse);
      expect(find.byKey(const Key('plug_in_flight_spinner')), findsNothing);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('close_all_button')))
            .onPressed,
        isNull,
      );
    });

    testWidgets(
        'Close All partial failure updates ACKed relay and preserves timeout error banner',
        (tester) async {
      await connectWithState(lamp: true, plug: true);
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      transport.autoAck = false;
      transport.clearSentLines();

      await tester.tap(find.byKey(const Key('close_all_button')));
      await tester.pump();
      expect(transport.sentLines, ['LAMP:0']);

      // Advance past commandTimeout (100ms) so LAMP:0 times out and PLUG:0 dispatches
      await tester.pump(const Duration(milliseconds: 120));
      expect(transport.sentLines, ['LAMP:0', 'PLUG:0']);

      // ACK PLUG:0 -> Plug turns OFF, Lamp stays ON, LAMP:0 error banner preserved
      transport.emitIncomingLine('ACK:PLUG:0');
      await tester.pumpAndSettle();

      expect(notifier.state.isLampOn, isTrue);
      expect(notifier.state.isPlugOn, isFalse);
      final errorBanner = find.byKey(const Key('dashboard_error_banner'));
      expect(errorBanner, findsOneWidget);
      expect(find.text('Command timed out: LAMP:0'), findsOneWidget);
      expect(
        tester.getRect(errorBanner).bottom,
        lessThanOrEqualTo(
          tester.getSize(find.byKey(const Key('controls_sensors_screen'))).height,
        ),
      );
    });

    testWidgets(
        'house illustration security toggle is disabled when disconnected',
        (tester) async {
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      final houseBtnFinder = find.byKey(const Key('security_mode_house_button'));
      expect(houseBtnFinder, findsOneWidget);

      final inkWell = tester.widget<InkWell>(houseBtnFinder);
      expect(inkWell.onTap, isNull);

      transport.clearSentLines();
      await tester.tap(houseBtnFinder);
      await tester.pump();
      expect(transport.sentLines, isEmpty);
      expect(notifier.state.isSecurityModeEnabled, isFalse);
    });

    testWidgets(
        'tapping house illustration arms and disarms Security Mode pessimistically with shield overlay and spinner',
        (tester) async {
      await connectWithState(securityMode: false);
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      final houseBtnFinder = find.byKey(const Key('security_mode_house_button'));
      SmartHomeIllustrationPainter housePainter() {
        final customPaint = tester.widget<CustomPaint>(
          find.byKey(const Key('smart_home_illustration_paint')),
        );
        return customPaint.painter! as SmartHomeIllustrationPainter;
      }

      expect(housePainter().isSecurityModeEnabled, isFalse);
      expect(
        find.byKey(const Key('security_mode_in_flight_spinner')),
        findsNothing,
      );

      // Disable autoAck to verify pessimistic in-flight indicator & tap gating
      transport.autoAck = false;
      transport.clearSentLines();

      await tester.tap(houseBtnFinder);
      await tester.pump();

      expect(notifier.state.isSecurityModeInFlight, isTrue);
      expect(notifier.state.isSecurityModeEnabled, isFalse);
      expect(housePainter().isSecurityModeEnabled, isFalse);
      expect(
        find.byKey(const Key('security_mode_in_flight_spinner')),
        findsOneWidget,
      );
      expect(tester.widget<InkWell>(houseBtnFinder).onTap, isNull);
      expect(transport.sentLines, ['SEC:1']);

      // Additional tap while in flight is ignored
      await tester.tap(houseBtnFinder);
      await tester.pump();
      expect(transport.sentLines, ['SEC:1']);

      // ACK:SEC:1 arrives -> shield overlay becomes armed & spinner hides
      transport.emitIncomingLine('ACK:SEC:1');
      await tester.pumpAndSettle();

      expect(notifier.state.isSecurityModeInFlight, isFalse);
      expect(notifier.state.isSecurityModeEnabled, isTrue);
      expect(housePainter().isSecurityModeEnabled, isTrue);
      expect(
        find.byKey(const Key('security_mode_in_flight_spinner')),
        findsNothing,
      );
      expect(tester.widget<InkWell>(houseBtnFinder).onTap, isNotNull);

      // Tap again to disarm -> sends SEC:0 -> ACK:SEC:0 disarms
      await tester.tap(houseBtnFinder);
      await tester.pump();
      expect(transport.sentLines, ['SEC:1', 'SEC:0']);
      expect(notifier.state.isSecurityModeInFlight, isTrue);

      transport.emitIncomingLine('ACK:SEC:0');
      await tester.pumpAndSettle();

      expect(notifier.state.isSecurityModeInFlight, isFalse);
      expect(notifier.state.isSecurityModeEnabled, isFalse);
      expect(housePainter().isSecurityModeEnabled, isFalse);
    });

    testWidgets(
        'tapping Door Contact card opens Door Logs without toggling Security Mode',
        (tester) async {
      await connectWithState(securityMode: false);
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      transport.clearSentLines();
      await tester.tap(find.byKey(const Key('door_status_card')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('door_logs_screen')), findsOneWidget);
      expect(transport.sentLines, isEmpty);
      expect(notifier.state.isSecurityModeEnabled, isFalse);
    });

    testWidgets(
        'door breach while armed shows SecurityAlertBanner alongside AlarmAlertBanner, tints shield red, and vibrates once',
        (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await connectWithState(
        temp: 35.0,
        limit: 30,
        door: 'CLOSED',
        securityMode: true,
        buzzer: false,
      );
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      SmartHomeIllustrationPainter housePainter() {
        final customPaint = tester.widget<CustomPaint>(
          find.byKey(const Key('smart_home_illustration_paint')),
        );
        return customPaint.painter! as SmartHomeIllustrationPainter;
      }

      // Initially temperature alarm is active, no security breach
      expect(find.byKey(const Key('alarm_alert_banner')), findsOneWidget);
      expect(find.byKey(const Key('security_alert_banner')), findsNothing);
      expect(housePainter().isSecurityModeEnabled, isTrue);
      expect(housePainter().isSecurityBreachActive, isFalse);
      expect(vibrationCount, 0);

      // Door opens while armed -> simulator emits DOOR:OPEN and BUZZER:1
      transport.emitIncomingLine('DOOR:OPEN');
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('alarm_alert_banner')), findsOneWidget);
      expect(find.byKey(const Key('security_alert_banner')), findsOneWidget);
      expect(find.text('Silence'), findsOneWidget);
      expect(housePainter().isSecurityBreachActive, isTrue);
      // Single haptic vibration even though DOOR:OPEN and BUZZER:1 arrived together
      expect(vibrationCount, 1);
      expect(tester.takeException(), isNull);

      // Closing the door retains the breach banner and red shield
      transport.emitIncomingLine('DOOR:CLOSED');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('security_alert_banner')), findsOneWidget);
      expect(housePainter().isSecurityBreachActive, isTrue);
    });

    testWidgets(
        'Silence button gates on canControl && !isBuzzerInFlight, sends BUZZER:0, and clears breach without disarming',
        (tester) async {
      await connectWithState(
        door: 'OPEN',
        securityMode: true,
        buzzer: true,
      );
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      SmartHomeIllustrationPainter housePainter() {
        final customPaint = tester.widget<CustomPaint>(
          find.byKey(const Key('smart_home_illustration_paint')),
        );
        return customPaint.painter! as SmartHomeIllustrationPainter;
      }

      expect(find.byKey(const Key('security_alert_banner')), findsOneWidget);
      expect(housePainter().isSecurityBreachActive, isTrue);

      final silenceFinder = find.byKey(const Key('silence_buzzer_button'));
      expect(silenceFinder, findsOneWidget);
      expect(
        tester.widget<ButtonStyleButton>(silenceFinder).onPressed,
        isNotNull,
      );

      // Disable autoAck to verify in-flight gating
      transport.autoAck = false;
      transport.clearSentLines();

      await tester.tap(silenceFinder);
      await tester.pump();

      expect(notifier.state.isBuzzerInFlight, isTrue);
      expect(transport.sentLines, ['BUZZER:0']);
      expect(
        tester.widget<ButtonStyleButton>(silenceFinder).onPressed,
        isNull,
      );

      // ACK:BUZZER:0 clears breach banner & red tint while keeping Security Mode armed
      transport.emitIncomingLine('ACK:BUZZER:0');
      await tester.pumpAndSettle();

      expect(notifier.state.isBuzzerInFlight, isFalse);
      expect(notifier.state.isBuzzerActive, isFalse);
      expect(notifier.state.isSecurityBreachActive, isFalse);
      expect(notifier.state.isSecurityModeEnabled, isTrue);
      expect(find.byKey(const Key('security_alert_banner')), findsNothing);
      expect(housePainter().isSecurityModeEnabled, isTrue);
      expect(housePainter().isSecurityBreachActive, isFalse);
    });

    testWidgets(
        'Silence button is disabled when disconnected during an active breach',
        (tester) async {
      await connectWithState(
        door: 'OPEN',
        securityMode: true,
        buzzer: true,
      );
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('security_alert_banner')), findsOneWidget);

      await notifier.disconnect();
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('security_alert_banner')), findsOneWidget);
      final silenceBtn = tester.widget<ButtonStyleButton>(
        find.byKey(const Key('silence_buzzer_button')),
      );
      expect(silenceBtn.onPressed, isNull);
    });

    testWidgets(
        'arming while door is OPEN triggers breach banner, red shield, BUZZER:1, and single vibration; SEC:0 clears all',
        (tester) async {
      await connectWithState(
        door: 'OPEN',
        securityMode: false,
        buzzer: false,
      );
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('security_alert_banner')), findsNothing);
      expect(vibrationCount, 0);

      transport.clearSentLines();
      await tester.tap(find.byKey(const Key('security_mode_house_button')));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();

      expect(transport.sentLines, containsAllInOrder(['SEC:1', 'BUZZER:1']));
      expect(notifier.state.isSecurityModeEnabled, isTrue);
      expect(notifier.state.isBuzzerActive, isTrue);
      expect(notifier.state.isSecurityBreachActive, isTrue);
      expect(find.byKey(const Key('security_alert_banner')), findsOneWidget);
      expect(vibrationCount, 1);

      // Disarm via house button -> clears security mode, buzzer, and breach banner
      await tester.tap(find.byKey(const Key('security_mode_house_button')));
      await tester.pumpAndSettle();

      expect(notifier.state.isSecurityModeEnabled, isFalse);
      expect(notifier.state.isBuzzerActive, isFalse);
      expect(notifier.state.isSecurityBreachActive, isFalse);
      expect(find.byKey(const Key('security_alert_banner')), findsNothing);
    });
  });
}
