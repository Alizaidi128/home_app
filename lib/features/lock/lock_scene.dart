import 'dart:math' as math;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/motion.dart';
import '../../app/tokens.dart';

/// The backdrop of the lock screen: deep colour, two soft glows and a floor
/// grid that recedes to a horizon, which is what makes the tile in front of
/// it read as sitting in space.
class LockBackdrop extends StatelessWidget {
  const LockBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return RepaintBoundary(
      child: CustomPaint(painter: _BackdropPainter(p), size: Size.infinite),
    );
  }
}

class _BackdropPainter extends CustomPainter {
  _BackdropPainter(this.p);
  final AppPalette p;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: p.isDark
              ? [const Color(0xFF0B1815), p.ground, const Color(0xFF050A09)]
              : [const Color(0xFFE5F1EC), p.ground, const Color(0xFFDDE8E3)],
        ).createShader(rect),
    );

    void glow(Offset c, double r, double alpha) {
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [
              p.ambient.withValues(alpha: alpha),
              p.ambient.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: c, radius: r)),
      );
    }

    glow(
      Offset(size.width * 0.5, size.height * 0.22),
      size.shortestSide * 0.95,
      p.isDark ? 0.30 : 0.28,
    );
    glow(
      Offset(size.width * 0.95, size.height * 0.9),
      size.shortestSide * 0.7,
      p.isDark ? 0.14 : 0.14,
    );

    // Floor grid in perspective: rays from a vanishing point, and horizontal
    // lines that bunch up towards the horizon.
    final horizon = size.height * 0.56;
    final vp = Offset(size.width / 2, horizon);
    final floor = Rect.fromLTWH(0, horizon, size.width, size.height - horizon);
    final line = Paint()
      ..strokeWidth = 1
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          p.accent.withValues(alpha: 0),
          p.accent.withValues(alpha: p.isDark ? 0.22 : 0.20),
        ],
      ).createShader(floor);
    canvas.save();
    canvas.clipRect(
      Rect.fromLTWH(0, horizon, size.width, size.height - horizon),
    );
    for (var i = -14; i <= 14; i++) {
      canvas.drawLine(
        vp,
        Offset(size.width / 2 + i * size.width * 0.16, size.height * 1.05),
        line,
      );
    }
    for (var i = 1; i <= 12; i++) {
      final t = math.pow(i / 12, 2.2).toDouble();
      final y = horizon + (size.height - horizon) * t;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        line
          ..color = p.accent.withValues(
            alpha: (p.isDark ? 0.14 : 0.12) * t + 0.02,
          ),
      );
    }
    canvas.restore();
    // A soft band of light where the floor meets the wall.
    final band = Rect.fromLTWH(
      0,
      horizon - size.height * 0.06,
      size.width,
      size.height * 0.12,
    );
    canvas.drawRect(
      band,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            p.ambient.withValues(alpha: 0),
            p.ambient.withValues(alpha: p.isDark ? 0.16 : 0.22),
            p.ambient.withValues(alpha: 0),
          ],
        ).createShader(band),
    );
  }

  @override
  bool shouldRepaint(_BackdropPainter old) => old.p != p;
}

/// A thick rounded tile with the app's house on it, lit from the top left,
/// that leans towards the pointer or finger and floats gently.
class LockMedallion extends StatefulWidget {
  const LockMedallion({
    super.key,
    required this.size,
    required this.pointer,
    this.open = false,
  });
  final double size;

  /// Shows the opened padlock, for the moment the app unlocks.
  final bool open;

  /// Where the pointer is, from -1 to 1 in each direction (0 = centre).
  final ValueNotifier<Offset> pointer;

  @override
  State<LockMedallion> createState() => _LockMedallionState();
}

class _LockMedallionState extends State<LockMedallion>
    with SingleTickerProviderStateMixin {
  late final AnimationController _idle = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 7),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = reduceMotion(context);
    if (!still && !_started) {
      _idle.repeat();
      _started = true;
    } else if (still && _started) {
      _idle.stop();
      _started = false;
    }
  }

  @override
  void dispose() {
    _idle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = widget.size;
    final still = reduceMotion(context);
    return RepaintBoundary(
      child: ValueListenableBuilder<Offset>(
        valueListenable: widget.pointer,
        builder: (context, look, _) => TweenAnimationBuilder<Offset>(
          tween: Tween(end: still ? Offset.zero : look),
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          builder: (context, tilt, _) => AnimatedBuilder(
            animation: _idle,
            builder: (context, _) {
              final t = _idle.value * 2 * math.pi;
              final float = still ? 0.0 : math.sin(t) * s * 0.025;
              final rx =
                  -0.40 * tilt.dy + (still ? 0 : math.sin(t) * 0.035) - 0.10;
              final ry = 0.55 * tilt.dx + (still ? 0 : math.cos(t) * 0.05);
              return SizedBox(
                width: s * 1.5,
                height: s * 1.55,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Floor shadow and glow, the further the tile floats the
                    // fainter and wider.
                    Positioned(
                      bottom: s * 0.02,
                      child: Container(
                        width: s * 0.95,
                        height: s * 0.16,
                        decoration: BoxDecoration(
                          shape: BoxShape.rectangle,
                          borderRadius: BorderRadius.circular(s),
                          boxShadow: [
                            BoxShadow(
                              color: p.shadow.withValues(
                                alpha: p.isDark ? 0.7 : 0.28,
                              ),
                              blurRadius: s * 0.22,
                              spreadRadius: s * 0.02,
                            ),
                            BoxShadow(
                              color: p.accent.withValues(
                                alpha: p.isDark ? 0.30 : 0.22,
                              ),
                              blurRadius: s * 0.5,
                              spreadRadius: s * 0.02,
                            ),
                          ],
                        ),
                      ),
                    ),
                    Transform.translate(
                      offset: Offset(0, -s * 0.04 + float),
                      child: Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, 0.0011)
                          ..rotateX(rx)
                          ..rotateY(ry),
                        child: _Tile(
                          size: s,
                          p: p,
                          tilt: tilt,
                          open: widget.open,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.size,
    required this.p,
    required this.tilt,
    required this.open,
  });
  final bool open;
  final double size;
  final AppPalette p;
  final Offset tilt;

  @override
  Widget build(BuildContext context) {
    final r = size * 0.28;
    final layers = 9;
    final step = size * 0.0145;
    BorderRadius radius() => BorderRadius.circular(r);

    // The thickness: stacked copies of the tile, darker towards the back.
    final edge = <Widget>[
      for (var i = layers; i >= 1; i--)
        Transform.translate(
          offset: Offset(-tilt.dx * i * 0.5, i * step),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              borderRadius: radius(),
              color: Color.lerp(
                p.heroBottom,
                const Color(0xFF021F19),
                i / layers,
              ),
            ),
          ),
        ),
    ];

    final face = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: radius(),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(p.heroTop, Colors.white, 0.10)!,
            p.heroTop,
            p.heroBottom,
          ],
          stops: const [0, 0.35, 1],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.30),
          width: 1.2,
        ),
      ),
      child: ClipRRect(
        borderRadius: radius(),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Gloss across the upper half.
            Positioned(
              left: -size * 0.1,
              right: -size * 0.1,
              top: -size * 0.45,
              height: size * 0.95,
              child: Transform.rotate(
                angle: -0.35,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.white.withValues(alpha: 0.30),
                        Colors.white.withValues(alpha: 0.02),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // The house, raised: a dark copy below, the white one above.
            Transform.translate(
              offset: Offset(size * 0.012, size * 0.03),
              child: Icon(
                LucideIcons.house,
                size: size * 0.52,
                color: const Color(0xFF02281F).withValues(alpha: 0.55),
              ),
            ),
            Icon(
              LucideIcons.house,
              size: size * 0.52,
              color: const Color(0xFFF5F3EE),
            ),
          ],
        ),
      ),
    );

    return Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        ...edge,
        face,
        // A small raised lock badge on the corner.
        Positioned(
          right: -size * 0.06,
          bottom: -size * 0.05,
          child: Container(
            width: size * 0.36,
            height: size * 0.36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  p.isDark ? const Color(0xFF2B403A) : Colors.white,
                  p.surface,
                ],
              ),
              border: Border.all(
                color: p.accent.withValues(alpha: 0.6),
                width: 1.4,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: size * 0.08,
                  offset: Offset(0, size * 0.05),
                ),
              ],
            ),
            child: Icon(
              LucideIcons.lockKeyhole,
              size: size * 0.17,
              color: p.accent,
            ),
          ),
        ),
      ],
    );
  }
}
