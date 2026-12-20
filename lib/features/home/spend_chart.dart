import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/motion.dart';
import '../../app/tokens.dart';
import '../../core/format.dart';

/// Spending through the month, drawn on the accent hero card inside a
/// recessed glass well.
///
/// The default view is one solid 3D column per day (a lit front, a bright top
/// and a darker side, standing on a glass floor), with a dashed line for an
/// even daily pace. Touch, drag or hover a column to read that day. A lump of
/// spending, such as ticking a whole shopping list on one day, shows as one
/// tall column instead of a cliff. The "Total" view is the running total as a
/// ribbon with thickness. Both draw themselves in.
class SpendChart extends StatefulWidget {
  const SpendChart({
    super.key,
    required this.cumulative,
    required this.daysInMonth,
    required this.budget,
    this.height = 176,
    this.ring,
    this.ringTrailing,
  });

  /// Spent so far at the end of each day; index 0 is day 1.
  final List<int> cumulative;
  final int daysInMonth;

  /// The month's budget, or null when none is set.
  final int? budget;
  final double height;

  /// A third view, shown first: the glass ring by category. When given, the
  /// switch reads Ring | Daily | Total and [ringTrailing] (a month menu)
  /// sits at the right of the switch while the ring is showing.
  final Widget? ring;
  final Widget? ringTrailing;

  @override
  State<SpendChart> createState() => _SpendChartState();
}

class _SpendChartState extends State<SpendChart> {
  bool _bars = true;
  late bool _ring = widget.ring != null;

  /// The day (0-based) being read; null means today, the last one.
  int? _picked;

  List<int> get _daily {
    final c = widget.cumulative;
    return [for (var i = 0; i < c.length; i++) c[i] - (i == 0 ? 0 : c[i - 1])];
  }

  void _pick(double dx, double width) {
    const left = _BarsPainter.left, right = _BarsPainter.right;
    final slot = (width - left - right) / widget.daysInMonth;
    final i = ((dx - left) / slot).floor().clamp(
      0,
      widget.cumulative.length - 1,
    );
    if (i != _picked) setState(() => _picked = i);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final white = const Color(0xFFFFFFFF);
    final labelStyle = context.text.labelSmall!.copyWith(
      color: white.withValues(alpha: 0.7),
      fontSize: 11,
      fontWeight: FontWeight.w700,
    );
    final deep = Color.lerp(p.heroBottom, const Color(0xFF000000), 0.38)!;
    final c = widget.cumulative;
    final picked = (_picked ?? c.length - 1).clamp(0, c.length - 1);
    final summary = 'Spending through the month, ${pkr(c.last)} so far';
    return Semantics(
      label: summary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _ModeSwitch(
                labels: [if (widget.ring != null) 'Ring', 'Daily', 'Total'],
                index: _ring
                    ? 0
                    : (widget.ring != null ? 1 : 0) + (_bars ? 0 : 1),
                deep: deep,
                onChanged: (i) => setState(() {
                  final off = widget.ring != null ? 1 : 0;
                  _ring = off == 1 && i == 0;
                  if (!_ring) _bars = i - off == 0;
                }),
              ),
              const SizedBox(width: 8),
              if (_ring)
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: widget.ringTrailing,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (_ring)
            widget.ring!
          else
            DecoratedBox(
              // The well: darker than the card, lit from below, so the chart
              // looks set into it.
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    const Color(0xFF000000).withValues(alpha: 0.26),
                    const Color(0xFF000000).withValues(alpha: 0.10),
                  ],
                ),
                border: Border.all(color: white.withValues(alpha: 0.12)),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(19),
                child: RepaintBoundary(
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey(_bars),
                    tween: Tween(begin: 0, end: 1),
                    duration: reduceMotion(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 1000),
                    curve: Curves.easeOutCubic,
                    builder: (_, t, _) => LayoutBuilder(
                      builder: (_, box) => MouseRegion(
                        onHover: _bars
                            ? (e) => _pick(e.localPosition.dx, box.maxWidth)
                            : null,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapDown: _bars
                              ? (d) => _pick(d.localPosition.dx, box.maxWidth)
                              : null,
                          onHorizontalDragStart: _bars
                              ? (d) => _pick(d.localPosition.dx, box.maxWidth)
                              : null,
                          onHorizontalDragUpdate: _bars
                              ? (d) => _pick(d.localPosition.dx, box.maxWidth)
                              : null,
                          child: SizedBox(
                            height: widget.height,
                            width: double.infinity,
                            child: CustomPaint(
                              painter: _bars
                                  ? _BarsPainter(
                                      daily: _daily,
                                      daysInMonth: widget.daysInMonth,
                                      budget: widget.budget,
                                      progress: t,
                                      selected: picked,
                                      total: c[picked],
                                      labelStyle: labelStyle,
                                      boldLabel: labelStyle.copyWith(
                                        color: white,
                                        fontWeight: FontWeight.w800,
                                      ),
                                      amountStyle: context.text.labelMedium!
                                          .copyWith(
                                            color: deep,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 12,
                                          ),
                                      subStyle: context.text.labelSmall!
                                          .copyWith(
                                            color: deep.withValues(alpha: 0.7),
                                            fontWeight: FontWeight.w600,
                                            fontSize: 10,
                                          ),
                                      deep: deep,
                                    )
                                  : _ChartPainter(
                                      cumulative: c,
                                      daysInMonth: widget.daysInMonth,
                                      budget: widget.budget,
                                      progress: t,
                                      labelStyle: labelStyle,
                                      amountStyle: context.text.labelMedium!
                                          .copyWith(
                                            color: deep,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 12,
                                          ),
                                      amountLabel: pkr(c.last),
                                      deep: deep,
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The small raised switch above the chart (Ring | Daily | Total).
class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({
    required this.labels,
    required this.index,
    required this.deep,
    required this.onChanged,
  });

  final List<String> labels;
  final int index;
  final Color deep;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    const white = Color(0xFFFFFFFF);
    Widget seg(String label, int value) {
      final on = index == value;
      return Semantics(
        button: true,
        selected: on,
        label: '$label view',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onChanged(value),
          child: AnimatedContainer(
            duration: reduceMotion(context)
                ? Duration.zero
                : const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            decoration: BoxDecoration(
              color: on ? white : const Color(0x00FFFFFF),
              borderRadius: BorderRadius.circular(14),
              boxShadow: on
                  ? [
                      BoxShadow(
                        color: edgeOf(white, amount: 0.3),
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : const [],
            ),
            child: Text(
              label,
              style: context.text.labelMedium!.copyWith(
                color: on ? deep : white.withValues(alpha: 0.85),
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFF000000).withValues(alpha: 0.24),
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: white.withValues(alpha: 0.10)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [for (var i = 0; i < labels.length; i++) seg(labels[i], i)],
      ),
    );
  }
}

/// One 3D column per day on a glass floor.
class _BarsPainter extends CustomPainter {
  _BarsPainter({
    required this.daily,
    required this.daysInMonth,
    required this.budget,
    required this.progress,
    required this.selected,
    required this.total,
    required this.labelStyle,
    required this.boldLabel,
    required this.amountStyle,
    required this.subStyle,
    required this.deep,
  });

  static const left = 14.0, right = 14.0, top = 54.0, bottom = 28.0;

  final List<int> daily;
  final int daysInMonth;
  final int? budget;
  final double progress;

  /// The day being read (0-based) and the running total at the end of it.
  final int selected;
  final int total;
  final TextStyle labelStyle, boldLabel, amountStyle, subStyle;
  final Color deep;

  static const _white = Color(0xFFFFFFFF);
  static const _black = Color(0xFF000000);

  TextPainter _text(String s, TextStyle style) => TextPainter(
    text: TextSpan(text: s, style: style),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    if (daily.isEmpty) return;
    final w = size.width - left - right;
    final h = size.height - top - bottom;
    final floorY = top + h;
    final slot = w / daysInMonth;
    final bw = (slot * 0.58).clamp(3.0, 20.0);
    final dx = (bw * 0.34).clamp(2.0, 5.0);
    final dy = dx * 0.9;

    final pace = (budget != null && budget! > 0) ? budget! / daysInMonth : 0.0;
    // The scale follows the biggest day, unless one day dwarfs the rest (rent,
    // or a whole shopping list ticked at once). Then the rest would be slivers,
    // so the scale fits the ordinary days and the big one is drawn full height
    // with a break mark; its card still shows the true amount.
    final sorted = [...daily]..sort((a, b) => b.compareTo(a));
    var maxV = sorted.first.toDouble();
    if (sorted.length > 1 && sorted[1] > 0 && sorted.first > sorted[1] * 2.2) {
      maxV = sorted[1] * 1.5;
    }
    if (pace > maxV) maxV = pace;
    if (maxV < 1) maxV = 1;
    double yOf(double v) => floorY - (h - dy - 2) * (v / maxV).clamp(0.0, 1.0);

    // Faint back rules and the glass floor slab.
    final rule = Paint()
      ..strokeWidth = 1
      ..color = _white.withValues(alpha: 0.06);
    for (var i = 1; i <= 2; i++) {
      final gy = floorY - (h - dy) * i / 3;
      canvas.drawLine(Offset(left, gy), Offset(left + w + dx, gy), rule);
    }
    final slab = RRect.fromRectAndRadius(
      Rect.fromLTRB(left - 6, floorY, left + w + dx + 6, floorY + 6),
      const Radius.circular(3),
    );
    canvas.drawRRect(
      slab,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            _white.withValues(alpha: 0.30),
            _white.withValues(alpha: 0.08),
          ],
        ).createShader(slab.outerRect),
    );
    canvas.drawLine(
      Offset(left - 4, floorY + 0.6),
      Offset(left + w + dx + 4, floorY + 0.6),
      Paint()
        ..strokeWidth = 1
        ..color = _white.withValues(alpha: 0.55),
    );

    // Even daily pace: dashed, behind the columns.
    if (pace > 0) {
      final py = yOf(pace);
      final dash = Paint()
        ..color = _white.withValues(alpha: 0.45)
        ..strokeWidth = 1.3
        ..strokeCap = StrokeCap.round;
      for (var x = left; x < left + w + dx; x += 10) {
        canvas.drawLine(
          Offset(x, py),
          Offset((x + 5).clamp(0, left + w + dx), py),
          dash,
        );
      }
    }

    // The columns, each rising in turn.
    for (var i = 0; i < daysInMonth; i++) {
      final cx = left + slot * (i + 0.5);
      final x0 = cx - bw / 2, x1 = x0 + bw;
      if (i >= daily.length) {
        canvas.drawCircle(
          Offset(cx, floorY - 2),
          1.3,
          Paint()..color = _white.withValues(alpha: 0.16),
        );
        continue;
      }
      final v = daily[i];
      final t = Curves.easeOutBack
          .transform((progress * 1.5 - (i / daysInMonth) * 0.5).clamp(0.0, 1.0))
          .clamp(0.0, 1.06);
      if (v <= 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(x0, floorY - 2.2, x1, floorY),
            const Radius.circular(1),
          ),
          Paint()
            ..color = _white.withValues(
              alpha: i == selected ? 0.55 : 0.22 * t.clamp(0, 1),
            ),
        );
        continue;
      }
      final isSel = i == selected;
      final hgt = (floorY - yOf(v.toDouble())).clamp(4.0, h) * t;
      final yt = floorY - hgt;

      // Shadow on the floor, thrown to the right.
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x0 + dx * 0.4, floorY - 1, bw + dx * 1.4, 5),
          const Radius.circular(3),
        ),
        Paint()
          ..color = _black.withValues(alpha: 0.32)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5),
      );
      if (isSel) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(x0 - 3, yt - dy - 3, x1 + dx + 3, floorY),
            const Radius.circular(5),
          ),
          Paint()
            ..color = _white.withValues(alpha: 0.30)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
        );
      }
      final lit = isSel ? 1.0 : 0.86;
      // Right side, in shade.
      canvas.drawPath(
        Path()
          ..moveTo(x1, floorY)
          ..lineTo(x1 + dx, floorY - dy)
          ..lineTo(x1 + dx, yt - dy)
          ..lineTo(x1, yt)
          ..close(),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.lerp(_white, deep, 0.42)!.withValues(alpha: lit),
              Color.lerp(_white, deep, 0.78)!.withValues(alpha: lit),
            ],
          ).createShader(Rect.fromLTRB(x1, yt - dy, x1 + dx, floorY)),
      );
      // Front, lit from above.
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(x0, yt, x1, floorY),
          topLeft: const Radius.circular(1.5),
        ),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              _white.withValues(alpha: lit),
              _white.withValues(alpha: lit * 0.6),
            ],
          ).createShader(Rect.fromLTRB(x0, yt, x1, floorY)),
      );
      // Top, the brightest face.
      canvas.drawPath(
        Path()
          ..moveTo(x0, yt)
          ..lineTo(x0 + dx, yt - dy)
          ..lineTo(x1 + dx, yt - dy)
          ..lineTo(x1, yt)
          ..close(),
        Paint()..color = _white.withValues(alpha: isSel ? 1 : 0.95),
      );
      if (v > maxV) {
        // Break mark: a slanted slit through a column that runs off the scale.
        final by = yt + 11;
        canvas.drawPath(
          Path()
            ..moveTo(x0 - 1, by + 3)
            ..lineTo(x1 + dx + 1, by - 1)
            ..lineTo(x1 + dx + 1, by + 2.5)
            ..lineTo(x0 - 1, by + 6.5)
            ..close(),
          Paint()
            ..color = Color.lerp(_black, deep, 0.5)!.withValues(alpha: 0.85),
        );
      }
    }

    // Day labels: the first, every fifth, the last, and the day being read.
    for (var d = 1; d <= daysInMonth; d++) {
      final isSel = d - 1 == selected;
      final regular =
          d == 1 ||
          d == daysInMonth ||
          (d % 5 == 0 && daysInMonth - d >= 3 && (d - 1 - selected).abs() > 2);
      if (!isSel && !(regular && (d - 1 - selected).abs() > 2)) continue;
      final t = _text('$d', isSel ? boldLabel : labelStyle);
      final cx = left + slot * (d - 0.5) + dx / 2;
      t.paint(canvas, Offset(cx - t.width / 2, floorY + 10));
    }

    // The reading: a floating card with the day's spend and the total.
    if (progress > 0.6 && selected < daily.length) {
      final v = daily[selected];
      final cx = left + slot * (selected + 0.5) + dx / 2;
      final barTop = v <= 0
          ? floorY - 4
          : yOf(v.toDouble()).clamp(top, floorY) - dy;
      final a = _text(pkr(v), amountStyle);
      final b = _text('Day ${selected + 1} · total ${pkr(total)}', subStyle);
      const padX = 10.0, padY = 5.0;
      final pw = (a.width > b.width ? a.width : b.width) + padX * 2;
      final ph = a.height + b.height + padY * 2 - 1;
      final px = (cx - pw / 2).clamp(6.0, size.width - pw - 6);
      final py = (barTop - 12 - ph).clamp(3.0, size.height);
      final card = RRect.fromRectAndRadius(
        Rect.fromLTWH(px, py, pw, ph),
        const Radius.circular(10),
      );
      canvas.drawRRect(
        card.shift(const Offset(0, 3)),
        Paint()
          ..color = _black.withValues(alpha: 0.30)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
      canvas.drawRRect(card, Paint()..color = _white);
      final tipX = cx.clamp(px + 10, px + pw - 10);
      canvas.drawPath(
        Path()
          ..moveTo(tipX - 5, py + ph - 0.5)
          ..lineTo(tipX + 5, py + ph - 0.5)
          ..lineTo(tipX, py + ph + 5)
          ..close(),
        Paint()..color = _white,
      );
      a.paint(canvas, Offset(px + padX, py + padY));
      b.paint(canvas, Offset(px + padX, py + padY + a.height - 1));
    }
  }

  @override
  bool shouldRepaint(covariant _BarsPainter old) =>
      old.progress != progress ||
      old.selected != selected ||
      old.total != total ||
      old.budget != budget ||
      old.daysInMonth != daysInMonth ||
      old.deep != deep ||
      !_same(old.daily, daily);

  static bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.cumulative,
    required this.daysInMonth,
    required this.budget,
    required this.progress,
    required this.labelStyle,
    required this.amountStyle,
    required this.amountLabel,
    required this.deep,
  });

  final List<int> cumulative;
  final int daysInMonth;
  final int? budget;
  final double progress;
  final TextStyle labelStyle;
  final TextStyle amountStyle;
  final String amountLabel;

  /// A dark shade of the card colour, used for the ribbon's thickness.
  final Color deep;

  static const _white = Color(0xFFFFFFFF);
  static const _black = Color(0xFF000000);

  TextPainter _text(String s, TextStyle style) => TextPainter(
    text: TextSpan(text: s, style: style),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    if (cumulative.isEmpty) return;
    const left = 16.0, right = 18.0, top = 38.0, bottom = 26.0;
    final w = size.width - left - right;
    final h = size.height - top - bottom;
    final maxY = [
      (budget ?? 0),
      cumulative.last,
      1,
    ].reduce((a, b) => a > b ? a : b).toDouble();

    double x(int day) => left + w * (day - 1) / (daysInMonth - 1).clamp(1, 99);
    double y(num v) => top + h - h * (v / maxY);

    // Grid: three faint rules, brighter at the floor.
    final grid = Paint()
      ..strokeWidth = 1
      ..color = _white.withValues(alpha: 0.07);
    for (var i = 0; i < 3; i++) {
      final gy = top + h * i / 2;
      canvas.drawLine(Offset(left, gy), Offset(left + w, gy), grid);
    }
    canvas.drawLine(
      Offset(left, top + h),
      Offset(left + w, top + h),
      Paint()
        ..strokeWidth = 1.2
        ..color = _white.withValues(alpha: 0.22),
    );

    // Day labels along the floor.
    final first = _text('1', labelStyle);
    final lastDay = _text('$daysInMonth', labelStyle);
    first.paint(canvas, Offset(left - first.width / 2, top + h + 8));
    lastDay.paint(canvas, Offset(left + w - lastDay.width / 2, top + h + 8));

    // Even-pace line to the budget, dashed, with a dot where it ends.
    if (budget != null && budget! > 0) {
      final a = Offset(left, y(0));
      final b = Offset(left + w, y(budget!));
      final dash = Paint()
        ..color = _white.withValues(alpha: 0.42)
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round;
      const step = 6.0;
      final len = (b - a).distance;
      for (var d = 0.0; d < len; d += step * 2) {
        canvas.drawLine(
          Offset.lerp(a, b, d / len)!,
          Offset.lerp(a, b, ((d + step) / len).clamp(0, 1))!,
          dash,
        );
      }
      canvas.drawCircle(b, 4, Paint()..color = _white.withValues(alpha: 0.2));
      canvas.drawCircle(
        b,
        2.4,
        Paint()..color = _white.withValues(alpha: 0.75),
      );
    }

    // The spending line as a smooth path.
    final pts = [
      for (var i = 0; i < cumulative.length; i++)
        Offset(x(i + 1), y(cumulative[i])),
    ];
    final line = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      final prev = pts[i - 1];
      final cur = pts[i];
      final mid = (prev.dx + cur.dx) / 2;
      line.cubicTo(mid, prev.dy, mid, cur.dy, cur.dx, cur.dy);
    }

    // Reveal left to right: clip to [progress] of the way.
    final endX = pts.last.dx;
    final clipW = (endX - left) * progress + left + 2;
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, clipW, size.height));

    // Area under the ribbon, brightest right under the line.
    final peak = pts.map((o) => o.dy).reduce((a, b) => a < b ? a : b);
    final area = Path.from(line)
      ..lineTo(pts.last.dx, top + h)
      ..lineTo(pts.first.dx, top + h)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            _white.withValues(alpha: 0.42),
            _white.withValues(alpha: 0.02),
          ],
        ).createShader(Rect.fromLTRB(left, peak - 6, left + w, top + h)),
    );

    // Soft shadow cast on the floor below the ribbon.
    canvas.drawPath(
      line.shift(const Offset(0, 12)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = _black.withValues(alpha: 0.30)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );

    // The ribbon's thickness: the line repeated downwards in dark steps.
    const layers = 5;
    for (var i = layers; i >= 1; i--) {
      canvas.drawPath(
        line.shift(Offset(0, i * 0.8)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.6
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = Color.lerp(deep, _white, 0.10 * (1 - i / layers))!,
      );
    }

    // The ribbon's lit face, a touch brighter towards today, plus a hairline
    // highlight on its upper edge.
    canvas.drawPath(
      line,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..shader = LinearGradient(
          colors: [_white.withValues(alpha: 0.72), _white],
        ).createShader(Rect.fromLTWH(left, top, w, h)),
    );
    canvas.drawPath(
      line.shift(const Offset(0, -1.1)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..strokeCap = StrokeCap.round
        ..color = _white.withValues(alpha: 0.9),
    );
    canvas.restore();

    // Today: a dashed drop line, a glowing point and the amount above it.
    if (progress > 0.97) {
      final p = pts.last;
      final drop = Paint()
        ..strokeWidth = 1.2
        ..color = _white.withValues(alpha: 0.35);
      for (var yy = p.dy + 8; yy < top + h; yy += 6) {
        canvas.drawLine(
          Offset(p.dx, yy),
          Offset(p.dx, (yy + 3).clamp(0, top + h)),
          drop,
        );
      }
      canvas.drawCircle(
        p,
        13,
        Paint()
          ..color = _white.withValues(alpha: 0.28)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
      canvas.drawCircle(
        p,
        7.5,
        Paint()..color = _white.withValues(alpha: 0.35),
      );
      canvas.drawCircle(p, 5, Paint()..color = _white);
      canvas.drawCircle(p, 2.2, Paint()..color = deep);

      // Floating amount pill, nudged to stay inside the well.
      final t = _text(amountLabel, amountStyle);
      const padX = 10.0, padY = 5.0;
      final pw = t.width + padX * 2, ph = t.height + padY * 2;
      final px = (p.dx - pw / 2).clamp(6.0, size.width - pw - 6);
      final py = (p.dy - 18 - ph).clamp(6.0, size.height);
      final pill = RRect.fromRectAndRadius(
        Rect.fromLTWH(px, py, pw, ph),
        Radius.circular(ph / 2),
      );
      canvas.drawRRect(
        pill.shift(const Offset(0, 3)),
        Paint()
          ..color = _black.withValues(alpha: 0.28)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
      canvas.drawRRect(pill, Paint()..color = _white);
      t.paint(canvas, Offset(px + padX, py + padY));

      // Today's day number under the floor, if there is room beside "1" and
      // the last day.
      final today = _text('${cumulative.length}', labelStyle);
      final tx = p.dx - today.width / 2;
      if (tx > left + 22 && tx + today.width < left + w - 22) {
        today.paint(canvas, Offset(tx, top + h + 8));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ChartPainter old) =>
      old.progress != progress ||
      old.budget != budget ||
      old.daysInMonth != daysInMonth ||
      old.amountLabel != amountLabel ||
      !_same(old.cumulative, cumulative);

  static bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
