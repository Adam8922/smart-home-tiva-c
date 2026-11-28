import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../protocol/events.dart';
import '../state/appliance_state.dart';
import '../state/appliance_state_notifier.dart';
import 'app_scope.dart';
import 'app_theme.dart';

/// Tab 1: Dashboard providing real-time telemetry, pessimistic relay toggles,
/// temperature threshold configuration, door contact badge, and haptic alarm alerts.
class ControlsSensorsScreen extends StatefulWidget {
  final ApplianceStateNotifier? notifier;
  final VoidCallback? onVibrate;

  const ControlsSensorsScreen({
    super.key,
    this.notifier,
    this.onVibrate,
  });

  @override
  State<ControlsSensorsScreen> createState() => _ControlsSensorsScreenState();
}

class _ControlsSensorsScreenState extends State<ControlsSensorsScreen> {
  StreamSubscription<bool>? _alarmSubscription;
  ApplianceStateNotifier? _subscribedNotifier;
  double? _sliderValue;
  int? _syncedLimit;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final notifier = _resolveNotifier(context);
    if (notifier != _subscribedNotifier) {
      _subscribedNotifier = notifier;
      _subscribeToAlarm(notifier);
    }
  }

  @override
  void didUpdateWidget(covariant ControlsSensorsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.notifier != oldWidget.notifier) {
      final notifier = _resolveNotifier(context);
      _subscribedNotifier = notifier;
      _subscribeToAlarm(notifier);
    }
  }

  void _subscribeToAlarm(ApplianceStateNotifier notifier) {
    _alarmSubscription?.cancel();
    _alarmSubscription = notifier.alarmEdgeStream.listen((isEdge) {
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

  @override
  void dispose() {
    _alarmSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notifier = _resolveNotifier(context);

    return ListenableBuilder(
      listenable: notifier,
      builder: (context, _) {
        final state = notifier.state;

        // Keep local slider synced with remote limit if user is not dragging
        if (!state.isLimitInFlight && _syncedLimit != state.temperatureLimit) {
          _syncedLimit = state.temperatureLimit;
          _sliderValue = state.temperatureLimit.toDouble().clamp(15.0, 50.0);
        }

        return Scaffold(
          key: const Key('controls_sensors_screen'),
          body: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Persistent High-Visibility Alarm Alert Banner
                if (state.isAlarmActive) _buildAlarmBanner(context),

                // 2. Disconnected / Link Status Gating Banner
                if (!state.canControl) _buildGatingBanner(context),

                // 3. Telemetry Overview (LM35 Temperature & Reed Door Sensor)
                _buildTelemetryCards(context, state),

                // 4. Temperature Threshold Limit Slider Card
                _buildTemperatureLimitCard(context, notifier, state),

                // 5. Appliance Relays Section (220V Lamp PA2 & Power Plug PA3)
                _buildRelayCards(context, notifier, state),

                // 6. Error Banner if present
                if (state.errorMessage != null)
                  _buildErrorBanner(context, notifier, state.errorMessage!),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildAlarmBanner(BuildContext context) {
    return Container(
      key: const Key('alarm_alert_banner'),
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.alarmActiveColor,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: AppTheme.alarmActiveColor.withValues(alpha: 0.35),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.warning_amber_rounded,
              color: Colors.white,
              size: 28,
            ),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SAFETY ALARM ACTIVE',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    letterSpacing: 0.5,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'WARNING: Temperature exceeded safety limit!',
                  key: Key('alarm_alert_text'),
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGatingBanner(BuildContext context) {
    return Container(
      key: const Key('disconnected_gating_banner'),
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.amber.shade900.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Colors.amber.shade800.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.link_off,
            size: 22,
            color: Colors.amber.shade900,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Controls disabled: Bluetooth not connected. Go to Bluetooth Settings to connect.',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Colors.amber.shade900,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTelemetryCards(BuildContext context, ApplianceState state) {
    final tempColor = state.isAlarmActive
        ? AppTheme.alarmActiveColor
        : (state.temperature != null ? AppTheme.primarySeed : Colors.grey);

    final doorBadgeColor = state.doorState == DoorState.open
        ? AppTheme.doorOpenColor
        : (state.doorState == DoorState.closed
            ? AppTheme.doorClosedColor
            : Colors.grey);

    final doorBadgeText = state.doorState == DoorState.open
        ? 'OPEN'
        : (state.doorState == DoorState.closed ? 'CLOSED' : 'UNKNOWN');

    final doorBadgeIcon = state.doorState == DoorState.open
        ? Icons.door_sliding_outlined
        : (state.doorState == DoorState.closed
            ? Icons.door_front_door
            : Icons.help_outline);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Temperature Telemetry Card
          Expanded(
            flex: 6,
            child: Card(
              key: const Key('temperature_card'),
              margin: EdgeInsets.zero,
              elevation: 2,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: state.isAlarmActive
                    ? const BorderSide(
                        color: AppTheme.alarmActiveColor, width: 2)
                    : BorderSide.none,
              ),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.thermostat,
                          size: 20,
                          color: tempColor,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Room Temp',
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(
                                color: Theme.of(context).colorScheme.outline,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      state.temperature != null
                          ? '${state.temperature!.toStringAsFixed(1)} °C'
                          : '--.- °C',
                      key: const Key('temperature_readout'),
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: tempColor,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      state.isAlarmActive
                          ? 'DANGER: OVER LIMIT'
                          : (state.temperature != null
                              ? 'Normal range'
                              : 'No data'),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: state.isAlarmActive
                            ? AppTheme.alarmActiveColor
                            : Theme.of(context).colorScheme.outline,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          // Door Contact Sensor Card
          Expanded(
            flex: 5,
            child: Card(
              key: const Key('door_status_card'),
              margin: EdgeInsets.zero,
              elevation: 2,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.security,
                          size: 20,
                          color: Theme.of(context).colorScheme.outline,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Door Contact',
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(
                                color: Theme.of(context).colorScheme.outline,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Container(
                      key: const Key('door_state_badge'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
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
                            size: 18,
                            color: doorBadgeColor,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            doorBadgeText,
                            key: const Key('door_state_text'),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: doorBadgeColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Reed sensor (PB2)',
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.outline,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTemperatureLimitCard(
    BuildContext context,
    ApplianceStateNotifier notifier,
    ApplianceState state,
  ) {
    final canInteract = state.canControl && !state.isLimitInFlight;
    final displayLimit = (_sliderValue ?? state.temperatureLimit.toDouble())
        .round()
        .clamp(15, 50);

    return Card(
      key: const Key('temperature_limit_card'),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .primaryContainer
                            .withValues(alpha: 0.4),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.speed,
                        size: 20,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Temperature Threshold',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Triggers ALARM when exceeded',
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context).colorScheme.outline,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color:
                        Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$displayLimit °C',
                    key: const Key('temperature_limit_value'),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Slider(
              key: const Key('temperature_limit_slider'),
              min: 15.0,
              max: 50.0,
              divisions: 35,
              value: displayLimit.toDouble(),
              onChanged: canInteract
                  ? (val) => setState(() => _sliderValue = val)
                  : null,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '15 °C',
                    style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(context).colorScheme.outline,
                    ),
                  ),
                  Text(
                    'Current limit: ${state.temperatureLimit} °C',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: Theme.of(context).colorScheme.outline,
                    ),
                  ),
                  Text(
                    '50 °C',
                    style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(context).colorScheme.outline,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                key: const Key('set_limit_button'),
                onPressed:
                    canInteract ? () => notifier.setLimit(displayLimit) : null,
                child: state.isLimitInFlight
                    ? const SizedBox(
                        key: Key('set_limit_spinner'),
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.check_circle_outline, size: 18),
                          SizedBox(width: 8),
                          Text('Set Limit'),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRelayCards(
    BuildContext context,
    ApplianceStateNotifier notifier,
    ApplianceState state,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8, top: 4),
            child: Text(
              'Appliance Relays',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ),
          // 220V Lamp Card (PA2)
          _buildActuatorCard(
            context: context,
            cardKey: const Key('lamp_relay_card'),
            title: '220V Lamp',
            subtitle: 'Relay pin PA2',
            icon: Icons.lightbulb,
            isOn: state.isLampOn,
            isInFlight: state.isLampInFlight,
            canControl: state.canControl,
            switchKey: const Key('lamp_switch'),
            spinnerKey: const Key('lamp_in_flight_spinner'),
            stateTextKey: const Key('lamp_state_text'),
            onToggle: (val) => notifier.setLamp(val),
          ),
          const SizedBox(height: 8),
          // Power Plug Card (PA3)
          _buildActuatorCard(
            context: context,
            cardKey: const Key('plug_relay_card'),
            title: 'Power Plug',
            subtitle: 'Relay pin PA3',
            icon: Icons.power,
            isOn: state.isPlugOn,
            isInFlight: state.isPlugInFlight,
            canControl: state.canControl,
            switchKey: const Key('plug_switch'),
            spinnerKey: const Key('plug_in_flight_spinner'),
            stateTextKey: const Key('plug_state_text'),
            onToggle: (val) => notifier.setPlug(val),
          ),
        ],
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
    required Key switchKey,
    required Key spinnerKey,
    required Key stateTextKey,
    required ValueChanged<bool> onToggle,
  }) {
    final activeColor = Theme.of(context).colorScheme.primary;

    return Card(
      key: cardKey,
      margin: EdgeInsets.zero,
      elevation: 1.5,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isOn
                    ? activeColor.withValues(alpha: 0.15)
                    : Theme.of(context).colorScheme.surfaceContainerHighest,
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 24,
                color:
                    isOn ? activeColor : Theme.of(context).colorScheme.outline,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        isOn ? 'ON' : 'OFF',
                        key: stateTextKey,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: isOn ? activeColor : Colors.grey,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.outline,
                    ),
                  ),
                ],
              ),
            ),
            if (isInFlight)
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: SizedBox(
                  key: spinnerKey,
                  width: 20,
                  height: 20,
                  child: const CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            Switch(
              key: switchKey,
              value: isOn,
              onChanged: canControl && !isInFlight ? onToggle : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorBanner(
    BuildContext context,
    ApplianceStateNotifier notifier,
    String errorMessage,
  ) {
    return Container(
      key: const Key('dashboard_error_banner'),
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            Icons.error_outline,
            color: Theme.of(context).colorScheme.error,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              errorMessage,
              style: TextStyle(
                fontSize: 12.5,
                color: Theme.of(context).colorScheme.onErrorContainer,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 18),
            onPressed: notifier.clearErrorMessage,
          ),
        ],
      ),
    );
  }
}
