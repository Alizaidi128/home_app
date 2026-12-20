import 'dart:ui' show Size;

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/widgets.dart' show SizedBox;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp, TextField;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:home_app/app/router.dart';
import 'package:home_app/data/db/database.dart';
import 'package:home_app/data/db/month.dart';
import 'package:home_app/data/db/tables.dart';
import 'package:home_app/data/repositories/bill_repository.dart';
import 'package:home_app/data/repositories/budget_repository.dart';
import 'package:home_app/data/repositories/category_repository.dart';
import 'package:home_app/data/repositories/expense_repository.dart';
import 'package:home_app/data/repositories/grocery_repository.dart';
import 'package:home_app/main.dart';
import 'package:home_app/state/db_providers.dart';
import 'package:home_app/state/providers.dart';

/// "Today" in every screen test: Saturday 19 December 2026, 10:00.
final testNow = DateTime(2026, 12, 19, 10);

const phone = Size(390, 844);

/// A phone-width screen tall enough that a whole scrolling page is built
/// (lists only build what is on screen).
const phoneTall = Size(390, 2400);
const desktop = Size(1440, 900);

class Harness {
  Harness(this.tester, this.db);
  final WidgetTester tester;
  final AppDatabase db;

  CategoryRepository get categories => CategoryRepository(db);
  ExpenseRepository get expenses => ExpenseRepository(db);
  BillRepository get bills => BillRepository(db);
  GroceryRepository get grocery => GroceryRepository(db);
  BudgetRepository get budgets => BudgetRepository(db);

  /// Runs real async database work (the test clock is fake).
  Future<T> run<T>(Future<T> Function() f) async =>
      (await tester.runAsync(f)) as T;

  Future<int> categoryId(String name) async =>
      (await categories.getAll()).firstWhere((c) => c.name == name).id;

  /// Seeds a realistic December 2026.
  Future<void> seed() => run(() async {
    final rent = await categoryId('Rent');
    final food = await categoryId('Groceries');
    final util = await categoryId('Utilities');
    final transport = await categoryId('Transport');

    await expenses.add(
      title: 'Monthly rent',
      categoryId: rent,
      amount: 65000,
      date: DateTime(2026, 12, 1),
    );
    await expenses.add(
      title: 'Imtiaz Super Market',
      categoryId: food,
      amount: 6850,
      date: DateTime(2026, 12, 19),
    );
    await expenses.add(
      title: 'Careem ride',
      categoryId: transport,
      amount: 780,
      date: DateTime(2026, 12, 19),
    );
    await expenses.add(
      title: 'Electricity bill',
      categoryId: util,
      amount: 8400,
      date: DateTime(2026, 12, 18),
    );
    await expenses.add(
      title: 'Old November lunch',
      categoryId: food,
      amount: 999,
      date: DateTime(2026, 11, 20),
    );

    await bills.add(
      name: 'Electricity',
      amount: 8400,
      categoryId: util,
      dueDate: DateTime(2026, 12, 21),
      icon: 'zap',
      repeat: BillRepeat.monthly,
    );
    await bills.add(
      name: 'Internet',
      amount: 3500,
      categoryId: util,
      dueDate: DateTime(2026, 12, 23),
      icon: 'wifi',
      repeat: BillRepeat.monthly,
    );
    await bills.add(
      name: 'Rent',
      amount: 65000,
      categoryId: rent,
      dueDate: DateTime(2027, 1, 1),
      icon: 'house',
      repeat: BillRepeat.monthly,
    );

    await budgets.setFor(const Month(2026, 12), 180000);

    final veg = await grocery.findOrCreateCategory('Vegetables');
    final dairy = await grocery.findOrCreateCategory('Dairy & Eggs');
    await grocery.findOrCreateCategory('Staples');
    final onion = await grocery.findOrCreateItem(
      name: 'Onion',
      categoryId: veg,
      defaultUnit: 'kg',
    );
    final potato = await grocery.findOrCreateItem(
      name: 'Potato',
      categoryId: veg,
      defaultUnit: 'kg',
    );
    final milk = await grocery.findOrCreateItem(
      name: 'Milk',
      categoryId: dairy,
      defaultUnit: 'L',
    );
    // The rate list: Onion and Potato priced (and in the usual list), Milk not.
    final oct1 = DateTime(2026, 10, 1);
    await grocery.setRate(onion.id, price: 180, on: DateTime(2026, 12, 1));
    await grocery.setRate(potato.id, price: 150, on: oct1); // an old price
    await grocery.updateItem(
      onion.id,
      name: 'Onion',
      categoryId: veg,
      unit: 'kg',
      usualQty: 5,
    );
    await grocery.updateItem(
      potato.id,
      name: 'Potato',
      categoryId: veg,
      unit: 'kg',
      usualQty: 10,
    );

    // November list (to copy from) and December list.
    final nov = await grocery.getOrCreateList(const Month(2026, 11));
    await grocery.addLine(
      listId: nov.id,
      itemId: onion.id,
      qty: 2,
      estUnitPrice: 180,
    );
    await grocery.addLine(
      listId: nov.id,
      itemId: potato.id,
      qty: 3,
      estUnitPrice: 150,
    );
    await grocery.addLine(
      listId: nov.id,
      itemId: milk.id,
      qty: 4,
      estUnitPrice: 250,
    );

    final dec = await grocery.getOrCreateList(const Month(2026, 12));
    final l1 = await grocery.addLine(
      listId: dec.id,
      itemId: onion.id,
      qty: 2,
      estUnitPrice: 180,
    );
    await grocery.addLine(
      listId: dec.id,
      itemId: potato.id,
      qty: 3,
      estUnitPrice: 150,
    );
    final l3 = await grocery.addLine(
      listId: dec.id,
      itemId: milk.id,
      qty: 4,
      estUnitPrice: 250,
    );
    // Ticked straight in the table, so the sample Spending numbers stay as the
    // tests expect them. Ticking through the app mirrors a line into Spending
    // (covered by its own tests).
    await (db.update(db.groceryLines)..where((l) => l.id.equals(l1))).write(
      const GroceryLinesCompanion(bought: Value(true), actualPaid: Value(380)),
    );
    await (db.update(db.groceryLines)..where((l) => l.id.equals(l3))).write(
      const GroceryLinesCompanion(bought: Value(true)),
    );
  });

  /// Starts the whole app on [route].
  Future<void> open(
    String route, {
    Size size = phone,
    List<Override> overrides = const [],
  }) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          nowProvider.overrideWithValue(testNow),
          ...overrides,
        ],
        child: const HomeApp(),
      ),
    );
    router.go(route);
    await settle();
  }

  GoRouter get router =>
      ProviderScope.containerOf(tester.element(find.byType(MaterialApp)))
          .read(routerProvider);

  /// Pushes a route on top of the current one (as the + buttons do).
  Future<void> push(String route) async {
    router.push(route);
    await settle();
  }

  /// The text field whose label is [label].
  Finder field(String label) => find.widgetWithText(TextField, label);

  Future<void> settle() async {
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
  }

  Future<void> tapText(String text, {bool last = false}) async {
    final f = find.text(text);
    await tester.tap(last ? f.last : f.first);
    await settle();
  }
}

/// Opens an in-memory database and wraps it for a widget test.
Future<Harness> harness(WidgetTester tester) async {
  final db = AppDatabase(NativeDatabase.memory(), seedStarterCatalogue: false);
  final h = Harness(tester, db);
  await h.run(db.ensureReady);
  addTearDown(() async {
    // Drop the widgets so no stream is still listening, then run the fake
    // timers drift uses to clean up streams, and only then close for real.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await tester.runAsync(db.close);
  });
  return h;
}
