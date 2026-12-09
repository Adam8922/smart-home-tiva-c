import 'package:flutter/foundation.dart';
import '../protocol/events.dart';
import 'connection_state.dart';

/// Immutable domain state representation of the home appliance controller.
@immutable
class ApplianceState {
  /// Latest ambient temperature in degrees Celsius reported by the LM35 sensor.
  final double? temperature;

  /// Current physical state of the magnetic reed door contact sensor.
  final DoorState? doorState;

  /// Whether the overtemperature alarm is currently active on the board.
  final bool isAlarmActive;

  /// One-shot edge trigger flag raised when the alarm transitions from inactive (0) to active (1).
  final bool alarmEdgeTriggered;

  /// Active overtemperature threshold limit in degrees Celsius (default 30).
  final int temperatureLimit;

  /// Verified physical state of the 220V lamp relay (PA2).
  final bool isLampOn;

  /// Whether an outbound lamp actuation command is currently in flight awaiting ACK.
  final bool isLampInFlight;

  /// Verified physical state of the high-current power plug relay (PA3).
  final bool isPlugOn;

  /// Whether an outbound power plug command is currently in flight awaiting ACK.
  final bool isPlugInFlight;

  /// Whether an outbound temperature limit update command is currently in flight awaiting ACK.
  final bool isLimitInFlight;

  /// Whether Security Mode is currently armed on the hardware controller.
  final bool isSecurityModeEnabled;

  /// Whether an outbound Security Mode command is currently in flight awaiting ACK.
  final bool isSecurityModeInFlight;

  /// Whether the hardware buzzer is currently active.
  final bool isBuzzerActive;

  /// Whether an outbound buzzer command is currently in flight awaiting ACK.
  final bool isBuzzerInFlight;

  /// Whether motion-triggered lamp control is enabled on the controller.
  final bool isMotionSensorEnabled;

  /// Whether a motion sensor control command is waiting for its ACK.
  final bool isMotionSensorInFlight;

  /// Whether a door-breach security alert is currently active.
  final bool isSecurityBreachActive;

  /// Current motion/position state of the window servo motor.
  final MotorState motorState;

  /// Last confirmed window servo position percentage (0-100).
  final int motorPercent;

  /// Whether an outbound motor command is currently in flight awaiting ACK.
  final bool isMotorInFlight;

  /// Current lifecycle status of the Bluetooth serial connection.
  final ConnectionStatus connectionStatus;

  /// Most recent user-facing error or timeout notification message.
  final String? errorMessage;

  const ApplianceState({
    this.temperature,
    this.doorState,
    this.isAlarmActive = false,
    this.alarmEdgeTriggered = false,
    this.temperatureLimit = 30,
    this.isLampOn = false,
    this.isLampInFlight = false,
    this.isPlugOn = false,
    this.isPlugInFlight = false,
    this.isLimitInFlight = false,
    this.isSecurityModeEnabled = false,
    this.isSecurityModeInFlight = false,
    this.isBuzzerActive = false,
    this.isBuzzerInFlight = false,
    this.isMotionSensorEnabled = true,
    this.isMotionSensorInFlight = false,
    this.isSecurityBreachActive = false,
    this.motorState = MotorState.closed,
    this.motorPercent = 0,
    this.isMotorInFlight = false,
    this.connectionStatus = ConnectionStatus.disconnected,
    this.errorMessage,
  });

  /// Initial disconnected state.
  const ApplianceState.initial()
      : temperature = null,
        doorState = null,
        isAlarmActive = false,
        alarmEdgeTriggered = false,
        temperatureLimit = 30,
        isLampOn = false,
        isLampInFlight = false,
        isPlugOn = false,
        isPlugInFlight = false,
        isLimitInFlight = false,
        isSecurityModeEnabled = false,
        isSecurityModeInFlight = false,
        isBuzzerActive = false,
        isBuzzerInFlight = false,
        isMotionSensorEnabled = true,
        isMotionSensorInFlight = false,
        isSecurityBreachActive = false,
        motorState = MotorState.closed,
        motorPercent = 0,
        isMotorInFlight = false,
        connectionStatus = ConnectionStatus.disconnected,
        errorMessage = null;

  /// Whether the app is connected and able to accept user commands.
  bool get canControl => connectionStatus == ConnectionStatus.connected;

  /// Whether any outbound command is currently awaiting confirmation.
  bool get isAnyInFlight =>
      isLampInFlight ||
      isPlugInFlight ||
      isLimitInFlight ||
      isSecurityModeInFlight ||
      isBuzzerInFlight ||
      isMotionSensorInFlight ||
      isMotorInFlight;

  /// Creates a copy of this state with the given fields replaced by new values.
  ///
  /// Pass [clearError] as true to explicitly reset [errorMessage] to null.
  ApplianceState copyWith({
    double? temperature,
    DoorState? doorState,
    bool? isAlarmActive,
    bool? alarmEdgeTriggered,
    int? temperatureLimit,
    bool? isLampOn,
    bool? isLampInFlight,
    bool? isPlugOn,
    bool? isPlugInFlight,
    bool? isLimitInFlight,
    bool? isSecurityModeEnabled,
    bool? isSecurityModeInFlight,
    bool? isBuzzerActive,
    bool? isBuzzerInFlight,
    bool? isMotionSensorEnabled,
    bool? isMotionSensorInFlight,
    bool? isSecurityBreachActive,
    MotorState? motorState,
    int? motorPercent,
    bool? isMotorInFlight,
    ConnectionStatus? connectionStatus,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ApplianceState(
      temperature: temperature ?? this.temperature,
      doorState: doorState ?? this.doorState,
      isAlarmActive: isAlarmActive ?? this.isAlarmActive,
      alarmEdgeTriggered: alarmEdgeTriggered ?? this.alarmEdgeTriggered,
      temperatureLimit: temperatureLimit ?? this.temperatureLimit,
      isLampOn: isLampOn ?? this.isLampOn,
      isLampInFlight: isLampInFlight ?? this.isLampInFlight,
      isPlugOn: isPlugOn ?? this.isPlugOn,
      isPlugInFlight: isPlugInFlight ?? this.isPlugInFlight,
      isLimitInFlight: isLimitInFlight ?? this.isLimitInFlight,
      isSecurityModeEnabled:
          isSecurityModeEnabled ?? this.isSecurityModeEnabled,
      isSecurityModeInFlight:
          isSecurityModeInFlight ?? this.isSecurityModeInFlight,
      isBuzzerActive: isBuzzerActive ?? this.isBuzzerActive,
      isBuzzerInFlight: isBuzzerInFlight ?? this.isBuzzerInFlight,
      isMotionSensorEnabled:
          isMotionSensorEnabled ?? this.isMotionSensorEnabled,
      isMotionSensorInFlight:
          isMotionSensorInFlight ?? this.isMotionSensorInFlight,
      isSecurityBreachActive:
          isSecurityBreachActive ?? this.isSecurityBreachActive,
      motorState: motorState ?? this.motorState,
      motorPercent: motorPercent ?? this.motorPercent,
      isMotorInFlight: isMotorInFlight ?? this.isMotorInFlight,
      connectionStatus: connectionStatus ?? this.connectionStatus,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ApplianceState &&
          runtimeType == other.runtimeType &&
          temperature == other.temperature &&
          doorState == other.doorState &&
          isAlarmActive == other.isAlarmActive &&
          alarmEdgeTriggered == other.alarmEdgeTriggered &&
          temperatureLimit == other.temperatureLimit &&
          isLampOn == other.isLampOn &&
          isLampInFlight == other.isLampInFlight &&
          isPlugOn == other.isPlugOn &&
          isPlugInFlight == other.isPlugInFlight &&
          isLimitInFlight == other.isLimitInFlight &&
          isSecurityModeEnabled == other.isSecurityModeEnabled &&
          isSecurityModeInFlight == other.isSecurityModeInFlight &&
          isBuzzerActive == other.isBuzzerActive &&
          isBuzzerInFlight == other.isBuzzerInFlight &&
          isMotionSensorEnabled == other.isMotionSensorEnabled &&
          isMotionSensorInFlight == other.isMotionSensorInFlight &&
          isSecurityBreachActive == other.isSecurityBreachActive &&
          motorState == other.motorState &&
          motorPercent == other.motorPercent &&
          isMotorInFlight == other.isMotorInFlight &&
          connectionStatus == other.connectionStatus &&
          errorMessage == other.errorMessage;

  @override
  int get hashCode => Object.hashAll([
        temperature,
        doorState,
        isAlarmActive,
        alarmEdgeTriggered,
        temperatureLimit,
        isLampOn,
        isLampInFlight,
        isPlugOn,
        isPlugInFlight,
        isLimitInFlight,
        isSecurityModeEnabled,
        isSecurityModeInFlight,
        isBuzzerActive,
        isBuzzerInFlight,
        isMotionSensorEnabled,
        isMotionSensorInFlight,
        isSecurityBreachActive,
        motorState,
        motorPercent,
        isMotorInFlight,
        connectionStatus,
        errorMessage,
      ]);

  @override
  String toString() =>
      'ApplianceState(temp: $temperature, door: $doorState, alarm: $isAlarmActive, limit: $temperatureLimit, lamp: $isLampOn (inFlight: $isLampInFlight), plug: $isPlugOn (inFlight: $isPlugInFlight), limitInFlight: $isLimitInFlight, sec: $isSecurityModeEnabled (inFlight: $isSecurityModeInFlight), buzzer: $isBuzzerActive (inFlight: $isBuzzerInFlight), motionSensor: $isMotionSensorEnabled (inFlight: $isMotionSensorInFlight), breach: $isSecurityBreachActive, motor: $motorState ($motorPercent%, inFlight: $isMotorInFlight), status: $connectionStatus, error: $errorMessage)';
}
