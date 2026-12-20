import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_app/data/db/database.dart';

import '../generated_migrations/schema.dart';
import 'db_test_helpers.dart';

Future<List<Map<String, Object?>>> rows(AppDatabase db, String sql) async => [
  for (final r in await db.customSelect(sql).get()) r.data,
];

void main() {
  group('schema 5 migration', () {
    test('an old database gets uids and times and keeps its data', () async {
      final verifier = SchemaVerifier(GeneratedHelper());
      final old = await verifier.schemaAt(4);
      final raw = old.rawDatabase;
      raw.execute(
        "INSERT INTO categories (id, name) VALUES (1, 'Rent'), (2, 'Groceries')",
      );
      raw.execute(
        "INSERT INTO expenses (id, title, category_id, amount, date) "
        "VALUES (1, 'Rent', 1, 65000, 1767225600), (2, 'Milk', 2, 300, 1767225600)",
      );
      raw.execute(
        "INSERT INTO grocery_categories (id, name) VALUES (1, 'Dairy')",
      );
      raw.execute(
        "INSERT INTO grocery_items (id, name, category_id) VALUES (1, 'Milk', 1)",
      );
      raw.execute(
        "INSERT INTO grocery_lists (id, year, month) VALUES (1, 2026, 12)",
      );
      raw.execute(
        "INSERT INTO budgets (id, year, month, amount) VALUES (1, 2026, 12, 90000)",
      );

      final db = AppDatabase(old.newConnection(), seedStarterCatalogue: false);
      addTearDown(db.close);
      await verifier.migrateAndValidate(
        db,
        5,
        options: const ValidationOptions(validateDropped: false),
      );

      final cats = await rows(db, 'SELECT * FROM categories ORDER BY id');
      expect(cats.map((c) => c['name']), ['Rent', 'Groceries']);
      expect(cats[0]['uid'], 'c52656E74'); // 'c' + hex('Rent')
      expect(cats[0]['updated_at'] as int, greaterThan(0));
      expect(
        (await rows(db, 'SELECT * FROM budgets')).single['uid'],
        'b2026-12',
      );
      expect(
        (await rows(db, 'SELECT * FROM grocery_lists')).single['uid'],
        'l2026-12',
      );
      final expenses = await rows(db, 'SELECT * FROM expenses ORDER BY id');
      expect(expenses.map((e) => e['title']), ['Rent', 'Milk']);
      expect(expenses[0]['uid'], isNot(expenses[1]['uid']));
      expect((expenses[0]['uid'] as String).length, 24);
    });
  });

  group('sync bookkeeping triggers', () {
    late AppDatabase db;
    setUp(() => db = memoryDb());
    tearDown(() => db.close());

    test('new rows get a uid and a time, natural keys are fixed', () async {
      final cats = await rows(db, 'SELECT * FROM categories ORDER BY id');
      expect(cats.first['uid'], 'c52656E74');
      expect(cats.first['updated_at'] as int, greaterThan(0));
      await db.customStatement(
        "INSERT INTO expenses (title, category_id, amount, date) VALUES ('Tea', 1, 50, 0)",
      );
      final e = (await rows(db, 'SELECT * FROM expenses')).single;
      expect((e['uid'] as String).length, 24);
      expect(e['updated_at'] as int, greaterThan(0));
    });

    test('an edit moves the time, a delete leaves a tombstone', () async {
      await db.customStatement(
        "INSERT INTO expenses (title, category_id, amount, date) VALUES ('Tea', 1, 50, 0)",
      );
      await db.customStatement('UPDATE expenses SET updated_at = 5');
      await db.customStatement("UPDATE expenses SET amount = 60");
      final e = (await rows(db, 'SELECT * FROM expenses')).single;
      expect(e['updated_at'] as int, greaterThan(1000000));
      await db.customStatement('DELETE FROM expenses');
      final t = (await rows(db, 'SELECT * FROM sync_tombstones')).single;
      expect(t['tbl'], 'expenses');
      expect(t['uid'], e['uid']);
    });

    test('a cascaded delete leaves tombstones for the children too', () async {
      await db.customStatement(
        "INSERT INTO grocery_categories (name) VALUES ('Dairy')",
      );
      await db.customStatement(
        "INSERT INTO grocery_items (name, category_id) VALUES ('Milk', 1)",
      );
      await db.customStatement(
        "INSERT INTO grocery_lists (year, month) VALUES (2026, 12)",
      );
      await db.customStatement(
        "INSERT INTO grocery_lines (list_id, item_id) VALUES (1, 1)",
      );
      await db.customStatement('DELETE FROM grocery_lists');
      final t = await rows(db, 'SELECT tbl FROM sync_tombstones');
      expect(t.map((r) => r['tbl']).toSet(), {
        'grocery_lists',
        'grocery_lines',
      });
    });

    test('while applying server rows the triggers stay out of the way', () async {
      await db.customStatement(
        "INSERT INTO app_settings (key, value) VALUES ('_sync_applying', 'on')",
      );
      await db.customStatement(
        "INSERT INTO expenses (title, category_id, amount, date, uid, updated_at) "
        "VALUES ('Tea', 1, 50, 0, 'remote-1', 42)",
      );
      await db.customStatement('UPDATE expenses SET amount = 70');
      var e = (await rows(db, 'SELECT * FROM expenses')).single;
      expect(e['uid'], 'remote-1');
      expect(e['updated_at'], 42);
      await db.customStatement('DELETE FROM expenses');
      expect(await rows(db, 'SELECT * FROM sync_tombstones'), isEmpty);
    });

    test('re-creating a deleted natural key clears its tombstone', () async {
      await db.customStatement(
        "INSERT INTO grocery_categories (name) VALUES ('Dairy')",
      );
      await db.customStatement('DELETE FROM grocery_categories');
      expect(await rows(db, 'SELECT * FROM sync_tombstones'), hasLength(1));
      await db.customStatement(
        "INSERT INTO grocery_categories (name) VALUES ('Dairy')",
      );
      expect(await rows(db, 'SELECT * FROM sync_tombstones'), isEmpty);
    });

    test(
      'a renamed row keeps its uid; a new row of the old name gets another',
      () async {
        await db.customStatement(
          "UPDATE categories SET name = 'Home rent' WHERE name = 'Rent'",
        );
        await db.customStatement(
          "INSERT INTO categories (name) VALUES ('Rent')",
        );
        final cats = await rows(db, 'SELECT name, uid FROM categories');
        final uids = cats.map((c) => c['uid']).toList();
        expect(uids.toSet().length, uids.length);
        expect(
          cats.firstWhere((c) => c['name'] == 'Home rent')['uid'],
          'c52656E74',
        );
      },
    );
  });
}
