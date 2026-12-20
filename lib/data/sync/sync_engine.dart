import 'package:drift/drift.dart';

import '../db/database.dart';
import 'sync_server.dart';
import 'sync_tables.dart';

class SyncResult {
  const SyncResult({this.pulled = 0, this.pushed = 0, this.skipped = 0});
  final int pulled;
  final int pushed;

  /// Server rows that could not be applied (a missing parent, a name clash).
  final int skipped;

  @override
  String toString() => 'pulled $pulled, pushed $pushed, skipped $skipped';
}

/// Two-way sync between the local database and a [SyncServer].
///
/// Each sync first pulls what changed on the server and applies it, then
/// pushes what changed here. A row changed in both places keeps the later
/// edit; a delete is an edit. Rows are matched by `uid`.
class SyncEngine {
  SyncEngine(this._db, this._server);

  /// An engine with no server, for work that only touches this database
  /// (restoring a backup).
  SyncEngine.offline(AppDatabase db) : this(db, const _NoServer());

  final AppDatabase _db;
  final SyncServer _server;

  static const _cursorKey = 'sync_cursor';
  static const _lastPushKey = 'sync_last_push';
  static const _everKey = 'sync_has_synced';

  /// Has this device ever completed a sync?
  Future<bool> hasSynced() async => await _get(_everKey) == 'yes';

  Future<SyncResult> sync() async {
    final (pulled, skipped) = await _pull();
    await _dedupeMirroredExpenses();
    final pushed = await _push();
    await _put(_everKey, 'yes');
    return SyncResult(pulled: pulled, pushed: pushed, skipped: skipped);
  }

  /// First sync of a fresh device against a server that already has data:
  /// drop what is here (sample data, a new install's starter list) and take
  /// the server's copy as it is.
  Future<SyncResult> replaceWithServer() async {
    await _db.transaction(() async {
      await _db.customStatement(
        "INSERT OR REPLACE INTO app_settings (key, value) VALUES ('$syncApplyingKey', 'on')",
      );
      for (final t in syncTables.reversed) {
        await _db.customStatement('DELETE FROM ${t.name}');
      }
      await _db.customStatement('DELETE FROM sync_tombstones');
      await _db.customStatement(
        "DELETE FROM app_settings WHERE key = '$syncApplyingKey'",
      );
    });
    await _put(_cursorKey, '');
    await _put(_lastPushKey, '0');
    final (pulled, skipped) = await _pull();
    // Everything here came from the server: nothing to send back.
    await _put(_lastPushKey, '${await _newestLocalTs()}');
    await _put(_everKey, 'yes');
    return SyncResult(pulled: pulled, skipped: skipped);
  }

  // ---------------------------------------------------------------- pull

  Future<(int, int)> _pull() async {
    final cursor = await _get(_cursorKey) ?? '';
    final rows = await _server.pullSince(cursor);
    if (rows.isEmpty) return (0, 0);
    final (changed, skipped) = await _applyRows(rows);
    final newest = rows
        .map((r) => r.updated)
        .reduce((a, b) => a.compareTo(b) >= 0 ? a : b);
    if (newest.isNotEmpty) await _put(_cursorKey, newest);
    return (changed, skipped);
  }

  Future<_Applied> _applyOne(SyncTable t, RemoteRow r) async {
    final local =
        (await _db
                .customSelect(
                  'SELECT id, updated_at FROM ${t.name} WHERE uid = ?',
                  variables: [Variable.withString(r.uid)],
                )
                .get())
            .firstOrNull;
    final localTs = local?.read<int>('updated_at');

    // Did this device delete the row after the server's version was made?
    final tomb =
        (await _db
                .customSelect(
                  'SELECT deleted_at FROM sync_tombstones WHERE tbl = ? AND uid = ?',
                  variables: [
                    Variable.withString(t.name),
                    Variable.withString(r.uid),
                  ],
                )
                .get())
            .firstOrNull;
    final tombTs = tomb?.read<int>('deleted_at');

    try {
      if (r.deleted) {
        if (local == null || localTs! > r.ts) return _Applied.same;
        await _exec('DELETE FROM ${t.name} WHERE id = ?', [
          local.data['id'],
        ], t);
        return _Applied.changed;
      }
      if (tombTs != null && tombTs >= r.ts) return _Applied.same;
      if (local != null && localTs! >= r.ts) return _Applied.same;

      final values = <String, Object?>{};
      for (final c in t.columns) {
        if (!r.data.containsKey(c)) continue;
        var v = r.data[c];
        final parent = t.fks[c];
        if (parent != null && v != null) {
          final p = await _db
              .customSelect(
                'SELECT id FROM $parent WHERE uid = ?',
                variables: [Variable.withString('$v')],
              )
              .get();
          if (p.isEmpty) return _Applied.skipped;
          v = p.first.read<int>('id');
        }
        values[c] = v;
      }
      if (local == null) {
        final cols = [...values.keys, 'uid', 'updated_at'];
        await _exec(
          'INSERT INTO ${t.name} (${cols.join(', ')}) '
          'VALUES (${List.filled(cols.length, '?').join(', ')})',
          [...values.values, r.uid, r.ts],
          t,
        );
      } else {
        final cols = [...values.keys, 'updated_at'];
        await _exec(
          'UPDATE ${t.name} SET ${cols.map((c) => '$c = ?').join(', ')} '
          'WHERE id = ?',
          [...values.values, r.ts, local.data['id']],
          t,
        );
      }
      return _Applied.changed;
    } on Object catch (e) {
      // A name already used by another row, or a row that something still
      // points at. Leave this row out rather than fail the whole sync.
      if (e.toString().contains('SqliteException')) return _Applied.skipped;
      rethrow;
    }
  }

  Future<void> _exec(String sql, List<Object?> args, SyncTable t) async {
    await _db.customUpdate(
      sql,
      variables: [for (final a in args) _variable(a)],
    );
  }

  /// Two devices that both ticked the same grocery line each made a Spending
  /// entry for it. Keep one (the same one on every device) and delete the
  /// rest; the deletes are synced like any other.
  Future<void> _dedupeMirroredExpenses() async {
    final dup = await _db.customSelect('''
SELECT uid FROM expenses e WHERE grocery_line_id IS NOT NULL AND EXISTS (
  SELECT 1 FROM expenses o WHERE o.grocery_line_id = e.grocery_line_id AND o.uid < e.uid)
''').get();
    for (final d in dup) {
      await _db.customUpdate(
        'DELETE FROM expenses WHERE uid = ?',
        variables: [Variable.withString(d.read<String>('uid'))],
        updates: {_db.expenses},
        updateKind: UpdateKind.delete,
      );
    }
  }

  /// Applies [rows] (parents first) with the triggers standing aside, in one
  /// transaction. Returns how many changed and how many were skipped.
  Future<(int, int)> _applyRows(
    List<RemoteRow> rows, {
    bool clearTombstones = false,
  }) async {
    var skipped = 0;
    var changed = 0;
    await _db.transaction(() async {
      await _db.customStatement(
        "INSERT OR REPLACE INTO app_settings (key, value) VALUES ('$syncApplyingKey', 'on')",
      );
      for (final t in syncTables) {
        for (final r in rows.where((r) => r.tbl == t.name)) {
          switch (await _applyOne(t, r)) {
            case _Applied.changed:
              changed++;
              if (clearTombstones) {
                await _db.customStatement(
                  'DELETE FROM sync_tombstones WHERE tbl = ? AND uid = ?',
                  [t.name, r.uid],
                );
              }
            case _Applied.skipped:
              skipped++;
            case _Applied.same:
              break;
          }
        }
      }
      await _db.customStatement(
        "DELETE FROM app_settings WHERE key = '$syncApplyingKey'",
      );
    });
    if (changed > 0) {
      // The raw statements above change tables without telling the streams
      // screens watch, so say so once.
      _db.markTablesUpdated(
        _db.allTables.where(
          (t) => syncTables.any((s) => s.name == t.actualTableName),
        ),
      );
    }
    return (changed, skipped);
  }

  // ------------------------------------------------------------- restore

  /// Brings back everything in the backup file at [path] without removing
  /// anything. Each row in the backup is stamped "edited just now", so it
  /// beats older versions and deletions here and on the server, and the next
  /// sync sends it on. Rows added after the backup was made are kept.
  Future<RestoreResult> restoreFrom(String path) async {
    await _db.customStatement('ATTACH DATABASE ? AS bk', [path]);
    try {
      final version = (await _db.customSelect('PRAGMA bk.user_version').get())
          .first
          .read<int>('user_version');
      if (version < 5) {
        throw const BackupException(
          'That file is not a Home backup this version can read.',
        );
      }
      if (version > _db.schemaVersion) {
        throw const BackupException(
          'That backup was made by a newer version of Home. Update the app first.',
        );
      }
      final check = (await _db.customSelect('PRAGMA bk.quick_check').get())
          .first
          .data
          .values
          .first;
      if (check != 'ok') {
        throw const BackupException('That backup file is damaged.');
      }

      final now = (await _db.customSelect('SELECT $sqlNowMs AS n').getSingle())
          .read<int>('n');
      final uidsByTable = <String, Map<int, String>>{};
      final out = <RemoteRow>[];
      for (final t in syncTables) {
        final have = {
          for (final c
              in await _db
                  .customSelect('PRAGMA bk.table_info(${t.name})')
                  .get())
            c.read<String>('name'),
        };
        if (have.isEmpty) continue;
        final rows = await _db.customSelect('SELECT * FROM bk.${t.name}').get();
        uidsByTable[t.name] = {
          for (final r in rows)
            if (r.data['uid'] != null && '${r.data['uid']}'.isNotEmpty)
              r.read<int>('id'): r.read<String>('uid'),
        };
        for (final r in rows) {
          final uid = '${r.data['uid'] ?? ''}';
          if (uid.isEmpty) continue;
          final data = <String, Object?>{};
          for (final c in t.columns) {
            if (!have.contains(c)) continue;
            var v = r.data[c];
            final parent = t.fks[c];
            if (parent != null && v != null) {
              v = uidsByTable[parent]?[v as int];
            }
            data[c] = v;
          }
          out.add(RemoteRow(tbl: t.name, uid: uid, ts: now, data: data));
        }
      }
      final (changed, skipped) = await _applyRows(out, clearTombstones: true);
      return RestoreResult(restored: changed, skipped: skipped);
    } finally {
      await _db.customStatement('DETACH DATABASE bk');
    }
  }

  // ---------------------------------------------------------------- push

  Future<int> _push() async {
    final lastPush = int.tryParse(await _get(_lastPushKey) ?? '') ?? 0;
    final ids = <String, Map<int, String>>{};
    Future<Map<int, String>> uidsOf(String table) async => ids[table] ??= {
      for (final r
          in await _db.customSelect('SELECT id, uid FROM $table').get())
        r.read<int>('id'): r.read<String>('uid'),
    };

    final out = <RemoteRow>[];
    for (final t in syncTables) {
      final rows = await _db
          .customSelect(
            'SELECT * FROM ${t.name} WHERE updated_at > ? AND uid <> \'\'',
            variables: [Variable.withInt(lastPush)],
          )
          .get();
      for (final r in rows) {
        final data = <String, Object?>{};
        for (final c in t.columns) {
          var v = r.data[c];
          final parent = t.fks[c];
          if (parent != null && v != null) v = (await uidsOf(parent))[v as int];
          data[c] = v;
        }
        out.add(
          RemoteRow(
            tbl: t.name,
            uid: r.read<String>('uid'),
            ts: r.read<int>('updated_at'),
            data: data,
          ),
        );
      }
    }
    final tombs = await _db
        .customSelect(
          'SELECT * FROM sync_tombstones WHERE deleted_at > ?',
          variables: [Variable.withInt(lastPush)],
        )
        .get();
    for (final r in tombs) {
      out.add(
        RemoteRow(
          tbl: r.read<String>('tbl'),
          uid: r.read<String>('uid'),
          ts: r.read<int>('deleted_at'),
          data: const {},
          deleted: true,
        ),
      );
    }
    if (out.isEmpty) return 0;
    await _server.push(out, expectNew: lastPush == 0);
    final newest = out.map((r) => r.ts).reduce((a, b) => a > b ? a : b);
    await _put(_lastPushKey, '$newest');
    return out.length;
  }

  Future<int> _newestLocalTs() async {
    var newest = 0;
    for (final t in syncTables) {
      final r = await _db
          .customSelect('SELECT MAX(updated_at) AS m FROM ${t.name}')
          .getSingle();
      final m = r.read<int?>('m') ?? 0;
      if (m > newest) newest = m;
    }
    return newest;
  }

  // ------------------------------------------------------------ settings

  Future<String?> _get(String key) async =>
      (await _db
              .customSelect(
                'SELECT value FROM app_settings WHERE key = ?',
                variables: [Variable.withString(key)],
              )
              .get())
          .firstOrNull
          ?.read<String>('value');

  // customStatement does not notify the settings stream, so the bookkeeping
  // keys do not make the rest of the app refresh.
  Future<void> _put(String key, String value) => _db.customStatement(
    'INSERT OR REPLACE INTO app_settings (key, value) VALUES (?, ?)',
    [key, value],
  );
}

enum _Applied { changed, same, skipped }

Variable<Object> _variable(Object? v) => switch (v) {
  null => const Variable<Object>(null),
  int i => Variable.withInt(i),
  double d => Variable.withReal(d),
  bool b => Variable.withBool(b),
  _ => Variable.withString('$v'),
};

/// What a restore did.
class RestoreResult {
  const RestoreResult({required this.restored, required this.skipped});

  /// Rows brought back or put right.
  final int restored;

  /// Rows left out because something they point at was missing.
  final int skipped;
}

/// A backup file that cannot be used, in words for the user.
class BackupException implements Exception {
  const BackupException(this.message);
  final String message;
  @override
  String toString() => message;
}

class _NoServer implements SyncServer {
  const _NoServer();
  @override
  Future<List<RemoteRow>> pullSince(String cursor) async => const [];
  @override
  Future<void> push(List<RemoteRow> rows, {bool expectNew = false}) async {}
  @override
  Future<int> countRows() async => 0;
  @override
  Future<String> refreshToken() async => '';
}
