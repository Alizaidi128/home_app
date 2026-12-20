import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/tokens.dart';
import '../../core/widgets.dart';
import '../../data/reports/chart_math.dart';
import '../../data/reports/report_doc.dart';

/// Draws one [ReportBlock] on screen, in the app's own look. The PDF draws
/// the same blocks (see `report_pdf.dart`), so what you preview is what you
/// save.
class ReportBlockView extends StatelessWidget {
  const ReportBlockView(this.block, {super.key});
  final ReportBlock block;

  @override
  Widget build(BuildContext context) => switch (block) {
    final StatsBlock b => _Stats(b),
    final BarsBlock b => _ChartCard(
      title: b.title,
      caption: b.caption,
      legend: [
        if (b.series.length > 1 || b.marker != null)
          for (final s in b.series) (s.name, _colorAt(context, s.colorIndex)),
        if (b.marker != null)
          (b.markerName ?? 'Budget', context.palette.warnInk),
      ],
      child: SizedBox(
        height: 190,
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: _BarsPainter(b, context),
          ),
        ),
      ),
    ),
    final LinesBlock b => _ChartCard(
      title: b.title,
      caption: b.caption,
      legend: b.series.length > 1
          ? [
              for (final s in b.series)
                (s.name, _colorAt(context, s.colorIndex)),
            ]
          : const [],
      child: SizedBox(
        height: 190,
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: _LinesPainter(b, context),
          ),
        ),
      ),
    ),
    final BreakdownBlock b => _Breakdown(b),
    final TableBlock b => _Table(b),
    final TextBlock b => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(b.text, style: context.text.bodyMedium),
    ),
  };
}

/// Chart colours beyond the four category colours; the PDF uses the same.
const _moreColors = [
  Color(0xFF5F8F2F),
  Color(0xFFB4412F),
  Color(0xFF2E8FA3),
  Color(0xFF8C7A2B),
];

Color _colorAt(BuildContext context, int i) {
  final cats = context.palette.categories;
  final k = i % (cats.length + _moreColors.length);
  return k < cats.length ? cats[k] : _moreColors[k - cats.length];
}

class _Stats extends StatelessWidget {
  const _Stats(this.b);
  final StatsBlock b;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return LayoutBuilder(
      builder: (context, c) {
        final per = c.maxWidth >= 560 ? 3 : 2;
        final w = (c.maxWidth - (per - 1) * 10) / per;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final s in b.stats)
              SizedBox(
                width: w,
                child: AppCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.label, style: context.text.bodySmall),
                      const SizedBox(height: 4),
                      Text(
                        s.value,
                        style: context.text.titleLarge?.copyWith(
                          color: switch (s.tone) {
                            StatTone.good => p.accent,
                            StatTone.bad => p.warnInk,
                            StatTone.plain => p.ink,
                          },
                        ),
                      ),
                      if (s.sub != null) ...[
                        const SizedBox(height: 2),
                        Text(s.sub!, style: context.text.bodySmall),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({
    required this.title,
    required this.child,
    required this.legend,
    this.caption,
  });
  final String title;
  final Widget child;
  final List<(String, Color)> legend;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(title),
        const SizedBox(height: 8),
        AppCard(
          padding: const EdgeInsets.fromLTRB(12, 16, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              child,
              if (legend.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 14,
                  runSpacing: 4,
                  children: [
                    for (final l in legend)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              color: l.$2,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              l.$1,
                              style: context.text.bodySmall,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
              if (caption != null) ...[
                const SizedBox(height: 6),
                Text(caption!, style: context.text.bodySmall),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

void _label(
  Canvas canvas,
  String s,
  Offset at,
  TextStyle style, {
  TextAlign align = TextAlign.left,
}) {
  final tp = TextPainter(
    text: TextSpan(text: s, style: style),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();
  final dx = switch (align) {
    TextAlign.center => -tp.width / 2,
    TextAlign.right => -tp.width,
    _ => 0.0,
  };
  tp.paint(canvas, at + Offset(dx, 0));
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.b, BuildContext context)
    : p = context.palette,
      style = context.text.bodySmall!.copyWith(fontSize: 10),
      colors = [for (final s in b.series) _colorAt(context, s.colorIndex)];
  final BarsBlock b;
  final AppPalette p;
  final TextStyle style;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 36.0, bottom = 20.0, top = 6.0;
    final w = size.width - left, ph = size.height - bottom - top;
    var maxV = 0.0;
    for (final s in b.series) {
      for (final v in s.values) {
        maxV = math.max(maxV, v);
      }
    }
    for (final v in b.marker ?? const <double>[]) {
      maxV = math.max(maxV, v);
    }
    final axis = niceAxis(maxV);
    double yOf(double v) => size.height - bottom - v / axis.top * ph;

    final grid = Paint()
      ..color = p.line
      ..strokeWidth = 1;
    for (var v = 0.0; v <= axis.top + 1e-6; v += axis.step) {
      canvas.drawLine(Offset(left, yOf(v)), Offset(size.width, yOf(v)), grid);
      _label(
        canvas,
        compactMoney(v),
        Offset(left - 6, yOf(v) - 6),
        style,
        align: TextAlign.right,
      );
    }
    final n = b.labels.length;
    if (n == 0) return;
    final slot = w / n;
    final k = b.series.length;
    final gap = slot * (n > 20 ? 0.2 : 0.3);
    final bw = (slot - gap) / k;
    for (var i = 0; i < n; i++) {
      for (var s = 0; s < k; s++) {
        final v = i < b.series[s].values.length ? b.series[s].values[i] : 0.0;
        if (v <= 0) continue;
        final r = RRect.fromRectAndCorners(
          Rect.fromLTRB(
            left + i * slot + gap / 2 + s * bw,
            yOf(v),
            left + i * slot + gap / 2 + (s + 1) * bw,
            yOf(0),
          ),
          topLeft: const Radius.circular(3),
          topRight: const Radius.circular(3),
        );
        canvas.drawRRect(r, Paint()..color = colors[s]);
      }
      if (i % b.labelEvery == 0 && b.labels[i].isNotEmpty) {
        _label(
          canvas,
          b.labels[i],
          Offset(left + i * slot + slot / 2, size.height - bottom + 5),
          style,
          align: TextAlign.center,
        );
      }
    }
    final m = b.marker;
    if (m != null) {
      final pen = Paint()
        ..color = p.warnInk
        ..strokeWidth = 1.6
        ..style = PaintingStyle.stroke;
      void dash(Offset a, Offset c) {
        final len = (c - a).distance;
        for (var d = 0.0; d < len; d += 8) {
          final t0 = d / len, t1 = math.min(d + 4, len) / len;
          canvas.drawLine(Offset.lerp(a, c, t0)!, Offset.lerp(a, c, t1)!, pen);
        }
      }

      if (m.every((v) => v == m.first)) {
        dash(Offset(left, yOf(m.first)), Offset(size.width, yOf(m.first)));
      } else {
        for (var i = 0; i < n && i < m.length; i++) {
          canvas.drawLine(
            Offset(left + i * slot + 1, yOf(m[i])),
            Offset(left + (i + 1) * slot - 1, yOf(m[i])),
            pen,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) => old.b != b || old.p != p;
}

class _LinesPainter extends CustomPainter {
  _LinesPainter(this.b, BuildContext context)
    : p = context.palette,
      style = context.text.bodySmall!.copyWith(fontSize: 10),
      colors = [for (final s in b.series) _colorAt(context, s.colorIndex)];
  final LinesBlock b;
  final AppPalette p;
  final TextStyle style;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    var minX = double.infinity, maxX = -double.infinity;
    var minY = double.infinity, maxY = -double.infinity;
    for (final s in b.series) {
      for (final pt in s.points) {
        minX = math.min(minX, pt.$1);
        maxX = math.max(maxX, pt.$1);
        minY = math.min(minY, pt.$2);
        maxY = math.max(maxY, pt.$2);
      }
    }
    if (minX == double.infinity) return;
    const left = 40.0, bottom = 20.0, top = 6.0, right = 10.0;
    final w = size.width - left - right, ph = size.height - bottom - top;
    final lo = math.min(0.0, minY);
    final axis = niceAxis(math.max(maxY, 1) - lo);
    final base = lo < 0 ? (lo / axis.step).floorToDouble() * axis.step : 0.0;
    final topV = base + axis.top;
    final spanY = (topV - base) == 0 ? 1.0 : topV - base;
    final spanX = (maxX - minX) == 0 ? 1.0 : maxX - minX;
    double xOf(double x) => left + (x - minX) / spanX * w;
    double yOf(double v) => size.height - bottom - (v - base) / spanY * ph;

    final grid = Paint()
      ..color = p.line
      ..strokeWidth = 1;
    for (var v = base; v <= topV + 1e-6; v += axis.step) {
      canvas.drawLine(
        Offset(left, yOf(v)),
        Offset(size.width - right, yOf(v)),
        grid,
      );
      _label(
        canvas,
        compactMoney(v),
        Offset(left - 6, yOf(v) - 6),
        style,
        align: TextAlign.right,
      );
    }
    for (final l in b.xLabels) {
      final x = xOf(l.$1).clamp(left + 26, size.width - right - 26).toDouble();
      _label(
        canvas,
        l.$2,
        Offset(x, size.height - bottom + 5),
        style,
        align: TextAlign.center,
      );
    }
    for (var si = 0; si < b.series.length; si++) {
      final s = b.series[si];
      if (s.points.isEmpty) continue;
      final path = Path()
        ..moveTo(xOf(s.points.first.$1), yOf(s.points.first.$2));
      // A price holds until it changes, so the line steps rather than slopes.
      for (var i = 1; i < s.points.length; i++) {
        path
          ..lineTo(xOf(s.points[i].$1), yOf(s.points[i - 1].$2))
          ..lineTo(xOf(s.points[i].$1), yOf(s.points[i].$2));
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = colors[si]
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawCircle(
        Offset(xOf(s.points.last.$1), yOf(s.points.last.$2)),
        3.4,
        Paint()..color = colors[si],
      );
    }
  }

  @override
  bool shouldRepaint(_LinesPainter old) => old.b != b || old.p != p;
}

class _Breakdown extends StatelessWidget {
  const _Breakdown(this.b);
  final BreakdownBlock b;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(b.title),
        const SizedBox(height: 8),
        AppCard(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Column(
            children: [
              for (final r in b.rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              r.label,
                              style: context.text.titleSmall,
                            ),
                          ),
                          Text(
                            '${(r.share * 100).round()}%',
                            style: context.text.bodySmall,
                          ),
                          const SizedBox(width: 12),
                          Text(r.value, style: context.text.titleSmall),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: Stack(
                          children: [
                            Container(height: 7, color: p.accentSoft),
                            FractionallySizedBox(
                              widthFactor: math.max(0.01, r.share.clamp(0, 1)),
                              child: Container(
                                height: 7,
                                color: _colorAt(context, r.colorIndex),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Table extends StatelessWidget {
  const _Table(this.b);
  final TableBlock b;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final base = context.text.bodySmall!;
    Widget cell(String s, int i, {bool bold = false, Color? color}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
      child: Text(
        s,
        textAlign: b.columns[i].right ? TextAlign.right : TextAlign.left,
        softWrap: !b.columns[i].right,
        style: base.copyWith(
          color: color ?? p.ink,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
    );

    final table = Table(
      columnWidths: {
        for (var i = 0; i < b.columns.length; i++)
          i: FlexColumnWidth(b.columns[i].flex),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        TableRow(
          decoration: BoxDecoration(color: p.accentSoft),
          children: [
            for (var i = 0; i < b.columns.length; i++)
              cell(b.columns[i].label, i, bold: true, color: p.accent),
          ],
        ),
        for (final r in b.rows)
          TableRow(
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: p.line)),
            ),
            children: [for (var i = 0; i < r.length; i++) cell(r[i], i)],
          ),
        if (b.footer != null)
          TableRow(
            children: [
              for (var i = 0; i < b.footer!.length; i++)
                cell(b.footer![i], i, bold: true),
            ],
          ),
      ],
    );

    // Wide tables scroll sideways on a phone instead of squeezing the text.
    final minWidth = b.columns.length >= 4 ? 520.0 : 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (b.title != null) ...[
          SectionTitle(b.title!),
          const SizedBox(height: 8),
        ],
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: LayoutBuilder(
            builder: (context, c) => c.maxWidth >= minWidth
                ? table
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(width: minWidth, child: table),
                  ),
          ),
        ),
        if (b.caption != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(b.caption!, style: context.text.bodySmall),
          ),
      ],
    );
  }
}
