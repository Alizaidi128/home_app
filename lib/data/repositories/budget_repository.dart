import 'package:drift/drift.dart';

import '../db/database.dart';
import '../db/month.dart';

class BudgetRepository {
  BudgetRepository(this._db);
  final AppDatabase _db;

  /// The budget for [m]: its own row, else the latest earlier month's, else null.
  Stream<int?> watchFor(Month m) =>
      (_db.select(_db.budgets)
            ..where(
              (b) =>
                  b.year.isSmallerThanValue(m.year) |
                  (b.year.equals(m.year) &
                      b.month.isSmallerOrEqualValue(m.month)),
            )
            ..orderBy([
              (b) => OrderingTerm.desc(b.year),
              (b) => OrderingTerm.desc(b.month),
            ])
            ..limit(1))
          .watchSingleOrNull()
          .map((b) => b?.amount);

  /// Every budget row, for working out each month's saving.
  Stream<List<Budget>> watchAll() => _db.select(_db.budgets).watch();

  /// Sets the budget from [m] onward (later months inherit it until changed).
  Future<void> setFor(Month m, int amount) {
    if (amount < 0) throw ArgumentError('Budget cannot be negative');
    return _db
        .into(_db.budgets)
        .insert(
          BudgetsCompanion.insert(year: m.year, month: m.month, amount: amount),
          onConflict: DoUpdate(
            (_) => BudgetsCompanion(amount: Value(amount)),
            target: [_db.budgets.year, _db.budgets.month],
          ),
        );
  }
}
