import 'package:material_ui/material_ui.dart';
import 'state/state.dart';
import 'storage/storage.dart';
import 'transport/transport.dart';
import 'ui/ui.dart';
import 'voice/speech_to_text_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const HomeAppliancesApp());
}

/// Root widget for the Home Appliances Controller application.
/// Provides [AppScope] dependency injection with automatic transport lifecycle management.
class HomeAppliancesApp extends StatefulWidget {
  final BluetoothTransport? initialTransport;
  final ApplianceStateNotifier? initialNotifier;
  final DoorLogRepository? initialDoorLogRepository;
  final SpeechToTextService? initialSpeechService;
  final bool initialUseMock;

  const HomeAppliancesApp({
    super.key,
    this.initialTransport,
    this.initialNotifier,
    this.initialDoorLogRepository,
    this.initialSpeechService,
    this.initialUseMock = true,
  });

  @override
  State<HomeAppliancesApp> createState() => _HomeAppliancesAppState();
}

class _HomeAppliancesAppState extends State<HomeAppliancesApp> {
  late bool _useMock;
  late BluetoothTransport _transport;
  late ApplianceStateNotifier _notifier;
  late DoorLogRepository _doorLogRepository;
  late SpeechToTextService _speechService;
  bool _ownsNotifier = false;
  bool _ownsDoorLogRepository = false;

  @override
  void initState() {
    super.initState();
    _useMock = widget.initialUseMock;
    _speechService = widget.initialSpeechService ?? OsSpeechToTextService();
    _transport = widget.initialTransport ??
        (_useMock
            ? MockBluetoothTransport(autoAck: true)
            : RfcommBluetoothTransport());

    if (widget.initialDoorLogRepository != null) {
      _doorLogRepository = widget.initialDoorLogRepository!;
      _ownsDoorLogRepository = false;
    } else {
      _doorLogRepository = DoorLogRepository();
      _doorLogRepository.init();
      _ownsDoorLogRepository = true;
    }

    if (widget.initialNotifier != null) {
      _notifier = widget.initialNotifier!;
      _ownsNotifier = false;
    } else {
      _notifier = ApplianceStateNotifier(
        transport: _transport,
        doorLogRepository: _doorLogRepository,
      );
      _ownsNotifier = true;
    }
  }

  void _handleToggleMock(bool useMock) async {
    if (_useMock == useMock && _ownsNotifier) return;

    // Disconnect and tear down active link
    await _notifier.disconnect();
    if (_ownsNotifier) {
      _notifier.dispose();
    }

    final newTransport = useMock
        ? MockBluetoothTransport(autoAck: true)
        : RfcommBluetoothTransport();
    final newNotifier = ApplianceStateNotifier(
      transport: newTransport,
      doorLogRepository: _doorLogRepository,
    );

    setState(() {
      _useMock = useMock;
      _transport = newTransport;
      _notifier = newNotifier;
      _ownsNotifier = true;
    });
  }

  @override
  void dispose() {
    if (_ownsNotifier) {
      _notifier.dispose();
    }
    if (_ownsDoorLogRepository) {
      _doorLogRepository.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      notifier: _notifier,
      transport: _transport,
      doorLogRepository: _doorLogRepository,
      speechService: _speechService,
      isMockTransport: _useMock || _transport is MockBluetoothTransport,
      onToggleMockTransport: _handleToggleMock,
      child: MaterialApp(
        title: 'Home Appliances Control',
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ThemeMode.system,
        debugShowCheckedModeBanner: false,
        home: const HomeScreen(),
      ),
    );
  }
}
