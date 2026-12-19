import 'package:flutter_test/flutter_test.dart';
import 'package:home_app/core/format.dart';

import 'helpers/harness.dart';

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
    final h = await harness(tester);
    await h.seed();
    await h.open('/home');

    expect(find.text('Left this month'), findsOneWidget);
    expect(find.text('Groceries'), findsWidgets);

    await h.tapText('Groceries', last: true);
    expect(find.text('2 of 3 bought'), findsOneWidget);

    await h.tapText('Potato');
    // Tapping the name opens the edit sheet; the circle is what ticks.
    expect(find.text('Save'), findsOneWidget);
  });

  testWidgets('desktop layout: sidebar and add-expense route', (tester) async {
    final h = await harness(tester);
    await h.seed();
    await h.open('/home', size: desktop);

    expect(find.text('Add expense'), findsOneWidget); // sidebar button
    await h.tapText('Add expense');
    await h.tapText('5');
    await h.tapText('0');
    expect(find.text('Rs 50'), findsOneWidget);
  });
}
