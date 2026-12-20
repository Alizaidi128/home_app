import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart' show Icon;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_app/core/format.dart';
import 'package:home_app/data/db/month.dart';
import 'package:home_app/data/export/pdf_delivery.dart';
import 'package:home_app/data/reports/chart_math.dart';
import 'package:home_app/data/reports/report_builders.dart' show StatementSort;
import 'package:home_app/data/reports/report_doc.dart';
import 'package:home_app/data/reports/report_pdf.dart';
import 'package:home_app/state/db_providers.dart';
import 'package:home_app/state/providers.dart';
import 'package:home_app/state/report_service.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'helpers/harness.dart';

class _FakeDelivery implements PdfDelivery {
  final names = <String>[];
  final files = <Uint8List>[];
  @override
  Future<String> deliver(Uint8List bytes, String fileName) async {
    names.add(fileName);
    files.add(bytes);
    return 'Saved for test';
  }
}

T? _block<T extends ReportBlock>(ReportDoc d, [bool Function(T)? where]) {
  for (final b in d.blocks) {
    if (b is T && (where == null || where(b))) return b;
  }
  return null;
}

Future<ReportService> _service(Harness h) async {
  final c = ProviderContainer(
    overrides: [
      databaseProvider.overrideWithValue(h.db),
      nowProvider.overrideWithValue(testNow),
    ],
  );
  addTearDown(c.dispose);
  return c.read(reportServiceProvider);
}

/// The report reads the database and builds the PDF in real time; alternate
/// real waits with pumps so each step of the chain continues.
Future<void> _letItFinish(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 150)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  group('Chart maths', () {
    test('axis tops are round numbers', () {
      expect(niceAxis(81030).top, 100000);
      expect(niceAxis(7).top, 8);
      expect(niceAxis(0).top, 1);
      expect(niceAxis(180000).step, 50000);
    });

    test('money is shortened in lakh and crore', () {
      expect(compactMoney(800), '800');
      expect(compactMoney(12000), '12k');
      expect(compactMoney(150000), '1.5L');
      expect(compactMoney(25000000), '2.5Cr');
      expect(compactMoney(-5000), '-5k');
    });
  });

  group('Report data', () {
    testWidgets('monthly summary: figures, comparison and biggest expenses', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      final svc = await _service(h);
      final doc = await h.run(
        () => svc.monthlySummary(const Month(2026, 12), compare: true),
      );

      expect(doc.title, 'Monthly summary');
      expect(doc.subtitle, 'December 2026');
      expect(doc.fileName, 'Monthly-summary-2026-12.pdf');
      final stats = _block<StatsBlock>(doc)!.stats;
      expect(stats.first.value, pkr(81030));
      expect(stats.first.sub, contains('more than November'));
      expect(
        stats.any((s) => s.label == 'Budget' && s.value == pkr(180000)),
        isTrue,
      );
      expect(
        stats.any((s) => s.label == 'Left so far' && s.value == pkr(98970)),
        isTrue,
      );
      final days = _block<BarsBlock>(doc)!;
      expect(days.series.single.values.length, 31);
      expect(days.series.single.values[18], 6850 + 780); // 19 Dec
      final cats = _block<BreakdownBlock>(doc)!.rows;
      expect(cats.first.label, 'Rent');
      expect(cats.fold<double>(0, (a, r) => a + r.share), closeTo(1, 1e-9));
      final top = _block<TableBlock>(
        doc,
        (t) => t.title == 'Biggest expenses',
      )!;
      expect(top.rows.first[1], 'Monthly rent');
      expect(top.rows.length, 4);
    });

    testWidgets('monthly summary of an empty month says so', (tester) async {
      final h = await harness(tester);
      final svc = await _service(h);
      final doc = await h.run(
        () => svc.monthlySummary(const Month(2026, 3), compare: true),
      );
      expect(_block<TextBlock>(doc)!.text, contains('No expenses'));
      expect(doc.blocks.length, 1);
    });

    testWidgets('statement: range, category filter, order and total', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      final svc = await _service(h);
      final rent = await h.categoryId('Rent');
      final all = await h.run(
        () => svc.expenseStatement(
          from: DateTime(2026, 11, 1),
          to: DateTime(2026, 12, 31),
          categoryIds: null,
          includeNotes: true,
          sort: StatementSort.oldestFirst,
          groceryItems: false,
        ),
      );
      final table = _block<TableBlock>(all, (t) => t.title == 'All expenses')!;
      expect(table.rows.length, 5);
      expect(table.rows.first[1], 'Old November lunch');
      expect(table.footer!.last, pkr(81030 + 999));
      // Two months, so there is a by-month chart.
      expect(_block<BarsBlock>(all)!.labels.length, 2);

      final only = await h.run(
        () => svc.expenseStatement(
          from: DateTime(2026, 12, 1),
          to: DateTime(2026, 12, 19),
          categoryIds: {rent},
          includeNotes: false,
          sort: StatementSort.biggestFirst,
          groceryItems: false,
          categoriesLabel: 'Rent',
        ),
      );
      final t2 = _block<TableBlock>(only, (t) => t.title == 'All expenses')!;
      expect(t2.rows, hasLength(1));
      expect(t2.columns.any((c) => c.label == 'Note'), isFalse);
      expect(only.subtitle, contains('Rent'));
      expect(_block<BarsBlock>(only), isNull);

      final none = await h.run(
        () => svc.expenseStatement(
          from: DateTime(2025, 1, 1),
          to: DateTime(2025, 1, 31),
          categoryIds: null,
          includeNotes: true,
          sort: StatementSort.newestFirst,
          groceryItems: false,
        ),
      );
      expect(_block<TextBlock>(none)!.text, contains('No expenses match'));
    });

    testWidgets('groceries: planned vs paid, dearer items, subtotals', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      final svc = await _service(h);
      final doc = await h.run(
        () => svc.groceries(const Month(2026, 12), compare: true),
      );

      final stats = _block<StatsBlock>(doc)!.stats;
      expect(stats.first.value, pkr(1380));
      expect(stats.first.sub, '2 of 3 items bought');
      expect(stats[1].value, pkr(1810));
      final dearer = _block<TableBlock>(
        doc,
        (t) => t.title == 'Paid more than the rate list',
      )!;
      expect(dearer.rows.single.first, 'Onion');
      final veg = _block<TableBlock>(doc, (t) => t.title == 'Vegetables')!;
      expect(veg.footer, ['Subtotal', '', pkr(810), pkr(380), '']);
      expect(
        _block<TableBlock>(
          doc,
          (t) => (t.title ?? '').startsWith('Compared'),
        )!.rows,
        isNotEmpty,
      );

      final none = await h.run(
        () => svc.groceries(const Month(2026, 6), compare: false),
      );
      expect(_block<TextBlock>(none)!.text, contains('no grocery list'));
    });

    testWidgets('budget and savings over the months with a budget', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.run(() => h.budgets.setFor(const Month(2026, 10), 100000));
      final svc = await _service(h);
      final doc = await h.run(
        () => svc.budgetSavings(const Month(2026, 10), const Month(2026, 12)),
      );
      final bars = _block<BarsBlock>(doc)!;
      expect(bars.labels, ['Oct 26', 'Nov 26', 'Dec 26']);
      expect(bars.marker, [100000, 100000, 180000]);
      final table = _block<TableBlock>(
        doc,
        (t) => t.title == 'Month by month',
      )!;
      expect(table.rows.last.last, 'so far');
      // October and November are finished: saved 100,000 + (100,000 - 999).
      final stats = _block<StatsBlock>(doc)!.stats;
      expect(stats.first.value, pkr(100000 + 100000 - 999));
      expect(_block<LinesBlock>(doc), isNotNull);

      final empty = await harness(tester)
          .then((x) => _service(x))
          .then(
            (s) => h.run(
              () => s.budgetSavings(const Month(2020, 1), const Month(2020, 2)),
            ),
          );
      expect(_block<TextBlock>(empty)!.text, contains('No month has a budget'));
    });

    testWidgets('price history: change, low, high and the chart', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      final items = await h.run(() => h.grocery.watchRateList().first);
      final potato = items.firstWhere((r) => r.item.name == 'Potato').item;
      final onion = items.firstWhere((r) => r.item.name == 'Onion').item;
      await h.run(
        () => h.grocery.setRate(
          potato.id,
          price: 195,
          on: DateTime(2026, 12, 10),
        ),
      );
      final svc = await _service(h);
      final doc = await h.run(
        () => svc.priceHistory(
          itemIds: {potato.id, onion.id},
          from: DateTime(2026, 1, 1),
          to: DateTime(2026, 12, 19),
        ),
      );
      final table = _block<TableBlock>(doc, (t) => t.title == 'Prices')!;
      // Biggest rise first: Potato 150 -> 195 (+30%).
      expect(table.rows.first.first, 'Potato');
      expect(table.rows.first[2], pkr(150));
      expect(table.rows.first[3], pkr(195));
      expect(table.rows.first[4], contains('+30.0%'));
      expect(table.rows.last[4], 'no change');
      final lines = _block<LinesBlock>(doc)!;
      expect(lines.series.length, 2);
      expect(lines.series.first.points.first.$1, 0);
      final stats = _block<StatsBlock>(doc)!.stats;
      expect(stats.firstWhere((s) => s.label == 'Dearer').value, '1');

      final none = await h.run(
        () => svc.priceHistory(
          itemIds: {potato.id},
          from: DateTime(2020, 1, 1),
          to: DateTime(2020, 2, 1),
        ),
      );
      expect(_block<TextBlock>(none), isNotNull);
    });
  });

  group('PDF', () {
    test('every kind of block draws into a real PDF', () async {
      final doc = ReportDoc(
        title: 'Everything',
        subtitle: 'December 2026',
        fileName: 'x.pdf',
        generatedOn: DateTime(2026, 12, 19),
        blocks: [
          const StatsBlock([
            Stat(
              'Spent',
              'Rs 81,030',
              sub: 'Rs 1,000 more',
              tone: StatTone.bad,
            ),
            Stat('Saved', 'Rs 5', tone: StatTone.good),
          ]),
          BarsBlock(
            title: 'Bars',
            labels: ['1', '2', '3'],
            series: const [
              Series('A', [10, 20, 0]),
              Series('B', [5, 0, 30], colorIndex: 1),
            ],
            marker: const [15, 15, 15],
            markerName: 'Budget',
          ),
          const LinesBlock(
            title: 'Lines',
            series: [
              LineSeries('P', [(0, 100), (5, 120), (10, 120)]),
              LineSeries('Q', [(0, 50), (10, 40)], colorIndex: 1),
            ],
            xLabels: [(0, 'Start'), (10, 'End')],
          ),
          const BreakdownBlock(
            title: 'Breakdown',
            rows: [
              BreakdownRow('Rent', 'Rs 65,000', 0.8),
              BreakdownRow('Food', 'Rs 1', 0.0),
            ],
          ),
          const TableBlock(
            title: 'Table',
            columns: [Col('A', flex: 2), Col('B', right: true)],
            rows: [
              ['x', '1'],
            ],
            footer: ['Total', '1'],
            caption: 'note',
          ),
          const TextBlock('Some words'),
        ],
      );
      final bytes = await buildReportPdf(doc);
      expect(utf8.decode(bytes.sublist(0, 5)), '%PDF-');
      expect(bytes.length, greaterThan(3000));
    });

    test('a very long statement runs onto more pages', () async {
      final doc = ReportDoc(
        title: 'Long',
        subtitle: '',
        fileName: 'l.pdf',
        blocks: [
          TableBlock(
            title: 'Rows',
            columns: const [Col('A'), Col('B', right: true)],
            rows: [
              for (var i = 0; i < 200; i++) ['Row $i', '$i'],
            ],
          ),
        ],
      );
      final text = latin1.decode(await buildReportPdf(doc));
      expect(
        RegExp(r'/Type\s*/Page\b').allMatches(text).length,
        greaterThan(2),
      );
    });
  });

  group('Reports screens', () {
    Future<void> tapText(Harness h, String t) async {
      await h.tapText(t);
    }

    testWidgets('open from More, make the monthly summary, save it as PDF', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      final fake = _FakeDelivery();
      await h.open(
        '/more',
        size: phoneTall,
        overrides: [pdfDeliveryProvider.overrideWithValue(fake)],
      );
      await tapText(h, 'Reports');
      expect(find.text('Monthly summary'), findsOneWidget);
      expect(find.text('Expense statement'), findsOneWidget);
      expect(find.text('Groceries report'), findsOneWidget);
      expect(find.text('Budget and savings'), findsOneWidget);
      expect(find.text('Item price history'), findsOneWidget);

      await tapText(h, 'Monthly summary');
      expect(find.text('Generate report'), findsOneWidget);
      await tapText(h, 'Generate report');
      await _letItFinish(tester);
      await h.settle();

      expect(find.text('Spending by day'), findsOneWidget);
      expect(find.text('Where it went'), findsOneWidget);
      expect(find.text('Biggest expenses'), findsOneWidget);
      expect(find.text(pkr(81030)), findsWidgets);

      await tester.tap(
        find
            .byWidgetPredicate(
              (w) => w is Icon && w.icon == LucideIcons.fileDown,
            )
            .first,
      );
      await _letItFinish(tester);
      await h.settle();
      expect(fake.names, ['Monthly-summary-2026-12.pdf']);
      expect(utf8.decode(fake.files.single.sublist(0, 5)), '%PDF-');
    });

    for (final kind in ['statement', 'groceries', 'budget', 'prices']) {
      testWidgets('$kind: opens its choices and previews', (tester) async {
        final h = await harness(tester);
        await h.seed();
        await h.open('/more/reports/$kind', size: phoneTall);
        await _letItFinish(tester); // the budget page loads its months
        expect(find.text('Generate report'), findsOneWidget);
        await tapText(h, 'Generate report');
        await _letItFinish(tester);
        await h.settle();
        expect(
          find.byWidgetPredicate(
            (w) => w is Icon && w.icon == LucideIcons.fileDown,
          ),
          findsWidgets,
        );
      });
    }

    testWidgets('a lost preview says so instead of crashing', (tester) async {
      final h = await harness(tester);
      await h.open('/more/reports/view');
      expect(find.text('This report is gone'), findsOneWidget);
    });
  });
}
