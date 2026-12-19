import 'package:drift/drift.dart';

// Money is stored as whole PKR in integer columns. Dates that mean "a day"
// (expense date, bill due date) are stored as local midnight.
// Rows are archived or deactivated instead of deleted where other rows
// point at them, so history never breaks.

enum BillRepeat { none, monthly }

/// Spending categories (Rent, Groceries, ...). Editable by the user.
class Categories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 60).unique()();

  /// Lucide icon key, resolved to an IconData in the UI layer.
  TextColumn get icon => text().withDefault(const Constant('ellipsis'))();
  IntColumn get colorIndex => integer().withDefault(const Constant(0))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

class Expenses extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text().withLength(min: 1, max: 120)();
  IntColumn get categoryId => integer().references(Categories, #id)();
  IntColumn get amount => integer()();
  DateTimeColumn get date => dateTime()();
  TextColumn get note => text().nullable()();

  /// Set when this expense is the payment of a bill.
  IntColumn get billId => integer()
      .nullable()
      .references(Bills, #id, onDelete: KeyAction.setNull)();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  List<String> get customConstraints => ['CHECK (amount > 0)'];
}

/// A bill to pay. A monthly bill moves its [dueDate] forward when paid;
/// the payment itself is recorded as an [Expenses] row with [billId] set.
class Bills extends Table {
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
class GroceryCategories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 60).unique()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}

/// The item catalogue: Onion, Potato, ... Typing a new item adds a row.
class GroceryItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 80).unique()();
  IntColumn get categoryId => integer().references(GroceryCategories, #id)();
  TextColumn get defaultUnit => text().withDefault(const Constant(''))();

  /// Last price per unit paid, used as the next estimate.
  IntColumn get lastUnitPrice => integer().nullable()();
}

/// One grocery list per month.
class GroceryLists extends Table {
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

class GroceryLines extends Table {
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
class Budgets extends Table {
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
