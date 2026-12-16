; OryvexVPN Modern Windows Installer (Inno Setup 6)
#ifndef VERSION
  #define VERSION "3.0.0"
#endif
#ifndef SOURCE_DIR
  #define SOURCE_DIR "..\..\apps\desktop-src\build\windows\x64\runner\Release"
#endif
#ifndef REDIST_DIR
  #define REDIST_DIR "redist"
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
VersionInfoVersion={#VERSION}
VersionInfoCompany=OryvexVPN
VersionInfoDescription=OryvexVPN Desktop Client Installer
VersionInfoProductName=OryvexVPN
VersionInfoCopyright=Copyright (C) OryvexVPN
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
CloseApplicationsFilter=OryvexVPN.exe,oryvexcore.exe,oryvex-core.exe,oryvex-snispoof.exe,oryvex-astral.exe,oryvex-aether.exe,astral_core.exe,psiphon-tunnel-core.exe,xray.exe,fox-core.exe,oryvex-bypass.exe
RestartApplications=no
ChangesEnvironment=no
MinVersion=10.0

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a &Desktop shortcut"; GroupDescription: "Additional shortcuts:"
Name: "install_vcredist"; Description: "Install Microsoft Visual C++ 2015-2022 Redistributable (x64) if missing"; GroupDescription: "Windows Runtimes (Offline - Recommended):"
Name: "install_dotnet"; Description: "Install Microsoft .NET 8 Desktop Runtime (x64) if missing"; GroupDescription: "Windows Runtimes (Offline - Recommended):"
Name: "install_directx"; Description: "Install Microsoft DirectX End-User Runtime (Offline) if missing"; GroupDescription: "Windows Runtimes (Offline - Recommended):"

[Files]
Source: "{#SOURCE_DIR}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs restartreplace
Source: "{#REDIST_DIR}\vc_redist.x64.exe"; DestDir: "{tmp}"; Flags: ignoreversion deleteafterinstall skipifsourcedoesntexist; Tasks: install_vcredist; Check: NeedsVCRedist
Source: "{#REDIST_DIR}\dotnet-desktop-8-x64.exe"; DestDir: "{tmp}"; Flags: ignoreversion deleteafterinstall skipifsourcedoesntexist; Tasks: install_dotnet; Check: NeedsDotNet8
Source: "{#REDIST_DIR}\directx_Jun2010_redist.exe"; DestDir: "{tmp}"; Flags: ignoreversion deleteafterinstall skipifsourcedoesntexist; Tasks: install_directx; Check: NeedsDirectX

[Icons]
Name: "{autoprograms}\OryvexVPN"; Filename: "{app}\OryvexVPN.exe"
Name: "{autodesktop}\OryvexVPN"; Filename: "{app}\OryvexVPN.exe"; Tasks: desktopicon

[Run]
Filename: "{tmp}\vc_redist.x64.exe"; Parameters: "/install /quiet /norestart"; StatusMsg: "Installing Microsoft Visual C++ Redistributable (x64)..."; Flags: runhidden waituntilterminated skipifdoesntexist; Tasks: install_vcredist; Check: NeedsVCRedist
Filename: "{tmp}\dotnet-desktop-8-x64.exe"; Parameters: "/install /quiet /norestart"; StatusMsg: "Installing Microsoft .NET 8 Desktop Runtime (x64)..."; Flags: runhidden waituntilterminated skipifdoesntexist; Tasks: install_dotnet; Check: NeedsDotNet8
Filename: "{tmp}\directx_Jun2010_redist.exe"; Parameters: "/Q /T:""{tmp}\dxredist"""; StatusMsg: "Extracting Microsoft DirectX Runtime..."; Flags: runhidden waituntilterminated skipifdoesntexist; Tasks: install_directx; Check: NeedsDirectX
Filename: "{tmp}\dxredist\DXSETUP.exe"; Parameters: "/silent"; StatusMsg: "Installing Microsoft DirectX Runtime..."; Flags: runhidden waituntilterminated skipifdoesntexist; Tasks: install_directx; Check: NeedsDirectX
Filename: "{app}\OryvexVPN.exe"; Description: "Launch OryvexVPN"; Flags: nowait postinstall skipifsilent runascurrentuser

[UninstallRun]
Filename: "taskkill.exe"; Parameters: "/F /IM OryvexVPN.exe /IM oryvexcore.exe /IM oryvex-core.exe /IM oryvex-snispoof.exe /IM oryvex-astral.exe /IM oryvex-aether.exe /IM astral_core.exe /IM psiphon-tunnel-core.exe /IM xray.exe /IM fox-core.exe /IM oryvex-bypass.exe"; Flags: runhidden; RunOnceId: "KillOryvexOnUninstall"
Filename: "sc.exe"; Parameters: "stop WinDivert"; Flags: runhidden; RunOnceId: "StopWinDivertOnUninstall"
Filename: "sc.exe"; Parameters: "delete WinDivert"; Flags: runhidden; RunOnceId: "DeleteWinDivertOnUninstall"

[Code]
procedure RunHidden(const Exe, Params: String);
var
  ResultCode: Integer;
begin
  Exec(Exe, Params, '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
end;

function NeedsVCRedist: Boolean;
var
  Installed, Minor: Cardinal;
begin
  Result := True;
  if RegQueryDWordValue(HKLM, 'SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\x64', 'Installed', Installed) then
  begin
    if Installed = 1 then
    begin
      if RegQueryDWordValue(HKLM, 'SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\x64', 'Minor', Minor) then
      begin
        if Minor >= 30 then
          Result := False;
      end;
    end;
  end;
end;

function NeedsDotNet8: Boolean;
var
  FindRec: TFindRec;
  BaseDir: String;
begin
  Result := True;
  BaseDir := ExpandConstant('{pf64}\dotnet\shared\Microsoft.WindowsDesktop.App');
  if DirExists(BaseDir) then
  begin
    if FindFirst(BaseDir + '\8.*', FindRec) then
    begin
      try
        repeat
          if (FindRec.Attributes and FILE_ATTRIBUTE_DIRECTORY) <> 0 then
          begin
            Result := False;
            Break;
          end;
        until not FindNext(FindRec);
      finally
        FindClose(FindRec);
      end;
    end;
  end;
end;

function NeedsDirectX: Boolean;
begin
  Result := (not FileExists(ExpandConstant('{sys}\d3dx9_43.dll'))) or
            (not FileExists(ExpandConstant('{sys}\d3dcompiler_43.dll')));
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  TaskKillExe, ScExe, AttribExe, WinDivertSys: String;
begin
  Result := '';
  TaskKillExe := ExpandConstant('{sys}\taskkill.exe');
  ScExe := ExpandConstant('{sys}\sc.exe');
  AttribExe := ExpandConstant('{sys}\attrib.exe');

  RunHidden(
    TaskKillExe,
    '/F /IM OryvexVPN.exe /IM oryvexcore.exe /IM oryvex-core.exe /IM oryvex-snispoof.exe /IM oryvex-astral.exe /IM oryvex-aether.exe /IM astral_core.exe /IM psiphon-tunnel-core.exe /IM xray.exe /IM fox-core.exe /IM oryvex-bypass.exe'
  );
  Sleep(300);

  { Unload WinDivert kernel driver services so WinDivert64.sys is unlocked before extraction }
  RunHidden(ScExe, 'stop WinDivert');
  RunHidden(ScExe, 'delete WinDivert');
  RunHidden(ScExe, 'stop WinDivert1.4');
  RunHidden(ScExe, 'delete WinDivert1.4');
  RunHidden(ScExe, 'stop WinDivert2.2');
  RunHidden(ScExe, 'delete WinDivert2.2');

  { Clear read-only/system/hidden flags on existing WinDivert64.sys if present }
  WinDivertSys := ExpandConstant('{app}\core\WinDivert64.sys');
  if FileExists(WinDivertSys) then
    RunHidden(AttribExe, '-r -s -h "' + WinDivertSys + '"');

  Sleep(600);
end;
