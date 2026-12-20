import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

import '../repositories/grocery_repository.dart';
import '../starter_catalogue.dart';
import '../sync/sync_tables.dart';
import 'schema_versions.dart';
import 'tables.dart';

part 'database.g.dart';

@DriftDatabase(
  tables: [
    Categories,
    Expenses,
    Bills,
    GroceryCategories,
    GroceryItems,
    GroceryPrices,
    GroceryLists,
    GroceryLines,
    Budgets,
    AppSettings,
    SyncTombstones,
  ],
)
class AppDatabase extends _$AppDatabase {
  /// [seedStarterCatalogue] fills a brand-new database with Ali's grocery
  /// groups, items and rates (see `starter_catalogue.dart`). Tests that want
  /// an empty catalogue pass false.
  AppDatabase(super.connection, {this.seedStarterCatalogue = true});

  final bool seedStarterCatalogue;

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
  int get schemaVersion => 5;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await _installSyncTriggers();
      await _seedDefaults();
      if (seedStarterCatalogue) await applyStarterCatalogue(this);
    },
    onUpgrade: (m, from, to) async {
      await m.runMigrationSteps(
        from: from,
        to: to,
        steps: migrationSteps(
          // Schema 2: the grocery rate list. The old "last price paid"
          // column becomes the item's rate; items gain a rate date, a usual
          // quantity and a hide flag; price history gets its own table.
          from1To2: (m, schema) async {
            await m.renameColumn(
              schema.groceryItems,
              'last_unit_price',
              schema.groceryItems.rate,
            );
            await m.addColumn(
              schema.groceryItems,
              schema.groceryItems.rateUpdatedOn,
            );
            await m.addColumn(
              schema.groceryItems,
              schema.groceryItems.usualQty,
            );
            await m.addColumn(
              schema.groceryItems,
              schema.groceryItems.archived,
            );
            await m.createTable(schema.groceryPrices);
          },
          // Schema 3: a small key/value table for app preferences.
          from2To3: (m, schema) async {
            await m.createTable(schema.appSettings);
          },
          // Schema 4: a ticked grocery line is mirrored in Spending, so an
          // expense can point at its line.
          from3To4: (m, schema) async {
            await m.addColumn(schema.expenses, schema.expenses.groceryLineId);
          },
          // Schema 5: sync. Every synced table gets a uid and an edit time,
          // and deleted rows leave a tombstone.
          from4To5: (m, schema) async {
            await m.createTable(schema.syncTombstones);
            for (final (table, uid, updated) in [
              (
                schema.categories,
                schema.categories.uid,
                schema.categories.updatedAt,
              ),
              (schema.expenses, schema.expenses.uid, schema.expenses.updatedAt),
              (schema.bills, schema.bills.uid, schema.bills.updatedAt),
              (
                schema.groceryCategories,
                schema.groceryCategories.uid,
                schema.groceryCategories.updatedAt,
              ),
              (
                schema.groceryItems,
                schema.groceryItems.uid,
                schema.groceryItems.updatedAt,
              ),
              (
                schema.groceryPrices,
                schema.groceryPrices.uid,
                schema.groceryPrices.updatedAt,
              ),
              (
                schema.groceryLists,
                schema.groceryLists.uid,
                schema.groceryLists.updatedAt,
              ),
              (
                schema.groceryLines,
                schema.groceryLines.uid,
                schema.groceryLines.updatedAt,
              ),
              (schema.budgets, schema.budgets.uid, schema.budgets.updatedAt),
            ]) {
              await m.addColumn(table, uid);
              await m.addColumn(table, updated);
            }
            for (final sql in syncBackfillStatements()) {
              await m.database.customStatement(sql);
            }
          },
        ),
      );
      // Rows the steps below add (starter items, mirrored expenses) need a uid.
      await _installSyncTriggers();
      if (from < 2 && seedStarterCatalogue) await applyStarterCatalogue(this);
      // Lines ticked before this change now show up in Spending too.
      if (from < 4) await GroceryRepository(this).syncAllBought();
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      await _installSyncTriggers();
    },
  );

  /// (Re)creates the sync triggers and indexes; see `sync_tables.dart`.
  Future<void> _installSyncTriggers() async {
    for (final sql in syncTriggerStatements()) {
      await customStatement(sql);
    }
  }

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
