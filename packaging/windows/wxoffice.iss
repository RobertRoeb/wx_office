; Installer of WxOffice for Windows, made with Inno Setup 6.3 or later (also 7).
; Run by build_installer.ps1, which gives the defines:
;   Version  the version of the app
;   Source   the folder with the program
;   Output   the folder for the installer
;   Licence  the file with the licence

#ifndef Version
  #error Run build_installer.ps1
#endif

[Setup]
; never change the AppId: Windows recognizes the app by it when updating
AppId={{7C0E6E0B-5B1B-4C55-9E0D-2F6B0C6E8A41}
AppName=WxOffice
AppVersion={#Version}
AppVerName=WxOffice {#Version}
DefaultDirName={autopf}\WxOffice
DisableProgramGroupPage=yes
; for the user alone, without administrator rights; a page offers "for all users"
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
LicenseFile={#Licence}
SetupIconFile=..\..\apps\office\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\wxoffice.exe
OutputDir={#Output}
OutputBaseFilename=wxoffice-{#Version}-windows-x64-setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"
Name: "de"; MessagesFile: "compiler:Languages\German.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[InstallDelete]
; files of an older version that the new one no longer has
Type: filesandordirs; Name: "{app}\data"

[Files]
Source: "{#Source}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
; WorkingDir: wxDart Native opens .\libwxdart.dll
Name: "{autoprograms}\WxOffice"; Filename: "{app}\wxoffice.exe"; WorkingDir: "{app}"
Name: "{autodesktop}\WxOffice"; Filename: "{app}\wxoffice.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\wxoffice.exe"; WorkingDir: "{app}"; Description: "{cm:LaunchProgram,WxOffice}"; Flags: nowait postinstall skipifsilent
