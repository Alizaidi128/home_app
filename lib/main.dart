import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/router.dart';
import 'app/theme.dart';
import 'features/lock/lock_screen.dart';
import 'data/db/database.dart';
import 'data/repositories/settings_repository.dart';
import 'state/db_providers.dart';
import 'state/providers.dart';
import 'state/desktop_shell.dart';
import 'state/sync_service.dart';
import 'state/update_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Open (and on first run create, migrate and seed) the database before the
  // first frame, so a broken database fails loudly instead of showing wrong data.
  final db = AppDatabase.open();
  await db.ensureReady();
  final settings = await SettingsRepository(db).all();
  // Windows: hide to the tray on close, with a tray menu.
  final shell = Platform.isWindows ? DesktopShell() : null;
  await shell?.init();
  runApp(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        initialSettingsProvider.overrideWithValue(settings),
        if (shell != null) ...[
          desktopShellProvider.overrideWithValue(shell),
          updateQuitProvider.overrideWithValue(shell.quit),
        ],
      ],
      child: const HomeApp(),
    ),
  );
}

class HomeApp extends ConsumerWidget {
  const HomeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    // Starts the background sync once someone has signed in.
    ref.watch(syncProvider.select((_) => 0));
    // Starts the automatic check for a newer version.
    ref.watch(updateProvider.select((_) => 0));
    ref.read(desktopShellProvider)?.attach(ProviderScope.containerOf(context));
    return MaterialApp.router(
      title: 'Home',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: mode,
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) => LockGate(child: child ?? const SizedBox()),
    );
  }
}
