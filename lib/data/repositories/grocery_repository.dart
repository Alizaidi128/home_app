import 'package:drift/drift.dart';

import '../db/database.dart';
import '../db/month.dart';

/// A list line with its item and group, ready to show.
class GroceryLineView {
  const GroceryLineView(this.line, this.item, this.category);
  final GroceryLine line;
  final GroceryItem item;
  final GroceryCategory category;

  /// Estimate for the whole line (qty x estimated price per unit).
  int get estimatedTotal => (line.qty * line.estUnitPrice).round();

  /// What the line really cost if known, else the estimate.
  int get effectiveTotal => line.actualPaid ?? estimatedTotal;

  /// Price per unit actually paid, or null until an amount is entered.
  int? get actualUnitPrice {
    final paid = line.actualPaid;
    if (paid == null || line.qty <= 0) return null;
    return (paid / line.qty).round();
  }
}

/// An item with its group, as the rate list shows it.
class RateRow {
  const RateRow(this.item, this.category);
  final GroceryItem item;
  final GroceryCategory category;

  bool get hasRate => item.rate != null;

  /// Whole days since the rate was set, or null if it never was.
  int? ageInDays(DateTime now) {
    final on = item.rateUpdatedOn;
    if (on == null) return null;
    final today = DateTime.utc(now.year, now.month, now.day);
    final then = DateTime.utc(on.year, on.month, on.day);
    return today.difference(then).inDays;
  }

  /// A rate older than [staleAfterDays] is worth re-checking at the market.
  bool isStale(DateTime now) => (ageInDays(now) ?? 0) >= staleAfterDays;
}

/// After this many days a rate is shown as "old".
const staleAfterDays = 60;

/// Live totals for one list.
class GroceryTotals {
  const GroceryTotals({
    required this.estimated,
    required this.actual,
    required this.boughtCount,
    required this.lineCount,
  });

  factory GroceryTotals.of(List<GroceryLineView> lines) {
    var estimated = 0, actual = 0, bought = 0;
    for (final l in lines) {
      estimated += l.estimatedTotal;
      if (l.line.bought) {
        bought++;
        actual += l.effectiveTotal;
      }
    }
    return GroceryTotals(
      estimated: estimated,
      actual: actual,
      boughtCount: bought,
      lineCount: lines.length,
    );
  }

  /// Sum of estimates over every line.
  final int estimated;

  /// Sum over bought lines of actual paid (or the estimate when not entered).
  final int actual;
  final int boughtCount;
  final int lineCount;
}

class GroceryRepository {
  GroceryRepository(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;
  final AppDatabase _db;
  final DateTime Function() _clock;

  // ---- groups and the item catalogue ----

  Stream<List<GroceryCategory>> watchCategories() =>
      (_db.select(_db.groceryCategories)..orderBy([
            (c) => OrderingTerm.asc(c.sortOrder),
            (c) => OrderingTerm.asc(c.id),
          ]))
          .watch();

  /// Finds a group by name (ignoring case) or creates it.
  Future<int> findOrCreateCategory(String name) async {
    final clean = _clean(name, 'Group name');
    return _db.transaction(() async {
      final hit =
          await (_db.select(_db.groceryCategories)
                ..where((c) => c.name.lower().equals(clean.toLowerCase())))
              .getSingleOrNull();
      if (hit != null) return hit.id;
      final maxOrder = _db.groceryCategories.sortOrder.max();
      final top = await (_db.selectOnly(
        _db.groceryCategories,
      )..addColumns([maxOrder])).map((r) => r.read(maxOrder)).getSingle();
      return _db
          .into(_db.groceryCategories)
          .insert(
            GroceryCategoriesCompanion.insert(
              name: clean,
              sortOrder: Value((top ?? -1) + 1),
            ),
          );
    });
  }

  /// Visible items whose name contains [query] (ignoring case), A to Z.
  Future<List<GroceryItem>> searchItems(String query, {int limit = 30}) {
    final q = query.trim().toLowerCase();
    return (_db.select(_db.groceryItems)
          ..where((i) => i.name.lower().like('%$q%') & i.archived.equals(false))
          ..orderBy([(i) => OrderingTerm.asc(i.name)])
          ..limit(limit))
        .get();
  }

  /// Typing a new item is allowed: returns the existing item with this name
  /// (ignoring case) or creates it in [categoryId]. An item that was hidden
  /// comes back.
  Future<GroceryItem> findOrCreateItem({
    required String name,
    required int categoryId,
    String defaultUnit = '',
  }) async {
    final clean = _clean(name, 'Item name');
    return _db.transaction(() async {
      final hit =
          await (_db.select(_db.groceryItems)
                ..where((i) => i.name.lower().equals(clean.toLowerCase())))
              .getSingleOrNull();
      if (hit != null) {
        if (!hit.archived) return hit;
        await (_db.update(_db.groceryItems)..where((i) => i.id.equals(hit.id)))
            .write(const GroceryItemsCompanion(archived: Value(false)));
        return (_db.select(
          _db.groceryItems,
        )..where((i) => i.id.equals(hit.id))).getSingle();
      }
      final id = await _db
          .into(_db.groceryItems)
          .insert(
            GroceryItemsCompanion.insert(
              name: clean,
              categoryId: categoryId,
              defaultUnit: Value(defaultUnit.trim()),
            ),
          );
      return (_db.select(
        _db.groceryItems,
      )..where((i) => i.id.equals(id))).getSingle();
    });
  }

  // ---- monthly lists ----

  Future<GroceryList> getOrCreateList(Month m) async {
    return _db.transaction(() async {
      final q = _db.select(_db.groceryLists)
        ..where((l) => l.year.equals(m.year) & l.month.equals(m.month));
      final hit = await q.getSingleOrNull();
      if (hit != null) return hit;
      await _db
          .into(_db.groceryLists)
          .insert(GroceryListsCompanion.insert(year: m.year, month: m.month));
      return q.getSingle();
    });
  }

  /// The month's list, or null while nothing has been added to it yet.
  /// Browsing months never creates lists; adding or copying does.
  Stream<GroceryList?> watchList(Month m) =>
      (_db.select(_db.groceryLists)
            ..where((l) => l.year.equals(m.year) & l.month.equals(m.month)))
          .watchSingleOrNull();

  Stream<List<GroceryLineView>> watchLines(int listId) {
    final q =
        _db.select(_db.groceryLines).join([
            innerJoin(
              _db.groceryItems,
              _db.groceryItems.id.equalsExp(_db.groceryLines.itemId),
            ),
            innerJoin(
              _db.groceryCategories,
              _db.groceryCategories.id.equalsExp(_db.groceryItems.categoryId),
            ),
          ])
          ..where(_db.groceryLines.listId.equals(listId))
          ..orderBy([
            OrderingTerm.asc(_db.groceryCategories.sortOrder),
            OrderingTerm.asc(_db.groceryItems.name),
            OrderingTerm.asc(_db.groceryLines.id),
          ]);
    return q.watch().map(
      (rows) => [
        for (final r in rows)
          GroceryLineView(
            r.readTable(_db.groceryLines),
            r.readTable(_db.groceryItems),
            r.readTable(_db.groceryCategories),
          ),
      ],
    );
  }

  /// Adds an item to a list. Quantity, unit and estimate default to what the
  /// rate list says: its usual quantity, unit and current rate.
  Future<int> addLine({
    required int listId,
    required int itemId,
    double? qty,
    String? unit,
    int? estUnitPrice,
    String? store,
    String? notes,
  }) async {
    final item = await (_db.select(
      _db.groceryItems,
    )..where((i) => i.id.equals(itemId))).getSingle();
    final amount = qty ?? item.usualQty ?? 1;
    if (amount <= 0) throw ArgumentError('Quantity must be above zero');
    return _db
        .into(_db.groceryLines)
        .insert(
          GroceryLinesCompanion.insert(
            listId: listId,
            itemId: itemId,
            qty: Value(amount),
            unit: Value(unit ?? item.defaultUnit),
            estUnitPrice: Value(estUnitPrice ?? item.rate ?? 0),
            store: Value(_blankToNull(store)),
            notes: Value(_blankToNull(notes)),
          ),
        );
  }

  Future<void> editLine(
    int lineId, {
    required double qty,
    required String unit,
    required int estUnitPrice,
    String? store,
    String? notes,
  }) async {
    if (qty <= 0) throw ArgumentError('Quantity must be above zero');
    if (estUnitPrice < 0) throw ArgumentError('Price cannot be negative');
    await _db.transaction(() async {
      await (_db.update(
        _db.groceryLines,
      )..where((l) => l.id.equals(lineId))).write(
        GroceryLinesCompanion(
          qty: Value(qty),
          unit: Value(unit.trim()),
          estUnitPrice: Value(estUnitPrice),
          store: Value(_blankToNull(store)),
          notes: Value(_blankToNull(notes)),
        ),
      );
      await _syncExpense(lineId);
    });
  }

  /// Ticks or unticks a line, optionally recording what was actually paid.
  /// A ticked line is mirrored in Spending as a Groceries expense; unticking
  /// removes it. The item's rate is never changed here: the screen offers to
  /// update it.
  Future<void> setBought(int lineId, bool bought, {int? actualPaid}) =>
      _db.transaction(() async {
        await (_db.update(
          _db.groceryLines,
        )..where((l) => l.id.equals(lineId))).write(
          GroceryLinesCompanion(
            bought: Value(bought),
            actualPaid: actualPaid == null
                ? const Value.absent()
                : Value(actualPaid),
          ),
        );
        await _syncExpense(lineId);
      });

  /// Ticks (or unticks) every line of a list in one go.
  Future<void> setAllBought(int listId, bool bought) =>
      _db.transaction(() async {
        await (_db.update(_db.groceryLines)
              ..where((l) => l.listId.equals(listId)))
            .write(GroceryLinesCompanion(bought: Value(bought)));
        final ids = await (_db.select(
          _db.groceryLines,
        )..where((l) => l.listId.equals(listId))).map((l) => l.id).get();
        for (final id in ids) {
          await _syncExpense(id);
        }
      });

  /// Sets or clears (null) the amount actually paid for a line.
  Future<void> setActualPaid(int lineId, int? actualPaid) {
    if (actualPaid != null && actualPaid < 0) {
      throw ArgumentError('Amount cannot be negative');
    }
    return _db.transaction(() async {
      await (_db.update(_db.groceryLines)..where((l) => l.id.equals(lineId)))
          .write(GroceryLinesCompanion(actualPaid: Value(actualPaid)));
      await _syncExpense(lineId);
    });
  }

  Future<void> deleteLine(int lineId) => _db.transaction(() async {
    await (_db.delete(
      _db.expenses,
    )..where((e) => e.groceryLineId.equals(lineId))).go();
    await (_db.delete(
      _db.groceryLines,
    )..where((l) => l.id.equals(lineId))).go();
  });

  /// Makes Spending match every ticked line. Used once when upgrading a
  /// database that was made before ticked lines counted as spending.
  Future<void> syncAllBought() => _db.transaction(() async {
    final ids = await (_db.select(
      _db.groceryLines,
    )..where((l) => l.bought.equals(true))).map((l) => l.id).get();
    for (final id in ids) {
      await _syncExpense(id);
    }
  });

  /// Keeps the Spending row of one line in step with the line: present and
  /// priced while ticked, gone otherwise. Run inside a transaction. A line
  /// with nothing to price (no actual paid, no estimate) adds no expense.
  /// Only the amount and title follow the line afterwards, so a category or
  /// date changed in Spending is kept.
  Future<void> _syncExpense(int lineId) async {
    final line = await (_db.select(
      _db.groceryLines,
    )..where((l) => l.id.equals(lineId))).getSingleOrNull();
    final existing = await (_db.select(
      _db.expenses,
    )..where((e) => e.groceryLineId.equals(lineId))).getSingleOrNull();
    final amount = line == null || !line.bought
        ? 0
        : line.actualPaid ?? (line.qty * line.estUnitPrice).round();
    if (line == null || amount <= 0) {
      if (existing != null) {
        await (_db.delete(
          _db.expenses,
        )..where((e) => e.id.equals(existing.id))).go();
      }
      return;
    }
    final item = await (_db.select(
      _db.groceryItems,
    )..where((i) => i.id.equals(line.itemId))).getSingle();
    if (existing != null) {
      await (_db.update(
        _db.expenses,
      )..where((e) => e.id.equals(existing.id))).write(
        ExpensesCompanion(amount: Value(amount), title: Value(item.name)),
      );
      return;
    }
    final list = await (_db.select(
      _db.groceryLists,
    )..where((l) => l.id.equals(line.listId))).getSingle();
    await _db
        .into(_db.expenses)
        .insert(
          ExpensesCompanion.insert(
            title: item.name,
            categoryId: await _groceriesCategoryId(),
            amount: amount,
            date: _expenseDate(Month(list.year, list.month)),
            groceryLineId: Value(lineId),
          ),
        );
  }

  /// The "Groceries" spending category, or the first one if it was renamed.
  Future<int> _groceriesCategoryId() async {
    final all =
        await (_db.select(_db.categories)
              ..where((c) => c.archived.equals(false))
              ..orderBy([(c) => OrderingTerm.asc(c.sortOrder)]))
            .get();
    return all
        .firstWhere((c) => c.name == 'Groceries', orElse: () => all.first)
        .id;
  }

  /// Today when the list's month is the current one, else the nearest day of
  /// that month, so the expense lands in the month the list belongs to.
  DateTime _expenseDate(Month m) {
    final today = dayOf(_clock());
    if (today.isBefore(m.start)) return m.start;
    if (!today.isBefore(m.end)) {
      return DateTime(m.year, m.month, m.daysInMonth);
    }
    return today;
  }

  // ---- the rate list ----

  /// Every visible item with its group, in group order then A to Z.
  Stream<List<RateRow>> watchRateList() {
    final q =
        _db.select(_db.groceryItems).join([
            innerJoin(
              _db.groceryCategories,
              _db.groceryCategories.id.equalsExp(_db.groceryItems.categoryId),
            ),
          ])
          ..where(_db.groceryItems.archived.equals(false))
          ..orderBy([
            OrderingTerm.asc(_db.groceryCategories.sortOrder),
            OrderingTerm.asc(_db.groceryCategories.id),
            OrderingTerm.asc(_db.groceryItems.name),
          ]);
    return q.watch().map(
      (rows) => [
        for (final r in rows)
          RateRow(
            r.readTable(_db.groceryItems),
            r.readTable(_db.groceryCategories),
          ),
      ],
    );
  }

  /// Sets the item's rate (price per [unit], default the item's own unit) as
  /// of [on]. A null [price] clears it. A changed price is added to the
  /// item's price history.
  Future<void> setRate(
    int itemId, {
    required int? price,
    required DateTime on,
    String? unit,
  }) => _db.transaction(() async {
    if (price != null && price < 0) {
      throw ArgumentError('Price cannot be negative');
    }
    final item = await (_db.select(
      _db.groceryItems,
    )..where((i) => i.id.equals(itemId))).getSingle();
    final newUnit = unit == null ? item.defaultUnit : unit.trim();
    final day = DateTime(on.year, on.month, on.day);
    await (_db.update(
      _db.groceryItems,
    )..where((i) => i.id.equals(itemId))).write(
      GroceryItemsCompanion(
        defaultUnit: Value(newUnit),
        rate: Value(price),
        rateUpdatedOn: Value(price == null ? null : day),
      ),
    );
    if (price != null && (price != item.rate || newUnit != item.defaultUnit)) {
      await _db
          .into(_db.groceryPrices)
          .insert(
            GroceryPricesCompanion.insert(
              itemId: itemId,
              price: price,
              unit: Value(newUnit),
              date: day,
            ),
          );
    }
  });

  /// Price history of an item, newest first.
  Stream<List<GroceryPrice>> watchPriceHistory(int itemId) =>
      (_db.select(_db.groceryPrices)
            ..where((p) => p.itemId.equals(itemId))
            ..orderBy([
              (p) => OrderingTerm.desc(p.date),
              (p) => OrderingTerm.desc(p.id),
            ]))
          .watch();

  /// Renames, regroups or re-units an item. Names stay unique (ignoring case).
  Future<void> updateItem(
    int itemId, {
    required String name,
    required int categoryId,
    required String unit,
    double? usualQty,
  }) => _db.transaction(() async {
    final clean = _clean(name, 'Item name');
    if (usualQty != null && usualQty <= 0) {
      throw ArgumentError('Usual quantity must be above zero');
    }
    final clash =
        await (_db.select(_db.groceryItems)..where(
              (i) =>
                  i.name.lower().equals(clean.toLowerCase()) &
                  i.id.equals(itemId).not(),
            ))
            .getSingleOrNull();
    if (clash != null) {
      throw ArgumentError('There is already an item called "${clash.name}"');
    }
    await (_db.update(
      _db.groceryItems,
    )..where((i) => i.id.equals(itemId))).write(
      GroceryItemsCompanion(
        name: Value(clean),
        categoryId: Value(categoryId),
        defaultUnit: Value(unit.trim()),
        usualQty: Value(usualQty),
      ),
    );
  });

  /// Removes an item. If any list uses it, it is hidden instead so past
  /// lists stay intact. Returns true when it was really deleted.
  Future<bool> removeItem(int itemId) => _db.transaction(() async {
    final used =
        await (_db.select(_db.groceryLines)
              ..where((l) => l.itemId.equals(itemId))
              ..limit(1))
            .get();
    if (used.isNotEmpty) {
      await (_db.update(_db.groceryItems)..where((i) => i.id.equals(itemId)))
          .write(const GroceryItemsCompanion(archived: Value(true)));
      return false;
    }
    await (_db.delete(
      _db.groceryItems,
    )..where((i) => i.id.equals(itemId))).go();
    return true;
  });

  // ---- group management ----

  Future<void> renameCategory(int id, String name) async {
    final clean = _clean(name, 'Group name');
    final clash =
        await (_db.select(_db.groceryCategories)..where(
              (c) =>
                  c.name.lower().equals(clean.toLowerCase()) &
                  c.id.equals(id).not(),
            ))
            .getSingleOrNull();
    if (clash != null) {
      throw ArgumentError('There is already a group called "${clash.name}"');
    }
    await (_db.update(_db.groceryCategories)..where((c) => c.id.equals(id)))
        .write(GroceryCategoriesCompanion(name: Value(clean)));
  }

  /// Deletes a group only when no item (even a hidden one) is in it.
  Future<bool> deleteCategoryIfEmpty(int id) => _db.transaction(() async {
    final inside =
        await (_db.select(_db.groceryItems)
              ..where((i) => i.categoryId.equals(id))
              ..limit(1))
            .get();
    if (inside.isNotEmpty) return false;
    await (_db.delete(
      _db.groceryCategories,
    )..where((c) => c.id.equals(id))).go();
    return true;
  });

  /// Saves the group order: [orderedIds] first to last.
  Future<void> reorderCategories(List<int> orderedIds) =>
      _db.transaction(() async {
        for (final (i, id) in orderedIds.indexed) {
          await (_db.update(_db.groceryCategories)
                ..where((c) => c.id.equals(id)))
              .write(GroceryCategoriesCompanion(sortOrder: Value(i)));
        }
      });

  /// How many items each group holds (hidden ones excluded), by group id.
  Future<Map<int, int>> itemCountsByCategory() async {
    final items = await (_db.select(
      _db.groceryItems,
    )..where((i) => i.archived.equals(false))).get();
    final counts = <int, int>{};
    for (final i in items) {
      counts[i.categoryId] = (counts[i.categoryId] ?? 0) + 1;
    }
    return counts;
  }

  /// Fills [target]'s list with every item that has a usual quantity, at its
  /// usual quantity, unit and current rate. Items already on the list are
  /// skipped. Returns how many lines were added.
  Future<int> fillFromUsualList(Month target) => _db.transaction(() async {
    final list = await getOrCreateList(target);
    final existing =
        (await (_db.select(
              _db.groceryLines,
            )..where((l) => l.listId.equals(list.id))).get())
            .map((l) => l.itemId)
            .toSet();
    final usual = await (_db.select(
      _db.groceryItems,
    )..where((i) => i.archived.equals(false) & i.usualQty.isNotNull())).get();
    var added = 0;
    for (final item in usual) {
      if (existing.contains(item.id)) continue;
      await _db
          .into(_db.groceryLines)
          .insert(
            GroceryLinesCompanion.insert(
              listId: list.id,
              itemId: item.id,
              qty: Value(item.usualQty!),
              unit: Value(item.defaultUnit),
              estUnitPrice: Value(item.rate ?? 0),
            ),
          );
      added++;
    }
    return added;
  });

  /// True when at least one item has a usual quantity.
  Future<bool> hasUsualList() async =>
      (await (_db.select(_db.groceryItems)
                ..where(
                  (i) => i.archived.equals(false) & i.usualQty.isNotNull(),
                )
                ..limit(1))
              .get())
          .isNotEmpty;

  /// Copies the lines of the most recent earlier list into [target]'s list,
  /// as not bought and with no amount paid. Estimates are refreshed from the
  /// item's current rate when it has one. Items already on the target list are skipped.
  /// Returns how many lines were copied.
  Future<int> copyFromPreviousMonth(Month target) => _db.transaction(() async {
    final to = await getOrCreateList(target);

    final earlier =
        await (_db.select(_db.groceryLists)
              ..where(
                (l) =>
                    l.year.isSmallerThanValue(target.year) |
                    (l.year.equals(target.year) &
                        l.month.isSmallerThanValue(target.month)),
              )
              ..orderBy([
                (l) => OrderingTerm.desc(l.year),
                (l) => OrderingTerm.desc(l.month),
              ]))
            .get();

    for (final source in earlier) {
      final lines = await (_db.select(
        _db.groceryLines,
      )..where((l) => l.listId.equals(source.id))).get();
      if (lines.isEmpty) continue;

      final existing =
          (await (_db.select(
                _db.groceryLines,
              )..where((l) => l.listId.equals(to.id))).get())
              .map((l) => l.itemId)
              .toSet();
      final items = {
        for (final i in await _db.select(_db.groceryItems).get()) i.id: i,
      };

      var copied = 0;
      for (final l in lines) {
        if (existing.contains(l.itemId)) continue;
        await _db
            .into(_db.groceryLines)
            .insert(
              GroceryLinesCompanion.insert(
                listId: to.id,
                itemId: l.itemId,
                qty: Value(l.qty),
                unit: Value(l.unit),
                estUnitPrice: Value(items[l.itemId]?.rate ?? l.estUnitPrice),
                store: Value(l.store),
                notes: Value(l.notes),
              ),
            );
        copied++;
      }
      return copied;
    }
    return 0;
  });

  String _clean(String s, String what) {
    final t = s.trim();
    if (t.isEmpty) throw ArgumentError('$what is empty');
    return t;
  }
}

String? _blankToNull(String? s) {
  final t = s?.trim();
  return (t == null || t.isEmpty) ? null : t;
}
