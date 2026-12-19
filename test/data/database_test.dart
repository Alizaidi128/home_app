import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_app/data/db/database.dart';
import 'package:home_app/data/repositories/category_repository.dart';
import 'package:home_app/data/repositories/expense_repository.dart';

import 'db_test_helpers.dart';

void main() {
  group('defaults', () {
    late AppDatabase db;
    setUp(() => db = memoryDb());
    tearDown(() => db.close());

    test('seeds the spending categories on first open', () async {
      final cats = await CategoryRepository(db).getAll();
      expect(cats.map((c) => c.name), [
        'Rent',
        'Groceries',
        'Utilities',
        'Transport',
        'Dining',
        'Other',
      ]);
      // The grocery catalogue starts empty unless the starter one is asked for.
    });

    test('foreign keys are enforced', () async {
      expect(
        () => db
            .into(db.expenses)
            .insert(
              ExpensesCompanion.insert(
                title: 'x',
                categoryId: 9999,
                amount: 10,
                date: DateTime(2026, 12, 1),
              ),
            ),
        throwsA(anything),
      );
    });

    test('zero or negative amounts are rejected by the database', () async {
      final cat = (await CategoryRepository(db).getAll()).first;
      expect(
        () => db
            .into(db.expenses)
            .insert(
              ExpensesCompanion.insert(
                title: 'x',
                categoryId: cat.id,
                amount: 0,
                date: DateTime(2026, 12, 1),
              ),
            ),
        throwsA(anything),
      );
    });

    test('a month budget row must be 1-12', () async {
      expect(
        () => db
            .into(db.budgets)
            .insert(BudgetsCompanion.insert(year: 2026, month: 13, amount: 1)),
        throwsA(anything),
      );
    });
  });

  group('persistence', () {
    late Directory dir;
    late File file;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('home_app_db_test_');
      file = File('${dir.path}${Platform.pathSeparator}home.sqlite');
    });
    tearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    test('data survives closing and reopening the file', () async {
      var db = AppDatabase(NativeDatabase(file));
      final cat = (await CategoryRepository(db).getAll()).first;
      await ExpenseRepository(db).add(
        title: 'Monthly rent',
        categoryId: cat.id,
        amount: 65000,
        date: DateTime(2026, 12, 1),
        note: 'Dec',
      );
      await db.close();

      db = AppDatabase(NativeDatabase(file));
      final rows = await db.select(db.expenses).get();
      expect(rows, hasLength(1));
      expect(rows.single.title, 'Monthly rent');
      expect(rows.single.amount, 65000);
      expect(rows.single.note, 'Dec');

      // Reopening must not seed the defaults a second time.
      expect(await CategoryRepository(db).getAll(), hasLength(6));
      await db.close();
    });

    test('the schema version is stored in the file', () async {
      var db = AppDatabase(NativeDatabase(file));
      await db.ensureReady();
      await db.close();
      db = AppDatabase(NativeDatabase(file));
      final v = await db.customSelect('PRAGMA user_version').getSingle();
      expect(v.read<int>('user_version'), db.schemaVersion);
      await db.close();
    });
  });
}
