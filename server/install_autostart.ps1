# Makes the Home sync server start by itself every time you log in to Windows.
# It puts one shortcut in your own Startup folder (no admin rights, nothing
# system-wide). Undo with remove_autostart.ps1.
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$lnk = Join-Path ([Environment]::GetFolderPath('Startup')) 'Home sync server.lnk'
$shell = New-Object -ComObject WScript.Shell
$s = $shell.CreateShortcut($lnk)
$s.TargetPath = 'powershell.exe'
$s.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$here\autostart.ps1`""
$s.WorkingDirectory = $here
$s.WindowStyle = 7
$s.Description = 'Starts the Home sync server when Tailscale is up'
$s.Save()
Write-Host "Done. The server will start at your next login: $lnk"
Write-Host 'To start it right now without logging out, run autostart.ps1.'
