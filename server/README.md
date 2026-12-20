# Home sync server

PocketBase (one exe, free, MIT licence) holds the shared copy of the data. The
phone and the PC each keep their own database and sync with it.

Files here are copied to the server folder (`D:\Personal\home_app_server` on
Ali's PC) next to `pocketbase.exe`:

- `pb_migrations/` creates the `sync_rows` collection and closes public sign-up
  the first time the server starts.
- `start_server.ps1` starts the server on the Tailscale address only.

The data lives in `pb_data` next to the exe. Back that folder up.

## Starting the server

- `start_server.ps1`: start it in a visible window (stop with Ctrl+C).
- `install_autostart.ps1`: start it hidden at every Windows login, once Tailscale
  is connected (a shortcut in the user's Startup folder). `remove_autostart.ps1`
  undoes it. Logs: `autostart.log`, `server.log`, `server.err.log`.
- `stop_server.ps1`: stop the background server.
