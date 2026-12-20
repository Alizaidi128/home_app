import 'package:material_ui/material_ui.dart' show FilledButton;
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:home_app/state/sync_service.dart';

import 'helpers/harness.dart';
import 'helpers/sync_support.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  testWidgets('More: connect to the server, sync, sign out', (tester) async {
    final h = await harness(tester);
    final server = FakeServer();
    await h.open(
      '/more',
      size: phoneTall,
      overrides: [
        syncSignInProvider.overrideWithValue((u, e, p) async => 'token'),
        syncServerFactoryProvider.overrideWithValue((u, t) => server),
      ],
    );
    expect(find.textContaining('Not connected'), findsOneWidget);

    await h.tapText('Connect');
    await tester.enterText(h.field('Server address'), '100.1.2.3:8090');
    await tester.enterText(h.field('Email'), 'ali@example.com');
    await tester.enterText(h.field('Password'), 'secret');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Connect').last);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 1)),
    );
    await h.settle();

    expect(find.text('Synced just now'), findsOneWidget);
    expect(find.text('Sync now'), findsOneWidget);
    // The first sync sent this device's rows to the (empty) server.
    expect(server.rows, isNotEmpty);

    await h.tapText('Sign out');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await h.settle();
    expect(find.textContaining('Not connected'), findsOneWidget);
  });

  testWidgets('a used server asks before touching a new device', (
    tester,
  ) async {
    final h = await harness(tester);
    final server = FakeServer();
    // Someone already synced real data to this server.
    final other = Device(server);
    addTearDown(other.db.close);
    await tester.runAsync(() async {
      await other.addExpense('Real rent', 65000);
      await other.engine.sync();
    });
    await h.run(
      () => h.expenses.add(
        title: 'Sample junk',
        categoryId: 1,
        amount: 5,
        date: testNow,
      ),
    );
    await h.open(
      '/more',
      size: phoneTall,
      overrides: [
        syncSignInProvider.overrideWithValue((u, e, p) async => 'token'),
        syncServerFactoryProvider.overrideWithValue((u, t) => server),
      ],
    );
    await h.tapText('Connect');
    await tester.enterText(h.field('Server address'), '100.1.2.3:8090');
    await tester.enterText(h.field('Email'), 'wife@example.com');
    await tester.enterText(h.field('Password'), 'secret');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Connect').last);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 1)),
    );
    await h.settle();

    expect(find.text('The server already has data'), findsOneWidget);
    await h.tapText('Use server copy');
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 1)),
    );
    await h.settle();

    final titles = await h.run(
      () async => [
        for (final e in await h.expenses.watchAll().first) e.expense.title,
      ],
    );
    expect(titles, ['Real rent']);
    expect(find.text('Synced just now'), findsOneWidget);
  });
}
