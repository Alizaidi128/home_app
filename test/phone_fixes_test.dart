import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show EdgeInsets, ListView, Row;
import 'package:home_app/data/repositories/settings_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_app/core/widgets.dart' show GlassPanel;
import 'package:material_ui/material_ui.dart' show FilledButton, Switch;

import 'helpers/harness.dart';

/// Records every haptic the app asks for.
List<String> recordHaptics(WidgetTester tester) {
  final calls = <String>[];
  const channel = MethodChannel('home/haptics');
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(channel, (call) async {
    calls.add(call.method);
    return null;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  return calls;
}

Future<void> tapChip(WidgetTester tester, Harness h, String label) async {
  await tester.ensureVisible(find.text(label));
  await h.settle();
  await h.tapText(label);
}

void main() {
  group('Rate list group filter', () {
    testWidgets('shows one chip per group and filters to it', (tester) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/groceries/rates', size: phoneTall);

      expect(find.text('All groups'), findsOneWidget);
      expect(find.text('Vegetables 2'), findsOneWidget);
      expect(find.text('Dairy & Eggs 1'), findsOneWidget);

      await tapChip(tester, h, 'Dairy & Eggs 1');
      expect(find.text('Milk'), findsOneWidget);
      expect(find.text('Onion'), findsNothing);
      expect(find.text('VEGETABLES  ·  2'), findsNothing);

      // Tapping the chosen group again, or "All groups", shows everything.
      await tapChip(tester, h, 'Dairy & Eggs 1');
      expect(find.text('Onion'), findsOneWidget);

      await tapChip(tester, h, 'Vegetables 2');
      expect(find.text('Milk'), findsNothing);
      expect(find.text('Potato'), findsOneWidget);
      await tapChip(tester, h, 'All groups');
      expect(find.text('Milk'), findsOneWidget);
    });

    testWidgets('works together with the price filter', (tester) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/groceries/rates', size: phoneTall);

      await tapChip(tester, h, 'Vegetables 2');
      await h.tapText('Needs price 1'); // Milk is the only unpriced item
      expect(find.text('Milk'), findsNothing);
      expect(find.textContaining('Nothing'), findsWidgets);
    });
  });

  group('Vibration', () {
    testWidgets('a tab tap buzzes by default and stops when switched off', (
      tester,
    ) async {
      final calls = recordHaptics(tester);
      final h = await harness(tester);
      await h.seed();
      await h.open('/home');

      await h.tapText('Bills', last: true);
      expect(calls, isNotEmpty);

      await h.open('/more');
      final row = find
          .ancestor(of: find.text('Vibration'), matching: find.byType(Row))
          .first;
      await tester.tap(find.descendant(of: row, matching: find.byType(Switch)));
      await h.settle();
      expect(
        (await h.run(() => SettingsRepository(h.db).all()))['haptics'],
        'off',
      );

      calls.clear();
      await h.tapText('Spending', last: true);
      expect(calls, isEmpty);
    });

    testWidgets('keypad presses buzz', (tester) async {
      final calls = recordHaptics(tester);
      final h = await harness(tester);
      await h.seed();
      await h.open('/add');

      await h.tapText('5');
      expect(calls, isNotEmpty);
    });
  });

  testWidgets('page content scrolls clear of the floating tab bar', (
    tester,
  ) async {
    final h = await harness(tester);
    await h.seed();
    await h.open('/home');

    final padding =
        tester.widget<ListView>(find.byType(ListView).first).padding!
            as EdgeInsets;
    final barTop = tester.getTopLeft(find.byType(GlassPanel)).dy;
    final screen =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;
    // The last card must be able to end above the bar, with air to spare.
    expect(padding.bottom, greaterThanOrEqualTo(screen - barTop + 24));
  });

  group('Groceries and Spending', () {
    testWidgets('Check all then Uncheck all moves the whole list', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/groceries');
      expect(find.text('2 of 3 bought'), findsOneWidget);

      await tester.ensureVisible(find.text('Check all'));
      await h.tapText('Check all');
      // It names the month and how many items before doing anything.
      expect(find.text('Tick 1 item in December 2026?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Check all'));
      await h.settle();
      expect(find.text('3 of 3 bought'), findsOneWidget);
      expect(find.text('Uncheck all'), findsOneWidget);
      expect(find.text('Check all'), findsNothing);

      await h.tapText('Uncheck all');
      expect(find.text('Untick 3 items in December 2026?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Uncheck all'));
      await h.settle();
      expect(find.text('0 of 3 bought'), findsOneWidget);
      expect(find.text('Check all'), findsOneWidget);
    });

    testWidgets('a ticked item shows in Spending and leaves when unticked', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      final semantics = tester.ensureSemantics();
      await h.open('/groceries');

      Future<int> mirrored() async => (await h.db.select(h.db.expenses).get())
          .where((e) => e.groceryLineId != null)
          .length;
      final before = await h.run(mirrored);

      await tester.tap(find.bySemanticsLabel('Potato bought'));
      await h.settle();
      expect(await h.run(mirrored), before + 1);

      await tester.tap(find.bySemanticsLabel('Potato bought'));
      await h.settle();
      expect(await h.run(mirrored), before);
      semantics.dispose();
    });
  });
}
