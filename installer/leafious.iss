; Inno Setup script - built automatically by BUILD-EXE.bat
#ifndef MyAppVersion
  #define MyAppVersion "0.3.0"
#endif
#ifndef VerU
  #define VerU "0_3_0"
#endif

[Setup]
AppId={{9B3F6C21-7E4A-4D58-A1C2-5F0E8D7B6A31}
AppName=Leafious
AppVersion={#MyAppVersion}
AppPublisher=4Leaf Software & Development
DefaultDirName={autopf}\Leafious
DefaultGroupName=Leafious
DisableProgramGroupPage=yes
OutputDir=..\dist
OutputBaseFilename=Leafious_{#VerU}_x64-setup
SetupIconFile=..\assets\icons\app_icon.ico
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes
RestartApplications=no
UninstallDisplayIcon={app}\Leafious.exe

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Leafious"; Filename: "{app}\Leafious.exe"
Name: "{autodesktop}\Leafious"; Filename: "{app}\Leafious.exe"; Tasks: desktopicon

[Run]
; Runs after normal installs AND after silent auto-updates (no skipifsilent), so Leafious reopens by itself.
Filename: "{app}\Leafious.exe"; Description: "{cm:LaunchProgram,Leafious}"; Flags: nowait postinstall

; IMPORTANT: there is deliberately no [UninstallDelete] section.
; Settings, sign-ins, actions, sounds and backups live in the user's AppData
; (%APPDATA%\com.fourleaf\leafious and %LOCALAPPDATA%\Leafious), never in {app},
; so uninstalling the old version never touches them.

[Code]
// ---- Auto-uninstall the previous version before installing the new one ----
const
  UninstKey = 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{#emit SetupSetting("AppId")}_is1';

function OldUninstaller(var Root: Integer): String;
var s: String;
begin
  Result := '';
  if RegQueryStringValue(HKCU, ExpandConstant(UninstKey), 'UninstallString', s) then begin Root := HKCU; Result := s; end
  else if RegQueryStringValue(HKLM, ExpandConstant(UninstKey), 'UninstallString', s) then begin Root := HKLM; Result := s; end;
end;

procedure UninstallOldVersion();
var
  cmd: String;
  root, code, i: Integer;
begin
  cmd := RemoveQuotes(OldUninstaller(root));
  if (cmd = '') or (not FileExists(cmd)) then Exit;
  WizardForm.StatusLabel.Caption := 'Removing the old version of Leafious (your settings are kept)...';
  Log('Uninstalling previous version: ' + cmd);
  if Exec(cmd, '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART', '', SW_HIDE, ewWaitUntilTerminated, code) then
  begin
    // The uninstaller hands off to a temp copy; wait until the old files are really gone.
    for i := 1 to 60 do
    begin
      if not FileExists(cmd) then Break;
      Sleep(250);
    end;
    Log('Old version removed (code ' + IntToStr(code) + ')');
  end
  else
    Log('Could not run the old uninstaller; installing over it instead.');
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssInstall then UninstallOldVersion();
end;
