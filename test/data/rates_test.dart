import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_app/data/db/database.dart';
import 'package:home_app/data/db/month.dart';
import 'package:home_app/data/repositories/grocery_repository.dart';
import 'package:home_app/data/starter_catalogue.dart';

import 'db_test_helpers.dart';

void main() {
  group('rate list', () {
    late AppDatabase db;
    late GroceryRepository repo;
    late int veg;
    final dec1 = DateTime(2026, 12, 1);

    setUp(() async {
      db = memoryDb();
      repo = GroceryRepository(db);
      veg = await repo.findOrCreateCategory('Vegetables');
    });
    tearDown(() => db.close());

    test(
      'setRate stores the rate, its date, and one history row per change',
      () async {
        final onion = await repo.findOrCreateItem(
          name: 'Onion',
          categoryId: veg,
        );
        await repo.setRate(onion.id, price: 100, on: dec1, unit: 'kg');
        await repo.setRate(
          onion.id,
          price: 100,
          on: DateTime(2026, 12, 5),
        ); // same
        await repo.setRate(
          onion.id,
          price: 130,
          on: DateTime(2026, 12, 19, 14, 30),
        );

        final item = (await repo.watchRateList().first).single.item;
        expect((item.rate, item.defaultUnit), (130, 'kg'));
        expect(item.rateUpdatedOn, DateTime(2026, 12, 19)); // a day, not a time

        final history = await repo.watchPriceHistory(onion.id).first;
        expect(history.map((h) => h.price), [130, 100]); // newest first, no dup
      },
    );

    test('clearing a rate empties it; negative prices are refused', () async {
      final onion = await repo.findOrCreateItem(name: 'Onion', categoryId: veg);
      await repo.setRate(onion.id, price: 100, on: dec1);
      await repo.setRate(onion.id, price: null, on: dec1);
      final item = (await repo.watchRateList().first).single.item;
      expect((item.rate, item.rateUpdatedOn), (null, null));
      expect(
        () => repo.setRate(onion.id, price: -5, on: dec1),
        throwsArgumentError,
      );
    });

    test('age and staleness', () async {
      final onion = await repo.findOrCreateItem(name: 'Onion', categoryId: veg);
      await repo.setRate(onion.id, price: 100, on: DateTime(2026, 12, 1));
      final row = (await repo.watchRateList().first).single;
      expect(row.ageInDays(DateTime(2026, 12, 1)), 0);
      expect(row.ageInDays(DateTime(2026, 12, 19, 23)), 18);
      expect(row.isStale(DateTime(2026, 12, 19)), isFalse);
      expect(row.isStale(DateTime(2027, 1, 29)), isFalse); // 59 days
      expect(
        row.isStale(DateTime(2027, 1, 31)),
        isTrue,
      ); // exactly 61? see below
    });

    test('lines start from the rate, unit and usual quantity', () async {
      final milk = await repo.findOrCreateItem(name: 'Milk', categoryId: veg);
      await repo.updateItem(
        milk.id,
        name: 'Milk',
        categoryId: veg,
        unit: 'L',
        usualQty: 30,
      );
      await repo.setRate(milk.id, price: 400, on: dec1);
      final list = await repo.getOrCreateList(const Month(2026, 12));
      await repo.addLine(listId: list.id, itemId: milk.id);
      final line = (await repo.watchLines(list.id).first).single;
      expect(
        (line.line.qty, line.line.unit, line.line.estUnitPrice),
        (30, 'L', 400),
      );
      expect(line.estimatedTotal, 12000);
    });

    test('items can be renamed and regrouped, names stay unique', () async {
      final fruit = await repo.findOrCreateCategory('Fruits');
      final a = await repo.findOrCreateItem(name: 'Onion', categoryId: veg);
      final b = await repo.findOrCreateItem(name: 'Apple', categoryId: veg);
      await repo.updateItem(
        b.id,
        name: 'Green apple',
        categoryId: fruit,
        unit: 'kg',
      );
      final rows = await repo.watchRateList().first;
      final moved = rows.firstWhere((r) => r.item.id == b.id);
      expect((moved.item.name, moved.category.name), ('Green apple', 'Fruits'));

      expect(
        () =>
            repo.updateItem(b.id, name: ' onion ', categoryId: fruit, unit: ''),
        throwsArgumentError,
      );
      // Keeping its own name (even in other case) is fine.
      await repo.updateItem(a.id, name: 'ONION', categoryId: veg, unit: 'kg');
    });

    test('removing deletes an unused item but hides a used one', () async {
      final used = await repo.findOrCreateItem(name: 'Onion', categoryId: veg);
      final spare = await repo.findOrCreateItem(name: 'Okra', categoryId: veg);
      final list = await repo.getOrCreateList(const Month(2026, 12));
      await repo.addLine(listId: list.id, itemId: used.id);

      expect(await repo.removeItem(spare.id), isTrue);
      expect(await repo.removeItem(used.id), isFalse);

      expect(await repo.watchRateList().first, isEmpty);
      expect(await repo.searchItems('onion'), isEmpty); // hidden from pickers
      // Past list still shows it.
      expect((await repo.watchLines(list.id).first).single.item.name, 'Onion');
      // Typing it again brings it back.
      final back = await repo.findOrCreateItem(name: 'onion', categoryId: veg);
      expect(back.id, used.id);
      expect(back.archived, isFalse);
      expect(await repo.watchRateList().first, hasLength(1));
    });

    test('groups: rename, reorder, delete only when empty', () async {
      final fruit = await repo.findOrCreateCategory('Fruits');
      final meat = await repo.findOrCreateCategory('Meat');
      await repo.reorderCategories([meat, veg, fruit]);
      expect((await repo.watchCategories().first).map((g) => g.name), [
        'Meat',
        'Vegetables',
        'Fruits',
      ]);

      await repo.renameCategory(fruit, 'Fresh fruit');
      expect(
        () => repo.renameCategory(meat, 'vegetables'),
        throwsArgumentError,
      );

      await repo.findOrCreateItem(name: 'Onion', categoryId: veg);
      expect(await repo.deleteCategoryIfEmpty(veg), isFalse);
      expect(await repo.deleteCategoryIfEmpty(meat), isTrue);
      expect((await repo.watchCategories().first).map((g) => g.name), [
        'Vegetables',
        'Fresh fruit',
      ]);
    });

    test(
      'start from my usual list adds items with a usual quantity once',
      () async {
        final onion = await repo.findOrCreateItem(
          name: 'Onion',
          categoryId: veg,
        );
        await repo.findOrCreateItem(
          name: 'Okra',
          categoryId: veg,
        ); // no usual qty
        await repo.updateItem(
          onion.id,
          name: 'Onion',
          categoryId: veg,
          unit: 'kg',
          usualQty: 5,
        );
        await repo.setRate(onion.id, price: 100, on: dec1);

        expect(await repo.hasUsualList(), isTrue);
        const m = Month(2026, 12);
        expect(await repo.fillFromUsualList(m), 1);
        expect(await repo.fillFromUsualList(m), 0); // nothing new
        final line =
            (await repo.watchLines((await repo.getOrCreateList(m)).id).first)
                .single;
        expect(
          (line.item.name, line.line.qty, line.line.estUnitPrice),
          ('Onion', 5, 100),
        );
      },
    );

    test('copying last month uses the current rate', () async {
      final onion = await repo.findOrCreateItem(name: 'Onion', categoryId: veg);
      final nov = await repo.getOrCreateList(const Month(2026, 11));
      await repo.addLine(
        listId: nov.id,
        itemId: onion.id,
        qty: 2,
        estUnitPrice: 100,
      );
      await repo.setRate(onion.id, price: 130, on: dec1);
      expect(await repo.copyFromPreviousMonth(const Month(2026, 12)), 1);
      final dec = await repo.getOrCreateList(const Month(2026, 12));
      expect(
        (await repo.watchLines(dec.id).first).single.line.estUnitPrice,
        130,
      );
    });
  });

  group('starter catalogue', () {
    test('a new database comes with the whole rate list', () async {
      final db = memoryDb(starter: true);
      addTearDown(db.close);
      final repo = GroceryRepository(db);

      final groups = await repo.watchCategories().first;
      expect(groups.map((g) => g.name), [
        'Meat',
        'Vegetables',
        'Fruits',
        'Dairy & Eggs',
        'Bakery',
        'Staples',
        'Tea & Spices',
        'Beverages',
        'Baby',
        'Household',
        'Personal Care',
        'Other',
      ]);
      final rows = await repo.watchRateList().first;
      expect(rows, hasLength(72));
      final chicken = rows.firstWhere((r) => r.item.name == 'Chicken').item;
      expect(
        (chicken.rate, chicken.defaultUnit, chicken.usualQty),
        (950, 'kg', 4),
      );
      expect(chicken.rateUpdatedOn, DateTime(2026, 12, 1));
      expect(rows.firstWhere((r) => r.item.name == 'Banana').hasRate, isFalse);
      expect(
        rows.where((r) => !r.hasRate),
        hasLength(72 - 38),
      ); // 38 priced rows in the Excel
    });

    test("it adds up to the Excel's December total of Rs 64,800", () async {
      final db = memoryDb(starter: true);
      addTearDown(db.close);
      final repo = GroceryRepository(db);
      const dec = Month(2026, 12);
      expect(await repo.fillFromUsualList(dec), 38); // Banana has no quantity
      final lines = await repo
          .watchLines((await repo.getOrCreateList(dec)).id)
          .first;
      expect(GroceryTotals.of(lines).estimated, 64800);
    });

    test(
      'applying it again changes nothing and never overwrites your edits',
      () async {
        final db = memoryDb(starter: true);
        addTearDown(db.close);
        final repo = GroceryRepository(db);
        final onion = (await repo.watchRateList().first)
            .firstWhere((r) => r.item.name == 'Onion')
            .item;
        await repo.setRate(onion.id, price: 150, on: DateTime(2026, 12, 18));
        await repo.updateItem(
          onion.id,
          name: 'Onion',
          categoryId: onion.categoryId,
          unit: 'kg',
          usualQty: 8,
        );

        await applyStarterCatalogue(db);

        final rows = await repo.watchRateList().first;
        expect(rows, hasLength(72));
        final again = rows.firstWhere((r) => r.item.name == 'Onion').item;
        expect((again.rate, again.usualQty), (150, 8));
      },
    );
  });

  group('upgrade from schema 1', () {
    // A schema-1 database as the app had it: old column name, the six
    // original groups, one of Ali's own typed items and a grocery list.
    test(
      'keeps data, renames the price column, applies the starter list',
      () async {
        final raw = NativeDatabase.memory(
          setup: (sqlite) {
            sqlite.execute('PRAGMA user_version = 1');
            sqlite.execute('''
            CREATE TABLE "categories" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, "name" TEXT NOT NULL UNIQUE, "icon" TEXT NOT NULL DEFAULT 'ellipsis', "color_index" INTEGER NOT NULL DEFAULT 0, "sort_order" INTEGER NOT NULL DEFAULT 0, "archived" INTEGER NOT NULL DEFAULT 0 CHECK (archived IN (0, 1)));
            CREATE TABLE "bills" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, "name" TEXT NOT NULL, "amount" INTEGER NOT NULL, "icon" TEXT NOT NULL DEFAULT 'receipt', "category_id" INTEGER NOT NULL REFERENCES categories(id), "repeat" INTEGER NOT NULL DEFAULT 0, "due_date" INTEGER NOT NULL, "due_day" INTEGER NOT NULL DEFAULT 1, "last_paid_on" INTEGER NULL, "active" INTEGER NOT NULL DEFAULT 1 CHECK (active IN (0, 1)), "created_at" INTEGER NOT NULL DEFAULT (CAST(strftime('%s', CURRENT_TIMESTAMP) AS INTEGER)), CHECK (amount > 0), CHECK (due_day BETWEEN 1 AND 31));
            CREATE TABLE "expenses" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, "title" TEXT NOT NULL, "category_id" INTEGER NOT NULL REFERENCES categories(id), "amount" INTEGER NOT NULL, "date" INTEGER NOT NULL, "note" TEXT NULL, "bill_id" INTEGER NULL REFERENCES bills(id) ON DELETE SET NULL, "created_at" INTEGER NOT NULL DEFAULT (CAST(strftime('%s', CURRENT_TIMESTAMP) AS INTEGER)), CHECK (amount > 0));
            CREATE TABLE "grocery_categories" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, "name" TEXT NOT NULL UNIQUE, "sort_order" INTEGER NOT NULL DEFAULT 0);
            CREATE TABLE "grocery_items" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, "name" TEXT NOT NULL UNIQUE, "category_id" INTEGER NOT NULL REFERENCES grocery_categories(id), "default_unit" TEXT NOT NULL DEFAULT '', "last_unit_price" INTEGER NULL);
            CREATE TABLE "grocery_lists" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, "year" INTEGER NOT NULL, "month" INTEGER NOT NULL, "created_at" INTEGER NOT NULL DEFAULT (CAST(strftime('%s', CURRENT_TIMESTAMP) AS INTEGER)), UNIQUE (year, month), CHECK (month BETWEEN 1 AND 12));
            CREATE TABLE "grocery_lines" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, "list_id" INTEGER NOT NULL REFERENCES grocery_lists(id) ON DELETE CASCADE, "item_id" INTEGER NOT NULL REFERENCES grocery_items(id), "qty" REAL NOT NULL DEFAULT 1, "unit" TEXT NOT NULL DEFAULT '', "est_unit_price" INTEGER NOT NULL DEFAULT 0, "actual_paid" INTEGER NULL, "bought" INTEGER NOT NULL DEFAULT 0 CHECK (bought IN (0, 1)), "store" TEXT NULL, "notes" TEXT NULL);
            CREATE TABLE "budgets" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, "year" INTEGER NOT NULL, "month" INTEGER NOT NULL, "amount" INTEGER NOT NULL, UNIQUE (year, month), CHECK (month BETWEEN 1 AND 12), CHECK (amount >= 0));
            INSERT INTO categories (name) VALUES ('Rent');
            INSERT INTO expenses (title, category_id, amount, date) VALUES ('Rent', 1, 78000, 1797638400);
            INSERT INTO grocery_categories (name, sort_order) VALUES ('Vegetables', 0), ('Fruits', 1), ('Meat', 2), ('Dairy and eggs', 3), ('Pantry', 4), ('Baby and care', 5);
            INSERT INTO grocery_items (name, category_id, default_unit, last_unit_price) VALUES ('Onion', 1, 'kg', 125), ('Dragon fruit', 2, 'pcs', 400);
            INSERT INTO grocery_lists (year, month) VALUES (2026, 12);
            INSERT INTO grocery_lines (list_id, item_id, qty, unit, est_unit_price) VALUES (1, 1, 2, 'kg', 125);
          ''');
          },
        );
        final db = AppDatabase(raw);
        addTearDown(db.close);
        final repo = GroceryRepository(db);

        // Existing data survives.
        expect((await db.select(db.expenses).get()).single.amount, 78000);
        expect(await db.select(db.groceryLines).get(), hasLength(1));

        final rows = await repo.watchRateList().first;
        // The old "last price" is now the rate; the starter fills only gaps.
        final onion = rows.firstWhere((r) => r.item.name == 'Onion').item;
        expect((onion.rate, onion.defaultUnit), (125, 'kg'));
        expect(onion.usualQty, 5); // gap filled from the starter list
        final dragon = rows.firstWhere((r) => r.item.name == 'Dragon fruit');
        expect(dragon.item.rate, 400);
        expect(dragon.category.name, 'Fruits');

        // Old default groups were renamed to Ali's, not duplicated.
        final names = (await repo.watchCategories().first)
            .map((g) => g.name)
            .toList();
        expect(
          names,
          containsAll(['Dairy & Eggs', 'Staples', 'Baby', 'Personal Care']),
        );
        expect(names, isNot(contains('Pantry')));
        expect(names, isNot(contains('Dairy and eggs')));
        expect(names.toSet(), hasLength(names.length));
        expect(await db.select(db.groceryPrices).get(), isEmpty);
        // Schema 3: the preferences table exists and works.
        await db
            .into(db.appSettings)
            .insert(AppSettingsCompanion.insert(key: 'k', value: 'v'));
        expect(await db.select(db.appSettings).get(), hasLength(1));
      },
    );
  });
}
