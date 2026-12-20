// Runs the sync engine against a REAL PocketBase server (a scratch one, never
// Ali's data). Not part of `flutter test`. Start a throwaway server first,
// then:
//   flutter test integration_manual/pocketbase_e2e_test.dart ^
//     --dart-define=PB_URL=http://127.0.0.1:8099 ^
//     --dart-define=PB_ADMIN=test-admin@example.com ^
//     --dart-define=PB_ADMIN_PASSWORD=...
import 'dart:convert';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:home_app/data/sync/pocketbase_server.dart';
import 'package:home_app/data/sync/sync_server.dart';
import 'package:home_app/data/db/month.dart';
import 'package:http/http.dart' as http;

import '../test/helpers/sync_support.dart';

const url = String.fromEnvironment('PB_URL');
const admin = String.fromEnvironment('PB_ADMIN');
const adminPassword = String.fromEnvironment('PB_ADMIN_PASSWORD');

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('two devices sync through a real PocketBase', () async {
    if (url.isEmpty) {
      fail('Pass --dart-define=PB_URL=... (see the file header)');
    }
    final c = http.Client();
    final su = await c.post(
      Uri.parse('$url/api/collections/_superusers/auth-with-password'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'identity': admin, 'password': adminPassword}),
    );
    expect(su.statusCode, 200, reason: su.body);
    final suToken = jsonDecode(su.body)['token'] as String;

    final email = 'e2e${DateTime.now().millisecondsSinceEpoch}@example.com';
    const pw = 'E2e-test-password-1';
    final mk = await c.post(
      Uri.parse('$url/api/collections/users/records'),
      headers: {'Content-Type': 'application/json', 'Authorization': suToken},
      body: jsonEncode({
        'email': email,
        'password': pw,
        'passwordConfirm': pw,
        'emailVisibility': true,
      }),
    );
    expect(mk.statusCode, 200, reason: mk.body);

    // Wrong password is a readable error; public sign-up is closed.
    await expectLater(
      PocketBaseServer.signIn(baseUrl: url, email: email, password: 'nope'),
      throwsA(isA<SyncException>()),
    );
    final signup = await c.post(
      Uri.parse('$url/api/collections/users/records'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'email': 'x$email',
        'password': pw,
        'passwordConfirm': pw,
      }),
    );
    expect(
      signup.statusCode,
      anyOf(400, 403),
      reason: 'sign-up must be closed',
    );

    final token = await PocketBaseServer.signIn(
      baseUrl: url,
      email: email,
      password: pw,
    );
    final server = PocketBaseServer(baseUrl: url, token: token);
    expect(await server.refreshToken(), isNotEmpty);
    expect(await server.countRows(), 0);

    final a = Device(server);
    final b = Device(server);
    addTearDown(() async {
      await a.db.close();
      await b.db.close();
    });

    // A has data: an expense, and a ticked grocery line.
    await a.addExpense('Rent', 65000);
    final cat = await a.grocery.findOrCreateCategory('Vegetables');
    final item = await a.grocery.findOrCreateItem(
      name: 'Onion',
      categoryId: cat,
    );
    final list = await a.grocery.getOrCreateList(const Month(2026, 12));
    final line = await a.grocery.addLine(
      listId: list.id,
      itemId: item.id,
      qty: 2,
      unit: 'kg',
      estUnitPrice: 100,
    );
    await a.grocery.setBought(line, true);
    final first = await a.engine.sync();
    expect(first.pushed, greaterThan(10));
    expect(await server.countRows(), first.pushed);

    // B is a fresh device with sample junk: it takes the server's copy.
    await b.addExpense('Sample junk', 1);
    final took = await b.engine.replaceWithServer();
    expect(took.pulled, greaterThan(10));
    expect(
      (await b.q('SELECT title FROM expenses ORDER BY title'))
          .map((r) => r['title']),
      ['Onion', 'Rent'],
    );

    // An edit and a delete travel both ways.
    await b.db.customStatement(
      "UPDATE expenses SET amount = 66000 WHERE title = 'Rent'",
    );
    await b.engine.sync();
    await a.engine.sync();
    expect(
      (await a.q("SELECT amount FROM expenses WHERE title = 'Rent'"))
          .single['amount'],
      66000,
    );

    await a.db.customStatement("DELETE FROM expenses WHERE title = 'Rent'");
    await a.engine.sync();
    await b.engine.sync();
    expect(await b.q("SELECT * FROM expenses WHERE title = 'Rent'"), isEmpty);

    // And it goes quiet.
    for (var i = 0; i < 2; i++) {
      await a.engine.sync();
      await b.engine.sync();
    }
    final ra = await a.engine.sync();
    final rb = await b.engine.sync();
    expect([ra.pulled, ra.pushed, rb.pulled, rb.pushed], [0, 0, 0, 0]);
  });
}
