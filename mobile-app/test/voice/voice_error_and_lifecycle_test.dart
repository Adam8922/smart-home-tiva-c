import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobile_app/main.dart';
import 'package:mobile_app/state/appliance_state_notifier.dart';
import 'package:mobile_app/storage/door_log_repository.dart';
import 'package:mobile_app/transport/mock_bluetooth_transport.dart';
import 'package:mobile_app/voice/speech_to_text_service.dart';
import 'package:mobile_app/voice/voice_command_controller.dart';

class FakeSpeechToTextService implements SpeechToTextService {
  SpeechInitStatus initStatus = SpeechInitStatus.ready;
  Completer<SpeechInitStatus>? pendingInitCompleter;
  Object? startListeningError;
  bool _listening = false;

  int initializeCallCount = 0;
  int startListeningCallCount = 0;
  int stopListeningCallCount = 0;
  int cancelListeningCallCount = 0;

  SpeechTranscriptCallback? _onFinalResult;
  SpeechServiceErrorCallback? _onError;

  @override
  bool get isListening => _listening;

  @override
  Future<SpeechInitStatus> initialize({
    SpeechServiceErrorCallback? onError,
    SpeechServiceStatusCallback? onStatus,
  }) async {
    initializeCallCount++;
    _onError = onError;
    if (pendingInitCompleter != null) {
      return pendingInitCompleter!.future;
    }
    return initStatus;
  }

  @override
  Future<void> startListening({
    required SpeechTranscriptCallback onFinalResult,
    SpeechTranscriptCallback? onPartialResult,
  }) async {
    startListeningCallCount++;
    if (startListeningError != null) {
      throw startListeningError!;
    }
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
}

void main() {
  group('VoiceCommandController Error & Lifecycle Guards', () {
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

    test('guards against double-taps while initialize() is in flight', () async {
      final initCompleter = Completer<SpeechInitStatus>();
      speechService.pendingInitCompleter = initCompleter;

      final firstTap = controller.onMicButtonPressed();
      final secondTap = controller.onMicButtonPressed();

      expect(speechService.initializeCallCount, 1);
      expect(speechService.startListeningCallCount, 0);

      initCompleter.complete(SpeechInitStatus.ready);
      await Future.wait([firstTap, secondTap]);

      expect(controller.state, isA<VoiceListening>());
      expect(speechService.initializeCallCount, 1);
      expect(speechService.startListeningCallCount, 1);
    });

    test('does not start listening if cancelActiveOperations() is called while initialize() is in flight', () async {
      final initCompleter = Completer<SpeechInitStatus>();
      speechService.pendingInitCompleter = initCompleter;

      final tapFuture = controller.onMicButtonPressed();
      controller.cancelActiveOperations();

      initCompleter.complete(SpeechInitStatus.ready);
      await tapFuture;

      expect(controller.state, isA<VoiceIdle>());
      expect(speechService.startListeningCallCount, 0);
    });

    test('transitions to VoiceError if startListening() throws instead of staying in VoiceListening', () async {
      speechService.startListeningError = StateError('mic hardware failure');

      await controller.onMicButtonPressed();

      expect(controller.state, isA<VoiceError>());
      final errorState = controller.state as VoiceError;
      expect(errorState.message, contains('Speech recognition error:'));
    });

    test('failed dispatch timeout does not overwrite a newer listening session', () async {
      final slowTransport = MockBluetoothTransport(autoAck: false);
      final slowNotifier = ApplianceStateNotifier(
        transport: slowTransport,
        commandTimeout: const Duration(milliseconds: 80),
        syncTimeout: const Duration(milliseconds: 80),
      );
      await slowNotifier.connect('00:14:03:05:5A:B1');

      final localController = VoiceCommandController(
        speechService: speechService,
        applianceNotifier: slowNotifier,
        pendingDuration: const Duration(milliseconds: 20),
      );

      await localController.onMicButtonPressed();
      speechService.emitFinalResult('open lamp');
      expect(localController.state, isA<VoicePendingExecution>());

      // Wait for pending timer to fire and start setLamp (which will time out at 80ms).
      await Future<void>.delayed(const Duration(milliseconds: 35));
      expect(localController.state, isA<VoiceIdle>());

      // User starts a new listening session before the 80ms timeout completes.
      await localController.onMicButtonPressed();
      expect(localController.state, isA<VoiceListening>());

      // Wait past the 80ms command timeout.
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(localController.state, isA<VoiceListening>());

      localController.dispose();
      slowNotifier.dispose();
      await slowTransport.dispose();
    });
  });

  group('HomeScreen Voice Error Feedback & Lifecycle Cleanup (Widget)', () {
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

    testWidgets('unrecognized speech displays "Command not recognized" with no countdown', (tester) async {
      await tester.pumpWidget(createApp());
      await tester.pumpAndSettle();

      final initialSentCount = transport.sentLines.length;

      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      speechService.emitFinalResult('play some music');
      await tester.pump();

      expect(find.byKey(const Key('voice_status_banner')), findsOneWidget);
      expect(find.text('Command not recognized'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('voice_command_button')),
          matching: find.byIcon(Icons.mic),
        ),
        findsOneWidget,
      );
      expect(find.byTooltip('Cancel'), findsNothing);

      await tester.pump(const Duration(seconds: 2));
      expect(transport.sentLines.length, initialSentCount);
    });

    testWidgets('out-of-range temperature displays "Temperature must be between 15°C and 50°C" with no countdown', (tester) async {
      await tester.pumpWidget(createApp());
      await tester.pumpAndSettle();

      final initialSentCount = transport.sentLines.length;

      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      speechService.emitFinalResult('set temperature to 10');
      await tester.pump();

      expect(find.text('Temperature must be between 15°C and 50°C'), findsOneWidget);
      expect(find.byTooltip('Cancel'), findsNothing);

      await tester.pump(const Duration(seconds: 2));
      expect(transport.sentLines.length, initialSentCount);
    });

    testWidgets('displays specific OS/recognizer errors for permission denied, unavailable, empty transcript, and onError codes', (tester) async {
      await tester.pumpWidget(createApp());
      await tester.pumpAndSettle();

      // 1. Permission denied
      speechService.initStatus = SpeechInitStatus.permissionDenied;
      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      expect(find.text('Microphone permission denied'), findsOneWidget);

      // 2. Unavailable
      speechService.initStatus = SpeechInitStatus.unavailable;
      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      expect(find.text('Speech recognition unavailable on this device'), findsOneWidget);

      // 3. Empty transcript
      speechService.initStatus = SpeechInitStatus.ready;
      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      speechService.emitFinalResult('   ');
      await tester.pump();
      expect(find.text('Speech recognition error: empty transcript'), findsOneWidget);

      // 4. onError codes (e.g. no speech matched, listening timed out)
      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      speechService.emitError('no speech matched');
      await tester.pump();
      expect(find.text('Speech recognition error: no speech matched'), findsOneWidget);

      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      speechService.emitError('listening timed out');
      await tester.pump();
      expect(find.text('Speech recognition error: listening timed out'), findsOneWidget);
    });

    testWidgets('surfaces Bluetooth disconnected failure in error banner when 2s countdown expires', (tester) async {
      await notifier.disconnect();
      await tester.pumpWidget(createApp());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      speechService.emitFinalResult('open lamp');
      await tester.pump();
      expect(find.text('light turning on'), findsOneWidget);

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

    testWidgets('surfaces command timeout failure in error banner when 2s countdown expires', (tester) async {
      await tester.pumpWidget(createApp());
      await tester.pumpAndSettle();

      transport.autoAck = false;

      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      speechService.emitFinalResult('open plug');
      await tester.pump();
      expect(find.text('plug turning on'), findsOneWidget);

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
    });

    testWidgets('error banner auto-dismisses after 3 seconds', (tester) async {
      await tester.pumpWidget(createApp());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      speechService.emitFinalResult('nonsense phrase');
      await tester.pump();

      expect(find.text('Command not recognized'), findsOneWidget);

      // Still visible just before 3 seconds
      await tester.pump(const Duration(milliseconds: 2900));
      expect(find.text('Command not recognized'), findsOneWidget);

      // Dismissed at 3 seconds
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const Key('voice_status_banner')), findsNothing);
    });

    testWidgets('tapping mic button while error is shown immediately starts a new listening attempt', (tester) async {
      await tester.pumpWidget(createApp());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      speechService.emitFinalResult('nonsense phrase');
      await tester.pump();
      expect(find.text('Command not recognized'), findsOneWidget);

      // Immediate retry on tap
      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();

      expect(find.text('Listening...'), findsOneWidget);
      expect(find.text('Command not recognized'), findsNothing);
      expect(speechService.isListening, isTrue);
    });

    testWidgets('cancels active listening and pending timers on app backgrounding', (tester) async {
      await tester.pumpWidget(createApp());
      await tester.pumpAndSettle();

      final initialSentCount = transport.sentLines.length;

      // 1. Backgrounding while listening
      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      expect(find.text('Listening...'), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();

      expect(find.byKey(const Key('voice_status_banner')), findsNothing);
      expect(speechService.cancelListeningCallCount, 1);
      expect(speechService.isListening, isFalse);

      // Resume app before starting a second voice command
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();

      // 2. Backgrounding while pending execution
      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      speechService.emitFinalResult('open lamp');
      await tester.pump();
      expect(find.text('light turning on'), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();

      expect(find.byKey(const Key('voice_status_banner')), findsNothing);
      await tester.pump(const Duration(seconds: 3));
      expect(transport.sentLines.length, initialSentCount);
    });

    testWidgets('cancels active listening and pending timers on widget dispose', (tester) async {
      await tester.pumpWidget(createApp());
      await tester.pumpAndSettle();

      final initialSentCount = transport.sentLines.length;

      // Dispose while listening
      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      expect(speechService.isListening, isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(speechService.cancelListeningCallCount, 1);

      // Re-mount, enter PendingExecution, then dispose
      await tester.pumpWidget(createApp());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('voice_command_button')));
      await tester.pump();
      speechService.emitFinalResult('open plug');
      await tester.pump();
      expect(find.text('plug turning on'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 3));
      expect(transport.sentLines.length, initialSentCount);
    });
  });
}
