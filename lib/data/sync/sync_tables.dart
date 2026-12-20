/// What the sync needs to know about each synced table, and the SQL that keeps
/// `uid`, `updated_at` and the tombstones up to date by itself.
///
/// Triggers do the bookkeeping so no repository has to remember it: an insert
/// gets a uid and a timestamp, an update refreshes the timestamp, a delete
/// leaves a tombstone. While the sync engine applies rows from the server it
/// sets the `_sync_applying` flag (a row in `app_settings`) and the triggers
/// stand aside, so changes that came from the server are not sent back as if
/// they were new.
library;

class SyncTable {
  const SyncTable(this.name, this.columns, {this.fks = const {}, this.uidSql});

  final String name;

  /// Data columns, without `id`, `uid` and `updated_at`.
  final List<String> columns;

  /// Foreign-key column -> parent table. On the wire these hold the parent's
  /// uid, because local integer ids differ between devices.
  final Map<String, String> fks;

  /// SQL for a fixed uid, with `{r}` standing for `NEW.` (or nothing). Rows
  /// that can only exist once (a category named Rent, the budget of one month)
  /// get the same uid on every device, so two devices that each created
  /// "Milk" before syncing end up with one Milk.
  final String? uidSql;
}

/// Parents first, so a row's references exist before the row is applied.
const syncTables = <SyncTable>[
  SyncTable('categories', [
    'name',
    'icon',
    'color_index',
    'sort_order',
    'archived',
  ], uidSql: "'c' || hex({r}name)"),
  SyncTable('grocery_categories', [
    'name',
    'sort_order',
  ], uidSql: "'g' || hex({r}name)"),
  SyncTable(
    'grocery_items',
    [
      'name',
      'category_id',
      'default_unit',
      'rate',
      'rate_updated_on',
      'usual_qty',
      'archived',
    ],
    fks: {'category_id': 'grocery_categories'},
    uidSql: "'i' || hex({r}name)",
  ),
  SyncTable('grocery_lists', [
    'year',
    'month',
    'created_at',
  ], uidSql: "'l' || {r}year || '-' || {r}month"),
  SyncTable('budgets', [
    'year',
    'month',
    'amount',
  ], uidSql: "'b' || {r}year || '-' || {r}month"),
  SyncTable(
    'bills',
    [
      'name',
      'amount',
      'icon',
      'category_id',
      'repeat',
      'due_date',
      'due_day',
      'last_paid_on',
      'active',
      'created_at',
    ],
    fks: {'category_id': 'categories'},
  ),
  SyncTable(
    'grocery_lines',
    [
      'list_id',
      'item_id',
      'qty',
      'unit',
      'est_unit_price',
      'actual_paid',
      'bought',
      'store',
      'notes',
    ],
    fks: {'list_id': 'grocery_lists', 'item_id': 'grocery_items'},
  ),
  SyncTable(
    'grocery_prices',
    ['item_id', 'price', 'unit', 'date'],
    fks: {'item_id': 'grocery_items'},
  ),
  SyncTable(
    'expenses',
    [
      'title',
      'category_id',
      'amount',
      'date',
      'note',
      'bill_id',
      'grocery_line_id',
      'created_at',
    ],
    fks: {
      'category_id': 'categories',
      'bill_id': 'bills',
      'grocery_line_id': 'grocery_lines',
    },
  ),
];

SyncTable syncTable(String name) =>
    syncTables.firstWhere((t) => t.name == name);

/// Settings row that is present while the engine applies server rows.
const syncApplyingKey = '_sync_applying';

/// Milliseconds since 1970, in SQL. Works on every SQLite version.
const sqlNowMs = "CAST((julianday('now') - 2440587.5) * 86400000 AS INTEGER)";

const _notApplying =
    "NOT EXISTS (SELECT 1 FROM app_settings WHERE key = '$syncApplyingKey')";

String _uidExpr(SyncTable t, String row) {
  final fixed = t.uidSql?.replaceAll('{r}', row);
  const random = 'lower(hex(randomblob(12)))';
  if (fixed == null) return random;
  // A renamed row keeps its old uid, so a new row can find its fixed uid taken.
  return 'CASE WHEN EXISTS (SELECT 1 FROM ${t.name} WHERE uid = ($fixed) '
      'AND id <> ${row}id) THEN $random ELSE ($fixed) END';
}

/// Statements that (re)install the triggers and indexes. Safe to run on every
/// open: they are dropped and created again so a changed definition applies.
List<String> syncTriggerStatements() {
  final out = <String>[];
  for (final t in syncTables) {
    final n = t.name;
    out.addAll([
      'CREATE INDEX IF NOT EXISTS ${n}_uid ON $n (uid)',
      'DROP TRIGGER IF EXISTS sync_${n}_ai',
      'DROP TRIGGER IF EXISTS sync_${n}_au',
      'DROP TRIGGER IF EXISTS sync_${n}_ad',
      '''
CREATE TRIGGER sync_${n}_ai AFTER INSERT ON $n WHEN $_notApplying
BEGIN
  UPDATE $n SET uid = CASE WHEN uid = '' THEN ${_uidExpr(t, 'NEW.')} ELSE uid END,
    updated_at = $sqlNowMs WHERE id = NEW.id;
  DELETE FROM sync_tombstones WHERE tbl = '$n'
    AND uid = (SELECT uid FROM $n WHERE id = NEW.id);
END''',
      '''
CREATE TRIGGER sync_${n}_au AFTER UPDATE OF ${t.columns.join(', ')} ON $n
WHEN $_notApplying
BEGIN
  UPDATE $n SET updated_at = $sqlNowMs WHERE id = NEW.id;
END''',
      '''
CREATE TRIGGER sync_${n}_ad AFTER DELETE ON $n
WHEN $_notApplying AND OLD.uid <> ''
BEGIN
  INSERT OR REPLACE INTO sync_tombstones (tbl, uid, deleted_at)
    VALUES ('$n', OLD.uid, $sqlNowMs);
END''',
    ]);
  }
  return out;
}

/// Gives every existing row a uid and a timestamp (the schema 4 -> 5 step).
List<String> syncBackfillStatements() => [
  for (final t in syncTables)
    "UPDATE ${t.name} SET uid = ${t.uidSql == null ? 'lower(hex(randomblob(12)))' : t.uidSql!.replaceAll('{r}', '')}, "
        "updated_at = $sqlNowMs WHERE uid = ''",
];
