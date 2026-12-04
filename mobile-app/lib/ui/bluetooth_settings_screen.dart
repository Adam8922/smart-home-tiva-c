import 'package:material_ui/material_ui.dart';
import 'package:flutter_classic_bluetooth/flutter_classic_bluetooth.dart'
    as fcb;

import '../state/appliance_state.dart';
import '../state/appliance_state_notifier.dart';
import '../transport/bluetooth_transport.dart';
import '../transport/mock_bluetooth_transport.dart';
import 'app_scope.dart';
import 'app_theme.dart';

/// Representation of a Bluetooth Classic paired/bonded device.
class PairedDeviceInfo {
  final String name;
  final String address;

  const PairedDeviceInfo({required this.name, required this.address});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PairedDeviceInfo &&
          runtimeType == other.runtimeType &&
          address == other.address;

  @override
  int get hashCode => address.hashCode;

  @override
  String toString() => '$name ($address)';
}

/// Tab 3: Bluetooth connection settings, device pairing, manual synchronization,
/// and emulator simulation controls.
class BluetoothSettingsScreen extends StatefulWidget {
  final ApplianceStateNotifier? notifier;
  final BluetoothTransport? transport;
  final bool? isMockTransport;
  final ValueChanged<bool>? onToggleMockTransport;
  final List<PairedDeviceInfo>? initialDevices;
  final bool showAppBar;

  const BluetoothSettingsScreen({
    super.key,
    this.notifier,
    this.transport,
    this.isMockTransport,
    this.onToggleMockTransport,
    this.initialDevices,
    this.showAppBar = false,
  });

  @override
  State<BluetoothSettingsScreen> createState() =>
      _BluetoothSettingsScreenState();
}

class _BluetoothSettingsScreenState extends State<BluetoothSettingsScreen> {
  final fcb.FlutterClassicBluetooth _bluetooth = fcb.FlutterClassicBluetooth();

  static const List<PairedDeviceInfo> _defaultDevices = [
    PairedDeviceInfo(
      name: 'HC-05 Tiva C Controller',
      address: '00:14:03:05:5A:B1',
    ),
    PairedDeviceInfo(name: 'HC-05 Lab Bench Rig', address: '98:D3:31:F8:42:01'),
    PairedDeviceInfo(name: 'HC-05 Demo Station', address: '00:18:E4:35:12:87'),
  ];

  late List<PairedDeviceInfo> _devices;
  String? _selectedAddress;
  bool _isLoadingDevices = false;

  @override
  void initState() {
    super.initState();
    _devices = widget.initialDevices != null
        ? List.of(widget.initialDevices!)
        : List.of(_defaultDevices);
    _selectedAddress = _devices.isNotEmpty ? _devices.first.address : null;
    _queryBondedDevices();
  }

  Future<void> _queryBondedDevices() async {
    if (widget.initialDevices != null) return;

    try {
      setState(() => _isLoadingDevices = true);
      final bonded = await _bluetooth.getPairedDevices().timeout(
        const Duration(milliseconds: 200),
        onTimeout: () => [],
      );
      if (bonded.isNotEmpty && mounted) {
        final queried = bonded
            .map(
              (d) => PairedDeviceInfo(
                name: d.alias ?? d.name ?? 'Unknown Bluetooth Device',
                address: d.address,
              ),
            )
            .toList();

        // Merge keeping known default HC-05 devices at the top if not present
        final merged = List<PairedDeviceInfo>.of(queried);
        for (final def in _defaultDevices) {
          if (!merged.any((d) => d.address == def.address)) {
            merged.add(def);
          }
        }

        setState(() {
          _devices = merged;
          if (_selectedAddress == null ||
              !_devices.any((d) => d.address == _selectedAddress)) {
            _selectedAddress = _devices.first.address;
          }
          _isLoadingDevices = false;
        });
        return;
      }
    } catch (_) {
      // Safe fallback if running in test harness, emulator without BT, or missing permissions
    }

    if (mounted) {
      setState(() => _isLoadingDevices = false);
    }
  }

  ApplianceStateNotifier _resolveNotifier(BuildContext context) {
    if (widget.notifier != null) return widget.notifier!;
    final appScope = AppScope.maybeOf(context);
    if (appScope != null) return appScope.notifier;
    throw FlutterError(
      'BluetoothSettingsScreen requires an ApplianceStateNotifier.',
    );
  }

  BluetoothTransport? _resolveTransport(BuildContext context) {
    if (widget.transport != null) return widget.transport;
    return AppScope.maybeOf(context)?.transport;
  }

  bool _resolveIsMock(BuildContext context) {
    if (widget.isMockTransport != null) return widget.isMockTransport!;
    return AppScope.maybeOf(context)?.isMockTransport ?? false;
  }

  ValueChanged<bool>? _resolveOnToggleMock(BuildContext context) {
    if (widget.onToggleMockTransport != null) {
      return widget.onToggleMockTransport;
    }
    return AppScope.maybeOf(context)?.onToggleMockTransport;
  }

  MockBluetoothTransport? _resolveMockTransport(
    BluetoothTransport? transport,
    bool isMock,
  ) {
    if (transport is MockBluetoothTransport) return transport;
    return null;
  }

  Future<void> _handleConnect(ApplianceStateNotifier notifier) async {
    if (_selectedAddress == null) return;
    await notifier.connect(_selectedAddress!);
  }

  Future<void> _handleDisconnect(ApplianceStateNotifier notifier) async {
    await notifier.disconnect();
  }

  Future<void> _handleSync(ApplianceStateNotifier notifier) async {
    await notifier.syncStatus();
  }

  @override
  Widget build(BuildContext context) {
    final notifier = _resolveNotifier(context);
    final transport = _resolveTransport(context);
    final isMock = _resolveIsMock(context);
    final onToggleMock = _resolveOnToggleMock(context);
    final mockTransport = _resolveMockTransport(transport, isMock);

    return AnimatedBuilder(
      animation: notifier,
      builder: (context, _) {
        final state = notifier.state;
        return Scaffold(
          key: const Key('bluetooth_settings_screen'),
          appBar: widget.showAppBar
              ? AppBar(
                  title: const Text('Bluetooth Settings'),
                )
              : null,
          body: RefreshIndicator(
            onRefresh: _queryBondedDevices,
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 16.0),
              children: [
                _buildStatusBanner(context, notifier, state),
                _buildDeviceSelectorCard(context, state),
                _buildActionButtons(context, notifier, state),
                _buildDeveloperModeCard(context, isMock, onToggleMock),
                if (isMock)
                  _buildSimulatorControlCard(context, mockTransport, notifier),
                const SizedBox(height: 32),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildStatusBanner(
    BuildContext context,
    ApplianceStateNotifier notifier,
    ApplianceState state,
  ) {
    final status = state.connectionStatus;
    final color = AppTheme.connectionStatusColor(status);
    final icon = AppTheme.connectionStatusIcon(status);
    final label = AppTheme.connectionStatusLabel(status);

    return Card(
      key: const Key('connection_status_banner'),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: color, size: 28),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Bluetooth Serial Link',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Text(
                            label,
                            key: const Key('connection_status_text'),
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: color,
                                ),
                          ),
                          if (status.isConnecting || status.isSyncing) ...[
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  color,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: color.withValues(alpha: 0.4)),
                  ),
                  child: Text(
                    status.name.toUpperCase(),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: color,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ],
            ),
            if (_selectedAddress != null) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(
                    Icons.settings_ethernet,
                    size: 16,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Target MAC: $_selectedAddress',
                    key: const Key('target_mac_text'),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
            if (state.errorMessage != null) ...[
              const SizedBox(height: 12),
              Container(
                key: const Key('connection_error_banner'),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.error_outline,
                      color: Colors.red,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        state.errorMessage!,
                        key: const Key('connection_error_text'),
                        style: const TextStyle(
                          color: Colors.red,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const Key('clear_error_button'),
                      icon: const Icon(
                        Icons.close,
                        size: 18,
                        color: Colors.red,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: notifier.clearErrorMessage,
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDeviceSelectorCard(BuildContext context, ApplianceState state) {
    final isLocked = !state.connectionStatus.isDisconnected;

    return Card(
      key: const Key('device_selector_card'),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Paired HC-05 Devices',
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                if (_isLoadingDevices)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  IconButton(
                    key: const Key('refresh_devices_button'),
                    icon: const Icon(Icons.refresh, size: 20),
                    tooltip: 'Rescan bonded devices',
                    onPressed: isLocked ? null : _queryBondedDevices,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              key: const Key('paired_device_dropdown'),
              initialValue: _selectedAddress,
              isExpanded: true,
              isDense: false,
              decoration: InputDecoration(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                helperText: isLocked
                    ? 'Disconnect to change device'
                    : 'Select target HC-05 serial module',
              ),
              items: _devices.map((device) {
                return DropdownMenuItem<String>(
                  value: device.address,
                  child: Row(
                    children: [
                      const Icon(Icons.devices, size: 18),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              device.name,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              device.address,
                              style: TextStyle(
                                fontSize: 11,
                                fontFamily: 'monospace',
                                color: Theme.of(context).colorScheme.outline,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
              onChanged: isLocked
                  ? null
                  : (address) {
                      if (address != null) {
                        setState(() => _selectedAddress = address);
                      }
                    },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButtons(
    BuildContext context,
    ApplianceStateNotifier notifier,
    ApplianceState state,
  ) {
    final status = state.connectionStatus;
    final isDisconnected = status.isDisconnected;
    final isConnected = status.isConnected;
    final isBusy = status.isConnecting || status.isSyncing;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  key: const Key('connect_button'),
                  icon: isBusy && !isConnected
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              Colors.white,
                            ),
                          ),
                        )
                      : const Icon(Icons.link),
                  label: Text(isBusy ? 'Connecting...' : 'Connect'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    foregroundColor: Theme.of(context).colorScheme.onPrimary,
                  ),
                  onPressed: isDisconnected && !isBusy
                      ? () => _handleConnect(notifier)
                      : null,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('disconnect_button'),
                  icon: const Icon(Icons.link_off),
                  label: const Text('Disconnect'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red[700],
                    side: BorderSide(color: Colors.red[300]!),
                  ),
                  onPressed: !isDisconnected
                      ? () => _handleDisconnect(notifier)
                      : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              key: const Key('sync_status_button'),
              icon: const Icon(Icons.sync),
              label: const Text('Sync State (STATUS?)'),
              onPressed: isConnected ? () => _handleSync(notifier) : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeveloperModeCard(
    BuildContext context,
    bool isMock,
    ValueChanged<bool>? onToggleMock,
  ) {
    return Card(
      key: const Key('developer_mode_card'),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: SwitchListTile(
        key: const Key('mock_transport_toggle'),
        title: const Text(
          'Use Mock Transport / Simulator',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          isMock
              ? 'Simulator active: inject events without physical Bluetooth hardware.'
              : 'Production mode: connects via Android RFCOMM to physical HC-05.',
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        secondary: Icon(
          Icons.developer_mode,
          color: isMock ? Colors.teal : Colors.grey,
        ),
        value: isMock,
        onChanged: onToggleMock,
      ),
    );
  }

  Widget _buildSimulatorControlCard(
    BuildContext context,
    MockBluetoothTransport? mockTransport,
    ApplianceStateNotifier notifier,
  ) {
    return Card(
      key: const Key('simulator_control_card'),
      color: Theme.of(context).colorScheme.surfaceContainerHighest
          .withValues(alpha: 0.35),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.science, color: Colors.teal),
                const SizedBox(width: 8),
                Text(
                  'Emulator Simulation Controls',
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Inject serial protocol lines into the active stream to test Tiva C telemetry & ACK handling.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const Divider(height: 20),
            Text(
              'Door Contact Sensor',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    key: const Key('sim_door_open'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.orange[800],
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                    onPressed: () =>
                        mockTransport?.emitIncomingLine('DOOR:OPEN'),
                    child: const Text(
                      'Trigger Door Open',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton(
                    key: const Key('sim_door_closed'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green[800],
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                    onPressed: () =>
                        mockTransport?.emitIncomingLine('DOOR:CLOSED'),
                    child: const Text(
                      'Trigger Door Close',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Temperature Telemetry (LM35)',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  key: const Key('sim_temp_normal'),
                  onPressed: () => mockTransport?.emitIncomingLine('TEMP:24.5'),
                  child: const Text('Inject Temp: 24.5°C'),
                ),
                OutlinedButton(
                  key: const Key('sim_temp_warm'),
                  onPressed: () => mockTransport?.emitIncomingLine('TEMP:32.0'),
                  child: const Text('Inject Temp: 32.0°C'),
                ),
                OutlinedButton(
                  key: const Key('sim_temp_high'),
                  onPressed: () => mockTransport?.emitIncomingLine('TEMP:42.0'),
                  child: const Text('Inject Temp: 42.0°C (Alert)'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Overtemperature Alarm Flag',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    key: const Key('sim_alarm_on'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red[800],
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                    onPressed: () => mockTransport?.emitIncomingLine('ALARM:1'),
                    child: const Text(
                      'Inject Alarm: 1 (Active)',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton(
                    key: const Key('sim_alarm_off'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blueGrey[700],
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                    onPressed: () => mockTransport?.emitIncomingLine('ALARM:0'),
                    child: const Text(
                      'Inject Alarm: 0 (Normal)',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Security Mode & Buzzer',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  key: const Key('sim_sec_on'),
                  label: const Text('SEC:1'),
                  onPressed: () => mockTransport?.emitIncomingLine('SEC:1'),
                ),
                ActionChip(
                  key: const Key('sim_sec_off'),
                  label: const Text('SEC:0'),
                  onPressed: () => mockTransport?.emitIncomingLine('SEC:0'),
                ),
                ActionChip(
                  key: const Key('sim_buzzer_on'),
                  label: const Text('BUZZER:1'),
                  onPressed: () => mockTransport?.emitIncomingLine('BUZZER:1'),
                ),
                ActionChip(
                  key: const Key('sim_buzzer_off'),
                  label: const Text('BUZZER:0'),
                  onPressed: () => mockTransport?.emitIncomingLine('BUZZER:0'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Snapshot & Actuator ACKs',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  key: const Key('sim_snapshot'),
                  avatar: const Icon(Icons.flash_on, size: 16),
                  label: const Text('Inject Full Snapshot'),
                  onPressed: () {
                    mockTransport?.emitIncomingLines([
                      'LAMP:0',
                      'PLUG:0',
                      'DOOR:CLOSED',
                      'TEMP:26.5',
                      'LIMIT:30',
                      'ALARM:0',
                      'SEC:0',
                      'BUZZER:0',
                    ]);
                  },
                ),
                ActionChip(
                  key: const Key('sim_ack_lamp_on'),
                  label: const Text('ACK:LAMP:1'),
                  onPressed: () =>
                      mockTransport?.emitIncomingLine('ACK:LAMP:1'),
                ),
                ActionChip(
                  key: const Key('sim_ack_plug_on'),
                  label: const Text('ACK:PLUG:1'),
                  onPressed: () =>
                      mockTransport?.emitIncomingLine('ACK:PLUG:1'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
