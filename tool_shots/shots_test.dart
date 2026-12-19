// Renders PNG screenshots of key screens with the real fonts.
// Run: flutter test tool_shots/shots_test.dart --update-goldens
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_app/app/router.dart';
import 'package:home_app/main.dart';
import 'package:home_app/state/providers.dart';
import 'package:material_ui/material_ui.dart';

Future<void> shot(
  WidgetTester t,
  String name,
  Size size,
  String route, {
  ThemeMode mode = ThemeMode.light,
}) async {
  t.view.physicalSize = size * 2;
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  final key = GlobalKey();
  await t.pumpWidget(
    RepaintBoundary(
      key: key,
      child: ProviderScope(
        overrides: [themeModeProvider.overrideWith(() => _Fixed(mode))],
        child: const HomeApp(),
      ),
    ),
  );
  appRouter.go(route);
  await t.pumpAndSettle(const Duration(milliseconds: 100));
  await expectLater(find.byKey(key), matchesGoldenFile('out/$name.png'));
}

class _Fixed extends ThemeModeNotifier {
  _Fixed(this.m);
  final ThemeMode m;
  @override
  ThemeMode build() => m;
}

void main() {
  setUpAll(() async {
    final loader = FontLoader('Manrope')
      ..addFont(
        Future.value(
          File('assets/fonts/Manrope.ttf')
              .readAsBytesSync()
              .buffer
              .asByteData(),
        ),
      );
    await loader.load();
    final lucide = FontLoader('packages/lucide_icons_flutter/Lucide')
      ..addFont(
        Future.value(
          File(
            '${Platform.environment['HOME']}/.pub-cache/hosted/pub.dev/lucide_icons_flutter-4.0.5/assets/lucide.ttf',
          ).readAsBytesSync().buffer.asByteData(),
        ),
      );
    await lucide.load();
  });

  testWidgets(
    'phone home',
    (t) => shot(t, 'phone_home', const Size(390, 844), '/home'),
  );
  testWidgets(
    'phone home dark',
    (t) => shot(
      t,
      'phone_home_dark',
      const Size(390, 844),
      '/home',
      mode: ThemeMode.dark,
    ),
  );
  testWidgets(
    'phone groceries',
    (t) => shot(t, 'phone_groceries', const Size(390, 844), '/groceries'),
  );
  testWidgets(
    'phone add',
    (t) => shot(t, 'phone_add', const Size(390, 844), '/add'),
  );
  testWidgets(
    'desktop home',
    (t) => shot(t, 'desktop_home', const Size(1280, 800), '/home'),
  );
}
