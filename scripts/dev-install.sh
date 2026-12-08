#!/usr/bin/env bash
# shellcheck disable=SC2016 # single-quoted $ are PowerShell variables, not bash
# Developer loop: build the helper with the Windows dotnet SDK and register the
# package from a loose folder. Needs Windows Developer Mode; for local testing
# only (Store builds are signed by Microsoft).
set -euo pipefail
repo="$(cd "$(dirname "$0")/.." && pwd)"
win_local="$(wslpath -u "$(powershell.exe -NoProfile -Command '$env:LOCALAPPDATA' | tr -d '\r')")"
work="$win_local/touchkey-notify-dev"

# Build into a separate folder: the registered package runs from "layout", so a
# failed build must leave it untouched.
rm -rf "$work/src" "$work/build"
mkdir -p "$work/src"
cp "$repo/helper/"*.cs "$repo/helper/"*.csproj "$work/src/"

powershell.exe -NoProfile -Command '
  $ErrorActionPreference = "Stop"
  $w = Join-Path $env:LOCALAPPDATA "touchkey-notify-dev"
  dotnet publish (Join-Path $w "src") -c Release -r win-x64 --self-contained false -o (Join-Path $w "build") --nologo -v quiet
  if ($LASTEXITCODE) { exit $LASTEXITCODE }
' | tr -d '\r'

cp "$repo/packaging/AppxManifest.xml" "$work/build/"
cp -r "$repo/packaging/Assets" "$work/build/"
powershell.exe -NoProfile -Command '
  $ErrorActionPreference = "Stop"
  Get-AppxPackage JorgeS.Cuesta.TouchkeyNotify | Remove-AppxPackage  # only after a good build
  $w = Join-Path $env:LOCALAPPDATA "touchkey-notify-dev"
  if (Test-Path (Join-Path $w "layout")) { Remove-Item -Recurse -Force (Join-Path $w "layout") }
  Rename-Item (Join-Path $w "build") "layout"
  Add-AppxPackage -Register (Join-Path $env:LOCALAPPDATA "touchkey-notify-dev\layout\AppxManifest.xml")
  (Get-AppxPackage JorgeS.Cuesta.TouchkeyNotify) | Select-Object Name, Version, Status | Format-List
' | tr -d '\r' | grep -v '^$'
