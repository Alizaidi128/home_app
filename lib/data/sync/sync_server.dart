/// One synced row as it travels to and from the server.
class RemoteRow {
  const RemoteRow({
    required this.tbl,
    required this.uid,
    required this.ts,
    required this.data,
    this.deleted = false,
    this.updated = '',
  });

  final String tbl;
  final String uid;

  /// When the row was last edited (or deleted) on the device that made the
  /// change, in milliseconds. The later one wins.
  final int ts;
  final bool deleted;

  /// Column values; references to other rows hold the other row's uid.
  final Map<String, Object?> data;

  /// The server's own change marker (sort key for pulling). Empty on rows that
  /// are about to be pushed.
  final String updated;
}

/// What the sync engine needs from a server. PocketBase is the real one; the
/// tests use an in-memory fake.
abstract class SyncServer {
  /// Every row the server changed at or after [cursor] ('' = everything),
  /// oldest change first.
  Future<List<RemoteRow>> pullSince(String cursor);

  /// Stores [rows], replacing any row with the same table and uid. Set
  /// [expectNew] when most rows are probably not on the server yet.
  Future<void> push(List<RemoteRow> rows, {bool expectNew = false});

  /// How many rows the server holds (to tell a fresh server from a used one).
  Future<int> countRows();

  /// Trades the saved login for a fresh one so it does not run out.
  Future<String> refreshToken();
}

/// A problem the user can read: no connection, wrong password, server error.
class SyncException implements Exception {
  const SyncException(this.message, {this.signInAgain = false});
  final String message;

  /// The saved login no longer works.
  final bool signInAgain;

  @override
  String toString() => message;
}
