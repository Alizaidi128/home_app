import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/motion.dart';
import '../../app/tokens.dart';
import '../../core/format.dart';

/// Running total of spending through the month, drawn on the accent hero
/// card. It sits in a recessed glass well: a ribbon with real thickness and a
/// shadow beneath it, a glowing point for today with its amount floating
/// above, faint grid lines, day labels, and a dashed line for an even pace
/// towards the budget. Draws itself in once.
class SpendChart extends StatelessWidget {
  const SpendChart({
    super.key,
    required this.cumulative,
    required this.daysInMonth,
    required this.budget,
    this.height = 150,
  });

  /// Spent so far at the end of each day; index 0 is day 1.
  final List<int> cumulative;
  final int daysInMonth;

  /// The month's budget, or null when none is set.
  final int? budget;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final labelStyle = context.text.labelSmall!.copyWith(
      color: const Color(0xFFFFFFFF).withValues(alpha: 0.7),
      fontSize: 11,
      fontWeight: FontWeight.w700,
    );
    final deep = Color.lerp(p.heroBottom, const Color(0xFF000000), 0.38)!;
    return Semantics(
      label: 'Spending through the month',
      child: DecoratedBox(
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
          border: Border.all(
            color: const Color(0xFFFFFFFF).withValues(alpha: 0.12),
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(19),
          child: RepaintBoundary(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: reduceMotion(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 1000),
              curve: Curves.easeOutCubic,
              builder: (_, t, _) => SizedBox(
                height: height,
                width: double.infinity,
                child: CustomPaint(
                  painter: _ChartPainter(
                    cumulative: cumulative,
                    daysInMonth: daysInMonth,
                    budget: budget,
                    progress: t,
                    labelStyle: labelStyle,
                    amountStyle: context.text.labelMedium!.copyWith(
                      color: deep,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                    amountLabel: pkr(cumulative.last),
                    deep: deep,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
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
