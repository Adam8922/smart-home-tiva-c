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

/// Action for the smart window servo motor.
enum WindowAction { open, close, stop }

/// Intent to open, close, or stop the smart window.
final class WindowIntent extends VoiceIntent {
  final WindowAction action;

  const WindowIntent({required this.action});

  @override
  String get displayLabel => switch (action) {
    WindowAction.open => 'window opening',
    WindowAction.close => 'window closing',
    WindowAction.stop => 'window stopping',
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WindowIntent &&
          runtimeType == other.runtimeType &&
          action == other.action;

  @override
  int get hashCode => action.hashCode;

  @override
  String toString() => 'WindowIntent(action: $action)';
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

/// Intent to enable or disable motion-triggered lamp control.
final class MotionSensorIntent extends VoiceIntent {
  final bool enable;

  const MotionSensorIntent({required this.enable});

  @override
  String get displayLabel =>
      enable ? 'enabling motion sensor' : 'disabling motion sensor';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MotionSensorIntent &&
          runtimeType == other.runtimeType &&
          enable == other.enable;

  @override
  int get hashCode => enable.hashCode;

  @override
  String toString() => 'MotionSensorIntent(enable: $enable)';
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

/// Intent to turn off all active smart home relays (lamp and plug).
final class CloseAllIntent extends VoiceIntent {
  const CloseAllIntent();

  @override
  String get displayLabel => 'closing all devices';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CloseAllIntent && runtimeType == other.runtimeType);

  @override
  int get hashCode => (CloseAllIntent).hashCode;

  @override
  String toString() => 'CloseAllIntent()';
}

/// Intent to enable (arm) or disable (disarm) smart home security mode.
final class SecurityModeIntent extends VoiceIntent {
  final bool enable;

  const SecurityModeIntent({required this.enable});

  @override
  String get displayLabel =>
      enable ? 'enabling security mode' : 'disabling security mode';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SecurityModeIntent &&
          runtimeType == other.runtimeType &&
          enable == other.enable;

  @override
  int get hashCode => enable.hashCode;

  @override
  String toString() => 'SecurityModeIntent(enable: $enable)';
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

  static final RegExp _lampPattern = RegExp(
    r'\b(?:lamps?|lights?|bulbs?|lighting)\b',
  );
  static final RegExp _plugPattern = RegExp(
    r'\b(?:plugs?|sockets?|outlets?)\b',
  );
  static final RegExp _tempPattern = RegExp(
    r'\b(?:temps?|temperatures?|thresholds?|thermostat|limit)\b',
  );
  static final RegExp _motionPattern = RegExp(
    r'\b(?:motion(?:\s+(?:sensors?|control|detection|automation))?|pir|movement\s+sensors?)\b',
  );
  static final RegExp _closeAllPattern = RegExp(
    r'\b(?:(?:close|turn\s+(?:off|of)|switch\s+(?:off|of)|shut\s+(?:off|of)|power\s+(?:off|of)|shut\s+down|disable|kill)\s+(?:all|everything)|(?:all|everything)\s+off|(?:all|everything)\s+of\s*$|(?:turn|switch|shut|power)\s+(?:all|everything)\s+(?:off|down))\b',
  );
  static final RegExp _securityPattern = RegExp(
    r'\b(?:security|alarm)(?:\s+mode)?\b',
  );
  static final RegExp _onActionPattern = RegExp(
    r'\b(?:on|open|turn\s+on|switch\s+on|power\s+on|put\s+on|flip\s+on|flick\s+on|activate|start)\b',
  );
  static final RegExp _offActionPattern = RegExp(
    r'\b(?:off|of|close|turn\s+(?:off|of)|switch\s+(?:off|of)|shut\s+(?:off|of)|shut\s+down|power\s+(?:off|of)|put\s+(?:off|of)|flip\s+(?:off|of)|flick\s+(?:off|of)|deactivate|stop|kill)\b',
  );
  static final RegExp _closeAllConflictingOnPattern = RegExp(
    r'\b(?:on|open|turn\s+on|switch\s+on|power\s+on|enable|arm|activate)\b',
  );
  static final RegExp _securityEnableOnlyPattern = RegExp(
    r'\b(?:enable|arm)\b',
  );
  static final RegExp _securityDisableOnlyPattern = RegExp(
    r'\b(?:disable|disarm)\b',
  );
  static final RegExp _onWordPattern = RegExp(r'\bon\b');
  static final RegExp _offWordPattern = RegExp(r'\b(?:off|of)\b');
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
    final hasMotion = _motionPattern.hasMatch(normalized);
    final hasCloseAll = _closeAllPattern.hasMatch(normalized);
    final hasSecurity = _securityPattern.hasMatch(normalized);
    final hasWindow = RegExp(r'\b(window|curtain)\b').hasMatch(normalized);

    final matchedTargets =
        (hasLamp ? 1 : 0) +
        (hasPlug ? 1 : 0) +
        (hasTemp ? 1 : 0) +
        (hasMotion ? 1 : 0) +
        (hasCloseAll ? 1 : 0) +
        (hasSecurity ? 1 : 0) +
        (hasWindow ? 1 : 0);
    if (matchedTargets != 1) {
      return const Unrecognized();
    }

    if (hasWindow) {
      if (RegExp(r'\bstop\b').hasMatch(normalized)) {
        return const WindowIntent(action: WindowAction.stop);
      }
      if (RegExp(r'\b(open|on)\b').hasMatch(normalized)) {
        return const WindowIntent(action: WindowAction.open);
      }
      if (RegExp(r'\b(close|shut|off|of)\b').hasMatch(normalized)) {
        return const WindowIntent(action: WindowAction.close);
      }
      return const Unrecognized();
    }

    if (hasCloseAll) {
      if (_closeAllConflictingOnPattern.hasMatch(normalized)) {
        return const Unrecognized();
      }
      return const CloseAllIntent();
    }

    if (hasSecurity) {
      final enable = _parseBinaryPolarity(
        normalized,
        includeSecurityVerbs: true,
      );
      return enable == null
          ? const Unrecognized()
          : SecurityModeIntent(enable: enable);
    }

    if (hasMotion) {
      final enable = _parseBinaryPolarity(
        normalized,
        includeSecurityVerbs: true,
      );
      return enable == null
          ? const Unrecognized()
          : MotionSensorIntent(enable: enable);
    }

    if (hasTemp) {
      return _parseTemperature(normalized);
    }

    final turnOn = _parseBinaryPolarity(normalized);
    if (turnOn != null) {
      return hasLamp ? LampIntent(turnOn: turnOn) : PlugIntent(turnOn: turnOn);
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

  bool? _parseBinaryPolarity(
    String normalized, {
    bool includeSecurityVerbs = false,
  }) {
    final hasOn =
        _onActionPattern.hasMatch(normalized) ||
        (includeSecurityVerbs &&
            _securityEnableOnlyPattern.hasMatch(normalized));
    final hasOff =
        _offActionPattern.hasMatch(normalized) ||
        (includeSecurityVerbs &&
            _securityDisableOnlyPattern.hasMatch(normalized));
    final hasConflictingPolarity =
        (hasOn && _offWordPattern.hasMatch(normalized)) ||
        (hasOff && _onWordPattern.hasMatch(normalized));

    if (hasOn != hasOff && !hasConflictingPolarity) {
      return hasOn;
    }
    return null;
  }

  String _normalize(String lowered) {
    return lowered
        .replaceAll(RegExp(r'-(?!\d)'), ' ')
        .replaceAll(RegExp(r'[^\w\s-]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}
