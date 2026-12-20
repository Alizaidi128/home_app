import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_app/data/backup/backup_storage.dart';
import 'package:home_app/data/sync/sync_engine.dart';
import 'package:home_app/state/backup_service.dart';
import 'package:home_app/state/db_providers.dart';
import 'package:home_app/state/providers.dart';

import 'helpers/sync_support.dart';

/// A storage in memory, standing in for the PC folder or the phone's Downloads.
class _MemStorage implements BackupStorage {
  final saved = <String, List<int>>{};
  final times = <String, DateTime>{};
  var _n = 0;

  @override
  String get where => 'memory';
  @override
  bool get canPick => false;

  @override
  Future<void> save(File source, String name) async {
    saved[name] = await source.readAsBytes();
    // Later saves count as newer even within the same second.
    times[name] = DateTime(2026, 12, 1).add(Duration(minutes: _n++));
  }

  @override
  Future<List<BackupFile>> list() async => [
    for (final e in saved.entries)
      BackupFile(
        name: e.key,
        size: e.value.length,
        modified: times[e.key]!,
        ref: e.key,
      ),
  ]..sort((a, b) => b.modified.compareTo(a.modified));

  @override
  Future<void> delete(BackupFile file) async {
    saved.remove(file.ref);
    times.remove(file.ref);
  }

  @override
  Future<File> open(BackupFile file) async {
    final f = File('${Directory.systemTemp.path}/mem-${file.name}');
    await f.writeAsBytes(saved[file.ref]!);
    return f;
  }

  @override
  Future<File?> pick() async => null;
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('when a backup is due', () {
    final t = DateTime(2026, 12, 20, 15);
    test('never made: due, unless off', () {
      expect(isBackupDue(BackupFrequency.monthly, null, t), isTrue);
      expect(isBackupDue(BackupFrequency.off, null, t), isFalse);
    });
    test('monthly: only when the calendar month changed', () {
      expect(
        isBackupDue(BackupFrequency.monthly, DateTime(2026, 12, 1), t),
        isFalse,
      );
      expect(
        isBackupDue(BackupFrequency.monthly, DateTime(2026, 11, 30, 23), t),
        isTrue,
      );
      expect(
        isBackupDue(BackupFrequency.monthly, DateTime(2025, 12, 20), t),
        isTrue,
      );
    });
    test('weekly: seven days', () {
      expect(
        isBackupDue(BackupFrequency.weekly, DateTime(2026, 12, 14, 16), t),
        isFalse,
      );
      expect(
        isBackupDue(BackupFrequency.weekly, DateTime(2026, 12, 13, 15), t),
        isTrue,
      );
    });
    test('daily: a new calendar day', () {
      expect(
        isBackupDue(BackupFrequency.daily, DateTime(2026, 12, 20, 1), t),
        isFalse,
      );
      expect(
        isBackupDue(BackupFrequency.daily, DateTime(2026, 12, 19, 23), t),
        isTrue,
      );
    });
  });

  group('restore', () {
    late Directory dir;
    late FakeServer server;
    late Device a, b;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('home_backup_test');
      server = FakeServer();
      a = Device(server);
      b = Device(server);
    });
    tearDown(() async {
      await a.db.close();
      await b.db.close();
      await dir.delete(recursive: true);
    });

    test(
      'brings back what was deleted and keeps what was added since',
      () async {
        await a.addExpense('Rent', 65000);
        final dinner = await a.addExpense('Dinner', 900, cat: 'Dining');
        await a.engine.sync();
        await b.engine.sync();

        final file = File('${dir.path}/b.sqlite');
        await snapshotDatabase(a.db, file);

        // After the backup: Dinner is deleted everywhere, Taxi is added.
        await a.expenses.delete(dinner);
        await a.addExpense('Taxi', 400, cat: 'Transport');
        await a.engine.sync();
        await b.engine.sync();
        expect(
          (await b.q('SELECT title FROM expenses ORDER BY title'))
              .map((r) => r['title']),
          ['Rent', 'Taxi'],
        );

        final r = await SyncEngine.offline(a.db).restoreFrom(file.path);
        expect(r.restored, greaterThan(0));
        expect(
          (await a.q('SELECT title FROM expenses ORDER BY title'))
              .map((r) => r['title']),
          ['Dinner', 'Rent', 'Taxi'],
        );

        // And it travels: the next syncs put Dinner back on the other device.
        await a.engine.sync();
        await b.engine.sync();
        expect(
          (await b.q('SELECT title FROM expenses ORDER BY title'))
              .map((r) => r['title']),
          ['Dinner', 'Rent', 'Taxi'],
        );
      },
    );

    test('puts back an earlier version of an edited row', () async {
      await a.addExpense('Groceries', 1000, cat: 'Groceries');
      await a.engine.sync();
      final file = File('${dir.path}/b.sqlite');
      await snapshotDatabase(a.db, file);

      await a.db.customStatement('UPDATE expenses SET amount = 9999');
      await a.engine.sync();

      await SyncEngine.offline(a.db).restoreFrom(file.path);
      expect((await a.q('SELECT amount FROM expenses')).single['amount'], 1000);
      await a.engine.sync();
      await b.engine.sync();
      expect((await b.q('SELECT amount FROM expenses')).single['amount'], 1000);
    });

    test('restoring twice changes nothing the second time', () async {
      await a.addExpense('Rent', 65000);
      final file = File('${dir.path}/b.sqlite');
      await snapshotDatabase(a.db, file);
      final engine = SyncEngine.offline(a.db);
      await engine.restoreFrom(file.path);
      // Each restore stamps rows "now", so a second one rewrites them, but the
      // data stays the same and nothing is duplicated.
      await engine.restoreFrom(file.path);
      expect((await a.q('SELECT title FROM expenses')).length, 1);
    });

    test(
      'a file that is not a backup is refused and the data is untouched',
      () async {
        await a.addExpense('Rent', 65000);
        final junk = File('${dir.path}/junk.sqlite')
          ..writeAsStringSync('this is not a database at all, just text' * 20);
        await expectLater(
          SyncEngine.offline(a.db).restoreFrom(junk.path),
          throwsA(anything),
        );
        expect((await a.q('SELECT title FROM expenses')).length, 1);
        // And the connection is usable afterwards (the file was detached).
        await a.addExpense('Again', 1);
        expect((await a.q('SELECT title FROM expenses')).length, 2);
      },
    );
  });

  group('the backup service', () {
    late Device d;
    late _MemStorage storage;
    late DateTime clock;
    late ProviderContainer c;

    setUp(() {
      d = Device(FakeServer());
      storage = _MemStorage();
      clock = DateTime(2026, 12, 20, 15, 30);
      c = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(d.db),
          backupStorageProvider.overrideWithValue(storage),
          backupScratchProvider.overrideWith(
            (ref) => Directory.systemTemp.createTemp('home_scratch'),
          ),
          backupClockProvider.overrideWithValue(() => clock),
          initialSettingsProvider.overrideWithValue(const {}),
        ],
      );
    });
    tearDown(() async {
      c.dispose();
      await d.db.close();
    });

    test('is monthly unless changed', () {
      expect(c.read(backupProvider).frequency, BackupFrequency.monthly);
    });

    test('Back up now saves a readable copy and remembers when', () async {
      await d.addExpense('Rent', 65000);
      await c.read(backupProvider.notifier).backupNow();
      final s = c.read(backupProvider);
      expect(s.isError, isFalse, reason: s.message);
      expect(storage.saved.keys.single, 'home-2026-12-20_1530.sqlite');
      expect(s.last, clock);
      expect(c.read(settingsProvider)['backup_last'], isNotNull);
      // The saved bytes are a real SQLite database.
      expect(
        String.fromCharCodes(storage.saved.values.single.take(15)),
        'SQLite format 3',
      );
    });

    test('keeps only the newest ones for the chosen rhythm', () async {
      final service = c.read(backupProvider.notifier);
      for (var i = 0; i < 15; i++) {
        clock = DateTime(2026, 1 + (i % 12), 5, 10, i);
        await service.backupNow();
      }
      // Monthly keeps twelve.
      expect(storage.saved.length, 12);
    });

    test('restore makes a safety copy first, then merges', () async {
      await d.addExpense('Rent', 65000);
      final service = c.read(backupProvider.notifier);
      await service.backupNow();
      final file = await storage.open((await storage.list()).first);
      clock = DateTime(2026, 12, 21, 9);
      final said = await service.restore(file);
      expect(said, contains('Restored'));
      expect(
        storage.saved.keys.any((n) => n.endsWith('-before-restore.sqlite')),
        isTrue,
      );
      expect(c.read(backupProvider).last, DateTime(2026, 12, 20, 15, 30));
    });
  });
}
