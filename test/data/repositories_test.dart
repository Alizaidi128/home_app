import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:home_app/data/db/database.dart';
import 'package:home_app/data/db/month.dart';
import 'package:home_app/data/db/tables.dart';
import 'package:home_app/data/repositories/bill_repository.dart';
import 'package:home_app/data/repositories/budget_repository.dart';
import 'package:home_app/data/repositories/category_repository.dart';
import 'package:home_app/data/repositories/expense_repository.dart';
import 'package:home_app/data/repositories/grocery_repository.dart';

import 'db_test_helpers.dart';

void main() {
  late AppDatabase db;
  late CategoryRepository cats;
  late ExpenseRepository expenses;
  late BillRepository bills;
  late GroceryRepository grocery;
  late BudgetRepository budgets;
  late int rent, food;

  setUp(() async {
    db = memoryDb();
    cats = CategoryRepository(db);
    expenses = ExpenseRepository(db);
    bills = BillRepository(db);
    grocery = GroceryRepository(db);
    budgets = BudgetRepository(db);
    final all = await cats.getAll();
    rent = all.firstWhere((c) => c.name == 'Rent').id;
    food = all.firstWhere((c) => c.name == 'Groceries').id;
  });
  tearDown(() => db.close());

  group('Month', () {
    test('ranges, neighbours and clamping', () {
      const dec = Month(2026, 12);
      expect(dec.end, DateTime(2027, 1));
      expect(dec.next, const Month(2027, 1));
      expect(const Month(2027, 1).previous, dec);
      expect(const Month(2026, 2).daysInMonth, 28);
      expect(dateInMonth(const Month(2026, 2), 31), DateTime(2026, 2, 28));
      expect(dec.compareTo(const Month(2026, 11)), greaterThan(0));
    });
  });

  group('categories', () {
    test('adding an archived name brings it back instead of failing', () async {
      final id = await cats.add(name: 'Pets', icon: 'dog', colorIndex: 2);
      await cats.setArchived(id, true);
      expect(
        (await cats.watchActive().first).map((c) => c.name),
        isNot(contains('Pets')),
      );
      final again = await cats.add(name: '  pets ');
      expect(again, id);
      expect(
        (await cats.watchActive().first).map((c) => c.name),
        contains('Pets'),
      );
    });

    test('new categories go to the end; blank names are refused', () async {
      await cats.add(name: 'Gifts');
      expect((await cats.getAll()).last.name, 'Gifts');
      expect(() => cats.add(name: '   '), throwsArgumentError);
    });
  });

  group('expenses', () {
    test('month listing: newest first, month edges respected', () async {
      await expenses.add(
        title: 'Rent',
        categoryId: rent,
        amount: 65000,
        date: DateTime(2026, 12, 1, 18, 30),
      );
      await expenses.add(
        title: 'Milk',
        categoryId: food,
        amount: 1000,
        date: DateTime(2026, 12, 17),
      );
      await expenses.add(
        title: 'Eggs',
        categoryId: food,
        amount: 900,
        date: DateTime(2026, 12, 17),
      );
      await expenses.add(
        title: 'Last Nov',
        categoryId: food,
        amount: 5,
        date: DateTime(2026, 11, 30, 23, 59),
      );
      await expenses.add(
        title: 'Next Jan',
        categoryId: food,
        amount: 5,
        date: DateTime(2027, 1, 1),
      );

      final list = await expenses.watchMonth(const Month(2026, 12)).first;
      expect(list.map((e) => e.expense.title), ['Eggs', 'Milk', 'Rent']);
      expect(list.first.category.name, 'Groceries');
      // Stored as the day, not the time of day.
      expect(list.last.expense.date, DateTime(2026, 12, 1));
    });

    test('totals: month total and per category', () async {
      for (final (t, c, a) in [
        ('Rent', rent, 65000),
        ('Milk', food, 1000),
        ('Eggs', food, 900),
      ]) {
        await expenses.add(
          title: t,
          categoryId: c,
          amount: a,
          date: DateTime(2026, 12, 5),
        );
      }
      const m = Month(2026, 12);
      expect(await expenses.watchMonthTotal(m).first, 66900);
      expect(await expenses.watchTotalsByCategory(m).first, {
        rent: 65000,
        food: 1900,
      });
      expect(await expenses.watchMonthTotal(const Month(2026, 11)).first, 0);
    });

    test('edit and delete', () async {
      final id = await expenses.add(
        title: 'Fuel',
        categoryId: rent,
        amount: 4500,
        date: DateTime(2026, 12, 16),
      );
      await expenses.edit(
        id,
        title: ' Petrol ',
        categoryId: food,
        amount: 5000,
        date: DateTime(2026, 12, 17),
        note: '  ',
      );
      final e = (await expenses.getById(id))!;
      expect(
        (e.title, e.categoryId, e.amount, e.note),
        ('Petrol', food, 5000, null),
      );
      await expenses.delete(id);
      expect(await expenses.getById(id), isNull);
    });

    test('bad input is refused before it reaches the database', () {
      expect(
        () => expenses.add(
          title: '',
          categoryId: rent,
          amount: 5,
          date: DateTime.now(),
        ),
        throwsArgumentError,
      );
      expect(
        () => expenses.add(
          title: 'x',
          categoryId: rent,
          amount: 0,
          date: DateTime.now(),
        ),
        throwsArgumentError,
      );
    });
  });

  group('bills', () {
    test('monthly bill keeps its day of month across short months', () async {
      final id = await bills.add(
        name: 'Rent',
        amount: 65000,
        categoryId: rent,
        dueDate: DateTime(2026, 1, 31),
        repeat: BillRepeat.monthly,
      );
      await bills.markPaid(id, paidOn: DateTime(2026, 1, 30));
      var b = (await bills.watchUpcoming().first).single;
      expect(b.dueDate, DateTime(2026, 2, 28)); // clamped
      await bills.markPaid(id, paidOn: DateTime(2026, 2, 27));
      b = (await bills.watchUpcoming().first).single;
      expect(b.dueDate, DateTime(2026, 3, 31)); // back to the 31st
      expect(b.lastPaidOn, DateTime(2026, 2, 27));
      expect(b.repeatMode, BillRepeat.monthly);
    });

    test('paying records an expense linked to the bill', () async {
      final id = await bills.add(
        name: 'Electricity',
        amount: 8400,
        categoryId: rent,
        dueDate: DateTime(2026, 12, 20),
        repeat: BillRepeat.monthly,
      );
      final expenseId = await bills.markPaid(
        id,
        paidOn: DateTime(2026, 12, 18),
        amount: 8650, // the actual bill was different
      );
      final paid = await bills
          .watchPaymentsInMonth(const Month(2026, 12))
          .first;
      expect(paid.single.id, expenseId);
      expect(
        (paid.single.title, paid.single.amount, paid.single.billId),
        ('Electricity', 8650, id),
      );
      // Counts in spending too.
      expect(await expenses.watchMonthTotal(const Month(2026, 12)).first, 8650);
    });

    test('a one-off bill leaves the upcoming list once paid', () async {
      final id = await bills.add(
        name: 'Plumber',
        amount: 3000,
        categoryId: rent,
        dueDate: DateTime(2026, 12, 22),
      );
      expect(await bills.watchUpcoming().first, hasLength(1));
      await bills.markPaid(id, paidOn: DateTime(2026, 12, 21));
      expect(await bills.watchUpcoming().first, isEmpty);
    });

    test(
      'upcoming is soonest first and deleting keeps payment history',
      () async {
        final late = await bills.add(
          name: 'Gas',
          amount: 1900,
          categoryId: rent,
          dueDate: DateTime(2026, 12, 28),
        );
        await bills.add(
          name: 'Internet',
          amount: 3500,
          categoryId: rent,
          dueDate: DateTime(2026, 12, 19),
        );
        expect((await bills.watchUpcoming().first).map((b) => b.name), [
          'Internet',
          'Gas',
        ]);

        await bills.markPaid(late, paidOn: DateTime(2026, 12, 18));
        await bills.delete(late);
        final paid = await bills
            .watchPaymentsInMonth(const Month(2026, 12))
            .first;
        expect(
          paid,
          isEmpty,
        ); // billId was cleared, so it is a plain expense now
        expect(
          await expenses.watchMonthTotal(const Month(2026, 12)).first,
          1900,
        );
      },
    );
  });

  group('groceries', () {
    test(
      'typing a new item is allowed and names match ignoring case',
      () async {
        final veg = await grocery.findOrCreateCategory('vegetables');
        final a = await grocery.findOrCreateItem(
          name: 'Onion',
          categoryId: veg,
          defaultUnit: 'kg',
        );
        final b = await grocery.findOrCreateItem(
          name: ' onion ',
          categoryId: veg,
        );
        expect(b.id, a.id);
        expect(
          await db.select(db.groceryCategories).get(),
          hasLength(1),
        ); // no dup

        final newGroup = await grocery.findOrCreateCategory('Spices');
        final salt = await grocery.findOrCreateItem(
          name: 'Salt',
          categoryId: newGroup,
        );
        expect(salt.categoryId, newGroup);

        expect((await grocery.searchItems('ON')).map((i) => i.name), ['Onion']);
      },
    );

    test('one list per month; lines carry item and group', () async {
      final l1 = await grocery.getOrCreateList(const Month(2026, 12));
      final l2 = await grocery.getOrCreateList(const Month(2026, 12));
      expect(l2.id, l1.id);

      final veg = await grocery.findOrCreateCategory('Vegetables');
      final onion = await grocery.findOrCreateItem(
        name: 'Onion',
        categoryId: veg,
        defaultUnit: 'kg',
      );
      await grocery.addLine(
        listId: l1.id,
        itemId: onion.id,
        qty: 2,
        estUnitPrice: 180,
      );
      final lines = await grocery.watchLines(l1.id).first;
      expect(lines.single.item.name, 'Onion');
      expect(lines.single.category.name, 'Vegetables');
      expect(lines.single.line.unit, 'kg'); // from the item default
      expect(lines.single.estimatedTotal, 360);
    });

    test('ticking with an amount never changes the rate by itself', () async {
      final list = await grocery.getOrCreateList(const Month(2026, 12));
      final veg = await grocery.findOrCreateCategory('Vegetables');
      final onion = await grocery.findOrCreateItem(
        name: 'Onion',
        categoryId: veg,
      );
      await grocery.setRate(onion.id, price: 180, on: DateTime(2026, 12, 1));
      final id = await grocery.addLine(
        listId: list.id,
        itemId: onion.id,
        qty: 2,
      );
      await grocery.setBought(id, true, actualPaid: 400);

      final line = (await grocery.watchLines(list.id).first).single;
      expect(line.line.bought, isTrue);
      expect(line.line.actualPaid, 400);
      expect(line.actualUnitPrice, 200); // 400 / 2
      expect(line.item.rate, 180); // untouched: the screen offers to update it

      // A new line for the same item starts from the rate.
      final id2 = await grocery.addLine(listId: list.id, itemId: onion.id);
      final fresh = (await grocery.watchLines(list.id).first).firstWhere(
        (l) => l.line.id == id2,
      );
      expect(fresh.line.estUnitPrice, 180);
    });

    test('totals: estimate for all, actual for bought lines', () async {
      final list = await grocery.getOrCreateList(const Month(2026, 12));
      final veg = await grocery.findOrCreateCategory('Vegetables');
      final onion = await grocery.findOrCreateItem(
        name: 'Onion',
        categoryId: veg,
      );
      final milk = await grocery.findOrCreateItem(
        name: 'Milk',
        categoryId: veg,
      );
      final rice = await grocery.findOrCreateItem(
        name: 'Rice',
        categoryId: veg,
      );
      final a = await grocery.addLine(
        listId: list.id,
        itemId: onion.id,
        qty: 2,
        estUnitPrice: 180,
      );
      final b = await grocery.addLine(
        listId: list.id,
        itemId: milk.id,
        qty: 4,
        estUnitPrice: 250,
      );
      await grocery.addLine(
        listId: list.id,
        itemId: rice.id,
        qty: 5,
        estUnitPrice: 380,
      );
      await grocery.setBought(a, true, actualPaid: 400);
      await grocery.setBought(b, true); // no amount: falls back to the estimate

      final t = GroceryTotals.of(await grocery.watchLines(list.id).first);
      expect(t.estimated, 360 + 1000 + 1900);
      expect(t.actual, 400 + 1000);
      expect((t.boughtCount, t.lineCount), (2, 3));
    });

    test('copy last month: resets ticks and amounts, refreshes prices, skips existing', () async {
      final nov = await grocery.getOrCreateList(const Month(2026, 11));
      final veg = await grocery.findOrCreateCategory('Vegetables');
      final onion = await grocery.findOrCreateItem(
        name: 'Onion',
        categoryId: veg,
      );
      final potato = await grocery.findOrCreateItem(
        name: 'Potato',
        categoryId: veg,
      );
      final o = await grocery.addLine(
        listId: nov.id,
        itemId: onion.id,
        qty: 2,
        unit: 'kg',
        estUnitPrice: 150,
        store: 'Imtiaz',
      );
      await grocery.addLine(
        listId: nov.id,
        itemId: potato.id,
        qty: 3,
        unit: 'kg',
        estUnitPrice: 100,
      );
      await grocery.setBought(o, true, actualPaid: 400);
      await grocery.setRate(
        onion.id,
        price: 200,
        on: DateTime(2026, 12, 1),
      ); // onion now 200/kg

      // Potato is already on December's list.
      final dec = await grocery.getOrCreateList(const Month(2026, 12));
      await grocery.addLine(
        listId: dec.id,
        itemId: potato.id,
        qty: 1,
        unit: 'kg',
        estUnitPrice: 100,
      );

      final copied = await grocery.copyFromPreviousMonth(const Month(2026, 12));
      expect(copied, 1);

      final lines = await grocery.watchLines(dec.id).first;
      expect(lines.map((l) => l.item.name), ['Onion', 'Potato']);
      final copiedOnion = lines.firstWhere((l) => l.item.name == 'Onion').line;
      expect(copiedOnion.bought, isFalse);
      expect(copiedOnion.actualPaid, isNull);
      expect(
        (copiedOnion.qty, copiedOnion.unit, copiedOnion.store),
        (2.0, 'kg', 'Imtiaz'),
      );
      expect(
        copiedOnion.estUnitPrice,
        200,
      ); // refreshed from the last price paid

      // November itself is untouched.
      expect(
        (await grocery.watchLines(nov.id).first).first.line.bought,
        isTrue,
      );
    });

    test(
      'copy finds the latest earlier list that has lines, across a year end',
      () async {
        final oct = await grocery.getOrCreateList(const Month(2026, 10));
        await grocery.getOrCreateList(const Month(2026, 11)); // empty
        final veg = await grocery.findOrCreateCategory('Vegetables');
        final onion = await grocery.findOrCreateItem(
          name: 'Onion',
          categoryId: veg,
        );
        await grocery.addLine(listId: oct.id, itemId: onion.id);
        expect(await grocery.copyFromPreviousMonth(const Month(2027, 1)), 1);
        expect(
          await grocery.copyFromPreviousMonth(const Month(2026, 9)),
          0,
        ); // nothing earlier
      },
    );

    test('deleting a list line leaves the item in the catalogue', () async {
      final list = await grocery.getOrCreateList(const Month(2026, 12));
      final veg = await grocery.findOrCreateCategory('Vegetables');
      final onion = await grocery.findOrCreateItem(
        name: 'Onion',
        categoryId: veg,
      );
      final id = await grocery.addLine(listId: list.id, itemId: onion.id);
      await grocery.deleteLine(id);
      expect(await grocery.watchLines(list.id).first, isEmpty);
      expect(await grocery.searchItems('onion'), hasLength(1));
    });
  });

  group('groceries in spending', () {
    late GroceryRepository g;
    late int listId, onion, milk, lineA, lineB;

    Future<List<Expense>> mirrored() =>
        (db.select(db.expenses)
              ..where((e) => e.groceryLineId.isNotNull())
              ..orderBy([(e) => OrderingTerm.asc(e.id)]))
            .get();

    setUp(() async {
      g = GroceryRepository(db, clock: () => DateTime(2026, 12, 10, 15, 30));
      final veg = await g.findOrCreateCategory('Vegetables');
      onion = (await g.findOrCreateItem(name: 'Onion', categoryId: veg)).id;
      milk = (await g.findOrCreateItem(name: 'Milk', categoryId: veg)).id;
      listId = (await g.getOrCreateList(const Month(2026, 12))).id;
      lineA = await g.addLine(
        listId: listId,
        itemId: onion,
        qty: 2,
        unit: 'kg',
        estUnitPrice: 200,
      );
      lineB = await g.addLine(
        listId: listId,
        itemId: milk,
        qty: 1,
        unit: 'L',
        estUnitPrice: 250,
      );
    });

    test('ticking adds a Groceries expense and unticking removes it', () async {
      await g.setBought(lineA, true);
      var rows = await mirrored();
      expect(rows, hasLength(1));
      expect(rows.single.title, 'Onion');
      expect(rows.single.amount, 400); // 2 x 200, the estimate
      expect(rows.single.categoryId, food);
      expect(rows.single.date, DateTime(2026, 12, 10));
      expect(await expenses.watchMonthTotal(const Month(2026, 12)).first, 400);

      await g.setBought(lineA, false);
      expect(await mirrored(), isEmpty);
      expect(await expenses.watchMonthTotal(const Month(2026, 12)).first, 0);
    });

    test('the amount follows what was actually paid', () async {
      await g.setBought(lineA, true, actualPaid: 380);
      expect((await mirrored()).single.amount, 380);
      await g.setActualPaid(lineA, 420);
      expect((await mirrored()).single.amount, 420);
      await g.editLine(lineA, qty: 3, unit: 'kg', estUnitPrice: 200);
      expect((await mirrored()).single.amount, 420); // actual still wins
      await g.setActualPaid(lineA, null);
      expect((await mirrored()).single.amount, 600); // back to the estimate
    });

    test(
      'a priced-at-zero line adds nothing, and a later price does',
      () async {
        final free = await g.addLine(
          listId: listId,
          itemId: (await g.findOrCreateItem(
            name: 'Water',
            categoryId: (await g.findOrCreateCategory('Vegetables')),
          )).id,
          qty: 1,
          estUnitPrice: 0,
        );
        await g.setBought(free, true);
        expect(await mirrored(), isEmpty);
        await g.setActualPaid(free, 90);
        expect((await mirrored()).single.amount, 90);
      },
    );

    test('check all and uncheck all mirror every line, once each', () async {
      await g.setBought(lineA, true);
      await g.setAllBought(listId, true);
      expect(await mirrored(), hasLength(2)); // no duplicate for lineA
      expect((await mirrored()).map((e) => e.amount), [400, 250]);
      await g.setAllBought(listId, false);
      expect(await mirrored(), isEmpty);
      expect(
        (await g.watchLines(listId).first).every((l) => !l.line.bought),
        isTrue,
      );
    });

    test('removing a ticked line removes its expense', () async {
      await g.setBought(lineB, true);
      await g.deleteLine(lineB);
      expect(await mirrored(), isEmpty);
    });

    test('a category or date changed in Spending is kept', () async {
      await g.setBought(lineA, true);
      final e = (await mirrored()).single;
      await expenses.edit(
        e.id,
        title: e.title,
        categoryId: rent,
        amount: e.amount,
        date: DateTime(2026, 12, 3),
      );
      await g.setActualPaid(lineA, 450);
      final after = (await mirrored()).single;
      expect(after.amount, 450);
      expect(after.categoryId, rent);
      expect(after.date, DateTime(2026, 12, 3));
    });

    test('a list for another month lands inside that month', () async {
      final nov = (await g.getOrCreateList(const Month(2026, 11))).id;
      final past = await g.addLine(
        listId: nov,
        itemId: onion,
        qty: 1,
        estUnitPrice: 100,
      );
      final jan = (await g.getOrCreateList(const Month(2027, 1))).id;
      final future = await g.addLine(
        listId: jan,
        itemId: onion,
        qty: 1,
        estUnitPrice: 100,
      );
      await g.setBought(past, true);
      await g.setBought(future, true);
      expect((await mirrored()).map((e) => e.date), [
        DateTime(2026, 11, 30),
        DateTime(2027, 1, 1),
      ]);
    });

    test('syncAllBought catches up lines ticked before the upgrade', () async {
      // Tick the line behind the repository's back, as an old database had it.
      await (db.update(db.groceryLines)..where((l) => l.id.equals(lineA)))
          .write(const GroceryLinesCompanion(bought: Value(true)));
      expect(await mirrored(), isEmpty);
      await g.syncAllBought();
      await g.syncAllBought(); // twice changes nothing
      expect((await mirrored()).single.amount, 400);
    });
  });

  group('budget', () {
    test(
      'a month inherits the latest earlier budget until it sets its own',
      () async {
        expect(await budgets.watchFor(const Month(2026, 12)).first, isNull);
        await budgets.setFor(const Month(2026, 10), 150000);
        expect(await budgets.watchFor(const Month(2026, 12)).first, 150000);
        expect(await budgets.watchFor(const Month(2026, 9)).first, isNull);

        await budgets.setFor(const Month(2026, 12), 180000);
        expect(await budgets.watchFor(const Month(2026, 12)).first, 180000);
        expect(await budgets.watchFor(const Month(2026, 11)).first, 150000);

        await budgets.setFor(
          const Month(2026, 12),
          175000,
        ); // update, not a duplicate
        expect(await budgets.watchFor(const Month(2026, 12)).first, 175000);
        expect(await db.select(db.budgets).get(), hasLength(2));
      },
    );

    test('inherits across a year boundary', () async {
      await budgets.setFor(const Month(2026, 12), 180000);
      expect(await budgets.watchFor(const Month(2027, 3)).first, 180000);
    });
  });
}
