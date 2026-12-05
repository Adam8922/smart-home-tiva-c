import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobile_app/main.dart';
import 'package:mobile_app/state/appliance_state_notifier.dart';
import 'package:mobile_app/storage/door_log_repository.dart';
import 'package:mobile_app/transport/mock_bluetooth_transport.dart';
import 'package:mobile_app/ui/app_scope.dart';
import 'package:mobile_app/ui/home_screen.dart';
import 'package:mobile_app/voice/speech_to_text_service.dart';
import 'package:mobile_app/voice/voice_command_controller.dart';

class FakeSpeechToTextService implements SpeechToTextService {
  SpeechInitStatus initStatus = SpeechInitStatus.ready;
  bool _listening = false;

  int initializeCallCount = 0;
  int startListeningCallCount = 0;
  int stopListeningCallCount = 0;
  int cancelListeningCallCount = 0;

  SpeechTranscriptCallback? _onFinalResult;
  SpeechServiceErrorCallback? _onError;
  SpeechServiceStatusCallback? _onStatus;

  @override
  bool get isListening => _listening;

  @override
  Future<SpeechInitStatus> initialize({
    SpeechServiceErrorCallback? onError,
    SpeechServiceStatusCallback? onStatus,
  }) async {
    initializeCallCount++;
    _onError = onError;
    _onStatus = onStatus;
    return initStatus;
  }

  @override
  Future<void> startListening({
    required SpeechTranscriptCallback onFinalResult,
    SpeechTranscriptCallback? onPartialResult,
  }) async {
    startListeningCallCount++;
    _listening = true;
    _onFinalResult = onFinalResult;
  }

  @override
  Future<void> stopListening() async {
    stopListeningCallCount++;
    _listening = false;
  }

  @override
  Future<void> cancelListening() async {
    cancelListeningCallCount++;
    _listening = false;
  }

  void emitFinalResult(String transcript) {
    _listening = false;
    _onFinalResult?.call(transcript);
  }

  void emitError(String reason) {
    _listening = false;
    _onError?.call(reason);
  }

  void emitStatus(String status) {
    _onStatus?.call(status);
  }
}

void main() {
  group('VoiceCommandController', () {
    late FakeSpeechToTextService speechService;
    late MockBluetoothTransport transport;
    late ApplianceStateNotifier notifier;
    late VoiceCommandController controller;

    setUp(() {
      speechService = FakeSpeechToTextService();
      transport = MockBluetoothTransport(autoAck: true);
      notifier = ApplianceStateNotifier(
        transport: transport,
        commandTimeout: const Duration(milliseconds: 100),
        syncTimeout: const Duration(milliseconds: 100),
      );
      controller = VoiceCommandController(
        speechService: speechService,
        applianceNotifier: notifier,
      );
    });

    tearDown(() async {
      controller.dispose();
      notifier.dispose();
      await transport.dispose();
    });

    test('starts in Idle, transitions to Listening on tap, and cancels on second tap', () async {
      expect(controller.state, isA<VoiceIdle>());

      await controller.onMicButtonPressed();
      expect(controller.state, isA<VoiceListening>());
      expect(speechService.initializeCallCount, 1);
      expect(speechService.startListeningCallCount, 1);

      await controller.onMicButtonPressed();
      expect(controller.state, isA<VoiceIdle>());
      expect(speechService.cancelListeningCallCount, 1);
    });
  });

  group('HomeScreen Voice Control Flow (Widget / Integration)', () {
    late FakeSpeechToTextService speechService;
    late MockBluetoothTransport transport;
    late ApplianceStateNotifier notifier;
    late DoorLogRepository doorLogRepository;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      speechService = FakeSpeechToTextService();
      transport = MockBluetoothTransport(autoAck: true);
      doorLogRepository = DoorLogRepository();
      notifier = ApplianceStateNotifier(
        transport: transport,
        doorLogRepository: doorLogRepository,
        commandTimeout: const Duration(milliseconds: 100),
        syncTimeout: const Duration(milliseconds: 100),
      );
      await notifier.connect('00:14:03:05:5A:B1');
    });

    tearDown(() async {
      notifier.dispose();
      doorLogRepository.dispose();
      await transport.dispose();
    });

    Widget createApp() {
      return HomeAppliancesApp(
        initialTransport: transport,
        initialNotifier: notifier,
        initialDoorLogRepository: doorLogRepository,
        initialSpeechService: speechService,
      );
    }

    testWidgets('renders circular mic button centered at bottom of HomeScreen', (tester) async {
      await tester.pumpWidget(createApp());
      await tester.pumpAndSettle();

      final buttonFinder = find.byKey(const Key('voice_command_button'));
      expect(buttonFinder, findsOneWidget);
      expect(
        find.descendant(of: buttonFinder, matching: find.byIcon(Icons.mic)),
        findsOneWidget,
      );

      final screenRect = tester.getRect(find.byKey(const Key('home_screen')));
      final buttonRect = tester.getRect(buttonFinder);
      expect(buttonRect.center.dx, moreOrLessEquals(screenRect.center.dx, epsilon: 2.0));
    });

    testWidgets('tap mic shows Listening... banner and second tap cancels to idle', (tester) async {
      await tester.pumpWidget(createApp());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('voice_status_banner')), findsNothing);

      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();

      expect(find.byKey(const Key('voice_status_banner')), findsOneWidget);
      expect(find.text('Listening...'), findsOneWidget);
      expect(speechService.isListening, isTrue);

      // Second tap cancels listening
      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();

      expect(find.byKey(const Key('voice_status_banner')), findsNothing);
      expect(speechService.cancelListeningCallCount, 1);
    });

    testWidgets('listen -> command preview -> cancel aborts without sending Bluetooth command', (tester) async {
      await tester.pumpWidget(createApp());
      await tester.pumpAndSettle();

      final initialSentCount = transport.sentLines.length;

      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();

      speechService.emitFinalResult('turn on the light');
      await tester.pump();

      // Shows exact command preview and transforms center button into Cancel
      expect(find.text('light turning on'), findsOneWidget);
      final buttonFinder = find.byKey(const Key('voice_command_button'));
      expect(
        find.descendant(of: buttonFinder, matching: find.byIcon(Icons.close)),
        findsOneWidget,
      );
      expect(find.byTooltip('Cancel'), findsOneWidget);

      // Tap Cancel during 2s grace period
      await tester.tap(buttonFinder);
      await tester.pump();

      expect(find.byKey(const Key('voice_status_banner')), findsNothing);
      expect(
        find.descendant(of: buttonFinder, matching: find.byIcon(Icons.mic)),
        findsOneWidget,
      );

      // Advance past 2 seconds to ensure nothing was dispatched
      await tester.pump(const Duration(seconds: 3));
      expect(transport.sentLines.length, initialSentCount);
      expect(notifier.state.isLampOn, isFalse);
    });

    testWidgets('listen -> command preview -> 2s dispatch executes Lamp, Plug, and Temperature Threshold', (tester) async {
      await tester.pumpWidget(createApp());
      await tester.pumpAndSettle();

      // 1. Lamp ON
      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      speechService.emitFinalResult('open lamp');
      await tester.pump();
      expect(find.text('light turning on'), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(transport.sentLines.last, 'LAMP:1');
      expect(notifier.state.isLampOn, isTrue);
      expect(find.byKey(const Key('voice_status_banner')), findsNothing);

      // 2. Plug ON
      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      speechService.emitFinalResult('turn on socket');
      await tester.pump();
      expect(find.text('plug turning on'), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(transport.sentLines.last, 'PLUG:1');
      expect(notifier.state.isPlugOn, isTrue);

      // 3. Temperature Threshold
      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      speechService.emitFinalResult('set temperature to 25');
      await tester.pump();
      expect(find.text('setting temp threshold to 25°C'), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(transport.sentLines.last, 'LIMIT:25');
      expect(notifier.state.temperatureLimit, 25);

      // 4. Lamp OFF & Plug OFF
      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      speechService.emitFinalResult('turn off light');
      await tester.pump();
      expect(find.text('light turning off'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(transport.sentLines.last, 'LAMP:0');
      expect(notifier.state.isLampOn, isFalse);

      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      speechService.emitFinalResult('close plug');
      await tester.pump();
      expect(find.text('plug turning off'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(transport.sentLines.last, 'PLUG:0');
      expect(notifier.state.isPlugOn, isFalse);
    });

    testWidgets('accepts optional speechService directly on HomeScreen', (tester) async {
      await tester.pumpWidget(
        AppScope(
          notifier: notifier,
          transport: transport,
          isMockTransport: true,
          child: MaterialApp(
            home: HomeScreen(speechService: speechService),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      expect(find.text('Listening...'), findsOneWidget);

      speechService.emitFinalResult('open lamp');
      await tester.pump();
      expect(find.text('light turning on'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(transport.sentLines.last, 'LAMP:1');
    });

    testWidgets('Close All voice flow previews "closing all devices", supports cancel, and dispatches closeAll after 2s', (tester) async {
      await notifier.setLamp(true);
      await notifier.setPlug(true);
      expect(notifier.state.isLampOn, isTrue);
      expect(notifier.state.isPlugOn, isTrue);

      await tester.pumpWidget(createApp());
      await tester.pumpAndSettle();

      final sentBeforeCancel = transport.sentLines.length;

      // 1. Cancel during 2s Pending Execution aborts without sending commands
      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      speechService.emitFinalResult('close all');
      await tester.pump();

      expect(find.text('closing all devices'), findsOneWidget);
      expect(find.byTooltip('Cancel'), findsOneWidget);

      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));

      expect(transport.sentLines.length, sentBeforeCancel);
      expect(notifier.state.isLampOn, isTrue);
      expect(notifier.state.isPlugOn, isTrue);

      // 2. Dispatch after 2s turns off both relays sequentially
      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      speechService.emitFinalResult('turn off everything');
      await tester.pump();

      expect(find.text('closing all devices'), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(notifier.state.isLampOn, isFalse);
      expect(notifier.state.isPlugOn, isFalse);
      expect(transport.sentLines.sublist(sentBeforeCancel), ['LAMP:0', 'PLUG:0']);
      expect(find.byKey(const Key('voice_status_banner')), findsNothing);

      // 3. Close All when both relays are already off succeeds with no wire traffic or error
      final sentBeforeAlreadyOff = transport.sentLines.length;
      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      speechService.emitFinalResult('switch off all');
      await tester.pump();
      expect(find.text('closing all devices'), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(transport.sentLines.length, sentBeforeAlreadyOff);
      expect(find.byKey(const Key('voice_status_banner')), findsNothing);

      // 4. Disconnecting before countdown expires surfaces error banner
      await notifier.disconnect();
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      speechService.emitFinalResult('close everything');
      await tester.pump();
      expect(find.text('closing all devices'), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('voice_status_banner')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('voice_status_banner')),
          matching: find.text('Cannot send command: not connected.'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('Security Mode voice flow previews enable/disable, supports cancel, dispatches SEC:1/SEC:0, and surfaces errors', (tester) async {
      await tester.pumpWidget(createApp());
      await tester.pumpAndSettle();

      final sentBeforeCancel = transport.sentLines.length;

      // 1. Cancel during 2s Pending Execution aborts without sending SEC:1
      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      speechService.emitFinalResult('arm security');
      await tester.pump();

      expect(find.text('enabling security mode'), findsOneWidget);
      expect(find.byTooltip('Cancel'), findsOneWidget);

      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));

      expect(transport.sentLines.length, sentBeforeCancel);
      expect(notifier.state.isSecurityModeEnabled, isFalse);

      // 2. Enable Security Mode after 2s sends SEC:1
      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      speechService.emitFinalResult('enable security mode');
      await tester.pump();

      expect(find.text('enabling security mode'), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(transport.sentLines.last, 'SEC:1');
      expect(notifier.state.isSecurityModeEnabled, isTrue);
      expect(find.byKey(const Key('voice_status_banner')), findsNothing);

      // 3. Disable Security Mode after 2s sends SEC:0
      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      speechService.emitFinalResult('disarm security');
      await tester.pump();

      expect(find.text('disabling security mode'), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(transport.sentLines.last, 'SEC:0');
      expect(notifier.state.isSecurityModeEnabled, isFalse);
      expect(find.byKey(const Key('voice_status_banner')), findsNothing);

      // 4. Command rejection (timeout) surfaces error banner
      transport.autoAck = false;
      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      speechService.emitFinalResult('turn on security mode');
      await tester.pump();

      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump();

      expect(find.byKey(const Key('voice_status_banner')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('voice_status_banner')),
          matching: find.textContaining('timed out'),
        ),
        findsOneWidget,
      );
      expect(notifier.state.isSecurityModeEnabled, isFalse);
    });
  });
}
