import 'dart:convert';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_app/data/security/biometric.dart';
import 'package:home_app/data/security/secret_hash.dart';
import 'package:home_app/state/db_providers.dart';
import 'package:home_app/state/lock_service.dart';
import 'package:home_app/state/providers.dart' show settingsProvider;
import 'package:material_ui/material_ui.dart' show FilledButton, MaterialApp;

import 'data/db_test_helpers.dart';
import 'helpers/harness.dart';

class FakeBiometric implements BiometricAuth {
  FakeBiometric({this.has = true, this.passes = false});
  bool has;
  bool passes;
  int prompts = 0;

  @override
  Future<bool> available() async => has;

  @override
  Future<bool> authenticate(String reason) async {
    prompts++;
    return passes;
  }
}

String hex(List<int> b) =>
    b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

/// The lock screen floats its tile all the time, which never "settles"; with
/// reduce-motion on it stands still, like for a user who asked for that.
void _reduceMotion(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('SHA-256', () {
    test('matches the standard test vectors', () {
      expect(
        hex(sha256(utf8.encode(''))),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      );
      expect(
        hex(sha256(utf8.encode('abc'))),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
      expect(
        hex(
          sha256(
            utf8.encode(
              'abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq',
            ),
          ),
        ),
        '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1',
      );
    });

    test('a secret hashes the same with the same salt only', () {
      final a = hashSecret('1234', 'salt-a', rounds: 50);
      expect(hashSecret('1234', 'salt-a', rounds: 50), a);
      expect(hashSecret('1234', 'salt-b', rounds: 50), isNot(a));
      expect(hashSecret('1235', 'salt-a', rounds: 50), isNot(a));
      expect(a, isNot(contains('1234')));
    });
  });

  group('lock rules', () {
    late ProviderContainer c;
    late DateTime now;
    late FakeBiometric bio;

    setUp(() {
      now = DateTime(2026, 12, 20, 10);
      bio = FakeBiometric();
      c = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(memoryDb()),
          lockClockProvider.overrideWithValue(() => now),
          biometricProvider.overrideWithValue(bio),
        ],
      );
      c.read(lockProvider); // build it
    });
    tearDown(() async {
      final db = c.read(databaseProvider);
      c.dispose();
      await db.close();
    });

    LockService lock() => c.read(lockProvider.notifier);
    LockState state() => c.read(lockProvider);

    test('starts off, and turning it on keeps this session unlocked', () {
      expect(state().enabled, isFalse);
      expect(state().locked, isFalse);
      lock().enable(pin: '1234', recovery: 'correct horse');
      expect(state().enabled, isTrue);
      expect(state().locked, isFalse);
    });

    test('only salted hashes are stored, never the PIN or the password', () {
      lock().enable(pin: '4821', recovery: 'my secret words');
      final values = c.read(settingsProvider).values.join(' ');
      expect(values, isNot(contains('4821')));
      expect(values, isNot(contains('my secret words')));
    });

    test('enable refuses a bad PIN or a short recovery password', () {
      expect(
        () => lock().enable(pin: '12', recovery: 'correct horse'),
        throwsArgumentError,
      );
      expect(
        () => lock().enable(pin: 'abcd', recovery: 'correct horse'),
        throwsArgumentError,
      );
      expect(
        () => lock().enable(pin: '1234', recovery: 'short'),
        throwsArgumentError,
      );
    });

    test('right PIN unlocks, wrong PIN does not', () {
      lock().enable(pin: '1234', recovery: 'correct horse');
      lock().lockNow();
      expect(state().locked, isTrue);
      expect(lock().verifyPin('0000'), PinResult.wrong);
      expect(state().locked, isTrue);
      expect(lock().verifyPin('1234'), PinResult.ok);
      expect(state().locked, isFalse);
    });

    test('five wrong tries make you wait, and the wait grows', () {
      lock().enable(pin: '1234', recovery: 'correct horse');
      lock().lockNow();
      for (var i = 0; i < 5; i++) {
        expect(lock().verifyPin('0000'), PinResult.wrong);
      }
      expect(
        lock().verifyPin('1234'),
        PinResult.waiting,
        reason: 'even the right PIN waits',
      );
      now = now.add(const Duration(seconds: 31));
      for (var i = 0; i < 5; i++) {
        lock().verifyPin('0000');
      }
      // The second wait is a minute.
      now = now.add(const Duration(seconds: 40));
      expect(lock().verifyPin('1234'), PinResult.waiting);
      now = now.add(const Duration(seconds: 30));
      expect(lock().verifyPin('1234'), PinResult.ok);
    });

    test('the recovery password sets a new PIN; a wrong one does not', () {
      lock().enable(pin: '1234', recovery: 'correct horse');
      lock().lockNow();
      expect(lock().resetPin('wrong words', '5555'), isFalse);
      expect(state().locked, isTrue);
      expect(lock().resetPin('correct horse', '5555'), isTrue);
      expect(state().locked, isFalse);
      lock().lockNow();
      expect(lock().verifyPin('1234'), PinResult.wrong);
      expect(lock().verifyPin('5555'), PinResult.ok);
    });

    test('change PIN and turn off both ask for the current PIN', () {
      lock().enable(pin: '1234', recovery: 'correct horse');
      expect(lock().changePin('0000', '9999'), isFalse);
      expect(lock().changePin('1234', '9999'), isTrue);
      expect(lock().disable('1234'), isFalse);
      expect(lock().disable('9999'), isTrue);
      expect(state().enabled, isFalse);
    });

    test('fingerprint or face unlocks only when switched on', () async {
      lock().enable(pin: '1234', recovery: 'correct horse');
      lock().lockNow();
      expect(await lock().unlockWithBiometrics(), isFalse);
      expect(bio.prompts, 0, reason: 'off: no prompt');
      lock().setBiometrics(true);
      expect(await lock().unlockWithBiometrics(), isFalse);
      expect(state().locked, isTrue, reason: 'cancelled: stays locked');
      bio.passes = true;
      expect(await lock().unlockWithBiometrics(), isTrue);
      expect(state().locked, isFalse);
    });
  });

  group('lock screen', () {
    testWidgets('turn on, lock, wrong PIN, right PIN, forgot PIN', (
      tester,
    ) async {
      _reduceMotion(tester);
      final h = await harness(tester);
      final bio = FakeBiometric(has: true, passes: false);
      await h.open(
        '/more',
        size: phoneTall,
        overrides: [biometricProvider.overrideWithValue(bio)],
      );
      final c = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );

      // Set it up from More.
      await h.tapText('Turn on');
      await tester.enterText(h.field('4-digit PIN'), '2468');
      await tester.enterText(h.field('Repeat PIN'), '2468');
      await tester.enterText(h.field('Recovery password'), 'blue elephant');
      await tester.enterText(
        h.field('Repeat recovery password'),
        'blue elephant',
      );
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Turn on').last);
      await h.settle();
      expect(c.read(lockProvider).enabled, isTrue);
      expect(find.textContaining('App lock is on'), findsOneWidget);

      Future<void> type(String pin) async {
        for (final d in pin.split('')) {
          await tester.tap(find.text(d));
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.pump(const Duration(milliseconds: 500));
      }

      // Lock it: the PIN pad covers the app.
      c.read(lockProvider.notifier).lockNow();
      await h.settle();
      expect(find.text('Enter your PIN'), findsOneWidget);
      expect(
        find.text('Monthly budget'),
        findsNothing,
        reason: 'app is hidden',
      );

      await type('1111');
      await h.settle();
      expect(find.text('Wrong PIN. Try again.'), findsOneWidget);
      expect(c.read(lockProvider).locked, isTrue);

      await type('2468');
      await h.settle();
      expect(find.text('Enter your PIN'), findsNothing);
      expect(
        find.text('Monthly budget'),
        findsOneWidget,
        reason: 'back where we were',
      );

      // Forgot the PIN.
      c.read(lockProvider.notifier).lockNow();
      await h.settle();
      await h.tapText('Forgot PIN?');
      await tester.enterText(h.field('Recovery password'), 'blue elephant');
      await tester.enterText(h.field('New PIN'), '1357');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Reset PIN'));
      await h.settle();
      expect(c.read(lockProvider).locked, isFalse);
      c.read(lockProvider.notifier).lockNow();
      await h.settle();
      await type('1357');
      await h.settle();
      expect(c.read(lockProvider).locked, isFalse);
    });

    testWidgets('the PIN can be typed on the keyboard, digits or numpad', (
      tester,
    ) async {
      _reduceMotion(tester);
      final h = await harness(tester);
      await h.open('/more', size: phoneTall);
      final c = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      c.read(lockProvider.notifier)
        ..enable(pin: '2468', recovery: 'blue elephant')
        ..lockNow();
      await h.settle();

      // Nothing was tapped or focused first: keys must work straight away.
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.sendKeyEvent(LogicalKeyboardKey.numpad1);
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Wrong PIN. Try again.'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
      await tester.sendKeyEvent(LogicalKeyboardKey.numpad4);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit6);
      await tester.sendKeyEvent(LogicalKeyboardKey.numpad8);
      await h.settle();
      expect(c.read(lockProvider).locked, isFalse);
      expect(find.text('Enter your PIN'), findsNothing);
    });

    testWidgets('a wrong PIN animates the dots without errors', (tester) async {
      // Motion on (no reduce-motion): the dots pop and the row shakes. A
      // springy curve once pushed a shadow blur below zero mid-animation.
      final h = await harness(tester);
      await h.open('/more', size: phoneTall);
      final c = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      c.read(lockProvider.notifier)
        ..enable(pin: '2468', recovery: 'blue elephant')
        ..lockNow();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 900));
      for (final d in ['1', '1', '1', '1']) {
        await tester.tap(find.text(d));
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
      }
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(find.text('Wrong PIN. Try again.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('fingerprint is asked for when the lock screen opens', (
      tester,
    ) async {
      _reduceMotion(tester);
      final h = await harness(tester);
      final bio = FakeBiometric(has: true, passes: true);
      await h.open(
        '/more',
        size: phoneTall,
        overrides: [biometricProvider.overrideWithValue(bio)],
      );
      final c = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      c.read(lockProvider.notifier)
        ..enable(pin: '2468', recovery: 'blue elephant', biometrics: true)
        ..lockNow();
      await h.settle();
      expect(bio.prompts, 1);
      expect(
        c.read(lockProvider).locked,
        isFalse,
        reason: 'unlocked by the fake',
      );
    });
  });
}
