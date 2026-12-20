import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:home_app/data/db/month.dart';
import 'package:home_app/data/sync/pocketbase_server.dart';

import '../helpers/sync_support.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late FakeServer server;
  // A moment after "now", so the edits below count as newer than the sync.
  final soon = DateTime.now().millisecondsSinceEpoch + 60000;
  late Device a, b;
  setUp(() {
    server = FakeServer();
    a = Device(server);
    b = Device(server);
  });
  tearDown(() async {
    await a.db.close();
    await b.db.close();
  });

  test('an expense added on one device appears on the other', () async {
    await a.addExpense('Rent', 65000);
    await a.engine.sync();
    final r = await b.engine.sync();
    expect(r.pulled, greaterThan(0));
    final e = await b.q(
      'SELECT e.title, e.amount, c.name AS cat FROM expenses e '
      'JOIN categories c ON c.id = e.category_id',
    );
    expect(e.single, {'title': 'Rent', 'amount': 65000, 'cat': 'Rent'});
  });

  test('once both devices are up to date a sync does nothing', () async {
    await a.addExpense('Rent', 65000);
    // Seeded categories exist on both devices, so the first rounds may swap a
    // few identical rows; after that it must go quiet.
    for (var i = 0; i < 3; i++) {
      await a.engine.sync();
      await b.engine.sync();
    }
    final pushes = server.pushes;
    final ra = await a.engine.sync();
    final rb = await b.engine.sync();
    expect([ra.pulled, ra.pushed, rb.pulled, rb.pushed], [0, 0, 0, 0]);
    expect(server.pushes, pushes);
  });

  test('the later edit wins, whichever device syncs last', () async {
    await a.addExpense('Tea', 50);
    await a.engine.sync();
    await b.engine.sync();
    await a.db.customStatement('UPDATE expenses SET amount = 60');
    await a.stamp('expenses', soon + 2000);
    await b.db.customStatement('UPDATE expenses SET amount = 70');
    await b.stamp('expenses', soon + 3000);
    await b.engine.sync(); // pushes 70 @3000
    await a.engine.sync(); // pulls 70, keeps it; its own 60 @2000 is older
    await b.engine.sync();
    for (final d in [a, b]) {
      expect((await d.q('SELECT amount FROM expenses')).single['amount'], 70);
    }
  });

  test('an older edit made offline does not overwrite a newer one', () async {
    await a.addExpense('Tea', 50);
    await a.engine.sync();
    await b.engine.sync();
    await b.db.customStatement('UPDATE expenses SET amount = 99');
    await b.stamp('expenses', soon + 5000);
    await b.engine.sync();
    await a.db.customStatement('UPDATE expenses SET amount = 11');
    await a.stamp('expenses', soon + 4000); // older than B's edit
    await a.engine.sync();
    await b.engine.sync();
    expect((await a.q('SELECT amount FROM expenses')).single['amount'], 99);
    expect((await b.q('SELECT amount FROM expenses')).single['amount'], 99);
  });

  test('a delete reaches the other device', () async {
    final id = await a.addExpense('Tea', 50);
    await a.engine.sync();
    await b.engine.sync();
    await a.expenses.delete(id);
    await a.engine.sync();
    await b.engine.sync();
    expect(await b.q('SELECT * FROM expenses'), isEmpty);
  });

  test(
    'an edit newer than a delete brings the row back; older does not',
    () async {
      await a.addExpense('Tea', 50);
      await a.engine.sync();
      await b.engine.sync();
      // A deletes at "1000000000001" ms; B edits afterwards.
      await a.db.customStatement('DELETE FROM expenses');
      await a.db.customStatement(
        "UPDATE sync_tombstones SET deleted_at = ${soon + 1000}",
      );
      await b.db.customStatement('UPDATE expenses SET amount = 80');
      await b.stamp('expenses', soon + 2000);
      await a.engine.sync();
      await b.engine.sync(); // B's edit is later than the delete: row survives
      await a.engine.sync();
      expect((await a.q('SELECT amount FROM expenses')).single['amount'], 80);
      expect((await b.q('SELECT amount FROM expenses')).single['amount'], 80);

      // Now the reverse: delete is later than the edit.
      await a.db.customStatement('DELETE FROM expenses');
      await a.db.customStatement(
        "UPDATE sync_tombstones SET deleted_at = ${soon + 9000}",
      );
      await b.db.customStatement('UPDATE expenses SET amount = 81');
      await b.stamp('expenses', soon + 8000);
      await a.engine.sync();
      await b.engine.sync();
      expect(await b.q('SELECT * FROM expenses'), isEmpty);
    },
  );

  test(
    'groceries: a ticked line arrives with exactly one Spending entry',
    () async {
      final m = Month(2026, 12);
      final cat = await a.grocery.findOrCreateCategory('Vegetables');
      final item = await a.grocery.findOrCreateItem(
        name: 'Onion',
        categoryId: cat,
      );
      final list = await a.grocery.getOrCreateList(m);
      final line = await a.grocery.addLine(
        listId: list.id,
        itemId: item.id,
        qty: 2,
        unit: 'kg',
        estUnitPrice: 100,
      );
      await a.grocery.setBought(line, true);
      await a.engine.sync();
      await b.engine.sync();
      expect(
        await b.q(
          'SELECT i.name, l.qty, l.bought FROM grocery_lines l '
          'JOIN grocery_items i ON i.id = l.item_id',
        ),
        [
          {'name': 'Onion', 'qty': 2.0, 'bought': 1},
        ],
      );
      final spent = await b.q(
        'SELECT amount, grocery_line_id FROM expenses WHERE grocery_line_id IS NOT NULL',
      );
      expect(spent.single['amount'], 200);
      // Unticking on B removes it everywhere.
      final bLine =
          (await b.q('SELECT id FROM grocery_lines')).single['id'] as int;
      await b.grocery.setBought(bLine, false);
      await b.engine.sync();
      await a.engine.sync();
      expect(
        await a.q('SELECT * FROM expenses WHERE grocery_line_id IS NOT NULL'),
        isEmpty,
      );
    },
  );

  test(
    'the same line ticked on both devices leaves one Spending entry',
    () async {
      final m = Month(2026, 12);
      final cat = await a.grocery.findOrCreateCategory('Vegetables');
      final item = await a.grocery.findOrCreateItem(
        name: 'Onion',
        categoryId: cat,
      );
      final list = await a.grocery.getOrCreateList(m);
      final line = await a.grocery.addLine(
        listId: list.id,
        itemId: item.id,
        qty: 1,
        unit: 'kg',
        estUnitPrice: 100,
      );
      await a.engine.sync();
      await b.engine.sync();
      final bLine =
          (await b.q('SELECT id FROM grocery_lines')).single['id'] as int;
      await a.grocery.setBought(line, true);
      await b.grocery.setBought(bLine, true);
      await a.engine.sync();
      await b.engine.sync();
      await a.engine.sync();
      await b.engine.sync();
      for (final d in [a, b]) {
        expect(
          await d.q('SELECT * FROM expenses WHERE grocery_line_id IS NOT NULL'),
          hasLength(1),
          reason: 'one mirrored expense',
        );
      }
      final ua = (await a.q(
        'SELECT uid FROM expenses WHERE grocery_line_id IS NOT NULL',
      )).single['uid'];
      final ub = (await b.q(
        'SELECT uid FROM expenses WHERE grocery_line_id IS NOT NULL',
      )).single['uid'];
      expect(ua, ub);
    },
  );

  test('same-named items made on two devices become one item', () async {
    final catA = await a.grocery.findOrCreateCategory('Dairy');
    await a.grocery.findOrCreateItem(name: 'Milk', categoryId: catA);
    final catB = await b.grocery.findOrCreateCategory('Dairy');
    await b.grocery.findOrCreateItem(name: 'Milk', categoryId: catB);
    await a.engine.sync();
    await b.engine.sync();
    await a.engine.sync();
    for (final d in [a, b]) {
      expect(
        await d.q("SELECT * FROM grocery_items WHERE name = 'Milk'"),
        hasLength(1),
      );
      expect(
        await d.q("SELECT * FROM grocery_categories WHERE name = 'Dairy'"),
        hasLength(1),
      );
    }
  });

  test('replaceWithServer swaps a device onto the server copy and sends nothing back', () async {
    await a.addExpense('Real rent', 65000);
    await a.engine.sync();
    await b.addExpense('Sample junk', 1);
    await b.grocery.findOrCreateCategory('Sample group');
    final before = server.pushes;
    await b.engine.replaceWithServer();
    expect(
      (await b.q('SELECT title FROM expenses')).single['title'],
      'Real rent',
    );
    expect(
      await b.q("SELECT * FROM grocery_categories WHERE name = 'Sample group'"),
      isEmpty,
    );
    await b.engine.sync();
    expect(
      server.pushes,
      before,
      reason: 'a replaced device has nothing to send',
    );
    expect(await b.engine.hasSynced(), isTrue);
  });

  test('a name clash after a rename is skipped, not fatal', () async {
    await a.engine.sync();
    await b.engine.sync();
    // A renames Rent -> Home rent, then B (not yet synced) also renames Other -> Home rent.
    await a.db.customStatement(
      "UPDATE categories SET name = 'Home rent' WHERE name = 'Rent'",
    );
    await b.db.customStatement(
      "UPDATE categories SET name = 'Home rent' WHERE name = 'Other'",
    );
    await a.engine.sync();
    final r = await b.engine.sync();
    expect(r.skipped, 1);
  });

  group('PocketBase record id', () {
    test('is 15 characters of a-z and 2-7, and depends on table and uid', () {
      final id = PocketBaseServer.recordId('expenses', 'abc123');
      expect(id, matches(RegExp(r'^[a-z2-7]{15}$')));
      expect(PocketBaseServer.recordId('expenses', 'abc123'), id);
      expect(PocketBaseServer.recordId('bills', 'abc123'), isNot(id));
      final many = {
        for (var i = 0; i < 20000; i++)
          PocketBaseServer.recordId('expenses', 'uid$i'),
      };
      expect(many, hasLength(20000));
    });
    test('urls are tidied', () {
      expect(
        PocketBaseServer.normalizeUrl(' 100.1.2.3:8090/ '),
        'http://100.1.2.3:8090',
      );
      expect(PocketBaseServer.normalizeUrl('https://x.y'), 'https://x.y');
    });
  });
}
