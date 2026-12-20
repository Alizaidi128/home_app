import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:home_app/data/backup/backup_storage.dart';
import 'package:home_app/state/backup_service.dart';

import 'helpers/harness.dart';

class _Storage implements BackupStorage {
  final saved = <String>[];
  @override
  String get where => 'the test folder';
  @override
  bool get canPick => false;
  @override
  Future<void> save(File source, String name) async => saved.add(name);
  @override
  Future<List<BackupFile>> list() async => [
    for (final n in saved)
      BackupFile(name: n, size: 2048, modified: DateTime(2026, 12, 19), ref: n),
  ];
  @override
  Future<void> delete(BackupFile file) async => saved.remove(file.ref);
  @override
  Future<File> open(BackupFile file) async => File(file.ref);
  @override
  Future<File?> pick() async => null;
}

/// The copy runs real database and file work; alternate real time with pumps
/// so each step of the chain gets to continue.
Future<void> _letItFinish(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 150)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('More has Backups: monthly by default, changeable, back up now', (
    tester,
  ) async {
    final h = await harness(tester);
    final storage = _Storage();
    await h.open(
      '/more',
      size: phoneTall,
      overrides: [
        backupStorageProvider.overrideWithValue(storage),
        backupScratchProvider.overrideWith(
          (ref) => Directory.systemTemp.createTemp('home_ui_scratch'),
        ),
      ],
    );

    expect(find.text('No backup yet'), findsOneWidget);
    expect(find.text('Saved in the test folder'), findsOneWidget);
    for (final label in ['Off', 'Daily', 'Weekly', 'Monthly']) {
      expect(find.text(label), findsWidgets);
    }

    await h.tapText('Weekly');
    var saved = await h.run(() => h.db.select(h.db.appSettings).get());
    expect(
      {for (final s in saved) s.key: s.value}['backup_frequency'],
      'weekly',
    );

    // Choosing a rhythm that is already overdue makes the first copy at once.
    await _letItFinish(tester);
    expect(storage.saved, hasLength(1));
    expect(find.textContaining('Last backup'), findsOneWidget);

    await h.tapText('Back up now');
    await _letItFinish(tester);
    expect(storage.saved, hasLength(2));
  });
}
