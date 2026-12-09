import 'dart:async';
import 'bluetooth_transport.dart';

/// In-memory mock implementation of [BluetoothTransport] for unit testing
/// and Android emulator development without physical Bluetooth hardware.
class MockBluetoothTransport implements BluetoothTransport {
  final StreamController<String> _incomingController;
  final List<String> _sentLines = [];
  final List<String> _rawSentLines = [];

  bool _isConnected = false;
  bool _isEmitting = false;
  final List<String> _pendingEmissions = [];
  Timer? _periodicTimer;

  /// Whether outbound control commands automatically trigger corresponding ACKs.
  bool autoAck;

  /// Optional periodic telemetry interval for simulating LM35 TEMP updates.
  Duration? periodicTempInterval;

  /// Simulated failure on [connect] for testing connection error handling.
  bool shouldFailConnect;

  /// Simulated internal device state for auto-responses.
  double currentTemp;
  int currentLimit;
  bool lampState;
  bool plugState;
  String doorState;
  bool securityMode;
  bool buzzerState;
  bool motionSensorEnabled;
  bool get alarmState => currentTemp > currentLimit;

  MockBluetoothTransport({
    this.autoAck = false,
    this.periodicTempInterval,
    this.shouldFailConnect = false,
    this.currentTemp = 25.0,
    this.currentLimit = 30,
    this.lampState = false,
    this.plugState = false,
    this.doorState = 'CLOSED',
    this.securityMode = false,
    this.buzzerState = false,
    this.motionSensorEnabled = true,
  }) : _incomingController = StreamController<String>.broadcast(sync: true);

  @override
  bool get isConnected => _isConnected;

  @override
  Stream<String> get incomingLines => _incomingController.stream;

  /// List of trimmed command lines received via [send].
  List<String> get sentLines => List.unmodifiable(_sentLines);

  /// List of raw string inputs received via [send].
  List<String> get rawSentLines => List.unmodifiable(_rawSentLines);

  /// Last address passed to [connect].
  String? connectedAddress;

  @override
  Future<void> connect(String address) async {
    if (shouldFailConnect) {
      throw Exception('Mock connection failure to $address');
    }
    _isConnected = true;
    connectedAddress = address;

    if (periodicTempInterval != null) {
      _startPeriodicTemp();
    }
  }

  @override
  Future<void> disconnect() async {
    _isConnected = false;
    _periodicTimer?.cancel();
    _periodicTimer = null;
  }

  @override
  Future<void> send(String line) async {
    if (!_isConnected) {
      throw StateError('Cannot send data: MockBluetoothTransport is not connected.');
    }

    _rawSentLines.add(line);
    final trimmed = line.trim();
    _sentLines.add(trimmed);

    if (autoAck) {
      _handleAutoAck(trimmed);
    }
  }

  /// Manually injects a sanitized line into the [incomingLines] stream.
  ///
  /// Queues re-entrant emissions so chained auto-ACK commands (e.g. `closeAll`
  /// or `SEC:1` -> `BUZZER:1`) never fail on the synchronous broadcast stream.
  void emitIncomingLine(String line) {
    if (_incomingController.isClosed) return;
    final sanitized = line.replaceAll(RegExp(r'\r?\n$'), '');
    if (_isEmitting) {
      _pendingEmissions.add(sanitized);
      return;
    }

    _isEmitting = true;
    try {
      _deliverLine(sanitized);
      while (_pendingEmissions.isNotEmpty && !_incomingController.isClosed) {
        final next = _pendingEmissions.removeAt(0);
        _deliverLine(next);
      }
    } finally {
      _isEmitting = false;
    }
  }

  void _deliverLine(String sanitized) {
    final wasOpen = doorState == 'OPEN';
    if (sanitized == 'DOOR:OPEN') {
      doorState = 'OPEN';
    } else if (sanitized == 'DOOR:CLOSED') {
      doorState = 'CLOSED';
    }
    _incomingController.add(sanitized);
    if (sanitized == 'DOOR:OPEN' && !wasOpen && autoAck && securityMode) {
      buzzerState = true;
      _pendingEmissions.add('BUZZER:1');
    }
  }

  /// Manually injects multiple lines in order into the [incomingLines] stream.
  void emitIncomingLines(Iterable<String> lines) {
    for (final line in lines) {
      emitIncomingLine(line);
    }
  }

  /// Clears the history of sent commands.
  void clearSentLines() {
    _sentLines.clear();
    _rawSentLines.clear();
  }

  void _handleAutoAck(String command) {
    if (command == 'STATUS?') {
      emitIncomingLine('LAMP:${lampState ? 1 : 0}');
      emitIncomingLine('PLUG:${plugState ? 1 : 0}');
      emitIncomingLine('DOOR:$doorState');
      emitIncomingLine('TEMP:${currentTemp.toStringAsFixed(1)}');
      emitIncomingLine('LIMIT:$currentLimit');
      emitIncomingLine('ALARM:${alarmState ? 1 : 0}');
      emitIncomingLine('SEC:${securityMode ? 1 : 0}');
      emitIncomingLine('BUZZER:${buzzerState ? 1 : 0}');
      emitIncomingLine('MOTION:${motionSensorEnabled ? 1 : 0}');
      return;
    }

    if (command.startsWith('LAMP:')) {
      final stateStr = command.substring(5);
      lampState = stateStr == '1';
      emitIncomingLine('ACK:LAMP:$stateStr');
      return;
    }

    if (command.startsWith('PLUG:')) {
      final stateStr = command.substring(5);
      plugState = stateStr == '1';
      emitIncomingLine('ACK:PLUG:$stateStr');
      return;
    }

    if (command.startsWith('SEC:')) {
      final stateStr = command.substring(4);
      if (stateStr == '1' || stateStr == '0') {
        securityMode = stateStr == '1';
        if (!securityMode) {
          buzzerState = false;
        }
        emitIncomingLine('ACK:SEC:$stateStr');
        if (securityMode && doorState == 'OPEN') {
          buzzerState = true;
          emitIncomingLine('BUZZER:1');
        }
      }
      return;
    }

    if (command.startsWith('BUZZER:')) {
      final stateStr = command.substring(7);
      if (stateStr == '1' || stateStr == '0') {
        buzzerState = stateStr == '1';
        emitIncomingLine('ACK:BUZZER:$stateStr');
      }
      return;
    }

    if (command.startsWith('MOTION:')) {
      final stateStr = command.substring(7);
      if (stateStr == '1' || stateStr == '0') {
        motionSensorEnabled = stateStr == '1';
        emitIncomingLine('ACK:MOTION:$stateStr');
      }
      return;
    }

    if (command.startsWith('LIMIT:')) {
      final limitStr = command.substring(6);
      final parsed = int.tryParse(limitStr);
      if (parsed != null) {
        currentLimit = parsed;
      }
      emitIncomingLine('ACK:LIMIT:$limitStr');
      return;
    }
  }

  void _startPeriodicTemp() {
    _periodicTimer?.cancel();
    final interval = periodicTempInterval;
    if (interval == null) return;

    _periodicTimer = Timer.periodic(interval, (_) {
      if (_isConnected) {
        emitIncomingLine('TEMP:${currentTemp.toStringAsFixed(1)}');
      }
    });
  }

  /// Closes internal stream controllers and timers.
  Future<void> dispose() async {
    await disconnect();
    await _incomingController.close();
  }
}
