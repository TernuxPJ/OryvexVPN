# OryvexVPN Windows Installer (Inno Setup 6)

Builds `OryvexVPN-Setup-<version>-x64.exe` using **Inno Setup 6** (`ISCC.exe`) and `OryvexVPN.iss`.

## Build Locally

```powershell
# 1. Build the Flutter Windows release app
cd apps\desktop-src
flutter build windows --release

# 2. Compile the Inno Setup 6 installer
cd ..\..
.\installer\windows\build-installer.ps1
```

## Signing

Optional Authenticode signing is handled by `sign-release.ps1` when `WINDOWS_PFX_BASE64` and `WINDOWS_PFX_PASSWORD` are provided.
