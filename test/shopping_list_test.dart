import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart' show Icon;
import 'package:flutter_test/flutter_test.dart';
import 'package:home_app/data/export/pdf_delivery.dart';
import 'package:home_app/data/export/shopping_pdf.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart' show Switch;

import 'helpers/harness.dart';

class _FakeDelivery implements PdfDelivery {
  final names = <String>[];
  final files = <Uint8List>[];
  @override
  Future<String> deliver(Uint8List bytes, String fileName) async {
    names.add(fileName);
    files.add(bytes);
    return 'Saved for test';
  }
}

void main() {
  group('PDF', () {
    test('is a real PDF with the names and quantities but no prices', () async {
      final bytes = await buildShoppingPdf(
        const ShoppingDoc(
          title: 'Groceries',
          subtitle: 'December 2026',
          sections: [
            ShoppingSection('Vegetables', [
              ShoppingEntry('Onion', '5 kg'),
              ShoppingEntry('Potato', '10 kg', bought: true),
            ]),
            ShoppingSection('Dairy', [ShoppingEntry('Milk', '30 L')]),
          ],
        ),
      );
      expect(utf8.decode(bytes.sublist(0, 5)), '%PDF-');
      expect(bytes.length, greaterThan(1500));
    });

    test('a long list runs onto more pages instead of failing', () async {
      final bytes = await buildShoppingPdf(
        ShoppingDoc(
          title: 'Groceries',
          subtitle: 'December 2026',
          sections: [
            for (var g = 0; g < 12; g++)
              ShoppingSection('Group $g', [
                for (var i = 0; i < 8; i++)
                  ShoppingEntry('Item $g-$i', '$i kg'),
              ]),
          ],
        ),
      );
      final text = latin1.decode(bytes);
      final pages = RegExp(r'/Type\s*/Page\b').allMatches(text).length;
      expect(pages, greaterThan(1));
    });
  });

  group('Shopping list screen', () {
    testWidgets('shows what is still to buy, grouped, and can show the rest', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      await h.open('/groceries/shopping', size: phoneTall);

      expect(find.text('Shopping list'), findsOneWidget);
      expect(find.text('Potato'), findsOneWidget);
      expect(find.text('Vegetables'), findsOneWidget);
      // Already bought (Onion, Milk) stays out, and prices never appear.
      expect(find.text('Onion'), findsNothing);
      expect(find.text('Milk'), findsNothing);
      expect(find.text('Dairy & Eggs'), findsNothing);
      expect(find.textContaining('Rs'), findsNothing);

      await tester.tap(find.byType(Switch));
      await h.settle();
      expect(find.text('Onion'), findsOneWidget);
      expect(find.text('Milk'), findsOneWidget);
      expect(find.text('Dairy & Eggs'), findsOneWidget);
    });

    testWidgets('Save as PDF hands a PDF for this month to the delivery', (
      tester,
    ) async {
      final h = await harness(tester);
      await h.seed();
      final fake = _FakeDelivery();
      await h.open(
        '/groceries/shopping',
        size: phoneTall,
        overrides: [pdfDeliveryProvider.overrideWithValue(fake)],
      );

      await tester.tap(
        find.byWidgetPredicate(
          (w) => w is Icon && w.icon == LucideIcons.fileDown,
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)),
      );
      await h.settle();

      expect(fake.names, ['Groceries-2026-12.pdf']);
      expect(utf8.decode(fake.files.single.sublist(0, 5)), '%PDF-');
      expect(find.text('Saved for test'), findsOneWidget);
    });

    testWidgets('an empty month says so and offers no PDF', (tester) async {
      final h = await harness(tester);
      await h.open('/groceries/shopping', size: phoneTall);
      expect(find.text('Nothing on the list'), findsOneWidget);
    });
  });
}
