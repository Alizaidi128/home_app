# Starts the Home sync server. Run it in a PowerShell window and leave that
# window open while you want devices to sync; close it (or press Ctrl+C) to
# stop. The server listens only on this PC's Tailscale address, so only your
# own devices can reach it, and it will not start if Tailscale is off.
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$tailscale = 'C:\Program Files\Tailscale\tailscale.exe'
$ip = (& $tailscale ip -4).Trim()
if (-not $ip) { throw 'Tailscale has no address. Start Tailscale and sign in first.' }
Write-Host "Home sync server: http://${ip}:8090   (admin: http://${ip}:8090/_/)"
Set-Location $here
& "$here\pocketbase.exe" serve --http="${ip}:8090"
