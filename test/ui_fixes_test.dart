import 'dart:ui' show Size;

import 'package:drift/drift.dart' as drift;
import 'package:flutter_test/flutter_test.dart';
import 'package:home_app/core/format.dart';

import 'helpers/harness.dart';

Future<int> _lineId(Harness h, String item) => h.run(() async {
  final r = await h.db
      .customSelect(
        'SELECT l.id FROM grocery_lines l JOIN grocery_items i ON i.id = l.item_id '
        'JOIN grocery_lists g ON g.id = l.list_id WHERE i.name = ? AND g.month = 12',
        variables: [drift.Variable.withString(item)],
      )
      .getSingle();
  return r.read<int>('id');
});

void main() {
  ringTests();
  group('Phone navigation bar', () {
    testWidgets('a bottom sheet keeps its last button above the system bar', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      tester.view.padding = const FakeViewPadding(bottom: 144); // 72 logical
      tester.view.viewPadding = const FakeViewPadding(bottom: 144);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      await h.open('/groceries', size: phoneTall);

      await h.tapText('Potato');
      expect(find.text('Remove from list'), findsOneWidget);
      final bottom = tester.getBottomLeft(find.text('Remove from list')).dy;
      // The screen is phoneTall.height logical px; 72 of them are the bar.
      expect(bottom, lessThanOrEqualTo(phoneTall.height - 72));
    });
  });

  group('Swipes are hard to set off by accident', () {
    testWidgets('a short drag, a flick and a mostly-vertical drag do nothing', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/expenses', size: phoneTall);
      final row = find.text('Imtiaz Super Market');
      Future<int> count() async =>
          (await h.run(() => h.db.select(h.db.expenses).get())).length;
      final before = await count();

      // A third of the way across.
      await tester.drag(row, const Offset(-120, 0));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      expect(await count(), before);
      expect(find.text('Imtiaz Super Market'), findsOneWidget);

      // A quick flick that is not dragged far.
      await tester.fling(row, const Offset(-150, 0), 3000);
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      expect(await count(), before);

      // A scroll with a bit of sideways drift.
      await tester.drag(row, const Offset(-100, 160));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      expect(await count(), before);
      expect(find.text('Imtiaz Super Market'), findsOneWidget);
    });

    testWidgets('dragging most of the way across still deletes', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/expenses', size: phoneTall);
      await tester.drag(
        find.text('Imtiaz Super Market'),
        const Offset(-330, 0),
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      final rows = await h.run(() => h.db.select(h.db.expenses).get());
      expect(rows.map((e) => e.title), isNot(contains('Imtiaz Super Market')));
    });
  });

  group('Subtotals', () {
    testWidgets('Groceries shows a subtotal under every group', (tester) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/groceries', size: phoneTall);
      // Vegetables: Onion 380 (paid) + Potato 3 x 150 = 450 -> 830.
      // Dairy: Milk 4 x 250 = 1,000.
      expect(find.text('Subtotal'), findsNWidgets(2));
      expect(find.text(pkr(830)), findsOneWidget);
      expect(find.text(pkr(1000)), findsOneWidget);
      expect(find.text('1 of 1 bought: ${pkr(1000)}'), findsOneWidget);
    });

    testWidgets('Home adds up where it went', (tester) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/home', size: phoneTall);
      // Rent 65,000 + Groceries 6,850 + Transport 780 + Utilities 8,400.
      expect(find.text('Total spent'), findsOneWidget);
      expect(find.text(pkr(81030)), findsWidgets);
    });
  });

  group('Spending, All filter', () {
    testWidgets('ticked grocery lines fold into one Groceries row', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      // Ticking through the repository mirrors the line into Spending.
      final potato = await _lineId(h, 'Potato');
      await h.run(() => h.grocery.setBought(potato, true));
      await h.open('/expenses', size: const Size(800, 900));

      expect(find.text('Groceries'), findsWidgets);
      expect(find.text('1 item  \u00B7  Today'), findsNothing);
      expect(find.textContaining('1 item'), findsOneWidget);
      // The single line is hidden behind the folded row...
      expect(find.text('Potato'), findsNothing);
      // ...and the manual Groceries expense is still its own row.
      expect(find.text('Imtiaz Super Market'), findsOneWidget);

      // Choosing the Groceries category lists each line.
      await h.tapText('Groceries', last: true);
      expect(find.text('Potato'), findsOneWidget);
    });
  });
}

void ringTests() {
  group('Home ring', () {
    testWidgets('hero shows the ring first and switches to Daily and Total', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/home', size: phoneTall);
      expect(find.text('Ring'), findsOneWidget);
      expect(find.text('45%'), findsOneWidget);
      expect(find.text('of budget used'), findsOneWidget);
      // One chip per category that has spending.
      expect(find.text('Rent'), findsWidgets);
      expect(find.text('Utilities'), findsWidgets);

      await h.tapText('Daily');
      expect(find.text('45%'), findsNothing);
      await h.tapText('Ring');
      expect(find.text('45%'), findsOneWidget);
    });

    testWidgets('the month pill opens a menu and shows another month', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/home', size: phoneTall);
      expect(find.text('Dec 2026'), findsOneWidget);

      await h.tapText('Dec 2026');
      expect(find.text('November 2026'), findsOneWidget);
      await h.tapText('November 2026');

      expect(find.text('Nov 2026'), findsOneWidget);
      // November had one expense of 999 and no budget.
      expect(find.text('Rs 999 spent'), findsOneWidget);
      expect(find.text('45%'), findsNothing);
    });
  });
}
