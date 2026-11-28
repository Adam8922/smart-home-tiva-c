import '../protocol/events.dart';

/// Represents a persistent historical record of a door contact state transition.
class DoorEvent {
  /// Physical state of the magnetic reed switch (`open` or `closed`).
  final DoorState state;

  /// Wall-clock timestamp when the transition was observed.
  final DateTime timestamp;

  const DoorEvent({
    required this.state,
    required this.timestamp,
  });

  /// Factory constructor to deserialize a [DoorEvent] from a JSON-compatible map.
  ///
  /// Expects `state` as `'OPEN'` or `'CLOSED'` (case-insensitive) and
  /// `timestamp` as an ISO-8601 string.
  factory DoorEvent.fromJson(Map<String, dynamic> json) {
    final rawState = json['state'];
    final DoorState parsedState;
    if (rawState is String) {
      final upper = rawState.trim().toUpperCase();
      if (upper == 'OPEN') {
        parsedState = DoorState.open;
      } else if (upper == 'CLOSED') {
        parsedState = DoorState.closed;
      } else {
        throw FormatException('Invalid DoorState in JSON: $rawState');
      }
    } else {
      throw FormatException('Expected String for state in JSON, got: $rawState');
    }

    final rawTimestamp = json['timestamp'];
    if (rawTimestamp is! String) {
      throw FormatException('Expected String for timestamp in JSON, got: $rawTimestamp');
    }

    return DoorEvent(
      state: parsedState,
      timestamp: DateTime.parse(rawTimestamp),
    );
  }

  /// Serializes this [DoorEvent] to a JSON-compatible map with uppercase state
  /// and ISO-8601 string timestamp.
  Map<String, dynamic> toJson() => {
        'state': state == DoorState.open ? 'OPEN' : 'CLOSED',
        'timestamp': timestamp.toIso8601String(),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DoorEvent &&
          runtimeType == other.runtimeType &&
          state == other.state &&
          (timestamp == other.timestamp || timestamp.isAtSameMomentAs(other.timestamp));

  @override
  int get hashCode => Object.hash(state, timestamp.millisecondsSinceEpoch);

  @override
  String toString() =>
      'DoorEvent(state: ${state == DoorState.open ? 'OPEN' : 'CLOSED'}, timestamp: ${timestamp.toIso8601String()})';
}
