import 'package:drift/drift.dart';

// Money is stored as whole PKR in integer columns. Dates that mean "a day"
// (expense date, bill due date) are stored as local midnight.
// Rows are archived or deactivated instead of deleted where other rows
// point at them, so history never breaks.

enum BillRepeat { none, monthly }

/// Spending categories (Rent, Groceries, ...). Editable by the user.
class Categories extends Table with SyncColumns {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 60).unique()();

  /// Lucide icon key, resolved to an IconData in the UI layer.
  TextColumn get icon => text().withDefault(const Constant('ellipsis'))();
  IntColumn get colorIndex => integer().withDefault(const Constant(0))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

class Expenses extends Table with SyncColumns {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text().withLength(min: 1, max: 120)();
  IntColumn get categoryId => integer().references(Categories, #id)();
  IntColumn get amount => integer()();
  DateTimeColumn get date => dateTime()();
  TextColumn get note => text().nullable()();

  /// Set when this expense is the payment of a bill.
  IntColumn get billId => integer().nullable().references(
    Bills,
    #id,
    onDelete: KeyAction.setNull,
  )();

  /// Set when this expense mirrors a ticked grocery line. Unticking the line
  /// (or removing it) removes the expense again.
  IntColumn get groceryLineId => integer().nullable().references(
    GroceryLines,
    #id,
    onDelete: KeyAction.cascade,
  )();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  List<String> get customConstraints => ['CHECK (amount > 0)'];
}

/// A bill to pay. A monthly bill moves its [dueDate] forward when paid;
/// the payment itself is recorded as an [Expenses] row with [billId] set.
class Bills extends Table with SyncColumns {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  IntColumn get amount => integer()();
  TextColumn get icon => text().withDefault(const Constant('receipt'))();
  IntColumn get categoryId => integer().references(Categories, #id)();

  /// Index into [BillRepeat]. Read it with `bill.repeatMode`.
  IntColumn get repeat => integer().withDefault(const Constant(0))();
  DateTimeColumn get dueDate => dateTime()();

  /// Day of month a monthly bill falls on (1-31), so a bill due on the 31st
  /// returns to the 31st after a short month instead of drifting to the 28th.
  IntColumn get dueDay => integer().withDefault(const Constant(1))();
  DateTimeColumn get lastPaidOn => dateTime().nullable()();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  List<String> get customConstraints => [
    'CHECK (amount > 0)',
    'CHECK (due_day BETWEEN 1 AND 31)',
  ];
}

/// Grocery groups: Vegetables, Fruits, Meat, ...
class GroceryCategories extends Table with SyncColumns {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 60).unique()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}

/// The item catalogue: Onion, Potato, ... Typing a new item adds a row.
class GroceryItems extends Table with SyncColumns {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 80).unique()();
  IntColumn get categoryId => integer().references(GroceryCategories, #id)();
  TextColumn get defaultUnit => text().withDefault(const Constant(''))();

  /// The rate list: current price per [defaultUnit] in whole PKR, used as the
  /// estimate whenever the item goes on a list. Null until a price is known.
  IntColumn get rate => integer().nullable()();

  /// When [rate] was last set (a day, local midnight). Drives "old price".
  DateTimeColumn get rateUpdatedOn => dateTime().nullable()();

  /// Usual monthly quantity, for "Start from my usual list".
  RealColumn get usualQty => real().nullable()();

  /// Hidden from pickers and the rate list, but kept because past lists use it.
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

/// Every price an item has had, newest last, so the rate list can show how
/// prices move. The current price is [GroceryItems.rate].
class GroceryPrices extends Table with SyncColumns {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get itemId =>
      integer().references(GroceryItems, #id, onDelete: KeyAction.cascade)();
  IntColumn get price => integer()();
  TextColumn get unit => text().withDefault(const Constant(''))();
  DateTimeColumn get date => dateTime()();

  @override
  List<String> get customConstraints => ['CHECK (price >= 0)'];
}

/// One grocery list per month.
class GroceryLists extends Table with SyncColumns {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get year => integer()();
  IntColumn get month => integer()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  List<Set<Column>> get uniqueKeys => [
    {year, month},
  ];

  @override
  List<String> get customConstraints => ['CHECK (month BETWEEN 1 AND 12)'];
}

class GroceryLines extends Table with SyncColumns {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get listId =>
      integer().references(GroceryLists, #id, onDelete: KeyAction.cascade)();
  IntColumn get itemId => integer().references(GroceryItems, #id)();
  RealColumn get qty => real().withDefault(const Constant(1))();
  TextColumn get unit => text().withDefault(const Constant(''))();
  IntColumn get estUnitPrice => integer().withDefault(const Constant(0))();

  /// Total actually paid for the line; null until entered.
  IntColumn get actualPaid => integer().nullable()();
  BoolColumn get bought => boolean().withDefault(const Constant(false))();
  TextColumn get store => text().nullable()();
  TextColumn get notes => text().nullable()();
}

/// Monthly budget. A month without a row inherits the latest earlier one.
class Budgets extends Table with SyncColumns {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get year => integer()();
  IntColumn get month => integer()();
  IntColumn get amount => integer()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {year, month},
  ];

  @override
  List<String> get customConstraints => [
    'CHECK (month BETWEEN 1 AND 12)',
    'CHECK (amount >= 0)',
  ];
}

/// Small key/value store for app preferences (theme, effects, hints).
class AppSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

/// Columns every synced table carries (schema 5). Both are filled by database
/// triggers (see `lib/data/sync/sync_tables.dart`), never by repositories.
mixin SyncColumns on Table {
  /// Identity of the row across devices: a fixed value derived from the name
  /// or month for rows that have a natural key, random for the rest.
  TextColumn get uid => text().withDefault(const Constant(''))();

  /// Last edit, in milliseconds since 1970. The later edit wins a conflict.
  IntColumn get updatedAt => integer().withDefault(const Constant(0))();
}

/// Rows deleted on this device that the server has not been told about yet.
/// Kept (not purged) so a late device cannot bring a deleted row back.
class SyncTombstones extends Table {
  TextColumn get tbl => text()();
  TextColumn get uid => text()();
  IntColumn get deletedAt => integer()();

  @override
  Set<Column> get primaryKey => {tbl, uid};
}
