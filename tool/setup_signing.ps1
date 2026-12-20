<#
  One-time setup of the key that signs the Android app, so updates install over
  the app that is already on the phone. Run it yourself: it asks you for a
  password and nobody else sees it.
    - makes the key in D:\Personal\home_app_signing (outside the repo; BACK IT UP:
      lose it and every phone must uninstall and reinstall the app)
    - writes android\key.properties (git-ignored) for builds on this PC
    - stores the key and password as GitHub secrets, so GitHub can sign releases
  Needs the GitHub CLI logged in (gh auth status) and a JDK (keytool).
#>
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot -Parent)
$dir = 'D:\Personal\home_app_signing'
$jks = Join-Path $dir 'release.jks'
if (Test-Path $jks) { throw "$jks already exists. Delete it only if you are sure." }

$keytool = (Get-Command keytool -ErrorAction SilentlyContinue).Source
if (-not $keytool -and $env:JAVA_HOME) { $keytool = Join-Path $env:JAVA_HOME 'bin\keytool.exe' }
if (-not $keytool) {
  $found = Get-ChildItem "C:\Program Files\Java\jdk-*\bin\keytool.exe" -ErrorAction SilentlyContinue | Select-Object -Last 1
  if ($found) { $keytool = $found.FullName }
}
if (-not $keytool -or -not (Test-Path $keytool)) { throw 'keytool not found. Put the JDK 17 bin folder on PATH or set JAVA_HOME.' }
gh auth status | Out-Null; if ($LASTEXITCODE) { throw 'Run: gh auth login' }

$a = Read-Host 'Choose a password for the key (8+ characters)' -AsSecureString
$b = Read-Host 'Type it again' -AsSecureString
$pa = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($a))
$pb = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($b))
if ($pa -ne $pb -or $pa.Length -lt 8) { throw 'The passwords differ or are too short.' }

New-Item -ItemType Directory -Force $dir | Out-Null
& $keytool -genkeypair -v -storetype PKCS12 -keystore $jks -alias home -keyalg RSA -keysize 2048 `
  -validity 10000 -storepass $pa -keypass $pa -dname 'CN=Home app, O=Personal'
if ($LASTEXITCODE) { throw 'keytool failed.' }

@(
  "storeFile=$($jks -replace '\\','/')",
  "storePassword=$pa",
  'keyAlias=home',
  "keyPassword=$pa"
) | Set-Content android\key.properties -Encoding ascii

[Convert]::ToBase64String([IO.File]::ReadAllBytes($jks)) | gh secret set KEYSTORE_BASE64
$pa | gh secret set KEYSTORE_PASSWORD
Write-Host ""
Write-Host "Done. Key: $jks  (copy this file somewhere safe)" -ForegroundColor Green
Write-Host "GitHub secrets KEYSTORE_BASE64 and KEYSTORE_PASSWORD are set."
