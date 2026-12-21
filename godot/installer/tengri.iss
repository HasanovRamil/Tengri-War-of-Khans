; Tengri for Windows — Inno Setup script (CI: .github/workflows/godot-build.yml).
; iscc /DBuild=123 /DSrc=..\..\build\godot\windows /DOut=..\..\build\godot\setup tengri.iss
;
; Installs for the current user (no admin prompt) into %LOCALAPPDATA%\Programs\Tengri,
; with a Start menu entry, an optional desktop icon and an uninstaller. Saves, settings and
; downloaded updates live in the user folder (%APPDATA%\Godot\app_userdata\…) and survive updates.

#ifndef Build
  #define Build "0"
#endif
#ifndef Src
  #define Src "..\..\build\godot\windows"
#endif
#ifndef Out
  #define Out "..\..\build\godot\setup"
#endif

[Setup]
; never change the AppId: Windows uses it to find the installed game when updating it
AppId={{6F1B8C2E-3D7A-4B9E-9C41-2A7E5D0F8B13}
AppName=Tengri: War of Khans
AppVersion=1.0.{#Build}
AppVerName=Tengri: War of Khans
AppPublisher=Ocaq
AppPublisherURL=https://tengriwarofkhans.com/
DefaultDirName={localappdata}\Programs\Tengri
DefaultGroupName=Tengri
DisableProgramGroupPage=yes
DisableDirPage=auto
PrivilegesRequired=lowest
OutputDir={#Out}
OutputBaseFilename=Tengri-Setup
SetupIconFile=..\icon.ico
UninstallDisplayIcon={app}\Tengri.exe
UninstallDisplayName=Tengri: War of Khans
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
CloseApplications=yes

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"
Name: "tr"; MessagesFile: "compiler:Languages\Turkish.isl"
Name: "ru"; MessagesFile: "compiler:Languages\Russian.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#Src}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Tengri"; Filename: "{app}\Tengri.exe"
Name: "{group}\{cm:UninstallProgram,Tengri}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\Tengri"; Filename: "{app}\Tengri.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\Tengri.exe"; Description: "{cm:LaunchProgram,Tengri}"; Flags: nowait postinstall skipifsilent
