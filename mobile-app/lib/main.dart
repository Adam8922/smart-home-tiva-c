import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'alerts/alerts.dart';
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
  final ScheduleRepository? initialScheduleRepository;
  final SpeechToTextService? initialSpeechService;
  final PhoneBuzzer? initialPhoneBuzzer;
  final bool initialUseMock;

  const HomeAppliancesApp({
    super.key,
    this.initialTransport,
    this.initialNotifier,
    this.initialDoorLogRepository,
    this.initialScheduleRepository,
    this.initialSpeechService,
    this.initialPhoneBuzzer,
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
  late ScheduleRepository _scheduleRepository;
  late SpeechToTextService _speechService;
  late PhoneBuzzerController _phoneBuzzerController;
  ThemeMode _themeMode = ThemeMode.system;
  bool _ownsNotifier = false;
  bool _ownsDoorLogRepository = false;
  bool _ownsScheduleRepository = false;

  static const String _themeModePrefKey = 'app_theme_mode';

  @override
  void initState() {
    super.initState();
    _loadThemeMode();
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

    if (widget.initialScheduleRepository != null) {
      _scheduleRepository = widget.initialScheduleRepository!;
      _ownsScheduleRepository = false;
    } else {
      _scheduleRepository = ScheduleRepository();
      _scheduleRepository.init();
      _ownsScheduleRepository = true;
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

    _scheduleRepository.attachNotifier(_notifier);

    // Buzz the phone whenever the board's hardware buzzer is buzzing.
    _phoneBuzzerController = PhoneBuzzerController(
      buzzer: widget.initialPhoneBuzzer ?? PlatformPhoneBuzzer(),
      notifier: _notifier,
    );
  }

  Future<void> _loadThemeMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_themeModePrefKey);
      if (saved == null || !mounted) return;
      final parsed = ThemeMode.values.firstWhere(
        (m) => m.name == saved,
        orElse: () => ThemeMode.system,
      );
      if (parsed != _themeMode && mounted) {
        setState(() => _themeMode = parsed);
      }
    } catch (_) {
      // Fallback to ThemeMode.system if SharedPreferences is unavailable.
    }
  }

  Future<void> _handleThemeModeChanged(ThemeMode mode) async {
    if (_themeMode == mode) return;
    setState(() => _themeMode = mode);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_themeModePrefKey, mode.name);
    } catch (_) {
      // Ignore persistence errors; in-memory theme still updates.
    }
  }

  void _handleToggleMock(bool useMock) async {
    if (_useMock == useMock && _ownsNotifier) return;

    _scheduleRepository.attachNotifier(null);
    _phoneBuzzerController.attachNotifier(null);

    // Disconnect and tear down active link
    await _notifier.disconnect();
    if (_ownsNotifier) {
      _notifier.dispose();
    }
    if (!mounted) return;

    final newTransport = useMock
        ? MockBluetoothTransport(autoAck: true)
        : RfcommBluetoothTransport();
    final newNotifier = ApplianceStateNotifier(
      transport: newTransport,
      doorLogRepository: _doorLogRepository,
    );
    _scheduleRepository.attachNotifier(newNotifier);
    _phoneBuzzerController.attachNotifier(newNotifier);

    setState(() {
      _useMock = useMock;
      _transport = newTransport;
      _notifier = newNotifier;
      _ownsNotifier = true;
    });
  }

  @override
  void dispose() {
    _scheduleRepository.attachNotifier(null);
    _phoneBuzzerController.dispose();
    if (_ownsNotifier) {
      _notifier.dispose();
    }
    if (_ownsDoorLogRepository) {
      _doorLogRepository.dispose();
    }
    if (_ownsScheduleRepository) {
      _scheduleRepository.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      notifier: _notifier,
      transport: _transport,
      doorLogRepository: _doorLogRepository,
      scheduleRepository: _scheduleRepository,
      speechService: _speechService,
      isMockTransport: _useMock || _transport is MockBluetoothTransport,
      onToggleMockTransport: _handleToggleMock,
      themeMode: _themeMode,
      onThemeModeChanged: _handleThemeModeChanged,
      child: MaterialApp(
        title: 'Home Appliances Control',
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: _themeMode,
        debugShowCheckedModeBanner: false,
        home: const HomeScreen(),
      ),
    );
  }
}
