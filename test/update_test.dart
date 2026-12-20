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

  group('release parsing', () {
    Map<String, dynamic> release({String tag = 'v1.1.0', String? url}) => {
      'tag_name': tag,
      'body': 'New things',
      'assets': [
        {
          'name': 'home-app-windows.zip',
          'browser_download_url': 'https://github.com/x/win.zip',
          'size': 10,
        },
        {
          'name': 'home-app-android.apk',
          'browser_download_url': url ?? 'https://github.com/x/app.apk',
          'size': 20,
          'digest': 'sha256:ABCDEF',
        },
      ],
    };

    test('picks the file for this platform', () {
      final a = UpdateInfo.fromRelease(release(), 'home-app-android.apk')!;
      expect(a.version.toString(), '1.1.0');
      expect(a.size, 20);
      expect(a.sha256, 'ABCDEF');
      expect(a.notes, 'New things');
      final w = UpdateInfo.fromRelease(release(), 'home-app-windows.zip')!;
      expect(w.url, endsWith('win.zip'));
      expect(w.sha256, isNull);
    });

    test('refuses plain http downloads, odd tags and missing files', () {
      expect(
        UpdateInfo.fromRelease(
          release(url: 'http://x/app.apk'),
          'home-app-android.apk',
        ),
        isNull,
      );
      expect(
        UpdateInfo.fromRelease(release(tag: 'nightly'), 'home-app-android.apk'),
        isNull,
      );
      expect(UpdateInfo.fromRelease(release(), 'other.bin'), isNull);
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
        if (req.url.host == 'api.github.com') return latest(req);
        return http.Response.bytes(download ?? apk, 200);
      });
      final c = ProviderContainer(
        overrides: [
          updateClientProvider.overrideWithValue(client),
          updateAssetProvider.overrideWithValue(UpdateInfo.androidAsset),
          updateFolderProvider.overrideWith((ref) async => folder),
          updateInstallerProvider.overrideWithValue(installer),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    http.Response releaseJson(String tag, {String? digest, int? size}) =>
        http.Response(
          jsonEncode({
            'tag_name': tag,
            'body': 'Notes',
            'assets': [
              {
                'name': UpdateInfo.androidAsset,
                'browser_download_url': 'https://example.com/app.apk',
                'size': size ?? apk.length,
                'digest': ?digest,
              },
            ],
          }),
          200,
        );

    test('finds a newer version', () async {
      final c = containerFor((_) => releaseJson('v99.0.0'));
      await c.read(updateProvider.notifier).check();
      final s = c.read(updateProvider);
      expect(s.phase, UpdatePhase.available);
      expect(s.info!.version.toString(), '99.0.0');
      expect(requested.single.path, '/repos/$updateRepo/releases/latest');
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
          (_) => releaseJson('v99.0.0', digest: 'sha256:${hex(sha256(apk))}'),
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
        final c = containerFor(
          (_) => releaseJson('v99.0.0', digest: 'sha256:${'0' * 64}'),
        );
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
