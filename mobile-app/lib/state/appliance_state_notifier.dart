import 'dart:async';

import 'package:flutter/foundation.dart';

import '../protocol/commands.dart';
import '../protocol/events.dart';
import '../protocol/protocol_parser.dart';
import '../storage/door_log_repository.dart';
import '../transport/bluetooth_transport.dart';
import 'appliance_state.dart';
import 'connection_state.dart';

/// Central reactive state controller coordinating Bluetooth lifecycle,
/// inbound telemetry processing, and a serialized FIFO command queue with
/// pessimistic in-flight state tracking and automatic timeout rollbacks.
class ApplianceStateNotifier extends ChangeNotifier {
  final BluetoothTransport _transport;
  final ProtocolParser _parser;
  final DoorLogRepository? _doorLogRepository;
  final Duration _commandTimeout;
  final Duration _syncTimeout;

  StreamSubscription<String>? _transportSubscription;
  Timer? _commandTimeoutTimer;
  Timer? _syncTimeoutTimer;
  Completer<void>? _syncCompleter;
  bool _disposed = false;

  ApplianceState _state = const ApplianceState.initial();

  final List<_QueuedCommand> _commandQueue = [];
  _QueuedCommand? _activeCommand;

  final Set<Type> _receivedSnapshotFields = {};
  final StreamController<DoorStateChanged> _doorEventController =
      StreamController<DoorStateChanged>.broadcast();
  final StreamController<bool> _alarmEdgeController =
      StreamController<bool>.broadcast();
  final StreamController<bool> _securityBreachEdgeController =
      StreamController<bool>.broadcast();

  static const Set<Type> _snapshotFieldTypes = {
    LampStateChanged,
    PlugStateChanged,
    DoorStateChanged,
    TemperatureReading,
    LimitUpdated,
    AlarmStateChanged,
  };

  ApplianceStateNotifier({
    required this._transport,
    this._parser = const ProtocolParser(),
    this._doorLogRepository,
    this._commandTimeout = const Duration(milliseconds: 2000),
    this._syncTimeout = const Duration(milliseconds: 2000),
  }) {
    _transportSubscription = _transport.incomingLines.listen(
      _handleIncomingLine,
      onError: (Object error) =>
          _handleTransportFailure('Transport error: $error'),
      onDone: _handleTransportDone,
    );
  }

  /// Current immutable domain state.
  ApplianceState get state => _state;

  /// Broadcast stream of door contact state transitions.
  Stream<DoorStateChanged> get doorTransitions => _doorEventController.stream;

  /// Broadcast stream fired when the overtemperature alarm transitions from 0 to 1.
  Stream<bool> get alarmEdgeStream => _alarmEdgeController.stream;

  /// Broadcast stream fired once on each rising-edge (false -> true) door breach transition.
  Stream<bool> get securityBreachEdgeStream =>
      _securityBreachEdgeController.stream;

  /// Number of commands currently waiting in the FIFO queue plus active command.
  int get queueLength =>
      _commandQueue.length + (_activeCommand != null ? 1 : 0);

  /// Whether an outbound command is currently awaiting confirmation.
  bool get isCommandActive => _activeCommand != null;

  /// Connects to the Tiva C Bluetooth HC-05 module at [address].
  ///
  /// Transitions lifecycle: `disconnected` -> `connecting` -> `syncing` -> `connected`.
  Future<void> connect(String address) async {
    _updateState(
      _state.copyWith(
        connectionStatus: ConnectionStatus.connecting,
        clearError: true,
      ),
    );

    try {
      await _transport.connect(address);
      _updateState(
        _state.copyWith(
          connectionStatus: ConnectionStatus.syncing,
          clearError: true,
        ),
      );
      _syncCompleter = Completer<void>();
      await _startSync();
      await _syncCompleter?.future;
    } catch (e) {
      _updateState(
        _state.copyWith(
          connectionStatus: ConnectionStatus.disconnected,
          errorMessage: 'Failed to connect: $e',
        ),
      );
    } finally {
      _syncCompleter = null;
    }
  }

  /// Disconnects from the Bluetooth module, aborts all pending commands,
  /// resets in-flight flags, and transitions state to `disconnected`.
  Future<void> disconnect() async {
    _syncTimeoutTimer?.cancel();
    _syncTimeoutTimer = null;
    _commandTimeoutTimer?.cancel();
    _commandTimeoutTimer = null;

    if (_syncCompleter != null && !_syncCompleter!.isCompleted) {
      _syncCompleter!.complete();
    }

    _abortQueue('Disconnected from device.');

    try {
      await _transport.disconnect();
    } finally {
      _updateState(
        _state.copyWith(
          connectionStatus: ConnectionStatus.disconnected,
          isLampInFlight: false,
          isPlugInFlight: false,
          isLimitInFlight: false,
          isSecurityModeInFlight: false,
          isBuzzerInFlight: false,
          isMotionSensorInFlight: false,
        ),
      );
    }
  }

  /// Toggles the 220V lamp relay via pessimistic execution.
  ///
  /// Returns a Future completing to `true` on confirmed ACK, or `false` on timeout/failure.
  Future<bool> setLamp(bool turnOn) {
    if (!_state.connectionStatus.isConnected) {
      _setError('Cannot send command: not connected.');
      return Future.value(false);
    }
    final cmd = _LampCommand(turnOn);
    return _enqueue(cmd);
  }

  /// Toggles the high-current power plug relay via pessimistic execution.
  ///
  /// Returns a Future completing to `true` on confirmed ACK, or `false` on timeout/failure.
  Future<bool> setPlug(bool turnOn) {
    if (!_state.connectionStatus.isConnected) {
      _setError('Cannot send command: not connected.');
      return Future.value(false);
    }
    final cmd = _PlugCommand(turnOn);
    return _enqueue(cmd);
  }

  /// Sets the overtemperature alert threshold limit in degrees Celsius.
  ///
  /// Validates bounds [15, 50]. Returns a Future completing to `true` on confirmed ACK,
  /// or `false` on invalid limit or timeout/failure.
  Future<bool> setLimit(int limit) {
    if (!_state.connectionStatus.isConnected) {
      _setError('Cannot send command: not connected.');
      return Future.value(false);
    }
    if (!ProtocolCommands.isValidLimit(limit)) {
      _setError(
        'Limit $limit°C is outside valid range (${ProtocolCommands.minLimit}-${ProtocolCommands.maxLimit}°C)',
      );
      return Future.value(false);
    }
    final cmd = _LimitCommand(limit);
    return _enqueue(cmd);
  }

  /// Arms or disarms Security Mode via pessimistic execution (`SEC:1` / `SEC:0`).
  ///
  /// Returns a Future completing to `true` on confirmed ACK, or `false` on timeout/failure.
  Future<bool> setSecurityMode(bool enable) {
    if (!_state.connectionStatus.isConnected) {
      _setError('Cannot send command: not connected.');
      return Future.value(false);
    }
    final cmd = _SecurityModeCommand(enable);
    return _enqueue(cmd);
  }

  /// Silences the hardware buzzer (`BUZZER:0`) and clears any active breach banner
  /// without disarming Security Mode.
  ///
  /// Returns a Future completing to `true` on confirmed ACK, or `false` on timeout/failure.
  Future<bool> silenceBuzzer() {
    if (!_state.connectionStatus.isConnected) {
      _setError('Cannot send command: not connected.');
      return Future.value(false);
    }
    final cmd = _BuzzerCommand(false);
    return _enqueue(cmd);
  }

  /// Enables or disables motion-triggered lamp control on the board.
  Future<bool> setMotionSensorEnabled(bool enabled) {
    if (!_state.connectionStatus.isConnected) {
      _setError('Cannot send command: not connected.');
      return Future.value(false);
    }
    return _enqueue(_MotionSensorCommand(enabled));
  }

  /// Commands the window servo motor to open fully (100%).
  Future<bool> openMotor() => _sendMotorCommand(ProtocolCommands.motorOpen);

  /// Commands the window servo motor to close fully (0%).
  Future<bool> closeMotor() => _sendMotorCommand(ProtocolCommands.motorClose);

  /// Commands the window servo motor to stop at its current position.
  Future<bool> stopMotor() => _sendMotorCommand(ProtocolCommands.motorStop);

  /// Commands the window servo motor to move to [percent] (0-100).
  Future<bool> setMotorPercent(int percent) =>
      _sendMotorCommand(ProtocolCommands.setMotorPercent(percent));

  Future<bool> _sendMotorCommand(String wireCommand) {
    if (!_state.connectionStatus.isConnected) {
      _setError('Cannot send command: not connected.');
      return Future.value(false);
    }
    return _enqueue(_MotorCommand(wireCommand));
  }

  /// Turns off any active (or effectively pending-on) Lamp and Plug relays
  /// sequentially via the serialized FIFO command queue.
  ///
  /// Skips relays already effectively off, returns `true` immediately when
  /// connected and both relays are already off, locks targeted relays upfront,
  /// and preserves any failure message across the multi-command sequence.
  Future<bool> closeAll() async {
    if (!_state.connectionStatus.isConnected) {
      _setError('Cannot send command: not connected.');
      return false;
    }

    var effectiveLampOn = _state.isLampOn;
    var effectivePlugOn = _state.isPlugOn;

    void applyPendingRelay(_QueuedCommand cmd) {
      if (cmd is _LampCommand) {
        effectiveLampOn = cmd.turnOn;
      } else if (cmd is _PlugCommand) {
        effectivePlugOn = cmd.turnOn;
      }
    }

    if (_activeCommand != null) {
      applyPendingRelay(_activeCommand!);
    }
    for (final queued in _commandQueue) {
      applyPendingRelay(queued);
    }

    if (!effectiveLampOn && !effectivePlugOn) {
      clearErrorMessage();
      return true;
    }

    final commands = <_QueuedCommand>[
      if (effectiveLampOn) _LampCommand(false, clearErrorOnStart: false),
      if (effectivePlugOn) _PlugCommand(false, clearErrorOnStart: false),
    ];

    // Lock all targeted relays upfront so users cannot tap a queued relay card
    // mid-sequence, and clear stale errors before starting the sequence.
    _updateState(
      _state.copyWith(
        isLampInFlight: effectiveLampOn ? true : _state.isLampInFlight,
        isPlugInFlight: effectivePlugOn ? true : _state.isPlugInFlight,
        clearError: true,
      ),
    );

    final futures = _enqueueAll(commands);
    final results = await Future.wait(futures);
    final allSucceeded = results.every((ok) => ok);

    if (!allSucceeded) {
      final failures = <String>{
        for (final cmd in commands)
          if (cmd.failureReason != null) cmd.failureReason!,
      };
      if (failures.isNotEmpty) {
        _setError(failures.join('; '));
      }
    }

    return allSucceeded;
  }

  /// Enqueues a manual state synchronization request (`STATUS?`).
  Future<bool> syncStatus() {
    if (!_state.connectionStatus.isConnected) {
      _setError('Cannot send command: not connected.');
      return Future.value(false);
    }
    final cmd = _SyncCommand();
    return _enqueue(cmd);
  }

  /// Clears the active alarm edge trigger flag.
  void clearAlarmEdge() {
    if (_state.alarmEdgeTriggered) {
      _updateState(_state.copyWith(alarmEdgeTriggered: false));
    }
  }

  /// Clears the current user-facing error message.
  void clearErrorMessage() {
    if (_state.errorMessage != null) {
      _updateState(_state.copyWith(clearError: true));
    }
  }

  // --- Internal Queue & Synchronization Logic ---

  Future<bool> _enqueue(_QueuedCommand cmd) {
    _commandQueue.add(cmd);
    _processNextCommand();
    return cmd.completer.future;
  }

  List<Future<bool>> _enqueueAll(List<_QueuedCommand> cmds) {
    _commandQueue.addAll(cmds);
    final futures = cmds.map((c) => c.completer.future).toList(growable: false);
    _processNextCommand();
    return futures;
  }

  Future<void> _processNextCommand() async {
    if (_disposed) return;
    if (_activeCommand != null) return;
    if (_commandQueue.isEmpty) return;

    if (!_state.connectionStatus.isConnected) {
      _abortQueue('Disconnected while command pending.');
      return;
    }

    final cmd = _commandQueue.removeAt(0);
    _activeCommand = cmd;
    cmd.applyInFlight(this);

    if (cmd is _SyncCommand) {
      _updateState(_state.copyWith(connectionStatus: ConnectionStatus.syncing));
      await _startSync();
      return;
    }

    try {
      final wire = ProtocolCommands.formatForWire(cmd.wireCommand);
      await _transport.send(wire);

      if (!_disposed && _activeCommand == cmd) {
        _commandTimeoutTimer?.cancel();
        _commandTimeoutTimer = Timer(_commandTimeout, () {
          _handleCommandTimeout(cmd);
        });
      }
    } catch (e) {
      _handleCommandFailure(cmd, 'Failed to send command: $e');
    }
  }

  Future<void> _startSync() async {
    _receivedSnapshotFields.clear();
    _syncTimeoutTimer?.cancel();
    _syncTimeoutTimer = Timer(_syncTimeout, () {
      _completeSync(timedOut: true);
    });

    try {
      final wire = ProtocolCommands.formatForWire(ProtocolCommands.statusQuery);
      await _transport.send(wire);
    } catch (e) {
      _syncTimeoutTimer?.cancel();
      _syncTimeoutTimer = null;
      _updateState(
        _state.copyWith(
          connectionStatus: ConnectionStatus.disconnected,
          errorMessage: 'Failed to send STATUS?: $e',
        ),
      );
    }
  }

  void _completeSync({bool timedOut = false}) {
    _syncTimeoutTimer?.cancel();
    _syncTimeoutTimer = null;

    final shouldRaiseBreach =
        _state.isSecurityModeEnabled && _state.isBuzzerActive;
    if (_state.connectionStatus == ConnectionStatus.syncing ||
        shouldRaiseBreach) {
      _updateState(
        _state.copyWith(
          connectionStatus: _state.connectionStatus == ConnectionStatus.syncing
              ? ConnectionStatus.connected
              : _state.connectionStatus,
          isSecurityBreachActive:
              shouldRaiseBreach ? true : _state.isSecurityBreachActive,
        ),
      );
    }

    if (_syncCompleter != null && !_syncCompleter!.isCompleted) {
      _syncCompleter!.complete();
    }

    if (_activeCommand is _SyncCommand) {
      final cmd = _activeCommand!;
      _commandTimeoutTimer?.cancel();
      _commandTimeoutTimer = null;
      _activeCommand = null;
      if (!cmd.completer.isCompleted) {
        cmd.completer.complete(true);
      }
      _processNextCommand();
    }
  }

  void _handleIncomingLine(String line) {
    final event = _parser.parseLine(line);
    _handleEvent(event);
  }

  void _handleEvent(ApplianceEvent event) {
    if (_state.connectionStatus == ConnectionStatus.syncing) {
      _receivedSnapshotFields.add(event.runtimeType);
    }

    if (event is TemperatureReading) {
      _applyAlarmState(
        event.temperature > _state.temperatureLimit,
        temperature: event.temperature,
      );
    } else if (event is DoorStateChanged) {
      _doorEventController.add(event);
      _doorLogRepository?.recordTransition(event.state);
      final previousDoorState = _state.doorState;
      final isDoorOpenTransition =
          event.state == DoorState.open && previousDoorState != DoorState.open;
      final triggerBreach =
          _state.connectionStatus == ConnectionStatus.connected &&
          isDoorOpenTransition &&
          _state.isSecurityModeEnabled;
      _updateState(
        _state.copyWith(
          doorState: event.state,
          isSecurityBreachActive: triggerBreach
              ? true
              : _state.isSecurityBreachActive,
        ),
      );
    } else if (event is AlarmStateChanged) {
      _applyAlarmState(event.isAlarmActive);
    } else if (event is CommandAck) {
      _handleCommandAck(event);
    } else if (event is LampStateChanged) {
      if (!_state.isLampInFlight) {
        _updateState(_state.copyWith(isLampOn: event.isOn));
      }
    } else if (event is MotionSensorStateChanged) {
      if (!_state.isMotionSensorInFlight) {
        _updateState(_state.copyWith(isMotionSensorEnabled: event.isEnabled));
      }
    } else if (event is PlugStateChanged) {
      if (!_state.isPlugInFlight) {
        _updateState(_state.copyWith(isPlugOn: event.isOn));
      }
    } else if (event is LimitUpdated) {
      if (!_state.isLimitInFlight) {
        _updateState(_state.copyWith(temperatureLimit: event.limit));
      }
    } else if (event is SecurityModeStateChanged) {
      if (!_state.isSecurityModeInFlight) {
        final isDisarming = !event.isEnabled;
        final shouldRaiseBreach =
            _state.connectionStatus == ConnectionStatus.connected &&
            event.isEnabled &&
            _state.isBuzzerActive;
        _updateState(
          _state.copyWith(
            isSecurityModeEnabled: event.isEnabled,
            isBuzzerActive: (isDisarming && !_state.isBuzzerInFlight)
                ? false
                : _state.isBuzzerActive,
            isSecurityBreachActive: isDisarming
                ? false
                : (shouldRaiseBreach ? true : _state.isSecurityBreachActive),
          ),
        );
      }
    } else if (event is BuzzerStateChanged) {
      if (!_state.isBuzzerInFlight) {
        final shouldRaiseBreach =
            _state.connectionStatus == ConnectionStatus.connected &&
            event.isActive &&
            _state.isSecurityModeEnabled;
        _updateState(
          _state.copyWith(
            isBuzzerActive: event.isActive,
            isSecurityBreachActive: !event.isActive
                ? false
                : (shouldRaiseBreach ? true : _state.isSecurityBreachActive),
          ),
        );
      }
    } else if (event is MotorStateChanged) {
      _updateState(_state.copyWith(motorState: event.state));
    } else if (event is MotorPositionUpdated) {
      _updateState(_state.copyWith(motorPercent: event.percent));
    }

    // Check if snapshot hydration is complete
    if (_state.connectionStatus == ConnectionStatus.syncing) {
      if (_snapshotFieldTypes.every(_receivedSnapshotFields.contains)) {
        _completeSync();
      }
    }
  }

  void _handleCommandAck(CommandAck ack) {
    final active = _activeCommand;
    if (active != null && active.matchesAck(ack)) {
      _commandTimeoutTimer?.cancel();
      _commandTimeoutTimer = null;
      _activeCommand = null;

      active.applySuccess(this);
      if (!active.completer.isCompleted) {
        active.completer.complete(true);
      }

      _processNextCommand();
    }
  }

  void _handleCommandTimeout(_QueuedCommand cmd) {
    if (_activeCommand == cmd) {
      _commandTimeoutTimer?.cancel();
      _commandTimeoutTimer = null;
      _activeCommand = null;

      final reason = 'Command timed out: ${cmd.wireCommand}';
      cmd.failureReason = reason;
      cmd.applyRollback(this);
      _setError(reason);
      if (!cmd.completer.isCompleted) {
        cmd.completer.complete(false);
      }

      _processNextCommand();
    }
  }

  void _handleCommandFailure(_QueuedCommand cmd, String reason) {
    if (_activeCommand == cmd) {
      _commandTimeoutTimer?.cancel();
      _commandTimeoutTimer = null;
      _activeCommand = null;

      cmd.failureReason = reason;
      cmd.applyRollback(this);
      _setError(reason);
      if (!cmd.completer.isCompleted) {
        cmd.completer.complete(false);
      }

      _processNextCommand();
    }
  }

  void _abortQueue(String reason) {
    _commandTimeoutTimer?.cancel();
    _commandTimeoutTimer = null;

    var abortedAny = false;

    if (_activeCommand != null) {
      abortedAny = true;
      final active = _activeCommand!;
      _activeCommand = null;
      active.failureReason = reason;
      active.applyRollback(this);
      if (!active.completer.isCompleted) {
        active.completer.complete(false);
      }
    }

    while (_commandQueue.isNotEmpty) {
      abortedAny = true;
      final queued = _commandQueue.removeAt(0);
      queued.failureReason = reason;
      queued.applyRollback(this);
      if (!queued.completer.isCompleted) {
        queued.completer.complete(false);
      }
    }

    if (abortedAny) {
      _setError(reason);
    }
  }

  void _handleTransportFailure(String message) {
    if (_syncCompleter != null && !_syncCompleter!.isCompleted) {
      _syncCompleter!.complete();
    }
    _abortQueue(message);
    _updateState(
      _state.copyWith(
        connectionStatus: ConnectionStatus.disconnected,
        errorMessage: message,
        isLampInFlight: false,
        isPlugInFlight: false,
        isLimitInFlight: false,
        isSecurityModeInFlight: false,
        isBuzzerInFlight: false,
        isMotionSensorInFlight: false,
      ),
    );
  }

  void _handleTransportDone() {
    if (_syncCompleter != null && !_syncCompleter!.isCompleted) {
      _syncCompleter!.complete();
    }
    if (_state.connectionStatus != ConnectionStatus.disconnected) {
      _abortQueue('Transport closed');
      _updateState(
        _state.copyWith(
          connectionStatus: ConnectionStatus.disconnected,
          isLampInFlight: false,
          isPlugInFlight: false,
          isLimitInFlight: false,
          isSecurityModeInFlight: false,
          isBuzzerInFlight: false,
          isMotionSensorInFlight: false,
        ),
      );
    }
  }

  void _setError(String message) {
    _updateState(_state.copyWith(errorMessage: message));
  }

  void _applyAlarmState(
    bool isAlarm, {
    double? temperature,
  }) {
    final wasAlarm = _state.isAlarmActive;
    final isEdge = !wasAlarm && isAlarm;
    if (isEdge) {
      _alarmEdgeController.add(true);
    }
    _updateState(
      _state.copyWith(
        temperature: temperature,
        isAlarmActive: isAlarm,
        alarmEdgeTriggered: isEdge
            ? true
            : (isAlarm ? _state.alarmEdgeTriggered : false),
      ),
    );
  }

  void _updateState(ApplianceState newState) {
    final wasBreach = _state.isSecurityBreachActive;
    final isBreach = newState.isSecurityBreachActive;
    if (_state != newState) {
      _state = newState;
      notifyListeners();
      if (!wasBreach && isBreach && !_securityBreachEdgeController.isClosed) {
        _securityBreachEdgeController.add(true);
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    if (_syncCompleter != null && !_syncCompleter!.isCompleted) {
      _syncCompleter!.complete();
    }
    _transportSubscription?.cancel();
    _commandTimeoutTimer?.cancel();
    _syncTimeoutTimer?.cancel();
    _doorEventController.close();
    _alarmEdgeController.close();
    _securityBreachEdgeController.close();
    super.dispose();
  }
}

// --- Outbound Command Hierarchy ---

abstract class _QueuedCommand {
  final Completer<bool> completer = Completer<bool>();
  final bool clearErrorOnStart;
  String? failureReason;

  _QueuedCommand({this.clearErrorOnStart = true});

  String get wireCommand;
  bool matchesAck(CommandAck ack);
  void applyInFlight(ApplianceStateNotifier notifier);
  void applySuccess(ApplianceStateNotifier notifier);
  void applyRollback(ApplianceStateNotifier notifier);
}

class _LampCommand extends _QueuedCommand {
  final bool turnOn;
  _LampCommand(this.turnOn, {super.clearErrorOnStart});

  @override
  String get wireCommand => ProtocolCommands.setLamp(turnOn);

  @override
  bool matchesAck(CommandAck ack) =>
      ack.isLamp && ack.targetRelayState == turnOn;

  @override
  void applyInFlight(ApplianceStateNotifier notifier) {
    notifier._updateState(
      notifier.state.copyWith(
        isLampInFlight: true,
        clearError: clearErrorOnStart,
      ),
    );
  }

  @override
  void applySuccess(ApplianceStateNotifier notifier) {
    notifier._updateState(
      notifier.state.copyWith(isLampOn: turnOn, isLampInFlight: false),
    );
  }

  @override
  void applyRollback(ApplianceStateNotifier notifier) {
    notifier._updateState(notifier.state.copyWith(isLampInFlight: false));
  }
}

class _PlugCommand extends _QueuedCommand {
  final bool turnOn;
  _PlugCommand(this.turnOn, {super.clearErrorOnStart});

  @override
  String get wireCommand => ProtocolCommands.setPlug(turnOn);

  @override
  bool matchesAck(CommandAck ack) =>
      ack.isPlug && ack.targetRelayState == turnOn;

  @override
  void applyInFlight(ApplianceStateNotifier notifier) {
    notifier._updateState(
      notifier.state.copyWith(
        isPlugInFlight: true,
        clearError: clearErrorOnStart,
      ),
    );
  }

  @override
  void applySuccess(ApplianceStateNotifier notifier) {
    notifier._updateState(
      notifier.state.copyWith(isPlugOn: turnOn, isPlugInFlight: false),
    );
  }

  @override
  void applyRollback(ApplianceStateNotifier notifier) {
    notifier._updateState(notifier.state.copyWith(isPlugInFlight: false));
  }
}

class _LimitCommand extends _QueuedCommand {
  final int limit;
  _LimitCommand(this.limit);

  @override
  String get wireCommand => ProtocolCommands.setLimit(limit);

  @override
  bool matchesAck(CommandAck ack) => ack.isLimit && ack.targetLimit == limit;

  @override
  void applyInFlight(ApplianceStateNotifier notifier) {
    notifier._updateState(
      notifier.state.copyWith(isLimitInFlight: true, clearError: true),
    );
  }

  @override
  void applySuccess(ApplianceStateNotifier notifier) {
    notifier._updateState(
      notifier.state.copyWith(temperatureLimit: limit, isLimitInFlight: false),
    );
  }

  @override
  void applyRollback(ApplianceStateNotifier notifier) {
    notifier._updateState(notifier.state.copyWith(isLimitInFlight: false));
  }
}

class _SecurityModeCommand extends _QueuedCommand {
  final bool enable;
  _SecurityModeCommand(this.enable);

  @override
  String get wireCommand => ProtocolCommands.setSecurityMode(enable);

  @override
  bool matchesAck(CommandAck ack) =>
      ack.isSecurityMode && ack.targetSecurityState == enable;

  @override
  void applyInFlight(ApplianceStateNotifier notifier) {
    notifier._updateState(
      notifier.state.copyWith(isSecurityModeInFlight: true, clearError: true),
    );
  }

  @override
  void applySuccess(ApplianceStateNotifier notifier) {
    if (enable) {
      final doorIsOpen = notifier.state.doorState == DoorState.open;
      final shouldBreach = doorIsOpen || notifier.state.isBuzzerActive;
      notifier._updateState(
        notifier.state.copyWith(
          isSecurityModeEnabled: true,
          isSecurityModeInFlight: false,
          isSecurityBreachActive:
              shouldBreach ? true : notifier.state.isSecurityBreachActive,
        ),
      );
      if (doorIsOpen && !notifier.state.isBuzzerActive) {
        notifier._enqueue(_BuzzerCommand(true));
      }
    } else {
      notifier._updateState(
        notifier.state.copyWith(
          isSecurityModeEnabled: false,
          isSecurityModeInFlight: false,
          isBuzzerActive: !notifier.state.isBuzzerInFlight
              ? false
              : notifier.state.isBuzzerActive,
          isSecurityBreachActive: false,
        ),
      );
    }
  }

  @override
  void applyRollback(ApplianceStateNotifier notifier) {
    notifier._updateState(
      notifier.state.copyWith(isSecurityModeInFlight: false),
    );
  }
}

class _BuzzerCommand extends _QueuedCommand {
  final bool activate;
  _BuzzerCommand(this.activate);

  @override
  String get wireCommand => ProtocolCommands.setBuzzer(activate);

  @override
  bool matchesAck(CommandAck ack) =>
      ack.isBuzzer && ack.targetBuzzerState == activate;

  @override
  void applyInFlight(ApplianceStateNotifier notifier) {
    notifier._updateState(
      notifier.state.copyWith(isBuzzerInFlight: true, clearError: true),
    );
  }

  @override
  void applySuccess(ApplianceStateNotifier notifier) {
    notifier._updateState(
      notifier.state.copyWith(
        isBuzzerActive: activate,
        isBuzzerInFlight: false,
        isSecurityBreachActive: activate
            ? (notifier.state.isSecurityModeEnabled
                  ? true
                  : notifier.state.isSecurityBreachActive)
            : false,
      ),
    );
  }

  @override
  void applyRollback(ApplianceStateNotifier notifier) {
    notifier._updateState(notifier.state.copyWith(isBuzzerInFlight: false));
  }
}

class _MotionSensorCommand extends _QueuedCommand {
  final bool enabled;

  _MotionSensorCommand(this.enabled);

  @override
  String get wireCommand => ProtocolCommands.setMotionSensorEnabled(enabled);

  @override
  bool matchesAck(CommandAck ack) =>
      ack.isMotionSensor && ack.targetMotionSensorState == enabled;

  @override
  void applyInFlight(ApplianceStateNotifier notifier) {
    notifier._updateState(
      notifier.state.copyWith(isMotionSensorInFlight: true, clearError: true),
    );
  }

  @override
  void applySuccess(ApplianceStateNotifier notifier) {
    notifier._updateState(
      notifier.state.copyWith(
        isMotionSensorEnabled: enabled,
        isMotionSensorInFlight: false,
      ),
    );
  }

  @override
  void applyRollback(ApplianceStateNotifier notifier) {
    notifier._updateState(
      notifier.state.copyWith(isMotionSensorInFlight: false),
    );
  }
}

class _MotorCommand extends _QueuedCommand {
  @override
  final String wireCommand;

  _MotorCommand(this.wireCommand);

  @override
  bool matchesAck(CommandAck ack) => ack.command == wireCommand;

  @override
  void applyInFlight(ApplianceStateNotifier notifier) {
    notifier._updateState(
      notifier.state.copyWith(isMotorInFlight: true, clearError: true),
    );
  }

  @override
  void applySuccess(ApplianceStateNotifier notifier) {
    notifier._updateState(notifier.state.copyWith(isMotorInFlight: false));
  }

  @override
  void applyRollback(ApplianceStateNotifier notifier) {
    notifier._updateState(notifier.state.copyWith(isMotorInFlight: false));
  }
}

class _SyncCommand extends _QueuedCommand {
  @override
  String get wireCommand => ProtocolCommands.statusQuery;

  @override
  bool matchesAck(CommandAck ack) => false;

  @override
  void applyInFlight(ApplianceStateNotifier notifier) {}

  @override
  void applySuccess(ApplianceStateNotifier notifier) {}

  @override
  void applyRollback(ApplianceStateNotifier notifier) {}
}
