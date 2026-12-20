import 'dart:io';

import 'package:flutter/services.dart';

enum InstallOutcome {
  /// The installer (Android) or the swap script (Windows) was started.
  started,

  /// Android wants the user to allow installs from this app first.
  needsPermission,
}

/// Hands a downloaded update file to the platform.
abstract class UpdateInstaller {
  /// False where updating in place is not offered (e.g. a plain `flutter test`).
  bool get supported;

  Future<InstallOutcome> install(File file);
}

class NoInstaller implements UpdateInstaller {
  const NoInstaller();

  @override
  bool get supported => false;

  @override
  Future<InstallOutcome> install(File file) =>
      throw UnsupportedError('Updates are not installed on this platform.');
}

/// Android: opens the system installer on the downloaded APK. The user always
/// confirms there; the APK must be signed with the same key as the installed
/// app or Android refuses it.
class AndroidInstaller implements UpdateInstaller {
  const AndroidInstaller();
  static const _channel = MethodChannel('home/updater');

  @override
  bool get supported => true;

  @override
  Future<InstallOutcome> install(File file) async {
    final r = await _channel.invokeMethod<String>('install', {
      'path': file.path,
    });
    return r == 'needs_permission'
        ? InstallOutcome.needsPermission
        : InstallOutcome.started;
  }
}

/// Windows: a hidden PowerShell script waits for this app to close, copies the
/// new files over the old ones and starts the app again.
class WindowsInstaller implements UpdateInstaller {
  const WindowsInstaller();

  @override
  bool get supported => true;

  static const script = r'''
param([string]$Zip, [string]$Dir, [int]$ProcId, [string]$Exe)
$ErrorActionPreference = 'Stop'
$log = Join-Path $Dir 'update.log'
$tmp = Join-Path $env:TEMP 'home_app_update'
"$(Get-Date -Format s) update started" | Out-File -FilePath $log -Append
try {
  Wait-Process -Id $ProcId -Timeout 60 -ErrorAction SilentlyContinue
  Start-Sleep -Milliseconds 500
  if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
  Expand-Archive -Path $Zip -DestinationPath $tmp -Force
  Copy-Item -Path (Join-Path $tmp '*') -Destination $Dir -Recurse -Force
  Remove-Item $tmp -Recurse -Force
  Remove-Item $Zip -Force
  "$(Get-Date -Format s) update done" | Out-File -FilePath $log -Append
} catch {
  "$(Get-Date -Format s) update failed: $_" | Out-File -FilePath $log -Append
} finally {
  Start-Process -FilePath $Exe
}
''';

  @override
  Future<InstallOutcome> install(File zip) async {
    final exe = Platform.resolvedExecutable;
    final dir = File(exe).parent.path;
    final scriptFile = File('${zip.parent.path}\\home_update.ps1')
      ..writeAsStringSync(script);
    // Not `detached`: a detached PowerShell (no console, closed standard
    // streams) exits at once without running the script. A normal child
    // keeps running after this app quits.
    await Process.start('powershell.exe', [
      '-NoProfile',
      '-ExecutionPolicy',
      'Bypass',
      '-WindowStyle',
      'Hidden',
      '-File',
      scriptFile.path,
      '-Zip',
      zip.path,
      '-Dir',
      dir,
      '-ProcId',
      '$pid',
      '-Exe',
      exe,
    ]);
    return InstallOutcome.started;
  }
}

UpdateInstaller platformInstaller() {
  if (Platform.isAndroid) return const AndroidInstaller();
  if (Platform.isWindows) return const WindowsInstaller();
  return const NoInstaller();
}
