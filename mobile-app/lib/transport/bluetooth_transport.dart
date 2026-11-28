import 'dart:async';

/// Abstract transport contract for serial communication between the mobile app
/// and the TM4C123GH6PM (Tiva C) via Bluetooth Classic (HC-05 RFCOMM).
///
/// Decouples the protocol parser and presentation layers from native Bluetooth hardware,
/// enabling unit testing and running on emulators via [MockBluetoothTransport].
abstract class BluetoothTransport {
  /// Connects to the Bluetooth device identified by [address] (e.g. "00:14:03:05:5A:B1").
  Future<void> connect(String address);

  /// Disconnects any active connection and releases associated resources.
  Future<void> disconnect();

  /// Stream of sanitized, newline-delimited inbound lines received from the device.
  /// Each line has trailing carriage returns ('\r') stripped.
  Stream<String> get incomingLines;

  /// Sends a command or telemetry [line] to the connected device.
  /// If the line does not terminate with '\n', the transport implementation ensures
  /// proper framing before transmission.
  Future<void> send(String line);

  /// Returns true if a connection is currently established and active.
  bool get isConnected;
}
