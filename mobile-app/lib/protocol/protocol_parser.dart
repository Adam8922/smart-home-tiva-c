import 'dart:async';

import 'events.dart';

/// Stateless parser responsible for parsing newline-delimited ASCII protocol frames
/// from the Tiva C microcontroller into strongly-typed [ApplianceEvent] domain models.
class ProtocolParser {
  const ProtocolParser();

  // Strict regex patterns per specification
  static final RegExp _tempRegex = RegExp(r'^TEMP:([0-9]+(\.[0-9]+)?)$');
  static final RegExp _doorRegex = RegExp(r'^DOOR:(OPEN|CLOSED)$');
  static final RegExp _alarmRegex = RegExp(r'^ALARM:([01])$');
  static final RegExp _ackRegex = RegExp(r'^ACK:(.+)$');
  static final RegExp _limitRegex = RegExp(r'^LIMIT:([0-9]+)$');
  static final RegExp _lampRegex = RegExp(r'^LAMP:([01])$');
  static final RegExp _motionSensorRegex = RegExp(r'^MOTION:([01])$');
  static final RegExp _plugRegex = RegExp(r'^PLUG:([01])$');
  static final RegExp _secRegex = RegExp(r'^SEC:([01])$');
  static final RegExp _buzzerRegex = RegExp(r'^BUZZER:([01])$');
  static final RegExp _motorRegex =
      RegExp(r'^MOTOR:(OPENING|CLOSING|OPEN|CLOSED|STOPPED)$');
  static final RegExp _mposRegex = RegExp(r'^MPOS:([0-9]+)$');

  /// Parses a single protocol frame [line] into a typed [ApplianceEvent].
  ///
  /// Resilient against trailing whitespace and formatting variations.
  /// If the line does not match any recognized frame pattern, returns [UnknownFrame]
  /// instead of throwing an exception.
  ApplianceEvent parseLine(String line) {
    try {
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        return UnknownFrame(line);
      }

      // 1. Temperature Telemetry: TEMP:<float>
      final tempMatch = _tempRegex.firstMatch(trimmed);
      if (tempMatch != null) {
        final rawVal = tempMatch.group(1)!;
        final value = double.tryParse(rawVal);
        if (value != null) {
          return TemperatureReading(value);
        }
        return UnknownFrame(line);
      }

      // 2. Door Contact Sensor: DOOR:<OPEN|CLOSED>
      final doorMatch = _doorRegex.firstMatch(trimmed);
      if (doorMatch != null) {
        final stateStr = doorMatch.group(1)!;
        return DoorStateChanged(
          stateStr == 'OPEN' ? DoorState.open : DoorState.closed,
        );
      }

      // 3. Overtemperature Alarm: ALARM:<0|1>
      final alarmMatch = _alarmRegex.firstMatch(trimmed);
      if (alarmMatch != null) {
        final flagStr = alarmMatch.group(1)!;
        return AlarmStateChanged(flagStr == '1');
      }

      // 4. Command Acknowledgement: ACK:<COMMAND>
      final ackMatch = _ackRegex.firstMatch(trimmed);
      if (ackMatch != null) {
        final command = ackMatch.group(1)!.trim();
        if (command.isEmpty) {
          return UnknownFrame(line);
        }
        return CommandAck(command);
      }

      // 5. Temperature Limit: LIMIT:<N>
      final limitMatch = _limitRegex.firstMatch(trimmed);
      if (limitMatch != null) {
        final rawLimit = limitMatch.group(1)!;
        final limit = int.tryParse(rawLimit);
        if (limit != null) {
          return LimitUpdated(limit);
        }
        return UnknownFrame(line);
      }

      // 6. Lamp Relay Status Snapshot: LAMP:<0|1>
      final lampMatch = _lampRegex.firstMatch(trimmed);
      if (lampMatch != null) {
        final flagStr = lampMatch.group(1)!;
        return LampStateChanged(flagStr == '1');
      }

      // 7. Motion Sensor Control State: MOTION:<0|1>
      final motionSensorMatch = _motionSensorRegex.firstMatch(trimmed);
      if (motionSensorMatch != null) {
        return MotionSensorStateChanged(motionSensorMatch.group(1) == '1');
      }

      // 8. Power Plug Relay Status Snapshot: PLUG:<0|1>
      final plugMatch = _plugRegex.firstMatch(trimmed);
      if (plugMatch != null) {
        final flagStr = plugMatch.group(1)!;
        return PlugStateChanged(flagStr == '1');
      }

      // 9. Security Mode Status: SEC:<0|1>
      final secMatch = _secRegex.firstMatch(trimmed);
      if (secMatch != null) {
        final flagStr = secMatch.group(1)!;
        return SecurityModeStateChanged(flagStr == '1');
      }

      // 10. Buzzer Status: BUZZER:<0|1>
      final buzzerMatch = _buzzerRegex.firstMatch(trimmed);
      if (buzzerMatch != null) {
        final flagStr = buzzerMatch.group(1)!;
        return BuzzerStateChanged(flagStr == '1');
      }

      // 11. Window Motor State: MOTOR:<OPENING|CLOSING|OPEN|CLOSED|STOPPED>
      final motorMatch = _motorRegex.firstMatch(trimmed);
      if (motorMatch != null) {
        final stateStr = motorMatch.group(1)!;
        return MotorStateChanged(_parseMotorState(stateStr));
      }

      // 12. Window Motor Position: MPOS:<0-100>
      final mposMatch = _mposRegex.firstMatch(trimmed);
      if (mposMatch != null) {
        final percent = int.tryParse(mposMatch.group(1)!);
        if (percent != null) {
          return MotorPositionUpdated(percent.clamp(0, 100));
        }
        return UnknownFrame(line);
      }

      return UnknownFrame(line);
    } catch (_) {
      return UnknownFrame(line);
    }
  }

  /// Maps an incoming stream of text lines into a stream of typed [ApplianceEvent] instances.
  Stream<ApplianceEvent> parseStream(Stream<String> lines) {
    return lines.map(parseLine);
  }

  static MotorState _parseMotorState(String state) {
    switch (state) {
      case 'OPENING':
        return MotorState.opening;
      case 'CLOSING':
        return MotorState.closing;
      case 'OPEN':
        return MotorState.open;
      case 'STOPPED':
        return MotorState.stopped;
      case 'CLOSED':
      default:
        return MotorState.closed;
    }
  }
}

/// A [StreamTransformer] converting incoming text lines to typed [ApplianceEvent] models.
class ProtocolEventTransformer
    extends StreamTransformerBase<String, ApplianceEvent> {
  final ProtocolParser parser;

  const ProtocolEventTransformer([this.parser = const ProtocolParser()]);

  @override
  Stream<ApplianceEvent> bind(Stream<String> stream) {
    return stream.map(parser.parseLine);
  }
}

/// Pipeline extension on [Stream<String>] for fluent event transformation.
extension ProtocolParserStreamExtension on Stream<String> {
  /// Transforms this stream of sanitized lines into a stream of typed [ApplianceEvent]s.
  Stream<ApplianceEvent> toApplianceEvents([
    ProtocolParser parser = const ProtocolParser(),
  ]) {
    return transform(ProtocolEventTransformer(parser));
  }
}
