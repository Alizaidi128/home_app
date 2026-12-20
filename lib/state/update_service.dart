import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../app/version.dart';
import '../data/security/secret_hash.dart' show sha256;
import '../data/update/update_info.dart';
import '../data/update/update_installer.dart';
import 'providers.dart';

enum UpdatePhase {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  installing,
  error,
}

class UpdateState {
  const UpdateState({
    this.phase = UpdatePhase.idle,
    this.info,
    this.progress = 0,
    this.message,
    this.checkedAt,
  });

  final UpdatePhase phase;

  /// The newer release, when [phase] is available, downloading or installing.
  final UpdateInfo? info;

  /// 0 to 1 while downloading.
  final double progress;

  /// An error, or a hint such as "allow installs, then tap again".
  final String? message;
  final DateTime? checkedAt;

  bool get busy =>
      phase == UpdatePhase.checking ||
      phase == UpdatePhase.downloading ||
      phase == UpdatePhase.installing;
}

final updateClientProvider = Provider<http.Client>((ref) {
  final c = http.Client();
  ref.onDispose(c.close);
  return c;
});

final updateInstallerProvider = Provider<UpdateInstaller>(
  (ref) => platformInstaller(),
);

/// Where downloads go (the cache folder; Android's installer reads from
/// `updates/` there).
final updateFolderProvider = Provider<Future<Directory>>((ref) async {
  final base = await getTemporaryDirectory();
  return Directory('${base.path}${Platform.pathSeparator}updates')
      .create(recursive: true);
});

/// Called after the Windows swap script has been started, to close the app so
/// the script can replace its files. Set in `main()`.
final updateQuitProvider = Provider<Future<void> Function()>(
  (ref) => () async {},
);

/// Which entry of `latest.json` this platform uses; null where updating is not
/// offered.
final updatePlatformProvider = Provider<String?>((ref) {
  if (Platform.isAndroid) return UpdateInfo.android;
  if (Platform.isWindows) return UpdateInfo.windows;
  return null;
});

/// "Is there a newer version on GitHub?", and downloading and installing it.
/// It reads `latest.json` from the repository's newest release through the
/// ordinary download link (no API, so no 60-an-hour limit). Nothing about you
/// or your data is sent.
class UpdateService extends Notifier<UpdateState> {
  static const checkEvery = Duration(hours: 6);
  Timer? _timer;

  @override
  UpdateState build() {
    ref.onDispose(() => _timer?.cancel());
    // Never in `flutter test`: no stray network calls.
    if (!Platform.environment.containsKey('FLUTTER_TEST') &&
        ref.read(updatePlatformProvider) != null) {
      _timer = Timer(const Duration(seconds: 6), _auto);
    }
    return const UpdateState();
  }

  bool get autoCheck => ref.read(settingsProvider)['update_auto'] != 'off';

  void setAutoCheck(bool on) =>
      ref.read(settingsProvider.notifier).put('update_auto', on ? 'on' : 'off');

  Future<void> _auto() async {
    if (autoCheck && !state.busy) await check();
    _timer = Timer(checkEvery, _auto);
  }

  Future<void> check() async {
    if (state.busy) return;
    final platform = ref.read(updatePlatformProvider);
    if (platform == null) {
      state = const UpdateState(
        phase: UpdatePhase.error,
        message: 'Updates are offered on Android and Windows.',
      );
      return;
    }
    state = UpdateState(
      phase: UpdatePhase.checking,
      info: state.info,
      checkedAt: state.checkedAt,
    );
    final now = DateTime.now();
    try {
      final res = await ref
          .read(updateClientProvider)
          .get(
            Uri.https(
              'github.com',
              '/$updateRepo/releases/latest/download/latest.json',
            ),
            headers: const {'User-Agent': 'home-app-updater'},
          )
          .timeout(const Duration(seconds: 20));
      if (res.statusCode == 404) {
        // No release has been published yet.
        state = UpdateState(phase: UpdatePhase.upToDate, checkedAt: now);
        return;
      }
      if (res.statusCode != 200) {
        throw HttpException('GitHub answered ${res.statusCode}');
      }
      final info = UpdateInfo.fromManifest(
        jsonDecode(res.body) as Map<String, dynamic>,
        platform,
        updateRepo,
      );
      final current = Version.tryParse(appVersion)!;
      state = info != null && info.version > current
          ? UpdateState(
              phase: UpdatePhase.available,
              info: info,
              checkedAt: now,
            )
          : UpdateState(phase: UpdatePhase.upToDate, checkedAt: now);
    } on Object catch (e) {
      state = UpdateState(
        phase: UpdatePhase.error,
        info: state.info,
        message: _explain(e),
        checkedAt: state.checkedAt,
      );
    }
  }

  /// Downloads the update, checks it and hands it to the installer.
  Future<void> install() async {
    final info = state.info;
    if (info == null || state.busy) return;
    final installer = ref.read(updateInstallerProvider);
    if (!installer.supported) return;
    state = UpdateState(
      phase: UpdatePhase.downloading,
      info: info,
      checkedAt: state.checkedAt,
    );
    try {
      final folder = await ref.read(updateFolderProvider);
      for (final old in folder.listSync()) {
        if (old is File) old.deleteSync();
      }
      final file = File(
        '${folder.path}${Platform.pathSeparator}${info.fileName}',
      );
      await _download(info, file);
      if (info.size > 0 && file.lengthSync() != info.size) {
        throw const HttpException('The download is incomplete.');
      }
      final want = info.sha256;
      if (want != null) {
        final got = await Isolate.run(
          () => _hex(sha256(File(file.path).readAsBytesSync())),
        );
        if (got != want.toLowerCase()) {
          file.deleteSync();
          throw const HttpException(
            'The download does not match its checksum, so it was thrown away.',
          );
        }
      }
      state = UpdateState(
        phase: UpdatePhase.installing,
        info: info,
        checkedAt: state.checkedAt,
      );
      final outcome = await installer.install(file);
      if (outcome == InstallOutcome.needsPermission) {
        state = UpdateState(
          phase: UpdatePhase.available,
          info: info,
          checkedAt: state.checkedAt,
          message:
              'Allow installs from Home on the screen that just opened, '
              'come back and tap Install again.',
        );
        return;
      }
      // Android shows its own install screen. Windows must close for the swap.
      if (Platform.isWindows) await ref.read(updateQuitProvider)();
      state = UpdateState(
        phase: UpdatePhase.available,
        info: info,
        checkedAt: state.checkedAt,
      );
    } on Object catch (e) {
      state = UpdateState(
        phase: UpdatePhase.available,
        info: info,
        message: _explain(e),
        checkedAt: state.checkedAt,
      );
    }
  }

  Future<void> _download(UpdateInfo info, File file) async {
    final req = http.Request('GET', Uri.parse(info.url))
      ..headers['User-Agent'] = 'home-app-updater';
    final res = await ref
        .read(updateClientProvider)
        .send(req)
        .timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) {
      throw HttpException('The download failed (${res.statusCode}).');
    }
    final total = res.contentLength ?? info.size;
    var got = 0;
    var last = 0.0;
    final sink = file.openWrite();
    try {
      await for (final chunk in res.stream) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) {
          final p = got / total;
          if (p - last >= 0.01) {
            last = p;
            state = UpdateState(
              phase: UpdatePhase.downloading,
              info: info,
              progress: p,
              checkedAt: state.checkedAt,
            );
          }
        }
      }
    } finally {
      await sink.close();
    }
  }

  static String _hex(List<int> bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  static String _explain(Object e) {
    if (e is SocketException || e is TimeoutException) {
      return 'Could not reach GitHub. Check your connection and try again.';
    }
    if (e is HttpException) return e.message;
    if (e is FileSystemException) {
      return 'Could not save the update: ${e.message}.';
    }
    return 'Something went wrong: $e';
  }
}

final updateProvider = NotifierProvider<UpdateService, UpdateState>(
  UpdateService.new,
);
