/// Protocol constants and command formatting helpers for outbound communication
/// from the mobile app to the Tiva C microcontroller.
abstract final class ProtocolCommands {
  // Outbound ASCII commands
  static const String lampOn = 'LAMP:1';
  static const String lampOff = 'LAMP:0';
  static const String plugOn = 'PLUG:1';
  static const String plugOff = 'PLUG:0';
  static const String securityOn = 'SEC:1';
  static const String securityOff = 'SEC:0';
  static const String buzzerOn = 'BUZZER:1';
  static const String buzzerOff = 'BUZZER:0';
  static const String motionSensorOn = 'MOTION:1';
  static const String motionSensorOff = 'MOTION:0';
  static const String motorOpen = 'MOTOR:OPEN';
  static const String motorClose = 'MOTOR:CLOSE';
  static const String motorStop = 'MOTOR:STOP';
  static const String statusQuery = 'STATUS?';

  // Temperature threshold limits (°C)
  static const int minLimit = 15;
  static const int maxLimit = 50;
  static const int defaultLimit = 30;

  /// Builds a command string to actuate the 220V lamp relay.
  static String setLamp(bool on) => on ? lampOn : lampOff;

  /// Builds a command string to actuate the power plug relay.
  static String setPlug(bool on) => on ? plugOn : plugOff;

  /// Builds a command string to arm or disarm Security Mode.
  static String setSecurityMode(bool enabled) =>
      enabled ? securityOn : securityOff;

  /// Builds a command string to activate or silence the hardware buzzer.
  static String setBuzzer(bool active) => active ? buzzerOn : buzzerOff;

  /// Builds a command to enable or disable motion-triggered lamp control.
  static String setMotionSensorEnabled(bool enabled) =>
      enabled ? motionSensorOn : motionSensorOff;

  /// Builds a command string to set the temperature alert limit in degrees Celsius.
  static String setLimit(int limit) => 'LIMIT:$limit';

  /// Builds a command string to move the window servo to [percent] (0-100).
  static String setMotorPercent(int percent) =>
      'MOTOR:${percent.clamp(0, 100)}';

  /// Validates whether the specified temperature [limit] is within acceptable bounds [15, 50].
  static bool isValidLimit(int limit) => limit >= minLimit && limit <= maxLimit;

  /// Formats an outbound command for wire transmission by ensuring a trailing newline (`\n`).
  static String formatForWire(String command) {
    return command.endsWith('\n') ? command : '$command\n';
  }

  /// Checks if a command string is one of the recognized control commands.
  static bool isRecognizedCommand(String command) {
    if (command == lampOn ||
        command == lampOff ||
        command == plugOn ||
        command == plugOff ||
        command == securityOn ||
        command == securityOff ||
        command == buzzerOn ||
        command == buzzerOff ||
        command == motionSensorOn ||
        command == motionSensorOff ||
        command == motorOpen ||
        command == motorClose ||
        command == motorStop ||
        command == statusQuery) {
      return true;
    }
    if (RegExp(r'^LIMIT:([0-9]+)$').hasMatch(command)) {
      return true;
    }
    return RegExp(r'^MOTOR:([0-9]+)$').hasMatch(command);
  }
}
