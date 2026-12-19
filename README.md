# Home

Personal flat, money and grocery manager. Flutter, Android + Windows.

Pinned to Flutter 3.50.3 (see `.fvmrc`). Data lives in a local SQLite database (Drift); on Windows it is `D:\Personal\home_app_db\home.sqlite` (override with `--dart-define=HOME_DB_DIR=<folder>`). Windows builds need Developer Mode turned on.

## Run

```powershell
flutter pub get
flutter run -d windows        # fastest loop, no Gradle involved
flutter run -d <phone-id>     # real phone, profile mode: flutter run --profile
```

## Check

```powershell
flutter analyze
flutter test
```

`tool_shots/shots_test.dart` renders PNG screenshots of key screens:
`flutter test tool_shots/shots_test.dart --update-goldens` (writes to `tool_shots/out/`).

## Layout

- `lib/app` theme tokens, theme, router, adaptive shell (sidebar >= 840 px, bottom bar below), motion helper
- `lib/core` shared widgets (AppCard, HeroCard, GlassPanel, CircleAction, CountUp, AppProgress, Pressable, Pill, SwipeRow) and PKR formatting
- `lib/features` home, expenses (+ add), bills, groceries, more
- `lib/data` Drift tables and database (`db`), one repository per area (`repositories`), `starter_catalogue.dart` (the grocery groups, items and rates from the Excel, loaded into a new or upgraded database)
- `lib/state` Riverpod providers (UI state and database streams)
- Font: Manrope (bundled in `assets/fonts`). Icons: Lucide via `lucide_icons_flutter`.

## Next

Run on the phone → sync over Tailscale → backup and app lock (and database encryption) → charts, export and import of the Excel month tabs.
