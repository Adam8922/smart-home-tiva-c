import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Outcome of initializing the speech-to-text service.
enum SpeechInitStatus {
  /// Speech recognition is available and microphone permission is granted.
  ready,

  /// Microphone permission was denied by the user or OS.
  permissionDenied,

  /// Speech recognition service is unavailable on this device.
  unavailable,
}

/// Callback invoked when a final speech transcript is produced.
typedef SpeechTranscriptCallback = void Function(String transcript);

/// Callback invoked when the speech recognizer reports an error reason.
typedef SpeechServiceErrorCallback = void Function(String reason);

/// Callback invoked when the speech recognizer status changes.
typedef SpeechServiceStatusCallback = void Function(String status);

/// Thin abstraction over OS-native speech-to-text recognition.
abstract class SpeechToTextService {
  /// Initializes the speech recognizer and checks microphone permission.
  Future<SpeechInitStatus> initialize({
    SpeechServiceErrorCallback? onError,
    SpeechServiceStatusCallback? onStatus,
  });

  /// Starts listening for English (`en_US`) speech, delivering interim
  /// transcripts to [onPartialResult] and final transcripts to [onFinalResult].
  Future<void> startListening({
    required SpeechTranscriptCallback onFinalResult,
    SpeechTranscriptCallback? onPartialResult,
  });

  /// Stops the current listening session.
  Future<void> stopListening();

  /// Cancels the current listening session without emitting a final result.
  Future<void> cancelListening();

  /// Whether the recognizer is currently listening.
  bool get isListening;
}

/// OS-native [SpeechToTextService] backed by `package:speech_to_text`.
class OsSpeechToTextService implements SpeechToTextService {
  static const String defaultLocaleId = 'en_US';
  static const Duration defaultListenFor = Duration(seconds: 10);
  static const Duration defaultPauseFor = Duration(seconds: 3);

  final SpeechToText _speech;
  SpeechServiceErrorCallback? _onError;
  SpeechServiceStatusCallback? _onStatus;

  OsSpeechToTextService({SpeechToText? speechToText})
      : _speech = speechToText ?? SpeechToText();

  @override
  bool get isListening => _speech.isListening;

  @override
  Future<SpeechInitStatus> initialize({
    SpeechServiceErrorCallback? onError,
    SpeechServiceStatusCallback? onStatus,
  }) async {
    _onError = onError;
    _onStatus = onStatus;

    final initialized = await _speech.initialize(
      onError: _handleError,
      onStatus: _handleStatus,
    );
    if (initialized) {
      return SpeechInitStatus.ready;
    }

    final hasPermission = await _speech.hasPermission;
    return hasPermission
        ? SpeechInitStatus.unavailable
        : SpeechInitStatus.permissionDenied;
  }

  @override
  Future<void> startListening({
    required SpeechTranscriptCallback onFinalResult,
    SpeechTranscriptCallback? onPartialResult,
  }) async {
    await _speech.listen(
      onResult: (SpeechRecognitionResult result) {
        if (result.finalResult) {
          onFinalResult(result.recognizedWords);
        } else {
          onPartialResult?.call(result.recognizedWords);
        }
      },
      listenOptions: SpeechListenOptions(
        localeId: defaultLocaleId,
        listenFor: defaultListenFor,
        pauseFor: defaultPauseFor,
        partialResults: true,
        cancelOnError: true,
        listenMode: ListenMode.confirmation,
      ),
    );
  }

  @override
  Future<void> stopListening() => _speech.stop();

  @override
  Future<void> cancelListening() => _speech.cancel();

  void _handleError(SpeechRecognitionError error) {
    _onError?.call(error.errorMsg);
  }

  void _handleStatus(String status) {
    _onStatus?.call(status);
  }
}
