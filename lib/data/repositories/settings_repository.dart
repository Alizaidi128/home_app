import '../db/database.dart';

/// App preferences stored in the database, so they survive restarts.
class SettingsRepository {
  SettingsRepository(this._db);
  final AppDatabase _db;

  Future<Map<String, String>> all() async => {
    for (final r in await _db.select(_db.appSettings).get()) r.key: r.value,
  };

  Future<void> set(String key, String value) => _db
      .into(_db.appSettings)
      .insertOnConflictUpdate(
        AppSettingsCompanion.insert(key: key, value: value),
      );
}
