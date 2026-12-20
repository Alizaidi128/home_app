import 'dart:ui' show Offset, Size;

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:home_app/core/format.dart';
import 'package:home_app/core/widgets.dart';
import 'package:home_app/data/db/month.dart';
import 'package:home_app/data/db/tables.dart';
import 'package:home_app/data/repositories/bill_repository.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart'
    show AlertDialog, FilledButton, TextField;

import 'helpers/harness.dart';

Finder inDialog(Finder f) =>
    find.descendant(of: find.byType(AlertDialog), matching: f);

void main() {
  group('Home', () {
    testWidgets(
      'shows real numbers: left, per day, where it went, due, recent',
      (tester) async {
        final h = await harness(tester);
        await h.seed();
        await h.open('/home', size: phoneTall);

        // December so far: 65000 + 6850 + 780 + 8400 = 81,030 of 1,80,000.
        expect(find.text('Left this month'), findsOneWidget);
        expect(find.text(pkr(98970)), findsOneWidget);
        expect(find.text('${pkr(81030)} of ${pkr(180000)}'), findsOneWidget);
        // 13 days left including today.
        expect(find.text('${pkr(98970 / 13)} / day'), findsOneWidget);

        expect(find.text('Electricity'), findsOneWidget); // due soon
        expect(find.text('In 2 days'), findsOneWidget);
        expect(find.text('Where it went'), findsOneWidget);
        expect(find.text('Imtiaz Super Market'), findsOneWidget); // recent
        // Last month's expense is not part of this month's numbers.
        expect(find.text('Old November lunch'), findsNothing);
      },
    );

    testWidgets('empty database: helpful empty states, no budget', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.open('/home', size: phoneTall);
      expect(find.text('Get started'), findsOneWidget);

      expect(find.text('Spent this month'), findsOneWidget);
      expect(
        find.text('Set a monthly budget to see what is left.'),
        findsOneWidget,
      );
      expect(find.text('No spending yet this month.'), findsOneWidget);
      expect(find.textContaining('Nothing due'), findsOneWidget);
      expect(find.textContaining('No expenses yet'), findsOneWidget);
    });

    testWidgets('setting the budget from the hero card', (tester) async {
      final h = await harness(tester);
      await h.open('/home');

      await h.tapText('Set a monthly budget to see what is left.');
      expect(find.text('Monthly budget'), findsOneWidget);
      await tester.enterText(inDialog(find.byType(TextField)), '200000');
      await h.tapText('Save');

      expect(find.text('Left this month'), findsOneWidget);
      expect(find.text(pkr(200000)), findsOneWidget);
      expect(
        await h.run(() => h.budgets.watchFor(const Month(2026, 12)).first),
        200000,
      );
    });

    testWidgets('over budget says so instead of showing a negative', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.run(() => h.budgets.setFor(const Month(2026, 12), 50000));
      await h.open('/home', size: phoneTall);

      expect(find.text('Over budget by'), findsOneWidget);
      expect(find.text(pkr(31030)), findsOneWidget);
      expect(find.textContaining('/ day'), findsNothing);
    });

    testWidgets('desktop layout lays out without overflow', (tester) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/home', size: desktop);
      expect(find.text('Left this month'), findsOneWidget);
      expect(find.text('Where it went'), findsOneWidget);
    });

    testWidgets('the + button opens Add expense on a phone', (tester) async {
      final h = await harness(tester);
      await h.open('/home');
      await tester.tap(find.byTooltip('Add expense'));
      await h.settle();
      expect(find.text('Add expense'), findsOneWidget);
    });
  });

  group('Add and edit expense', () {
    testWidgets('adds an expense with title, category and amount', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.open('/home', size: phoneTall);
      await h.push('/add');

      // Needs an amount and a category before it can be saved.
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );

      await h.tapText('Groceries');
      await h.tapText('1');
      await h.tapText('2');
      await h.tapText('00');
      expect(find.text('Rs 1,200'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Fruit');
      await h.tapText('Save expense');

      final rows = await h.run(() => h.db.select(h.db.expenses).get());
      expect(rows, hasLength(1));
      expect(rows.single.title, 'Fruit');
      expect(rows.single.amount, 1200);
      expect(rows.single.date, DateTime(2026, 12, 19));
      expect(rows.single.categoryId, await h.categoryId('Groceries'));
      // Back on Home, and it shows up under Recent.
      expect(find.text('Add expense'), findsNothing);
      expect(find.text('Fruit'), findsOneWidget);
    });

    testWidgets('a blank title falls back to the category name', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.open('/home');
      await h.push('/add');
      await h.tapText('Transport');
      await h.tapText('5');
      await h.tapText('Save expense');
      final e = (await h.run(() => h.db.select(h.db.expenses).get())).single;
      expect((e.title, e.amount), ('Transport', 5));
    });

    testWidgets('keypad: backspace, no leading zeros, nine digits at most', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.open('/home');
      await h.push('/add');
      await h.tapText('0');
      await h.tapText('00');
      expect(find.text('Rs 0'), findsOneWidget); // no leading zeros
      await h.tapText('7');
      for (var i = 0; i < 5; i++) {
        await h.tapText('00'); // the fifth would be a 11th digit
      }
      expect(
        find.text('Rs 70,00,00,000'),
        findsOneWidget,
      ); // capped at 9 digits
      await tester.tap(find.byIcon(LucideIcons.delete));
      await h.settle();
      expect(find.text('Rs 7,00,00,000'), findsOneWidget);
    });

    testWidgets('keyboard types the amount; Enter saves; Esc closes', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.open('/home');
      await h.push('/add');

      // Digits work straight away, without clicking anything first.
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
      await tester.sendKeyEvent(LogicalKeyboardKey.numpad5);
      await tester.pump();
      expect(find.text('Rs 125'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      expect(find.text('Rs 12'), findsOneWidget);

      // Enter does nothing until a category is chosen.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await h.settle();
      expect(find.text('Add expense'), findsOneWidget);
      expect(await h.run(() => h.db.select(h.db.expenses).get()), isEmpty);

      await h.tapText('Dining');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await h.settle();
      final e = (await h.run(() => h.db.select(h.db.expenses).get())).single;
      expect((e.title, e.amount), ('Dining', 12));
      expect(find.text('Add expense'), findsNothing);

      // Esc closes without saving.
      await h.push('/add');
      await tester.sendKeyEvent(LogicalKeyboardKey.digit9);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await h.settle();
      expect(find.text('Add expense'), findsNothing);
      expect(await h.run(() => h.db.select(h.db.expenses).get()), hasLength(1));
    });

    testWidgets('typing in the title field does not change the amount', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.open('/home');
      await h.push('/add');
      await tester.sendKeyEvent(LogicalKeyboardKey.digit4);

      await tester.tap(find.byType(TextField));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.digit7);
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      expect(find.text('Rs 4'), findsOneWidget);

      // Clicking elsewhere gives the keys back to the amount.
      await tester.tapAt(const Offset(350, 40));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
      await tester.pump();
      expect(find.text('Rs 42'), findsOneWidget);
    });

    testWidgets('edits an expense from the Spending list', (tester) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/expenses');

      await h.tapText('Imtiaz Super Market');
      expect(find.text('Edit expense'), findsOneWidget);
      expect(find.text('Rs 6,850'), findsOneWidget);

      await tester.tap(find.byIcon(LucideIcons.delete)); // 685
      await h.settle();
      await h.tapText('1'); // 6851 - no: 685 then 1
      await h.tapText('Save changes');

      final e = (await h.run(() => h.db.select(h.db.expenses).get()))
          .firstWhere((e) => e.title == 'Imtiaz Super Market');
      expect(e.amount, 6851);
      expect(find.text('-${pkr(6851)}'), findsOneWidget);
    });

    testWidgets('deleting an expense asks first', (tester) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/expenses');
      await h.tapText('Careem ride');

      await tester.tap(find.byIcon(LucideIcons.trash2));
      await h.settle();
      expect(find.text('Delete this expense?'), findsOneWidget);

      await h.tapText('Cancel');
      expect(await h.run(() => h.db.select(h.db.expenses).get()), hasLength(5));

      await tester.tap(find.byIcon(LucideIcons.trash2));
      await h.settle();
      await h.tapText('Delete');
      final left = await h.run(() => h.db.select(h.db.expenses).get());
      expect(left, hasLength(4));
      expect(left.map((e) => e.title), isNot(contains('Careem ride')));
      expect(find.text('Careem ride'), findsNothing);
    });
  });

  group('Spending', () {
    testWidgets('lists this month, filters by category, browses months', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      // Wide enough that every filter chip is built (the row scrolls).
      await h.open('/expenses', size: const Size(800, 900));

      expect(find.text('December 2026'), findsOneWidget);
      expect(find.text('Monthly rent'), findsOneWidget);
      expect(find.text('Old November lunch'), findsNothing);
      expect(find.text('Total'), findsOneWidget);
      expect(find.text('4 expenses'), findsOneWidget);

      await h.tapText('Transport'); // the chip
      expect(find.text('Careem ride'), findsOneWidget);
      expect(find.text('Monthly rent'), findsNothing);
      // One record: no total line.
      expect(find.text('Total'), findsNothing);
      expect(find.textContaining('Total'), findsNothing);

      await h.tapText('All');
      await tester.tap(find.byIcon(LucideIcons.chevronLeft));
      await h.settle();
      expect(find.text('November 2026'), findsOneWidget);
      expect(find.text('Old November lunch'), findsOneWidget);
      expect(find.text('Monthly rent'), findsNothing);
    });

    testWidgets('empty month invites you to add one', (tester) async {
      final h = await harness(tester);
      await h.open('/expenses');
      expect(find.text('No expenses yet'), findsOneWidget);
      expect(find.text('Add expense'), findsOneWidget);
    });
  });

  group('Bills', () {
    testWidgets('upcoming list shows due text and the total', (tester) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/bills');

      expect(find.text('Still to pay'), findsOneWidget);
      expect(find.text('${pkr(76900)} across 3 bills'), findsOneWidget);
      expect(
        find.textContaining('In 2 days  ·  21 Dec  ·  monthly'),
        findsOneWidget,
      );
      expect(find.textContaining('In 4 days  ·  23 Dec'), findsOneWidget);
    });

    testWidgets('mark paid: edit the amount, bill moves on, payment recorded', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/bills');

      final electricityCard = find.widgetWithText(AppCard, 'Electricity');
      await tester.tap(
        find.descendant(of: electricityCard, matching: find.text('Paid')),
      );
      await h.settle();
      expect(find.text('Pay Electricity'), findsOneWidget);
      expect(
        find.text('8400'),
        findsOneWidget,
      ); // prefilled with the usual amount
      await tester.enterText(inDialog(find.byType(TextField)), '8650');
      await h.tapText('Mark paid');

      final bill = (await h.run(() => h.db.select(h.db.bills).get()))
          .firstWhere((b) => b.name == 'Electricity');
      expect(bill.dueDate, DateTime(2027, 1, 21));
      expect(bill.lastPaidOn, DateTime(2026, 12, 19));
      expect(bill.repeatMode, BillRepeat.monthly);

      final payment = (await h.run(() => h.db.select(h.db.expenses).get()))
          .firstWhere((e) => e.billId == bill.id);
      expect((payment.amount, payment.title), (8650, 'Electricity'));

      // Now in the Paid tab.
      await h.tapText('Paid'); // the first match is the tab header
      expect(find.text('Paid this month'), findsOneWidget);
      expect(find.text(pkr(8650)), findsOneWidget);
    });

    testWidgets('cancelling the payment dialog changes nothing', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/bills');
      await tester.tap(
        find.descendant(
          of: find.widgetWithText(AppCard, 'Internet'),
          matching: find.text('Paid'),
        ),
      );
      await h.settle();
      await h.tapText('Cancel');
      expect(
        await h.run(
          () => h.bills.watchPaymentsInMonth(const Month(2026, 12)).first,
        ),
        isEmpty,
      );
    });

    testWidgets('adds a bill with the form', (tester) async {
      final h = await harness(tester);
      await h.open('/bills', size: phoneTall);
      expect(find.text('No bills to pay'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(ScreenHeader),
          matching: find.byIcon(LucideIcons.plus),
        ),
      );
      await h.settle();
      await tester.enterText(h.field('Name'), 'Gas');
      await tester.enterText(h.field('Usual amount'), '1900');
      await h.settle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add bill'));
      await h.settle();

      final b = (await h.run(() => h.db.select(h.db.bills).get())).single;
      expect((b.name, b.amount), ('Gas', 1900));
      expect(b.repeatMode, BillRepeat.monthly);
      expect(b.dueDate, DateTime(2026, 12, 19));
      expect(b.categoryId, await h.categoryId('Utilities')); // sensible default
      expect(find.text('Gas'), findsOneWidget);
    });

    testWidgets('editing and deleting a bill', (tester) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/bills', size: phoneTall);
      await h.tapText('Internet'); // opens the edit sheet
      expect(find.text('Edit bill'), findsOneWidget);
      await tester.enterText(h.field('Usual amount'), '3800');
      await h.settle();
      await h.tapText('Save changes');
      var b = (await h.run(() => h.db.select(h.db.bills).get()))
          .firstWhere((b) => b.name == 'Internet');
      expect(b.amount, 3800);

      await h.tapText('Internet');
      await h.tapText('Delete bill');
      await h.tapText('Delete');
      final names = (await h.run(() => h.db.select(h.db.bills).get()))
          .map((b) => b.name);
      expect(names, isNot(contains('Internet')));
    });
  });

  group('Groceries', () {
    testWidgets('shows the month list with live totals', (tester) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/groceries');

      expect(find.text('December list'), findsOneWidget);
      expect(find.text('2 of 3 bought'), findsOneWidget);
      // Actual for bought lines (380 + milk's 1000 estimate) over the estimate.
      expect(find.text('${pkr(1380)} / ${pkr(1810)}'), findsOneWidget);
      expect(find.text('VEGETABLES'), findsOneWidget);
      expect(find.text('DAIRY & EGGS'), findsOneWidget);
      expect(find.text('2 kg'), findsOneWidget);
    });

    testWidgets('ticking an item updates the counts and the database', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      final semantics = tester.ensureSemantics();
      await h.open('/groceries');

      await tester.tap(find.bySemanticsLabel('Potato bought'));
      await h.settle();
      expect(find.text('3 of 3 bought'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Potato bought'));
      await h.settle();
      expect(find.text('2 of 3 bought'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('entering what you actually paid marks it bought', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/groceries');

      await h.tapText('Potato');
      await tester.enterText(h.field('Actually paid'), '420');
      await h.settle();
      await h.tapText('Save');

      final lines = await h.run(() => h.db.select(h.db.groceryLines).get());
      final items = await h.run(() => h.db.select(h.db.groceryItems).get());
      final potato = items.firstWhere((i) => i.name == 'Potato');
      final line = lines.firstWhere(
        (l) => l.itemId == potato.id && l.listId == 2,
      );
      expect((line.actualPaid, line.bought), (420, true));
      expect(potato.rate, 150); // not changed silently
      expect(find.text('3 of 3 bought'), findsOneWidget);
    });

    testWidgets('typing a new item creates it in a chosen group', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/groceries');

      await tester.tap(
        find.descendant(
          of: find.byType(ScreenHeader),
          matching: find.byIcon(LucideIcons.plus),
        ),
      );
      await h.settle();
      await tester.enterText(h.field('Item'), 'Basmati rice');
      await h.settle();
      expect(find.text('New item. Which group?'), findsOneWidget);
      await h.tapText('Staples');
      await tester.enterText(h.field('Unit'), 'kg');
      await tester.enterText(h.field('Estimated price per unit'), '420');
      await h.settle();
      await h.tapText('Add to December list');

      final item = (await h.run(() => h.db.select(h.db.groceryItems).get()))
          .firstWhere((i) => i.name == 'Basmati rice');
      final pantry = (await h.run(
        () => h.db.select(h.db.groceryCategories).get(),
      )).firstWhere((g) => g.name == 'Staples');
      expect(item.categoryId, pantry.id);
      final line = (await h.run(() => h.db.select(h.db.groceryLines).get()))
          .firstWhere((l) => l.itemId == item.id);
      expect((line.qty, line.unit, line.estUnitPrice), (1.0, 'kg', 420));
      expect(find.text('Basmati rice'), findsOneWidget);
      expect(find.text('STAPLES'), findsOneWidget);
    });

    testWidgets('picking an existing item reuses it and its group', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/groceries');
      await tester.tap(
        find.descendant(
          of: find.byType(ScreenHeader),
          matching: find.byIcon(LucideIcons.plus),
        ),
      );
      await h.settle();
      await tester.enterText(h.field('Item'), 'oni');
      await h.settle();
      await h.tapText('Onion', last: true); // the suggestion chip
      expect(find.textContaining('Group: Vegetables'), findsOneWidget);
      await h.tapText('Add to December list');

      expect(
        await h.run(() => h.db.select(h.db.groceryItems).get()),
        hasLength(3),
      );
      expect(
        await h.run(() => h.db.select(h.db.groceryLines).get()),
        hasLength(7),
      );
    });

    testWidgets(
      'copy last month fills an empty month; nothing earlier says so',
      (tester) async {
        final h = await harness(tester);
        await h.seed();
        await h.open('/groceries');

        await tester.tap(find.byIcon(LucideIcons.chevronRight)); // January 2027
        await h.settle();
        expect(find.text('No list for January yet'), findsOneWidget);
        await h.tapText("Copy last month's list");

        expect(find.text('0 of 3 bought'), findsOneWidget); // ticks are reset
        expect(find.textContaining('Copied 3 items'), findsOneWidget);
        expect(find.text('Onion'), findsOneWidget);

        // Before any list exists there is nothing to copy.
        for (var i = 0; i < 3; i++) {
          // January -> December -> November -> October
          await tester.tap(find.byIcon(LucideIcons.chevronLeft));
          await h.settle();
        }
        expect(find.text('No list for October yet'), findsOneWidget);
        await h.tapText("Copy last month's list");
        expect(find.textContaining('Nothing to copy'), findsOneWidget);
      },
    );

    testWidgets('removing a line keeps the item in the catalogue', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/groceries');
      await h.tapText('Potato');
      await h.tapText('Remove from list');
      await h.tapText('Remove');
      expect(find.text('2 of 2 bought'), findsOneWidget);
      expect(await h.run(() => h.grocery.searchItems('potato')), hasLength(1));
    });
  });

  group('More', () {
    testWidgets('shows and edits the monthly budget', (tester) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/more');
      expect(find.text(pkr(180000)), findsOneWidget);

      await h.tapText('Monthly budget');
      await tester.enterText(inDialog(find.byType(TextField)), '200000');
      await h.tapText('Save');
      expect(find.text(pkr(200000)), findsOneWidget);
    });

    testWidgets('says when no budget is set', (tester) async {
      final h = await harness(tester);
      await h.open('/more');
      expect(find.text('Not set yet'), findsOneWidget);
    });
  });
}
