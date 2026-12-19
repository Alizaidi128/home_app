import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/providers.dart';

/// A small vibration for taps on the menu and the keypad. Does nothing when
/// the user turned it off in More, and is harmless on desktop (no motor).
void tapFeedback(WidgetRef ref) {
  if (ref.read(hapticsProvider)) HapticFeedback.lightImpact();
}
