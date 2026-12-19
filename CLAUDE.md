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
5. **Design:** "Warm paper, deep teal", Manrope font (bundled), **Lucide icons only** via `lucide_icons_flutter`. Ali explicitly said: no AI-style icons. He approved the colour scheme and the mockups. Hairline borders, no shadows. Tokens live in `lib/app/tokens.dart` and are the source of truth.
6. **Motion matters:** 180-240 ms ease-out, fade-through page transitions, staggered entrances, count-up numbers once, progress bars fill on load, press-scale on taps. Everything must respect reduce-motion (`reduceMotion()` in `lib/app/motion.dart`).
7. Discarded ideas: a custom app for his car (not interested anymore). Do not add vehicle features.

## Current state (Phase 0 done, Phase 1 done except the app icon)

Starter project runs on Windows and was checked by Ali ("the UI is great"). Android has not been run yet.

- Flutter 3.50.3 stable (Dart 3.14.3), pinned in `.fvmrc`. SDK at `D:\src\flutter`.
- Windows build uses Visual Studio Build Tools 2022 (C++ workload present). JDK 17. Android SDK and cmdline-tools are **not installed yet**.
- Flutter 3.50 deprecates `package:flutter/material.dart`. **Import `package:material_ui/material_ui.dart`** as the project does.
- Packages: `flutter_riverpod` 3, `go_router` 18, `lucide_icons_flutter`, `flutter_animate`, `material_ui`.
- Layout: sidebar at width >= 840, bottom bar with raised + button below that. "More" is reached from the Home header on phones.
- Screens (all on sample data in `lib/data/sample.dart`): Home, Spending (+ filters), Add expense (keypad), Bills (Upcoming/Paid), Groceries (tick items, live totals), More (theme switch, "Later" placeholders).
- `tool_shots/shots_test.dart` renders PNG screenshots with real fonts: `flutter test tool_shots/shots_test.dart --update-goldens`. Normal widget tests use the Ahem font, so icons and text widths differ from the real app.
- Git: private repo https://github.com/Alizaidi128/home_app, branch `main`, HTTPS. **Commit locally, but push only when Ali says so.**
- Windows: minimum window 420x640 logical px (`WM_GETMINMAXINFO` in `windows/runner/win32_window.cpp`, DPI-aware). Product name "Home" in `windows/runner/Runner.rc`; the exe stays `home_app.exe`.
- Not done yet: app icon (`windows/runner/resources/app_icon.ico` is still the Flutter default), any real data.

## Folder map

- `lib/app` tokens, theme, router, adaptive shell, motion helper
- `lib/core` shared widgets (AppCard, CountUp, AppProgress, Pressable, Pill, PageBody) and formatting
- `lib/features/<name>` home, expenses, bills, groceries, more
- `lib/data/sample.dart` sample data, to be replaced by Drift
- `lib/state/providers.dart` Riverpod providers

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

**Phase 3: Real screens**, in this order: (1) Add expense and the Spending list with edit and delete, (2) Bills with recurring bills, mark as paid and due dates, (3) Groceries with monthly lists, category and item picker, copy last month, actual vs estimated price, (4) Home dashboard from real data, (5) budget setting and "left this month". Done when Ali can run his month in the app instead of Excel.

**Phase 4: On his phone.** Install Android command-line tools only, set `ANDROID_HOME`, wireless debugging, profile-mode smoothness test, APK from GitHub Actions. Done when the app installs and runs smoothly on his phone.

**Phase 5: Sync and accounts.** Small sync service on his PC (PocketBase single binary, or a tiny custom service), reachable only over Tailscale. Separate logins for Ali and his wife. Offline-first sync with a conflict rule. Done when an expense added on the phone shows up on the PC. Decide PocketBase vs custom with Ali before building.

**Phase 6: Security and backup.** Biometric or PIN lock (`local_auth`), nightly encrypted backups (external drive or Google Drive), tested restore. Done when a restore from backup works.

**Phase 7: Polish.** Charts (`fl_chart`), bill reminders, keyboard shortcuts, empty states, Excel/CSV export, import of the existing Excel. Done when it feels finished on both desktop and phone.

**Phase 8: Optional modules, Ali chooses.** Flat records (agreement dates, landlord contact, maintenance requests), chores and shared tasks with his wife, savings goals, notes and a documents folder. Do not start any of these unless he picks it.
