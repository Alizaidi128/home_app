import 'package:drift/drift.dart';

import '../db/database.dart';
import '../db/month.dart';

class ExpenseWithCategory {
  const ExpenseWithCategory(this.expense, this.category);
  final Expense expense;
  final Category category;
}

class ExpenseRepository {
  ExpenseRepository(this._db);
  final AppDatabase _db;

  JoinedSelectStatement<HasResultSet, dynamic> _inMonth(Month m) =>
      _db.select(_db.expenses).join([
        innerJoin(
          _db.categories,
          _db.categories.id.equalsExp(_db.expenses.categoryId),
        ),
      ])..where(
        _db.expenses.date.isBiggerOrEqualValue(m.start) &
            _db.expenses.date.isSmallerThanValue(m.end),
      );

  /// Newest first (by date, then by entry order).
  Stream<List<ExpenseWithCategory>> watchMonth(Month m) {
    final q = _inMonth(m)
      ..orderBy([
        OrderingTerm.desc(_db.expenses.date),
        OrderingTerm.desc(_db.expenses.id),
      ]);
    return q.watch().map(
      (rows) => [
        for (final r in rows)
          ExpenseWithCategory(
            r.readTable(_db.expenses),
            r.readTable(_db.categories),
          ),
      ],
    );
  }

  /// The latest [limit] expenses of any month, newest first.
  Stream<List<ExpenseWithCategory>> watchRecent({int limit = 4}) {
    final q =
        _db.select(_db.expenses).join([
            innerJoin(
              _db.categories,
              _db.categories.id.equalsExp(_db.expenses.categoryId),
            ),
          ])
          ..orderBy([
            OrderingTerm.desc(_db.expenses.date),
            OrderingTerm.desc(_db.expenses.id),
          ])
          ..limit(limit);
    return q.watch().map(
      (rows) => [
        for (final r in rows)
          ExpenseWithCategory(
            r.readTable(_db.expenses),
            r.readTable(_db.categories),
          ),
      ],
    );
  }

  /// Every expense of every month, newest first.
  Stream<List<ExpenseWithCategory>> watchAll() {
    final q =
        _db.select(_db.expenses).join([
          innerJoin(
            _db.categories,
            _db.categories.id.equalsExp(_db.expenses.categoryId),
          ),
        ])..orderBy([
          OrderingTerm.desc(_db.expenses.date),
          OrderingTerm.desc(_db.expenses.id),
        ]);
    return q.watch().map(
      (rows) => [
        for (final r in rows)
          ExpenseWithCategory(
            r.readTable(_db.expenses),
            r.readTable(_db.categories),
          ),
      ],
    );
  }

  /// Total spent in each month that has any spending.
  Stream<Map<Month, int>> watchTotalsByMonth() {
    final q = _db.selectOnly(_db.expenses)
      ..addColumns([_db.expenses.date, _db.expenses.amount]);
    return q.watch().map((rows) {
      final out = <Month, int>{};
      for (final r in rows) {
        final m = Month.fromDate(r.read(_db.expenses.date)!);
        out[m] = (out[m] ?? 0) + r.read(_db.expenses.amount)!;
      }
      return out;
    });
  }

  Stream<int> watchMonthTotal(Month m) {
    final total = _db.expenses.amount.sum();
    final q = _db.selectOnly(_db.expenses)
      ..addColumns([total])
      ..where(
        _db.expenses.date.isBiggerOrEqualValue(m.start) &
            _db.expenses.date.isSmallerThanValue(m.end),
      );
    return q.map((r) => r.read(total) ?? 0).watchSingle();
  }

  /// Spent per category id for the month (categories with no spend are absent).
  Stream<Map<int, int>> watchTotalsByCategory(Month m) {
    final total = _db.expenses.amount.sum();
    final q = _db.selectOnly(_db.expenses)
      ..addColumns([_db.expenses.categoryId, total])
      ..where(
        _db.expenses.date.isBiggerOrEqualValue(m.start) &
            _db.expenses.date.isSmallerThanValue(m.end),
      )
      ..groupBy([_db.expenses.categoryId]);
    return q.watch().map(
      (rows) => {
        for (final r in rows)
          r.read(_db.expenses.categoryId)!: r.read(total) ?? 0,
      },
    );
  }

  Future<Expense?> getById(int id) => (_db.select(
    _db.expenses,
  )..where((e) => e.id.equals(id))).getSingleOrNull();

  Future<int> add({
    required String title,
    required int categoryId,
    required int amount,
    required DateTime date,
    String? note,
  }) {
    final clean = _check(title, amount);
    return _db
        .into(_db.expenses)
        .insert(
          ExpensesCompanion.insert(
            title: clean,
            categoryId: categoryId,
            amount: amount,
            date: dayOf(date),
            note: Value(_blankToNull(note)),
          ),
        );
  }

  Future<void> edit(
    int id, {
    required String title,
    required int categoryId,
    required int amount,
    required DateTime date,
    String? note,
  }) async {
    final clean = _check(title, amount);
    await (_db.update(_db.expenses)..where((e) => e.id.equals(id))).write(
      ExpensesCompanion(
        title: Value(clean),
        categoryId: Value(categoryId),
        amount: Value(amount),
        date: Value(dayOf(date)),
        note: Value(_blankToNull(note)),
      ),
    );
  }

  Future<void> delete(int id) =>
      (_db.delete(_db.expenses)..where((e) => e.id.equals(id))).go();

  String _check(String title, int amount) {
    final clean = title.trim();
    if (clean.isEmpty) throw ArgumentError('Title is empty');
    if (amount <= 0) throw ArgumentError('Amount must be above zero');
    return clean;
  }
}

String? _blankToNull(String? s) {
  final t = s?.trim();
  return (t == null || t.isEmpty) ? null : t;
}
