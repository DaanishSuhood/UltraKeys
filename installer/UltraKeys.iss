; UltraKeys installer (Inno Setup 6). Build it with .\publish.ps1, which compiles the app first and passes the
; version from UltraKeys.ahk:  ISCC /DAppVersion=1.2.3 installer\UltraKeys.iss

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#define AppName "UltraKeys"
#define AppExe "UltraKeys.exe"
#define AppDescription "Text expander, auto-complete, hotkeys, popup menu, clipboard history, mouse gestures and macros"

[Setup]
; Never change AppId: it is how later versions find and upgrade this install, and UltraKeys.ahk reads
; it to tell an installed copy from a portable one.
AppId={{D0A7865C-3B2C-480C-BC27-24B43F339210}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher={#AppName}
AppPublisherURL=https://github.com/DaanishSuhood/UltraKeys
AppSupportURL=https://github.com/DaanishSuhood/UltraKeys/issues
AppUpdatesURL=https://github.com/DaanishSuhood/UltraKeys/releases/latest
VersionInfoVersion={#AppVersion}
VersionInfoDescription={#AppName} Setup
DefaultDirName={autopf}\{#AppName}
DisableProgramGroupPage=yes
; Installed per user, so {autopf} is %LOCALAPPDATA%\Programs and Setup needs no UAC prompt; the in-app
; updater runs this same installer silently. UltraKeys keeps its setup in %APPDATA%\UltraKeys.
PrivilegesRequired=lowest
; The exe is built on the 64-bit AutoHotkey interpreter.
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
SetupIconFile=..\UltraKeys.ico
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName={#AppName}
WizardStyle=modern
Compression=lzma2/ultra64
SolidCompression=yes
; Close a running copy when upgrading; don't relaunch it afterwards (the finish page offers that,
; and the in-app updater starts the new version itself).
CloseApplications=yes
RestartApplications=no
OutputDir=..\artifacts\installer
OutputBaseFilename={#AppName}-Setup-{#AppVersion}

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "startmenuicon"; Description: "Create a &Start menu shortcut"; GroupDescription: "{cm:AdditionalIcons}"
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "..\artifacts\publish\{#AppExe}"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\LICENSE"; DestDir: "{app}"; DestName: "LICENSE.txt"; Flags: ignoreversion
Source: "..\THIRD-PARTY-NOTICES.txt"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"; Comment: "{#AppDescription}"; Tasks: startmenuicon
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Comment: "{#AppDescription}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent

; "Start with Windows" is a choice made in the app (settings > General), which writes this shortcut;
; Setup leaves it alone so a silent upgrade never turns it back on. Uninstalling removes it. The setup
; in %APPDATA%\UltraKeys is the user's own work and is kept.
[UninstallDelete]
Type: files; Name: "{userstartup}\{#AppName}.lnk"
Type: dirifempty; Name: "{app}"

; Earlier setups could write this key; uninstalling removes it.
[Registry]
Root: HKCU; Subkey: "Software\{#AppName}"; Flags: uninsdeletekey dontcreatekey
