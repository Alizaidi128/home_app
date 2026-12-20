/// <reference path="../pb_data/types.d.ts" />

// Home app sync. One collection holds every synced row of every table as a
// record: which table, its uid, when it was edited, whether it was deleted and
// the column values as JSON. Any signed-in user may read and write (Ali and his
// wife share one household); nobody can delete records over the API.
// Public sign-up is switched off: accounts are made by hand in the admin UI.
migrate(
  (app) => {
    const signedIn = "@request.auth.id != ''";

    const rows = new Collection({
      type: "base",
      name: "sync_rows",
      listRule: signedIn,
      viewRule: signedIn,
      createRule: signedIn,
      updateRule: signedIn,
      deleteRule: null,
      fields: [
        { type: "text", name: "tbl", required: true, max: 60 },
        { type: "text", name: "uid", required: true, max: 500 },
        { type: "number", name: "ts", required: true },
        { type: "bool", name: "deleted" },
        { type: "json", name: "data", maxSize: 5000000 },
        { type: "autodate", name: "created", onCreate: true },
        { type: "autodate", name: "updated", onCreate: true, onUpdate: true },
      ],
      indexes: [
        "CREATE INDEX idx_sync_rows_updated ON sync_rows (updated)",
        "CREATE INDEX idx_sync_rows_key ON sync_rows (tbl, uid)",
      ],
    });
    app.save(rows);

    const users = app.findCollectionByNameOrId("users");
    users.createRule = null; // no self sign-up
    users.authToken.duration = 31536000; // stay signed in for a year
    app.save(users);
  },
  (app) => {
    app.delete(app.findCollectionByNameOrId("sync_rows"));
  },
);
