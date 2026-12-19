import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.system;
  void set(ThemeMode mode) => state = mode;
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

/// Names of grocery items ticked off this session (sample state).
class BoughtNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => {'Milk', 'Eggs', 'Onion'};

  void toggle(String name) {
    state = state.contains(name)
        ? ({...state}..remove(name))
        : {...state, name};
  }
}

final boughtProvider = NotifierProvider<BoughtNotifier, Set<String>>(
  BoughtNotifier.new,
);
