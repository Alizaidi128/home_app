# Home

Personal flat, money and grocery manager. Flutter, Android + Windows.

Pinned to Flutter 3.50.3 (see `.fvmrc`). All figures in the app are sample data until the database phase.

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
- `lib/core` shared widgets (AppCard, CountUp, AppProgress, Pressable, Pill) and PKR formatting
- `lib/features` home, expenses (+ add), bills, groceries, more
- `lib/data/sample.dart` sample data, replaced by Drift later
- Font: Manrope (bundled in `assets/fonts`). Icons: Lucide via `lucide_icons_flutter`.

## Next

Drift schema (encrypted SQLite) → real data in each screen → sync over Tailscale → backup → app lock.
