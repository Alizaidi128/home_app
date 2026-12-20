import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_app/app/version.dart';
import 'package:home_app/data/security/secret_hash.dart';
import 'package:home_app/data/update/update_info.dart';
import 'package:home_app/data/update/update_installer.dart';
import 'package:home_app/state/update_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

String hex(List<int> b) =>
    b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

class FakeInstaller implements UpdateInstaller {
  FakeInstaller(this.outcome);
  InstallOutcome outcome;
  final installed = <String>[];

  @override
  bool get supported => true;

  @override
  Future<InstallOutcome> install(File file) async {
    installed.add(file.path);
    return outcome;
  }
}

void main() {
  group('versions', () {
    test('compare numerically, not as text', () {
      final v = Version.tryParse;
      expect(v('1.10.0')! > v('1.9.9')!, isTrue);
      expect(v('v2.0.0')! > v('1.99.99')!, isTrue);
      expect(v('1.0.0')! > v('1.0.0')!, isFalse);
      expect(v('1.2.3+7'), v('1.2.3'));
      expect(v('banana'), isNull);
      expect(v('1.2'), isNull);
    });

    test('the version in the app matches pubspec.yaml', () {
      final line = File('pubspec.yaml')
          .readAsLinesSync()
          .firstWhere((l) => l.startsWith('version:'));
      expect(line.split(RegExp(r'[:+]'))[1].trim(), appVersion);
    });
  });

  group('latest.json', () {
    Map<String, dynamic> manifest({
      String version = '1.1.0',
      String file = 'home-app-android.apk',
      String? sha,
    }) => {
      'version': version,
      'notes': ' New things ',
      'android': {'file': file, 'size': 20, 'sha256': sha ?? ('ab' * 32)},
      'windows': {
        'file': 'home-app-windows.zip',
        'size': 10,
        'sha256': 'cd' * 32,
      },
    };

    test('picks the entry for this platform and builds the link itself', () {
      final a = UpdateInfo.fromManifest(manifest(), 'android', 'me/repo')!;
      expect(a.version.toString(), '1.1.0');
      expect(a.size, 20);
      expect(a.sha256, 'ab' * 32);
      expect(a.notes, 'New things');
      expect(
        a.url,
        'https://github.com/me/repo/releases/download/v1.1.0/home-app-android.apk',
      );
      final w = UpdateInfo.fromManifest(manifest(), 'windows', 'me/repo')!;
      expect(w.url, endsWith('/home-app-windows.zip'));
    });

    test(
      'refuses odd versions, missing platforms and file names with paths',
      () {
        expect(
          UpdateInfo.fromManifest(
            manifest(version: 'nightly'),
            'android',
            'r/r',
          ),
          isNull,
        );
        expect(UpdateInfo.fromManifest(manifest(), 'linux', 'r/r'), isNull);
        expect(
          UpdateInfo.fromManifest(
            manifest(file: '../../evil.apk'),
            'android',
            'r/r',
          ),
          isNull,
        );
        expect(
          UpdateInfo.fromManifest(manifest(file: 'a b.apk'), 'android', 'r/r'),
          isNull,
        );
      },
    );

    test('a malformed checksum is ignored rather than trusted', () {
      final a = UpdateInfo.fromManifest(
        manifest(sha: 'xyz'),
        'android',
        'r/r',
      )!;
      expect(a.sha256, isNull);
    });
  });

  group('update service', () {
    late Directory folder;
    late FakeInstaller installer;
    late List<Uri> requested;

    setUp(() {
      folder = Directory.systemTemp.createTempSync('home_update_test');
      installer = FakeInstaller(InstallOutcome.started);
      requested = [];
    });
    tearDown(() => folder.deleteSync(recursive: true));

    final apk = utf8.encode('pretend this is an apk');

    ProviderContainer containerFor(
      http.Response Function(http.Request) latest, {
      List<int>? download,
    }) {
      final client = MockClient((req) async {
        requested.add(req.url);
        if (req.url.path.endsWith('/latest.json')) return latest(req);
        return http.Response.bytes(download ?? apk, 200);
      });
      final c = ProviderContainer(
        overrides: [
          updateClientProvider.overrideWithValue(client),
          updatePlatformProvider.overrideWithValue(UpdateInfo.android),
          updateFolderProvider.overrideWith((ref) async => folder),
          updateInstallerProvider.overrideWithValue(installer),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    // What the release workflow publishes as latest.json.
    http.Response releaseJson(String tag, {String? sha, int? size}) =>
        http.Response(
          jsonEncode({
            'version': tag.replaceFirst('v', ''),
            'notes': 'Notes',
            'android': {
              'file': 'home-app-android.apk',
              'size': size ?? apk.length,
              'sha256': ?sha,
            },
          }),
          200,
        );

    test('finds a newer version', () async {
      final c = containerFor((_) => releaseJson('v99.0.0'));
      await c.read(updateProvider.notifier).check();
      final s = c.read(updateProvider);
      expect(s.phase, UpdatePhase.available);
      expect(s.info!.version.toString(), '99.0.0');
      expect(requested.single.host, 'github.com');
      expect(
        requested.single.path,
        '/$updateRepo/releases/latest/download/latest.json',
      );
    });

    test('the same or an older version is up to date', () async {
      for (final tag in ['v$appVersion', 'v0.0.1']) {
        final c = containerFor((_) => releaseJson(tag));
        await c.read(updateProvider.notifier).check();
        expect(c.read(updateProvider).phase, UpdatePhase.upToDate, reason: tag);
      }
    });

    test('no release yet (404) counts as up to date', () async {
      final c = containerFor((_) => http.Response('{}', 404));
      await c.read(updateProvider.notifier).check();
      expect(c.read(updateProvider).phase, UpdatePhase.upToDate);
    });

    test('a failure says so and can be retried', () async {
      final c = containerFor((_) => http.Response('nope', 500));
      await c.read(updateProvider.notifier).check();
      expect(c.read(updateProvider).phase, UpdatePhase.error);
      expect(c.read(updateProvider).message, contains('500'));
    });

    test(
      'downloads, verifies the checksum and hands over to the installer',
      () async {
        final c = containerFor(
          (_) => releaseJson('v99.0.0', sha: hex(sha256(apk))),
        );
        final service = c.read(updateProvider.notifier);
        await service.check();
        await service.install();
        expect(installer.installed, hasLength(1));
        expect(File(installer.installed.single).readAsBytesSync(), apk);
      },
    );

    test(
      'a download that does not match its checksum is thrown away',
      () async {
        final c = containerFor((_) => releaseJson('v99.0.0', sha: '0' * 64));
        final service = c.read(updateProvider.notifier);
        await service.check();
        await service.install();
        expect(installer.installed, isEmpty);
        expect(c.read(updateProvider).message, contains('checksum'));
        expect(folder.listSync(), isEmpty);
      },
    );

    test('a short download is refused', () async {
      final c = containerFor(
        (_) => releaseJson('v99.0.0', size: apk.length + 100),
      );
      final service = c.read(updateProvider.notifier);
      await service.check();
      await service.install();
      expect(installer.installed, isEmpty);
      expect(c.read(updateProvider).message, contains('incomplete'));
    });

    test('Android asking for install permission is explained', () async {
      installer.outcome = InstallOutcome.needsPermission;
      final c = containerFor((_) => releaseJson('v99.0.0'));
      final service = c.read(updateProvider.notifier);
      await service.check();
      await service.install();
      final s = c.read(updateProvider);
      expect(s.phase, UpdatePhase.available);
      expect(s.message, contains('Allow installs'));
    });
  });
}
