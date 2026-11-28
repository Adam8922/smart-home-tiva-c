/// Door contact reed switch physical states.
enum DoorState {
  open,
  closed;

  /// Returns true if the door contact is separated/open.
  bool get isOpen => this == DoorState.open;

  /// Returns true if the door contact is closed.
  bool get isClosed => this == DoorState.closed;
}

/// Abstract base class for all strongly-typed domain events parsed from
/// the Tiva C microcontroller serial telemetry stream.
abstract class ApplianceEvent {
  const ApplianceEvent();
}

/// Periodic or snapshot temperature telemetry event in degrees Celsius.
class TemperatureReading extends ApplianceEvent {
  final double temperature;

  const TemperatureReading(this.temperature);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TemperatureReading &&
          runtimeType == other.runtimeType &&
          (temperature - other.temperature).abs() < 0.0001;

  @override
  int get hashCode => temperature.hashCode;

  @override
  String toString() => 'TemperatureReading($temperature°C)';
}

/// Event-driven magnetic door contact transition event.
class DoorStateChanged extends ApplianceEvent {
  final DoorState state;

  const DoorStateChanged(this.state);

  bool get isOpen => state.isOpen;
  bool get isClosed => state.isClosed;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DoorStateChanged &&
          runtimeType == other.runtimeType &&
          state == other.state;

  @override
  int get hashCode => state.hashCode;

  @override
  String toString() => 'DoorStateChanged($state)';
}

/// Overtemperature alarm state transition event.
class AlarmStateChanged extends ApplianceEvent {
  final bool isAlarmActive;

  const AlarmStateChanged(this.isAlarmActive);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AlarmStateChanged &&
          runtimeType == other.runtimeType &&
          isAlarmActive == other.isAlarmActive;

  @override
  int get hashCode => isAlarmActive.hashCode;

  @override
  String toString() => 'AlarmStateChanged(active: $isAlarmActive)';
}

/// Synchronous confirmation received from the Tiva C echoing a valid control command.
class CommandAck extends ApplianceEvent {
  final String command;

  const CommandAck(this.command);

  /// Convenience constructor for lamp relay ACK.
  const CommandAck.lamp(bool state) : command = state ? 'LAMP:1' : 'LAMP:0';

  /// Convenience constructor for power plug relay ACK.
  const CommandAck.plug(bool state) : command = state ? 'PLUG:1' : 'PLUG:0';

  /// Convenience constructor for temperature limit ACK.
  CommandAck.limit(int limit) : command = 'LIMIT:$limit';

  /// Returns true if this acknowledgement corresponds to a lamp relay command.
  bool get isLamp => command == 'LAMP:1' || command == 'LAMP:0';

  /// Returns true if this acknowledgement corresponds to a power plug relay command.
  bool get isPlug => command == 'PLUG:1' || command == 'PLUG:0';

  /// Returns true if this acknowledgement corresponds to a limit update command.
  bool get isLimit => RegExp(r'^LIMIT:[0-9]+$').hasMatch(command);

  /// Returns target boolean state (true = ON, false = OFF) if this is a relay command,
  /// or null if this is a different command type.
  bool? get targetRelayState {
    if (command == 'LAMP:1' || command == 'PLUG:1') return true;
    if (command == 'LAMP:0' || command == 'PLUG:0') return false;
    return null;
  }

  /// Returns target temperature limit integer if this is a limit command, or null otherwise.
  int? get targetLimit {
    final match = RegExp(r'^LIMIT:([0-9]+)$').firstMatch(command);
    if (match != null) {
      return int.tryParse(match.group(1)!);
    }
    return null;
  }

  /// Returns true if this ACK matches one of the recognized commands (LAMP, PLUG, LIMIT).
  bool get isRecognized => isLamp || isPlug || isLimit;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CommandAck &&
          runtimeType == other.runtimeType &&
          command == other.command;

  @override
  int get hashCode => command.hashCode;

  @override
  String toString() => 'CommandAck($command)';
}

/// Temperature alarm threshold update event from telemetry or status snapshot.
class LimitUpdated extends ApplianceEvent {
  final int limit;

  const LimitUpdated(this.limit);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LimitUpdated &&
          runtimeType == other.runtimeType &&
          limit == other.limit;

  @override
  int get hashCode => limit.hashCode;

  @override
  String toString() => 'LimitUpdated($limit°C)';
}

/// 220V Lamp relay physical state report received during status snapshot or update.
class LampStateChanged extends ApplianceEvent {
  final bool isOn;

  const LampStateChanged(this.isOn);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LampStateChanged &&
          runtimeType == other.runtimeType &&
          isOn == other.isOn;

  @override
  int get hashCode => isOn.hashCode;

  @override
  String toString() => 'LampStateChanged(isOn: $isOn)';
}

/// Power plug relay physical state report received during status snapshot or update.
class PlugStateChanged extends ApplianceEvent {
  final bool isOn;

  const PlugStateChanged(this.isOn);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlugStateChanged &&
          runtimeType == other.runtimeType &&
          isOn == other.isOn;

  @override
  int get hashCode => isOn.hashCode;

  @override
  String toString() => 'PlugStateChanged(isOn: $isOn)';
}

/// Alias for snapshot hydration compatibility.
typedef LampStatusSnapshot = LampStateChanged;
typedef PlugStatusSnapshot = PlugStateChanged;

/// Emitted when an inbound UART line does not conform to any known protocol grammar.
/// Ensures resilient operation without throwing unhandled exceptions.
class UnknownFrame extends ApplianceEvent {
  final String raw;

  const UnknownFrame(this.raw);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UnknownFrame &&
          runtimeType == other.runtimeType &&
          raw == other.raw;

  @override
  int get hashCode => raw.hashCode;

  @override
  String toString() => 'UnknownFrame("$raw")';
}
