import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../state/appliance_state.dart';
import '../state/appliance_state_notifier.dart';
import 'app_scope.dart';
import 'app_theme.dart';
import 'status_banners.dart';

/// Dedicated screen for configuring the overtemperature alarm threshold
/// using a 240-degree circular rotary dial (`15 °C`–`50 °C`).
class TemperatureThresholdScreen extends StatefulWidget {
  final ApplianceStateNotifier? notifier;

  const TemperatureThresholdScreen({
    super.key,
    this.notifier,
  });

  @override
  State<TemperatureThresholdScreen> createState() =>
      _TemperatureThresholdScreenState();
}

class _TemperatureThresholdScreenState
    extends State<TemperatureThresholdScreen> {
  static const int _minLimit = 15;
  static const int _maxLimit = 50;

  int? _draftLimit;
  int? _syncedLimit;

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
  Widget build(BuildContext context) {
    final notifier = _resolveNotifier(context);
    final theme = Theme.of(context);

    return ListenableBuilder(
      listenable: notifier,
      builder: (context, _) {
        final state = notifier.state;

        // Keep local draft synced with remote limit when no update is in flight.
        if (!state.isLimitInFlight && _syncedLimit != state.temperatureLimit) {
          _syncedLimit = state.temperatureLimit;
          _draftLimit = state.temperatureLimit.clamp(_minLimit, _maxLimit);
        }

        final displayLimit =
            (_draftLimit ?? state.temperatureLimit).clamp(_minLimit, _maxLimit);
        final canInteract = state.canControl && !state.isLimitInFlight;

        return Scaffold(
          key: const Key('temperature_threshold_screen'),
          appBar: AppBar(
            leading: IconButton(
              icon: Icon(
                Icons.arrow_back,
                color: theme.colorScheme.primary,
              ),
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            title: const Text('Temperature Threshold'),
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (state.isAlarmActive) const AlarmAlertBanner(),
                  if (state.errorMessage != null)
                    AppErrorBanner(
                      bannerKey: const Key('threshold_error_banner'),
                      message: state.errorMessage!,
                      onDismiss: notifier.clearErrorMessage,
                    ),
                  Container(
                    padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
                    decoration: AppTheme.cardDecoration(
                      context,
                      borderRadius: 24,
                    ),
                    child: Column(
                      children: [
                        _buildMetricsRow(context, state),
                        const SizedBox(height: 28),
                        _buildTargetReadout(context, displayLimit),
                        const SizedBox(height: 24),
                        _TemperatureRotaryDial(
                          value: displayLimit,
                          min: _minLimit,
                          max: _maxLimit,
                          enabled: canInteract,
                          onChanged: (nextLimit) {
                            setState(() => _draftLimit = nextLimit);
                          },
                        ),
                        const SizedBox(height: 28),
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: ElevatedButton(
                            key: const Key('set_limit_button'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: theme.colorScheme.primary,
                              foregroundColor: theme.colorScheme.onPrimary,
                              disabledBackgroundColor: theme
                                  .colorScheme.onSurface
                                  .withValues(alpha: 0.12),
                            ),
                            onPressed: canInteract
                                ? () => notifier.setLimit(displayLimit)
                                : null,
                            child: state.isLimitInFlight
                                ? SizedBox(
                                    key: const Key('set_limit_spinner'),
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: theme.colorScheme.primary,
                                    ),
                                  )
                                : const Text(
                                    'Set Limit',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildMetricsRow(BuildContext context, ApplianceState state) {
    final theme = Theme.of(context);
    final secondaryColor = theme.colorScheme.onSurfaceVariant;
    final primaryColor = theme.colorScheme.onSurface;
    final tempText = state.temperature != null
        ? '${state.temperature!.toStringAsFixed(1)} °C'
        : '--.- °C';

    return Row(
      children: [
        Expanded(
          child: Column(
            children: [
              Text(
                'Current temp.',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: secondaryColor,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                tempText,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: primaryColor,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Column(
            children: [
              Text(
                'Current limit',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: secondaryColor,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${state.temperatureLimit} °C',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: primaryColor,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTargetReadout(BuildContext context, int displayLimit) {
    final theme = Theme.of(context);
    final secondaryColor = theme.colorScheme.onSurfaceVariant;

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(
              Icons.thermostat,
              size: 26,
              color: secondaryColor,
            ),
            const SizedBox(width: 4),
            Text(
              '$displayLimit °C',
              key: const Key('temperature_limit_value'),
              style: TextStyle(
                fontSize: 42,
                fontWeight: FontWeight.w700,
                height: 1.05,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'TEMPERATURE THRESHOLD',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.2,
            color: secondaryColor,
          ),
        ),
      ],
    );
  }
}

/// Interactive 240-degree clockwise circular rotary dial spanning [min]..[max].
///
/// The active arc sweeps clockwise from `150°` (bottom-left) to `390°` (`30°`,
/// bottom-right), leaving a `120°` bottom dead-zone that clamps touches to the
/// nearest endpoint.
class _TemperatureRotaryDial extends StatelessWidget {
  static const double _dialSize = 220;
  static const double _startAngleDeg = 150.0;
  static const double _sweepAngleDeg = 240.0;

  final int value;
  final int min;
  final int max;
  final bool enabled;
  final ValueChanged<int> onChanged;

  const _TemperatureRotaryDial({
    required this.value,
    required this.min,
    required this.max,
    required this.enabled,
    required this.onChanged,
  });

  void _updateFromLocalPosition(Offset localPosition) {
    final center = const Offset(_dialSize / 2, _dialSize / 2);
    final dx = localPosition.dx - center.dx;
    final dy = localPosition.dy - center.dy;

    final angleDeg = (math.atan2(dy, dx) * 180.0 / math.pi + 360.0) % 360.0;
    final relativeDeg = (angleDeg - _startAngleDeg + 360.0) % 360.0;

    final double fraction;
    if (relativeDeg <= _sweepAngleDeg) {
      fraction = relativeDeg / _sweepAngleDeg;
    } else {
      // 120° bottom dead-zone (relativeDeg in 240..360, midpoint at 300).
      fraction = relativeDeg < 300.0 ? 1.0 : 0.0;
    }

    final nextValue = (min + fraction * (max - min)).round().clamp(min, max);
    if (nextValue != value) {
      onChanged(nextValue);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final secondaryColor = theme.colorScheme.onSurfaceVariant;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            Opacity(
              opacity: enabled ? 1.0 : 0.55,
              child: GestureDetector(
                key: const Key('temperature_limit_dial'),
                behavior: HitTestBehavior.opaque,
                onTapDown: enabled
                    ? (details) => _updateFromLocalPosition(details.localPosition)
                    : null,
                onPanStart: enabled
                    ? (details) => _updateFromLocalPosition(details.localPosition)
                    : null,
                onPanUpdate: enabled
                    ? (details) => _updateFromLocalPosition(details.localPosition)
                    : null,
                child: SizedBox(
                  width: _dialSize,
                  height: _dialSize,
                  child: CustomPaint(
                    painter: _TemperatureDialPainter(
                      value: value,
                      min: min,
                      max: max,
                      activeColor: theme.colorScheme.primary,
                      inactiveColor:
                          theme.colorScheme.outlineVariant.withValues(alpha: 0.7),
                      knobColor: theme.brightness == Brightness.light
                          ? AppTheme.lightSurface
                          : theme.colorScheme.surfaceContainerHigh,
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              bottom: 24,
              child: Text(
                '$min °C',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: secondaryColor,
                ),
              ),
            ),
            Positioned(
              right: 0,
              bottom: 24,
              child: Text(
                '$max °C',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: secondaryColor,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _TemperatureDialPainter extends CustomPainter {
  static const double _startAngleRad = 150.0 * math.pi / 180.0;
  static const double _sweepAngleRad = 240.0 * math.pi / 180.0;

  final int value;
  final int min;
  final int max;
  final Color activeColor;
  final Color inactiveColor;
  final Color knobColor;

  const _TemperatureDialPainter({
    required this.value,
    required this.min,
    required this.max,
    required this.activeColor,
    required this.inactiveColor,
    required this.knobColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerTickRadius = size.width * 0.45;
    final innerTickRadius = size.width * 0.40;
    final knobRadius = size.width * 0.34;
    final totalSteps = max - min;
    final currentStep = (value - min).clamp(0, totalSteps);

    // 1. Radial tick marks around the 240° clockwise arc
    final tickPaint = Paint()
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    for (var step = 0; step <= totalSteps; step++) {
      final fraction = step / totalSteps;
      final angle = _startAngleRad + fraction * _sweepAngleRad;
      final cosA = math.cos(angle);
      final sinA = math.sin(angle);

      tickPaint.color = step <= currentStep ? activeColor : inactiveColor;
      final p1 = Offset(
        center.dx + innerTickRadius * cosA,
        center.dy + innerTickRadius * sinA,
      );
      final p2 = Offset(
        center.dx + outerTickRadius * cosA,
        center.dy + outerTickRadius * sinA,
      );
      canvas.drawLine(p1, p2, tickPaint);
    }

    // 2. Soft drop shadow beneath the white circular knob
    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.08)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
    canvas.drawCircle(
      center.translate(0, 4),
      knobRadius,
      shadowPaint,
    );

    // 3. Knob body and subtle rim
    final knobPaint = Paint()..color = knobColor;
    canvas.drawCircle(center, knobRadius, knobPaint);

    final rimPaint = Paint()
      ..color = inactiveColor.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawCircle(center, knobRadius, rimPaint);

    // 4. Active blue indicator dot near the edge of the knob
    final activeAngle =
        _startAngleRad + (currentStep / totalSteps) * _sweepAngleRad;
    final dotOrbit = knobRadius - 14.0;
    final dotCenter = Offset(
      center.dx + dotOrbit * math.cos(activeAngle),
      center.dy + dotOrbit * math.sin(activeAngle),
    );
    final dotPaint = Paint()..color = activeColor;
    canvas.drawCircle(dotCenter, 4.5, dotPaint);
  }

  @override
  bool shouldRepaint(covariant _TemperatureDialPainter oldDelegate) {
    return oldDelegate.value != value ||
        oldDelegate.min != min ||
        oldDelegate.max != max ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.inactiveColor != inactiveColor ||
        oldDelegate.knobColor != knobColor;
  }
}
