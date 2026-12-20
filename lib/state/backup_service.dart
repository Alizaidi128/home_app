import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../data/backup/backup_storage.dart';
import '../data/sync/sync_engine.dart';
import 'db_providers.dart';
import 'providers.dart';

enum BackupFrequency { off, daily, weekly, monthly }

/// Where this device keeps backups; null where backups are not offered.
final backupStorageProvider = Provider<BackupStorage?>((ref) {
  if (Platform.isAndroid) return const AndroidBackupStorage();
  if (Platform.isWindows) return FolderBackupStorage.windows();
  return null;
});

/// A scratch folder for the copy that is made before it is moved into place.
final backupScratchProvider = Provider<Future<Directory>>((ref) async {
  final base = await getTemporaryDirectory();
  return Directory('${base.path}${Platform.pathSeparator}backup_tmp')
      .create(recursive: true);
});

/// "Now" for deciding whether a backup is due. Tests replace it.
final backupClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

class BackupState {
  const BackupState({
    this.frequency = BackupFrequency.monthly,
    this.last,
    this.busy = false,
    this.message,
    this.isError = false,
    this.files = const [],
  });
  final BackupFrequency frequency;
  final DateTime? last;
  final bool busy;
  final String? message;
  final bool isError;

  /// Backups found in the storage, newest first.
  final List<BackupFile> files;

  BackupState copyWith({
    BackupFrequency? frequency,
    Object? last = _keep,
    bool? busy,
    Object? message = _keep,
    bool? isError,
    List<BackupFile>? files,
  }) => BackupState(
    frequency: frequency ?? this.frequency,
    last: identical(last, _keep) ? this.last : last as DateTime?,
    busy: busy ?? this.busy,
    message: identical(message, _keep) ? this.message : message as String?,
    isError: isError ?? this.isError,
    files: files ?? this.files,
  );
}

const _keep = Object();

/// Is a new backup due? Daily: a new calendar day. Weekly: seven days. Monthly:
/// a new calendar month. Never made yet: yes, unless switched off.
bool isBackupDue(BackupFrequency f, DateTime? last, DateTime now) {
  if (f == BackupFrequency.off) return false;
  if (last == null) return true;
  return switch (f) {
    BackupFrequency.daily => DateTime(
      now.year,
      now.month,
      now.day,
    ).isAfter(DateTime(last.year, last.month, last.day)),
    BackupFrequency.weekly => now.difference(last) >= const Duration(days: 7),
    BackupFrequency.monthly =>
      now.year > last.year || (now.year == last.year && now.month > last.month),
    BackupFrequency.off => false,
  };
}

/// How many automatic backups to keep: enough to reach back a good while at
/// each rhythm, without filling the phone.
int backupsToKeep(BackupFrequency f, {required bool phone}) => switch (f) {
  BackupFrequency.daily => phone ? 7 : 14,
  BackupFrequency.weekly => 8,
  BackupFrequency.monthly || BackupFrequency.off => 12,
};

/// Copies of the database kept in [backupStorageProvider], made on the chosen
/// rhythm (monthly unless changed) while the app is open, or on demand. A
/// restore merges a backup back in: nothing is removed.
class BackupService extends Notifier<BackupState> {
  static const _checkEvery = Duration(minutes: 30);
  Timer? _timer;

  @override
  BackupState build() {
    ref.onDispose(() => _timer?.cancel());
    final s = ref.read(settingsProvider);
    final last = int.tryParse(s['backup_last'] ?? '');
    if (ref.read(backupStorageProvider) != null &&
        !Platform.environment.containsKey('FLUTTER_TEST')) {
      _timer = Timer(const Duration(seconds: 12), _tick);
    }
    return BackupState(
      frequency: BackupFrequency.values.firstWhere(
        (f) => f.name == s['backup_frequency'],
        orElse: () => BackupFrequency.monthly,
      ),
      last: last == null ? null : DateTime.fromMillisecondsSinceEpoch(last),
    );
  }

  Future<void> _tick() async {
    await refresh();
    if (!state.busy &&
        isBackupDue(
          state.frequency,
          state.last,
          ref.read(backupClockProvider)(),
        )) {
      await backupNow(automatic: true);
    }
    _timer = Timer(_checkEvery, _tick);
  }

  void setFrequency(BackupFrequency f) {
    ref.read(settingsProvider.notifier).put('backup_frequency', f.name);
    state = state.copyWith(frequency: f);
    // Switching to a rhythm that is already overdue makes one now.
    if (f != BackupFrequency.off &&
        isBackupDue(f, state.last, ref.read(backupClockProvider)())) {
      backupNow(automatic: true);
    }
  }

  /// Reads the list of backups from the storage.
  Future<void> refresh() async {
    final storage = ref.read(backupStorageProvider);
    if (storage == null) return;
    try {
      state = state.copyWith(files: await storage.list());
    } on Object {
      // Leave the old list; the next action reports a real problem.
    }
  }

  Future<void> backupNow({
    bool automatic = false,
    bool beforeRestore = false,
  }) async {
    final storage = ref.read(backupStorageProvider);
    if (storage == null || state.busy) return;
    state = state.copyWith(busy: true, message: null, isError: false);
    final now = ref.read(backupClockProvider)();
    File? tmp;
    try {
      final dir = await ref.read(backupScratchProvider);
      final name = backupNameFor(now, beforeRestore: beforeRestore);
      tmp = File('${dir.path}${Platform.pathSeparator}$name');
      await snapshotDatabase(ref.read(databaseProvider), tmp);
      await storage.save(tmp, name);
      if (!beforeRestore) {
        ref
            .read(settingsProvider.notifier)
            .put('backup_last', '${now.millisecondsSinceEpoch}');
      }
      await _prune(storage);
      state = state.copyWith(
        busy: false,
        last: beforeRestore ? state.last : now,
        files: await storage.list(),
        message: beforeRestore
            ? null
            : automatic
            ? 'Backed up automatically'
            : 'Backed up to ${storage.where}',
      );
    } on Object catch (e) {
      state = state.copyWith(
        busy: false,
        isError: true,
        message: 'Backup failed: $e',
      );
    } finally {
      if (tmp != null && await tmp.exists()) await tmp.delete();
    }
  }

  /// Removes the oldest backups beyond the number to keep. Only files with the
  /// app's own naming are touched.
  Future<void> _prune(BackupStorage storage) async {
    final all = (await storage.list()).where((f) => isBackupName(f.name));
    final safety = all.where((f) => f.name.contains('-before-restore'));
    final regular = all.where((f) => !f.name.contains('-before-restore'));
    final keep = backupsToKeep(state.frequency, phone: Platform.isAndroid);
    final extra = [...regular.skip(keep), ...safety.skip(3)];
    for (final f in extra) {
      try {
        await storage.delete(f);
      } on Object {
        // An old file that cannot be removed is not worth failing a backup.
      }
    }
  }

  /// Merges the backup in [file] back into the live data. A safety copy of
  /// the current data is made first, so a restore can itself be undone.
  /// Returns a sentence for the user.
  Future<String> restore(File file) async {
    final storage = ref.read(backupStorageProvider);
    if (storage == null) return 'Backups are not available here.';
    state = state.copyWith(busy: true, message: null, isError: false);
    try {
      state = state.copyWith(busy: false);
      await backupNow(beforeRestore: true);
      if (state.isError) return state.message!;
      state = state.copyWith(busy: true);
      final r = await SyncEngine.offline(ref.read(databaseProvider))
          .restoreFrom(file.path);
      final text = r.restored == 0
          ? 'The backup was read, and everything in it is already here.'
          : 'Restored ${r.restored} ${r.restored == 1 ? 'row' : 'rows'}'
                '${r.skipped > 0 ? ' (${r.skipped} could not be placed)' : ''}.';
      state = state.copyWith(busy: false, message: text, isError: false);
      return text;
    } on BackupException catch (e) {
      state = state.copyWith(busy: false, isError: true, message: '$e');
      return '$e';
    } on Object catch (e) {
      final text = 'Restore failed: $e';
      state = state.copyWith(busy: false, isError: true, message: text);
      return text;
    }
  }
}

final backupProvider = NotifierProvider<BackupService, BackupState>(
  BackupService.new,
);
