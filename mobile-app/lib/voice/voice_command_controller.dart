import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:mobile_app/state/appliance_state_notifier.dart';
import 'package:mobile_app/voice/speech_to_text_service.dart';
import 'package:mobile_app/voice/voice_intent_parser.dart';

/// UI and execution state for the tap-to-listen voice command flow.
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

/// 2-second grace period after a valid intent is parsed, allowing cancellation.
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

/// Coordinates [SpeechToTextService], [VoiceIntentParser], the 2-second
/// pending execution countdown, and dispatch to [ApplianceStateNotifier].
class VoiceCommandController extends ChangeNotifier {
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
  int _operationEpoch = 0;
  Timer? _pendingTimer;
  Timer? _errorTimer;

  VoiceCommandController({
    required this.speechService,
    required this.applianceNotifier,
    this.parser = const VoiceIntentParser(),
    this.pendingDuration = defaultPendingDuration,
    this.errorDuration = defaultErrorDuration,
  });

  VoiceCommandState get state => _state;

  /// Handles taps on the center circular microphone/cancel button.
  Future<void> onMicButtonPressed() async {
    if (_disposed || _isInitializing) return;

    switch (_state) {
      case VoiceListening():
        await speechService.cancelListening();
        if (!_disposed && _state is VoiceListening) {
          _setState(const VoiceIdle());
        }
      case VoicePendingExecution():
        _pendingTimer?.cancel();
        _pendingTimer = null;
        _setState(const VoiceIdle());
      case VoiceIdle() || VoiceError():
        await _startListening();
    }
  }

  /// Cancels any active listening session or pending/error timers (e.g., on
  /// app backgrounding).
  void cancelActiveOperations() {
    if (_disposed) return;
    _operationEpoch++;
    _pendingTimer?.cancel();
    _pendingTimer = null;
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

      _setState(const VoiceListening());
      await speechService.startListening(
        onFinalResult: _handleFinalResult,
        onPartialResult: _handlePartialResult,
      );
      if (_disposed || epoch != _operationEpoch) {
        unawaited(speechService.cancelListening());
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
      _setError('Speech recognition error: empty transcript');
      return;
    }

    final parsed = parser.parse(trimmed);
    switch (parsed) {
      case VoiceIntent():
        _pendingTimer?.cancel();
        _setState(VoicePendingExecution(intent: parsed));
        _pendingTimer = Timer(pendingDuration, () {
          unawaited(_executePendingIntent());
        });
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

    _pendingTimer = null;
    _setState(const VoiceIdle());

    final bool success;
    switch (current.intent) {
      case LampIntent(:final turnOn):
        success = await applianceNotifier.setLamp(turnOn);
      case PlugIntent(:final turnOn):
        success = await applianceNotifier.setPlug(turnOn);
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
    _pendingTimer?.cancel();
    _pendingTimer = null;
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
    _pendingTimer?.cancel();
    _pendingTimer = null;
    _errorTimer?.cancel();
    _errorTimer = null;
    if (speechService.isListening || _state is VoiceListening) {
      unawaited(speechService.cancelListening());
    }
    super.dispose();
  }
}
