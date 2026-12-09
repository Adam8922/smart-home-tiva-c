import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/protocol/protocol.dart';
import 'package:mobile_app/state/state.dart';
import 'package:mobile_app/storage/door_log_repository.dart';
import 'package:mobile_app/transport/mock_bluetooth_transport.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('ApplianceStateNotifier - Initial State', () {
    late MockBluetoothTransport transport;
    late ApplianceStateNotifier notifier;

    setUp(() {
      transport = MockBluetoothTransport();
      notifier = ApplianceStateNotifier(transport: transport);
    });

    tearDown(() async {
      notifier.dispose();
      await transport.dispose();
    });

    test('initial state has default disconnected values', () {
      final state = notifier.state;
      expect(state.connectionStatus, ConnectionStatus.disconnected);
      expect(state.canControl, isFalse);
      expect(state.temperature, isNull);
      expect(state.doorState, isNull);
      expect(state.isAlarmActive, isFalse);
      expect(state.alarmEdgeTriggered, isFalse);
      expect(state.temperatureLimit, 30);
      expect(state.isLampOn, isFalse);
      expect(state.isLampInFlight, isFalse);
      expect(state.isPlugOn, isFalse);
      expect(state.isPlugInFlight, isFalse);
      expect(state.isLimitInFlight, isFalse);
      expect(state.isSecurityModeEnabled, isFalse);
      expect(state.isSecurityModeInFlight, isFalse);
      expect(state.isBuzzerActive, isFalse);
      expect(state.isBuzzerInFlight, isFalse);
      expect(state.isMotionSensorEnabled, isTrue);
      expect(state.isMotionSensorInFlight, isFalse);
      expect(state.isSecurityBreachActive, isFalse);
      expect(state.isAnyInFlight, isFalse);
      expect(state.errorMessage, isNull);
      expect(notifier.queueLength, 0);
    });

    test('rejects commands when disconnected', () async {
      final lampResult = await notifier.setLamp(true);
      expect(lampResult, isFalse);
      expect(notifier.state.errorMessage, contains('not connected'));

      final plugResult = await notifier.setPlug(true);
      expect(plugResult, isFalse);

      final limitResult = await notifier.setLimit(25);
      expect(limitResult, isFalse);

      final secResult = await notifier.setSecurityMode(true);
      expect(secResult, isFalse);
      expect(notifier.state.errorMessage, contains('not connected'));

      final silenceResult = await notifier.silenceBuzzer();
      expect(silenceResult, isFalse);
      expect(notifier.state.errorMessage, contains('not connected'));

      final syncResult = await notifier.syncStatus();
      expect(syncResult, isFalse);
    });
  });

  group('ApplianceStateNotifier - Connection Lifecycle', () {
    late MockBluetoothTransport transport;
    late ApplianceStateNotifier notifier;

    setUp(() {
      transport = MockBluetoothTransport();
      notifier = ApplianceStateNotifier(
        transport: transport,
        commandTimeout: const Duration(milliseconds: 50),
        syncTimeout: const Duration(milliseconds: 50),
      );
    });

    tearDown(() async {
      notifier.dispose();
      await transport.dispose();
    });

    test('connect transitions disconnected -> connecting -> syncing -> connected upon full snapshot', () async {
      final statusTransitions = <ConnectionStatus>[];
      notifier.addListener(() {
        final current = notifier.state.connectionStatus;
        if (statusTransitions.isEmpty || statusTransitions.last != current) {
          statusTransitions.add(current);
        }
      });

      final connectFuture = notifier.connect('00:11:22:33:44:55');

      // Transport sent STATUS?
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(transport.sentLines, contains('STATUS?'));
      expect(notifier.state.connectionStatus, ConnectionStatus.syncing);

      // Board emits snapshot lines
      transport.emitIncomingLines([
        'LAMP:1',
        'PLUG:0',
        'DOOR:OPEN',
        'TEMP:27.4',
        'LIMIT:35',
        'ALARM:0',
        'MOTION:0',
      ]);

      await connectFuture;

      expect(notifier.state.connectionStatus, ConnectionStatus.connected);
      expect(notifier.state.canControl, isTrue);
      expect(notifier.state.isLampOn, isTrue);
      expect(notifier.state.isPlugOn, isFalse);
      expect(notifier.state.doorState, DoorState.open);
      expect(notifier.state.temperature, 27.4);
      expect(notifier.state.temperatureLimit, 35);
      expect(notifier.state.isAlarmActive, isFalse);
      expect(notifier.state.isMotionSensorEnabled, isFalse);

      expect(statusTransitions, [
        ConnectionStatus.connecting,
        ConnectionStatus.syncing,
        ConnectionStatus.connected,
      ]);
    });

    test('syncing transitions to connected when sync timeout expires even if snapshot lines are missing', () async {
      final connectFuture = notifier.connect('00:11:22:33:44:55');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(notifier.state.connectionStatus, ConnectionStatus.syncing);

      // Do not emit full snapshot lines; wait for sync timeout (50ms)
      await Future<void>.delayed(const Duration(milliseconds: 70));
      await connectFuture;

      expect(notifier.state.connectionStatus, ConnectionStatus.connected);
    });

    test('connection failure transitions to disconnected and sets errorMessage', () async {
      transport.shouldFailConnect = true;

      await notifier.connect('00:11:22:33:44:55');

      expect(notifier.state.connectionStatus, ConnectionStatus.disconnected);
      expect(notifier.state.errorMessage, contains('Failed to connect'));
    });
  });

  group('ApplianceStateNotifier - Pessimistic Actuator Commands & Confirmations', () {
    late MockBluetoothTransport transport;
    late ApplianceStateNotifier notifier;

    setUp(() async {
      transport = MockBluetoothTransport();
      notifier = ApplianceStateNotifier(
        transport: transport,
        commandTimeout: const Duration(milliseconds: 60),
        syncTimeout: const Duration(milliseconds: 60),
      );

      // Connect and hydrate snapshot
      final connectFuture = notifier.connect('00:11:22:33:44:55');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      transport.emitIncomingLines([
        'LAMP:0',
        'PLUG:0',
        'DOOR:CLOSED',
        'TEMP:24.0',
        'LIMIT:30',
        'ALARM:0',
      ]);
      await connectFuture;
      transport.clearSentLines();
    });

    tearDown(() async {
      notifier.dispose();
      await transport.dispose();
    });

    test('setLamp(true) sets inFlight, stays false until ACK:LAMP:1 commits state', () async {
      final future = notifier.setLamp(true);

      // Immediate in-flight state verification
      expect(notifier.state.isLampInFlight, isTrue);
      expect(notifier.state.isLampOn, isFalse);
      expect(transport.sentLines, ['LAMP:1']);

      // Emit ACK from board
      transport.emitIncomingLine('ACK:LAMP:1');
      final result = await future;

      expect(result, isTrue);
      expect(notifier.state.isLampInFlight, isFalse);
      expect(notifier.state.isLampOn, isTrue);
    });

    test('setLamp(false) sets inFlight, stays true until ACK:LAMP:0 commits state', () async {
      // First turn on
      final onFuture = notifier.setLamp(true);
      transport.emitIncomingLine('ACK:LAMP:1');
      await onFuture;
      expect(notifier.state.isLampOn, isTrue);

      // Now turn off
      final offFuture = notifier.setLamp(false);
      expect(notifier.state.isLampInFlight, isTrue);
      expect(notifier.state.isLampOn, isTrue); // Pessimistic: stays on until ACK

      transport.emitIncomingLine('ACK:LAMP:0');
      final result = await offFuture;

      expect(result, isTrue);
      expect(notifier.state.isLampInFlight, isFalse);
      expect(notifier.state.isLampOn, isFalse);
    });

    test('setMotionSensorEnabled waits for matching ACK before committing', () async {
      final future = notifier.setMotionSensorEnabled(false);

      expect(notifier.state.isMotionSensorInFlight, isTrue);
      expect(notifier.state.isMotionSensorEnabled, isTrue);
      expect(transport.sentLines, ['MOTION:0']);

      transport.emitIncomingLine('ACK:MOTION:0');
      expect(await future, isTrue);
      expect(notifier.state.isMotionSensorInFlight, isFalse);
      expect(notifier.state.isMotionSensorEnabled, isFalse);
    });

    test('setPlug(true) sets inFlight, stays false until ACK:PLUG:1 commits state', () async {
      final future = notifier.setPlug(true);

      expect(notifier.state.isPlugInFlight, isTrue);
      expect(notifier.state.isPlugOn, isFalse);
      expect(transport.sentLines, ['PLUG:1']);

      transport.emitIncomingLine('ACK:PLUG:1');
      final result = await future;

      expect(result, isTrue);
      expect(notifier.state.isPlugInFlight, isFalse);
      expect(notifier.state.isPlugOn, isTrue);
    });

    test('setLimit updates limit upon ACK:LIMIT:<N>', () async {
      final future = notifier.setLimit(42);

      expect(notifier.state.isLimitInFlight, isTrue);
      expect(notifier.state.temperatureLimit, 30);
      expect(transport.sentLines, ['LIMIT:42']);

      transport.emitIncomingLine('ACK:LIMIT:42');
      final result = await future;

      expect(result, isTrue);
      expect(notifier.state.isLimitInFlight, isFalse);
      expect(notifier.state.temperatureLimit, 42);
    });

    test('setLimit rejects out of range limits without sending command', () async {
      final lowResult = await notifier.setLimit(14);
      expect(lowResult, isFalse);
      expect(notifier.state.errorMessage, contains('outside valid range'));

      final highResult = await notifier.setLimit(51);
      expect(highResult, isFalse);
      expect(notifier.state.errorMessage, contains('outside valid range'));

      expect(transport.sentLines, isEmpty);
    });
  });

  group('ApplianceStateNotifier - Timeout Rollback & Errors', () {
    late MockBluetoothTransport transport;
    late ApplianceStateNotifier notifier;

    setUp(() async {
      transport = MockBluetoothTransport();
      notifier = ApplianceStateNotifier(
        transport: transport,
        commandTimeout: const Duration(milliseconds: 50),
        syncTimeout: const Duration(milliseconds: 50),
      );

      final connectFuture = notifier.connect('00:11:22:33:44:55');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      transport.emitIncomingLines([
        'LAMP:0',
        'PLUG:0',
        'DOOR:CLOSED',
        'TEMP:24.0',
        'LIMIT:30',
        'ALARM:0',
      ]);
      await connectFuture;
      transport.clearSentLines();
    });

    tearDown(() async {
      notifier.dispose();
      await transport.dispose();
    });

    test('timeout rolls back isPlugInFlight and surfaces errorMessage if ACK does not arrive', () async {
      final future = notifier.setPlug(true);

      expect(notifier.state.isPlugInFlight, isTrue);
      expect(notifier.state.isPlugOn, isFalse);

      // Wait for commandTimeout (50ms) to elapse
      final result = await future;

      expect(result, isFalse);
      expect(notifier.state.isPlugInFlight, isFalse);
      expect(notifier.state.isPlugOn, isFalse);
      expect(notifier.state.errorMessage, contains('Command timed out: PLUG:1'));
    });

    test('timeout rolls back isLampInFlight and preserves verified ON state', () async {
      // First turn lamp ON successfully
      final onFuture = notifier.setLamp(true);
      transport.emitIncomingLine('ACK:LAMP:1');
      await onFuture;
      expect(notifier.state.isLampOn, isTrue);

      // Now attempt turning lamp OFF without board ACK
      final offFuture = notifier.setLamp(false);
      expect(notifier.state.isLampInFlight, isTrue);
      expect(notifier.state.isLampOn, isTrue);

      final result = await offFuture;
      expect(result, isFalse);
      expect(notifier.state.isLampInFlight, isFalse);
      expect(notifier.state.isLampOn, isTrue); // Preserved previous state
      expect(notifier.state.errorMessage, contains('Command timed out: LAMP:0'));
    });

    test('clearErrorMessage resets errorMessage to null', () {
      notifier.setLimit(10); // Causes validation error
      expect(notifier.state.errorMessage, isNotNull);

      notifier.clearErrorMessage();
      expect(notifier.state.errorMessage, isNull);
    });
  });

  group('ApplianceStateNotifier - Outbound Queue Serialization', () {
    late MockBluetoothTransport transport;
    late ApplianceStateNotifier notifier;

    setUp(() async {
      transport = MockBluetoothTransport();
      notifier = ApplianceStateNotifier(
        transport: transport,
        commandTimeout: const Duration(milliseconds: 100),
        syncTimeout: const Duration(milliseconds: 100),
      );

      final connectFuture = notifier.connect('00:11:22:33:44:55');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      transport.emitIncomingLines([
        'LAMP:0',
        'PLUG:0',
        'DOOR:CLOSED',
        'TEMP:24.0',
        'LIMIT:30',
        'ALARM:0',
      ]);
      await connectFuture;
      transport.clearSentLines();
    });

    tearDown(() async {
      notifier.dispose();
      await transport.dispose();
    });

    test('queues multiple commands and executes them strictly in FIFO order upon ACKs', () async {
      final lampFuture = notifier.setLamp(true);
      final plugFuture = notifier.setPlug(true);
      final limitFuture = notifier.setLimit(38);

      expect(notifier.queueLength, 3);
      expect(notifier.isCommandActive, isTrue);

      // Only LAMP:1 has been sent so far
      expect(transport.sentLines, ['LAMP:1']);
      expect(notifier.state.isLampInFlight, isTrue);
      expect(notifier.state.isPlugInFlight, isFalse);
      expect(notifier.state.isLimitInFlight, isFalse);

      // Board ACKs lamp command
      transport.emitIncomingLine('ACK:LAMP:1');
      await lampFuture;

      expect(notifier.state.isLampOn, isTrue);
      expect(notifier.state.isLampInFlight, isFalse);

      // Second command (PLUG:1) is now in flight
      expect(transport.sentLines, ['LAMP:1', 'PLUG:1']);
      expect(notifier.state.isPlugInFlight, isTrue);

      // Board ACKs plug command
      transport.emitIncomingLine('ACK:PLUG:1');
      await plugFuture;

      expect(notifier.state.isPlugOn, isTrue);
      expect(notifier.state.isPlugInFlight, isFalse);

      // Third command (LIMIT:38) is now in flight
      expect(transport.sentLines, ['LAMP:1', 'PLUG:1', 'LIMIT:38']);
      expect(notifier.state.isLimitInFlight, isTrue);

      // Board ACKs limit command
      transport.emitIncomingLine('ACK:LIMIT:38');
      await limitFuture;

      expect(notifier.state.temperatureLimit, 38);
      expect(notifier.state.isLimitInFlight, isFalse);
      expect(notifier.queueLength, 0);
    });

    test('failed/timed out command in queue still advances queue to next command', () async {
      final timedOutLamp = notifier.setLamp(true);
      final plugFuture = notifier.setPlug(true);

      expect(transport.sentLines, ['LAMP:1']);

      // Let LAMP:1 time out
      final lampSuccess = await timedOutLamp;
      expect(lampSuccess, isFalse);
      expect(notifier.state.isLampOn, isFalse);

      // Plug command should now be dispatched
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(transport.sentLines, ['LAMP:1', 'PLUG:1']);
      expect(notifier.state.isPlugInFlight, isTrue);

      transport.emitIncomingLine('ACK:PLUG:1');
      final plugSuccess = await plugFuture;
      expect(plugSuccess, isTrue);
      expect(notifier.state.isPlugOn, isTrue);
    });
  });

  group('ApplianceStateNotifier - Disconnect & Abort Handling', () {
    late MockBluetoothTransport transport;
    late ApplianceStateNotifier notifier;

    setUp(() async {
      transport = MockBluetoothTransport();
      notifier = ApplianceStateNotifier(
        transport: transport,
        commandTimeout: const Duration(milliseconds: 100),
        syncTimeout: const Duration(milliseconds: 100),
      );

      final connectFuture = notifier.connect('00:11:22:33:44:55');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      transport.emitIncomingLines([
        'LAMP:0',
        'PLUG:0',
        'DOOR:CLOSED',
        'TEMP:24.0',
        'LIMIT:30',
        'ALARM:0',
      ]);
      await connectFuture;
      transport.clearSentLines();
    });

    tearDown(() async {
      notifier.dispose();
      await transport.dispose();
    });

    test('disconnect aborts in-flight and queued commands immediately', () async {
      final f1 = notifier.setLamp(true);
      final f2 = notifier.setPlug(true);
      final f3 = notifier.setLimit(45);

      expect(notifier.state.isLampInFlight, isTrue);

      await notifier.disconnect();

      final results = await Future.wait([f1, f2, f3]);
      expect(results, [false, false, false]);

      expect(notifier.state.connectionStatus, ConnectionStatus.disconnected);
      expect(notifier.state.isLampInFlight, isFalse);
      expect(notifier.state.isPlugInFlight, isFalse);
      expect(notifier.state.isLimitInFlight, isFalse);
      expect(notifier.state.errorMessage, 'Disconnected from device.');
      expect(notifier.queueLength, 0);
    });

    test('clean idle disconnect leaves errorMessage null', () async {
      expect(notifier.queueLength, 0);
      expect(notifier.state.errorMessage, isNull);

      await notifier.disconnect();

      expect(notifier.state.connectionStatus, ConnectionStatus.disconnected);
      expect(notifier.state.errorMessage, isNull);
    });

    test('transport stream closure marks disconnected and resets flags', () async {
      notifier.setLamp(true);
      expect(notifier.state.isLampInFlight, isTrue);

      await transport.disconnect();
      await transport.dispose();

      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(notifier.state.connectionStatus, ConnectionStatus.disconnected);
      expect(notifier.state.isLampInFlight, isFalse);
      expect(notifier.state.errorMessage, 'Transport closed');
    });

    test('idle transport stream closure does not set abort errorMessage', () async {
      await transport.disconnect();
      await transport.dispose();

      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(notifier.state.connectionStatus, ConnectionStatus.disconnected);
      expect(notifier.state.errorMessage, isNull);
    });
  });

  group('ApplianceStateNotifier - Telemetry & Event Handling', () {
    late MockBluetoothTransport transport;
    late ApplianceStateNotifier notifier;

    setUp(() async {
      transport = MockBluetoothTransport();
      notifier = ApplianceStateNotifier(transport: transport);

      final connectFuture = notifier.connect('00:11:22:33:44:55');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      transport.emitIncomingLines([
        'LAMP:0',
        'PLUG:0',
        'DOOR:CLOSED',
        'TEMP:24.0',
        'LIMIT:30',
        'ALARM:0',
      ]);
      await connectFuture;
    });

    tearDown(() async {
      notifier.dispose();
      await transport.dispose();
    });

    test('TEMP telemetry updates state temperature', () {
      transport.emitIncomingLine('TEMP:28.4');
      expect(notifier.state.temperature, 28.4);

      transport.emitIncomingLine('TEMP:31.25');
      expect(notifier.state.temperature, 31.25);
    });

    test('DOOR telemetry updates state and emits on doorTransitions stream', () async {
      final receivedDoorEvents = <DoorStateChanged>[];
      final sub = notifier.doorTransitions.listen(receivedDoorEvents.add);

      transport.emitIncomingLine('DOOR:OPEN');
      await Future<void>.delayed(const Duration(milliseconds: 5));

      expect(notifier.state.doorState, DoorState.open);
      expect(receivedDoorEvents.length, 1);
      expect(receivedDoorEvents.first.isOpen, isTrue);

      transport.emitIncomingLine('DOOR:CLOSED');
      await Future<void>.delayed(const Duration(milliseconds: 5));

      expect(notifier.state.doorState, DoorState.closed);
      expect(receivedDoorEvents.length, 2);
      expect(receivedDoorEvents.last.isClosed, isTrue);

      await sub.cancel();
    });

    test('DOOR telemetry records transitions in DoorLogRepository when injected', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repo = DoorLogRepository(preferences: prefs);
      await repo.init();

      final wiredNotifier = ApplianceStateNotifier(
        transport: transport,
        doorLogRepository: repo,
      );

      transport.emitIncomingLine('DOOR:OPEN');
      await Future<void>.delayed(const Duration(milliseconds: 5));

      expect(repo.getEvents().length, 1);
      expect(repo.getEvents().first.state, DoorState.open);

      transport.emitIncomingLine('DOOR:CLOSED');
      await Future<void>.delayed(const Duration(milliseconds: 5));

      expect(repo.getEvents().length, 2);
      expect(repo.getEvents().first.state, DoorState.closed);

      wiredNotifier.dispose();
      repo.dispose();
    });

    test('ALARM:1 edge triggers alarmEdgeTriggered and emits on alarmEdgeStream', () async {
      final alarmEdgeFired = <bool>[];
      final sub = notifier.alarmEdgeStream.listen(alarmEdgeFired.add);

      // Inactive -> Active: edge triggers
      transport.emitIncomingLine('ALARM:1');
      await Future<void>.delayed(const Duration(milliseconds: 5));

      expect(notifier.state.isAlarmActive, isTrue);
      expect(notifier.state.alarmEdgeTriggered, isTrue);
      expect(alarmEdgeFired, [true]);

      // Repeated ALARM:1 does not re-trigger edge
      transport.emitIncomingLine('ALARM:1');
      await Future<void>.delayed(const Duration(milliseconds: 5));

      expect(alarmEdgeFired.length, 1);

      // Clear edge
      notifier.clearAlarmEdge();
      expect(notifier.state.alarmEdgeTriggered, isFalse);
      expect(notifier.state.isAlarmActive, isTrue);

      // Active -> Inactive resets alarm
      transport.emitIncomingLine('ALARM:0');
      await Future<void>.delayed(const Duration(milliseconds: 5));

      expect(notifier.state.isAlarmActive, isFalse);
      expect(notifier.state.alarmEdgeTriggered, isFalse);

      // Incoming TEMP above limit triggers alarm, and TEMP back under limit clears it
      transport.emitIncomingLine('TEMP:35.0');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(notifier.state.isAlarmActive, isTrue);
      expect(alarmEdgeFired, [true, true]);

      transport.emitIncomingLine('TEMP:28.0');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(notifier.state.isAlarmActive, isFalse);
      expect(notifier.state.alarmEdgeTriggered, isFalse);

      await sub.cancel();
    });

    test('manual syncStatus() queries STATUS? and updates state', () async {
      transport.clearSentLines();
      final syncFuture = notifier.syncStatus();

      expect(transport.sentLines, ['STATUS?']);
      expect(notifier.state.connectionStatus, ConnectionStatus.syncing);

      transport.emitIncomingLines([
        'LAMP:1',
        'PLUG:1',
        'DOOR:OPEN',
        'TEMP:29.8',
        'LIMIT:40',
        'ALARM:1',
      ]);

      final result = await syncFuture;
      expect(result, isTrue);
      expect(notifier.state.connectionStatus, ConnectionStatus.connected);
      expect(notifier.state.isLampOn, isTrue);
      expect(notifier.state.isPlugOn, isTrue);
      expect(notifier.state.doorState, DoorState.open);
      expect(notifier.state.temperature, 29.8);
      expect(notifier.state.temperatureLimit, 40);
      expect(notifier.state.isAlarmActive, isTrue);
    });
  });

  group('ApplianceStateNotifier - Close All Command Sequencing', () {
    late MockBluetoothTransport transport;
    late ApplianceStateNotifier notifier;

    Future<void> connectWithRelays({
      required bool lampOn,
      required bool plugOn,
    }) async {
      final connectFuture = notifier.connect('00:11:22:33:44:55');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      transport.emitIncomingLines([
        'LAMP:${lampOn ? 1 : 0}',
        'PLUG:${plugOn ? 1 : 0}',
        'DOOR:CLOSED',
        'TEMP:24.0',
        'LIMIT:30',
        'ALARM:0',
      ]);
      await connectFuture;
      transport.clearSentLines();
    }

    setUp(() {
      transport = MockBluetoothTransport();
      notifier = ApplianceStateNotifier(
        transport: transport,
        commandTimeout: const Duration(milliseconds: 50),
        syncTimeout: const Duration(milliseconds: 50),
      );
    });

    tearDown(() async {
      notifier.dispose();
      await transport.dispose();
    });

    test('closeAll rejects when disconnected with clear error', () async {
      final result = await notifier.closeAll();

      expect(result, isFalse);
      expect(notifier.state.errorMessage, 'Cannot send command: not connected.');
      expect(transport.sentLines, isEmpty);
    });

    test('closeAll returns true without sending commands when both relays are already Off', () async {
      await connectWithRelays(lampOn: false, plugOn: false);
      await notifier.setLimit(10); // Seed a prior validation error
      expect(notifier.state.errorMessage, isNotNull);

      final result = await notifier.closeAll();

      expect(result, isTrue);
      expect(transport.sentLines, isEmpty);
      expect(notifier.state.errorMessage, isNull);
      expect(notifier.state.isLampInFlight, isFalse);
      expect(notifier.state.isPlugInFlight, isFalse);
    });

    test('closeAll skips Plug when only Lamp is On', () async {
      await connectWithRelays(lampOn: true, plugOn: false);

      final future = notifier.closeAll();

      expect(notifier.state.isLampInFlight, isTrue);
      expect(notifier.state.isPlugInFlight, isFalse);
      expect(transport.sentLines, ['LAMP:0']);

      transport.emitIncomingLine('ACK:LAMP:0');
      final result = await future;

      expect(result, isTrue);
      expect(notifier.state.isLampOn, isFalse);
      expect(notifier.state.isPlugOn, isFalse);
      expect(notifier.state.isLampInFlight, isFalse);
      expect(transport.sentLines, ['LAMP:0']);
    });

    test('closeAll skips Lamp when only Plug is On', () async {
      await connectWithRelays(lampOn: false, plugOn: true);

      final future = notifier.closeAll();

      expect(notifier.state.isLampInFlight, isFalse);
      expect(notifier.state.isPlugInFlight, isTrue);
      expect(transport.sentLines, ['PLUG:0']);

      transport.emitIncomingLine('ACK:PLUG:0');
      final result = await future;

      expect(result, isTrue);
      expect(notifier.state.isLampOn, isFalse);
      expect(notifier.state.isPlugOn, isFalse);
      expect(notifier.state.isPlugInFlight, isFalse);
      expect(transport.sentLines, ['PLUG:0']);
    });

    test('closeAll locks both relays upfront and sends LAMP:0 then PLUG:0 sequentially', () async {
      await connectWithRelays(lampOn: true, plugOn: true);

      final future = notifier.closeAll();

      // Both relays are locked immediately, only LAMP:0 sent so far
      expect(notifier.state.isLampInFlight, isTrue);
      expect(notifier.state.isPlugInFlight, isTrue);
      expect(notifier.queueLength, 2);
      expect(transport.sentLines, ['LAMP:0']);

      // ACK Lamp -> Lamp turns off, Plug remains locked and PLUG:0 dispatches
      transport.emitIncomingLine('ACK:LAMP:0');
      await Future<void>.delayed(Duration.zero);

      expect(notifier.state.isLampOn, isFalse);
      expect(notifier.state.isLampInFlight, isFalse);
      expect(notifier.state.isPlugInFlight, isTrue);
      expect(transport.sentLines, ['LAMP:0', 'PLUG:0']);

      // ACK Plug -> Plug turns off, closeAll resolves true
      transport.emitIncomingLine('ACK:PLUG:0');
      final result = await future;

      expect(result, isTrue);
      expect(notifier.state.isLampOn, isFalse);
      expect(notifier.state.isPlugOn, isFalse);
      expect(notifier.state.isLampInFlight, isFalse);
      expect(notifier.state.isPlugInFlight, isFalse);
      expect(notifier.queueLength, 0);
    });

    test('closeAll inspects active setLamp(true) ahead of it and enqueues LAMP:0', () async {
      await connectWithRelays(lampOn: false, plugOn: false);

      final lampOnFuture = notifier.setLamp(true);
      expect(notifier.state.isLampInFlight, isTrue);
      expect(notifier.state.isLampOn, isFalse);

      final closeAllFuture = notifier.closeAll();
      expect(notifier.queueLength, 2);
      expect(transport.sentLines, ['LAMP:1']);

      transport.emitIncomingLine('ACK:LAMP:1');
      expect(await lampOnFuture, isTrue);
      await Future<void>.delayed(Duration.zero);

      expect(notifier.state.isLampOn, isTrue);
      expect(notifier.state.isLampInFlight, isTrue);
      expect(transport.sentLines, ['LAMP:1', 'LAMP:0']);

      transport.emitIncomingLine('ACK:LAMP:0');
      expect(await closeAllFuture, isTrue);
      expect(notifier.state.isLampOn, isFalse);
      expect(notifier.state.isLampInFlight, isFalse);
    });

    test('closeAll skips relay already turning Off in active command', () async {
      await connectWithRelays(lampOn: true, plugOn: false);

      final lampOffFuture = notifier.setLamp(false);
      expect(transport.sentLines, ['LAMP:0']);

      final closeResult = await notifier.closeAll();
      expect(closeResult, isTrue);
      expect(transport.sentLines, ['LAMP:0']);

      transport.emitIncomingLine('ACK:LAMP:0');
      expect(await lampOffFuture, isTrue);
    });

    test('closeAll partial failure: LAMP:0 timeout preserved when PLUG:0 ACKs', () async {
      await connectWithRelays(lampOn: true, plugOn: true);

      final future = notifier.closeAll();
      expect(transport.sentLines, ['LAMP:0']);

      // Wait for LAMP:0 to time out (50ms)
      await Future<void>.delayed(const Duration(milliseconds: 70));

      expect(notifier.state.isLampInFlight, isFalse);
      expect(notifier.state.isLampOn, isTrue);
      expect(notifier.state.isPlugInFlight, isTrue);
      expect(notifier.state.errorMessage, 'Command timed out: LAMP:0');
      expect(transport.sentLines, ['LAMP:0', 'PLUG:0']);

      // Now ACK PLUG:0 -> errorMessage from LAMP:0 must NOT be erased
      transport.emitIncomingLine('ACK:PLUG:0');
      final result = await future;

      expect(result, isFalse);
      expect(notifier.state.isLampOn, isTrue);
      expect(notifier.state.isPlugOn, isFalse);
      expect(notifier.state.isLampInFlight, isFalse);
      expect(notifier.state.isPlugInFlight, isFalse);
      expect(notifier.state.errorMessage, 'Command timed out: LAMP:0');
    });

    test('closeAll partial failure: LAMP:0 ACKs and PLUG:0 times out', () async {
      await connectWithRelays(lampOn: true, plugOn: true);

      final future = notifier.closeAll();
      transport.emitIncomingLine('ACK:LAMP:0');

      final result = await future;

      expect(result, isFalse);
      expect(notifier.state.isLampOn, isFalse);
      expect(notifier.state.isPlugOn, isTrue);
      expect(notifier.state.isLampInFlight, isFalse);
      expect(notifier.state.isPlugInFlight, isFalse);
      expect(notifier.state.errorMessage, 'Command timed out: PLUG:0');
    });

    test('closeAll double timeout preserves both failure messages', () async {
      await connectWithRelays(lampOn: true, plugOn: true);

      final future = notifier.closeAll();
      final result = await future;

      expect(result, isFalse);
      expect(notifier.state.isLampOn, isTrue);
      expect(notifier.state.isPlugOn, isTrue);
      expect(notifier.state.errorMessage, contains('Command timed out: LAMP:0'));
      expect(notifier.state.errorMessage, contains('Command timed out: PLUG:0'));
    });

    test('closeAll aborted by disconnect surfaces disconnect reason and unlocks both relays', () async {
      await connectWithRelays(lampOn: true, plugOn: true);

      final future = notifier.closeAll();
      expect(notifier.state.isLampInFlight, isTrue);
      expect(notifier.state.isPlugInFlight, isTrue);

      await notifier.disconnect();
      final result = await future;

      expect(result, isFalse);
      expect(notifier.state.isLampInFlight, isFalse);
      expect(notifier.state.isPlugInFlight, isFalse);
      expect(notifier.state.errorMessage, 'Disconnected from device.');
    });

    test('closeAll completes both relays cleanly when MockBluetoothTransport autoAck is enabled', () async {
      transport.autoAck = true;
      await connectWithRelays(lampOn: true, plugOn: true);
      transport.clearSentLines();

      final result = await notifier.closeAll();

      expect(result, isTrue);
      expect(notifier.state.isLampOn, isFalse);
      expect(notifier.state.isPlugOn, isFalse);
      expect(notifier.state.isLampInFlight, isFalse);
      expect(notifier.state.isPlugInFlight, isFalse);
      expect(notifier.queueLength, 0);
      expect(transport.sentLines, ['LAMP:0', 'PLUG:0']);
    });
  });

  group('ApplianceStateNotifier - Security Mode & Protocol Sync', () {
    late MockBluetoothTransport transport;
    late ApplianceStateNotifier notifier;

    Future<void> connectWithSnapshot({
      bool includeSecurity = true,
      bool sec = false,
      bool buzzer = false,
    }) async {
      final connectFuture = notifier.connect('00:11:22:33:44:55');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      transport.emitIncomingLines([
        'LAMP:0',
        'PLUG:0',
        'DOOR:CLOSED',
        'TEMP:24.0',
        'LIMIT:30',
        'ALARM:0',
        if (includeSecurity) 'SEC:${sec ? 1 : 0}',
        if (includeSecurity) 'BUZZER:${buzzer ? 1 : 0}',
      ]);
      await connectFuture;
      transport.clearSentLines();
    }

    setUp(() {
      transport = MockBluetoothTransport();
      notifier = ApplianceStateNotifier(
        transport: transport,
        commandTimeout: const Duration(milliseconds: 50),
        syncTimeout: const Duration(milliseconds: 200),
      );
    });

    tearDown(() async {
      notifier.dispose();
      await transport.dispose();
    });

    test('STATUS? completes immediately without SEC/BUZZER from older firmware', () async {
      final stopwatch = Stopwatch()..start();
      await connectWithSnapshot(includeSecurity: false);
      stopwatch.stop();

      expect(notifier.state.connectionStatus, ConnectionStatus.connected);
      expect(notifier.state.isSecurityModeEnabled, isFalse);
      expect(notifier.state.isBuzzerActive, isFalse);
      expect(stopwatch.elapsedMilliseconds, lessThan(150));
    });

    test('STATUS? hydrates optional SEC and BUZZER and treats hardware as authoritative on reconnect', () async {
      await connectWithSnapshot(includeSecurity: true, sec: true, buzzer: true);

      expect(notifier.state.isSecurityModeEnabled, isTrue);
      expect(notifier.state.isBuzzerActive, isTrue);

      await notifier.disconnect();
      // Last-known values remain displayed while disconnected
      expect(notifier.state.isSecurityModeEnabled, isTrue);
      expect(notifier.state.isBuzzerActive, isTrue);

      // Reconnect with hardware reporting disarmed & buzzer off
      await connectWithSnapshot(includeSecurity: true, sec: false, buzzer: false);
      expect(notifier.state.isSecurityModeEnabled, isFalse);
      expect(notifier.state.isBuzzerActive, isFalse);
    });

    test('setSecurityMode(true/false) updates state pessimistically on ACK and clears buzzer on disarm', () async {
      await connectWithSnapshot(includeSecurity: true, sec: false, buzzer: false);

      // Arm
      final armFuture = notifier.setSecurityMode(true);
      expect(notifier.state.isSecurityModeInFlight, isTrue);
      expect(notifier.state.isAnyInFlight, isTrue);
      expect(notifier.state.isSecurityModeEnabled, isFalse);
      expect(transport.sentLines, ['SEC:1']);

      transport.emitIncomingLine('ACK:SEC:1');
      expect(await armFuture, isTrue);
      expect(notifier.state.isSecurityModeInFlight, isFalse);
      expect(notifier.state.isAnyInFlight, isFalse);
      expect(notifier.state.isSecurityModeEnabled, isTrue);

      // Seed active buzzer via telemetry, then disarm
      transport.emitIncomingLine('BUZZER:1');
      expect(notifier.state.isBuzzerActive, isTrue);

      final disarmFuture = notifier.setSecurityMode(false);
      expect(notifier.state.isSecurityModeInFlight, isTrue);
      expect(notifier.state.isSecurityModeEnabled, isTrue);
      expect(transport.sentLines, ['SEC:1', 'SEC:0']);

      transport.emitIncomingLine('ACK:SEC:0');
      expect(await disarmFuture, isTrue);
      expect(notifier.state.isSecurityModeInFlight, isFalse);
      expect(notifier.state.isSecurityModeEnabled, isFalse);
      expect(notifier.state.isBuzzerActive, isFalse);
    });

    test('setSecurityMode rolls back in-flight flag and sets error on ACK timeout', () async {
      await connectWithSnapshot(includeSecurity: true, sec: false, buzzer: false);

      final armFuture = notifier.setSecurityMode(true);
      expect(notifier.state.isSecurityModeInFlight, isTrue);

      final result = await armFuture;
      expect(result, isFalse);
      expect(notifier.state.isSecurityModeInFlight, isFalse);
      expect(notifier.state.isSecurityModeEnabled, isFalse);
      expect(notifier.state.errorMessage, 'Command timed out: SEC:1');
    });

    test('unsolicited SEC and BUZZER telemetry is guarded by !is*InFlight', () async {
      await connectWithSnapshot(includeSecurity: true, sec: false, buzzer: false);

      // When not in flight, unsolicited SEC:1 and BUZZER:1 update state
      transport.emitIncomingLine('SEC:1');
      transport.emitIncomingLine('BUZZER:1');
      expect(notifier.state.isSecurityModeEnabled, isTrue);
      expect(notifier.state.isBuzzerActive, isTrue);

      // While SEC command is in flight, unsolicited SEC:0 is ignored
      final disarmFuture = notifier.setSecurityMode(false);
      expect(notifier.state.isSecurityModeInFlight, isTrue);

      transport.emitIncomingLine('SEC:0');
      expect(notifier.state.isSecurityModeEnabled, isTrue);

      transport.emitIncomingLine('ACK:SEC:0');
      expect(await disarmFuture, isTrue);
      expect(notifier.state.isSecurityModeEnabled, isFalse);
      expect(notifier.state.isBuzzerActive, isFalse);
    });

    test('disconnect resets isSecurityModeInFlight when command is pending', () async {
      await connectWithSnapshot(includeSecurity: true, sec: false, buzzer: false);

      final armFuture = notifier.setSecurityMode(true);
      expect(notifier.state.isSecurityModeInFlight, isTrue);
      expect(notifier.state.isAnyInFlight, isTrue);

      await notifier.disconnect();
      expect(await armFuture, isFalse);
      expect(notifier.state.isSecurityModeInFlight, isFalse);
      expect(notifier.state.isBuzzerInFlight, isFalse);
      expect(notifier.state.isAnyInFlight, isFalse);
      expect(notifier.state.isSecurityModeEnabled, isFalse);
    });
  });

  group('ApplianceStateNotifier - Door Breach, Buzzer & Silence Control', () {
    late MockBluetoothTransport transport;
    late ApplianceStateNotifier notifier;

    Future<void> connectWithLines(List<String> lines) async {
      final connectFuture = notifier.connect('00:11:22:33:44:55');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      transport.emitIncomingLines(lines);
      await connectFuture;
      transport.clearSentLines();
    }

    setUp(() {
      transport = MockBluetoothTransport();
      notifier = ApplianceStateNotifier(
        transport: transport,
        commandTimeout: const Duration(milliseconds: 50),
        syncTimeout: const Duration(milliseconds: 200),
      );
    });

    tearDown(() async {
      notifier.dispose();
      await transport.dispose();
    });

    test('STATUS? suppresses live DOOR:OPEN breach across all line orderings when BUZZER:0', () async {
      final edgeEvents = <bool>[];
      final sub = notifier.securityBreachEdgeStream.listen(edgeEvents.add);

      // Ordering 1: SEC:1 before DOOR:OPEN, BUZZER:0 last
      await connectWithLines([
        'SEC:1',
        'DOOR:OPEN',
        'LAMP:0',
        'PLUG:0',
        'TEMP:24.0',
        'LIMIT:30',
        'ALARM:0',
        'BUZZER:0',
      ]);
      await Future<void>.delayed(Duration.zero);

      expect(notifier.state.isSecurityModeEnabled, isTrue);
      expect(notifier.state.doorState, DoorState.open);
      expect(notifier.state.isBuzzerActive, isFalse);
      expect(notifier.state.isSecurityBreachActive, isFalse);
      expect(edgeEvents, isEmpty);

      await notifier.disconnect();

      // Ordering 2: DOOR:OPEN before SEC:1, BUZZER:0 inside snapshot
      await connectWithLines([
        'LAMP:0',
        'PLUG:0',
        'TEMP:24.0',
        'LIMIT:30',
        'BUZZER:0',
        'SEC:1',
        'DOOR:OPEN',
        'ALARM:0',
      ]);
      await Future<void>.delayed(Duration.zero);

      expect(notifier.state.isSecurityBreachActive, isFalse);
      expect(edgeEvents, isEmpty);

      await sub.cancel();
    });

    test('STATUS? with SEC:1 and BUZZER:1 raises breach once regardless of line order', () async {
      final edgeEvents = <bool>[];
      final sub = notifier.securityBreachEdgeStream.listen(edgeEvents.add);

      // Ordering 1: SEC:1 and BUZZER:1 before snapshot completes
      await connectWithLines([
        'SEC:1',
        'BUZZER:1',
        'DOOR:OPEN',
        'LAMP:0',
        'PLUG:0',
        'TEMP:24.0',
        'LIMIT:30',
        'ALARM:0',
      ]);
      await Future<void>.delayed(Duration.zero);

      expect(notifier.state.isSecurityBreachActive, isTrue);
      expect(edgeEvents, [true]);

      await notifier.disconnect();
      // Reset state via clean snapshot
      await connectWithLines([
        'LAMP:0',
        'PLUG:0',
        'DOOR:CLOSED',
        'TEMP:24.0',
        'LIMIT:30',
        'ALARM:0',
        'SEC:0',
        'BUZZER:0',
      ]);
      edgeEvents.clear();
      await notifier.disconnect();

      // Ordering 2: BUZZER:1 then SEC:1 after 6 required snapshot lines
      await connectWithLines([
        'LAMP:0',
        'PLUG:0',
        'DOOR:OPEN',
        'TEMP:24.0',
        'LIMIT:30',
        'ALARM:0',
        'BUZZER:1',
        'SEC:1',
      ]);
      await Future<void>.delayed(Duration.zero);

      expect(notifier.state.isSecurityBreachActive, isTrue);
      expect(edgeEvents, [true]);

      await sub.cancel();
    });

    test('non-open to OPEN transition while armed raises breach and deduplicates simultaneous BUZZER:1', () async {
      final edgeEvents = <bool>[];
      final sub = notifier.securityBreachEdgeStream.listen(edgeEvents.add);

      await connectWithLines([
        'LAMP:0',
        'PLUG:0',
        'DOOR:CLOSED',
        'TEMP:24.0',
        'LIMIT:30',
        'ALARM:0',
        'SEC:1',
        'BUZZER:0',
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(notifier.state.isSecurityBreachActive, isFalse);

      // Simultaneous DOOR:OPEN + BUZZER:1 produces single edge event
      transport.emitIncomingLine('DOOR:OPEN');
      transport.emitIncomingLine('BUZZER:1');
      await Future<void>.delayed(Duration.zero);

      expect(notifier.state.doorState, DoorState.open);
      expect(notifier.state.isBuzzerActive, isTrue);
      expect(notifier.state.isSecurityBreachActive, isTrue);
      expect(edgeEvents, [true]);

      // DOOR:CLOSED does not clear active breach or buzzer
      transport.emitIncomingLine('DOOR:CLOSED');
      await Future<void>.delayed(Duration.zero);

      expect(notifier.state.doorState, DoorState.closed);
      expect(notifier.state.isBuzzerActive, isTrue);
      expect(notifier.state.isSecurityBreachActive, isTrue);
      expect(edgeEvents, [true]);

      await sub.cancel();
    });

    test('DOOR:OPEN from null doorState while armed triggers breach', () async {
      final edgeEvents = <bool>[];
      final sub = notifier.securityBreachEdgeStream.listen(edgeEvents.add);

      // Simulate older firmware sync that omitted DOOR and SEC, then live SEC:1 and DOOR:OPEN
      final connectFuture = notifier.connect('00:11:22:33:44:55');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      transport.emitIncomingLines([
        'LAMP:0',
        'PLUG:0',
        'TEMP:24.0',
        'LIMIT:30',
        'ALARM:0',
      ]);
      await connectFuture; // Completes via syncTimeout
      expect(notifier.state.doorState, isNull);

      transport.emitIncomingLine('SEC:1');
      transport.emitIncomingLine('DOOR:OPEN');
      await Future<void>.delayed(Duration.zero);

      expect(notifier.state.isSecurityBreachActive, isTrue);
      expect(edgeEvents, [true]);

      await sub.cancel();
    });

    test('duplicate DOOR:OPEN without intervening DOOR:CLOSED does not re-trigger after silence', () async {
      final edgeEvents = <bool>[];
      final sub = notifier.securityBreachEdgeStream.listen(edgeEvents.add);

      await connectWithLines([
        'LAMP:0',
        'PLUG:0',
        'DOOR:CLOSED',
        'TEMP:24.0',
        'LIMIT:30',
        'ALARM:0',
        'SEC:1',
        'BUZZER:0',
      ]);

      transport.emitIncomingLine('DOOR:OPEN');
      await Future<void>.delayed(Duration.zero);
      expect(notifier.state.isSecurityBreachActive, isTrue);
      expect(edgeEvents, [true]);

      // Silence while door remains OPEN
      final silenceFuture = notifier.silenceBuzzer();
      expect(notifier.state.isBuzzerInFlight, isTrue);
      expect(transport.sentLines, ['BUZZER:0']);
      transport.emitIncomingLine('ACK:BUZZER:0');
      expect(await silenceFuture, isTrue);
      expect(notifier.state.isBuzzerInFlight, isFalse);
      expect(notifier.state.isBuzzerActive, isFalse);
      expect(notifier.state.isSecurityBreachActive, isFalse);
      expect(notifier.state.isSecurityModeEnabled, isTrue);

      // Duplicate DOOR:OPEN without DOOR:CLOSED does not re-trigger
      transport.emitIncomingLine('DOOR:OPEN');
      await Future<void>.delayed(Duration.zero);
      expect(notifier.state.isSecurityBreachActive, isFalse);
      expect(edgeEvents, [true]);

      // Post-silence syncStatus() with SEC:1, DOOR:OPEN, BUZZER:0 does not re-trigger
      final syncFuture = notifier.syncStatus();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      transport.emitIncomingLines([
        'LAMP:0',
        'PLUG:0',
        'DOOR:OPEN',
        'TEMP:24.0',
        'LIMIT:30',
        'ALARM:0',
        'SEC:1',
        'BUZZER:0',
      ]);
      expect(await syncFuture, isTrue);
      expect(notifier.state.isSecurityBreachActive, isFalse);
      expect(edgeEvents, [true]);

      // After DOOR:CLOSED then DOOR:OPEN, breach re-triggers
      transport.emitIncomingLine('DOOR:CLOSED');
      transport.emitIncomingLine('DOOR:OPEN');
      await Future<void>.delayed(Duration.zero);
      expect(notifier.state.isSecurityBreachActive, isTrue);
      expect(edgeEvents, [true, true]);

      await sub.cancel();
    });

    test('BUZZER:1 raises breach only while armed', () async {
      await connectWithLines([
        'LAMP:0',
        'PLUG:0',
        'DOOR:CLOSED',
        'TEMP:24.0',
        'LIMIT:30',
        'ALARM:0',
        'SEC:0',
        'BUZZER:0',
      ]);

      transport.emitIncomingLine('BUZZER:1');
      expect(notifier.state.isBuzzerActive, isTrue);
      expect(notifier.state.isSecurityBreachActive, isFalse);

      transport.emitIncomingLine('BUZZER:0');
      expect(notifier.state.isBuzzerActive, isFalse);

      transport.emitIncomingLine('SEC:1');
      transport.emitIncomingLine('BUZZER:1');
      expect(notifier.state.isBuzzerActive, isTrue);
      expect(notifier.state.isSecurityBreachActive, isTrue);
    });

    test('ACK:SEC:1 while door is OPEN resolves true, raises breach, and enqueues BUZZER:1 (retains breach even if BUZZER:1 times out)', () async {
      final edgeEvents = <bool>[];
      final sub = notifier.securityBreachEdgeStream.listen(edgeEvents.add);

      await connectWithLines([
        'LAMP:0',
        'PLUG:0',
        'DOOR:OPEN',
        'TEMP:24.0',
        'LIMIT:30',
        'ALARM:0',
        'SEC:0',
        'BUZZER:0',
      ]);

      final armFuture = notifier.setSecurityMode(true);
      expect(transport.sentLines, ['SEC:1']);

      transport.emitIncomingLine('ACK:SEC:1');
      expect(await armFuture, isTrue);
      await Future<void>.delayed(Duration.zero);

      expect(notifier.state.isSecurityModeEnabled, isTrue);
      expect(notifier.state.isSecurityBreachActive, isTrue);
      expect(edgeEvents, [true]);
      expect(transport.sentLines, ['SEC:1', 'BUZZER:1']);
      expect(notifier.state.isBuzzerInFlight, isTrue);

      // Let BUZZER:1 time out -> breach must remain active so Silence banner stays
      await Future<void>.delayed(const Duration(milliseconds: 70));
      expect(notifier.state.isBuzzerInFlight, isFalse);
      expect(notifier.state.isBuzzerActive, isFalse);
      expect(notifier.state.isSecurityBreachActive, isTrue);
      expect(notifier.state.errorMessage, 'Command timed out: BUZZER:1');

      await sub.cancel();
    });

    test('silenceBuzzer rolls back in-flight on timeout and SEC:0 clears security, buzzer, and breach', () async {
      await connectWithLines([
        'LAMP:0',
        'PLUG:0',
        'DOOR:OPEN',
        'TEMP:24.0',
        'LIMIT:30',
        'ALARM:0',
        'SEC:1',
        'BUZZER:1',
      ]);
      expect(notifier.state.isSecurityBreachActive, isTrue);

      // Silence timeout rollback
      final silenceFuture = notifier.silenceBuzzer();
      expect(notifier.state.isBuzzerInFlight, isTrue);
      expect(await silenceFuture, isFalse);
      expect(notifier.state.isBuzzerInFlight, isFalse);
      expect(notifier.state.isBuzzerActive, isTrue);
      expect(notifier.state.isSecurityBreachActive, isTrue);
      expect(notifier.state.errorMessage, 'Command timed out: BUZZER:0');

      // SEC:0 clears all three
      final disarmFuture = notifier.setSecurityMode(false);
      transport.emitIncomingLine('ACK:SEC:0');
      expect(await disarmFuture, isTrue);

      expect(notifier.state.isSecurityModeEnabled, isFalse);
      expect(notifier.state.isBuzzerActive, isFalse);
      expect(notifier.state.isSecurityBreachActive, isFalse);
    });
  });
}
