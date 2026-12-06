# OryvexVPN Windows Installer (NSIS)

Builds `OryvexVPN-Setup-<version>-x64.exe` from the Flutter Windows Release output (`apps/desktop-src/build/windows/x64/runner/Release`).

## Build
```powershell
./installer/windows/build-installer.ps1
```

## Upgrade & Shutdown Behavior (`common.nsh`)
- Sends `WM_CLOSE` to any running `OryvexVPN.exe` window first (allowing Flutter/Direct3D to exit cleanly without Win32 crash dialogs), then terminates any leftover `oryvexcore.exe`, `xray.exe`, `lyrebird.exe`, and `foxcore.exe` processes.
- Restores the previous Windows WinINet proxy if a `proxy-backup.json` file was left behind.
- Preserves all user settings, subscriptions, and caches under `%APPDATA%\OryvexCore` and `%APPDATA%\Muvixo\OryvexVPN`.
- Adds Windows Firewall outbound rules for `oryvexcore.exe` and `lyrebird.exe` and launches `OryvexVPN.exe` unelevated via `explorer.exe` with `SetOutPath "$INSTDIR"`.
