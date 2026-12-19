import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/db/month.dart';

class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.system;
  void set(ThemeMode mode) => state = mode;
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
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
