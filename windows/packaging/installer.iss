; Windows installer for FluidLink (Inno Setup 6). Installs per user, no admin needed.
;   iscc /DVersion=0.1.0 windows\packaging\installer.iss
#ifndef Version
  #define Version "0.0.0"
#endif

[Setup]
AppId={{9C4E2A71-3B8D-4F65-A1E0-6D27C9F4B813}
AppName=FluidLink
AppVersion={#Version}
AppPublisher=Lin8x
AppPublisherURL=https://github.com/Lin8x/FluidLink
DefaultDirName={localappdata}\Programs\FluidLink
DefaultGroupName=FluidLink
DisableProgramGroupPage=yes
DisableDirPage=yes
PrivilegesRequired=lowest
OutputDir=..\..\out
OutputBaseFilename=FluidLink-Windows-x64-Setup
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\fluidlink.exe
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
LicenseFile=..\..\LICENSE
CloseApplications=yes
RestartApplications=yes

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\..\NOTICE"; DestDir: "{app}"; Flags: ignoreversion

[Registry]
; fluidlink:// links from QR codes and other apps
Root: HKCU; Subkey: "Software\Classes\fluidlink"; ValueType: string; ValueData: "URL:FluidLink"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\fluidlink"; ValueName: "URL Protocol"; ValueType: string; ValueData: ""
Root: HKCU; Subkey: "Software\Classes\fluidlink\shell\open\command"; ValueType: string; ValueData: """{app}\fluidlink.exe"" ""%1"""

[Icons]
Name: "{autoprograms}\FluidLink"; Filename: "{app}\fluidlink.exe"; AppUserModelID: "Lin8x.FluidLink"
Name: "{autodesktop}\FluidLink"; Filename: "{app}\fluidlink.exe"; Tasks: desktopicon; AppUserModelID: "Lin8x.FluidLink"

[Run]
Filename: "{app}\fluidlink.exe"; Description: "{cm:LaunchProgram,FluidLink}"; Flags: nowait postinstall skipifsilent
