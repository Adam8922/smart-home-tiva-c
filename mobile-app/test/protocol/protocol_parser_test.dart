import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/protocol/protocol.dart';

void main() {
  group('ProtocolParser - Valid Telemetry & Events', () {
    const parser = ProtocolParser();

    test('parses float temperature reading (TEMP:27.5)', () {
      final event = parser.parseLine('TEMP:27.5');
      expect(event, isA<TemperatureReading>());
      final temp = event as TemperatureReading;
      expect(temp.temperature, 27.5);
      expect(temp.toString(), 'TemperatureReading(27.5°C)');
    });

    test('parses integer temperature reading (TEMP:25)', () {
      final event = parser.parseLine('TEMP:25');
      expect(event, isA<TemperatureReading>());
      final temp = event as TemperatureReading;
      expect(temp.temperature, 25.0);
    });

    test('parses multi-digit and sub-degree temperatures', () {
      final event1 = parser.parseLine('TEMP:0.5');
      expect((event1 as TemperatureReading).temperature, 0.5);

      final event2 = parser.parseLine('TEMP:102.35');
      expect((event2 as TemperatureReading).temperature, 102.35);
    });

    test('parses door state OPEN and CLOSED', () {
      final openEvent = parser.parseLine('DOOR:OPEN');
      expect(openEvent, isA<DoorStateChanged>());
      expect((openEvent as DoorStateChanged).state, DoorState.open);
      expect(openEvent.isOpen, isTrue);
      expect(openEvent.isClosed, isFalse);

      final closedEvent = parser.parseLine('DOOR:CLOSED');
      expect(closedEvent, isA<DoorStateChanged>());
      expect((closedEvent as DoorStateChanged).state, DoorState.closed);
      expect(closedEvent.isOpen, isFalse);
      expect(closedEvent.isClosed, isTrue);
    });

    test('parses alarm state active and inactive', () {
      final alarmActive = parser.parseLine('ALARM:1');
      expect(alarmActive, isA<AlarmStateChanged>());
      expect((alarmActive as AlarmStateChanged).isAlarmActive, isTrue);

      final alarmInactive = parser.parseLine('ALARM:0');
      expect(alarmInactive, isA<AlarmStateChanged>());
      expect((alarmInactive as AlarmStateChanged).isAlarmActive, isFalse);
    });

    test('parses temperature limit update (LIMIT:30)', () {
      final event = parser.parseLine('LIMIT:30');
      expect(event, isA<LimitUpdated>());
      final limit = event as LimitUpdated;
      expect(limit.limit, 30);
      expect(limit.toString(), 'LimitUpdated(30°C)');
    });

    test('parses lamp snapshot state (LAMP:1, LAMP:0)', () {
      final lampOn = parser.parseLine('LAMP:1');
      expect(lampOn, isA<LampStateChanged>());
      expect((lampOn as LampStateChanged).isOn, isTrue);

      final lampOff = parser.parseLine('LAMP:0');
      expect(lampOff, isA<LampStateChanged>());
      expect((lampOff as LampStateChanged).isOn, isFalse);
    });

    test('parses power plug snapshot state (PLUG:1, PLUG:0)', () {
      final plugOn = parser.parseLine('PLUG:1');
      expect(plugOn, isA<PlugStateChanged>());
      expect((plugOn as PlugStateChanged).isOn, isTrue);

      final plugOff = parser.parseLine('PLUG:0');
      expect(plugOff, isA<PlugStateChanged>());
      expect((plugOff as PlugStateChanged).isOn, isFalse);
    });
  });

  group('ProtocolParser - Command Acknowledgements (ACK)', () {
    const parser = ProtocolParser();

    test('parses ACK:LAMP:1 with typed recognition', () {
      final event = parser.parseLine('ACK:LAMP:1');
      expect(event, isA<CommandAck>());
      final ack = event as CommandAck;
      expect(ack.command, 'LAMP:1');
      expect(ack.isLamp, isTrue);
      expect(ack.isPlug, isFalse);
      expect(ack.isLimit, isFalse);
      expect(ack.targetRelayState, isTrue);
      expect(ack.targetLimit, isNull);
      expect(ack.isRecognized, isTrue);
      expect(ack, equals(const CommandAck.lamp(true)));
    });

    test('parses ACK:LAMP:0 with typed recognition', () {
      final event = parser.parseLine('ACK:LAMP:0');
      expect(event, isA<CommandAck>());
      final ack = event as CommandAck;
      expect(ack.command, 'LAMP:0');
      expect(ack.isLamp, isTrue);
      expect(ack.targetRelayState, isFalse);
      expect(ack, equals(const CommandAck.lamp(false)));
    });

    test('parses ACK:PLUG:1 with typed recognition', () {
      final event = parser.parseLine('ACK:PLUG:1');
      expect(event, isA<CommandAck>());
      final ack = event as CommandAck;
      expect(ack.command, 'PLUG:1');
      expect(ack.isPlug, isTrue);
      expect(ack.isLamp, isFalse);
      expect(ack.targetRelayState, isTrue);
      expect(ack, equals(const CommandAck.plug(true)));
    });

    test('parses ACK:PLUG:0 with typed recognition', () {
      final event = parser.parseLine('ACK:PLUG:0');
      expect(event, isA<CommandAck>());
      final ack = event as CommandAck;
      expect(ack.command, 'PLUG:0');
      expect(ack.isPlug, isTrue);
      expect(ack.targetRelayState, isFalse);
      expect(ack, equals(const CommandAck.plug(false)));
    });

    test('parses ACK:LIMIT:35 with typed recognition', () {
      final event = parser.parseLine('ACK:LIMIT:35');
      expect(event, isA<CommandAck>());
      final ack = event as CommandAck;
      expect(ack.command, 'LIMIT:35');
      expect(ack.isLimit, isTrue);
      expect(ack.isLamp, isFalse);
      expect(ack.isPlug, isFalse);
      expect(ack.targetLimit, 35);
      expect(ack.targetRelayState, isNull);
      expect(ack, equals(CommandAck.limit(35)));
    });

    test('parses generic or arbitrary non-empty ACK commands', () {
      final event = parser.parseLine('ACK:STATUS');
      expect(event, isA<CommandAck>());
      final ack = event as CommandAck;
      expect(ack.command, 'STATUS');
      expect(ack.isRecognized, isFalse);
    });
  });

  group('ProtocolParser - Whitespace Resilience', () {
    const parser = ProtocolParser();

    test('strips trailing carriage returns and newlines', () {
      expect(
        parser.parseLine('TEMP:26.4\r'),
        equals(const TemperatureReading(26.4)),
      );
      expect(
        parser.parseLine('DOOR:OPEN\r\n'),
        equals(const DoorStateChanged(DoorState.open)),
      );
      expect(
        parser.parseLine('ALARM:1\n'),
        equals(const AlarmStateChanged(true)),
      );
    });

    test('handles leading and trailing whitespace safely', () {
      expect(
        parser.parseLine('  TEMP:28.0  '),
        equals(const TemperatureReading(28.0)),
      );
      expect(
        parser.parseLine('\tDOOR:CLOSED\t'),
        equals(const DoorStateChanged(DoorState.closed)),
      );
      expect(
        parser.parseLine('  ACK:LAMP:1   '),
        equals(const CommandAck.lamp(true)),
      );
    });
  });

  group('ProtocolParser - Malformed & Unknown Frames', () {
    const parser = ProtocolParser();

    test('TEMP:abc returns UnknownFrame', () {
      final event = parser.parseLine('TEMP:abc');
      expect(event, isA<UnknownFrame>());
      expect((event as UnknownFrame).raw, 'TEMP:abc');
    });

    test('TEMP:25. (trailing dot without fraction) returns UnknownFrame', () {
      expect(parser.parseLine('TEMP:25.'), isA<UnknownFrame>());
    });

    test('DOOR:AJAR returns UnknownFrame', () {
      final event = parser.parseLine('DOOR:AJAR');
      expect(event, isA<UnknownFrame>());
      expect((event as UnknownFrame).raw, 'DOOR:AJAR');
    });

    test('DOOR:open (lowercase) returns UnknownFrame', () {
      expect(parser.parseLine('DOOR:open'), isA<UnknownFrame>());
    });

    test('ACK: (empty command) returns UnknownFrame', () {
      final event = parser.parseLine('ACK:');
      expect(event, isA<UnknownFrame>());
      expect((event as UnknownFrame).raw, 'ACK:');
    });

    test('ACK:   (whitespace command) returns UnknownFrame', () {
      final event = parser.parseLine('ACK:   ');
      expect(event, isA<UnknownFrame>());
    });

    test('ALARM:2 (out of bounds flag) returns UnknownFrame', () {
      expect(parser.parseLine('ALARM:2'), isA<UnknownFrame>());
    });

    test('LIMIT:abc and negative limit return UnknownFrame', () {
      expect(parser.parseLine('LIMIT:abc'), isA<UnknownFrame>());
      expect(parser.parseLine('LIMIT:-5'), isA<UnknownFrame>());
    });

    test('RANDOM_STRING returns UnknownFrame', () {
      final event = parser.parseLine('RANDOM_STRING');
      expect(event, isA<UnknownFrame>());
      expect((event as UnknownFrame).raw, 'RANDOM_STRING');
    });

    test('empty and whitespace-only lines return UnknownFrame', () {
      expect(parser.parseLine(''), isA<UnknownFrame>());
      expect(parser.parseLine('   '), isA<UnknownFrame>());
    });
  });

  group('ProtocolParser - Stream Pipeline Integration', () {
    const parser = ProtocolParser();

    test(
      'transforms a stream of incoming lines via toApplianceEvents()',
      () async {
        final incoming = Stream.fromIterable([
          'LAMP:1\r\n',
          'PLUG:0\n',
          'DOOR:OPEN\r',
          'TEMP:27.5\n',
          'LIMIT:32\n',
          'ALARM:0\n',
          'ACK:LAMP:1\n',
          'GARBAGE_LINE\n',
        ]);

        final events = await incoming.toApplianceEvents(parser).toList();

        expect(events, [
          const LampStateChanged(true),
          const PlugStateChanged(false),
          const DoorStateChanged(DoorState.open),
          const TemperatureReading(27.5),
          const LimitUpdated(32),
          const AlarmStateChanged(false),
          const CommandAck('LAMP:1'),
          const UnknownFrame('GARBAGE_LINE\n'),
        ]);
      },
    );

    test('ProtocolEventTransformer binds correctly', () async {
      final incoming = Stream.fromIterable(['TEMP:22.0', 'DOOR:CLOSED']);
      final events = await incoming
          .transform(const ProtocolEventTransformer())
          .toList();

      expect(events, [
        const TemperatureReading(22.0),
        const DoorStateChanged(DoorState.closed),
      ]);
    });
  });

  group('ProtocolCommands - Outbound Helpers & Invariants', () {
    test('command builders produce correct wire strings', () {
      expect(ProtocolCommands.setLamp(true), 'LAMP:1');
      expect(ProtocolCommands.setLamp(false), 'LAMP:0');
      expect(ProtocolCommands.setPlug(true), 'PLUG:1');
      expect(ProtocolCommands.setPlug(false), 'PLUG:0');
      expect(ProtocolCommands.setLimit(25), 'LIMIT:25');
      expect(ProtocolCommands.statusQuery, 'STATUS?');
    });

    test('formatForWire guarantees trailing newline', () {
      expect(ProtocolCommands.formatForWire('LAMP:1'), 'LAMP:1\n');
      expect(ProtocolCommands.formatForWire('LAMP:1\n'), 'LAMP:1\n');
      expect(ProtocolCommands.formatForWire('STATUS?\n'), 'STATUS?\n');
    });

    test('isValidLimit respects [15, 50] range', () {
      expect(ProtocolCommands.isValidLimit(14), isFalse);
      expect(ProtocolCommands.isValidLimit(15), isTrue);
      expect(ProtocolCommands.isValidLimit(30), isTrue);
      expect(ProtocolCommands.isValidLimit(50), isTrue);
      expect(ProtocolCommands.isValidLimit(51), isFalse);
    });

    test('isRecognizedCommand accurately validates commands', () {
      expect(ProtocolCommands.isRecognizedCommand('LAMP:1'), isTrue);
      expect(ProtocolCommands.isRecognizedCommand('LAMP:0'), isTrue);
      expect(ProtocolCommands.isRecognizedCommand('PLUG:1'), isTrue);
      expect(ProtocolCommands.isRecognizedCommand('PLUG:0'), isTrue);
      expect(ProtocolCommands.isRecognizedCommand('LIMIT:42'), isTrue);
      expect(ProtocolCommands.isRecognizedCommand('STATUS?'), isTrue);
      expect(ProtocolCommands.isRecognizedCommand('INVALID'), isFalse);
    });
  });

  group('ApplianceEvent - Value Equality and HashCode', () {
    test('TemperatureReading value equality', () {
      expect(
        const TemperatureReading(25.0),
        equals(const TemperatureReading(25.0)),
      );
      expect(
        const TemperatureReading(25.0).hashCode,
        equals(const TemperatureReading(25.0).hashCode),
      );
      expect(
        const TemperatureReading(25.0),
        isNot(equals(const TemperatureReading(26.0))),
      );
    });

    test('DoorStateChanged value equality', () {
      expect(
        const DoorStateChanged(DoorState.open),
        equals(const DoorStateChanged(DoorState.open)),
      );
      expect(
        const DoorStateChanged(DoorState.open),
        isNot(equals(const DoorStateChanged(DoorState.closed))),
      );
    });

    test('AlarmStateChanged value equality', () {
      expect(
        const AlarmStateChanged(true),
        equals(const AlarmStateChanged(true)),
      );
      expect(
        const AlarmStateChanged(true),
        isNot(equals(const AlarmStateChanged(false))),
      );
    });

    test('CommandAck value equality', () {
      expect(const CommandAck('LAMP:1'), equals(const CommandAck.lamp(true)));
      expect(const CommandAck('PLUG:0'), equals(const CommandAck.plug(false)));
      expect(CommandAck.limit(30), equals(const CommandAck('LIMIT:30')));
    });

    test('UnknownFrame value equality', () {
      expect(const UnknownFrame('ERR'), equals(const UnknownFrame('ERR')));
      expect(
        const UnknownFrame('ERR'),
        isNot(equals(const UnknownFrame('OTHER'))),
      );
    });
  });
}
