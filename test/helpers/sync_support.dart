import 'package:drift/drift.dart' show Variable;

import 'package:home_app/data/db/database.dart';
import 'package:home_app/data/repositories/expense_repository.dart';
import 'package:home_app/data/repositories/grocery_repository.dart';
import 'package:home_app/data/sync/sync_engine.dart';
import 'package:home_app/data/sync/sync_server.dart';

import '../data/db_test_helpers.dart';

/// A server in memory that behaves like the PocketBase one: it stores a row
/// per (table, uid), replaces it on push, and stamps every change.
class FakeServer implements SyncServer {
  final rows = <String, RemoteRow>{};
  int _clock = 0;
  int pushes = 0;

  @override
  Future<List<RemoteRow>> pullSince(String cursor) async =>
      rows.values.where((r) => r.updated.compareTo(cursor) >= 0).toList()
        ..sort((a, b) => a.updated.compareTo(b.updated));

  @override
  Future<void> push(List<RemoteRow> pushed, {bool expectNew = false}) async {
    pushes += pushed.length;
    for (final r in pushed) {
      rows['${r.tbl}|${r.uid}'] = RemoteRow(
        tbl: r.tbl,
        uid: r.uid,
        ts: r.ts,
        deleted: r.deleted,
        data: r.data,
        updated: (++_clock).toString().padLeft(8, '0'),
      );
    }
  }

  @override
  Future<int> countRows() async => rows.length;

  @override
  Future<String> refreshToken() async => 'token';
}

class Device {
  Device(this.server) : db = memoryDb() {
    engine = SyncEngine(db, server);
    expenses = ExpenseRepository(db);
    grocery = GroceryRepository(db);
  }
  final SyncServer server;
  final AppDatabase db;
  late final SyncEngine engine;
  late final ExpenseRepository expenses;
  late final GroceryRepository grocery;

  Future<int> category(String name) async =>
      (await db
              .customSelect(
                'SELECT id FROM categories WHERE name = ?',
                variables: [Variable.withString(name)],
              )
              .getSingle())
          .read<int>('id');

  Future<List<Map<String, Object?>>> q(String sql) async => [
    for (final r in await db.customSelect(sql).get()) r.data,
  ];

  Future<int> addExpense(
    String title,
    int amount, {
    String cat = 'Rent',
  }) async => expenses.add(
    title: title,
    categoryId: await category(cat),
    amount: amount,
    date: DateTime(2026, 12, 19),
  );

  /// Pretends the last edit of every row in [table] happened at [ts].
  Future<void> stamp(String table, int ts) =>
      db.customStatement('UPDATE $table SET updated_at = $ts');
}
