import 'package:flutter/widgets.dart'
    show AppLifecycleListener, AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/security/biometric.dart';
import '../data/security/secret_hash.dart';
import 'providers.dart';

final biometricProvider = Provider<BiometricAuth>((ref) => SystemBiometric());

/// The clock the lock uses; tests replace it.
final lockClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

enum PinResult { ok, wrong, waiting }

class LockState {
  const LockState({
    this.enabled = false,
    this.locked = false,
    this.biometrics = false,
    this.waitUntil,
  });

  /// A PIN is set.
  final bool enabled;

  /// The lock screen is showing.
  final bool locked;

  /// Unlocking with fingerprint or face is on (phone only).
  final bool biometrics;

  /// After too many wrong tries: no more tries until this time.
  final DateTime? waitUntil;

  LockState copyWith({
    bool? enabled,
    bool? locked,
    bool? biometrics,
    Object? waitUntil = _keep,
  }) => LockState(
    enabled: enabled ?? this.enabled,
    locked: locked ?? this.locked,
    biometrics: biometrics ?? this.biometrics,
    waitUntil: identical(waitUntil, _keep)
        ? this.waitUntil
        : waitUntil as DateTime?,
  );
}

const _keep = Object();

/// The app lock: a PIN, a recovery password for a forgotten PIN, and on a
/// phone optionally the system fingerprint or face unlock. It guards the
/// screen only; it is separate from the Windows or phone login, and the
/// database file itself is still not encrypted.
///
/// Only salted hashes are saved (in `app_settings`, never synced), never the
/// PIN or the password.
class LockService extends Notifier<LockState> {
  static const pinLength = 4;
  static const minRecoveryLength = 6;

  /// Coming back after this long away locks the app again.
  static const relockAfter = Duration(minutes: 1);

  static const _pin = 'lock_pin';
  static const _pinSalt = 'lock_pin_salt';
  static const _rec = 'lock_rec';
  static const _recSalt = 'lock_rec_salt';
  static const _bio = 'lock_bio';
  static const _fails = 'lock_fails';
  static const _until = 'lock_until';

  AppLifecycleListener? _lifecycle;
  DateTime? _awaySince;

  @override
  LockState build() {
    final s = ref.read(settingsProvider);
    final enabled = (s[_pin] ?? '').isNotEmpty;
    final until = int.tryParse(s[_until] ?? '');
    _lifecycle = AppLifecycleListener(onStateChange: _onLifecycle);
    ref.onDispose(() => _lifecycle?.dispose());
    return LockState(
      enabled: enabled,
      locked: enabled, // a cold start always asks
      biometrics: enabled && s[_bio] == 'on',
      waitUntil: until == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(until),
    );
  }

  DateTime get _now => ref.read(lockClockProvider)();
  Map<String, String> get _s => ref.read(settingsProvider);
  void _put(String k, String v) =>
      ref.read(settingsProvider.notifier).put(k, v);

  void _onLifecycle(AppLifecycleState s) {
    if (s == AppLifecycleState.hidden || s == AppLifecycleState.paused) {
      _awaySince ??= _now;
    } else if (s == AppLifecycleState.resumed) {
      final since = _awaySince;
      _awaySince = null;
      if (state.enabled &&
          since != null &&
          _now.difference(since) >= relockAfter) {
        state = state.copyWith(locked: true);
      }
    }
  }

  // ----------------------------------------------------------------- setup

  /// Turns the lock on. The app stays unlocked for this session.
  void enable({
    required String pin,
    required String recovery,
    bool biometrics = false,
  }) {
    _check(pin, recovery);
    _storePin(pin);
    _storeRecovery(recovery);
    _put(_bio, biometrics ? 'on' : 'off');
    _clearFails();
    state = LockState(enabled: true, locked: false, biometrics: biometrics);
  }

  /// Turns the lock off (needs the PIN).
  bool disable(String pin) {
    if (verifyPin(pin) != PinResult.ok) return false;
    for (final k in [_pin, _pinSalt, _rec, _recSalt, _bio, _fails, _until]) {
      _put(k, '');
    }
    state = const LockState();
    return true;
  }

  /// Sets a new PIN after checking the old one.
  bool changePin(String oldPin, String newPin) {
    if (newPin.length != pinLength || int.tryParse(newPin) == null) {
      return false;
    }
    if (verifyPin(oldPin) != PinResult.ok) return false;
    _storePin(newPin);
    return true;
  }

  void setBiometrics(bool on) {
    _put(_bio, on ? 'on' : 'off');
    state = state.copyWith(biometrics: on);
  }

  void lockNow() {
    if (state.enabled) {
      state = state.copyWith(locked: true);
    }
  }

  // ---------------------------------------------------------------- unlock

  /// Checks a PIN. Five wrong tries in a row start a growing wait.
  PinResult verifyPin(String pin) {
    final wait = state.waitUntil;
    if (wait != null && _now.isBefore(wait)) return PinResult.waiting;
    final ok = sameHash(hashSecret(pin, _s[_pinSalt] ?? ''), _s[_pin] ?? '');
    if (ok) {
      _clearFails();
      state = state.copyWith(locked: false, waitUntil: null);
      return PinResult.ok;
    }
    final fails = (int.tryParse(_s[_fails] ?? '') ?? 0) + 1;
    _put(_fails, '$fails');
    if (fails % 5 == 0) {
      // 30 s, 1 min, 2 min ... at most 15 min.
      final seconds = (30 * (1 << ((fails ~/ 5) - 1).clamp(0, 5))).clamp(
        30,
        900,
      );
      final until = _now.add(Duration(seconds: seconds));
      _put(_until, '${until.millisecondsSinceEpoch}');
      state = state.copyWith(waitUntil: until);
    }
    return PinResult.wrong;
  }

  /// The system fingerprint or face prompt. Unlocks on success.
  Future<bool> unlockWithBiometrics() async {
    if (!state.biometrics) return false;
    final ok = await ref.read(biometricProvider).authenticate('Unlock Home');
    if (ok) {
      _awaySince = null;
      state = state.copyWith(locked: false);
    }
    return ok;
  }

  /// A forgotten PIN: the recovery password sets a new one and unlocks.
  bool resetPin(String recovery, String newPin) {
    if (newPin.length != pinLength || int.tryParse(newPin) == null) {
      return false;
    }
    final ok = sameHash(
      hashSecret(recovery, _s[_recSalt] ?? ''),
      _s[_rec] ?? '',
    );
    if (!ok) return false;
    _storePin(newPin);
    _clearFails();
    state = state.copyWith(locked: false, waitUntil: null);
    return true;
  }

  // --------------------------------------------------------------- helpers

  void _check(String pin, String recovery) {
    if (pin.length != pinLength || int.tryParse(pin) == null) {
      throw ArgumentError('The PIN is $pinLength digits.');
    }
    if (recovery.length < minRecoveryLength) {
      throw ArgumentError(
        'The recovery password needs at least $minRecoveryLength characters.',
      );
    }
  }

  void _storePin(String pin) {
    final salt = newSalt();
    _put(_pinSalt, salt);
    _put(_pin, hashSecret(pin, salt));
  }

  void _storeRecovery(String recovery) {
    final salt = newSalt();
    _put(_recSalt, salt);
    _put(_rec, hashSecret(recovery, salt));
  }

  void _clearFails() {
    _put(_fails, '0');
    _put(_until, '');
  }
}

final lockProvider = NotifierProvider<LockService, LockState>(LockService.new);
