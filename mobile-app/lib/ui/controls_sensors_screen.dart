import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../protocol/events.dart';
import '../state/appliance_state.dart';
import '../state/appliance_state_notifier.dart';
import '../storage/schedule_repository.dart';
import 'app_scope.dart';
import 'app_theme.dart';
import 'door_logs_screen.dart';
import 'schedule_screen.dart';
import 'smart_home_header.dart';
import 'status_banners.dart';
import 'temperature_threshold_screen.dart';
import 'window_control_screen.dart';

/// Tab 1: Dashboard for live telemetry, relay/motion controls, window navigation,
/// temperature threshold configuration, door status, and haptic alarm alerts.
class ControlsSensorsScreen extends StatefulWidget {
  final ApplianceStateNotifier? notifier;
  final VoidCallback? onVibrate;

  const ControlsSensorsScreen({super.key, this.notifier, this.onVibrate});

  @override
  State<ControlsSensorsScreen> createState() => _ControlsSensorsScreenState();
}

class _ControlsSensorsScreenState extends State<ControlsSensorsScreen> {
  StreamSubscription<bool>? _alarmSubscription;
  StreamSubscription<bool>? _securityBreachSubscription;
  ApplianceStateNotifier? _subscribedNotifier;
  ScheduleRepository? _fallbackScheduleRepository;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final notifier = _resolveNotifier(context);
    if (notifier != _subscribedNotifier) {
      _subscribedNotifier = notifier;
      _subscribeToAlerts(notifier);
    }
  }

  @override
  void didUpdateWidget(covariant ControlsSensorsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.notifier != oldWidget.notifier) {
      final notifier = _resolveNotifier(context);
      _subscribedNotifier = notifier;
      _subscribeToAlerts(notifier);
    }
  }

  void _subscribeToAlerts(ApplianceStateNotifier notifier) {
    _alarmSubscription?.cancel();
    _alarmSubscription = notifier.alarmEdgeStream.listen((isEdge) {
      if (isEdge && mounted) {
        _triggerVibration();
      }
    });
    _securityBreachSubscription?.cancel();
    _securityBreachSubscription = notifier.securityBreachEdgeStream.listen((
      isEdge,
    ) {
      if (isEdge && mounted) {
        _triggerVibration();
      }
    });
  }

  void _triggerVibration() {
    if (widget.onVibrate != null) {
      widget.onVibrate!();
    } else {
      HapticFeedback.heavyImpact();
    }
  }

  ApplianceStateNotifier _resolveNotifier(BuildContext context) {
    if (widget.notifier != null) return widget.notifier!;
    final appScope = AppScope.maybeOf(context);
    assert(
      appScope != null,
      'No ApplianceStateNotifier provided or AppScope found in context.',
    );
    return appScope!.notifier;
  }

  ScheduleRepository _resolveScheduleRepository(BuildContext context) {
    final repo = AppScope.maybeOf(context)?.scheduleRepository;
    if (repo != null) return repo;
    if (_fallbackScheduleRepository == null) {
      _fallbackScheduleRepository = ScheduleRepository();
      _fallbackScheduleRepository!.init().catchError((_) {});
    }
    return _fallbackScheduleRepository!;
  }

  @override
  void dispose() {
    _alarmSubscription?.cancel();
    _securityBreachSubscription?.cancel();
    _fallbackScheduleRepository?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notifier = _resolveNotifier(context);

    return ListenableBuilder(
      listenable: notifier,
      builder: (context, _) {
        final state = notifier.state;

        return Scaffold(
          key: const Key('controls_sensors_screen'),
          body: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 148),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: (constraints.maxHeight - 148).clamp(
                      0,
                      double.infinity,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        height: 50,
                        color: Theme.of(context).scaffoldBackgroundColor,
                      ),
                      // 1. Persistent High-Visibility Alarm & Security Alert Banners
                      if (state.isAlarmActive)
                        const AlarmAlertBanner(
                          margin: EdgeInsets.fromLTRB(16, 16, 16, 8),
                          padding: EdgeInsets.all(16),
                          iconSize: 28,
                          titleFontSize: 14,
                          subtitleFontSize: 13,
                          iconSpacing: 14,
                        ),
                      if (state.isSecurityBreachActive)
                        SecurityAlertBanner(
                          canSilence: state.canControl,
                          isInFlight: state.isBuzzerInFlight,
                          onSilence: () => notifier.silenceBuzzer(),
                          margin: EdgeInsets.fromLTRB(
                            16,
                            state.isAlarmActive ? 4 : 16,
                            16,
                            8,
                          ),
                          padding: const EdgeInsets.all(14),
                        ),

                      // 2. Disconnected / Link Status Gating Banner
                      if (!state.canControl) _buildGatingBanner(context),

                      // 3. Keep command failures visible without scrolling.
                      if (state.errorMessage != null)
                        AppErrorBanner(
                          bannerKey: const Key('dashboard_error_banner'),
                          message: state.errorMessage!,
                          onDismiss: notifier.clearErrorMessage,
                          margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                          padding: const EdgeInsets.all(12),
                        ),

                      // 4. DEVICES 2-Column Dashboard Grid
                      _buildDevicesSection(context, notifier, state),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildGatingBanner(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foregroundColor = isDark
        ? Colors.amber.shade300
        : Colors.amber.shade900;

    return Container(
      key: const Key('disconnected_gating_banner'),
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.amber.shade900.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.amber.shade800.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.link_off, size: 22, color: foregroundColor),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Controls disabled: Bluetooth not connected. Go to Bluetooth Settings to connect.',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: foregroundColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDevicesSection(
    BuildContext context,
    ApplianceStateNotifier notifier,
    ApplianceState state,
  ) {
    final canCloseAll =
        state.canControl &&
        (state.isLampOn || state.isPlugOn) &&
        !state.isLampInFlight &&
        !state.isPlugInFlight;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Smart Home header illustration built directly on top of the
          // upper buttons (Room Temp & Door Contact)
          Stack(
            children: [
              SmartHomeHeader(
                isAlarmActive: state.isAlarmActive,
                isSecurityModeEnabled: state.isSecurityModeEnabled,
                isSecurityBreachActive: state.isSecurityBreachActive,
                isSecurityModeInFlight: state.isSecurityModeInFlight,
                canControl: state.canControl,
                canCloseAll: canCloseAll,
                onToggleSecurityMode: () =>
                    notifier.setSecurityMode(!state.isSecurityModeEnabled),
                onCloseAll: () => notifier.closeAll(),
              ),
              Padding(
                padding: const EdgeInsets.only(
                  top: SmartHomeHeader.headerHeight - 16,
                ),
                child: SizedBox(
                  height: 164,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _buildTemperatureCard(context, notifier, state),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: _buildDoorCard(context, state)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Row 2: Lamp & Plug controls
          SizedBox(
            height: 164,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _buildActuatorCard(
                    context: context,
                    cardKey: const Key('lamp_relay_card'),
                    title: 'Room Lamp',
                    subtitle: 'ON/OFF Switch',
                    icon: state.isLampOn
                        ? Icons.lightbulb
                        : Icons.lightbulb_outline,
                    isOn: state.isLampOn,
                    isInFlight: state.isLampInFlight,
                    canControl: state.canControl,
                    spinnerKey: const Key('lamp_in_flight_spinner'),
                    stateTextKey: const Key('lamp_state_text'),
                    onTap: () => notifier.setLamp(!state.isLampOn),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildActuatorCard(
                    context: context,
                    cardKey: const Key('plug_relay_card'),
                    title: 'Power Plug',
                    subtitle: 'Wall outlet',
                    icon: Icons.power,
                    isOn: state.isPlugOn,
                    isInFlight: state.isPlugInFlight,
                    canControl: state.canControl,
                    spinnerKey: const Key('plug_in_flight_spinner'),
                    stateTextKey: const Key('plug_state_text'),
                    onTap: () => notifier.setPlug(!state.isPlugOn),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // Row 3: Motion Sensor & Window controls
          SizedBox(
            height: 164,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _buildActuatorCard(
                    context: context,
                    cardKey: const Key('motion_sensor_card'),
                    title: 'Motion Sensor',
                    subtitle: 'Auto lamp control',
                    icon: Icons.sensors_outlined,
                    isOn: state.isMotionSensorEnabled,
                    isInFlight: state.isMotionSensorInFlight,
                    canControl: state.canControl,
                    spinnerKey: const Key('motion_sensor_in_flight_spinner'),
                    stateTextKey: const Key('motion_sensor_state_text'),
                    onTap: () => notifier.setMotionSensorEnabled(
                      !state.isMotionSensorEnabled,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildActuatorCard(
                    context: context,
                    cardKey: const Key('window_navigation_card'),
                    title: 'Window',
                    subtitle:
                        '${_windowStatusLabel(state.motorState)} • ${state.motorPercent}%',
                    icon: Icons.window_outlined,
                    isOn: state.motorPercent > 0 || state.motorState.isMoving,
                    isInFlight: false,
                    canControl: true,
                    spinnerKey: const Key('window_navigation_spinner'),
                    stateTextKey: const Key('window_navigation_state_text'),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              WindowControlScreen(notifier: notifier),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // Row 4: Full-width Scheduling Card
          _buildSchedulingCard(context),
        ],
      ),
    );
  }

  String _windowStatusLabel(MotorState motorState) {
    switch (motorState) {
      case MotorState.opening:
        return 'Opening';
      case MotorState.closing:
        return 'Closing';
      case MotorState.open:
        return 'Open';
      case MotorState.closed:
        return 'Closed';
      case MotorState.stopped:
        return 'Stopped';
    }
  }

  Widget _buildSchedulingCard(BuildContext context) {
    final repo = _resolveScheduleRepository(context);
    final theme = Theme.of(context);
    final isLight = theme.brightness == Brightness.light;
    final activeAccent = isLight
        ? AppTheme.primarySeed
        : theme.colorScheme.primary;

    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final pendingCount = repo.pendingCount;
        final shortest = repo.shortestRemainingDuration;
        final hasActive = pendingCount > 0 && shortest != null;
        final summaryText = hasActive
            ? '$pendingCount active • Next in ${ScheduleRepository.formatDuration(shortest)}'
            : 'No active schedules';

        return Container(
          key: const Key('scheduling_card'),
          decoration: AppTheme.cardDecoration(context),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ScheduleScreen(repository: repo),
                  ),
                );
              },
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color:
                            (hasActive
                                    ? activeAccent
                                    : theme.colorScheme.onSurfaceVariant)
                                .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.schedule,
                        size: 24,
                        color: hasActive
                            ? activeAccent
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Scheduling',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            summaryText,
                            key: const Key('scheduling_card_summary'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: hasActive
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: hasActive
                                  ? activeAccent
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      Icons.chevron_right,
                      size: 20,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTemperatureCard(
    BuildContext context,
    ApplianceStateNotifier notifier,
    ApplianceState state,
  ) {
    final theme = Theme.of(context);
    final tempColor = state.isAlarmActive
        ? AppTheme.alarmActiveColor
        : (state.temperature != null
              ? theme.colorScheme.primary
              : theme.colorScheme.onSurfaceVariant);

    return Container(
      key: const Key('temperature_card'),
      decoration: AppTheme.cardDecoration(
        context,
        border: state.isAlarmActive
            ? Border.all(color: AppTheme.alarmActiveColor, width: 2)
            : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => TemperatureThresholdScreen(notifier: notifier),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Icon(Icons.thermostat, size: 26, color: tempColor),
                    Icon(
                      Icons.chevron_right,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Room Temp',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        state.temperature != null
                            ? '${state.temperature!.toStringAsFixed(1)} °C'
                            : '--.- °C',
                        key: const Key('temperature_readout'),
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: tempColor,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      state.isAlarmActive
                          ? 'DANGER: OVER LIMIT'
                          : (state.temperature != null
                                ? 'Normal range'
                                : 'No data'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: state.isAlarmActive
                            ? AppTheme.alarmActiveColor
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDoorCard(BuildContext context, ApplianceState state) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final doorBadgeColor = state.doorState == DoorState.open
        ? (isDark ? const Color(0xFFFF7043) : AppTheme.doorOpenColor)
        : (state.doorState == DoorState.closed
              ? (isDark ? const Color(0xFF66BB6A) : AppTheme.doorClosedColor)
              : theme.colorScheme.onSurfaceVariant);

    final doorBadgeText = state.doorState == DoorState.open
        ? 'OPEN'
        : (state.doorState == DoorState.closed ? 'CLOSED' : 'UNKNOWN');

    final doorBadgeIcon = state.doorState == DoorState.open
        ? Icons.door_sliding_outlined
        : (state.doorState == DoorState.closed
              ? Icons.door_front_door
              : Icons.help_outline);

    return Container(
      key: const Key('door_status_card'),
      decoration: AppTheme.cardDecoration(context),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const DoorLogsScreen(showAppBar: true),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Icon(
                      Icons.security,
                      size: 26,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    Icon(
                      Icons.chevron_right,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Door Contact',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Container(
                        key: const Key('door_state_badge'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: doorBadgeColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: doorBadgeColor.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              doorBadgeIcon,
                              size: 15,
                              color: doorBadgeColor,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              doorBadgeText,
                              key: const Key('door_state_text'),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: doorBadgeColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Door sensor',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActuatorCard({
    required BuildContext context,
    required Key cardKey,
    required String title,
    required String subtitle,
    required IconData icon,
    required bool isOn,
    required bool isInFlight,
    required bool canControl,
    required Key spinnerKey,
    required Key stateTextKey,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final isLight = theme.brightness == Brightness.light;
    final activeColor = isLight
        ? AppTheme.primarySeed
        : theme.colorScheme.primary;
    final mutedColor = theme.colorScheme.onSurfaceVariant;

    final decoration = isOn
        ? BoxDecoration(
            color: activeColor,
            borderRadius: BorderRadius.circular(16),
            boxShadow: isLight ? AppTheme.softCardShadow : null,
          )
        : AppTheme.cardDecoration(context);

    final activeForeground = isLight
        ? Colors.white
        : theme.colorScheme.onPrimary;
    final titleColor = isOn ? activeForeground : theme.colorScheme.onSurface;
    final subColor = isOn
        ? activeForeground.withValues(alpha: 0.85)
        : mutedColor;
    final iconColor = isOn ? activeForeground : mutedColor;
    final stateColor = isOn ? activeForeground : mutedColor;

    return Container(
      key: cardKey,
      decoration: decoration,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: canControl && !isInFlight ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 26, color: iconColor),
                    const Spacer(),
                    if (isInFlight)
                      SizedBox(
                        key: spinnerKey,
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: isOn ? activeForeground : activeColor,
                        ),
                      ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: titleColor,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: subColor),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          isOn ? 'ON' : 'OFF',
                          key: stateTextKey,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: stateColor,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
