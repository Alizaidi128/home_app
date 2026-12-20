import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/motion.dart';
import '../../app/tokens.dart';
import '../../core/dates.dart';
import '../../core/format.dart';
import '../../data/db/month.dart';
import '../../state/db_providers.dart';
import '../../state/providers.dart';

const _white = Color(0xFFFFFFFF);

/// One slice of the ring: how much it spent and which colour pair it uses.
class RingSlice {
  const RingSlice(this.name, this.amount, this.colorIndex);
  final String name;
  final int amount;
  final int colorIndex;
}

/// The month the Home ring shows; null means the running month. It belongs to
/// the ring alone, so looking at an older month does not move the rest of Home.
class RingMonth extends Notifier<Month?> {
  @override
  Month? build() => null;
  void set(Month? m) => state = m;
}

final ringMonthProvider = NotifierProvider<RingMonth, Month?>(RingMonth.new);

/// The glossy glass ring on the Home hero card: one segment per category for
/// the chosen month, a glass disc in the middle with the share of the budget
/// used, and the categories as chips underneath.
class GlassRingView extends ConsumerWidget {
  const GlassRingView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(currentMonthProvider);
    final month = ref.watch(ringMonthProvider) ?? current;
    final cats = {
      for (final c in ref.watch(allCategoriesProvider).value ?? const [])
        c.id: c,
    };
    final spent = ref.watch(spentByCategoryProvider(month)).value;
    final budget = ref.watch(budgetProvider(month)).value;

    final slices = [
      if (spent != null)
        for (final e in spent.entries)
          if (cats.containsKey(e.key) && e.value > 0)
            RingSlice(cats[e.key]!.name, e.value, cats[e.key]!.colorIndex),
    ]..sort((a, b) => b.amount.compareTo(a.amount));
    final total = slices.fold<int>(0, (a, s) => a + s.amount);
    final hasBudget = budget != null && budget > 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: _Ring(
            key: ValueKey(month),
            slices: slices,
            share: hasBudget
                ? (total / budget).clamp(0.0, 1.0)
                : (total > 0 ? 1.0 : 0.0),
            centerTop: slices.isEmpty
                ? '-'
                : hasBudget
                ? '${(total / budget * 100).round()}%'
                : pkr(total),
            centerBottom: slices.isEmpty
                ? 'nothing spent'
                : hasBudget
                ? 'of budget used'
                : 'spent',
          ),
        ),
        if (month != current || slices.isEmpty) ...[
          const SizedBox(height: 8),
          Center(
            child: Text(
              slices.isEmpty
                  ? 'No spending in ${monthName(month)}.'
                  : hasBudget
                  ? '${pkr(total)} of ${pkr(budget)}'
                  : '${pkr(total)} spent',
              style: context.text.bodyMedium!.copyWith(
                color: _white.withValues(alpha: 0.95),
              ),
            ),
          ),
        ],
        if (slices.isNotEmpty) ...[
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, c) {
              final w = (c.maxWidth - 8) / 2;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in slices)
                    SizedBox(
                      width: w,
                      child: _Chip(slice: s),
                    ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }
}

// ----------------------------------------------------------------- month menu

class _MonthMenu extends StatelessWidget {
  const _MonthMenu({
    required this.months,
    required this.selected,
    required this.onPicked,
  });
  final List<Month> months;
  final Month selected;
  final ValueChanged<Month> onPicked;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return PopupMenuButton<Month>(
      tooltip: 'Choose month',
      position: PopupMenuPosition.under,
      offset: const Offset(0, 6),
      color: p.heroBottom,
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: _white.withValues(alpha: 0.35)),
      ),
      onSelected: onPicked,
      itemBuilder: (context) => [
        for (final m in months)
          PopupMenuItem<Month>(
            value: m,
            height: 40,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    monthName(m, withYear: true),
                    style: context.text.bodyMedium!.copyWith(
                      color: _white,
                      fontWeight: m == selected
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                ),
                if (m == selected)
                  const Icon(LucideIcons.check, size: 16, color: _white),
              ],
            ),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 6, 10, 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(99),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              _white.withValues(alpha: 0.34),
              _white.withValues(alpha: 0.12),
            ],
          ),
          border: Border.all(color: _white.withValues(alpha: 0.45)),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF00140F).withValues(alpha: 0.25),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${monthName(selected).substring(0, 3)} ${selected.year}',
              style: context.text.bodySmall!.copyWith(
                color: _white,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 6),
            const Icon(LucideIcons.chevronDown, size: 14, color: _white),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------------ chip

class _Chip extends StatelessWidget {
  const _Chip({required this.slice});
  final RingSlice slice;

  @override
  Widget build(BuildContext context) {
    final dot = RingColors.dot[slice.colorIndex % RingColors.dot.length];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            _white.withValues(alpha: 0.22),
            _white.withValues(alpha: 0.07),
          ],
        ),
        border: Border.all(color: _white.withValues(alpha: 0.32)),
      ),
      child: Row(
        children: [
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              color: dot,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: dot, blurRadius: 8)],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              slice.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodySmall!.copyWith(
                color: _white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            pkr(slice.amount, symbol: false),
            style: context.text.bodySmall!.copyWith(color: _white),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------------ ring

class _Ring extends StatelessWidget {
  const _Ring({
    super.key,
    required this.slices,
    required this.share,
    required this.centerTop,
    required this.centerBottom,
  });
  final List<RingSlice> slices;
  final double share;
  final String centerTop;
  final String centerBottom;

  static const maxSize = 250.0;

  @override
  Widget build(BuildContext context) {
    final still = reduceMotion(context);
    return LayoutBuilder(
      builder: (context, box) {
        final size = math.min(box.maxWidth, maxSize);
        return SizedBox(
          width: size,
          height: size,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: still ? 1 : 0, end: 1),
            duration: still ? Duration.zero : const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (context, t, _) => Stack(
              alignment: Alignment.center,
              children: [
                RepaintBoundary(
                  child: CustomPaint(
                    size: Size.square(size),
                    painter: GlassRingPainter(
                      slices: slices,
                      share: share,
                      progress: t,
                    ),
                  ),
                ),
                _Disc(top: centerTop, bottom: centerBottom, scale: size / 260),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Disc extends StatelessWidget {
  const _Disc({required this.top, required this.bottom, required this.scale});
  final String top;
  final String bottom;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final long = top.length > 6;
    return Container(
      width: 114 * scale,
      height: 114 * scale,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-0.36, -0.52),
          radius: 1.0,
          colors: [
            _white.withValues(alpha: 0.55),
            _white.withValues(alpha: 0.16),
            _white.withValues(alpha: 0.08),
          ],
          stops: const [0, 0.42, 0.7],
        ),
        border: Border.all(color: _white.withValues(alpha: 0.55)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF00140F).withValues(alpha: 0.45),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipOval(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
          child: Stack(
            alignment: Alignment.center,
            children: [
              // The gloss: a bright cap across the top of the bead.
              Positioned(
                left: 16,
                top: 5,
                right: 16,
                height: 42,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(40),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        _white.withValues(alpha: 0.55),
                        _white.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        top,
                        style:
                            (long
                                    ? context.text.titleLarge
                                    : context.text.headlineMedium)!
                                .copyWith(color: _white),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        bottom,
                        style: context.text.bodySmall!.copyWith(color: _white),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Paints the glass tube and the glossy category segments. Works in a
/// 220 x 220 design space scaled to the canvas. [progress] (0 to 1) sweeps the
/// segments in.
class GlassRingPainter extends CustomPainter {
  GlassRingPainter({
    required this.slices,
    required this.share,
    required this.progress,
  });
  final List<RingSlice> slices;
  final double share;
  final double progress;

  static const _c = Offset(110, 110);
  static const _r = 78.0;
  static const _w = 26.0;
  static const _gap = 2.5;

  static double _rad(double deg) => (deg - 90) * math.pi / 180;
  static Offset _at(double deg, double r) =>
      _c + Offset(math.cos(_rad(deg)), math.sin(_rad(deg))) * r;

  void _arc(Canvas canvas, double a0, double a1, double r, Paint paint) {
    canvas.drawArc(
      Rect.fromCircle(center: _c, radius: r),
      _rad(a0),
      (a1 - a0) * math.pi / 180,
      false,
      paint,
    );
  }

  /// Degrees for each slice: proportional to spend, but never so small that
  /// the rounded ends swallow it. They always add up to `360 * share`.
  List<double> arcs() {
    final total = slices.fold<int>(0, (a, s) => a + s.amount);
    if (total == 0) return const [];
    final sweep = 360 * share;
    final cap = _w / 2 / _r * 180 / math.pi;
    final minA = math.min(2 * cap + 3, sweep / slices.length);
    var out = [for (final s in slices) sweep * s.amount / total];
    var short = 0.0, big = 0.0;
    out = [
      for (final a in out)
        if (a < minA)
          () {
            short += minA - a;
            return minA;
          }()
        else
          a,
    ];
    for (final a in out) {
      if (a > minA + 0.01) big += a;
    }
    if (big > 0) {
      out = [for (final a in out) a > minA + 0.01 ? a - short * a / big : a];
    }
    return out;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 220);

    // Well under the ring.
    canvas.drawCircle(
      _c,
      64,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFF00221B).withValues(alpha: 0.6),
            const Color(0xFF00221B).withValues(alpha: 0),
          ],
          stops: const [0.58, 1],
        ).createShader(Rect.fromCircle(center: _c, radius: 64)),
    );

    // Glass tube.
    canvas.drawCircle(
      _c,
      _r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _w
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            _white.withValues(alpha: 0.30),
            _white.withValues(alpha: 0.08),
            _white.withValues(alpha: 0.18),
          ],
          stops: const [0, 0.5, 1],
        ).createShader(Rect.fromCircle(center: _c, radius: _r + _w / 2)),
    );
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawCircle(_c, 91, rim..color = _white.withValues(alpha: 0.35));
    canvas.drawCircle(_c, 65, rim..color = _white.withValues(alpha: 0.22));
    // Light streak across the top left of the tube.
    _arc(
      canvas,
      -46,
      8,
      _r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = _white.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.1),
    );

    final list = arcs();
    final cap = _w / 2 / _r * 180 / math.pi;
    var start = 0.0;
    for (var i = 0; i < slices.length && i < list.length; i++) {
      final k = slices[i].colorIndex % RingColors.deep.length;
      final a0 = (start + _gap / 2 + cap) * progress;
      var a1 = (start + list[i] - _gap / 2 - cap) * progress;
      start += list[i];
      if (a1 < a0) a1 = a0 + 0.01;
      final deep = RingColors.deep[k];

      final base = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _w
        ..strokeCap = StrokeCap.round;
      // Glow and contact shadow.
      _arc(
        canvas,
        a0,
        a1,
        _r,
        Paint.from(base)
          ..color = deep.withValues(alpha: 0.55)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
      canvas.save();
      canvas.translate(0, 3);
      _arc(
        canvas,
        a0,
        a1,
        _r,
        Paint.from(base)
          ..color = const Color(0xFF00140F).withValues(alpha: 0.5)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
      canvas.restore();
      // The body: light tint to deep tone along the segment.
      _arc(
        canvas,
        a0,
        a1,
        _r,
        Paint.from(base)
          ..shader = LinearGradient(colors: [RingColors.light[k], deep])
              .createShader(Rect.fromPoints(_at(a0, _r), _at(a1, _r))),
      );
      // Darker inside edge, bright outside edge, thin inner light.
      _arc(
        canvas,
        a0,
        a1,
        _r - _w * 0.42,
        Paint.from(base)
          ..strokeWidth = _w * 0.2
          ..color = const Color(0xFF002820).withValues(alpha: 0.22)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.1),
      );
      _arc(
        canvas,
        a0 + 0.5,
        a1 - 0.5,
        _r + _w * 0.26,
        Paint.from(base)
          ..strokeWidth = 3.2
          ..color = _white.withValues(alpha: 0.75)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.1),
      );
      _arc(
        canvas,
        a0 + 1,
        a1 - 1,
        _r - _w * 0.3,
        Paint.from(base)
          ..strokeWidth = 1.6
          ..color = _white.withValues(alpha: 0.28),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(GlassRingPainter old) =>
      old.progress != progress ||
      old.share != share ||
      old.slices.length != slices.length ||
      !_same(old.slices, slices);

  bool _same(List<RingSlice> a, List<RingSlice> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i].amount != b[i].amount || a[i].colorIndex != b[i].colorIndex) {
        return false;
      }
    }
    return true;
  }
}

/// The month pill that opens a menu of months, for the Home ring.
class GlassMonthMenu extends ConsumerWidget {
  const GlassMonthMenu({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(currentMonthProvider);
    final selected = ref.watch(ringMonthProvider) ?? current;
    final months = <Month>{
      current,
      ...?ref.watch(spentByMonthProvider).value?.keys,
    }.toList()..sort((a, b) => b.compareTo(a));
    return _MonthMenu(
      months: months,
      selected: selected,
      onPicked: (m) =>
          ref.read(ringMonthProvider.notifier).set(m == current ? null : m),
    );
  }
}
