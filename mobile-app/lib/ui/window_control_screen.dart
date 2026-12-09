import 'package:material_ui/material_ui.dart';

import '../protocol/events.dart';
import '../state/appliance_state_notifier.dart';
import 'status_banners.dart';

class WindowControlScreen extends StatefulWidget {
  final ApplianceStateNotifier notifier;

  const WindowControlScreen({super.key, required this.notifier});

  @override
  State<WindowControlScreen> createState() => _WindowControlScreenState();
}

class _WindowControlScreenState extends State<WindowControlScreen> {
  double? _draggingPercent;

  String _statusLabel(MotorState motorState) {
    switch (motorState) {
      case MotorState.opening:
        return 'Opening...';
      case MotorState.closing:
        return 'Closing...';
      case MotorState.open:
        return 'Open';
      case MotorState.closed:
        return 'Closed';
      case MotorState.stopped:
        return 'Stopped';
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.notifier,
      builder: (context, _) {
        final state = widget.notifier.state;
        final canControl = state.canControl && !state.isMotorInFlight;
        final displayPercent =
            (_draggingPercent ?? state.motorPercent.toDouble()).clamp(
          0.0,
          100.0,
        ).toDouble();
        final theme = Theme.of(context);
        final accent = theme.colorScheme.primary;

        return Scaffold(
          key: const Key('window_control_screen'),
          appBar: AppBar(title: const Text('Window control')),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (state.errorMessage != null)
                    AppErrorBanner(
                      bannerKey: const Key('window_error_banner'),
                      message: state.errorMessage!,
                      onDismiss: widget.notifier.clearErrorMessage,
                    ),
                  Card(
                    key: const Key('window_detail_status_card'),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Row(
                        children: [
                          Icon(Icons.window_outlined, size: 32, color: accent),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _statusLabel(state.motorState),
                                  key: const Key('window_detail_state_text'),
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Position: ${state.motorPercent}%',
                                  key: const Key('window_detail_position_text'),
                                  style: theme.textTheme.bodyMedium,
                                ),
                              ],
                            ),
                          ),
                          if (state.isMotorInFlight)
                            const SizedBox(
                              key: Key('window_detail_in_flight_spinner'),
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text('Window position', style: theme.textTheme.titleSmall),
                  Slider(
                    key: const Key('window_position_slider'),
                    value: displayPercent,
                    min: 0,
                    max: 100,
                    divisions: 20,
                    label: '${displayPercent.round()}%',
                    onChanged: canControl
                        ? (value) => setState(() => _draggingPercent = value)
                        : null,
                    onChangeEnd: canControl
                        ? (value) {
                            setState(() => _draggingPercent = null);
                            widget.notifier.setMotorPercent(value.round());
                          }
                        : null,
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          key: const Key('window_open_button'),
                          onPressed:
                              canControl ? widget.notifier.openMotor : null,
                          child: const Text('Open'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          key: const Key('window_stop_button'),
                          onPressed:
                              canControl ? widget.notifier.stopMotor : null,
                          child: const Text('Stop'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          key: const Key('window_close_button'),
                          onPressed:
                              canControl ? widget.notifier.closeMotor : null,
                          child: const Text('Close'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
