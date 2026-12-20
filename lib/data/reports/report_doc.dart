/// A report as plain data: a title and a list of blocks (figures, charts,
/// tables). The same document is drawn on screen (preview) and into the PDF, so
/// the two always agree.
class ReportDoc {
  const ReportDoc({
    required this.title,
    required this.subtitle,
    required this.blocks,
    required this.fileName,
    this.generatedOn,
  });

  final String title;

  /// "December 2026", "1 Nov 2026 to 15 Dec 2026", ...
  final String subtitle;
  final List<ReportBlock> blocks;

  /// Without folder, e.g. `Monthly-summary-2026-12.pdf`.
  final String fileName;
  final DateTime? generatedOn;

  bool get isEmpty => blocks.isEmpty;
}

sealed class ReportBlock {
  const ReportBlock();
}

/// One headline figure.
class Stat {
  const Stat(this.label, this.value, {this.sub, this.tone = StatTone.plain});
  final String label;
  final String value;

  /// A small line under the value, e.g. "Rs 4,000 more than November".
  final String? sub;
  final StatTone tone;
}

enum StatTone { plain, good, bad }

/// A row of headline figures.
class StatsBlock extends ReportBlock {
  const StatsBlock(this.stats);
  final List<Stat> stats;
}

/// A named run of values for a bar or line chart.
class Series {
  const Series(this.name, this.values, {this.colorIndex = 0});
  final String name;
  final List<double> values;
  final int colorIndex;
}

/// Vertical bars, one slot per label; several series sit side by side in a
/// slot. [marker] draws a tick across each slot (such as the budget).
class BarsBlock extends ReportBlock {
  const BarsBlock({
    required this.title,
    required this.labels,
    required this.series,
    this.marker,
    this.markerName,
    this.caption,
    this.labelEvery = 1,
  });
  final String title;
  final List<String> labels;
  final List<Series> series;
  final List<double>? marker;
  final String? markerName;
  final String? caption;

  /// Show only every n-th label (a month of days is too many to print).
  final int labelEvery;
}

/// One line: points are (x, y) with x in any unit as long as it is increasing.
class LineSeries {
  const LineSeries(this.name, this.points, {this.colorIndex = 0});
  final String name;
  final List<(double, double)> points;
  final int colorIndex;
}

/// Lines over a shared x axis; [xLabels] maps a few x values to text.
class LinesBlock extends ReportBlock {
  const LinesBlock({
    required this.title,
    required this.series,
    required this.xLabels,
    this.caption,
    this.moneyAxis = true,
  });
  final String title;
  final List<LineSeries> series;
  final List<(double, String)> xLabels;
  final String? caption;
  final bool moneyAxis;
}

/// One row of a breakdown: label, amount, share of the whole.
class BreakdownRow {
  const BreakdownRow(
    this.label,
    this.value,
    this.share, {
    this.colorIndex = 0,
    this.note,
  });
  final String label;
  final String value;

  /// 0 to 1.
  final double share;
  final int colorIndex;
  final String? note;
}

class BreakdownBlock extends ReportBlock {
  const BreakdownBlock({required this.title, required this.rows});
  final String title;
  final List<BreakdownRow> rows;
}

/// One table column.
class Col {
  const Col(this.label, {this.right = false, this.flex = 1});
  final String label;
  final bool right;
  final double flex;
}

class TableBlock extends ReportBlock {
  const TableBlock({
    required this.title,
    required this.columns,
    required this.rows,
    this.footer,
    this.caption,
  });
  final String? title;
  final List<Col> columns;
  final List<List<String>> rows;

  /// A closing row (totals), same length as [columns].
  final List<String>? footer;
  final String? caption;
}

/// A short paragraph, such as "No budget was set for this month."
class TextBlock extends ReportBlock {
  const TextBlock(this.text);
  final String text;
}
