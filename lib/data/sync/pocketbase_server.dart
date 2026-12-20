import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'sync_server.dart';

/// Talks to a PocketBase server that has the `sync_rows` collection from
/// `server/pb_migrations`. One record per synced row.
class PocketBaseServer implements SyncServer {
  PocketBaseServer({
    required String baseUrl,
    required this.token,
    http.Client? client,
  }) : baseUrl = normalizeUrl(baseUrl),
       _http = client ?? http.Client();

  final String baseUrl;
  final String token;
  final http.Client _http;

  static const collection = 'sync_rows';
  static const _timeout = Duration(seconds: 20);

  /// "100.1.2.3:8090" -> "http://100.1.2.3:8090"; no trailing slash.
  static String normalizeUrl(String input) {
    var s = input.trim();
    if (s.isEmpty) return s;
    if (!s.contains('://')) s = 'http://$s';
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    return s;
  }

  /// Signs in with an email and password. Returns the login token.
  static Future<String> signIn({
    required String baseUrl,
    required String email,
    required String password,
    http.Client? client,
  }) async {
    final c = client ?? http.Client();
    final res = await _guard(
      () => c.post(
        Uri.parse(
          '${normalizeUrl(baseUrl)}/api/collections/users/auth-with-password',
        ),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'identity': email.trim(), 'password': password}),
      ),
    );
    if (res.statusCode == 400) {
      throw const SyncException('Wrong email or password.');
    }
    _check(res);
    return (jsonDecode(res.body) as Map<String, dynamic>)['token'] as String;
  }

  @override
  Future<String> refreshToken() async {
    final res = await _guard(
      () => _http.post(
        Uri.parse('$baseUrl/api/collections/users/auth-refresh'),
        headers: _headers,
      ),
    );
    _check(res);
    return (jsonDecode(res.body) as Map<String, dynamic>)['token'] as String;
  }

  Map<String, String> get _headers => {
    'Authorization': token,
    'Content-Type': 'application/json',
  };

  Uri _records([Map<String, String>? query, String? id]) => Uri.parse(
    '$baseUrl/api/collections/$collection/records${id == null ? '' : '/$id'}',
  ).replace(queryParameters: query);

  @override
  Future<List<RemoteRow>> pullSince(String cursor) async {
    final out = <RemoteRow>[];
    for (var page = 1; ; page++) {
      final res = await _guard(
        () => _http.get(
          _records({
            'page': '$page',
            'perPage': '500',
            'sort': 'updated,id',
            'skipTotal': '1',
            if (cursor.isNotEmpty) 'filter': 'updated >= "$cursor"',
          }),
          headers: _headers,
        ),
      );
      _check(res);
      final items =
          (jsonDecode(res.body) as Map<String, dynamic>)['items'] as List;
      for (final i in items) {
        out.add(_fromJson(i as Map<String, dynamic>));
      }
      if (items.length < 500) return out;
    }
  }

  @override
  Future<int> countRows() async {
    final res = await _guard(
      () =>
          _http.get(_records({'page': '1', 'perPage': '1'}), headers: _headers),
    );
    _check(res);
    return (jsonDecode(res.body) as Map<String, dynamic>)['totalItems'] as int;
  }

  @override
  Future<void> push(List<RemoteRow> rows, {bool expectNew = false}) async {
    const parallel = 6;
    for (var i = 0; i < rows.length; i += parallel) {
      await Future.wait([
        for (final r in rows.skip(i).take(parallel)) _upsert(r, expectNew),
      ]);
    }
  }

  Future<void> _upsert(RemoteRow r, bool createFirst) async {
    final id = recordId(r.tbl, r.uid);
    final fields = {
      'tbl': r.tbl,
      'uid': r.uid,
      'ts': r.ts,
      'deleted': r.deleted,
      'data': r.data,
    };
    final createBody = jsonEncode({'id': id, ...fields});
    final updateBody = jsonEncode(fields);
    Future<http.Response> create() => _guard(
      () => _http.post(_records(), headers: _headers, body: createBody),
    );
    Future<http.Response> update() => _guard(
      () =>
          _http.patch(_records(null, id), headers: _headers, body: updateBody),
    );
    var res = await (createFirst ? create() : update());
    // 404: no such record yet. 400: the id is taken (create) - so update.
    if (createFirst && res.statusCode == 400) {
      res = await update();
    } else if (!createFirst && res.statusCode == 404) {
      res = await create();
    }
    _check(res);
  }

  RemoteRow _fromJson(Map<String, dynamic> j) => RemoteRow(
    tbl: j['tbl'] as String,
    uid: j['uid'] as String,
    ts: (j['ts'] as num).toInt(),
    deleted: j['deleted'] == true,
    data: Map<String, Object?>.from((j['data'] as Map?) ?? const {}),
    updated: j['updated'] as String,
  );

  /// The server's record id for a row: 15 letters and digits derived from the
  /// table and uid, so a row can be found without searching for it. (Three
  /// 32-bit hashes; written without 64-bit maths so it also runs on the web.)
  static String recordId(String tbl, String uid) {
    final bytes = utf8.encode('$tbl|$uid');
    const seeds = [0x811c9dc5, 0x9747b28c, 0x2f0b3a5d];
    const alphabet = 'abcdefghijklmnopqrstuvwxyz234567';
    final bits = StringBuffer();
    for (final seed in seeds) {
      var h = seed;
      for (final b in bytes) {
        h = _mul32(h ^ b, 16777619);
      }
      h ^= h >>> 16;
      h = _mul32(h, 0x85ebca6b);
      h ^= h >>> 13;
      h = _mul32(h, 0xc2b2ae35);
      h ^= h >>> 16;
      bits.write(h.toRadixString(2).padLeft(32, '0'));
    }
    final s = bits.toString();
    return [
      for (var i = 0; i < 15; i++)
        alphabet[int.parse(s.substring(i * 5, i * 5 + 5), radix: 2)],
    ].join();
  }

  static int _mul32(int a, int b) =>
      ((a & 0xffff) * b + ((((a >>> 16) * b) & 0xffff) << 16)) & 0xffffffff;

  static Future<http.Response> _guard(
    Future<http.Response> Function() send,
  ) async {
    try {
      return await send().timeout(_timeout);
    } on TimeoutException {
      throw const SyncException('The server did not answer in time.');
    } on Object catch (e) {
      throw SyncException('Cannot reach the server ($e).');
    }
  }

  static void _check(http.Response res) {
    if (res.statusCode >= 200 && res.statusCode < 300) return;
    if (res.statusCode == 401 || res.statusCode == 403) {
      throw const SyncException(
        'Your login has expired. Sign in again.',
        signInAgain: true,
      );
    }
    var detail = '';
    try {
      detail = (jsonDecode(res.body) as Map<String, dynamic>)['message']
          .toString();
    } on Object {
      detail = res.body;
    }
    throw SyncException('Server error ${res.statusCode}: $detail');
  }
}
