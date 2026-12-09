import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:mobile_app/state/appliance_state_notifier.dart';
import 'package:mobile_app/voice/speech_to_text_service.dart';
import 'package:mobile_app/voice/voice_intent_parser.dart';

/// UI and execution state for the press-and-hold voice command flow.
sealed class VoiceCommandState {
  const VoiceCommandState();
}

/// Default resting state when no voice command is active.
final class VoiceIdle extends VoiceCommandState {
  const VoiceIdle();
}

/// Active speech recognition state while capturing user speech.
final class VoiceListening extends VoiceCommandState {
  final String partialTranscript;

  const VoiceListening({this.partialTranscript = ''});
}

/// A parsed intent is dispatched immediately after speech capture ends.
final class VoicePendingExecution extends VoiceCommandState {
  final VoiceIntent intent;

  const VoicePendingExecution({required this.intent});

  String get displayLabel => intent.displayLabel;
}

/// Error feedback state auto-dismissed after a short delay.
final class VoiceError extends VoiceCommandState {
  final String message;

  const VoiceError({required this.message});
}

/// Coordinates [SpeechToTextService], [VoiceIntentParser], and dispatch to
/// [ApplianceStateNotifier] when the user releases the microphone button.
class VoiceCommandController extends ChangeNotifier {
  static const Duration finalTranscriptTimeout = Duration(milliseconds: 800);

  /// Kept for constructor compatibility; commands no longer wait before dispatch.
  static const Duration defaultPendingDuration = Duration(seconds: 2);
  static const Duration defaultErrorDuration = Duration(seconds: 3);

  final SpeechToTextService speechService;
  final ApplianceStateNotifier applianceNotifier;
  final VoiceIntentParser parser;
  final Duration pendingDuration;
  final Duration errorDuration;

  VoiceCommandState _state = const VoiceIdle();
  bool _initialized = false;
  bool _isInitializing = false;
  bool _disposed = false;
  bool _pushToTalkActive = false;
  bool _stopAfterStart = false;
  int _operationEpoch = 0;
  String? _finalTranscript;
  Completer<String>? _finalResultCompleter;
  bool _isStopping = false;
  Timer? _errorTimer;

  VoiceCommandController({
    required this.speechService,
    required this.applianceNotifier,
    this.parser = const VoiceIntentParser(),
    this.pendingDuration = defaultPendingDuration,
    this.errorDuration = defaultErrorDuration,
  });

  VoiceCommandState get state => _state;

  /// Starts capturing speech while the microphone button is held.
  void onPushToTalkPressed() {
    if (_disposed ||
        _isInitializing ||
        _pushToTalkActive ||
        (_state is! VoiceIdle && _state is! VoiceError)) {
      return;
    }

    _pushToTalkActive = true;
    _stopAfterStart = false;
    _finalTranscript = null;
    _finalResultCompleter = null;
    _isStopping = false;
    _errorTimer?.cancel();
    _errorTimer = null;
    unawaited(_startListening());
  }

  /// Stops capturing and executes the recognized command immediately.
  void onPushToTalkReleased() {
    if (_disposed || !_pushToTalkActive) return;
    _pushToTalkActive = false;

    if (_isInitializing) {
      _stopAfterStart = true;
      return;
    }
    unawaited(_stopListeningAndProcess());
  }

  /// Compatibility toggle for callers that still use a single tap callback.
  Future<void> onMicButtonPressed() async {
    if (_pushToTalkActive) {
      onPushToTalkReleased();
    } else {
      onPushToTalkPressed();
    }
  }

  /// Cancels any active listening session or error timer (e.g., on app
  /// backgrounding).
  void cancelActiveOperations() {
    if (_disposed) return;
    _operationEpoch++;
    _pushToTalkActive = false;
    _stopAfterStart = false;
    _finalTranscript = null;
    _finalResultCompleter = null;
    _isStopping = false;
    _errorTimer?.cancel();
    _errorTimer = null;

    if (_state is VoiceListening || speechService.isListening) {
      unawaited(speechService.cancelListening());
    }
    if (_state is! VoiceIdle) {
      _setState(const VoiceIdle());
    }
  }

  Future<void> _startListening() async {
    final epoch = _operationEpoch;
    _errorTimer?.cancel();
    _errorTimer = null;
    _isInitializing = true;

    try {
      if (!_initialized) {
        final status = await speechService.initialize(
          onError: _handleSpeechError,
        );
        if (_disposed || epoch != _operationEpoch) return;

        switch (status) {
          case SpeechInitStatus.ready:
            _initialized = true;
          case SpeechInitStatus.permissionDenied:
            _setError('Microphone permission denied');
            return;
          case SpeechInitStatus.unavailable:
            _setError('Speech recognition unavailable on this device');
            return;
        }
      }

      if (!_pushToTalkActive) return;
      _setState(const VoiceListening());
      await speechService.startListening(
        onFinalResult: _handleFinalResult,
        onPartialResult: _handlePartialResult,
      );
      if (_disposed || epoch != _operationEpoch) {
        unawaited(speechService.cancelListening());
      } else if (_stopAfterStart || !_pushToTalkActive) {
        _stopAfterStart = false;
        await _stopListeningAndProcess();
      }
    } catch (error) {
      if (!_disposed && epoch == _operationEpoch) {
        _setError('Speech recognition error: $error');
      }
    } finally {
      _isInitializing = false;
    }
  }

  void _handlePartialResult(String transcript) {
    if (_disposed || _state is! VoiceListening) return;
    final trimmed = transcript.trim();
    if (trimmed.isEmpty) return;
    _setState(VoiceListening(partialTranscript: trimmed));
  }

  void _handleFinalResult(String transcript) {
    if (_disposed || _state is! VoiceListening) return;

    final trimmed = transcript.trim();
    if (trimmed.isEmpty) {
      if (!_pushToTalkActive) {
        _setError('Speech recognition error: empty transcript');
      }
      return;
    }

    _finalTranscript = trimmed;
    final resultCompleter = _finalResultCompleter;
    if (resultCompleter != null && !resultCompleter.isCompleted) {
      resultCompleter.complete(trimmed);
    }
    if (!_pushToTalkActive && !_isStopping) {
      _processTranscript(trimmed);
    }
  }

  Future<void> _stopListeningAndProcess() async {
    if (_isStopping || _state is! VoiceListening) return;
    _isStopping = true;
    final resultCompleter = Completer<String>();
    _finalResultCompleter = resultCompleter;
    try {
      if (speechService.isListening) {
        await speechService.stopListening();
      }
    } catch (error) {
      if (!_disposed && _state is VoiceListening) {
        _setError('Speech recognition error: $error');
      }
      _isStopping = false;
      _finalResultCompleter = null;
      return;
    }

    try {
      if (_finalTranscript == null) {
        try {
          await resultCompleter.future.timeout(finalTranscriptTimeout);
        } on TimeoutException {
          // Use the latest partial result if the platform never sends a final one.
        }
      }

      if (_disposed || _state is! VoiceListening) return;
      final listeningState = _state as VoiceListening;
      final transcript =
          _finalTranscript ?? listeningState.partialTranscript.trim();
      if (transcript.isEmpty) {
        _setError(
          'No speech detected. Hold the mic while speaking, then release.',
        );
        return;
      }
      _processTranscript(transcript);
    } finally {
      _isStopping = false;
      if (identical(_finalResultCompleter, resultCompleter)) {
        _finalResultCompleter = null;
      }
    }
  }

  void _processTranscript(String transcript) {
    if (_disposed || _state is! VoiceListening) return;
    _finalTranscript = null;
    final parsed = parser.parse(transcript.trim());
    switch (parsed) {
      case VoiceIntent():
        _setState(VoicePendingExecution(intent: parsed));
        unawaited(_executePendingIntent());
      case OutOfRange(:final message):
        _setError(message);
      case Unrecognized():
        _setError('Command not recognized');
    }
  }

  void _handleSpeechError(String reason) {
    if (_disposed || _state is! VoiceListening) return;
    final cleanReason = reason.trim().isEmpty ? 'unknown error' : reason.trim();
    _setError('Speech recognition error: $cleanReason');
  }

  Future<void> _executePendingIntent() async {
    final current = _state;
    if (_disposed || current is! VoicePendingExecution) return;

    _setState(const VoiceIdle());

    final bool success;
    switch (current.intent) {
      case LampIntent(:final turnOn):
        success = await applianceNotifier.setLamp(turnOn);
      case PlugIntent(:final turnOn):
        success = await applianceNotifier.setPlug(turnOn);
      case MotionSensorIntent(:final enable):
        success = await applianceNotifier.setMotionSensorEnabled(enable);
      case TemperatureThresholdIntent(:final celsius):
        success = await applianceNotifier.setLimit(celsius);
      case CloseAllIntent():
        success = await applianceNotifier.closeAll();
      case SecurityModeIntent(:final enable):
        success = await applianceNotifier.setSecurityMode(enable);
      case WindowIntent(:final action):
        success = switch (action) {
          WindowAction.open => await applianceNotifier.openMotor(),
          WindowAction.close => await applianceNotifier.closeMotor(),
          WindowAction.stop => await applianceNotifier.stopMotor(),
        };
    }

    if (_disposed || _state is! VoiceIdle) return;
    if (!success) {
      _setError(
        applianceNotifier.state.errorMessage ?? 'Failed to send command',
      );
    }
  }

  void _setError(String message) {
    _pushToTalkActive = false;
    _stopAfterStart = false;
    _finalTranscript = null;
    _finalResultCompleter = null;
    _isStopping = false;
    _errorTimer?.cancel();
    _setState(VoiceError(message: message));
    _errorTimer = Timer(errorDuration, () {
      if (!_disposed && _state is VoiceError) {
        _setState(const VoiceIdle());
      }
    });
  }

  void _setState(VoiceCommandState next) {
    if (_disposed) return;
    _state = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _pushToTalkActive = false;
    _stopAfterStart = false;
    _finalTranscript = null;
    _finalResultCompleter = null;
    _isStopping = false;
    _errorTimer?.cancel();
    _errorTimer = null;
    if (speechService.isListening || _state is VoiceListening) {
      unawaited(speechService.cancelListening());
    }
    super.dispose();
  }
}
