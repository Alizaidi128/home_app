# Home: personal flat, money and grocery manager

Owner: Ali, a software engineer in Karachi. Personal project for his new rental flat, to replace Excel. His wife will also use it. Currency is PKR, shown with South Asian grouping (Rs 1,24,500) via `pkr()` in `lib/core/format.dart`.

## How to work with Ali (read first)

- **Ask before building.** Do not start any phase, feature or refactor until Ali says go. Propose what you will do, then wait. This applies even when the plan looks obvious.
- One phase at a time. After each phase: `flutter analyze` and `flutter test` must pass, then suggest a git commit.
- Do not upgrade Flutter, Dart or any package without asking.
- Keep this project fully separate from his office tools (for example Vaultier). Never read, link or import from them.
- Be direct. If something is risky or likely to break, say so before doing it.

## History and decisions (from the planning chat)

1. Started as a grocery list converted to Excel, with a category and sub-category idea (category Vegetables, items Onion, Potato). Ali then decided to build his own modern app for desktop and phone instead, starting with rental-flat expenses and growing into a fuller household package.
2. **No paid hosting.** Local-first: every device has its own SQLite database and works offline. A small sync service runs on his Windows PC and is reached from phones over **Tailscale** (free personal plan). Supabase free tier was considered only as a fallback (pauses after a week of inactivity, third-party data), so it is not the plan.
3. **Flutter**, one codebase for Windows and Android. Chosen because fluid UI is the top priority. He is comfortable with Flutter but strongly dislikes Android Studio (heavy, and days lost to Gradle and library version fights).
4. **Avoiding Android pain:** VS Code plus Android command-line tools only, no Android Studio. Develop mostly on the Windows target (hot reload, no Gradle). Test on a real phone over wireless debugging, not the emulator. Pin Flutter and JDK 17, pin exact package versions, commit `pubspec.lock`, upgrade one thing at a time on a branch, prefer few native plugins. Build release APKs in GitHub Actions (`.github/workflows/android.yml`).
5. **Design:** "Warm paper, deep teal", Manrope font (bundled), **Lucide icons only** via `lucide_icons_flutter`. Ali explicitly said: no AI-style icons. He approved the colour scheme and the mockups. Hairline borders. **Soft depth added later at Ali's request (the original "no shadows" is superseded):** layered tinted shadows (`Depth` in `tokens.dart`), a teal gradient hero card, ambient colour glows behind pages, a floating frosted-glass tab bar and bottom sheets (switch in More; blur is cheap to turn off on slow phones), press-to-sink cards. No true 3D, no 3D icons. Tokens live in `lib/app/tokens.dart` and are the source of truth.
6. **Motion matters:** 180-240 ms ease-out, fade-through page transitions, staggered entrances, count-up numbers once, progress bars fill on load, press-scale on taps. Everything must respect reduce-motion (`reduceMotion()` in `lib/app/motion.dart`).
7. Discarded ideas: a custom app for his car (not interested anymore). Do not add vehicle features.

## Current state (Phases 0 to 3 done; every screen reads and writes the database)

Starter project runs on Windows and was checked by Ali ("the UI is great"). Android: the debug and release APKs build (Phase 4 started); first run on a phone is Ali's step.

- Flutter 3.50.3 stable (Dart 3.14.3), pinned in `.fvmrc`. SDK at `D:\src\flutter`.
- Windows build uses Visual Studio Build Tools 2022 (C++ workload present). JDK 17. **Android SDK is at `D:\A\SDK`** (Ali's own; platform-tools, platforms 35 and 37, build-tools 36, NDK 28.2, CMake 3.22.1; the `cmdline-tools` component is still missing, so `flutter doctor` warns but builds work). Flutter is pointed at it with `flutter config --android-sdk D:\A\SDK` (no global `ANDROID_HOME`). **Run `flutter build apk` from a normal terminal, not from Claude's sandboxed shell: Gradle cannot open its loopback socket there** ("Unable to establish loopback connection"). `android/local.properties` (git-ignored) is rewritten by Flutter on each build with `sdk.dir`; if it ever says `C:\\`, the Flutter SDK setting was lost (Gradle then scans all of C: for minutes). First Gradle build takes ~10 min and downloads ~2 GB (Gradle, NDK); later ones are quicker.
- Flutter 3.50 deprecates `package:flutter/material.dart`. **Import `package:material_ui/material_ui.dart`** as the project does.
- Packages: `flutter_riverpod` 3, `go_router` 18, `lucide_icons_flutter`, `flutter_animate`, `material_ui`. Phase 2 added, pinned exactly: `drift` 2.36.0, `drift_flutter` 0.3.1, `path_provider` 2.1.7, dev `drift_dev` 2.36.0 and `build_runner` 2.17.2.
- **Database (Phase 2, unencrypted by Ali's decision; encryption is deferred to Phase 6).** Drift on SQLite, schema version 4 (v3 -> v4 added `expenses.grocery_line_id`; v1 → v2 added the grocery rate list, v2 → v3 an `app_settings` key/value table for theme, glass and hints, which now persist; steps live in `lib/data/db/schema_versions.dart`, generated by `dart run drift_dev schema steps drift_schemas/ lib/data/db/schema_versions.dart`). After changing `lib/data/db/tables.dart` run `dart run build_runner build`, and if the schema changed bump `schemaVersion`, then `dart run drift_dev schema dump lib/data/db/database.dart drift_schemas/` and add a migration step. Generated `*.g.dart` files are committed.
  - Money is whole PKR in integer columns. "Day" dates are local midnight. Month scoping uses `Month` in `lib/data/db/month.dart`.
  - Tables: categories, expenses, bills, grocery_categories, grocery_items (catalogue), grocery_lists (one per month), grocery_lines, budgets. A month with no budget row inherits the latest earlier one. `grocery_items` also holds the rate list: `rate` (whole PKR per `default_unit`), `rate_updated_on`, `usual_qty` (the usual monthly quantity) and `archived` (hidden from pickers but kept for old lists). `grocery_prices` keeps one history row each time an item's rate or unit changes.
  - Paying a bill (`BillRepository.markPaid`) writes an expense with `billId` set and moves a monthly bill to its next due date (keeping its day of month); the Bills "Paid" tab reads those expenses.
  - The database file is `D:\Personal\home_app_db\home.sqlite` on Windows (Ali's choice; override per machine with `--dart-define=HOME_DB_DIR=<folder>`). If the folder cannot be created the app fails loudly rather than using another folder. `main()` opens it before the first frame.
  - **This is Ali's office laptop: use sample or dummy data only here.** Real household data belongs on his personal devices.
- **Windows Developer Mode is now on**, and the Windows app has been built and run against the real database (Home, Spending, Bills, Groceries, Rate list all clicked through). `flutter build windows --debug` takes under a minute; a running `home_app.exe` blocks the rebuild, so close it first.
- Layout: sidebar at width >= 840, bottom bar with raised + button below that. "More" is reached from the Home header on phones. Phones: the tab bar floats over the page (`extendBody`), so `PageBody` leaves 120 px at the bottom, and bottom sheets use the root navigator so they sit above the bar.
- **Phase 3 screens, all on real data:** Home (budget hero "Left this month" / "Over budget by", due soon, where it went, recent; tap the hero to set the budget), Spending (month switcher, category filter, tap a row to edit or delete), Add/edit expense (keypad, category chips, optional title that defaults to the category name, date), Bills (Upcoming/Paid; "Paid" asks for the amount then records an expense and moves the due date; add/edit/delete bills), Groceries (a list per month, grouped by category, tick items, add by typing with suggestions, copy last month, edit qty/unit/estimate/actual paid/store/notes), More (theme, monthly budget).
- **Rate list (done after Phase 3, at Ali's request):** `lib/data/starter_catalogue.dart` holds the 12 groups and 72 items from his Excel "Grocery Monthly Tracker" (Lists tab, rates from the Dec 2026 tab: 38 priced, usual quantities add up to Rs 64,800). A new database gets it on creation; upgrading from schema 1 applies it too, filling gaps only and never overwriting Ali's own edits (`applyStarterCatalogue` is idempotent; tests that want an empty catalogue pass `seedStarterCatalogue: false`). Screen `/groceries/rates` (button on Groceries, tile in More): search, filters (All / Needs price / Old prices, old = 60+ days), tap a price to change it, tap a name for details and price history, add/remove items, manage groups (rename, reorder, delete when empty). Groceries: "Start from my usual list" on an empty month, new lines start from the item's rate, unit and usual quantity, and paying a price 5% or more off the rate offers "Update rate". Ticking an item never changes a rate silently. Removing an item that old lists use only hides it.
- Add expense also works from the keyboard: digits and numpad type the amount, Backspace deletes, Enter saves, Esc closes (typing in the title field is left alone).
- **UI pass (after the rate list):** Home has a "Get started" checklist (ticks itself, hideable), a hero card with a running-spend chart and "vs last month so far", and a Groceries card. Swipe rows (`lib/core/swipe.dart`): Spending left = delete with Undo; Groceries right = bought, left = remove with Undo; Bills right = mark paid. Expenses can carry a note (shown in lists) and Spending has search. Desktop keyboard shortcuts were deliberately left out. **After the first phone test:** More has a "Vibration" switch (on by default; `hapticsProvider`, `tapFeedback(ref)` in `lib/core/haptics.dart`) that gives a light tap on tab bar presses and keypad keys; the Rate list has a scrolling row of group chips under the status chips; on phones `PageBody` leaves the Scaffold-reported tab bar height + 40 (at least 140) at the bottom so the last card clears the floating bar. Widget tests do not draw shadows unless `debugDisableShadows = false` (`tool_shots` does that).
- Design decisions in Phase 3: money is whole rupees. A ticked grocery line is mirrored in Spending as a Groceries expense (`expenses.grocery_line_id`, schema 4; `GroceryRepository._syncExpense`): amount = actual paid, else qty x estimate; unticking, removing the line or "Uncheck all" removes it; a category or date edited in Spending is kept. Groceries has Check all / Uncheck all. The expense `note` column has no UI yet. `nowProvider` does not refresh after midnight. A budget applies from the month it is set and carries forward. Bills default to the Utilities category. The router is a provider (`routerProvider`), not a global.
- `tool_shots/shots_test.dart` renders PNG screenshots with real fonts on seeded in-memory data (it reuses `test/helpers/harness.dart`): `flutter test tool_shots/shots_test.dart --update-goldens`. Normal widget tests use the Ahem font, so icons and text widths differ from the real app.
- Tests: `test/screens_test.dart` drives every screen through the real app against an in-memory database. Use the harness (`harness(tester)`, `h.seed()`, `h.open(route)`); keep the tear-down that pumps one second before closing the database, or drift's stream timers hang the run. Lists only build what fits on screen, so use `phoneTall` when a test needs to see all of a page.
- Git: private repo https://github.com/Alizaidi128/home_app, branch `main`, HTTPS. **Commit locally, but push only when Ali says so.**
- Windows: minimum window 420x640 logical px (`WM_GETMINMAXINFO` in `windows/runner/win32_window.cpp`, DPI-aware). Product name "Home" in `windows/runner/Runner.rc`; the exe stays `home_app.exe`.
- App icon: Lucide `house` in paper `#F5F3EE` on a deep teal `#0E6B5E` rounded square (option A, chosen by Ali). Source in `assets/icon/app_icon.svg`. Regenerate `windows/runner/resources/app_icon.ico` (7 sizes, PNG-compressed) with `flutter test tool_shots/make_icon_test.dart`. The same glyph is meant for the Android launcher icon in Phase 4.
- **Phase 4 done (phone):** the app runs on Ali's phone (Redmi, USB debugging). Profile-mode measurement over 60 s of use: 3,042 frames with Glass on, only 5 slower than 16.7 ms (0.16%); the extra raster cost of glass shows only with the keypad and bottom sheets open (matters only at 120 Hz). Ali chose to leave glass as is. Workflow: debug build with hot reload for UI work (`flutter run -d <phone>`; a new route or provider needs hot restart `R`, native Kotlin needs a rebuild), profile build only for smoothness checks. Vibration works only through `MethodChannel("home/haptics")` in `MainActivity.kt` using USAGE_MEDIA audio attributes, because the phone's system touch-feedback is off and Android drops short TOUCH-usage vibrations; Ali does not want the phone-wide setting on. Glass blur now also covers dialogs and date pickers (`showGlassDialog`, `glassPickerBuilder` in `ui.dart`), all gated on the Glass switch.
- **Savings and All time (after Phase 4):** `lib/features/savings` (More > Savings, Home card): each month's saving = budget (carried forward) minus spent, from the first month with a budget; the running month is shown "so far" and left out of the total. `buildSavings` in `lib/data/repositories/savings.dart`. Spending has an "All time" chip: every month grouped, one card per month. The Home hero chart is a depth ribbon in a glass well (`spend_chart.dart`).
- Not done yet: sync, backup, app lock, charts beyond Home. Phase 5 has not started; the PocketBase-vs-custom choice is Ali's. The grocery catalogue and rates were imported from the Excel; month tabs and the Monthly Expenses sheet were not.

## Folder map

- `lib/app` tokens, theme, router, adaptive shell, motion helper
- `lib/core` shared widgets (AppCard, CountUp, AppProgress, Pressable, Pill, PageBody) and formatting
- `lib/features/<name>` home, expenses, bills, groceries, more
- `lib/data/db` Drift tables, database, `Month` helper; `lib/data/repositories` one repository per area
- `lib/state/providers.dart` UI state; `lib/state/db_providers.dart` database, repositories and the streams screens will watch
- `drift_schemas/` schema dumps used for migrations; `test/data` database and repository tests

## Coding rules

- Keep screens thin. Data access goes through repositories and Riverpod providers, never straight from widgets to the database.
- Use `const` widgets, `ListView.builder` for long lists, targeted Riverpod `select`, database work off the UI thread, `RepaintBoundary` around charts.
- Use the design tokens and `context.palette` / `context.text`. No hard-coded colours or font sizes in screens.
- New icons come from Lucide only.
- Judge smoothness on a real phone in profile mode, not on the emulator.

## Data model notes

- Grocery items belong to a category (sub-category idea): Vegetables > Onion, Potato, Tomato. Typing a new item should be allowed.
- Grocery list per month. Each line: item, qty, unit, estimated price per unit, actual paid, bought yes/no, store, notes. Copy last month's list should be possible.
- Ali's existing Excel ("Grocery Monthly Tracker") has a Lists sheet with categories and items and one tab per month. Use that structure when designing the import in Phase 7.
- Starting categories for spending: Rent, Groceries, Utilities, Transport, Dining, Other (editable).

## Plan

**Phase 0: Foundation.** Done.

**Phase 1: Project setup.** git init and first commit, this CLAUDE.md in place, minimum window size, app name and icon for Windows. Done when Claude Code works in the project following these rules.

**Phase 2: Local database.** Drift with encrypted SQLite. Tables for categories, expenses, bills, grocery items, grocery lists and the budget. Repositories, Riverpod providers, default categories, migrations. Done when data survives closing the app.

**Phase 3: Real screens. Done.** In this order: (1) Add expense and the Spending list with edit and delete, (2) Bills with recurring bills, mark as paid and due dates, (3) Groceries with monthly lists, category and item picker, copy last month, actual vs estimated price, (4) Home dashboard from real data, (5) budget setting and "left this month". Done when Ali can run his month in the app instead of Excel.

**Phase 4: On his phone.** Install Android command-line tools only, set `ANDROID_HOME`, wireless debugging, profile-mode smoothness test, APK from GitHub Actions. Done when the app installs and runs smoothly on his phone.

**Phase 5: Sync and accounts.** Small sync service on his PC (PocketBase single binary, or a tiny custom service), reachable only over Tailscale. Separate logins for Ali and his wife. Offline-first sync with a conflict rule. Done when an expense added on the phone shows up on the PC. Decide PocketBase vs custom with Ali before building.

**Phase 6: Security and backup.** Biometric or PIN lock (`local_auth`), nightly encrypted backups (external drive or Google Drive), tested restore. Done when a restore from backup works.

**Phase 7: Polish.** Charts (`fl_chart`), bill reminders, keyboard shortcuts, empty states, Excel/CSV export, import of the existing Excel. Done when it feels finished on both desktop and phone.

**Phase 8: Optional modules, Ali chooses.** Flat records (agreement dates, landlord contact, maintenance requests), chores and shared tasks with his wife, savings goals, notes and a documents folder. Do not start any of these unless he picks it.
