import 'dart:ui' show Size;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_app/core/format.dart';
import 'package:home_app/main.dart';

void main() {
  test('pkr uses South Asian grouping', () {
    expect(pkr(124500), 'Rs 1,24,500');
    expect(pkr(999), 'Rs 999');
    expect(pkr(1000, symbol: false), '1,000');
    expect(pkr(12345678), 'Rs 1,23,45,678');
  });

  testWidgets('phone layout: bottom nav, navigate, ticking groceries', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const ProviderScope(child: HomeApp()));
    await tester.pumpAndSettle();

    expect(find.text('Left this month'), findsOneWidget);
    expect(find.text('Groceries'), findsWidgets);

    await tester.tap(find.text('Groceries').last);
    await tester.pumpAndSettle();
    expect(find.text('3 of 16 bought'), findsOneWidget);

    await tester.tap(find.text('Potato'));
    await tester.pumpAndSettle();
    expect(find.text('4 of 16 bought'), findsOneWidget);
  });

  testWidgets('desktop layout: sidebar and add-expense route', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const ProviderScope(child: HomeApp()));
    await tester.pumpAndSettle();

    expect(find.text('Add expense'), findsOneWidget); // sidebar button
    await tester.tap(find.text('Add expense'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('5'));
    await tester.tap(find.text('0'));
    await tester.pumpAndSettle();
    expect(find.text('Rs 50'), findsOneWidget);
  });
}
