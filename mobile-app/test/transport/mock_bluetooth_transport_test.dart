import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/transport/mock_bluetooth_transport.dart';

void main() {
  group('MockBluetoothTransport', () {
    late MockBluetoothTransport transport;

    setUp(() {
      transport = MockBluetoothTransport();
    });

    tearDown(() async {
      await transport.dispose();
    });

    test('initial state is disconnected', () {
      expect(transport.isConnected, isFalse);
      expect(transport.sentLines, isEmpty);
      expect(transport.connectedAddress, isNull);
      expect(transport.securityMode, isFalse);
      expect(transport.buzzerState, isFalse);
    });

    test('connect updates connection state and stores address', () async {
      await transport.connect('00:14:03:05:5A:B1');

      expect(transport.isConnected, isTrue);
      expect(transport.connectedAddress, equals('00:14:03:05:5A:B1'));
    });

    test('disconnect updates connection state to false', () async {
      await transport.connect('00:14:03:05:5A:B1');
      expect(transport.isConnected, isTrue);

      await transport.disconnect();
      expect(transport.isConnected, isFalse);
    });

    test('connect throws when shouldFailConnect is set', () async {
      transport.shouldFailConnect = true;

      expect(
        () => transport.connect('00:14:03:05:5A:B1'),
        throwsA(isA<Exception>()),
      );
      expect(transport.isConnected, isFalse);
    });

    test('send throws StateError when disconnected', () {
      expect(
        () => transport.send('LAMP:1\n'),
        throwsA(isA<StateError>()),
      );
    });

    test('send records both trimmed and raw lines when connected', () async {
      await transport.connect('00:14:03:05:5A:B1');

      await transport.send('LAMP:1\n');
      await transport.send('PLUG:0');

      expect(transport.sentLines, equals(['LAMP:1', 'PLUG:0']));
      expect(transport.rawSentLines, equals(['LAMP:1\n', 'PLUG:0']));
    });

    test('clearSentLines clears recorded lines', () async {
      await transport.connect('00:14:03:05:5A:B1');
      await transport.send('LAMP:1\n');

      expect(transport.sentLines, isNotEmpty);
      transport.clearSentLines();
      expect(transport.sentLines, isEmpty);
      expect(transport.rawSentLines, isEmpty);
    });

    test('emitIncomingLine delivers line to stream and strips trailing newline/CR',
        () async {
      final received = <String>[];
      final subscription = transport.incomingLines.listen(received.add);

      transport.emitIncomingLine('TEMP:24.8\r\n');
      transport.emitIncomingLine('DOOR:OPEN\n');
      transport.emitIncomingLine('ALARM:0');

      await Future.delayed(Duration.zero);

      expect(received, equals(['TEMP:24.8', 'DOOR:OPEN', 'ALARM:0']));

      await subscription.cancel();
    });

    test('emitIncomingLines delivers batch of lines', () async {
      final received = <String>[];
      final subscription = transport.incomingLines.listen(received.add);

      transport.emitIncomingLines([
        'LAMP:1',
        'PLUG:0',
        'DOOR:CLOSED',
      ]);

      await Future.delayed(Duration.zero);

      expect(received, equals(['LAMP:1', 'PLUG:0', 'DOOR:CLOSED']));

      await subscription.cancel();
    });

    test('autoAck generates ACK for LAMP commands and updates internal state',
        () async {
      transport.autoAck = true;
      await transport.connect('00:14:03:05:5A:B1');

      final received = <String>[];
      final sub = transport.incomingLines.listen(received.add);

      await transport.send('LAMP:1\n');
      expect(transport.lampState, isTrue);

      await transport.send('LAMP:0\n');
      expect(transport.lampState, isFalse);

      await Future.delayed(Duration.zero);

      expect(received, equals(['ACK:LAMP:1', 'ACK:LAMP:0']));

      await sub.cancel();
    });

    test('autoAck generates ACK for PLUG commands and updates internal state',
        () async {
      transport.autoAck = true;
      await transport.connect('00:14:03:05:5A:B1');

      final received = <String>[];
      final sub = transport.incomingLines.listen(received.add);

      await transport.send('PLUG:1\n');
      expect(transport.plugState, isTrue);

      await transport.send('PLUG:0\n');
      expect(transport.plugState, isFalse);

      await Future.delayed(Duration.zero);

      expect(received, equals(['ACK:PLUG:1', 'ACK:PLUG:0']));

      await sub.cancel();
    });

    test('autoAck generates ACK for LIMIT command and updates internal limit',
        () async {
      transport.autoAck = true;
      await transport.connect('00:14:03:05:5A:B1');

      final received = <String>[];
      final sub = transport.incomingLines.listen(received.add);

      await transport.send('LIMIT:35\n');
      expect(transport.currentLimit, equals(35));

      await Future.delayed(Duration.zero);

      expect(received, equals(['ACK:LIMIT:35']));

      await sub.cancel();
    });

    test('autoAck generates full snapshot on STATUS? query', () async {
      transport.autoAck = true;
      transport.lampState = true;
      transport.plugState = false;
      transport.doorState = 'OPEN';
      transport.currentTemp = 27.2;
      transport.currentLimit = 29;
      transport.securityMode = true;
      transport.buzzerState = true;

      await transport.connect('00:14:03:05:5A:B1');

      final received = <String>[];
      final sub = transport.incomingLines.listen(received.add);

      await transport.send('STATUS?\n');

      await Future.delayed(Duration.zero);

      expect(
        received,
        equals([
          'LAMP:1',
          'PLUG:0',
          'DOOR:OPEN',
          'TEMP:27.2',
          'LIMIT:29',
          'ALARM:0',
          'SEC:1',
          'BUZZER:1',
          'MOTION:1',
        ]),
      );

      await sub.cancel();
    });

    test('autoAck updates motion sensor control and acknowledges it', () async {
      transport.autoAck = true;
      await transport.connect('00:14:03:05:5A:B1');

      final received = <String>[];
      final sub = transport.incomingLines.listen(received.add);

      await transport.send('MOTION:0\n');

      expect(transport.motionSensorEnabled, isFalse);
      expect(received, ['ACK:MOTION:0']);

      await sub.cancel();
    });

    test('autoAck generates ACK for SEC commands and clears buzzerState on SEC:0',
        () async {
      transport.autoAck = true;
      transport.buzzerState = true;
      await transport.connect('00:14:03:05:5A:B1');

      final received = <String>[];
      final sub = transport.incomingLines.listen(received.add);

      await transport.send('SEC:1\n');
      expect(transport.securityMode, isTrue);
      expect(transport.buzzerState, isTrue);

      await transport.send('SEC:0\n');
      expect(transport.securityMode, isFalse);
      expect(transport.buzzerState, isFalse);

      await Future.delayed(Duration.zero);

      expect(received, equals(['ACK:SEC:1', 'ACK:SEC:0']));

      await sub.cancel();
    });

    test('autoAck generates ACK for BUZZER commands and updates buzzerState',
        () async {
      transport.autoAck = true;
      await transport.connect('00:14:03:05:5A:B1');

      final received = <String>[];
      final sub = transport.incomingLines.listen(received.add);

      await transport.send('BUZZER:1\n');
      expect(transport.buzzerState, isTrue);

      await transport.send('BUZZER:0\n');
      expect(transport.buzzerState, isFalse);

      await Future.delayed(Duration.zero);

      expect(received, equals(['ACK:BUZZER:1', 'ACK:BUZZER:0']));

      await sub.cancel();
    });

    test('alarmState computes correctly based on currentTemp and currentLimit',
        () {
      transport.currentLimit = 30;
      transport.currentTemp = 29.9;
      expect(transport.alarmState, isFalse);

      transport.currentTemp = 30.1;
      expect(transport.alarmState, isTrue);
    });

    test('emitIncomingLine updates doorState on DOOR:OPEN and DOOR:CLOSED', () {
      expect(transport.doorState, equals('CLOSED'));

      transport.emitIncomingLine('DOOR:OPEN');
      expect(transport.doorState, equals('OPEN'));

      transport.emitIncomingLine('DOOR:CLOSED');
      expect(transport.doorState, equals('CLOSED'));
    });

    test(
        'emitIncomingLine DOOR:OPEN autonomously activates buzzer and emits BUZZER:1 when autoAck and securityMode are enabled',
        () async {
      transport.autoAck = true;
      transport.securityMode = true;
      transport.doorState = 'CLOSED';
      transport.buzzerState = false;

      final received = <String>[];
      final sub = transport.incomingLines.listen(received.add);

      transport.emitIncomingLine('DOOR:OPEN');
      await Future.delayed(Duration.zero);

      expect(transport.doorState, equals('OPEN'));
      expect(transport.buzzerState, isTrue);
      expect(received, equals(['DOOR:OPEN', 'BUZZER:1']));

      // Repeated DOOR:OPEN when already OPEN does not re-emit BUZZER:1
      received.clear();
      transport.buzzerState = false;
      transport.emitIncomingLine('DOOR:OPEN');
      await Future.delayed(Duration.zero);

      expect(transport.buzzerState, isFalse);
      expect(received, equals(['DOOR:OPEN']));

      await sub.cancel();
    });

    test(
        'autoAck on SEC:1 while doorState is OPEN sets buzzerState and emits BUZZER:1',
        () async {
      transport.autoAck = true;
      transport.doorState = 'OPEN';
      transport.securityMode = false;
      transport.buzzerState = false;
      await transport.connect('00:14:03:05:5A:B1');

      final received = <String>[];
      final sub = transport.incomingLines.listen(received.add);

      await transport.send('SEC:1\n');
      await Future.delayed(Duration.zero);

      expect(transport.securityMode, isTrue);
      expect(transport.buzzerState, isTrue);
      expect(received, equals(['ACK:SEC:1', 'BUZZER:1']));

      await sub.cancel();
    });
  });
}
