// Renders PNG screenshots of key screens with the real fonts, on sample data
// in an in-memory database (nothing touches the real database file).
// Run: flutter test tool_shots/shots_test.dart --update-goldens
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_app/app/router.dart';
import 'package:home_app/data/db/month.dart';
import 'package:home_app/data/export/shopping_pdf.dart';
import 'package:home_app/data/reports/report_builders.dart' show StatementSort;
import 'package:home_app/data/reports/report_pdf.dart';
import 'package:home_app/state/report_service.dart';
import 'package:home_app/data/starter_catalogue.dart';
import 'package:home_app/main.dart';
import 'package:home_app/state/db_providers.dart';
import 'package:home_app/state/lock_service.dart';
import 'package:home_app/state/providers.dart';
import 'package:material_ui/material_ui.dart';

import '../test/helpers/harness.dart';

Future<void> shot(
  WidgetTester t,
  String name,
  Size size,
  String route, {
  ThemeMode mode = ThemeMode.light,
  bool seeded = true,
  bool starter = false,
  Map<String, String> settings = const {},
  Future<void> Function(WidgetTester)? after,
  Future<void> Function(Harness)? prepare,
  bool settle = true,
}) async {
  debugDisableShadows = false; // the test binding turns shadows off
  addTearDown(() => debugDisableShadows = true);
  final h = await harness(t);
  if (seeded) await h.seed();
  if (starter) await h.run(() => applyStarterCatalogue(h.db));
  if (prepare != null) await prepare(h);
  t.view.physicalSize = size * 2;
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  final key = GlobalKey();
  await t.pumpWidget(
    RepaintBoundary(
      key: key,
      child: ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(h.db),
          nowProvider.overrideWithValue(testNow),
          initialSettingsProvider.overrideWithValue(settings),
          themeModeProvider.overrideWith(() => _Fixed(mode)),
        ],
        child: const HomeApp(),
      ),
    ),
  );
  ProviderScope.containerOf(t.element(find.byType(MaterialApp)))
      .read(routerProvider)
      .go(route);
  await t.pumpAndSettle(const Duration(milliseconds: 100));
  if (after != null) {
    await after(t);
    if (settle) await t.pumpAndSettle(const Duration(milliseconds: 100));
  }
  await expectLater(find.byKey(key), matchesGoldenFile('out/$name.png'));
}

class _Fixed extends ThemeModeNotifier {
  _Fixed(this.m);
  final ThemeMode m;
  @override
  ThemeMode build() => m;
}

/// Finds a package's folder through the pub resolution file, so this works
/// on any machine and with any shell.
String packageDir(String name) {
  final config = jsonDecode(
    File('.dart_tool/package_config.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final pkg = (config['packages'] as List)
      .cast<Map<String, dynamic>>()
      .firstWhere((p) => p['name'] == name);
  final root = Uri.parse(pkg['rootUri'] as String);
  return Directory.current.uri
      .resolve('.dart_tool/')
      .resolveUri(root)
      .toFilePath();
}

void main() {
  chartShots();
  shoppingShots();
  backupShots();
  reportShots();
  setUpAll(() async {
    final loader = FontLoader('Manrope')
      ..addFont(
        Future.value(
          File('assets/fonts/Manrope.ttf')
              .readAsBytesSync()
              .buffer
              .asByteData(),
        ),
      );
    await loader.load();
    final lucide = FontLoader('packages/lucide_icons_flutter/Lucide')
      ..addFont(
        Future.value(
          File('${packageDir('lucide_icons_flutter')}/assets/lucide.ttf')
              .readAsBytesSync()
              .buffer
              .asByteData(),
        ),
      );
    await lucide.load();
  });

  const phone = Size(390, 844);
  const tall = Size(390, 1100);
  Future<void> moreMonths(Harness h) async {
    await h.run(() async {
      await h.budgets.setFor(const Month(2026, 9), 150000);
      final cat = await h.categoryId('Rent');
      for (final (m, amt) in [(9, 132000), (10, 158500), (11, 121000)]) {
        await h.expenses.add(
          title: 'Month total $m',
          categoryId: cat,
          amount: amt,
          date: DateTime(2026, m, 5),
        );
      }
    });
  }

  for (final dark in [false, true]) {
    testWidgets(
      'phone savings ${dark ? "dark" : "light"}',
      (t) => shot(
        t,
        'phone_savings${dark ? "_dark" : ""}',
        tall,
        '/more/savings',
        mode: dark ? ThemeMode.dark : ThemeMode.light,
        prepare: moreMonths,
      ),
    );
  }
  testWidgets(
    'phone spending all time',
    (t) => shot(
      t,
      'phone_spending_all',
      tall,
      '/expenses',
      prepare: moreMonths,
      after: (t) async {
        await t.tap(find.text('All time'));
        await t.pumpAndSettle();
        await t.pump(const Duration(seconds: 2));
      },
    ),
  );
  for (final glass in [true, false]) {
    testWidgets(
      'phone dialog glass ${glass ? "on" : "off"}',
      (t) => shot(
        t,
        'phone_dialog_glass_${glass ? "on" : "off"}',
        phone,
        '/groceries/rates',
        mode: ThemeMode.dark,
        settings: {if (!glass) 'glass': 'off'},
        after: (t) async {
          await t.tap(find.text('Rs 180 / kg'));
          await t.pumpAndSettle();
        },
      ),
    );
  }
  testWidgets('phone home', (t) => shot(t, 'phone_home', tall, '/home'));
  testWidgets('phone home full', (t) => shot(t, 'phone_home_full', const Size(390, 1900), '/home'));
  testWidgets(
    'phone home dark',
    (t) => shot(t, 'phone_home_dark', tall, '/home', mode: ThemeMode.dark),
  );
  testWidgets(
    'phone home empty',
    (t) => shot(t, 'phone_home_empty', tall, '/home', seeded: false),
  );
  testWidgets(
    'phone spending',
    (t) => shot(t, 'phone_spending', phone, '/expenses'),
  );
  testWidgets('phone bills', (t) => shot(t, 'phone_bills', phone, '/bills'));
  testWidgets(
    'phone groceries',
    (t) => shot(t, 'phone_groceries', phone, '/groceries'),
  );
  testWidgets('phone add', (t) => shot(t, 'phone_add', phone, '/add'));
  testWidgets('phone more', (t) => shot(t, 'phone_more', phone, '/more'));
  testWidgets(
    'phone rates',
    (t) => shot(
      t,
      'phone_rates',
      const Size(390, 1500),
      '/groceries/rates',
      starter: true,
    ),
  );
  testWidgets(
    'desktop rates',
    (t) => shot(
      t,
      'desktop_rates',
      const Size(1280, 900),
      '/groceries/rates',
      starter: true,
    ),
  );
  testWidgets(
    'desktop home dark',
    (t) => shot(
      t,
      'desktop_home_dark',
      const Size(1280, 800),
      '/home',
      mode: ThemeMode.dark,
    ),
  );
  testWidgets(
    'desktop home',
    (t) => shot(t, 'desktop_home', const Size(1280, 800), '/home'),
  );

  // The lock screen, typed halfway, with the tile leaning towards the pointer.
  for (final (name, size) in [
    ('phone', phone),
    ('desktop', const Size(1280, 800)),
  ]) {
    for (final dark in [false, true]) {
      testWidgets(
        '$name lock ${dark ? "dark" : "light"}',
        (t) => shot(
          t,
          '${name}_lock${dark ? "_dark" : ""}',
          size,
          '/home',
          mode: dark ? ThemeMode.dark : ThemeMode.light,
          settle: false,
          after: (t) async {
            final c = ProviderScope.containerOf(
              t.element(find.byType(MaterialApp)),
            );
            c.read(lockProvider.notifier)
              ..enable(pin: '1234', recovery: 'blue elephant')
              ..lockNow();
            await t.pump(const Duration(milliseconds: 50));
            await t.pump(const Duration(milliseconds: 900));
            await t.tap(find.text('4'));
            await t.tap(find.text('7'));
            await t.pump(const Duration(milliseconds: 100));
            final g = await t.startGesture(
              Offset(size.width * 0.78, size.height * 0.2),
            );
            await g.moveBy(const Offset(1, 1));
            await t.pump(const Duration(milliseconds: 1500));
          },
        ),
      );
    }
  }

  testWidgets(
    'phone bills empty dark',
    (t) => shot(
      t,
      'phone_bills_empty_dark',
      phone,
      '/bills',
      mode: ThemeMode.dark,
      seeded: false,
    ),
  );
  testWidgets(
    'desktop spending dark',
    (t) => shot(
      t,
      'desktop_spending_dark',
      const Size(1280, 800),
      '/expenses',
      mode: ThemeMode.dark,
    ),
  );
}

/// A fuller month for judging the home chart: ordinary days plus rent.
Future<void> _busyMonth(Harness h) => h.run(() async {
  final food = await h.categoryId('Groceries');
  final transport = await h.categoryId('Transport');
  final dining = await h.categoryId('Dining');
  const amounts = [
    0,
    2400,
    1800,
    0,
    5200,
    900,
    0,
    3100,
    2200,
    650,
    0,
    4100,
    1500,
    0,
    2800,
    7400,
    0,
    950,
    3300,
  ];
  for (var d = 2; d <= 19; d++) {
    final a = amounts[d - 1];
    if (a == 0) continue;
    await h.expenses.add(
      title: 'Day $d',
      categoryId: d.isEven ? food : (d % 3 == 0 ? dining : transport),
      amount: a,
      date: DateTime(2026, 12, d),
    );
  }
});

void chartShots() {
  testWidgets(
    'chart busy month',
    (t) => shot(
      t,
      'chart_busy',
      const Size(390, 640),
      '/home',
      prepare: _busyMonth,
    ),
  );
  testWidgets(
    'chart busy month dark',
    (t) => shot(
      t,
      'chart_busy_dark',
      const Size(390, 640),
      '/home',
      prepare: _busyMonth,
      mode: ThemeMode.dark,
    ),
  );
}

void shoppingShots() {
  testWidgets('phone shopping list', (t) async {
    await shot(
      t,
      'phone_shopping',
      const Size(390, 760),
      '/groceries/shopping',
      after: (t) async {
        await t.tap(find.byType(Switch));
      },
    );
  });
  testWidgets('shopping pdf sample', (t) async {
    final bytes = await t.runAsync(
      () => buildShoppingPdf(
        ShoppingDoc(
          title: 'Groceries',
          subtitle: 'December 2026',
          sections: [
            for (final g in {
              'Vegetables': [
                'Onion|5 kg',
                'Potato|10 kg',
                'Tomato|4 kg',
                'Garlic|1 kg',
                'Ginger|500 g',
                'Green chilli|500 g',
                'Lemon|12',
              ],
              'Dairy & Eggs': [
                'Milk|30 L',
                'Eggs|4 dozen',
                'Yogurt|8 kg',
                'Butter|2',
              ],
              'Staples': [
                'Rice|10 kg',
                'Flour|20 kg',
                'Sugar|5 kg',
                'Cooking oil|10 L',
                'Lentils (daal)|4 kg',
              ],
              'Meat': ['Chicken|8 kg', 'Beef|4 kg'],
              'Cleaning': [
                'Dishwash liquid|2',
                'Detergent|3 kg',
                'Tissue rolls|12',
              ],
            }.entries)
              ShoppingSection(g.key, [
                for (final e in g.value)
                  ShoppingEntry(
                    e.split('|')[0],
                    e.split('|')[1],
                    bought: e.startsWith('Rice'),
                  ),
              ]),
          ],
        ),
      ),
    );
    File('tool_shots/out/shopping_sample.pdf').writeAsBytesSync(bytes!);
  });
}

void backupShots() {
  testWidgets('phone more backups', (t) async {
    await shot(
      t,
      'phone_more_backups',
      const Size(390, 1500),
      '/more',
      mode: ThemeMode.dark,
    );
  });
}

/// A few months of history so the reports have something to compare.
Future<void> _reportData(Harness h) => h.run(() async {
  await h.budgets.setFor(const Month(2026, 9), 150000);
  final rent = await h.categoryId('Rent');
  final food = await h.categoryId('Groceries');
  final util = await h.categoryId('Utilities');
  final dine = await h.categoryId('Dining');
  for (final (m, r, f, u, d) in [
    (9, 60000, 21000, 9800, 4200),
    (10, 60000, 26500, 12500, 7600),
    (11, 65000, 24000, 8100, 3900),
  ]) {
    for (final (title, cat, amt, day) in [
      ('Rent', rent, r, 1),
      ('Imtiaz Super Market', food, f, 8),
      ('Electricity bill', util, u, 14),
      ('Dinner out', dine, d, 20),
    ]) {
      await h.expenses.add(
        title: title,
        categoryId: cat,
        amount: amt,
        date: DateTime(2026, m, day),
      );
    }
  }
  final items = await h.grocery.watchRateList().first;
  final onion = items.firstWhere((r) => r.item.name == 'Onion').item;
  final potato = items.firstWhere((r) => r.item.name == 'Potato').item;
  await h.grocery.setRate(onion.id, price: 150, on: DateTime(2026, 9, 5));
  await h.grocery.setRate(onion.id, price: 165, on: DateTime(2026, 10, 12));
  await h.grocery.setRate(onion.id, price: 180, on: DateTime(2026, 12, 1));
  await h.grocery.setRate(potato.id, price: 130, on: DateTime(2026, 8, 20));
  await h.grocery.setRate(potato.id, price: 150, on: DateTime(2026, 10, 1));
  await h.grocery.setRate(potato.id, price: 140, on: DateTime(2026, 11, 20));
});

Future<void> _letItFinish(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 150)),
    );
    await t.pump(const Duration(milliseconds: 100));
  }
}

void reportShots() {
  for (final kind in [
    'monthly',
    'statement',
    'groceries',
    'budget',
    'prices',
  ]) {
    testWidgets('report $kind', (t) async {
      await shot(
        t,
        'report_$kind',
        const Size(390, 2600),
        '/more/reports/$kind',
        prepare: _reportData,
        after: (t) async {
          await _letItFinish(t);
          await t.tap(find.text('Generate report'));
          await _letItFinish(t);
        },
      );
    });
  }
  testWidgets('report setup and list', (t) async {
    await shot(t, 'report_list', const Size(390, 760), '/more/reports');
  });
  testWidgets('report setup statement', (t) async {
    await shot(
      t,
      'report_setup',
      const Size(390, 1100),
      '/more/reports/statement',
      prepare: _reportData,
    );
  });
  testWidgets('report pdf samples', (t) async {
    final h = await harness(t);
    await h.seed();
    await _reportData(h);
    final c = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(h.db),
        nowProvider.overrideWithValue(testNow),
      ],
    );
    addTearDown(c.dispose);
    final svc = c.read(reportServiceProvider);
    final font = ByteData.sublistView(
      File('assets/fonts/Manrope.ttf').readAsBytesSync(),
    );
    final docs = await t.runAsync(() async {
      final items = await h.grocery.watchRateList().first;
      return [
        await svc.monthlySummary(const Month(2026, 12), compare: true),
        await svc.expenseStatement(
          from: DateTime(2026, 9, 1),
          to: DateTime(2026, 12, 19),
          categoryIds: null,
          includeNotes: true,
          sort: StatementSort.newestFirst,
          groceryItems: false,
        ),
        await svc.groceries(const Month(2026, 12), compare: true),
        await svc.budgetSavings(const Month(2026, 9), const Month(2026, 12)),
        await svc.priceHistory(
          itemIds: {for (final r in items) r.item.id},
          from: DateTime(2026, 7, 1),
          to: DateTime(2026, 12, 19),
        ),
      ];
    });
    for (final d in docs!) {
      final bytes = await t.runAsync(
        () => buildReportPdf(d, fallbackFont: font),
      );
      File('tool_shots/out/${d.fileName}').writeAsBytesSync(bytes!);
    }
  });
}
