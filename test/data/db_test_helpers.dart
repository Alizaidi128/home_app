import 'package:drift/native.dart';
import 'package:home_app/data/db/database.dart';

/// A fresh in-memory database, seeded with the default categories.
AppDatabase memoryDb() => AppDatabase(NativeDatabase.memory());
