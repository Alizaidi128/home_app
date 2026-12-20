import 'package:flutter_test/flutter_test.dart';
import 'package:home_app/core/format.dart';
import 'package:home_app/data/db/database.dart';
import 'package:home_app/data/db/month.dart';
import 'package:home_app/data/repositories/savings.dart';

import 'helpers/harness.dart';

Budget budget(int y, int m, int amount) => Budget(
  id: y * 100 + m,
  year: y,
  month: m,
  amount: amount,
  uid: 'b$y-$m',
  updatedAt: 0,
);

void main() {
  group('buildSavings', () {
    test('nothing without a budget', () {
      final s = buildSavings(
        budgets: const [],
        spentByMonth: {const Month(2026, 12): 500},
        now: const Month(2026, 12),
      );
      expect(s.months, isEmpty);
      expect(s.finishedSaved, 0);
    });

    test('budget carries forward, months before the first are skipped', () {
      final s = buildSavings(
        budgets: [budget(2026, 9, 100000), budget(2026, 11, 120000)],
        spentByMonth: {
          const Month(2026, 8): 5000, // before any budget: ignored
          const Month(2026, 9): 90000,
          const Month(2026, 10): 110000,
          const Month(2026, 11): 50000,
          const Month(2026, 12): 20000,
        },
        now: const Month(2026, 12),
      );
      expect(s.months.map((m) => m.month), [
        const Month(2026, 12),
        const Month(2026, 11),
        const Month(2026, 10),
        const Month(2026, 9),
      ]);
      expect(s.months.map((m) => m.budget), [120000, 120000, 100000, 100000]);
      expect(s.months.map((m) => m.saved), [100000, 70000, -10000, 10000]);
      expect(s.current!.month, const Month(2026, 12));
      expect(s.finished, hasLength(3));
      // The running month is left out of the total.
      expect(s.finishedSaved, 70000);
      expect(s.overCount, 1);
    });

    test('a month with no spending saves the whole budget', () {
      final s = buildSavings(
        budgets: [budget(2026, 10, 80000)],
        spentByMonth: const {},
        now: const Month(2026, 11),
      );
      expect(s.months.map((m) => m.saved), [80000, 80000]);
    });

    test('a budget that starts in the future shows nothing yet', () {
      final s = buildSavings(
        budgets: [budget(2027, 1, 80000)],
        spentByMonth: const {},
        now: const Month(2026, 12),
      );
      expect(s.months, isEmpty);
    });
  });

  group('Savings screen', () {
    testWidgets('lists each month with what was saved', (tester) async {
      final h = await harness(tester);
      await h.seed(); // budget 1,80,000 from December; November spent 999
      await h.run(() => h.budgets.setFor(const Month(2026, 10), 100000));
      await h.open('/more/savings', size: phoneTall);

      expect(find.text('Savings'), findsWidgets);
      expect(find.text('December 2026'), findsOneWidget);
      expect(find.text('So far'), findsOneWidget);
      expect(find.text('November 2026'), findsOneWidget);
      expect(find.text('October 2026'), findsOneWidget);
      // November inherits October's 1,00,000 and spent 999.
      expect(find.text(pkr(99001)), findsOneWidget);
      // Total over the two finished months: October 1,00,000 + November.
      expect(find.text(pkr(199001)), findsOneWidget);
      expect(find.text('Spent ${pkr(999)} of ${pkr(100000)}'), findsOneWidget);
    });

    testWidgets('asks for a budget when there is none', (tester) async {
      final h = await harness(tester);
      await h.open('/more/savings');
      expect(find.text('No savings to show yet'), findsOneWidget);
      expect(find.text('Set budget'), findsOneWidget);
    });
  });

  group('Spending all time', () {
    testWidgets('shows every month grouped, with one total', (tester) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/expenses', size: phoneTall);
      expect(find.text('Old November lunch'), findsNothing); // December only

      await h.tapText('All time');
      expect(find.text('Old November lunch'), findsOneWidget);
      expect(find.text('Monthly rent'), findsOneWidget);
      expect(find.text('DECEMBER 2026'), findsOneWidget);
      expect(find.text('NOVEMBER 2026'), findsOneWidget);
      expect(find.text(pkr(82029)), findsOneWidget);
      expect(find.text('5 expenses in 2 months'), findsOneWidget);

      // The category filter still narrows it.
      await h.tapText('Rent');
      expect(find.text('Old November lunch'), findsNothing);
      expect(find.text('1 expense in 1 month'), findsOneWidget);

      // Switching it off goes back to the month.
      await h.tapText('All time');
      expect(find.text('Monthly rent'), findsOneWidget);
      expect(find.text('NOVEMBER 2026'), findsNothing);
    });
  });
}
