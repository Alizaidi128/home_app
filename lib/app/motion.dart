import 'package:flutter/widgets.dart';
import 'package:flutter_animate/flutter_animate.dart';

import 'tokens.dart';

bool reduceMotion(BuildContext context) =>
    MediaQuery.maybeOf(context)?.disableAnimations ?? false;

extension RevealX on Widget {
  /// Staggered entrance: fade + small rise. Skipped when reduce-motion is on.
  Widget reveal(BuildContext context, int index) {
    if (reduceMotion(context)) return this;
    return animate(delay: (70 * index).ms)
        .fadeIn(duration: Motion.base, curve: Curves.easeOut)
        .slideY(
          begin: 0.07,
          end: 0,
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic,
        )
        .scaleXY(
          begin: 0.97,
          end: 1,
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic,
        );
  }
}
