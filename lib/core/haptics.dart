import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/providers.dart';

const _channel = MethodChannel('home/haptics');

/// One short tap on the vibration motor.
///
/// On Android this asks the vibrator directly (see MainActivity.kt), because
/// Flutter's [HapticFeedback] follows the system "touch feedback" setting,
/// which is often off. Elsewhere, or if that fails, it falls back to
/// [HapticFeedback] (harmless on desktop, which has no motor).
Future<void> buzz() async {
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    try {
      await _channel.invokeMethod<void>('tick');
      return;
    } on MissingPluginException {
      // Fall through (for example in tests).
    } on PlatformException {
      // Fall through.
    }
  }
  await HapticFeedback.lightImpact();
}

/// A small vibration for taps on the menu and the keypad. Does nothing when
/// the user turned it off in More.
void tapFeedback(WidgetRef ref) {
  if (ref.read(hapticsProvider)) buzz();
}
