import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'chart_math.dart';
import 'report_doc.dart';

const _teal = PdfColor.fromInt(0xFF0E6B5E);
const _tealSoft = PdfColor.fromInt(0xFFE3F0ED);
const _ink = PdfColor.fromInt(0xFF1B2421);
const _muted = PdfColor.fromInt(0xFF6A7773);
const _line = PdfColor.fromInt(0xFFD9DEDB);
const _good = PdfColor.fromInt(0xFF0E6B5E);
const _bad = PdfColor.fromInt(0xFFB4412F);

/// The same four hues as the app's category colours, so a report matches it.
const reportColors = <PdfColor>[
  PdfColor.fromInt(0xFF0E6B5E),
  PdfColor.fromInt(0xFFB45309),
  PdfColor.fromInt(0xFF3E63A8),
  PdfColor.fromInt(0xFF8A4F7D),
  PdfColor.fromInt(0xFF5F8F2F),
  PdfColor.fromInt(0xFFB4412F),
  PdfColor.fromInt(0xFF2E8FA3),
  PdfColor.fromInt(0xFF8C7A2B),
];

PdfColor _color(int i) => reportColors[i % reportColors.length];

/// Draws [doc] as an A4 PDF: a header, then each block in order. Charts are
/// drawn as vector graphics, so they stay sharp at any zoom.
Future<Uint8List> buildReportPdf(
  ReportDoc doc, {
  ByteData? fallbackFont,
}) async {
  final fallback = fallbackFont == null ? null : pw.Font.ttf(fallbackFont);
  final theme = pw.ThemeData.withFont(
    base: pw.Font.helvetica(),
    bold: pw.Font.helveticaBold(),
    fontFallback: [?fallback],
  );
  final pdf = pw.Document(title: doc.title, author: 'Home');
  final font = PdfFont.helvetica(pdf.document);

  pw.TextStyle t({
    double size = 10,
    bool bold = false,
    PdfColor color = _ink,
  }) => pw.TextStyle(
    fontSize: size,
    fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    color: color,
  );

  pw.Widget heading(String s) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 16, bottom: 6),
    child: pw.Text(s, style: t(size: 12.5, bold: true, color: _teal)),
  );

  // --- stats: a wrapped row of boxes
  pw.Widget stats(StatsBlock b) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 6),
    child: pw.Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final s in b.stats)
          pw.Container(
            width: b.stats.length <= 3 ? 165 : 124,
            padding: const pw.EdgeInsets.all(9),
            decoration: pw.BoxDecoration(
              color: _tealSoft,
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(s.label, style: t(size: 8.5, color: _muted)),
                pw.SizedBox(height: 3),
                pw.Text(
                  s.value,
                  style: t(
                    size: 14,
                    bold: true,
                    color: switch (s.tone) {
                      StatTone.good => _good,
                      StatTone.bad => _bad,
                      StatTone.plain => _ink,
                    },
                  ),
                ),
                if (s.sub != null) ...[
                  pw.SizedBox(height: 2),
                  pw.Text(s.sub!, style: t(size: 8, color: _muted)),
                ],
              ],
            ),
          ),
      ],
    ),
  );

  // --- shared drawing helpers
  void text(
    PdfGraphics g,
    String s,
    double x,
    double y, {
    double size = 7.5,
    PdfColor color = _muted,
    PdfFont? f,
    String align = 'left',
  }) {
    final use = f ?? font;
    final w = use.stringMetrics(s).width * size;
    g
      ..setFillColor(color)
      ..drawString(
        use,
        size,
        s,
        align == 'center' ? x - w / 2 : (align == 'right' ? x - w : x),
        y,
      );
  }

  // --- bars
  pw.Widget bars(BarsBlock b) {
    const h = 170.0;
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        heading(b.title),
        pw.CustomPaint(
          size: const PdfPoint(double.infinity, h),
          painter: (g, size) {
            const left = 36.0, bottom = 18.0, top = 6.0;
            final w = size.x - left, ph = size.y - bottom - top;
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
            double yOf(double v) => bottom + v / axis.top * ph;

            g.setLineWidth(0.5);
            for (var v = 0.0; v <= axis.top + 1e-6; v += axis.step) {
              g
                ..setStrokeColor(_line)
                ..moveTo(left, yOf(v))
                ..lineTo(size.x, yOf(v))
                ..strokePath();
              text(g, compactMoney(v), left - 4, yOf(v) - 2.5, align: 'right');
            }
            final n = b.labels.length;
            final slot = w / n;
            final k = b.series.length;
            final gap = slot * (n > 20 ? 0.2 : 0.3);
            final bw = (slot - gap) / k;
            for (var i = 0; i < n; i++) {
              for (var s = 0; s < k; s++) {
                final v = i < b.series[s].values.length
                    ? b.series[s].values[i]
                    : 0.0;
                if (v <= 0) continue;
                g
                  ..setFillColor(_color(b.series[s].colorIndex))
                  ..drawRect(
                    left + i * slot + gap / 2 + s * bw,
                    bottom,
                    bw,
                    yOf(v) - bottom,
                  )
                  ..fillPath();
              }
              if (i % b.labelEvery == 0 && b.labels[i].isNotEmpty) {
                text(
                  g,
                  b.labels[i],
                  left + i * slot + slot / 2,
                  5,
                  align: 'center',
                );
              }
            }
            final m = b.marker;
            if (m != null) {
              g
                ..setStrokeColor(_bad)
                ..setLineWidth(1.2)
                ..setLineDashPattern([3, 2]);
              if (m.every((v) => v == m.first)) {
                g
                  ..moveTo(left, yOf(m.first))
                  ..lineTo(size.x, yOf(m.first))
                  ..strokePath();
              } else {
                for (var i = 0; i < n && i < m.length; i++) {
                  g
                    ..moveTo(left + i * slot + 1, yOf(m[i]))
                    ..lineTo(left + (i + 1) * slot - 1, yOf(m[i]))
                    ..strokePath();
                }
              }
              g.setLineDashPattern();
            }
          },
        ),
        pw.SizedBox(height: 4),
        _legend([
          if (b.series.length > 1 || b.marker != null)
            for (final s in b.series) (s.name, _color(s.colorIndex)),
          if (b.marker != null) (b.markerName ?? 'Budget', _bad),
        ]),
        if (b.caption != null)
          pw.Text(b.caption!, style: t(size: 8, color: _muted)),
      ],
    );
  }

  // --- lines
  pw.Widget lines(LinesBlock b) {
    const h = 170.0;
    var minX = double.infinity, maxX = -double.infinity;
    var minY = double.infinity, maxY = -double.infinity;
    for (final s in b.series) {
      for (final p in s.points) {
        minX = math.min(minX, p.$1);
        maxX = math.max(maxX, p.$1);
        minY = math.min(minY, p.$2);
        maxY = math.max(maxY, p.$2);
      }
    }
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        heading(b.title),
        pw.CustomPaint(
          size: const PdfPoint(double.infinity, h),
          painter: (g, size) {
            const left = 40.0, bottom = 18.0, top = 6.0, right = 8.0;
            final w = size.x - left - right, ph = size.y - bottom - top;
            // Axis from just under the lowest to just over the highest value.
            final lo = math.min(0.0, minY);
            final axis = niceAxis(math.max(maxY, 1) - lo);
            final base = lo < 0
                ? (lo / axis.step).floorToDouble() * axis.step
                : 0.0;
            final topV = base + axis.top;
            final spanY = (topV - base) == 0 ? 1.0 : topV - base;
            final spanX = (maxX - minX) == 0 ? 1.0 : maxX - minX;
            double xOf(double x) => left + (x - minX) / spanX * w;
            double yOf(double v) => bottom + (v - base) / spanY * ph;

            g.setLineWidth(0.5);
            for (var v = base; v <= topV + 1e-6; v += axis.step) {
              g
                ..setStrokeColor(_line)
                ..moveTo(left, yOf(v))
                ..lineTo(size.x - right, yOf(v))
                ..strokePath();
              text(g, compactMoney(v), left - 4, yOf(v) - 2.5, align: 'right');
            }
            for (final l in b.xLabels) {
              text(
                g,
                l.$2,
                xOf(l.$1).clamp(left + 24, size.x - right - 24),
                5,
                align: 'center',
              );
            }
            for (final s in b.series) {
              if (s.points.isEmpty) continue;
              g
                ..setStrokeColor(_color(s.colorIndex))
                ..setLineWidth(1.6)
                ..setLineJoin(PdfLineJoin.round)
                ..moveTo(xOf(s.points.first.$1), yOf(s.points.first.$2));
              // A price holds until it changes, so draw steps, not slopes.
              for (var i = 1; i < s.points.length; i++) {
                final p = s.points[i];
                g
                  ..lineTo(xOf(p.$1), yOf(s.points[i - 1].$2))
                  ..lineTo(xOf(p.$1), yOf(p.$2));
              }
              g.strokePath();
              g
                ..setFillColor(_color(s.colorIndex))
                ..drawEllipse(
                  xOf(s.points.last.$1),
                  yOf(s.points.last.$2),
                  2.2,
                  2.2,
                )
                ..fillPath();
            }
          },
        ),
        pw.SizedBox(height: 4),
        if (b.series.length > 1)
          _legend([for (final s in b.series) (s.name, _color(s.colorIndex))]),
        if (b.caption != null)
          pw.Text(b.caption!, style: t(size: 8, color: _muted)),
      ],
    );
  }

  // --- breakdown: label, bar, amount
  pw.Widget breakdown(BreakdownBlock b) => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      heading(b.title),
      for (final r in b.rows)
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 3),
          child: pw.Row(
            children: [
              pw.SizedBox(
                width: 110,
                child: pw.Text(r.label, style: t(size: 9.5), maxLines: 1),
              ),
              pw.Expanded(
                child: pw.CustomPaint(
                  size: const PdfPoint(double.infinity, 9),
                  painter: (g, size) {
                    g
                      ..setFillColor(_tealSoft)
                      ..drawRRect(0, 0, size.x, size.y, 2, 2)
                      ..fillPath()
                      ..setFillColor(_color(r.colorIndex))
                      ..drawRRect(
                        0,
                        0,
                        math.max(2, size.x * r.share.clamp(0, 1)),
                        size.y,
                        2,
                        2,
                      )
                      ..fillPath();
                  },
                ),
              ),
              pw.SizedBox(
                width: 34,
                child: pw.Text(
                  '${(r.share * 100).round()}%',
                  style: t(size: 8.5, color: _muted),
                  textAlign: pw.TextAlign.right,
                ),
              ),
              pw.SizedBox(
                width: 78,
                child: pw.Text(
                  r.value,
                  style: t(size: 9.5, bold: true),
                  textAlign: pw.TextAlign.right,
                ),
              ),
            ],
          ),
        ),
    ],
  );

  // --- table
  // Not wrapped in a Column: a table taller than a page can only be split
  // across pages when it sits directly in the page body.
  List<pw.Widget> table(TableBlock b) {
    final widths = <int, pw.TableColumnWidth>{
      for (var i = 0; i < b.columns.length; i++)
        i: pw.FlexColumnWidth(b.columns[i].flex),
    };
    pw.Widget cell(String s, int i, {bool bold = false, PdfColor? color}) =>
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3.5),
          child: pw.Text(
            s,
            style: t(size: 8.8, bold: bold, color: color ?? _ink),
            textAlign: b.columns[i].right
                ? pw.TextAlign.right
                : pw.TextAlign.left,
          ),
        );
    final parts = <pw.Widget>[
      if (b.title != null) heading(b.title!),
      pw.Table(
        columnWidths: widths,
        border: const pw.TableBorder(
          horizontalInside: pw.BorderSide(color: _line, width: 0.4),
          bottom: pw.BorderSide(color: _line, width: 0.4),
        ),
        children: [
          pw.TableRow(
            decoration: const pw.BoxDecoration(color: _tealSoft),
            children: [
              for (var i = 0; i < b.columns.length; i++)
                cell(b.columns[i].label, i, bold: true, color: _teal),
            ],
          ),
          for (final r in b.rows)
            pw.TableRow(
              children: [for (var i = 0; i < r.length; i++) cell(r[i], i)],
            ),
          if (b.footer != null)
            pw.TableRow(
              decoration: const pw.BoxDecoration(
                border: pw.Border(top: pw.BorderSide(color: _teal, width: 1)),
              ),
              children: [
                for (var i = 0; i < b.footer!.length; i++)
                  cell(b.footer![i], i, bold: true),
              ],
            ),
        ],
      ),
      if (b.caption != null)
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 4),
          child: pw.Text(b.caption!, style: t(size: 8, color: _muted)),
        ),
    ];
    // A short table stays in one piece (moves to the next page whole) so its
    // heading is never left alone at the foot of a page.
    if (b.rows.length <= 14) {
      return [
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: parts,
        ),
      ];
    }
    return parts;
  }

  List<pw.Widget> block(ReportBlock b) => switch (b) {
    StatsBlock() => [stats(b)],
    BarsBlock() => [bars(b)],
    LinesBlock() => [lines(b)],
    BreakdownBlock() => [breakdown(b)],
    TableBlock() => table(b),
    TextBlock() => [
      pw.Padding(
        padding: const pw.EdgeInsets.only(top: 14),
        child: pw.Text(b.text, style: t(size: 10.5, color: _muted)),
      ),
    ],
  };

  pdf.addPage(
    pw.MultiPage(
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(40, 40, 40, 44),
        theme: theme,
      ),
      header: (ctx) => ctx.pageNumber == 1
          ? pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      doc.title,
                      style: t(size: 22, bold: true, color: _teal),
                    ),
                    pw.Text(
                      'Home',
                      style: t(size: 10, bold: true, color: _muted),
                    ),
                  ],
                ),
                pw.SizedBox(height: 3),
                pw.Text(doc.subtitle, style: t(size: 11, color: _muted)),
                pw.SizedBox(height: 6),
                pw.Divider(color: _teal, thickness: 1.2),
              ],
            )
          : pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 6),
              child: pw.Text(
                '${doc.title}  |  ${doc.subtitle}',
                style: t(size: 8.5, color: _muted),
              ),
            ),
      footer: (ctx) => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            doc.generatedOn == null
                ? ''
                : 'Made on ${doc.generatedOn!.day}/${doc.generatedOn!.month}/${doc.generatedOn!.year}',
            style: t(size: 8, color: _muted),
          ),
          pw.Text(
            'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
            style: t(size: 8, color: _muted),
          ),
        ],
      ),
      build: (ctx) => [for (final b in doc.blocks) ...block(b)],
    ),
  );
  return pdf.save();
}

pw.Widget _legend(List<(String, PdfColor)> items) {
  if (items.isEmpty) return pw.SizedBox();
  return pw.Wrap(
    spacing: 12,
    runSpacing: 3,
    children: [
      for (final i in items)
        pw.Row(
          mainAxisSize: pw.MainAxisSize.min,
          children: [
            pw.Container(width: 8, height: 8, color: i.$2),
            pw.SizedBox(width: 4),
            pw.Text(
              i.$1,
              style: const pw.TextStyle(fontSize: 8, color: _muted),
            ),
          ],
        ),
    ],
  );
}
