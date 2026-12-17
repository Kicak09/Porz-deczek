; Instalator Windows (Inno Setup 6). Budowany automatycznie w GitHub Actions.
; Instalacja bez uprawnień administratora, do %LOCALAPPDATA%\Programs\Porzadek.

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif

[Setup]
AppId={{7B2E4C61-0F2B-4C8E-9C1A-5D6A2F3B9E10}
AppName=Porządek
AppVersion={#AppVersion}
AppVerName=Porządek {#AppVersion}
AppPublisher=Porządek
DefaultDirName={localappdata}\Programs\Porzadek
DefaultGroupName=Porządek
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir=..\dist
OutputBaseFilename=Porzadek-Instalator-{#AppVersion}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
UninstallDisplayName=Porządek
UninstallDisplayIcon={app}\Porzadek.exe
CloseApplications=yes

[Languages]
Name: "polish"; MessagesFile: "compiler:Languages\Polish.isl"

[Tasks]
Name: "desktopicon"; Description: "Utwórz skrót na Pulpicie"; GroupDescription: "Skróty:"

[Files]
Source: "..\dist\Porzadek\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\README.md"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{userprograms}\Porządek"; Filename: "{app}\Porzadek.exe"; WorkingDir: "{app}"
Name: "{userprograms}\Odinstaluj Porządek"; Filename: "{uninstallexe}"
Name: "{userdesktop}\Porządek"; Filename: "{app}\Porzadek.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\Porzadek.exe"; Description: "Uruchom Porządek teraz"; Flags: nowait postinstall skipifsilent
