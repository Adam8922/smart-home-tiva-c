import 'package:material_ui/material_ui.dart';
import '../state/appliance_state.dart';
import '../state/appliance_state_notifier.dart';
import '../state/connection_state.dart';
import '../voice/speech_to_text_service.dart';
import '../voice/voice_command_controller.dart';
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
  final SpeechToTextService? speechService;

  const HomeScreen({
    super.key,
    this.initialIndex = 0,
    this.speechService,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  late int _currentIndex;
  VoiceCommandController? _voiceController;
  SpeechToTextService? _resolvedSpeechService;
  ApplianceStateNotifier? _resolvedNotifier;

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
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final appScope = AppScope.maybeOf(context);
    final speechService = widget.speechService ?? appScope?.speechService;
    final notifier = appScope?.notifier;

    if (speechService != null && notifier != null) {
      if (_voiceController == null ||
          !identical(speechService, _resolvedSpeechService) ||
          !identical(notifier, _resolvedNotifier)) {
        _voiceController?.dispose();
        _voiceController = VoiceCommandController(
          speechService: speechService,
          applianceNotifier: notifier,
        );
        _resolvedSpeechService = speechService;
        _resolvedNotifier = notifier;
      }
    } else if (_voiceController != null) {
      _voiceController?.dispose();
      _voiceController = null;
      _resolvedSpeechService = null;
      _resolvedNotifier = null;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _voiceController?.cancelActiveOperations();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _voiceController?.dispose();
    super.dispose();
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
      bottomNavigationBar: _buildBottomBar(context),
    );
  }

  Widget _buildBottomBar(BuildContext context) {
    final controller = _voiceController;
    if (controller == null) {
      return _buildBottomBarWithState(context, const VoiceIdle(), enabled: false);
    }
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => _buildBottomBarWithState(
        context,
        controller.state,
        enabled: true,
      ),
    );
  }

  Widget _buildBottomBarWithState(
    BuildContext context,
    VoiceCommandState voiceState, {
    required bool enabled,
  }) {
    final banner = _buildVoiceStatusBanner(context, voiceState);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ?banner,
        Stack(
          alignment: Alignment.topCenter,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 22),
              child: BottomNavigationBar(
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
            ),
            _buildVoiceCommandButton(context, voiceState, enabled: enabled),
          ],
        ),
      ],
    );
  }

  Widget? _buildVoiceStatusBanner(
    BuildContext context,
    VoiceCommandState state,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final String text;
    final IconData icon;
    final Color backgroundColor;
    final Color foregroundColor;

    switch (state) {
      case VoiceIdle():
        return null;
      case VoiceListening():
        text = 'Listening...';
        icon = Icons.graphic_eq;
        backgroundColor = colorScheme.primaryContainer;
        foregroundColor = colorScheme.onPrimaryContainer;
      case VoicePendingExecution(:final displayLabel):
        text = displayLabel;
        icon = Icons.schedule;
        backgroundColor = colorScheme.secondaryContainer;
        foregroundColor = colorScheme.onSecondaryContainer;
      case VoiceError(:final message):
        text = message;
        icon = Icons.error_outline;
        backgroundColor = colorScheme.errorContainer;
        foregroundColor = colorScheme.onErrorContainer;
    }

    return Container(
      key: const Key('voice_status_banner'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: backgroundColor,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 18, color: foregroundColor),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                color: foregroundColor,
                fontWeight: FontWeight.w600,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVoiceCommandButton(
    BuildContext context,
    VoiceCommandState state, {
    required bool enabled,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final IconData icon;
    final String tooltip;
    final Color backgroundColor;
    final Color foregroundColor;

    switch (state) {
      case VoiceIdle() || VoiceError():
        icon = Icons.mic;
        tooltip = 'Voice Command';
        backgroundColor = enabled
            ? colorScheme.primary
            : colorScheme.surfaceContainerHighest;
        foregroundColor = enabled
            ? colorScheme.onPrimary
            : colorScheme.onSurfaceVariant;
      case VoiceListening():
        icon = Icons.mic;
        tooltip = 'Stop Listening';
        backgroundColor = colorScheme.error;
        foregroundColor = colorScheme.onError;
      case VoicePendingExecution():
        icon = Icons.close;
        tooltip = 'Cancel';
        backgroundColor = colorScheme.error;
        foregroundColor = colorScheme.onError;
    }

    return SizedBox(
      key: const Key('voice_command_button'),
      width: 48,
      height: 48,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: backgroundColor,
          shape: const CircleBorder(),
          elevation: 4,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: enabled ? () => _voiceController?.onMicButtonPressed() : null,
            child: Center(
              child: Icon(icon, color: foregroundColor, size: 24),
            ),
          ),
        ),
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
