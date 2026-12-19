import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/motion.dart';

/// Running total of spending through the month, drawn on the accent hero
/// card: a soft area under a white line, with a dashed line showing an even
/// pace towards the budget. Draws itself in once.
class SpendChart extends StatelessWidget {
  const SpendChart({
    super.key,
    required this.cumulative,
    required this.daysInMonth,
    required this.budget,
    this.height = 72,
  });

  /// Spent so far at the end of each day; index 0 is day 1.
  final List<int> cumulative;
  final int daysInMonth;

  /// The month's budget, or null when none is set.
  final int? budget;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Spending through the month',
      child: RepaintBoundary(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: reduceMotion(context)
              ? Duration.zero
              : const Duration(milliseconds: 900),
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
  });

  final List<int> cumulative;
  final int daysInMonth;
  final int? budget;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    const white = Color(0xFFFFFFFF);
    if (cumulative.isEmpty) return;
    final top = 6.0;
    final h = size.height - top - 6;
    final maxY = [
      (budget ?? 0),
      cumulative.last,
      1,
    ].reduce((a, b) => a > b ? a : b).toDouble();

    double x(int day) =>
        size.width * (day - 1) / (daysInMonth - 1).clamp(1, 99);
    double y(num v) => top + h - h * (v / maxY);

    // Even-pace line to the budget.
    if (budget != null && budget! > 0) {
      final dash = Paint()
        ..color = white.withValues(alpha: 0.38)
        ..strokeWidth = 1.2;
      final a = Offset(0, y(0));
      final b = Offset(size.width, y(budget!));
      const step = 7.0;
      final len = (b - a).distance;
      for (var d = 0.0; d < len; d += step * 2) {
        final p1 = Offset.lerp(a, b, d / len)!;
        final p2 = Offset.lerp(a, b, ((d + step) / len).clamp(0, 1))!;
        canvas.drawLine(p1, p2, dash);
      }
    }

    // The spending line, revealed left to right by [progress].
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
    final endX = pts.last.dx;
    final clipW = (endX == 0 ? 1.0 : endX) * progress + 2;

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, clipW, size.height));
    final area = Path.from(line)
      ..lineTo(pts.last.dx, size.height)
      ..lineTo(pts.first.dx, size.height)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [white.withValues(alpha: 0.30), white.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      line,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = white,
    );
    canvas.restore();

    // Today's point.
    if (progress > 0.98) {
      canvas.drawCircle(
        pts.last,
        7,
        Paint()..color = white.withValues(alpha: 0.25),
      );
      canvas.drawCircle(pts.last, 3.6, Paint()..color = white);
    }
  }

  @override
  bool shouldRepaint(covariant _ChartPainter old) =>
      old.progress != progress ||
      old.budget != budget ||
      old.daysInMonth != daysInMonth ||
      !_same(old.cumulative, cumulative);

  static bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
