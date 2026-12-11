; OryvexVPN Modern Windows Installer (Inno Setup 6)
#ifndef VERSION
  #define VERSION "3.0.0"
#endif
#ifndef SOURCE_DIR
  #define SOURCE_DIR "..\..\apps\desktop-src\build\windows\x64\runner\Release"
#endif
#ifndef OUT_DIR
  #define OUT_DIR "..\..\dist"
#endif
#ifndef OUT_BASE
  #define OUT_BASE "OryvexVPN-Setup-" + VERSION + "-x64"
#endif

[Setup]
AppId={{8D6B2A1E-5F4C-4B21-9A3E-7C1D4F0E9B2A}
AppName=OryvexVPN
AppVersion={#VERSION}
AppVerName=OryvexVPN {#VERSION}
AppPublisher=OryvexVPN
AppPublisherURL=https://oryvex.top
AppSupportURL=https://oryvex.top
AppUpdatesURL=https://oryvex.top/downloads
DefaultDirName={autopf}\OryvexVPN
DefaultGroupName=OryvexVPN
UsePreviousAppDir=yes
DisableWelcomePage=no
DisableDirPage=no
DisableReadyPage=no
DisableFinishedPage=no
DisableProgramGroupPage=yes
PrivilegesRequired=admin
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir={#OUT_DIR}
OutputBaseFilename={#OUT_BASE}
SetupIconFile=assets\app.ico
UninstallDisplayIcon={app}\OryvexVPN.exe
WizardStyle=modern
WizardImageFile=assets\inno-welcome.bmp
WizardSmallImageFile=assets\inno-small.bmp
Compression=lzma2/max
SolidCompression=yes
CloseApplications=yes
CloseApplicationsFilter=OryvexVPN.exe,oryvexcore.exe,oryvex-astral.exe,oryvex-aether.exe,astral_core.exe,psiphon-tunnel-core.exe,xray.exe,fox-core.exe,oryvex-bypass.exe
RestartApplications=no
ChangesEnvironment=no
MinVersion=10.0

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a &Desktop shortcut"; GroupDescription: "Additional shortcuts:"
Name: "defenderexcl"; Description: "Add Windows Defender exclusion for OryvexVPN core binaries (recommended)"; GroupDescription: "Performance & Compatibility:"

[Files]
Source: "{#SOURCE_DIR}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\OryvexVPN"; Filename: "{app}\OryvexVPN.exe"
Name: "{autodesktop}\OryvexVPN"; Filename: "{app}\OryvexVPN.exe"; Tasks: desktopicon

[Run]
Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -Command ""try {{ Add-MpPreference -ExclusionPath '{app}', (Join-Path $env:APPDATA 'OryvexCore'), (Join-Path $env:LOCALAPPDATA 'OryvexCore') -ErrorAction SilentlyContinue }} catch {{}}"""; Flags: runhidden waituntilterminated; Tasks: defenderexcl
Filename: "{app}\OryvexVPN.exe"; Description: "Launch OryvexVPN"; Flags: nowait postinstall skipifsilent runascurrentuser

[UninstallRun]
Filename: "taskkill.exe"; Parameters: "/F /IM OryvexVPN.exe /IM oryvexcore.exe /IM oryvex-astral.exe /IM oryvex-aether.exe /IM astral_core.exe /IM psiphon-tunnel-core.exe /IM xray.exe /IM fox-core.exe /IM oryvex-bypass.exe"; Flags: runhidden; RunOnceId: "KillOryvexOnUninstall"

[Code]
function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  ResultCode: Integer;
begin
  Result := '';
  Exec(
    ExpandConstant('{sys}\taskkill.exe'),
    '/F /IM OryvexVPN.exe /IM oryvexcore.exe /IM oryvex-astral.exe /IM oryvex-aether.exe /IM astral_core.exe /IM psiphon-tunnel-core.exe /IM xray.exe /IM fox-core.exe /IM oryvex-bypass.exe',
    '',
    SW_HIDE,
    ewWaitUntilTerminated,
    ResultCode
  );
  Sleep(400);
end;
