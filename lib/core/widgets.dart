import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../app/motion.dart';
import '../app/tokens.dart';

/// Tracks a press and tells its builder, so a widget can sink while held.
class PressBuilder extends StatefulWidget {
  const PressBuilder({super.key, required this.builder, this.onTap});
  final Widget Function(BuildContext context, bool down) builder;
  final VoidCallback? onTap;

  @override
  State<PressBuilder> createState() => _PressBuilderState();
}

class _PressBuilderState extends State<PressBuilder> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: widget.onTap == null
          ? SystemMouseCursors.basic
          : SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _set(true),
        onTapUp: (_) => _set(false),
        onTapCancel: () => _set(false),
        onTap: widget.onTap,
        child: widget.builder(context, _down),
      ),
    );
  }
}

/// Scales slightly on press. Cheap, and makes taps feel physical.
class Pressable extends StatelessWidget {
  const Pressable({super.key, required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => PressBuilder(
    onTap: onTap,
    builder: (_, down) => AnimatedScale(
      scale: down ? 0.96 : 1,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      child: child,
    ),
  );
}

/// Surface card: a soft top-lit gradient, hairline border and layered shadow.
/// A tappable card lifts under the mouse and sinks while pressed.
class AppCard extends StatefulWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Space.xl),
    this.color,
    this.onTap,
    this.flat = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final VoidCallback? onTap;

  /// No shadow: for cards nested inside other cards.
  final bool flat;

  @override
  State<AppCard> createState() => _AppCardState();
}

class _AppCardState extends State<AppCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tappable = widget.onTap != null;
    final base = widget.color ?? p.surface;
    // Lit from above: a little lighter at the top (more so in dark mode).
    final top = Color.lerp(
      base,
      const Color(0xFFFFFFFF),
      p.isDark ? 0.06 : 0.0,
    )!;

    Widget box(bool down) => AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      width: double.infinity,
      padding: widget.padding,
      transform: Matrix4.translationValues(
        0,
        tappable && _hover && !down ? -3 : 0,
        0,
      ),
      decoration: BoxDecoration(
        gradient: widget.color != null
            ? null
            : LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [top, base],
              ),
        color: widget.color,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(
          color: tappable && _hover
              ? p.accent.withValues(alpha: 0.45)
              : p.isDark
              ? Color.lerp(p.line, const Color(0xFFFFFFFF), 0.04)!
              : p.line,
        ),
        boxShadow: widget.flat
            ? null
            : down
            ? Depth.pressed(p)
            : tappable && _hover
            ? Depth.lifted(p)
            : Depth.card(p),
      ),
      child: widget.child,
    );

    if (!tappable) return box(false);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: PressBuilder(
        onTap: widget.onTap,
        builder: (_, down) => AnimatedScale(
          scale: down ? 0.985 : 1,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          child: box(down),
        ),
      ),
    );
  }
}

/// The big accent card on Home: a teal gradient with a soft glow and a few
/// faint rings, lit from the top left.
class HeroCard extends StatelessWidget {
  const HeroCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(26),
    this.onTap,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget box(bool down) => AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.card + 4),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [p.heroTop, p.heroBottom],
        ),
        border: Border.all(
          color: const Color(0xFFFFFFFF).withValues(alpha: 0.16),
        ),
        boxShadow: Depth.glow(p.heroBottom, strength: down ? 0.5 : 1),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Radii.card + 3),
        child: CustomPaint(
          painter: const _HeroPainter(),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
    if (onTap == null) return box(false);
    return PressBuilder(
      onTap: onTap,
      builder: (_, down) => AnimatedScale(
        scale: down ? 0.985 : 1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: box(down),
      ),
    );
  }
}

class _HeroPainter extends CustomPainter {
  const _HeroPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const white = Color(0xFFFFFFFF);
    // A soft light bloom in the top-right corner.
    final bloom = Paint()
      ..shader =
          RadialGradient(
            colors: [white.withValues(alpha: 0.22), white.withValues(alpha: 0)],
          ).createShader(
            Rect.fromCircle(
              center: Offset(size.width * 0.92, size.height * 0.05),
              radius: size.shortestSide * 0.9,
            ),
          );
    canvas.drawRect(Offset.zero & size, bloom);

    // Faint concentric rings, like ripples.
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = white.withValues(alpha: 0.07);
    final c = Offset(size.width * 0.95, size.height * 0.95);
    for (var i = 1; i <= 4; i++) {
      canvas.drawCircle(c, 46.0 * i + 20, ring);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// A frosted panel. With [blur] off it falls back to a plain translucent fill,
/// which is much cheaper on a slow phone.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    required this.blur,
    this.radius = 30,
    this.shadow = true,
  });
  final Widget child;
  final bool blur;
  final double radius;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final r = BorderRadius.circular(radius);
    final fill = p.surface.withValues(
      alpha: blur ? (p.isDark ? 0.52 : 0.58) : 0.97,
    );
    Widget body = DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        // A soft light edge on the top-left, like light catching glass.
        gradient: blur
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  const Color(0xFFFFFFFF)
                      .withValues(alpha: p.isDark ? 0.16 : 0.45),
                  const Color(0x00FFFFFF),
                ],
              )
            : null,
        borderRadius: r,
        border: Border.all(
          color: (p.isDark ? const Color(0xFFFFFFFF) : p.line).withValues(
            alpha: blur ? (p.isDark ? 0.22 : 1) : (p.isDark ? 0.10 : 1),
          ),
        ),
      ),
      child: child,
    );
    if (blur) {
      body = ClipRRect(
        borderRadius: r,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: body,
        ),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: shadow ? Depth.floating(p) : null,
      ),
      child: body,
    );
  }
}

/// Round icon button used in screen headers. [solid] is the accent one.
class CircleAction extends StatelessWidget {
  const CircleAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.solid = false,
    this.size = 44,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool solid;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        child: PressBuilder(
          onTap: onTap,
          builder: (_, down) => AnimatedScale(
            scale: down ? 0.93 : 1,
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOut,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: solid
                    ? LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [p.heroTop, p.heroBottom],
                      )
                    : null,
                color: solid ? null : p.surface,
                border: Border.all(
                  color: solid
                      ? const Color(0xFFFFFFFF).withValues(alpha: 0.18)
                      : p.line,
                ),
                boxShadow: solid
                    ? [
                        BoxShadow(
                          color: edgeOf(p.heroBottom, amount: 0.5),
                          offset: Offset(0, size * 0.07),
                        ),
                        ...Depth.glow(p.heroBottom, strength: 0.8),
                      ]
                    : [
                        BoxShadow(
                          color: p.line,
                          offset: Offset(0, size * 0.05),
                        ),
                        ...Depth.card(p),
                      ],
              ),
              child: Icon(
                icon,
                size: size * 0.46,
                color: solid ? const Color(0xFFFFFFFF) : p.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        Container(
          width: 4,
          height: 18,
          margin: const EdgeInsets.only(right: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [p.heroTop, p.heroBottom],
            ),
          ),
        ),
        Expanded(child: Text(text, style: context.text.titleMedium)),
        ?trailing,
      ],
    );
  }
}

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, required this.bg, required this.fg});
  final String text;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: Text(text, style: context.text.labelMedium!.copyWith(color: fg)),
    );
  }
}

/// Round-rect icon tile tinted with a category colour: a soft gradient with a
/// light edge, so it reads as a little raised tile.
class CategoryBadge extends StatelessWidget {
  const CategoryBadge({
    super.key,
    required this.icon,
    required this.color,
    this.size = 42,
  });
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            color.withValues(alpha: 0.34),
            color.withValues(alpha: 0.12),
          ],
        ),
        borderRadius: BorderRadius.circular(size * 0.32),
        border: Border.all(color: color.withValues(alpha: 0.30)),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.22),
            blurRadius: 14,
            spreadRadius: -4,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Icon(icon, size: size * 0.5, color: color),
    );
  }
}

/// Number that counts up once when first shown, then animates between values.
class CountUp extends StatelessWidget {
  const CountUp({
    super.key,
    required this.value,
    required this.format,
    this.style,
  });
  final num value;
  final String Function(num) format;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.toDouble()),
      duration: reduceMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 800),
      curve: Curves.easeOutCubic,
      builder: (_, v, _) => Text(
        format(v),
        style: (style ?? context.text.bodyMedium)!.copyWith(
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// Progress bar that fills on load and glides when the value changes.
class AppProgress extends StatelessWidget {
  const AppProgress({
    super.key,
    required this.value,
    this.color,
    this.height = 8,
  });
  final double value;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = color ?? p.accent;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.clamp(0, 1).toDouble()),
      duration: reduceMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 700),
      curve: Curves.easeOutCubic,
      builder: (_, v, _) => ClipRRect(
        borderRadius: BorderRadius.circular(height),
        child: Stack(
          children: [
            Container(height: height, color: p.line.withValues(alpha: 0.7)),
            FractionallySizedBox(
              widthFactor: v,
              child: Container(
                height: height,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color.lerp(c, const Color(0xFFFFFFFF), 0.22)!, c],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Max-width, centred, scrollable page body used by every screen.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children, this.maxWidth = 1120});
  final List<Widget> children;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 840;
    // On phones the tab bar floats over the page. The Scaffold (extendBody)
    // reports its height, which includes the phone's own navigation bar, so
    // leave that much room plus a margin, and never less than 140 (the bar is
    // about 90 tall with its gap) for when nothing is reported.
    final navHeight = MediaQuery.paddingOf(context).bottom;
    final phoneBottom = navHeight + 40 > 140 ? navHeight + 40 : 140.0;
    return SafeArea(
      bottom: false,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              wide ? 32 : Space.xl,
              wide ? 32 : Space.lg,
              wide ? 32 : Space.xl,
              wide ? Space.xxl + 8 : phoneBottom,
            ),
            children: children,
          ),
        ),
      ),
    );
  }
}

class ScreenHeader extends StatelessWidget {
  const ScreenHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.xl),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (subtitle != null)
                  Text(subtitle!, style: context.text.bodySmall),
                Text(title, style: context.text.headlineMedium),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// A thick rounded tile with an icon on it, lit from the top left and leaning
/// slightly, standing in a pool of its own light. Used for empty states.
class RaisedTile extends StatelessWidget {
  const RaisedTile({super.key, required this.icon, this.size = 74});
  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final r = size * 0.3;
    const layers = 7;
    final step = size * 0.018;
    BorderRadius radius() => BorderRadius.circular(r);
    final base = p.accent;
    return SizedBox(
      width: size * 1.7,
      height: size * 1.4,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // The glow on the floor under it.
          Positioned(
            bottom: size * 0.03,
            child: Container(
              width: size * 0.9,
              height: size * 0.14,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(size),
                boxShadow: [
                  BoxShadow(
                    color: p.shadow.withValues(alpha: p.isDark ? 0.6 : 0.2),
                    blurRadius: size * 0.2,
                  ),
                  BoxShadow(
                    color: base.withValues(alpha: p.isDark ? 0.34 : 0.26),
                    blurRadius: size * 0.5,
                    spreadRadius: size * 0.04,
                  ),
                ],
              ),
            ),
          ),
          Transform.translate(
            offset: Offset(0, -size * 0.06),
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0014)
                ..rotateX(-0.12)
                ..rotateY(-0.22),
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  for (var i = layers; i >= 1; i--)
                    Transform.translate(
                      offset: Offset(i * step * 0.35, i * step),
                      child: Container(
                        width: size,
                        height: size,
                        decoration: BoxDecoration(
                          borderRadius: radius(),
                          color: Color.lerp(
                            edgeOf(base, amount: 0.3),
                            edgeOf(base, amount: 0.7),
                            i / layers,
                          ),
                        ),
                      ),
                    ),
                  Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      borderRadius: radius(),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color.lerp(base, Colors.white, 0.3)!,
                          base,
                          edgeOf(base, amount: 0.22),
                        ],
                        stops: const [0, 0.45, 1],
                      ),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Transform.translate(
                          offset: Offset(size * 0.012, size * 0.03),
                          child: Icon(
                            icon,
                            size: size * 0.46,
                            color: edgeOf(
                              base,
                              amount: 0.6,
                            ).withValues(alpha: 0.55),
                          ),
                        ),
                        Icon(
                          icon,
                          size: size * 0.46,
                          color: p.isDark ? p.ground : Colors.white,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A closing line under a list: a hairline, then a label and an amount, such
/// as "Subtotal  Rs 4,200". [hint] is a small note under the label.
class TotalRow extends StatelessWidget {
  const TotalRow({
    super.key,
    required this.label,
    required this.amount,
    this.hint,
    this.padding = const EdgeInsets.fromLTRB(0, 10, 0, 8),
  });
  final String label;
  final String amount;
  final String? hint;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Divider(height: 1, thickness: 1, color: p.line),
        Padding(
          padding: padding,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: context.text.titleSmall),
                    if (hint != null)
                      Text(hint!, style: context.text.bodySmall),
                  ],
                ),
              ),
              Text(
                amount,
                style: context.text.titleMedium!.copyWith(color: p.accent),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
