import 'package:drift/drift.dart';

import '../db/database.dart';

class CategoryRepository {
  CategoryRepository(this._db);
  final AppDatabase _db;

  Stream<List<Category>> watchActive() =>
      (_db.select(_db.categories)
            ..where((c) => c.archived.equals(false))
            ..orderBy([
              (c) => OrderingTerm.asc(c.sortOrder),
              (c) => OrderingTerm.asc(c.id),
            ]))
          .watch();

  /// Including archived ones, for looking up names of old expenses.
  Stream<List<Category>> watchAll() =>
      (_db.select(_db.categories)..orderBy([
            (c) => OrderingTerm.asc(c.sortOrder),
            (c) => OrderingTerm.asc(c.id),
          ]))
          .watch();

  Future<List<Category>> getAll() =>
      (_db.select(_db.categories)..orderBy([
            (c) => OrderingTerm.asc(c.sortOrder),
            (c) => OrderingTerm.asc(c.id),
          ]))
          .get();

  /// Adds a category, or brings back an archived one with the same name.
  Future<int> add({
    required String name,
    String icon = 'ellipsis',
    int colorIndex = 0,
  }) async {
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('Category name is empty');
    return _db.transaction(() async {
      final existing =
          await (_db.select(_db.categories)
                ..where((c) => c.name.lower().equals(clean.toLowerCase())))
              .getSingleOrNull();
      if (existing != null) {
        await (_db.update(_db.categories)
              ..where((c) => c.id.equals(existing.id)))
            .write(const CategoriesCompanion(archived: Value(false)));
        return existing.id;
      }
      final maxOrder = _db.categories.sortOrder.max();
      final top = await (_db.selectOnly(
        _db.categories,
      )..addColumns([maxOrder])).map((r) => r.read(maxOrder)).getSingle();
      return _db
          .into(_db.categories)
          .insert(
            CategoriesCompanion.insert(
              name: clean,
              icon: Value(icon),
              colorIndex: Value(colorIndex),
              sortOrder: Value((top ?? -1) + 1),
            ),
          );
    });
  }

  Future<void> edit(
    int id, {
    String? name,
    String? icon,
    int? colorIndex,
  }) async {
    final clean = name?.trim();
    if (clean != null && clean.isEmpty) {
      throw ArgumentError('Category name is empty');
    }
    await (_db.update(_db.categories)..where((c) => c.id.equals(id))).write(
      CategoriesCompanion(
        name: clean == null ? const Value.absent() : Value(clean),
        icon: icon == null ? const Value.absent() : Value(icon),
        colorIndex: colorIndex == null
            ? const Value.absent()
            : Value(colorIndex),
      ),
    );
  }

  /// Archived categories disappear from pickers but old expenses keep them.
  Future<void> setArchived(int id, bool archived) =>
      (_db.update(_db.categories)..where((c) => c.id.equals(id))).write(
        CategoriesCompanion(archived: Value(archived)),
      );
}
