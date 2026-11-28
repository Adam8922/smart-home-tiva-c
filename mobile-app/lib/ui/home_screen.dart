import 'package:material_ui/material_ui.dart';
import '../state/appliance_state.dart';
import '../state/connection_state.dart';
import 'app_scope.dart';
import 'app_theme.dart';
import 'bluetooth_settings_screen.dart';
import 'controls_sensors_screen.dart';
import 'door_logs_screen.dart';

/// Root navigation shell housing the persistent [BottomNavigationBar] and
/// switching between the 3 primary application destinations:
/// 1. Controls & Sensors (Dashboard)
/// 2. Door Event Logs
/// 3. Bluetooth Connection Settings
class HomeScreen extends StatefulWidget {
  final int initialIndex;

  const HomeScreen({
    super.key,
    this.initialIndex = 0,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late int _currentIndex;

  static const List<Widget> _screens = [
    ControlsSensorsScreen(),
    DoorLogsScreen(showAppBar: false),
    BluetoothSettingsScreen(),
  ];

  static const List<String> _titles = [
    'Controls & Sensors',
    'Door Event Logs',
    'Bluetooth Settings',
  ];

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
  }

  void _onTabSelected(int index) {
    if (_currentIndex != index) {
      setState(() => _currentIndex = index);
    }
  }

  @override
  Widget build(BuildContext context) {
    final appScope = AppScope.maybeOf(context);
    final notifier = appScope?.notifier;

    if (notifier != null) {
      return AnimatedBuilder(
        animation: notifier,
        builder: (context, _) => _buildScaffold(context, notifier.state),
      );
    }

    return _buildScaffold(context, null);
  }

  Widget _buildScaffold(BuildContext context, ApplianceState? state) {
    return Scaffold(
      key: const Key('home_screen'),
      appBar: AppBar(
        title: Text(
          _titles[_currentIndex],
          key: const Key('app_bar_title'),
        ),
        actions: [
          if (_currentIndex == 1)
            IconButton(
              key: const Key('clear_history_button'),
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Clear History',
              onPressed: () {
                final repo = AppScope.maybeOf(context)?.doorLogRepository;
                if (repo != null) {
                  DoorLogsScreen.showClearConfirmationDialog(context, repo);
                }
              },
            ),
          if (state != null)
            _buildAppBarStatusBadge(context, state.connectionStatus)
          else
            _buildAppBarStatusBadge(context, ConnectionStatus.disconnected),
          const SizedBox(width: 8),
        ],
      ),
      body: IndexedStack(
        key: const Key('home_indexed_stack'),
        index: _currentIndex,
        children: _screens,
      ),
      bottomNavigationBar: BottomNavigationBar(
        key: const Key('bottom_navigation_bar'),
        currentIndex: _currentIndex,
        onTap: _onTabSelected,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.tune_outlined),
            activeIcon: Icon(Icons.tune),
            label: 'Controls',
            tooltip: 'Controls & Telemetry',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.history_outlined),
            activeIcon: Icon(Icons.history),
            label: 'Door Logs',
            tooltip: 'Door Event Logs',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.bluetooth_outlined),
            activeIcon: Icon(Icons.bluetooth),
            label: 'Bluetooth',
            tooltip: 'Bluetooth Connection',
          ),
        ],
      ),
    );
  }

  Widget _buildAppBarStatusBadge(
    BuildContext context,
    ConnectionStatus status,
  ) {
    final color = AppTheme.connectionStatusColor(status);
    final icon = AppTheme.connectionStatusIcon(status);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10.0),
      child: Tooltip(
        message: 'Link: ${AppTheme.connectionStatusLabel(status)}',
        child: Container(
          key: const Key('app_bar_connection_badge'),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: color.withValues(alpha: 0.4)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 5),
              Text(
                status.name.toUpperCase(),
                style: TextStyle(
                  color: color,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
