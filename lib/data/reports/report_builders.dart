import '../../core/dates.dart';
import '../../core/format.dart';
import '../db/month.dart';
import '../repositories/expense_repository.dart';
import '../repositories/grocery_repository.dart';
import '../repositories/savings.dart';
import 'report_doc.dart';

// Builders turn plain lists (from the repositories) into a [ReportDoc]. They
// do no I/O, so they are easy to test with small hand-made lists.

String _day(DateTime d) => '${shortDate(d)} ${d.year}';
String _range(DateTime a, DateTime b) => '${_day(a)} to ${_day(b)}';

String _signed(int v) =>
    v == 0 ? pkr(0) : '${v > 0 ? '+' : '-'}${pkr(v.abs())}';

String _pct(double v) => '${v >= 0 ? '+' : '-'}${v.abs().toStringAsFixed(1)}%';

String _plural(int n, String one, [String? many]) =>
    '$n ${n == 1 ? one : (many ?? '${one}s')}';

String _fileMonth(Month m) => '${m.year}-${m.month.toString().padLeft(2, '0')}';

String _fileDay(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// One line of a statement or a top list. Ticked grocery lines are folded into
/// one "Groceries" line per day, so a whole shopping list is not 40 rows.
class _Line {
  const _Line(
    this.date,
    this.title,
    this.category,
    this.amount, {
    this.note,
    this.colorIndex = 0,
    this.count = 1,
  });
  final DateTime date;
  final String title;
  final String category;
  final int amount;
  final String? note;
  final int colorIndex;
  final int count;
}

List<_Line> _lines(List<ExpenseWithCategory> list, {required bool fold}) {
  final out = <_Line>[];
  final byDay = <DateTime, List<ExpenseWithCategory>>{};
  for (final e in list) {
    if (fold && e.expense.groceryLineId != null) {
      byDay.putIfAbsent(dayOf(e.expense.date), () => []).add(e);
    } else {
      out.add(
        _Line(
          e.expense.date,
          e.expense.title,
          e.category.name,
          e.expense.amount,
          note: e.expense.note,
          colorIndex: e.category.colorIndex,
        ),
      );
    }
  }
  for (final g in byDay.entries) {
    out.add(
      _Line(
        g.key,
        'Groceries',
        g.value.first.category.name,
        g.value.fold<int>(0, (a, e) => a + e.expense.amount),
        note: _plural(g.value.length, 'item'),
        colorIndex: g.value.first.category.colorIndex,
        count: g.value.length,
      ),
    );
  }
  return out;
}

/// Total per category name, biggest first.
List<MapEntry<String, ({int total, int count, int color})>> _byCategory(
  List<ExpenseWithCategory> list,
) {
  final m = <String, ({int total, int count, int color})>{};
  for (final e in list) {
    final cur = m[e.category.name];
    m[e.category.name] = (
      total: (cur?.total ?? 0) + e.expense.amount,
      count: (cur?.count ?? 0) + 1,
      color: e.category.colorIndex,
    );
  }
  return m.entries.toList()..sort((a, b) => b.value.total - a.value.total);
}

BreakdownBlock _breakdown(String title, List<ExpenseWithCategory> list) {
  final cats = _byCategory(list);
  final total = cats.fold<int>(0, (a, c) => a + c.value.total);
  return BreakdownBlock(
    title: title,
    rows: [
      for (final c in cats)
        BreakdownRow(
          c.key,
          pkr(c.value.total),
          total == 0 ? 0 : c.value.total / total,
          colorIndex: c.value.color,
          note: _plural(c.value.count, 'expense'),
        ),
    ],
  );
}

// ------------------------------------------------------ 1. monthly summary

/// Budget, spending, where it went and how it compares with the month before.
ReportDoc buildMonthlySummary({
  required Month month,
  required List<ExpenseWithCategory> expenses,
  required List<ExpenseWithCategory> previous,
  required int? budget,
  required bool compare,
  required DateTime now,
}) {
  ReportDoc doc(List<ReportBlock> b) => ReportDoc(
    title: 'Monthly summary',
    subtitle: monthName(month, withYear: true),
    fileName: 'Monthly-summary-${_fileMonth(month)}.pdf',
    generatedOn: now,
    blocks: b,
  );
  if (expenses.isEmpty) {
    return doc([
      TextBlock(
        'No expenses were recorded in ${monthName(month, withYear: true)}.',
      ),
    ]);
  }

  final spent = expenses.fold<int>(0, (a, e) => a + e.expense.amount);
  final prevSpent = previous.fold<int>(0, (a, e) => a + e.expense.amount);
  final isCurrent = Month.fromDate(now) == month;
  final elapsed = isCurrent ? now.day : month.daysInMonth;
  final left = budget == null ? null : budget - spent;

  String? vsPrev;
  var vsTone = StatTone.plain;
  if (compare && previous.isNotEmpty) {
    final d = spent - prevSpent;
    vsPrev = d == 0
        ? 'Same as ${monthName(month.previous)}'
        : '${pkr(d.abs())} ${d > 0 ? 'more' : 'less'} than ${monthName(month.previous)}';
    vsTone = d > 0 ? StatTone.bad : StatTone.good;
  }

  final perDay = List<double>.filled(month.daysInMonth, 0);
  for (final e in expenses) {
    perDay[e.expense.date.day - 1] += e.expense.amount;
  }
  // Only the days that have happened are drawn as bars; later days are empty.
  final labels = [
    for (var d = 1; d <= month.daysInMonth; d++)
      d == 1 || d % 5 == 0 ? '$d' : '',
  ];

  final blocks = <ReportBlock>[
    StatsBlock([
      Stat('Spent', pkr(spent), sub: vsPrev, tone: vsTone),
      if (budget != null) Stat('Budget', pkr(budget)),
      if (left != null)
        Stat(
          isCurrent
              ? (left >= 0 ? 'Left so far' : 'Over budget by')
              : (left >= 0 ? 'Saved' : 'Over budget by'),
          pkr(left.abs()),
          tone: left >= 0 ? StatTone.good : StatTone.bad,
        ),
      Stat('Daily average', pkr((spent / elapsed).round())),
      Stat('Expenses', '${expenses.length}'),
    ]),
    BarsBlock(
      title: 'Spending by day',
      labels: labels,
      series: [Series('Spent', perDay)],
      marker: budget == null
          ? null
          : List.filled(month.daysInMonth, budget / month.daysInMonth),
      markerName: budget == null ? null : 'Even daily pace for the budget',
    ),
    _breakdown('Where it went', expenses),
  ];

  if (compare && previous.isNotEmpty) {
    final now0 = {for (final c in _byCategory(expenses)) c.key: c.value.total};
    final before = {
      for (final c in _byCategory(previous)) c.key: c.value.total,
    };
    final names = {...now0.keys, ...before.keys}.toList()
      ..sort((a, b) => (now0[b] ?? 0).compareTo(now0[a] ?? 0));
    blocks.add(
      TableBlock(
        title: 'Compared with ${monthName(month.previous, withYear: true)}',
        columns: const [
          Col('Category', flex: 2),
          Col('This month', right: true),
          Col('Last month', right: true),
          Col('Change', right: true),
        ],
        rows: [
          for (final n in names)
            [
              n,
              pkr(now0[n] ?? 0),
              pkr(before[n] ?? 0),
              _signed((now0[n] ?? 0) - (before[n] ?? 0)),
            ],
        ],
        footer: [
          'Total',
          pkr(spent),
          pkr(prevSpent),
          _signed(spent - prevSpent),
        ],
      ),
    );
  }

  final top = _lines(expenses, fold: true)
    ..sort((a, b) => b.amount.compareTo(a.amount));
  blocks.add(
    TableBlock(
      title: 'Biggest expenses',
      columns: const [
        Col('Date'),
        Col('What', flex: 2),
        Col('Category'),
        Col('Amount', right: true),
      ],
      rows: [
        for (final l in top.take(5))
          [
            _day(l.date),
            l.note != null && l.count > 1 ? '${l.title} (${l.note})' : l.title,
            l.category,
            pkr(l.amount),
          ],
      ],
    ),
  );
  if (budget == null) {
    blocks.add(
      const TextBlock(
        'No budget was set for this month, so there is no budget line or saving.',
      ),
    );
  }
  return doc(blocks);
}

// ------------------------------------------------------ 2. expense statement

enum StatementSort { newestFirst, oldestFirst, biggestFirst }

/// Every expense between two days, optionally for some categories only.
ReportDoc buildExpenseStatement({
  required List<ExpenseWithCategory> all,
  required DateTime from,
  required DateTime to,
  required Set<int>? categoryIds,
  required bool includeNotes,
  required StatementSort sort,
  required bool groceryItems,
  required DateTime now,
  String? categoriesLabel,
}) {
  final a = dayOf(from), b = dayOf(to);
  final shown = [
    for (final e in all)
      if (!dayOf(e.expense.date).isBefore(a) &&
          !dayOf(e.expense.date).isAfter(b) &&
          (categoryIds == null || categoryIds.contains(e.category.id)))
        e,
  ];
  ReportDoc doc(List<ReportBlock> bl) => ReportDoc(
    title: 'Expense statement',
    subtitle: [_range(a, b), ?categoriesLabel].join('  |  '),
    fileName: 'Expense-statement-${_fileDay(a)}-to-${_fileDay(b)}.pdf',
    generatedOn: now,
    blocks: bl,
  );
  if (shown.isEmpty) {
    return doc([const TextBlock('No expenses match these choices.')]);
  }

  final total = shown.fold<int>(0, (s, e) => s + e.expense.amount);
  final days = b.difference(a).inDays + 1;
  final biggest = shown.reduce(
    (x, y) => x.expense.amount >= y.expense.amount ? x : y,
  );
  final months = {for (final e in shown) Month.fromDate(e.expense.date)};

  final lines = _lines(shown, fold: !groceryItems);
  switch (sort) {
    case StatementSort.newestFirst:
      lines.sort((x, y) => y.date.compareTo(x.date));
    case StatementSort.oldestFirst:
      lines.sort((x, y) => x.date.compareTo(y.date));
    case StatementSort.biggestFirst:
      lines.sort((x, y) => y.amount.compareTo(x.amount));
  }

  final blocks = <ReportBlock>[
    StatsBlock([
      Stat('Total', pkr(total)),
      Stat('Expenses', '${shown.length}'),
      Stat('Per day', pkr((total / days).round()), sub: _plural(days, 'day')),
      Stat('Largest', pkr(biggest.expense.amount), sub: biggest.expense.title),
    ]),
    _breakdown('By category', shown),
  ];
  if (months.length > 1) {
    final ordered = months.toList()..sort();
    final per = {for (final m in ordered) m: 0.0};
    for (final e in shown) {
      per[Month.fromDate(e.expense.date)] =
          per[Month.fromDate(e.expense.date)]! + e.expense.amount;
    }
    blocks.add(
      BarsBlock(
        title: 'By month',
        labels: [
          for (final m in ordered)
            '${monthName(m).substring(0, 3)} ${m.year % 100}',
        ],
        series: [
          Series('Spent', [for (final m in ordered) per[m]!]),
        ],
      ),
    );
  }
  blocks.add(
    TableBlock(
      title: 'All expenses',
      columns: [
        const Col('Date'),
        const Col('What', flex: 2),
        const Col('Category'),
        if (includeNotes) const Col('Note', flex: 2),
        const Col('Amount', right: true),
      ],
      rows: [
        for (final l in lines)
          [
            _day(l.date),
            l.title,
            l.category,
            if (includeNotes) l.note ?? '',
            pkr(l.amount),
          ],
      ],
      footer: ['Total', '', '', if (includeNotes) '', pkr(total)],
      caption: groceryItems ? null : 'Ticked grocery items are added up per day. The Groceries report lists them one by one.',
    ),
  );
  return doc(blocks);
}

// ------------------------------------------------------ 4. groceries

/// What the month's grocery list cost against what was planned.
ReportDoc buildGroceriesReport({
  required Month month,
  required List<GroceryLineView> lines,
  required List<GroceryLineView> previous,
  required bool compare,
  required DateTime now,
}) {
  ReportDoc doc(List<ReportBlock> b) => ReportDoc(
    title: 'Groceries report',
    subtitle: monthName(month, withYear: true),
    fileName: 'Groceries-report-${_fileMonth(month)}.pdf',
    generatedOn: now,
    blocks: b,
  );
  if (lines.isEmpty) {
    return doc([
      TextBlock(
        'There is no grocery list for ${monthName(month, withYear: true)}.',
      ),
    ]);
  }

  int spentOf(Iterable<GroceryLineView> l) =>
      l.where((x) => x.line.bought).fold(0, (a, x) => a + x.effectiveTotal);
  final bought = lines.where((l) => l.line.bought).toList();
  final planned = lines.fold<int>(0, (a, l) => a + l.estimatedTotal);
  final spent = spentOf(lines);
  final plannedOfBought = bought.fold<int>(0, (a, l) => a + l.estimatedTotal);
  final diff = spent - plannedOfBought;

  // Group by category, in list order.
  final groups = <int, List<GroceryLineView>>{};
  for (final l in lines) {
    groups.putIfAbsent(l.category.id, () => []).add(l);
  }

  final blocks = <ReportBlock>[
    StatsBlock([
      Stat(
        'Spent so far',
        pkr(spent),
        sub: '${bought.length} of ${lines.length} items bought',
      ),
      Stat('Planned', pkr(planned), sub: 'whole list at rate-list prices'),
      if (bought.isNotEmpty)
        Stat(
          'Bought vs plan',
          diff == 0 ? 'On plan' : pkr(diff.abs()),
          sub: diff == 0
              ? null
              : (diff > 0 ? 'over the estimate' : 'under the estimate'),
          tone: diff > 0
              ? StatTone.bad
              : (diff < 0 ? StatTone.good : StatTone.plain),
        ),
      Stat('Items', '${lines.length}'),
    ]),
  ];

  final spentByGroup = [
    for (final g in groups.values)
      (g.first.category.name, spentOf(g), g.first.category.sortOrder),
  ];
  final totalSpent = spentByGroup.fold<int>(0, (a, g) => a + g.$2);
  blocks.add(
    BreakdownBlock(
      title: 'Spent by group',
      rows: [
        for (final g in ([
          ...spentByGroup,
        ]..sort((x, y) => y.$2 - x.$2)).where((g) => g.$2 > 0))
          BreakdownRow(
            g.$1,
            pkr(g.$2),
            totalSpent == 0 ? 0 : g.$2 / totalSpent,
            colorIndex: g.$3,
          ),
      ],
    ),
  );
  blocks.add(
    BarsBlock(
      title: 'Planned and spent, by group',
      labels: [for (final g in groups.values) g.first.category.name],
      series: [
        Series('Planned', [
          for (final g in groups.values)
            g.fold<int>(0, (a, l) => a + l.estimatedTotal).toDouble(),
        ], colorIndex: 3),
        Series('Spent', [for (final g in groups.values) spentOf(g).toDouble()]),
      ],
    ),
  );

  if (compare && previous.isNotEmpty) {
    final before = <String, int>{};
    for (final l in previous.where((l) => l.line.bought)) {
      before[l.category.name] =
          (before[l.category.name] ?? 0) + l.effectiveTotal;
    }
    final now0 = {for (final g in spentByGroup) g.$1: g.$2};
    final names = {...now0.keys, ...before.keys}.toList()
      ..sort((a, b) => (now0[b] ?? 0).compareTo(now0[a] ?? 0));
    final prevTotal = before.values.fold<int>(0, (a, v) => a + v);
    blocks.add(
      TableBlock(
        title: 'Compared with ${monthName(month.previous, withYear: true)}',
        columns: const [
          Col('Group', flex: 2),
          Col('This month', right: true),
          Col('Last month', right: true),
          Col('Change', right: true),
        ],
        rows: [
          for (final n in names)
            [
              n,
              pkr(now0[n] ?? 0),
              pkr(before[n] ?? 0),
              _signed((now0[n] ?? 0) - (before[n] ?? 0)),
            ],
        ],
        footer: [
          'Total',
          pkr(totalSpent),
          pkr(prevTotal),
          _signed(totalSpent - prevTotal),
        ],
      ),
    );
  }

  // Items that cost clearly more than the rate they were planned at.
  final dearer = [
    for (final l in bought)
      if (l.actualUnitPrice != null &&
          l.line.estUnitPrice > 0 &&
          l.actualUnitPrice! > l.line.estUnitPrice * 1.05)
        l,
  ];
  if (dearer.isNotEmpty) {
    dearer.sort(
      (a, b) => (b.actualUnitPrice! / b.line.estUnitPrice).compareTo(
        a.actualUnitPrice! / a.line.estUnitPrice,
      ),
    );
    blocks.add(
      TableBlock(
        title: 'Paid more than the rate list',
        columns: const [
          Col('Item', flex: 2),
          Col('Rate', right: true),
          Col('Paid each', right: true),
          Col('More', right: true),
        ],
        rows: [
          for (final l in dearer)
            [
              l.item.name,
              pkr(l.line.estUnitPrice),
              pkr(l.actualUnitPrice!),
              _pct((l.actualUnitPrice! / l.line.estUnitPrice - 1) * 100),
            ],
        ],
        caption:
            'Rate and price are per ${dearer.first.line.unit.isEmpty ? 'unit' : 'the unit on the list'}.',
      ),
    );
  }

  for (final g in groups.values) {
    final sorted = [...g]..sort((a, b) => a.item.name.compareTo(b.item.name));
    blocks.add(
      TableBlock(
        title: g.first.category.name,
        columns: const [
          Col('Item', flex: 2),
          Col('Qty'),
          Col('Planned', right: true),
          Col('Paid', right: true),
          Col('Difference', right: true),
        ],
        rows: [
          for (final l in sorted)
            [
              l.item.name,
              _qty(l.line.qty, l.line.unit),
              pkr(l.estimatedTotal),
              l.line.bought ? pkr(l.effectiveTotal) : 'not yet',
              l.line.bought && l.line.actualPaid != null
                  ? _signed(l.line.actualPaid! - l.estimatedTotal)
                  : '',
            ],
        ],
        footer: [
          'Subtotal',
          '',
          pkr(g.fold<int>(0, (a, l) => a + l.estimatedTotal)),
          pkr(spentOf(g)),
          '',
        ],
      ),
    );
  }
  return doc(blocks);
}

String _qty(double q, String unit) {
  final n = q == q.roundToDouble() ? '${q.toInt()}' : '$q';
  return unit.isEmpty ? n : '$n $unit';
}

// ------------------------------------------------------ 6. budget and savings

/// Budget against spending for a run of months, oldest first in [months].
ReportDoc buildBudgetSavingsReport({
  required List<MonthSaving> months,
  required DateTime now,
}) {
  ReportDoc doc(List<ReportBlock> b, String sub, String file) => ReportDoc(
    title: 'Budget and savings',
    subtitle: sub,
    fileName: file,
    generatedOn: now,
    blocks: b,
  );
  if (months.isEmpty) {
    return doc(
      [
        const TextBlock(
          'No month has a budget yet. Set one on the Home screen to see savings here.',
        ),
      ],
      '',
      'Budget-and-savings.pdf',
    );
  }
  final first = months.first.month, last = months.last.month;
  final sub = first == last
      ? monthName(first, withYear: true)
      : '${monthName(first, withYear: true)} to ${monthName(last, withYear: true)}';
  final file =
      'Budget-and-savings-${_fileMonth(first)}-to-${_fileMonth(last)}.pdf';

  final finished = months.where((m) => !m.isCurrent).toList();
  final totalBudget = months.fold<int>(0, (a, m) => a + m.budget);
  final totalSpent = months.fold<int>(0, (a, m) => a + m.spent);
  final saved = finished.fold<int>(0, (a, m) => a + m.saved);
  MonthSaving? best, worst;
  for (final m in finished) {
    if (best == null || m.saved > best.saved) best = m;
    if (worst == null || m.saved < worst.saved) worst = m;
  }
  final over = finished.where((m) => m.over).length;

  String short(Month m) => '${monthName(m).substring(0, 3)} ${m.year % 100}';
  var run = 0;
  final cumulative = <(double, double)>[];
  for (var i = 0; i < finished.length; i++) {
    run += finished[i].saved;
    cumulative.add((i.toDouble(), run.toDouble()));
  }

  return doc(
    [
      StatsBlock([
        Stat(
          'Saved',
          saved >= 0 ? pkr(saved) : pkr(saved.abs()),
          sub: saved >= 0
              ? 'over ${_plural(finished.length, 'finished month')}'
              : 'overspent in total',
          tone: saved >= 0 ? StatTone.good : StatTone.bad,
        ),
        Stat('Budgeted', pkr(totalBudget)),
        Stat('Spent', pkr(totalSpent)),
        Stat(
          'Over budget',
          _plural(over, 'month'),
          tone: over > 0 ? StatTone.bad : StatTone.good,
        ),
        if (best != null)
          Stat('Best month', short(best.month), sub: _signed(best.saved)),
        if (worst != null && worst != best)
          Stat('Weakest month', short(worst.month), sub: _signed(worst.saved)),
      ]),
      BarsBlock(
        title: 'Spent against budget',
        labels: [for (final m in months) short(m.month)],
        series: [
          Series('Spent', [for (final m in months) m.spent.toDouble()]),
        ],
        marker: [for (final m in months) m.budget.toDouble()],
        markerName: 'Budget',
      ),
      if (cumulative.length > 1)
        LinesBlock(
          title: 'Saved so far, adding up month by month',
          series: [LineSeries('Total saved', cumulative)],
          xLabels: [
            (0, short(finished.first.month)),
            ((finished.length - 1).toDouble(), short(finished.last.month)),
          ],
        ),
      TableBlock(
        title: 'Month by month',
        columns: const [
          Col('Month', flex: 1.4),
          Col('Budget', right: true),
          Col('Spent', right: true),
          Col('Saved', right: true),
          Col('', right: true),
        ],
        rows: [
          for (final m in months)
            [
              monthName(m.month, withYear: true),
              pkr(m.budget),
              pkr(m.spent),
              _signed(m.saved),
              m.isCurrent ? 'so far' : (m.over ? 'over' : 'within'),
            ],
        ],
        footer: [
          'Total',
          pkr(totalBudget),
          pkr(totalSpent),
          _signed(totalBudget - totalSpent),
          '',
        ],
        caption: months.any((m) => m.isCurrent)
            ? 'The month still running is shown "so far" and is left out of the saved total.'
            : null,
      ),
    ],
    sub,
    file,
  );
}

// ------------------------------------------------------ 8. price history

/// One item's prices over time, oldest first.
class ItemPrices {
  const ItemPrices({
    required this.name,
    required this.unit,
    required this.points,
    this.current,
  });
  final String name;
  final String unit;
  final List<(DateTime, int)> points;

  /// The rate list's price today, if set.
  final int? current;
}

/// How the prices of chosen items moved between two days.
ReportDoc buildPriceHistoryReport({
  required List<ItemPrices> items,
  required DateTime from,
  required DateTime to,
  required DateTime now,
}) {
  final a = dayOf(from), b = dayOf(to);
  ReportDoc doc(List<ReportBlock> bl) => ReportDoc(
    title: 'Item price history',
    subtitle: _range(a, b),
    fileName: 'Price-history-${_fileDay(a)}-to-${_fileDay(b)}.pdf',
    generatedOn: now,
    blocks: bl,
  );

  final rows = <_PriceRow>[];
  for (final it in items) {
    final pts = [...it.points]..sort((x, y) => x.$1.compareTo(y.$1));
    if (pts.isEmpty && it.current == null) continue;
    // The price in force on the first day: the last change on or before it,
    // else the first one after it.
    final before = pts.where((p) => !dayOf(p.$1).isAfter(a)).toList();
    final inside = pts
        .where((p) => dayOf(p.$1).isAfter(a) && !dayOf(p.$1).isAfter(b))
        .toList();
    final start = before.isNotEmpty
        ? before.last.$2
        : (inside.isNotEmpty ? inside.first.$2 : it.current!);
    final end = inside.isNotEmpty
        ? inside.last.$2
        : (before.isNotEmpty ? before.last.$2 : start);
    if (before.isEmpty && inside.isEmpty && pts.isNotEmpty) {
      continue; // only later prices
    }
    final all = [start, ...inside.map((p) => p.$2)];
    rows.add(
      _PriceRow(
        item: it,
        start: start,
        end: end,
        low: all.reduce((x, y) => x < y ? x : y),
        high: all.reduce((x, y) => x > y ? x : y),
        changes: inside.length,
        inside: inside,
      ),
    );
  }
  if (rows.isEmpty) {
    return doc([
      const TextBlock(
        'No prices were recorded for these items in this period.',
      ),
    ]);
  }

  final dearer = rows.where((r) => r.end > r.start).length;
  final cheaper = rows.where((r) => r.end < r.start).length;
  final biggest = ([...rows]..sort((x, y) => y.pct.compareTo(x.pct))).first;

  // Chart the items that moved most (up to eight, to keep it readable).
  final plotted = ([
    ...rows,
  ]..sort((x, y) => y.pct.abs().compareTo(x.pct.abs()))).take(8).toList();
  final span = b.difference(a).inDays.clamp(1, 100000).toDouble();
  double xOf(DateTime d) =>
      dayOf(d).difference(a).inDays.clamp(0, span.toInt()).toDouble();
  final series = <LineSeries>[
    for (var i = 0; i < plotted.length; i++)
      LineSeries(
        plotted[i].item.unit.isEmpty
            ? plotted[i].item.name
            : '${plotted[i].item.name} (per ${plotted[i].item.unit})',
        [
          (0, plotted[i].start.toDouble()),
          for (final p in plotted[i].inside) (xOf(p.$1), p.$2.toDouble()),
          (span, plotted[i].end.toDouble()),
        ],
        colorIndex: i,
      ),
  ];

  return doc([
    StatsBlock([
      Stat('Items', '${rows.length}'),
      Stat(
        'Dearer',
        '$dearer',
        tone: dearer > 0 ? StatTone.bad : StatTone.plain,
      ),
      Stat(
        'Cheaper',
        '$cheaper',
        tone: cheaper > 0 ? StatTone.good : StatTone.plain,
      ),
      if (biggest.pct != 0)
        Stat(
          'Biggest rise',
          _pct(biggest.pct),
          sub: biggest.item.name,
          tone: StatTone.bad,
        ),
    ]),
    LinesBlock(
      title: 'Price over time',
      series: series,
      xLabels: [
        (0, _day(a)),
        (span / 2, _day(a.add(Duration(days: (span / 2).round())))),
        (span, _day(b)),
      ],
      caption: rows.length > plotted.length
          ? 'The ${plotted.length} items that moved most are drawn; all items are in the table.'
          : null,
    ),
    TableBlock(
      title: 'Prices',
      columns: const [
        Col('Item', flex: 2),
        Col('Unit'),
        Col('At start', right: true),
        Col('Now', right: true),
        Col('Change', right: true),
        Col('Lowest', right: true),
        Col('Highest', right: true),
      ],
      rows: [
        for (final r in ([...rows]..sort((x, y) => y.pct.compareTo(x.pct))))
          [
            r.item.name,
            r.item.unit.isEmpty ? '-' : r.item.unit,
            pkr(r.start),
            pkr(r.end),
            r.start == r.end
                ? 'no change'
                : '${_signed(r.end - r.start)} (${_pct(r.pct)})',
            pkr(r.low),
            pkr(r.high),
          ],
      ],
      caption: 'Prices are per unit, in the unit shown.',
    ),
  ]);
}

class _PriceRow {
  const _PriceRow({
    required this.item,
    required this.start,
    required this.end,
    required this.low,
    required this.high,
    required this.changes,
    required this.inside,
  });
  final ItemPrices item;
  final int start, end, low, high, changes;
  final List<(DateTime, int)> inside;
  double get pct => start == 0 ? 0 : (end - start) / start * 100;
}
