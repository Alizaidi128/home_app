<#
  Bumps the app version, checks it, and prints the git commands to publish it.
  Usage:  powershell -File tool\release.ps1 -Version 1.1.0
  It changes pubspec.yaml and lib/app/version.dart only. It never commits or
  pushes: you run the printed commands when you are ready.
#>
param([Parameter(Mandatory = $true)][string]$Version)
$ErrorActionPreference = 'Stop'
if ($Version -notmatch '^\d+\.\d+\.\d+$') { throw "Use a version like 1.2.3 (got '$Version')." }
Set-Location (Split-Path $PSScriptRoot -Parent)

$pub = Get-Content pubspec.yaml -Raw
if ($pub -notmatch '(?m)^version:\s*([\d.]+)\+(\d+)') { throw 'No version line in pubspec.yaml.' }
$old = $Matches[1]; $build = [int]$Matches[2] + 1
if ([version]$Version -le [version]$old) { throw "New version $Version must be higher than $old." }

$pub = $pub -replace '(?m)^version:\s*[\d.]+\+\d+', "version: $Version+$build"
Set-Content pubspec.yaml $pub -NoNewline -Encoding utf8
$vf = Get-Content lib/app/version.dart -Raw
$vf = $vf -replace "appVersion = '[\d.]+'", "appVersion = '$Version'"
Set-Content lib/app/version.dart $vf -NoNewline -Encoding utf8

flutter analyze; if ($LASTEXITCODE) { throw 'flutter analyze failed.' }
flutter test; if ($LASTEXITCODE) { throw 'flutter test failed.' }

Write-Host ""
Write-Host "Version is now $Version (build $build). To publish it:" -ForegroundColor Green
Write-Host "  git add -A"
Write-Host "  git commit -m `"Version $Version`""
Write-Host "  git push"
Write-Host "  git tag v$Version"
Write-Host "  git push origin v$Version"
Write-Host "GitHub then builds the Android and Windows files and publishes the release."
