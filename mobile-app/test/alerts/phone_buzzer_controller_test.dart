import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/alerts/alerts.dart';
import 'package:mobile_app/state/state.dart';
import 'package:mobile_app/transport/mock_bluetooth_transport.dart';

class _FakePhoneBuzzer implements PhoneBuzzer {
  final List<String> calls = [];

  @override
  Future<void> start() async => calls.add('start');

  @override
  Future<void> stop() async => calls.add('stop');
}

void main() {
  group('PhoneBuzzerController.shouldSound mirrors the board buzzer rule', () {
    test('buzzes for security buzzer OR temperature alarm while connected', () {
      for (final buzzer in [false, true]) {
        for (final alarm in [false, true]) {
          final state = ApplianceState(
            connectionStatus: ConnectionStatus.connected,
            isBuzzerActive: buzzer,
            isAlarmActive: alarm,
          );
          expect(
            PhoneBuzzerController.shouldSound(state),
            buzzer || alarm,
            reason: 'buzzer=$buzzer alarm=$alarm',
          );
        }
      }
    });

    test('never buzzes unless the link is connected', () {
      for (final status in [
        ConnectionStatus.disconnected,
        ConnectionStatus.connecting,
        ConnectionStatus.syncing,
      ]) {
        final state = ApplianceState(
          connectionStatus: status,
          isBuzzerActive: true,
          isAlarmActive: true,
        );
        expect(PhoneBuzzerController.shouldSound(state), isFalse,
            reason: status.name);
      }
    });
  });

  group('PhoneBuzzerController following a notifier', () {
    late MockBluetoothTransport transport;
    late ApplianceStateNotifier notifier;
    late _FakePhoneBuzzer buzzer;
    late PhoneBuzzerController controller;

    const quietSnapshot = [
      'LAMP:0',
      'PLUG:0',
      'DOOR:CLOSED',
      'TEMP:24.0',
      'LIMIT:30',
      'ALARM:0',
    ];

    Future<void> connectWith(List<String> snapshot) async {
      final connectFuture = notifier.connect('00:11:22:33:44:55');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      transport.emitIncomingLines(snapshot);
      await connectFuture;
    }

    setUp(() {
      transport = MockBluetoothTransport();
      notifier = ApplianceStateNotifier(
        transport: transport,
        commandTimeout: const Duration(milliseconds: 60),
        syncTimeout: const Duration(milliseconds: 60),
      );
      buzzer = _FakePhoneBuzzer();
      controller = PhoneBuzzerController(buzzer: buzzer, notifier: notifier);
    });

    tearDown(() async {
      controller.dispose();
      notifier.dispose();
      await transport.dispose();
    });

    test('stays silent when nothing is alarming', () async {
      await connectWith(quietSnapshot);

      expect(notifier.state.connectionStatus, ConnectionStatus.connected);
      expect(controller.isSounding, isFalse);
      expect(buzzer.calls, isEmpty);
    });

    test('over-temperature alarm starts and stops the phone buzzer', () async {
      await connectWith(quietSnapshot);

      transport.emitIncomingLine('ALARM:1');
      expect(controller.isSounding, isTrue);
      expect(buzzer.calls, ['start']);

      // Repeated reports of the same state do not restart it.
      transport.emitIncomingLine('ALARM:1');
      expect(buzzer.calls, ['start']);

      transport.emitIncomingLine('ALARM:0');
      expect(controller.isSounding, isFalse);
      expect(buzzer.calls, ['start', 'stop']);
    });

    test('a temperature reading above the limit also buzzes the phone', () async {
      await connectWith(quietSnapshot);

      transport.emitIncomingLine('TEMP:31.5');
      expect(controller.isSounding, isTrue);

      transport.emitIncomingLine('TEMP:25.0');
      expect(controller.isSounding, isFalse);
      expect(buzzer.calls, ['start', 'stop']);
    });

    test('security buzzer (BUZZER:1 / BUZZER:0) starts and stops the phone buzzer', () async {
      await connectWith(quietSnapshot);

      transport.emitIncomingLine('BUZZER:1');
      expect(controller.isSounding, isTrue);
      expect(buzzer.calls, ['start']);

      transport.emitIncomingLine('BUZZER:0');
      expect(controller.isSounding, isFalse);
      expect(buzzer.calls, ['start', 'stop']);
    });

    test('keeps buzzing until both the security buzzer and the alarm are clear', () async {
      await connectWith(quietSnapshot);

      transport.emitIncomingLine('BUZZER:1');
      transport.emitIncomingLine('ALARM:1');
      expect(buzzer.calls, ['start']);

      transport.emitIncomingLine('BUZZER:0'); // silenced, but still too hot
      expect(controller.isSounding, isTrue);
      expect(buzzer.calls, ['start']);

      transport.emitIncomingLine('ALARM:0');
      expect(controller.isSounding, isFalse);
      expect(buzzer.calls, ['start', 'stop']);
    });

    test('does not buzz while syncing, only once the snapshot completes', () async {
      final connectFuture = notifier.connect('00:11:22:33:44:55');
      await Future<void>.delayed(const Duration(milliseconds: 5));

      transport.emitIncomingLines([
        'LAMP:0',
        'PLUG:0',
        'DOOR:CLOSED',
        'TEMP:24.0',
        'LIMIT:30',
      ]);
      expect(notifier.state.connectionStatus, ConnectionStatus.syncing);
      expect(buzzer.calls, isEmpty);

      transport.emitIncomingLine('ALARM:1'); // last snapshot field -> connected
      await connectFuture;

      expect(notifier.state.connectionStatus, ConnectionStatus.connected);
      expect(controller.isSounding, isTrue);
      expect(buzzer.calls, ['start']);
    });

    test('stops when the link drops while buzzing', () async {
      await connectWith(quietSnapshot);
      transport.emitIncomingLine('ALARM:1');
      expect(controller.isSounding, isTrue);

      await notifier.disconnect();

      expect(controller.isSounding, isFalse);
      expect(buzzer.calls, ['start', 'stop']);
    });

    test('detaching the notifier silences the phone', () async {
      await connectWith(quietSnapshot);
      transport.emitIncomingLine('ALARM:1');
      expect(controller.isSounding, isTrue);

      controller.attachNotifier(null);

      expect(controller.isSounding, isFalse);
      expect(buzzer.calls, ['start', 'stop']);

      // Further board events are ignored while detached.
      transport.emitIncomingLine('ALARM:0');
      transport.emitIncomingLine('ALARM:1');
      expect(buzzer.calls, ['start', 'stop']);
    });

    test('dispose silences the phone', () async {
      await connectWith(quietSnapshot);
      transport.emitIncomingLine('BUZZER:1');
      expect(controller.isSounding, isTrue);

      controller.dispose();

      expect(controller.isSounding, isFalse);
      expect(buzzer.calls, ['start', 'stop']);
    });
  });
}
