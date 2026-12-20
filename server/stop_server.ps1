# Stops the Home sync server (the one started at login or by start_server.ps1).
Get-Process -Name pocketbase -ErrorAction SilentlyContinue | Stop-Process
Write-Host 'Server stopped (if it was running).'
