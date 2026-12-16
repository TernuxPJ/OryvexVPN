# Builds OryvexVPN-Setup-<version>-x64.exe using Modern Inno Setup 6 (ISCC.exe).
param(
  [string]$Source = (Join-Path $PSScriptRoot "..\..\apps\desktop-src\build\windows\x64\runner\Release"),
  [string]$Version = "",
  [string]$OutDir = (Join-Path $PSScriptRoot "..\..\dist"),
  [string]$Prefix = "OryvexVPN",
  [switch]$NoRuntimes
)
$ErrorActionPreference = "Stop"

if (-not (Test-Path (Join-Path $Source "OryvexVPN.exe"))) {
  throw "OryvexVPN.exe not found in '$Source'. Build the app first: flutter build windows --release"
}
$Source = (Resolve-Path $Source).Path

if (-not $Version) {
  $pubspec = Join-Path $PSScriptRoot "..\..\apps\desktop-src\pubspec.yaml"
  $m = Select-String -Path $pubspec -Pattern '^version:\s*(\d+\.\d+\.\d+)' | Select-Object -First 1
  $Version = if ($m) { $m.Matches[0].Groups[1].Value } else { "1.0.0" }
}
if ($Version -notmatch '^\d+\.\d+\.\d+$') { throw "Version must look like 1.2.3 (got '$Version')" }

$iscc = (Get-Command iscc.exe -ErrorAction SilentlyContinue).Source
if (-not $iscc) {
  foreach ($p in @(
    "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
    "$env:ProgramFiles\Inno Setup 6\ISCC.exe",
    "C:\ProgramData\chocolatey\bin\ISCC.exe"
  )) {
    if (Test-Path $p) { $iscc = $p; break }
  }
}
if (-not $iscc) {
  throw "Inno Setup 6 (ISCC.exe) not found. Install it with: winget install JRSoftware.InnoSetup"
}

New-Item -ItemType Directory -Force $OutDir | Out-Null
$OutDir = (Resolve-Path $OutDir).Path
$outBase = if ($NoRuntimes) { "$Prefix-Setup-Lite-$Version-x64" } else { "$Prefix-Setup-$Version-x64" }
$out = Join-Path $OutDir "$outBase.exe"

Push-Location $PSScriptRoot
try {
  $isccArgs = @("/DVERSION=$Version", "/DSOURCE_DIR=$Source", "/DOUT_DIR=$OutDir", "/DOUT_BASE=$outBase")
  if ($NoRuntimes) { $isccArgs += "/DNO_RUNTIMES=1" }
  $isccArgs += "OryvexVPN.iss"
  & $iscc @isccArgs
  if ($LASTEXITCODE -ne 0) { throw "ISCC.exe failed with exit code $LASTEXITCODE" }
} finally {
  Pop-Location
}
Write-Host "Modern Inno Setup installer ready: $out"
