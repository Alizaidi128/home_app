import 'package:material_ui/material_ui.dart' show Switch, TextField;
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'helpers/harness.dart';

Future<void> swipe(WidgetTester t, Finder f, double dx) async {
  await t.drag(f, Offset(dx, 0));
  await t.pumpAndSettle(const Duration(milliseconds: 100));
}

void main() {
  group('Swipe actions', () {
    testWidgets('swipe an expense away; Undo puts it back', (tester) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/expenses', size: phoneTall);

      await swipe(tester, find.text('Imtiaz Super Market'), -400);
      var rows = await h.run(() => h.db.select(h.db.expenses).get());
      expect(rows.map((e) => e.title), isNot(contains('Imtiaz Super Market')));
      expect(find.text('Deleted Imtiaz Super Market'), findsOneWidget);

      await h.tapText('Undo');
      rows = await h.run(() => h.db.select(h.db.expenses).get());
      final back = rows.firstWhere((e) => e.title == 'Imtiaz Super Market');
      expect(back.amount, 6850);
      expect(find.text('Imtiaz Super Market'), findsOneWidget);
    });

    testWidgets('swipe a grocery line right to tick it, left to remove', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/groceries', size: phoneTall);

      Future<bool> boughtPotato() async {
        final items = await h.run(() => h.db.select(h.db.groceryItems).get());
        final id = items.firstWhere((i) => i.name == 'Potato').id;
        final lines = await h.run(() => h.db.select(h.db.groceryLines).get());
        return lines.firstWhere((l) => l.itemId == id && l.listId == 2).bought;
      }

      expect(await boughtPotato(), isFalse);
      await swipe(tester, find.text('Potato'), 400);
      expect(await boughtPotato(), isTrue);
      expect(find.text('Potato'), findsOneWidget); // snapped back
      expect(find.text('3 of 3 bought'), findsOneWidget);

      await swipe(tester, find.text('Potato'), -400);
      expect(find.text('Potato'), findsNothing);
      expect(find.text('Removed Potato'), findsOneWidget);
      await h.tapText('Undo');
      expect(find.text('Potato'), findsOneWidget);
      expect(find.text('3 of 3 bought'), findsOneWidget); // came back ticked
    });

    testWidgets('swipe a bill right to pay it', (tester) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/bills', size: phoneTall);

      await swipe(tester, find.text('Electricity'), 400);
      expect(find.text('Pay Electricity'), findsOneWidget);
      await h.tapText('Mark paid', last: true);
      final paid = await h.run(() => h.db.select(h.db.expenses).get());
      expect(paid.where((e) => e.billId != null), hasLength(1));
    });
  });

  group('Notes and search', () {
    testWidgets('add a note, see it in Spending, find it by search', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/home', size: phoneTall);
      await h.push('/add');

      await h.tapText('Dining');
      await h.tapText('9');
      await h.tapText('00');
      await h.tapText('Add a note');
      await tester.enterText(
        find.widgetWithText(TextField, 'Note (optional)'),
        'Birthday dinner',
      );
      await h.settle();
      await h.tapText('Save expense');

      final rows = await h.run(() => h.db.select(h.db.expenses).get());
      expect(rows.firstWhere((e) => e.amount == 900).note, 'Birthday dinner');

      await h.open('/expenses', size: phoneTall);
      expect(find.text('Birthday dinner'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'birthday');
      await h.settle();
      expect(find.text('Birthday dinner'), findsOneWidget);
      expect(find.text('Imtiaz Super Market'), findsNothing);

      await tester.enterText(find.byType(TextField), 'nothing like this');
      await h.settle();
      expect(find.textContaining('No match for'), findsOneWidget);
    });

    testWidgets('editing shows the saved note', (tester) async {
      final h = await harness(tester);
      await h.seed();
      final cat = await h.categoryId('Dining');
      final id = await h.run(
        () => h.expenses.add(
          title: 'Lunch',
          categoryId: cat,
          amount: 500,
          date: DateTime(2026, 12, 18),
          note: 'With Anum',
        ),
      );
      await h.open('/expense/$id');
      expect(find.text('With Anum'), findsOneWidget);
    });
  });

  group('Home', () {
    testWidgets('shows the grocery card and the change since last month', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.run(
        () async => h.expenses.add(
          title: 'Early November',
          categoryId: await h.categoryId('Dining'),
          amount: 1000,
          date: DateTime(2026, 11, 5),
        ),
      );
      await h.open('/home', size: phoneTall);
      expect(find.text('Groceries'), findsWidgets);
      expect(find.text('2 of 3 bought'), findsOneWidget);
      expect(find.textContaining('last month so far'), findsOneWidget);
    });

    testWidgets('Get started ticks itself and can be hidden for good', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.open('/home', size: phoneTall);
      expect(find.text('Get started'), findsOneWidget);
      expect(find.text('0 of 3'), findsOneWidget);

      await tester.tap(find.byIcon(LucideIcons.x));
      await h.settle();
      expect(find.text('Get started'), findsNothing);
      final saved = await h.run(() => h.db.select(h.db.appSettings).get());
      expect({for (final s in saved) s.key: s.value}['setupHidden'], 'yes');
    });

    testWidgets('Get started disappears once everything is done', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/home', size: phoneTall);
      expect(find.text('Get started'), findsNothing);
    });
  });

  group('Preferences', () {
    testWidgets('theme and glass are saved', (tester) async {
      final h = await harness(tester);
      await h.open('/more', size: phoneTall);

      await h.tapText('Dark');
      await tester.tap(find.byType(Switch).first); // Glass effects
      await h.settle();

      final saved = await h.run(() => h.db.select(h.db.appSettings).get());
      final map = {for (final s in saved) s.key: s.value};
      expect(map['theme'], 'dark');
      expect(map['glass'], 'off');
    });
  });
}
