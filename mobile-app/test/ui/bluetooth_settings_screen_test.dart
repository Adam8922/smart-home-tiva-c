import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/protocol/events.dart';
import 'package:mobile_app/state/state.dart';
import 'package:mobile_app/transport/mock_bluetooth_transport.dart';
import 'package:mobile_app/ui/ui.dart';

void main() {
  group('BluetoothSettingsScreen - Connection Lifecycle & Controls', () {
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

    Widget createTestScreen({
      bool isMock = true,
      ValueChanged<bool>? onToggleMock,
      List<PairedDeviceInfo>? initialDevices,
    }) {
      return MaterialApp(
        theme: AppTheme.lightTheme,
        home: AppScope(
          notifier: notifier,
          transport: transport,
          isMockTransport: isMock,
          onToggleMockTransport: onToggleMock,
          child: BluetoothSettingsScreen(
            notifier: notifier,
            transport: transport,
            isMockTransport: isMock,
            onToggleMockTransport: onToggleMock,
            initialDevices: initialDevices ??
                const [
                  PairedDeviceInfo(
                    name: 'HC-05 Tiva C Controller',
                    address: '00:14:03:05:5A:B1',
                  ),
                  PairedDeviceInfo(
                    name: 'HC-05 Lab Bench Rig',
                    address: '98:D3:31:F8:42:01',
                  ),
                ],
          ),
        ),
      );
    }

    testWidgets('displays Disconnected status and target MAC initially',
        (tester) async {
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('connection_status_banner')), findsOneWidget);
      expect(find.byKey(const Key('connection_status_text')), findsOneWidget);
      expect(find.text('Disconnected'), findsOneWidget);
      expect(find.text('DISCONNECTED'), findsWidgets);
      expect(find.textContaining('00:14:03:05:5A:B1'), findsWidgets);

      // Verify button states: Connect enabled, Disconnect disabled, Sync disabled
      final connectBtn = tester.widget<ElevatedButton>(
        find.byKey(const Key('connect_button')),
      );
      expect(connectBtn.onPressed, isNotNull);

      final disconnectBtn = tester.widget<OutlinedButton>(
        find.byKey(const Key('disconnect_button')),
      );
      expect(disconnectBtn.onPressed, isNull);

      final syncBtn = tester.widget<FilledButton>(
        find.byKey(const Key('sync_status_button')),
      );
      expect(syncBtn.onPressed, isNull);
    });

    testWidgets('tapping Connect initiates connection and reaches Connected',
        (tester) async {
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      // Tap Connect button
      await tester.tap(find.byKey(const Key('connect_button')));
      await tester.pump();

      // Should show connecting/syncing/connected
      await tester.pumpAndSettle();

      expect(notifier.state.connectionStatus, ConnectionStatus.connected);
      expect(find.text('Connected'), findsOneWidget);
      expect(find.text('CONNECTED'), findsWidgets);

      // Connect button should now be disabled, Disconnect and Sync enabled
      final connectBtn = tester.widget<ElevatedButton>(
        find.byKey(const Key('connect_button')),
      );
      expect(connectBtn.onPressed, isNull);

      final disconnectBtn = tester.widget<OutlinedButton>(
        find.byKey(const Key('disconnect_button')),
      );
      expect(disconnectBtn.onPressed, isNotNull);

      final syncBtn = tester.widget<FilledButton>(
        find.byKey(const Key('sync_status_button')),
      );
      expect(syncBtn.onPressed, isNotNull);
    });

    testWidgets('tapping Disconnect transitions connection to Disconnected',
        (tester) async {
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      // Connect first
      await tester.tap(find.byKey(const Key('connect_button')));
      await tester.pumpAndSettle();
      expect(notifier.state.connectionStatus, ConnectionStatus.connected);

      // Tap Disconnect
      await tester.tap(find.byKey(const Key('disconnect_button')));
      await tester.pumpAndSettle();

      expect(notifier.state.connectionStatus, ConnectionStatus.disconnected);
      expect(find.text('Disconnected'), findsOneWidget);
    });

    testWidgets('manual Sync Status button dispatches STATUS? query',
        (tester) async {
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      // Connect first
      await tester.tap(find.byKey(const Key('connect_button')));
      await tester.pumpAndSettle();
      transport.clearSentLines();

      // Tap Sync State button
      await tester.tap(find.byKey(const Key('sync_status_button')));
      await tester.pumpAndSettle();

      expect(transport.sentLines, contains('STATUS?'));
    });

    testWidgets('displays error message banner when connection fails and can dismiss',
        (tester) async {
      transport.shouldFailConnect = true;

      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      // Attempt to connect
      await tester.tap(find.byKey(const Key('connect_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('connection_error_banner')), findsOneWidget);
      expect(find.byKey(const Key('connection_error_text')), findsOneWidget);
      expect(find.textContaining('Failed to connect'), findsOneWidget);

      // Tap clear error button
      await tester.tap(find.byKey(const Key('clear_error_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('connection_error_banner')), findsNothing);
      expect(notifier.state.errorMessage, isNull);
    });

    testWidgets('developer switch invokes onToggleMockTransport callback',
        (tester) async {
      bool? toggledVal;
      await tester.pumpWidget(
        createTestScreen(
          isMock: true,
          onToggleMock: (val) => toggledVal = val,
        ),
      );
      await tester.pumpAndSettle();

      final toggleFinder = find.byKey(const Key('mock_transport_toggle'));
      await tester.ensureVisible(toggleFinder);
      await tester.pumpAndSettle();
      expect(toggleFinder, findsOneWidget);

      await tester.tap(toggleFinder);
      await tester.pumpAndSettle();

      expect(toggledVal, isFalse);
    });

    testWidgets('simulator control card is hidden when isMock is false',
        (tester) async {
      await tester.pumpWidget(createTestScreen(isMock: false));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('simulator_control_card')), findsNothing);
    });

    testWidgets('simulator control card exercises telemetry and board events',
        (tester) async {
      await tester.pumpWidget(createTestScreen(isMock: true));
      await tester.pumpAndSettle();

      // Connect first so notifier is active and ready
      await tester.tap(find.byKey(const Key('connect_button')));
      await tester.pumpAndSettle();

      final simCardFinder = find.byKey(const Key('simulator_control_card'));
      await tester.ensureVisible(simCardFinder);
      await tester.pumpAndSettle();
      expect(simCardFinder, findsOneWidget);

      // 1. Trigger Door Open
      final doorOpenFinder = find.byKey(const Key('sim_door_open'));
      await tester.ensureVisible(doorOpenFinder);
      await tester.tap(doorOpenFinder);
      await tester.pumpAndSettle();
      expect(notifier.state.doorState, DoorState.open);

      // 2. Trigger Door Close
      final doorClosedFinder = find.byKey(const Key('sim_door_closed'));
      await tester.ensureVisible(doorClosedFinder);
      await tester.tap(doorClosedFinder);
      await tester.pumpAndSettle();
      expect(notifier.state.doorState, DoorState.closed);

      // 3. Inject Temp: 32.0°C
      final tempWarmFinder = find.byKey(const Key('sim_temp_warm'));
      await tester.ensureVisible(tempWarmFinder);
      await tester.tap(tempWarmFinder);
      await tester.pumpAndSettle();
      expect(notifier.state.temperature, 32.0);

      // 4. Inject Alarm: 1
      final alarmOnFinder = find.byKey(const Key('sim_alarm_on'));
      await tester.ensureVisible(alarmOnFinder);
      await tester.tap(alarmOnFinder);
      await tester.pumpAndSettle();
      expect(notifier.state.isAlarmActive, isTrue);

      // 5. Inject Alarm: 0
      final alarmOffFinder = find.byKey(const Key('sim_alarm_off'));
      await tester.ensureVisible(alarmOffFinder);
      await tester.tap(alarmOffFinder);
      await tester.pumpAndSettle();
      expect(notifier.state.isAlarmActive, isFalse);

      // 6. Inject Full Snapshot
      final injected = <String>[];
      final sub = transport.incomingLines.listen(injected.add);
      addTearDown(sub.cancel);

      final snapshotFinder = find.byKey(const Key('sim_snapshot'));
      await tester.ensureVisible(snapshotFinder);
      await tester.tap(snapshotFinder);
      await tester.pumpAndSettle();
      expect(notifier.state.temperature, 26.5);
      expect(notifier.state.temperatureLimit, 30);
      expect(notifier.state.isLampOn, isFalse);
      expect(notifier.state.isPlugOn, isFalse);
      expect(notifier.state.doorState, DoorState.closed);
      expect(injected, containsAll(['SEC:0', 'BUZZER:0']));

      // 7. Security Mode & Buzzer injection buttons
      injected.clear();
      for (final entry in {
        'sim_sec_on': 'SEC:1',
        'sim_sec_off': 'SEC:0',
        'sim_buzzer_on': 'BUZZER:1',
        'sim_buzzer_off': 'BUZZER:0',
      }.entries) {
        final btnFinder = find.byKey(Key(entry.key));
        await tester.ensureVisible(btnFinder);
        await tester.tap(btnFinder);
        await tester.pumpAndSettle();
        expect(injected, contains(entry.value));
      }
    });
  });
}
