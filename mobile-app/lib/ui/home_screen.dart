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

/// Root dashboard shell hosting the Smart home dashboard, top-right Bluetooth
/// settings trigger, and bottom Voice Command control.
class HomeScreen extends StatefulWidget {
  final int initialIndex;
  final SpeechToTextService? speechService;

  const HomeScreen({super.key, this.initialIndex = 0, this.speechService});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  VoiceCommandController? _voiceController;
  SpeechToTextService? _resolvedSpeechService;
  ApplianceStateNotifier? _resolvedNotifier;
  int? _voicePointer;

  @override
  void initState() {
    super.initState();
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

  @override
  Widget build(BuildContext context) {
    final appScope = AppScope.maybeOf(context);
    final notifier = appScope?.notifier;
    final themeMode = appScope?.themeMode ?? ThemeMode.system;
    final onThemeModeChanged = appScope?.onThemeModeChanged;

    if (notifier != null) {
      return AnimatedBuilder(
        animation: notifier,
        builder: (context, _) => _buildScaffold(
          context,
          notifier.state,
          themeMode: themeMode,
          onThemeModeChanged: onThemeModeChanged,
        ),
      );
    }

    return _buildScaffold(
      context,
      null,
      themeMode: themeMode,
      onThemeModeChanged: onThemeModeChanged,
    );
  }

  Widget _buildScaffold(
    BuildContext context,
    ApplianceState? state, {
    required ThemeMode themeMode,
    required ValueChanged<ThemeMode>? onThemeModeChanged,
  }) {
    return Scaffold(
      key: const Key('home_screen'),
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 20,
        title: const Text(
          'Smart home',
          key: Key('app_bar_title'),
          style: TextStyle(
            fontSize: 30,
            color: AppTheme.primarySeed,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
        actions: [
          _buildThemeModeButton(context, themeMode, onThemeModeChanged),
          if (state != null)
            _buildAppBarStatusBadge(context, state.connectionStatus)
          else
            _buildAppBarStatusBadge(context, ConnectionStatus.disconnected),
          const SizedBox(width: 12),
        ],
      ),
      body: const ControlsSensorsScreen(),
      floatingActionButton: _buildVoiceControls(context),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    );
  }

  Widget _buildVoiceControls(BuildContext context) {
    final controller = _voiceController;
    if (controller == null) {
      return _buildVoiceControlsWithState(
        context,
        const VoiceIdle(),
        enabled: false,
      );
    }
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => _buildVoiceControlsWithState(
        context,
        controller.state,
        enabled: true,
      ),
    );
  }

  Widget _buildVoiceControlsWithState(
    BuildContext context,
    VoiceCommandState voiceState, {
    required bool enabled,
  }) {
    final banner = _buildVoiceStatusBanner(context, voiceState);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ?banner,
          if (banner != null) const SizedBox(height: 8),
          _buildVoiceCommandButton(context, voiceState, enabled: enabled),
        ],
      ),
    );
  }

  Widget? _buildVoiceStatusBanner(
    BuildContext context,
    VoiceCommandState state,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final String text;
    final IconData icon;
    final Color backgroundColor;
    final Color foregroundColor;

    switch (state) {
      case VoiceIdle():
        return null;
      case VoiceListening(:final partialTranscript):
        text = partialTranscript.isEmpty ? 'Listening...' : partialTranscript;
        icon = Icons.graphic_eq;
        backgroundColor = isLight
            ? const Color(0xFFE8F0FE)
            : colorScheme.primaryContainer;
        foregroundColor = isLight
            ? AppTheme.primarySeed
            : colorScheme.onPrimaryContainer;
      case VoicePendingExecution(:final displayLabel):
        text = 'Sending $displayLabel...';
        icon = Icons.bolt;
        backgroundColor = isLight
            ? AppTheme.primarySeed
            : colorScheme.secondaryContainer;
        foregroundColor = isLight
            ? AppTheme.lightSurface
            : colorScheme.onSecondaryContainer;
      case VoiceError(:final message):
        text = message;
        icon = Icons.error_outline;
        backgroundColor = isLight
            ? AppTheme.alarmActiveColor.withValues(alpha: 0.10)
            : colorScheme.errorContainer;
        foregroundColor = isLight
            ? AppTheme.alarmActiveColor
            : colorScheme.onErrorContainer;
    }

    return Container(
      key: const Key('voice_status_banner'),
      margin: const EdgeInsets.fromLTRB(24, 4, 24, 0),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: foregroundColor.withValues(alpha: 0.2)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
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
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final IconData icon;
    final String semanticLabel;
    final Color backgroundColor;
    final Color foregroundColor;

    switch (state) {
      case VoiceIdle() || VoiceError():
        icon = Icons.mic;
        semanticLabel = 'Hold to talk';
        backgroundColor = enabled
            ? (isLight ? AppTheme.primarySeed : colorScheme.primary)
            : (isLight
                  ? const Color(0xFFE8EAED)
                  : colorScheme.surfaceContainerHighest);
        foregroundColor = enabled
            ? (isLight ? AppTheme.lightSurface : colorScheme.onPrimary)
            : (isLight
                  ? AppTheme.lightSecondaryInk
                  : colorScheme.onSurfaceVariant);
      case VoiceListening():
        icon = Icons.mic;
        semanticLabel = 'Release to execute';
        backgroundColor = isLight
            ? AppTheme.alarmActiveColor
            : colorScheme.error;
        foregroundColor = isLight ? AppTheme.lightSurface : colorScheme.onError;
      case VoicePendingExecution():
        icon = Icons.hourglass_bottom;
        semanticLabel = 'Executing command';
        backgroundColor = isLight ? AppTheme.primarySeed : colorScheme.primary;
        foregroundColor = isLight
            ? AppTheme.lightSurface
            : colorScheme.onPrimary;
    }

    return SizedBox(
      key: const Key('voice_command_button'),
      width: 64,
      height: 64,
      child: Semantics(
        label: semanticLabel,
        button: true,
        child: Material(
          color: backgroundColor,
          shape: const CircleBorder(),
          elevation: enabled ? 4 : 0,
          shadowColor: backgroundColor.withValues(alpha: 0.35),
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: enabled
                ? (event) {
                    if (_voicePointer != null) return;
                    _voicePointer = event.pointer;
                    _voiceController?.onPushToTalkPressed();
                  }
                : null,
            onPointerUp: enabled
                ? (event) {
                    if (event.pointer != _voicePointer) return;
                    _voicePointer = null;
                    _voiceController?.onPushToTalkReleased();
                  }
                : null,
            onPointerCancel: enabled
                ? (event) {
                    if (event.pointer != _voicePointer) return;
                    _voicePointer = null;
                    _voiceController?.onPushToTalkReleased();
                  }
                : null,
            child: Center(child: Icon(icon, color: foregroundColor, size: 30)),
          ),
        ),
      ),
    );
  }

  Widget _buildThemeModeButton(
    BuildContext context,
    ThemeMode currentMode,
    ValueChanged<ThemeMode>? onChanged,
  ) {
    final theme = Theme.of(context);
    final icon = switch (currentMode) {
      ThemeMode.light => Icons.light_mode,
      ThemeMode.dark => Icons.dark_mode,
      ThemeMode.system => Icons.brightness_auto,
    };
    final modeLabel = switch (currentMode) {
      ThemeMode.light => 'Light',
      ThemeMode.dark => 'Dark',
      ThemeMode.system => 'System',
    };

    return PopupMenuButton<ThemeMode>(
      key: const Key('theme_mode_button'),
      tooltip: 'Theme: $modeLabel',
      initialValue: currentMode,
      onSelected: onChanged,
      icon: Icon(icon, color: theme.colorScheme.onSurfaceVariant),
      itemBuilder: (context) => [
        _buildThemeMenuItem(
          context,
          mode: ThemeMode.light,
          currentMode: currentMode,
          icon: Icons.light_mode,
          label: 'Light',
        ),
        _buildThemeMenuItem(
          context,
          mode: ThemeMode.dark,
          currentMode: currentMode,
          icon: Icons.dark_mode,
          label: 'Dark',
        ),
        _buildThemeMenuItem(
          context,
          mode: ThemeMode.system,
          currentMode: currentMode,
          icon: Icons.brightness_auto,
          label: 'System',
        ),
      ],
    );
  }

  PopupMenuItem<ThemeMode> _buildThemeMenuItem(
    BuildContext context, {
    required ThemeMode mode,
    required ThemeMode currentMode,
    required IconData icon,
    required String label,
  }) {
    final isSelected = mode == currentMode;
    final color = isSelected
        ? Theme.of(context).colorScheme.primary
        : Theme.of(context).colorScheme.onSurface;

    return PopupMenuItem<ThemeMode>(
      key: Key('theme_mode_option_${mode.name}'),
      value: mode,
      child: Row(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: color,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
          if (isSelected) Icon(Icons.check, size: 18, color: color),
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
        message:
            'Bluetooth Settings (${AppTheme.connectionStatusLabel(status)})',
        child: InkWell(
          key: const Key('app_bar_connection_badge'),
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const BluetoothSettingsScreen(showAppBar: true),
              ),
            );
          },
          child: Container(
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
      ),
    );
  }
}
