# Undoes install_autostart.ps1: the server no longer starts at login.
$lnk = Join-Path ([Environment]::GetFolderPath('Startup')) 'Home sync server.lnk'
if (Test-Path $lnk) { Remove-Item $lnk; Write-Host 'Removed. The server will not start at login any more.' }
else { Write-Host 'Nothing to remove.' }
