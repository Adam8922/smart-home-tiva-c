import 'dart:async';

import '../state/appliance_state.dart';
import '../state/appliance_state_notifier.dart';
import 'phone_buzzer.dart';

/// Makes the phone buzz whenever the board's hardware buzzer is buzzing.
///
/// The firmware drives the buzzer pin with `s_active || temp_alarm`
/// (`Buzzer_SyncOutputs()` in `tiva-code/modules/buzzer.c`): the security
/// buzzer (`BUZZER:1`) OR the over-temperature alarm (`ALARM:1`). This
/// controller applies the same rule to the app state, so the phone starts and
/// stops together with the board. It also stops when the Bluetooth link is not
/// connected, because the last known state is stale at that point.
class PhoneBuzzerController {
  final PhoneBuzzer _buzzer;
  ApplianceStateNotifier? _notifier;
  bool _sounding = false;

  PhoneBuzzerController({
    required PhoneBuzzer buzzer,
    ApplianceStateNotifier? notifier,
  }) : _buzzer = buzzer {
    attachNotifier(notifier);
  }

  /// Whether the phone should be buzzing for [state].
  static bool shouldSound(ApplianceState state) =>
      state.connectionStatus.isConnected &&
      (state.isBuzzerActive || state.isAlarmActive);

  /// Whether the controller currently has the phone buzzer running.
  bool get isSounding => _sounding;

  /// Starts following [notifier] (or stops following when null).
  ///
  /// Silences the phone first if the previous notifier was buzzing.
  void attachNotifier(ApplianceStateNotifier? notifier) {
    if (identical(_notifier, notifier)) return;
    _notifier?.removeListener(_sync);
    _notifier = notifier;
    notifier?.addListener(_sync);
    _sync();
  }

  void _sync() {
    final notifier = _notifier;
    final shouldBeSounding = notifier != null && shouldSound(notifier.state);
    if (shouldBeSounding == _sounding) return;
    _sounding = shouldBeSounding;
    unawaited(shouldBeSounding ? _buzzer.start() : _buzzer.stop());
  }

  /// Stops following the notifier and silences the phone.
  void dispose() {
    attachNotifier(null);
  }
}
