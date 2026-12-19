import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/db/month.dart';
import 'db_providers.dart';

/// Preferences read from the database before the first frame. `main()`
/// overrides this; tests leave it empty (so every preference is at its default).
final initialSettingsProvider = Provider<Map<String, String>>(
  (ref) => const {},
);

/// App preferences (theme, effects, hints). Changes are saved straight away.
class SettingsNotifier extends Notifier<Map<String, String>> {
  @override
  Map<String, String> build() => ref.read(initialSettingsProvider);

  void put(String key, String value) {
    state = {...state, key: value};
    ref.read(settingsRepositoryProvider).set(key, value);
  }
}

final settingsProvider =
    NotifierProvider<SettingsNotifier, Map<String, String>>(
      SettingsNotifier.new,
    );

class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => switch (ref.read(settingsProvider)['theme']) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };

  void set(ThemeMode mode) {
    state = mode;
    ref.read(settingsProvider.notifier).put('theme', mode.name);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

/// Frosted-glass bars and sheets. On by default; turn off on a slow phone.
final glassProvider = Provider<bool>(
  (ref) => ref.watch(settingsProvider.select((s) => s['glass'] != 'off')),
);

/// A small vibration on menu taps and keypad presses. On by default; the
/// switch is in More.
final hapticsProvider = Provider<bool>(
  (ref) => ref.watch(settingsProvider.select((s) => s['haptics'] != 'off')),
);

/// The "Get started" card on Home was dismissed.
final setupHiddenProvider = Provider<bool>(
  (ref) => ref.watch(settingsProvider.select((s) => s['setupHidden'] == 'yes')),
);

/// "Now" for the whole app. Tests override it to pin the date.
final nowProvider = Provider<DateTime>((ref) => DateTime.now());

/// The calendar month this device is in.
final currentMonthProvider = Provider<Month>(
  (ref) => Month.fromDate(ref.watch(nowProvider)),
);

/// A month the user is browsing. Starts on the current month.
class MonthNotifier extends Notifier<Month> {
  @override
  Month build() => ref.read(currentMonthProvider);
  void set(Month m) => state = m;
}

final spendingMonthProvider = NotifierProvider<MonthNotifier, Month>(
  MonthNotifier.new,
);
final groceryMonthProvider = NotifierProvider<MonthNotifier, Month>(
  MonthNotifier.new,
);

/// Spending shows every month at once instead of one.
class AllTimeNotifier extends Notifier<bool> {
  @override
  bool build() => false;
  void set(bool v) => state = v;
}

final spendingAllTimeProvider = NotifierProvider<AllTimeNotifier, bool>(
  AllTimeNotifier.new,
);
