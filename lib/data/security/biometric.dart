import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';

/// The phone's own fingerprint or face unlock, whichever the user has set up
/// in system settings (the system decides which one it asks for). Not used on
/// desktop: the Windows app has its own PIN, separate from the Windows login.
abstract class BiometricAuth {
  /// Does this device have a fingerprint or face enrolled?
  Future<bool> available();

  /// Shows the system prompt. True only when the user passed it.
  Future<bool> authenticate(String reason);
}

class SystemBiometric implements BiometricAuth {
  SystemBiometric([LocalAuthentication? auth])
    : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  bool get _phone =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Future<bool> available() async {
    if (!_phone) return false;
    try {
      return await _auth.canCheckBiometrics &&
          (await _auth.getAvailableBiometrics()).isNotEmpty;
    } on Object {
      return false;
    }
  }

  @override
  Future<bool> authenticate(String reason) async {
    if (!_phone) return false;
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
    } on Object {
      return false;
    }
  }
}
