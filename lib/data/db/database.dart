import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

import 'tables.dart';

part 'database.g.dart';

@DriftDatabase(
  tables: [
    Categories,
    Expenses,
    Bills,
    GroceryCategories,
    GroceryItems,
    GroceryLists,
    GroceryLines,
    Budgets,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.connection);

  /// The real database: `home.sqlite`, opened on a background isolate so
  /// queries never block the UI thread.
  ///
  /// Windows: `D:\Personal\home_app_db` (Ali's choice). Another PC can point
  /// elsewhere with `--dart-define=HOME_DB_DIR=E:\some\folder`. If that drive
  /// or folder cannot be created this throws, on purpose: silently using a
  /// different folder would look like all the data had vanished.
  /// Other platforms: the app support folder.
  static const windowsDbDir = String.fromEnvironment(
    'HOME_DB_DIR',
    defaultValue: r'D:\Personal\home_app_db',
  );

  factory AppDatabase.open() => AppDatabase(
    driftDatabase(
      name: 'home',
      native: DriftNativeOptions(
        databasePath: () async {
          final dir = Platform.isWindows
              ? Directory(windowsDbDir)
              : await getApplicationSupportDirectory();
          try {
            await dir.create(recursive: true);
          } on FileSystemException catch (e) {
            throw StateError(
              'Cannot create the database folder ${dir.path}: ${e.osError?.message ?? e.message}. '
              'Set another one with --dart-define=HOME_DB_DIR=<folder>.',
            );
          }
          return '${dir.path}${Platform.pathSeparator}home.sqlite';
        },
      ),
    ),
  );

  /// Opens the file (creating, migrating and seeding it if needed).
  Future<void> ensureReady() => customSelect('SELECT 1').get();

  // Bump when a table changes, then:
  //   dart run drift_dev schema dump lib/data/db/database.dart drift_schemas/
  //   dart run drift_dev schema steps drift_schemas/ lib/data/db/schema_versions.dart
  // and add the step to onUpgrade below.
  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await _seedDefaults();
    },
    // No upgrades yet (version 1 is the first release of the schema).
    onUpgrade: (m, from, to) async {},
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  Future<void> _seedDefaults() async {
    await batch((b) {
      b.insertAll(categories, [
        for (final (i, c) in _defaultCategories.indexed)
          CategoriesCompanion.insert(
            name: c.$1,
            icon: Value(c.$2),
            colorIndex: Value(c.$3),
            sortOrder: Value(i),
          ),
      ]);
      b.insertAll(groceryCategories, [
        for (final (i, n) in _defaultGroceryCategories.indexed)
          GroceryCategoriesCompanion.insert(name: n, sortOrder: Value(i)),
      ]);
    });
  }
}

/// (name, Lucide icon key, colour index). Matches the design sample.
const _defaultCategories = <(String, String, int)>[
  ('Rent', 'house', 0),
  ('Groceries', 'shoppingCart', 1),
  ('Utilities', 'zap', 2),
  ('Transport', 'car', 3),
  ('Dining', 'utensils', 1),
  ('Other', 'ellipsis', 3),
];

const _defaultGroceryCategories = <String>[
  'Vegetables',
  'Fruits',
  'Meat',
  'Dairy and eggs',
  'Pantry',
  'Baby and care',
];
