import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_classic_bluetooth/flutter_classic_bluetooth.dart';

import 'bluetooth_transport.dart';
import 'line_splitter_transformer.dart';

/// Production implementation of [BluetoothTransport] targeting Android RFCOMM SPP
/// via [flutter_classic_bluetooth].
///
/// Connects to the HC-05 Bluetooth module operating at 9600 baud,
/// converts inbound raw byte chunks into newline-split, carriage-return-stripped lines,
/// and ensures outbound commands terminate with '\n'.
class RfcommBluetoothTransport implements BluetoothTransport {
  final FlutterClassicBluetooth _bluetooth = FlutterClassicBluetooth();
  BtcConnection? _connection;
  StreamSubscription<String>? _inputSubscription;
  final StreamController<String> _linesController =
      StreamController<String>.broadcast();

  @override
  bool get isConnected => _connection?.isConnected ?? false;

  @override
  Stream<String> get incomingLines => _linesController.stream;

  @override
  Future<void> connect(String address) async {
    // If an existing connection is active, clean it up first
    if (isConnected) {
      await disconnect();
    }

    try {
      final connection = await _bluetooth.connect(address: address);
      _connection = connection;

      _inputSubscription = connection.input
          .cast<List<int>>()
          .transform<String>(const ByteLineSplitterTransformer())
          .listen(
            (line) {
              if (!_linesController.isClosed) {
                _linesController.add(line);
              }
            },
            onError: (error, stackTrace) {
              if (!_linesController.isClosed) {
                _linesController.addError(error, stackTrace);
              }
            },
            onDone: () {
              unawaited(disconnect());
            },
            cancelOnError: false,
          );
    } catch (e) {
      await disconnect();
      rethrow;
    }
  }

  @override
  Future<void> disconnect() async {
    await _inputSubscription?.cancel();
    _inputSubscription = null;

    final connection = _connection;
    _connection = null;
    if (connection != null) {
      try {
        await connection.finish();
      } finally {
        connection.dispose();
      }
    }
  }

  @override
  Future<void> send(String line) async {
    final connection = _connection;
    if (connection == null || !connection.isConnected) {
      throw StateError('Cannot send: Bluetooth RFCOMM is not connected.');
    }

    // Ensure strict newline termination per protocol specification
    final payload = line.endsWith('\n') ? line : '$line\n';
    final bytes = Uint8List.fromList(ascii.encode(payload));

    await connection.output.add(bytes);
  }

  /// Closes internal stream controllers and releases the RFCOMM link.
  Future<void> dispose() async {
    await disconnect();
    await _linesController.close();
  }
}
