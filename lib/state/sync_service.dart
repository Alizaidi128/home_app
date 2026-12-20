import 'dart:async';

import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/sync/pocketbase_server.dart';
import '../data/sync/sync_engine.dart';
import '../data/sync/sync_server.dart';
import '../data/sync/sync_tables.dart';
import 'db_providers.dart';
import 'providers.dart';

class SyncState {
  const SyncState({
    this.url = '',
    this.email = '',
    this.signedIn = false,
    this.syncing = false,
    this.lastSyncAt,
    this.error,
    this.signInAgain = false,
    this.needsChoice = false,
  });

  final String url;
  final String email;
  final bool signedIn;
  final bool syncing;
  final DateTime? lastSyncAt;

  /// Why the last sync failed, in words for the user.
  final String? error;

  /// The saved login no longer works.
  final bool signInAgain;

  /// Signed in, but this device has never synced and the server already holds
  /// data: the user has to pick "use the server's copy" or "merge" first.
  final bool needsChoice;

  SyncState copyWith({
    String? url,
    String? email,
    bool? signedIn,
    bool? syncing,
    DateTime? lastSyncAt,
    Object? error = _keep,
    bool? signInAgain,
    bool? needsChoice,
  }) => SyncState(
    url: url ?? this.url,
    email: email ?? this.email,
    signedIn: signedIn ?? this.signedIn,
    syncing: syncing ?? this.syncing,
    lastSyncAt: lastSyncAt ?? this.lastSyncAt,
    error: identical(error, _keep) ? this.error : error as String?,
    signInAgain: signInAgain ?? this.signInAgain,
    needsChoice: needsChoice ?? this.needsChoice,
  );
}

const _keep = Object();

/// Builds the server connection; tests replace it with a fake.
typedef ServerFactory = SyncServer Function(String url, String token);

final syncServerFactoryProvider = Provider<ServerFactory>(
  (ref) =>
      (url, token) => PocketBaseServer(baseUrl: url, token: token),
);

/// Signs in with the server; tests replace it.
typedef SignInFn = Future<String> Function(
  String url,
  String email,
  String password,
);

final syncSignInProvider = Provider<SignInFn>(
  (ref) =>
      (url, email, password) => PocketBaseServer.signIn(
        baseUrl: url,
        email: email,
        password: password,
      ),
);

/// Keeps this device's data in step with the home server: after every change,
/// every minute, when the app comes back to the front, and on "Sync now".
class SyncService extends Notifier<SyncState> {
  static const _urlKey = 'sync_url';
  static const _emailKey = 'sync_email';
  static const _tokenKey = 'sync_token';
  static const _lastKey = 'sync_last_at';

  Timer? _tick;
  Timer? _debounce;
  bool _busy = false;

  @override
  SyncState build() {
    final s = ref.read(settingsProvider);
    final token = s[_tokenKey] ?? '';
    final last = int.tryParse(s[_lastKey] ?? '');
    final initial = SyncState(
      url: s[_urlKey] ?? '',
      email: s[_emailKey] ?? '',
      signedIn: token.isNotEmpty,
      lastSyncAt: last == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(last),
    );
    if (initial.signedIn) _startAuto();
    ref.onDispose(_stopAuto);
    return initial;
  }

  String get _token => ref.read(settingsProvider)[_tokenKey] ?? '';

  void _put(String key, String value) =>
      ref.read(settingsProvider.notifier).put(key, value);

  // ----------------------------------------------------------- automatic

  StreamSubscription<dynamic>? _changes;
  AppLifecycleListener? _lifecycle;

  void _startAuto() {
    _stopAuto();
    final db = ref.read(databaseProvider);
    _changes = db
        .tableUpdates(
          TableUpdateQuery.onAllTables([
            for (final t in db.allTables)
              if (syncTables.any((s) => s.name == t.actualTableName)) t,
          ]),
        )
        .listen((_) {
          if (_busy) return;
          _debounce?.cancel();
          _debounce = Timer(const Duration(seconds: 3), syncNow);
        });
    _tick = Timer.periodic(const Duration(minutes: 1), (_) => syncNow());
    _lifecycle = AppLifecycleListener(onResume: syncNow);
    // The first sync of a session, shortly after the screens are up.
    _debounce = Timer(const Duration(seconds: 2), syncNow);
  }

  void _stopAuto() {
    _changes?.cancel();
    _tick?.cancel();
    _debounce?.cancel();
    _lifecycle?.dispose();
    _changes = _tick = _debounce = _lifecycle = null;
  }

  // -------------------------------------------------------------- actions

  SyncEngine get _engine => SyncEngine(
    ref.read(databaseProvider),
    ref.read(syncServerFactoryProvider)(state.url, _token),
  );

  /// Signs in and saves the login. Returns true when the server already holds
  /// data and this device has never synced: the caller must then ask whether
  /// to take the server's copy or merge, and call [firstSync]. Otherwise the
  /// first sync has already run.
  Future<bool> signIn({
    required String url,
    required String email,
    required String password,
  }) async {
    final clean = PocketBaseServer.normalizeUrl(url);
    final token = await ref.read(syncSignInProvider)(clean, email, password);
    if (clean != state.url) await _forgetSyncPosition();
    _put(_urlKey, clean);
    _put(_emailKey, email.trim());
    _put(_tokenKey, token);
    state = SyncState(url: clean, email: email.trim(), signedIn: true);
    _startAuto();
    await syncNow();
    return state.needsChoice;
  }

  /// The first sync on a device. [useServerCopy] drops what is on this
  /// device and takes the server's data; otherwise the two are merged.
  Future<void> firstSync({required bool useServerCopy}) async {
    if (_busy) return;
    _busy = true;
    state = state.copyWith(syncing: true, error: null);
    try {
      final engine = _engine;
      if (useServerCopy) {
        await engine.replaceWithServer();
      } else {
        await engine.sync();
      }
      _done();
    } on SyncException catch (e) {
      _failed(e);
    } finally {
      _busy = false;
    }
  }

  /// Syncs now, unless a sync is already running or nobody is signed in.
  Future<void> syncNow() async {
    if (_busy || !state.signedIn || state.url.isEmpty) return;
    _busy = true;
    state = state.copyWith(syncing: true, error: null);
    try {
      await _refreshToken();
      final engine = _engine;
      if (!await engine.hasSynced() &&
          await ref
                  .read(syncServerFactoryProvider)(state.url, _token)
                  .countRows() >
              0) {
        // A new device meeting a used server: never merge without asking.
        state = state.copyWith(syncing: false, needsChoice: true);
        return;
      }
      await engine.sync();
      _done();
    } on SyncException catch (e) {
      _failed(e);
    } on Object catch (e) {
      _failed(SyncException('Sync failed: $e'));
    } finally {
      _busy = false;
    }
  }

  Future<void> _refreshToken() async {
    final server = ref.read(syncServerFactoryProvider)(state.url, _token);
    try {
      _put(_tokenKey, await server.refreshToken());
    } on SyncException catch (e) {
      // Offline is fine (the next step reports it); a dead login is not.
      if (e.signInAgain) rethrow;
    }
  }

  void _done() {
    final now = DateTime.now();
    _put(_lastKey, '${now.millisecondsSinceEpoch}');
    state = state.copyWith(
      syncing: false,
      lastSyncAt: now,
      error: null,
      signInAgain: false,
      needsChoice: false,
    );
  }

  void _failed(SyncException e) => state = state.copyWith(
    syncing: false,
    error: e.message,
    signInAgain: e.signInAgain,
  );

  /// Stops syncing on this device. Nothing is deleted here or on the server.
  void signOut() {
    _stopAuto();
    _put(_tokenKey, '');
    state = SyncState(url: state.url, email: state.email);
  }

  Future<void> _forgetSyncPosition() async {
    final db = ref.read(databaseProvider);
    await db.customStatement(
      "DELETE FROM app_settings WHERE key IN ('sync_cursor', 'sync_last_push', 'sync_has_synced')",
    );
  }
}

final syncProvider = NotifierProvider<SyncService, SyncState>(SyncService.new);
