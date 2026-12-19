import 'package:flutter/services.dart';

/// Sounds and vibrates the phone the way the board's hardware buzzer does.
///
/// [start] begins a repeating beep + vibration that continues until [stop].
/// Both calls are idempotent.
abstract class PhoneBuzzer {
  Future<void> start();
  Future<void> stop();
}

/// Android implementation backed by `PhoneBuzzer.kt` through a [MethodChannel].
///
/// Platform failures (e.g. running on a platform without the native side, or
/// in widget tests) are swallowed: the phone buzzer is best-effort and must
/// never break the app.
class PlatformPhoneBuzzer implements PhoneBuzzer {
  static const MethodChannel _channel = MethodChannel('smart_home/phone_buzzer');

  @override
  Future<void> start() => _invoke('start');

  @override
  Future<void> stop() => _invoke('stop');

  Future<void> _invoke(String method) async {
    try {
      await _channel.invokeMethod<void>(method);
    } on MissingPluginException {
      // No native implementation on this platform / in tests.
    } on PlatformException {
      // Best-effort: ignore native errors.
    }
  }
}
