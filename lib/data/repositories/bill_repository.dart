import 'package:drift/drift.dart';

import '../db/database.dart';
import '../db/month.dart';
import '../db/tables.dart';

extension BillRepeatMode on Bill {
  BillRepeat get repeatMode => BillRepeat.values[repeat];
}

class BillRepository {
  BillRepository(this._db);
  final AppDatabase _db;

  /// Bills still to pay, soonest due first. Overdue ones come first.
  Stream<List<Bill>> watchUpcoming() =>
      (_db.select(_db.bills)
            ..where((b) => b.active.equals(true))
            ..orderBy([
              (b) => OrderingTerm.asc(b.dueDate),
              (b) => OrderingTerm.asc(b.id),
            ]))
          .watch();

  /// Payments made in [m]: the expenses that were created by "mark as paid".
  Stream<List<Expense>> watchPaymentsInMonth(Month m) =>
      (_db.select(_db.expenses)
            ..where(
              (e) =>
                  e.billId.isNotNull() &
                  e.date.isBiggerOrEqualValue(m.start) &
                  e.date.isSmallerThanValue(m.end),
            )
            ..orderBy([
              (e) => OrderingTerm.desc(e.date),
              (e) => OrderingTerm.desc(e.id),
            ]))
          .watch();

  Future<int> add({
    required String name,
    required int amount,
    required int categoryId,
    required DateTime dueDate,
    String icon = 'receipt',
    BillRepeat repeat = BillRepeat.none,
  }) {
    final clean = _check(name, amount);
    final due = dayOf(dueDate);
    return _db
        .into(_db.bills)
        .insert(
          BillsCompanion.insert(
            name: clean,
            amount: amount,
            categoryId: categoryId,
            dueDate: due,
            icon: Value(icon),
            repeat: Value(repeat.index),
            dueDay: Value(due.day),
          ),
        );
  }

  Future<void> edit(
    int id, {
    required String name,
    required int amount,
    required int categoryId,
    required DateTime dueDate,
    required String icon,
    required BillRepeat repeat,
  }) async {
    final clean = _check(name, amount);
    final due = dayOf(dueDate);
    await (_db.update(_db.bills)..where((b) => b.id.equals(id))).write(
      BillsCompanion(
        name: Value(clean),
        amount: Value(amount),
        categoryId: Value(categoryId),
        dueDate: Value(due),
        dueDay: Value(due.day),
        icon: Value(icon),
        repeat: Value(repeat.index),
      ),
    );
  }

  /// Past payments stay; only the bill itself goes.
  Future<void> delete(int id) =>
      (_db.delete(_db.bills)..where((b) => b.id.equals(id))).go();

  /// Records the payment as an expense and moves the bill on.
  /// A monthly bill gets its next due date; a one-off bill is deactivated.
  /// Returns the id of the new expense.
  Future<int> markPaid(int billId, {DateTime? paidOn, int? amount}) =>
      _db.transaction(() async {
        final bill = await (_db.select(
          _db.bills,
        )..where((b) => b.id.equals(billId))).getSingle();
        final paid = dayOf(paidOn ?? DateTime.now());
        final paidAmount = amount ?? bill.amount;
        if (paidAmount <= 0) throw ArgumentError('Amount must be above zero');

        final expenseId = await _db
            .into(_db.expenses)
            .insert(
              ExpensesCompanion.insert(
                title: bill.name,
                categoryId: bill.categoryId,
                amount: paidAmount,
                date: paid,
                billId: Value(bill.id),
              ),
            );

        final monthly = bill.repeat == BillRepeat.monthly.index;
        final nextDue = dateInMonth(
          Month.fromDate(bill.dueDate).next,
          bill.dueDay,
        );
        await (_db.update(_db.bills)..where((b) => b.id.equals(bill.id))).write(
          BillsCompanion(
            lastPaidOn: Value(paid),
            dueDate: monthly ? Value(nextDue) : const Value.absent(),
            active: monthly ? const Value.absent() : const Value(false),
          ),
        );
        return expenseId;
      });

  String _check(String name, int amount) {
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('Name is empty');
    if (amount <= 0) throw ArgumentError('Amount must be above zero');
    return clean;
  }
}
