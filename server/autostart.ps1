# Starts the Home sync server in the background (no window). Meant to run at
# login: it waits for Tailscale to connect, then starts PocketBase on the
# Tailscale address only. Does nothing if the server is already running.
# Output goes to server.log / server.err.log next to this file.
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$log = Join-Path $here 'server.log'
function Write-Log($m) { "$(Get-Date -Format 's') $m" | Add-Content -Path (Join-Path $here 'autostart.log') }

if (Get-Process -Name pocketbase -ErrorAction SilentlyContinue) {
    Write-Log 'Server already running; nothing to do.'
    exit 0
}

$tailscale = 'C:\Program Files\Tailscale\tailscale.exe'
$ip = $null
# Tailscale can take a while after login; wait up to 10 minutes.
for ($i = 0; $i -lt 120 -and -not $ip; $i++) {
    try {
        $out = & $tailscale ip -4 2>$null | Select-Object -First 1
        if ($out -match '^100\.\d+\.\d+\.\d+$') { $ip = $out.Trim() }
    } catch { }
    if (-not $ip) { Start-Sleep -Seconds 5 }
}
if (-not $ip) {
    Write-Log 'Tailscale never connected; server not started.'
    exit 1
}

Start-Process -FilePath (Join-Path $here 'pocketbase.exe') `
    -ArgumentList "serve --http=${ip}:8090" `
    -WorkingDirectory $here -WindowStyle Hidden `
    -RedirectStandardOutput $log `
    -RedirectStandardError (Join-Path $here 'server.err.log')
Write-Log "Server started on http://${ip}:8090"
