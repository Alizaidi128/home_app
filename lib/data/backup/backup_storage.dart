import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../db/database.dart';
import '../export/pdf_delivery.dart' show windowsSiblingFolder;

/// One backup file somewhere a [BackupStorage] keeps them.
class BackupFile {
  const BackupFile({
    required this.name,
    required this.size,
    required this.modified,
    required this.ref,
  });
  final String name;
  final int size;
  final DateTime modified;

  /// A file path (Windows) or a content address (Android).
  final String ref;
}

/// Where backups are kept, and how to put one there, list them, remove old
/// ones and read one back. Faked in tests through [backupStorageProvider].
abstract class BackupStorage {
  /// The place, in words, for the screen: a folder or "Downloads / HomeBackups".
  String get where;

  /// Does this place let the user pick any backup file from the device?
  bool get canPick;

  Future<void> save(File source, String name);
  Future<List<BackupFile>> list();
  Future<void> delete(BackupFile file);

  /// A readable local file for [file] (a copy, where the original is not a
  /// plain path).
  Future<File> open(BackupFile file);

  /// Lets the user choose a backup file (phone only); null if cancelled.
  Future<File?> pick();
}

/// The PC: a folder next to the database folder.
class FolderBackupStorage implements BackupStorage {
  FolderBackupStorage(this.dir);
  final Directory dir;

  factory FolderBackupStorage.windows() =>
      FolderBackupStorage(windowsSiblingFolder('home_app_backups'));

  @override
  String get where => dir.path;

  @override
  bool get canPick => false;

  @override
  Future<void> save(File source, String name) async {
    await dir.create(recursive: true);
    await source.copy('${dir.path}${Platform.pathSeparator}$name');
  }

  @override
  Future<List<BackupFile>> list() async {
    if (!await dir.exists()) return const [];
    final out = <BackupFile>[];
    await for (final e in dir.list()) {
      if (e is! File) continue;
      final name = e.uri.pathSegments.last;
      if (!isBackupName(name)) continue;
      final stat = await e.stat();
      out.add(
        BackupFile(
          name: name,
          size: stat.size,
          modified: stat.modified,
          ref: e.path,
        ),
      );
    }
    out.sort((a, b) => b.modified.compareTo(a.modified));
    return out;
  }

  @override
  Future<void> delete(BackupFile file) => File(file.ref).delete();

  @override
  Future<File> open(BackupFile file) async => File(file.ref);

  @override
  Future<File?> pick() async => null;
}

/// The phone: the Downloads folder, in a "HomeBackups" folder. Downloads
/// (unlike the app's private storage) is still there if the app is removed
/// and installed again. The native side is in MainActivity.kt.
class AndroidBackupStorage implements BackupStorage {
  const AndroidBackupStorage();
  static const _channel = MethodChannel('home/backup');

  @override
  String get where => 'Downloads / HomeBackups';

  @override
  bool get canPick => true;

  @override
  Future<void> save(File source, String name) =>
      _channel.invokeMethod<void>('save', {'path': source.path, 'name': name});

  @override
  Future<List<BackupFile>> list() async {
    final raw =
        await _channel.invokeListMethod<Map<Object?, Object?>>('list') ??
        const [];
    return [
      for (final m in raw)
        BackupFile(
          name: m['name'] as String,
          size: (m['size'] as num).toInt(),
          modified: DateTime.fromMillisecondsSinceEpoch(
            (m['modified'] as num).toInt(),
          ),
          ref: m['uri'] as String,
        ),
    ]..sort((a, b) => b.modified.compareTo(a.modified));
  }

  @override
  Future<void> delete(BackupFile file) =>
      _channel.invokeMethod<void>('delete', {'uri': file.ref});

  @override
  Future<File> open(BackupFile file) async {
    final tmp = await _scratch();
    final path = await _channel.invokeMethod<String>('copyOut', {
      'uri': file.ref,
      'to': '${tmp.path}/${file.name}',
    });
    return File(path!);
  }

  @override
  Future<File?> pick() async {
    final tmp = await _scratch();
    final path = await _channel.invokeMethod<String>('pick', {
      'to': '${tmp.path}/picked.sqlite',
    });
    return path == null ? null : File(path);
  }

  Future<Directory> _scratch() async {
    final d = Directory('${(await getTemporaryDirectory()).path}/restore');
    await d.create(recursive: true);
    return d;
  }
}

/// Names the app gives its backups: `home-2026-12-20_1635.sqlite`.
bool isBackupName(String name) =>
    RegExp(r'^home-[0-9_-]+(-before-restore)?\.sqlite$').hasMatch(name);

String backupNameFor(DateTime t, {bool beforeRestore = false}) {
  String two(int n) => n.toString().padLeft(2, '0');
  return 'home-${t.year}-${two(t.month)}-${two(t.day)}_${two(t.hour)}${two(t.minute)}'
      '${beforeRestore ? '-before-restore' : ''}.sqlite';
}

/// A consistent copy of the live database in [to] (it must not exist yet).
/// SQLite writes it as one finished file even while the app keeps working.
Future<void> snapshotDatabase(AppDatabase db, File to) async {
  if (await to.exists()) await to.delete();
  await db.customStatement('VACUUM INTO ?', [to.path]);
}
