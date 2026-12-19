import 'package:drift/native.dart';
import 'package:home_app/data/db/database.dart';

/// A fresh in-memory database, seeded with the default spending categories.
/// The grocery catalogue starts empty unless [starter] is true (then it holds
/// Ali's groups, items and rates, as on a brand-new install).
AppDatabase memoryDb({bool starter = false}) =>
    AppDatabase(NativeDatabase.memory(), seedStarterCatalogue: starter);
