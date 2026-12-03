import 'package:mobile_app/protocol/commands.dart';

/// Result of parsing a transcribed English voice command.
sealed class VoiceParseResult {
  const VoiceParseResult();
}

/// A valid, actionable device intent extracted from a voice command.
sealed class VoiceIntent extends VoiceParseResult {
  const VoiceIntent();

  /// Human-readable description shown during the pending execution window.
  String get displayLabel;
}

/// Intent to turn the smart home lamp on or off.
final class LampIntent extends VoiceIntent {
  final bool turnOn;

  const LampIntent({required this.turnOn});

  @override
  String get displayLabel => turnOn ? 'light turning on' : 'light turning off';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LampIntent &&
          runtimeType == other.runtimeType &&
          turnOn == other.turnOn;

  @override
  int get hashCode => turnOn.hashCode;

  @override
  String toString() => 'LampIntent(turnOn: $turnOn)';
}

/// Intent to turn the smart home power plug on or off.
final class PlugIntent extends VoiceIntent {
  final bool turnOn;

  const PlugIntent({required this.turnOn});

  @override
  String get displayLabel => turnOn ? 'plug turning on' : 'plug turning off';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlugIntent &&
          runtimeType == other.runtimeType &&
          turnOn == other.turnOn;

  @override
  int get hashCode => turnOn.hashCode;

  @override
  String toString() => 'PlugIntent(turnOn: $turnOn)';
}

/// Intent to set the smart home temperature threshold in degrees Celsius.
final class TemperatureThresholdIntent extends VoiceIntent {
  final int celsius;

  const TemperatureThresholdIntent({required this.celsius});

  @override
  String get displayLabel => 'setting temp threshold to $celsius°C';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TemperatureThresholdIntent &&
          runtimeType == other.runtimeType &&
          celsius == other.celsius;

  @override
  int get hashCode => celsius.hashCode;

  @override
  String toString() => 'TemperatureThresholdIntent(celsius: $celsius)';
}

/// Returned when a parsed temperature threshold is outside [15°C, 50°C].
final class OutOfRange extends VoiceParseResult {
  final String message;

  const OutOfRange([
    this.message = 'Temperature must be between 15°C and 50°C',
  ]);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OutOfRange &&
          runtimeType == other.runtimeType &&
          message == other.message;

  @override
  int get hashCode => message.hashCode;

  @override
  String toString() => 'OutOfRange($message)';
}

/// Returned when a transcript does not match any supported command or is ambiguous.
final class Unrecognized extends VoiceParseResult {
  const Unrecognized();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Unrecognized;

  @override
  int get hashCode => (Unrecognized).hashCode;

  @override
  String toString() => 'Unrecognized()';
}

/// Pure, stateless parser that converts transcribed English voice commands
/// into typed [VoiceParseResult] values.
class VoiceIntentParser {
  const VoiceIntentParser();

  static final RegExp _lampPattern = RegExp(r'\b(?:lamp|light)\b');
  static final RegExp _plugPattern = RegExp(r'\b(?:plug|socket|outlet)\b');
  static final RegExp _tempPattern = RegExp(
    r'\b(?:temp|temperature|threshold)\b',
  );
  static final RegExp _onActionPattern = RegExp(
    r'\b(?:open|turn\s+on|switch\s+on)\b',
  );
  static final RegExp _offActionPattern = RegExp(
    r'\b(?:close|turn\s+off|switch\s+off)\b',
  );
  static final RegExp _onWordPattern = RegExp(r'\bon\b');
  static final RegExp _offWordPattern = RegExp(r'\boff\b');
  static final RegExp _decimalPattern = RegExp(r'\d+\.\d+');
  static final RegExp _nonCelsiusPattern = RegExp(
    r'(?:\bfahrenheit\b|°\s*f\b|\bdegrees?\s*f\b|\b\d+\s*f\b)',
  );
  static final RegExp _integerPattern = RegExp(r'-?\d+');

  /// Parses [transcript] into a [VoiceIntent], [OutOfRange], or [Unrecognized].
  VoiceParseResult parse(String transcript) {
    final lowered = transcript.toLowerCase();
    if (_decimalPattern.hasMatch(lowered) ||
        _nonCelsiusPattern.hasMatch(lowered)) {
      return const Unrecognized();
    }

    final normalized = _normalize(lowered);
    if (normalized.isEmpty) {
      return const Unrecognized();
    }

    final hasLamp = _lampPattern.hasMatch(normalized);
    final hasPlug = _plugPattern.hasMatch(normalized);
    final hasTemp = _tempPattern.hasMatch(normalized);

    final matchedTargets = (hasLamp ? 1 : 0) + (hasPlug ? 1 : 0) + (hasTemp ? 1 : 0);
    if (matchedTargets != 1) {
      return const Unrecognized();
    }

    if (hasTemp) {
      return _parseTemperature(normalized);
    }

    final hasOn = _onActionPattern.hasMatch(normalized);
    final hasOff = _offActionPattern.hasMatch(normalized);
    final hasConflictingPolarity =
        (hasOn && _offWordPattern.hasMatch(normalized)) ||
        (hasOff && _onWordPattern.hasMatch(normalized));

    if (hasOn != hasOff && !hasConflictingPolarity) {
      return hasLamp ? LampIntent(turnOn: hasOn) : PlugIntent(turnOn: hasOn);
    }

    return const Unrecognized();
  }

  VoiceParseResult _parseTemperature(String normalized) {
    final matches = _integerPattern.allMatches(normalized).toList();
    if (matches.length != 1) {
      return const Unrecognized();
    }
    final value = int.tryParse(matches.first.group(0)!);
    if (value == null) {
      return const Unrecognized();
    }
    if (!ProtocolCommands.isValidLimit(value)) {
      return const OutOfRange();
    }
    return TemperatureThresholdIntent(celsius: value);
  }

  String _normalize(String lowered) {
    return lowered
        .replaceAll(RegExp(r'-(?!\d)'), ' ')
        .replaceAll(RegExp(r'[^\w\s-]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}
