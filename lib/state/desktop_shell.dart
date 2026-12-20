import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import '../app/router.dart';
import 'lock_service.dart';
import 'update_service.dart';

/// Windows only: closing the window hides the app to the system tray instead
/// of quitting, and the tray icon's menu has Open, Check for updates and Quit.
/// The app keeps running (and syncing) while hidden.
class DesktopShell with TrayListener, WindowListener {
  ProviderContainer? _container;

  /// Sets the window and tray up. Call before `runApp`.
  Future<void> init() async {
    await windowManager.ensureInitialized();
    await windowManager.setPreventClose(true);
    windowManager.addListener(this);
    await trayManager.setIcon('assets/tray/tray_icon.ico');
    await trayManager.setToolTip('Home');
    await trayManager.setContextMenu(
      Menu(
        items: [
          MenuItem(key: 'open', label: 'Open Home'),
          MenuItem(key: 'update', label: 'Check for updates'),
          MenuItem.separator(),
          MenuItem(key: 'quit', label: 'Quit'),
        ],
      ),
    );
    trayManager.addListener(this);
  }

  /// Gives the menu access to the app's state (lock, updates, navigation).
  void attach(ProviderContainer container) => _container = container;

  Future<void> show() async {
    if (await windowManager.isMinimized()) await windowManager.restore();
    await windowManager.show();
    await windowManager.focus();
  }

  Future<void> quit() async {
    await trayManager.destroy();
    await windowManager.setPreventClose(false);
    await windowManager.destroy();
    exit(0);
  }

  // Closing the window only hides it. A locked app stays locked.
  @override
  void onWindowClose() async {
    debugPrint('[tray] window close requested');
    try {
      final c = _container;
      if (c != null && c.read(lockProvider).enabled) {
        c.read(lockProvider.notifier).lockNow();
      }
      await windowManager.hide();
      debugPrint('[tray] hidden');
    } on Object catch (e) {
      debugPrint('[tray] hide failed: $e');
    }
  }

  @override
  void onTrayIconMouseDown() => show();

  @override
  void onTrayIconRightMouseDown() => trayManager.popUpContextMenu();

  @override
  void onTrayMenuItemClick(MenuItem menuItem) async {
    switch (menuItem.key) {
      case 'open':
        await show();
      case 'update':
        await show();
        final c = _container;
        if (c != null) {
          c.read(routerProvider).go('/more');
          c.read(updateProvider.notifier).check();
        }
      case 'quit':
        await quit();
    }
  }
}

/// Null everywhere but the Windows app, where `main()` sets it.
final desktopShellProvider = Provider<DesktopShell?>((ref) => null);
