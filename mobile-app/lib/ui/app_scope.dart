import 'package:material_ui/material_ui.dart';
import '../state/appliance_state_notifier.dart';
import '../storage/door_log_repository.dart';
import '../storage/schedule_repository.dart';
import '../transport/bluetooth_transport.dart';
import '../transport/mock_bluetooth_transport.dart';
import '../voice/speech_to_text_service.dart';

/// Top-level inherited dependency container providing reactive access to the
/// [ApplianceStateNotifier], active [BluetoothTransport], [DoorLogRepository],
/// [ScheduleRepository], [SpeechToTextService], and developer simulator hooks.
class AppScope extends InheritedNotifier<ApplianceStateNotifier> {
  @override
  ApplianceStateNotifier get notifier => super.notifier!;
  final BluetoothTransport transport;
  final DoorLogRepository? doorLogRepository;
  final ScheduleRepository? scheduleRepository;
  final SpeechToTextService? speechService;
  final bool isMockTransport;
  final ValueChanged<bool>? onToggleMockTransport;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode>? onThemeModeChanged;

  const AppScope({
    super.key,
    required ApplianceStateNotifier notifier,
    required this.transport,
    this.doorLogRepository,
    this.scheduleRepository,
    this.speechService,
    required this.isMockTransport,
    this.onToggleMockTransport,
    this.themeMode = ThemeMode.system,
    this.onThemeModeChanged,
    required super.child,
  }) : super(notifier: notifier);

  /// Safe accessor to retrieve the mock transport if active.
  MockBluetoothTransport? get mockTransport =>
      transport is MockBluetoothTransport ? (transport as MockBluetoothTransport) : null;

  /// Safe accessor to retrieve the door log repository if provided.
  DoorLogRepository? get doorLogRepo => doorLogRepository;

  /// Safe accessor to retrieve the schedule repository if provided.
  ScheduleRepository? get scheduleRepo => scheduleRepository;

  /// Retrieves the nearest [AppScope] ancestor, or null if not found.
  static AppScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<AppScope>();
  }

  /// Retrieves the nearest [AppScope] ancestor, throwing an assertion error if not present.
  static AppScope of(BuildContext context) {
    final scope = maybeOf(context);
    assert(scope != null, 'No AppScope found in the current widget context.');
    return scope!;
  }
}
