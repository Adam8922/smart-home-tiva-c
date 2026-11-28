/// Connection lifecycle states for the Bluetooth serial link to the Tiva C board.
enum ConnectionStatus {
  /// No active Bluetooth connection. Controls and inputs disabled.
  disconnected,

  /// In the process of opening an RFCOMM SPP socket.
  connecting,

  /// Socket opened; synchronizing initial hardware state via `STATUS?`.
  syncing,

  /// Actively connected and synchronized with physical hardware.
  connected;

  /// Returns true if the link is disconnected.
  bool get isDisconnected => this == ConnectionStatus.disconnected;

  /// Returns true if the transport is actively connecting.
  bool get isConnecting => this == ConnectionStatus.connecting;

  /// Returns true if the transport is connected and hydrating initial snapshot.
  bool get isSyncing => this == ConnectionStatus.syncing;

  /// Returns true if the transport is connected and ready for user commands.
  bool get isConnected => this == ConnectionStatus.connected;
}
