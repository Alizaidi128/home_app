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
}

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
  GroceryRepository(this._db);
  final AppDatabase _db;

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
      final hit = await (_db.select(_db.groceryCategories)
            ..where((c) => c.name.lower().equals(clean.toLowerCase())))
          .getSingleOrNull();
      if (hit != null) return hit.id;
      final maxOrder = _db.groceryCategories.sortOrder.max();
      final top = await (_db.selectOnly(_db.groceryCategories)
            ..addColumns([maxOrder]))
          .map((r) => r.read(maxOrder))
          .getSingle();
      return _db.into(_db.groceryCategories).insert(
        GroceryCategoriesCompanion.insert(
          name: clean,
          sortOrder: Value((top ?? -1) + 1),
        ),
      );
    });
  }

  /// Items whose name contains [query] (ignoring case), A to Z.
  Future<List<GroceryItem>> searchItems(String query, {int limit = 30}) {
    final q = query.trim().toLowerCase();
    return (_db.select(_db.groceryItems)
          ..where((i) => i.name.lower().like('%$q%'))
          ..orderBy([(i) => OrderingTerm.asc(i.name)])
          ..limit(limit))
        .get();
  }

  /// Typing a new item is allowed: returns the existing item with this name
  /// (ignoring case) or creates it in [categoryId].
  Future<GroceryItem> findOrCreateItem({
    required String name,
    required int categoryId,
    String defaultUnit = '',
  }) async {
    final clean = _clean(name, 'Item name');
    return _db.transaction(() async {
      final hit = await (_db.select(_db.groceryItems)
            ..where((i) => i.name.lower().equals(clean.toLowerCase())))
          .getSingleOrNull();
      if (hit != null) return hit;
      final id = await _db.into(_db.groceryItems).insert(
        GroceryItemsCompanion.insert(
          name: clean,
          categoryId: categoryId,
          defaultUnit: Value(defaultUnit.trim()),
        ),
      );
      return (_db.select(_db.groceryItems)..where((i) => i.id.equals(id)))
          .getSingle();
    });
  }

  // ---- monthly lists ----

  Future<GroceryList> getOrCreateList(Month m) async {
    return _db.transaction(() async {
      final q = _db.select(_db.groceryLists)
        ..where((l) => l.year.equals(m.year) & l.month.equals(m.month));
      final hit = await q.getSingleOrNull();
      if (hit != null) return hit;
      await _db.into(_db.groceryLists).insert(
        GroceryListsCompanion.insert(year: m.year, month: m.month),
      );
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
    final q = _db.select(_db.groceryLines).join([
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

  /// Adds an item to a list. Unit and estimate default to what the item
  /// remembers (its default unit and the last price paid).
  Future<int> addLine({
    required int listId,
    required int itemId,
    double qty = 1,
    String? unit,
    int? estUnitPrice,
    String? store,
    String? notes,
  }) async {
    if (qty <= 0) throw ArgumentError('Quantity must be above zero');
    final item = await (_db.select(
      _db.groceryItems,
    )..where((i) => i.id.equals(itemId))).getSingle();
    return _db.into(_db.groceryLines).insert(
      GroceryLinesCompanion.insert(
        listId: listId,
        itemId: itemId,
        qty: Value(qty),
        unit: Value(unit ?? item.defaultUnit),
        estUnitPrice: Value(estUnitPrice ?? item.lastUnitPrice ?? 0),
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
    await (_db.update(_db.groceryLines)..where((l) => l.id.equals(lineId)))
        .write(
      GroceryLinesCompanion(
        qty: Value(qty),
        unit: Value(unit.trim()),
        estUnitPrice: Value(estUnitPrice),
        store: Value(_blankToNull(store)),
        notes: Value(_blankToNull(notes)),
      ),
    );
  }

  /// Ticks or unticks a line. Ticking with [actualPaid] also remembers the
  /// price per unit on the item for next time.
  Future<void> setBought(int lineId, bool bought, {int? actualPaid}) =>
      _db.transaction(() async {
        final line = await (_db.select(
          _db.groceryLines,
        )..where((l) => l.id.equals(lineId))).getSingle();
        await (_db.update(_db.groceryLines)..where((l) => l.id.equals(lineId)))
            .write(
          GroceryLinesCompanion(
            bought: Value(bought),
            actualPaid: actualPaid == null
                ? const Value.absent()
                : Value(actualPaid),
          ),
        );
        if (bought && actualPaid != null) {
          await _rememberPrice(line, actualPaid);
        }
      });

  /// Sets or clears (null) the amount actually paid for a line.
  Future<void> setActualPaid(int lineId, int? actualPaid) =>
      _db.transaction(() async {
        if (actualPaid != null && actualPaid < 0) {
          throw ArgumentError('Amount cannot be negative');
        }
        final line = await (_db.select(
          _db.groceryLines,
        )..where((l) => l.id.equals(lineId))).getSingle();
        await (_db.update(_db.groceryLines)..where((l) => l.id.equals(lineId)))
            .write(GroceryLinesCompanion(actualPaid: Value(actualPaid)));
        if (actualPaid != null) await _rememberPrice(line, actualPaid);
      });

  Future<void> deleteLine(int lineId) =>
      (_db.delete(_db.groceryLines)..where((l) => l.id.equals(lineId))).go();

  Future<void> _rememberPrice(GroceryLine line, int actualPaid) async {
    if (line.qty <= 0) return;
    final perUnit = (actualPaid / line.qty).round();
    await (_db.update(_db.groceryItems)..where((i) => i.id.equals(line.itemId)))
        .write(GroceryItemsCompanion(lastUnitPrice: Value(perUnit)));
  }

  /// Copies the lines of the most recent earlier list into [target]'s list,
  /// as not bought and with no amount paid. Estimates are refreshed from the
  /// last price paid when known. Items already on the target list are skipped.
  /// Returns how many lines were copied.
  Future<int> copyFromPreviousMonth(Month target) => _db.transaction(() async {
        final to = await getOrCreateList(target);

        final earlier = await (_db.select(_db.groceryLists)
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

          final existing = (await (_db.select(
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
            await _db.into(_db.groceryLines).insert(
              GroceryLinesCompanion.insert(
                listId: to.id,
                itemId: l.itemId,
                qty: Value(l.qty),
                unit: Value(l.unit),
                estUnitPrice: Value(
                  items[l.itemId]?.lastUnitPrice ?? l.estUnitPrice,
                ),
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
