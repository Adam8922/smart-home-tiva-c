import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/main.dart';
import 'package:mobile_app/state/appliance_state_notifier.dart';
import 'package:mobile_app/storage/door_log_repository.dart';
import 'package:mobile_app/transport/mock_bluetooth_transport.dart';
import 'package:mobile_app/ui/app_scope.dart';
import 'package:mobile_app/voice/speech_to_text_service.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

class FakeSpeechToText implements SpeechToText {
  bool initializeResult = true;
  bool permissionGranted = true;
  bool _listening = false;

  @override
  SpeechErrorListener? errorListener;
  @override
  SpeechStatusListener? statusListener;
  SpeechResultListener? lastResultListener;
  SpeechListenOptions? lastListenOptions;
  String? lastLocaleId;
  Duration? lastListenFor;
  Duration? lastPauseFor;

  int initializeCallCount = 0;
  int listenCallCount = 0;
  int stopCallCount = 0;
  int cancelCallCount = 0;

  @override
  Future<bool> get hasPermission async => permissionGranted;

  @override
  bool get isListening => _listening;

  @override
  Future<bool> initialize({
    SpeechErrorListener? onError,
    SpeechStatusListener? onStatus,
    dynamic debugLogging = false,
    Duration finalTimeout = SpeechToText.defaultFinalTimeout,
    List<SpeechConfigOption>? options,
  }) async {
    initializeCallCount++;
    // Mirrors SpeechToText.initialize behavior: only binds listeners on first
    // successful initialization.
    if (initializeCallCount == 1 || !initializeResult) {
      errorListener = onError;
      statusListener = onStatus;
    }
    return initializeResult;
  }

  @override
  Future<dynamic> listen({
    SpeechResultListener? onResult,
    Duration? listenFor,
    Duration? pauseFor,
    String? localeId,
    SpeechSoundLevelChange? onSoundLevelChange,
    dynamic cancelOnError = false,
    dynamic partialResults = true,
    dynamic onDevice = false,
    ListenMode listenMode = ListenMode.confirmation,
    dynamic sampleRate = 0,
    SpeechListenOptions? listenOptions,
  }) async {
    listenCallCount++;
    _listening = true;
    lastResultListener = onResult;
    lastListenOptions = listenOptions;
    lastLocaleId = listenOptions?.localeId ?? localeId;
    lastListenFor = listenOptions?.listenFor ?? listenFor;
    lastPauseFor = listenOptions?.pauseFor ?? pauseFor;
  }

  @override
  Future<void> stop() async {
    stopCallCount++;
    _listening = false;
  }

  @override
  Future<void> cancel() async {
    cancelCallCount++;
    _listening = false;
  }

  void emitResult(String words, {required bool finalResult}) {
    lastResultListener?.call(
      SpeechRecognitionResult(
        [SpeechRecognitionWords(words, null, 1.0)],
        finalResult ? 2 : 0,
      ),
    );
  }

  void emitError(String errorMsg, {bool permanent = false}) {
    errorListener?.call(SpeechRecognitionError(errorMsg, permanent));
  }

  void emitStatus(String status) {
    statusListener?.call(status);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubSpeechService implements SpeechToTextService {
  @override
  bool get isListening => false;

  @override
  Future<SpeechInitStatus> initialize({
    SpeechServiceErrorCallback? onError,
    SpeechServiceStatusCallback? onStatus,
  }) async =>
      SpeechInitStatus.ready;

  @override
  Future<void> startListening({
    required SpeechTranscriptCallback onFinalResult,
    SpeechTranscriptCallback? onPartialResult,
  }) async {}

  @override
  Future<void> stopListening() async {}

  @override
  Future<void> cancelListening() async {}
}

void main() {
  group('OsSpeechToTextService', () {
    test('initialize returns ready when recognizer initializes', () async {
      final fake = FakeSpeechToText()
        ..initializeResult = true
        ..permissionGranted = true;
      final service = OsSpeechToTextService(speechToText: fake);

      final status = await service.initialize();

      expect(status, SpeechInitStatus.ready);
    });

    test(
      'initialize returns permissionDenied when init fails and permission is denied',
      () async {
        final fake = FakeSpeechToText()
          ..initializeResult = false
          ..permissionGranted = false;
        final service = OsSpeechToTextService(speechToText: fake);

        final status = await service.initialize();

        expect(status, SpeechInitStatus.permissionDenied);
      },
    );

    test(
      'initialize returns unavailable when init fails despite granted permission',
      () async {
        final fake = FakeSpeechToText()
          ..initializeResult = false
          ..permissionGranted = true;
        final service = OsSpeechToTextService(speechToText: fake);

        final status = await service.initialize();

        expect(status, SpeechInitStatus.unavailable);
      },
    );

    test(
      'initialize forwards onError and onStatus and updates callbacks across calls',
      () async {
        final fake = FakeSpeechToText()..initializeResult = true;
        final service = OsSpeechToTextService(speechToText: fake);

        final firstErrors = <String>[];
        final secondErrors = <String>[];
        final statuses = <String>[];

        await service.initialize(
          onError: firstErrors.add,
          onStatus: statuses.add,
        );
        fake.emitError('error_speech_timeout');
        fake.emitStatus('listening');

        await service.initialize(
          onError: secondErrors.add,
          onStatus: statuses.add,
        );
        fake.emitError('error_network');
        fake.emitStatus('done');

        expect(firstErrors, ['error_speech_timeout']);
        expect(secondErrors, ['error_network']);
        expect(statuses, ['listening', 'done']);
      },
    );

    test(
      'startListening configures en_US, listenFor 10s, and pauseFor 3s',
      () async {
        final fake = FakeSpeechToText();
        final service = OsSpeechToTextService(speechToText: fake);

        await service.startListening(onFinalResult: (_) {});

        expect(fake.listenCallCount, 1);
        expect(fake.lastLocaleId, 'en_US');
        expect(fake.lastListenFor, const Duration(seconds: 10));
        expect(fake.lastPauseFor, const Duration(seconds: 3));
      },
    );

    test(
      'startListening delivers only finalResult transcripts and ignores partials',
      () async {
        final fake = FakeSpeechToText();
        final service = OsSpeechToTextService(speechToText: fake);
        final delivered = <String>[];

        await service.startListening(onFinalResult: delivered.add);

        fake.emitResult('turn', finalResult: false);
        fake.emitResult('turn on', finalResult: false);
        expect(delivered, isEmpty);

        fake.emitResult('turn on lamp', finalResult: true);
        expect(delivered, ['turn on lamp']);
      },
    );

    test(
      'stopListening, cancelListening, and isListening delegate to SpeechToText',
      () async {
        final fake = FakeSpeechToText();
        final service = OsSpeechToTextService(speechToText: fake);

        expect(service.isListening, isFalse);

        await service.startListening(onFinalResult: (_) {});
        expect(service.isListening, isTrue);

        await service.stopListening();
        expect(fake.stopCallCount, 1);
        expect(service.isListening, isFalse);

        await service.startListening(onFinalResult: (_) {});
        expect(service.isListening, isTrue);

        await service.cancelListening();
        expect(fake.cancelCallCount, 1);
        expect(service.isListening, isFalse);
      },
    );
  });

  group('AppScope & HomeAppliancesApp speechService DI', () {
    testWidgets(
      'HomeAppliancesApp exposes initialSpeechService via AppScope',
      (tester) async {
        final stubSpeech = _StubSpeechService();
        final transport = MockBluetoothTransport(autoAck: true);
        final doorRepo = DoorLogRepository();
        final notifier = ApplianceStateNotifier(
          transport: transport,
          doorLogRepository: doorRepo,
        );
        addTearDown(() async {
          await notifier.disconnect();
          notifier.dispose();
          doorRepo.dispose();
        });

        await tester.pumpWidget(
          HomeAppliancesApp(
            initialTransport: transport,
            initialNotifier: notifier,
            initialDoorLogRepository: doorRepo,
            initialSpeechService: stubSpeech,
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));

        final homeContext = tester.element(find.byType(Navigator));
        expect(AppScope.of(homeContext).speechService, same(stubSpeech));
      },
    );
  });
}
