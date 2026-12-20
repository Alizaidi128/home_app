import 'package:flutter_test/flutter_test.dart';
import 'package:home_app/core/format.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart' show AlertDialog, TextField;

import 'helpers/harness.dart';

Finder inDialog(Finder f) =>
    find.descendant(of: find.byType(AlertDialog), matching: f);

/// The controller text of the field labelled [label].
String textOf(WidgetTester t, Harness h, String label) =>
    t.widget<TextField>(h.field(label)).controller!.text;

void main() {
  // The seeded rate list (see Harness.seed): Onion Rs 180/kg usually 5 kg,
  // Potato Rs 150/kg usually 10 kg but priced on 1 Oct (old), Milk unpriced.

  group('Rates screen', () {
    testWidgets('lists items by group with prices, age and usual quantity', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/groceries/rates', size: phoneTall);

      expect(find.text('Rate list'), findsOneWidget);
      expect(find.text('VEGETABLES  ·  2'), findsOneWidget);
      expect(find.text('DAIRY & EGGS  ·  1'), findsOneWidget);
      expect(find.text('Rs 180 / kg'), findsOneWidget);
      expect(find.text('Rs 150 / kg'), findsOneWidget);
      expect(find.text('Add price'), findsOneWidget); // Milk
      expect(find.textContaining('Usually 5 kg'), findsOneWidget);
      expect(find.textContaining('Updated 18 days ago'), findsOneWidget);
      expect(find.textContaining('Updated 2 months ago'), findsOneWidget);
      expect(find.text('All 3'), findsOneWidget);
      expect(find.text('Needs price 1'), findsOneWidget);
      expect(find.text('Old prices 1'), findsOneWidget);
    });

    testWidgets('filters: needs price, old prices, and back to all', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/groceries/rates', size: phoneTall);

      await h.tapText('Needs price 1');
      expect(find.text('Milk'), findsOneWidget);
      expect(find.text('Onion'), findsNothing);

      await h.tapText('Old prices 1');
      expect(find.text('Potato'), findsOneWidget);
      expect(find.text('Onion'), findsNothing);
      expect(find.text('Milk'), findsNothing);

      await h.tapText('All 3');
      expect(find.text('Onion'), findsOneWidget);
      expect(find.text('Milk'), findsOneWidget);
    });

    testWidgets('search by item or group; no match offers to add it', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/groceries/rates', size: phoneTall);

      await tester.enterText(find.byType(TextField), 'pot');
      await h.settle();
      expect(find.text('Potato'), findsOneWidget);
      expect(find.text('Onion'), findsNothing);

      await tester.enterText(find.byType(TextField), 'dairy');
      await h.settle();
      expect(find.text('Milk'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Ginger');
      await h.settle();
      expect(find.text('Nothing called "Ginger"'), findsOneWidget);
      await h.tapText('Add "Ginger"');
      expect(find.text('Add item'), findsOneWidget);
      expect(textOf(tester, h, 'Name'), 'Ginger'); // carried over
    });

    testWidgets('tapping a price changes it quickly and logs history', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/groceries/rates', size: phoneTall);

      await h.tapText('Add price'); // Milk
      await tester.enterText(inDialog(find.byType(TextField)), '400');
      await h.tapText('Save');

      final milk = (await h.run(() => h.db.select(h.db.groceryItems).get()))
          .firstWhere((i) => i.name == 'Milk');
      expect(milk.rate, 400);
      expect(milk.rateUpdatedOn, DateTime(2026, 12, 19));
      expect(find.textContaining('Milk: ${pkr(400)}'), findsOneWidget);
      expect(find.text('Needs price 0'), findsOneWidget);

      // Re-pricing the old Potato makes it fresh again.
      await h.tapText('Rs 150 / kg');
      await tester.enterText(inDialog(find.byType(TextField)), '165');
      await h.tapText('Save');
      expect(find.text('Old prices 0'), findsOneWidget);
      final history = await h.run(() => h.db.select(h.db.groceryPrices).get());
      expect(history.map((p) => p.price), containsAll([400, 165]));
    });

    testWidgets('edit sheet: change details, see price history', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/groceries/rates', size: phoneTall);

      await h.tapText('Onion');
      expect(find.text('Edit item'), findsOneWidget);
      expect(textOf(tester, h, 'Name'), 'Onion');
      expect(textOf(tester, h, 'Rate per kg'), '180');
      expect(find.text('Price history'), findsOneWidget); // the 1 Dec price

      await tester.enterText(h.field('Rate per kg'), '210');
      await tester.enterText(h.field('Usual monthly quantity (optional)'), '6');
      await h.settle();
      await h.tapText('Save changes');

      final onion = (await h.run(() => h.db.select(h.db.groceryItems).get()))
          .firstWhere((i) => i.name == 'Onion');
      expect((onion.rate, onion.usualQty), (210, 6));
      expect(find.text('Rs 210 / kg'), findsOneWidget);

      await h.tapText('Onion');
      expect(find.text('Price history'), findsOneWidget);
      expect(find.text('Rs 210 / kg'), findsWidgets);
      expect(find.text('+30'), findsOneWidget);
    });

    testWidgets('adds an item with group, unit, rate and usual quantity', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/groceries/rates', size: phoneTall);

      await tester.tap(find.byIcon(LucideIcons.plus).first);
      await h.settle();
      await tester.enterText(h.field('Name'), 'Garlic');
      await h.tapText('Vegetables');
      await h.tapText('kg'); // unit chip
      await tester.enterText(h.field('Rate per kg'), '420');
      await tester.enterText(
        h.field('Usual monthly quantity (optional)'),
        '1.5',
      );
      await h.settle();
      await h.tapText('Add to rate list');

      final items = await h.run(() => h.db.select(h.db.groceryItems).get());
      final garlic = items.firstWhere((i) => i.name == 'Garlic');
      expect(
        (garlic.defaultUnit, garlic.rate, garlic.usualQty),
        ('kg', 420, 1.5),
      );
      expect(find.text('Rs 420 / kg'), findsOneWidget);
      expect(find.text('VEGETABLES  ·  3'), findsOneWidget);
    });

    testWidgets('a duplicate name is refused with a message', (tester) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/groceries/rates', size: phoneTall);

      await tester.tap(find.byIcon(LucideIcons.plus).first);
      await h.settle();
      await tester.enterText(h.field('Name'), 'onion');
      await h.tapText('Vegetables');
      await h.tapText('Add to rate list');

      expect(find.textContaining('already in the rate list'), findsOneWidget);
      expect(find.text('Add item'), findsOneWidget); // sheet stays open
      expect(
        await h.run(() => h.db.select(h.db.groceryItems).get()),
        hasLength(3),
      );
    });

    testWidgets('removing: unused items go, used items are only hidden', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/groceries/rates', size: phoneTall);

      // Add a spare item and remove it for real.
      await tester.tap(find.byIcon(LucideIcons.plus).first);
      await h.settle();
      await tester.enterText(h.field('Name'), 'Okra');
      await h.tapText('Vegetables');
      await h.tapText('Add to rate list');
      await h.tapText('Okra');
      await tester.pump(const Duration(seconds: 6)); // let the snackbar go
      await h.settle();
      await h.tapText('Remove item');
      await h.tapText('Remove');
      expect(find.text('Okra'), findsNothing);
      expect(
        (await h.run(() => h.db.select(h.db.groceryItems).get()))
            .map((i) => i.name),
        isNot(contains('Okra')),
      );

      // Milk is on December's list: it is hidden, not deleted.
      await tester.pump(const Duration(seconds: 6));
      await h.settle();
      await h.tapText('Milk');
      await h.tapText('Remove item');
      await h.tapText('Remove');
      expect(find.textContaining('hidden'), findsOneWidget);
      expect(find.text('All 2'), findsOneWidget);
      expect(
        (await h.run(() => h.db.select(h.db.groceryItems).get()))
            .map((i) => i.name),
        contains('Milk'),
      );
    });

    testWidgets('groups: reorder, rename, add, and delete only when empty', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/groceries/rates', size: phoneTall);

      await tester.tap(find.byIcon(LucideIcons.folderCog));
      await h.settle();
      expect(find.text('Groups'), findsOneWidget);
      expect(find.text('2 items'), findsOneWidget); // Vegetables

      // Move Dairy & Eggs above Vegetables.
      await tester.tap(find.byTooltip('Move Dairy & Eggs up'));
      await h.settle();
      var groups = await h.run(() => h.grocery.watchCategories().first);
      expect(groups.map((g) => g.name).take(2), ['Dairy & Eggs', 'Vegetables']);

      // A group with items cannot be deleted.
      await tester.tap(find.byTooltip('Delete Vegetables'));
      await h.settle();
      expect(find.textContaining('still has 2 items'), findsOneWidget);

      // Rename, add, then delete the empty one.
      await tester.tap(find.byTooltip('Rename Staples'));
      await h.settle();
      await tester.enterText(inDialog(find.byType(TextField)), 'Pantry');
      await h.tapText('Save');
      await tester.enterText(h.field('New group'), 'Spices');
      await h.tapText('Add');
      groups = await h.run(() => h.grocery.watchCategories().first);
      expect(groups.map((g) => g.name), containsAll(['Pantry', 'Spices']));

      await tester.tap(find.byTooltip('Delete Spices'));
      await h.settle();
      await h.tapText('Delete');
      groups = await h.run(() => h.grocery.watchCategories().first);
      expect(groups.map((g) => g.name), isNot(contains('Spices')));
    });

    testWidgets('lays out on a desktop window', (tester) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/groceries/rates', size: desktop);
      expect(find.text('Rate list'), findsOneWidget);
      expect(find.text('Onion'), findsOneWidget);
    });

    testWidgets('reachable from Groceries and from More; back works', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/groceries');
      await tester.tap(find.byIcon(LucideIcons.tag));
      await h.settle();
      expect(find.text('Rate list'), findsOneWidget);
      await h.tapText('Groceries'); // the back button
      expect(find.text('December list'), findsOneWidget);

      await h.open('/more', size: phoneTall); // Reports pushed the tile down
      await h.tapText('Grocery rate list');
      expect(find.text('Rate list'), findsOneWidget);
    });
  });

  group('Groceries with the rate list', () {
    testWidgets('adding a known item fills quantity, unit and rate', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/groceries', size: phoneTall);

      await tester.tap(find.byIcon(LucideIcons.plus).first);
      await h.settle();
      await tester.enterText(h.field('Item'), 'oni');
      await h.settle();
      await h.tapText('Onion', last: true); // the suggestion chip

      expect(textOf(tester, h, 'Quantity'), '5');
      expect(textOf(tester, h, 'Unit'), 'kg');
      expect(textOf(tester, h, 'Estimated price per unit'), '180');
      expect(find.textContaining('Rate list: Rs 180 per kg'), findsOneWidget);
    });

    testWidgets('a price typed for an unpriced item becomes its rate', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/groceries', size: phoneTall);

      await tester.tap(find.byIcon(LucideIcons.plus).first);
      await h.settle();
      await tester.enterText(h.field('Item'), 'Milk');
      await h.settle();
      await tester.enterText(h.field('Unit'), 'L');
      await tester.enterText(h.field('Estimated price per unit'), '390');
      await h.settle();
      await h.tapText('Add to December list');

      final milk = (await h.run(() => h.db.select(h.db.groceryItems).get()))
          .firstWhere((i) => i.name == 'Milk');
      expect((milk.rate, milk.rateUpdatedOn), (390, DateTime(2026, 12, 19)));
    });

    testWidgets('paying a different price offers to update the rate', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/groceries', size: phoneTall);

      // Potato: 3 kg for Rs 420 is Rs 140 a kg, the rate list says 150.
      await h.tapText('Potato');
      await tester.enterText(h.field('Actually paid'), '420');
      await h.settle();
      await h.tapText('Save');
      expect(
        find.textContaining('Potato cost Rs 140 per kg, rate list says Rs 150'),
        findsOneWidget,
      );
      await h.tapText('Update rate');

      final potato = (await h.run(() => h.db.select(h.db.groceryItems).get()))
          .firstWhere((i) => i.name == 'Potato');
      expect(
        (potato.rate, potato.rateUpdatedOn),
        (140, DateTime(2026, 12, 19)),
      );
      final history = await h.run(() => h.db.select(h.db.groceryPrices).get());
      expect(history.where((p) => p.itemId == potato.id).last.price, 140);
    });

    testWidgets('paying about the rate price asks nothing', (tester) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/groceries', size: phoneTall);

      await h.tapText('Potato');
      await tester.enterText(h.field('Actually paid'), '450'); // 150 a kg
      await h.settle();
      await h.tapText('Save');
      expect(find.textContaining('rate list says'), findsNothing);
      expect(find.text('Update rate'), findsNothing);
    });

    testWidgets('paying for an unpriced item offers to save the rate', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/groceries', size: phoneTall);

      // Milk has no rate; 4 L for Rs 1,000 is Rs 250 a litre.
      await h.tapText('Milk');
      await tester.enterText(h.field('Actually paid'), '1000');
      await h.settle();
      await h.tapText('Save');
      expect(find.textContaining('Milk cost Rs 250 per L'), findsOneWidget);
      await h.tapText('Save rate');
      final milk = (await h.run(() => h.db.select(h.db.groceryItems).get()))
          .firstWhere((i) => i.name == 'Milk');
      expect(milk.rate, 250);
    });

    testWidgets('start from my usual list fills an empty month', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/groceries', size: phoneTall);

      await tester.tap(find.byIcon(LucideIcons.chevronRight)); // January
      await h.settle();
      expect(find.text('Start from my usual list'), findsOneWidget);
      await h.tapText('Start from my usual list');

      expect(find.textContaining('Added 2 usual items'), findsOneWidget);
      expect(find.text('0 of 2 bought'), findsOneWidget);
      // 5 kg Onion at 180 + 10 kg Potato at 150.
      expect(find.text('${pkr(0)} / ${pkr(2400)}'), findsOneWidget);
      expect(find.text('5 kg'), findsOneWidget);
      expect(find.text('10 kg'), findsOneWidget);
    });
  });
}
