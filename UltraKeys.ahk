#Requires AutoHotkey v2.0
#SingleInstance Off
Persistent

;@Ahk2Exe-SetMainIcon UltraKeys.ico
;@Ahk2Exe-SetName UltraKeys
;@Ahk2Exe-SetDescription UltraKeys

; The one place the version is set: Ahk2Exe stamps it into the exe from the line
; below, publish.ps1 names the installer from it, and the update check compares
; it with the latest GitHub release. Keep it directly above the Let line.
AppName := "UltraKeys"
AppVersion := "1.3.0"
;@Ahk2Exe-Let U_version = %A_PriorLine~U)^(.+"){1}(.+)".*$~$2%
;@Ahk2Exe-SetVersion %U_version%

AppRepo := "DaanishSuhood/UltraKeys"
; The installer's AppId, which names its uninstall key - how an installed copy
; tells itself apart from a portable one.
InstallerKey := "HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\{D0A7865C-3B2C-480C-BC27-24B43F339210}_is1"
; Update state (see lib\Updates.ahk): the check and download in flight, and
; the newer release the last check found ("" when there is none).
UpdCheckPID := 0, UpdPID := 0, UpdCheckManual := false, UpdMenu := ""
UpdLatest := "", UpdLatestTag := "", UpdLatestPage := ""

; ============================================================================
;  State
; ============================================================================
; Cfg is config.json loaded as Maps and Arrays (see lib\Config.ahk).
Cfg := Map(), CfgDir := "", CfgPath := "", ClipPath := "", FirstRun := false
; The hotstrings and hotkeys registered now, so a save can switch them off again.
BoundHotstrings := [], BoundHotkeys := [], BindErrors := []
; Lower-case exe names where nothing fires (settings > General).
ExcludedExes := []
; Clipboard history, newest first. ClipBusy is set while UltraKeys itself uses the
; clipboard (pasting a snippet, reading the selection), so that is not recorded.
ClipHist := [], ClipBusy := false
; Windows, built when first needed.
SetGui := "", PickGui := ""

; The gesture editor's drawing pad while one is open: {hwnd, done, move}.

GesturePad := ""
; Action types and commands (see lib\Actions.ahk), keys with their display names.
ActionTypes := ["run", "text", "keys", "window", "macro", "app"]
ActionTypeNames := ["Run a program, file, folder or URL", "Insert text", "Send keys", "Window command", "Play a macro", "UltraKeys command"]
WindowCmds := ["ontop", "minimize", "maximize", "close", "center", "transparent"]
WindowCmdNames := ["Toggle always on top", "Minimize", "Maximize / restore", "Close", "Center on screen", "Toggle transparency"]
AppCmds := ["menu", "clipboard", "snippets", "settings", "pause"]
AppCmdNames := ["Show the first popup menu", "Show clipboard history", "Insert a snippet (search list)", "Open UltraKeys settings", "Pause / resume UltraKeys"]
; A message another copy sends to this one: "show your settings".
WM_ULTRAKEYS_SHOW := DllCall("RegisterWindowMessage", "Str", "UltraKeys.ShowSettings", "UInt")

; Function libraries. Their few top-level lines (lists of names) must run
; before start-up below uses them, so they are included here.
#Include lib\Json.ahk
#Include lib\Config.ahk
#Include lib\Actions.ahk
#Include lib\FillIn.ahk
#Include lib\Bindings.ahk
#Include lib\AutoCorrect.ahk
#Include lib\Typing.ahk
#Include lib\Calc.ahk
#Include lib\Complete.ahk
#Include lib\Stats.ahk
#Include lib\Backup.ahk
#Include lib\ClipHistory.ahk
#Include lib\Picker.ahk
#Include lib\PopupMenu.ahk
#Include lib\Gestures.ahk
#Include lib\Macro.ahk
#Include lib\MacroEdit.ahk
#Include lib\Settings.ahk
#Include lib\Updates.ahk

if !A_IsCompiled && FileExist(A_ScriptDir "\UltraKeys.ico")
    TraySetIcon(A_ScriptDir "\UltraKeys.ico")

; ============================================================================
;  Start-up
; ============================================================================
HandOffToRunningCopy()
OnMessage(WM_ULTRAKEYS_SHOW, (*) => (ShowSettings(), 0))

OnMessage(0x0201, GesturePadMsg)     ; WM_LBUTTONDOWN
LoadConfig()
StatsLoad()
ComLoad()
BuildTray()
ClipInit()
ApplyBindings()
TypingInit()
BackupInit()
OnExit(AppExit)

if FirstRun {
    ShowSettings()
    TrayTip("UltraKeys runs in the tray. Double-click its icon to open the settings.", AppName, "Iconi")
} else if BindErrors.Length {
    TrayTip(BindErrors.Length " item(s) could not be turned on. Open the settings to see which.", AppName, "Icon!")
}
UpdCheck(false)

; Starting UltraKeys while it already runs (from the Start menu, say) opens the
; running copy's settings rather than a second copy.
HandOffToRunningCopy() {
    prev := A_DetectHiddenWindows
    DetectHiddenWindows(true)
    for hwnd in WinGetList("ahk_class AutoHotkey") {
        if WinGetPID(hwnd) = ProcessExist()
            continue
        if InStr(WinGetTitle(hwnd), A_ScriptFullPath) = 1 {
            PostMessage(WM_ULTRAKEYS_SHOW, 0, 0, , hwnd)
            ExitApp()
        }
    }
    DetectHiddenWindows(prev)
}

BuildTray() {
    tray := A_TrayMenu
    tray.Delete()
    tray.Add("&Settings", (*) => ShowSettings())
    tray.Add("Popup &menu", (*) => ShowPopupMenu())
    tray.Add("&Clipboard history", (*) => ShowClipPicker())
    tray.Add("Insert s&nippet", (*) => ShowSnippetPicker())
    tray.Add("&Record a macro", (*) => MacToggle(true))
    tray.Add()
    tray.Add("&Pause", (*) => TogglePause())
    tray.Add("Start with &Windows", (*) => SetStartup(!StartupEnabled()))
    tray.Add()
    tray.Add("Check for &updates...", (*) => UpdClicked())
    tray.Add("&About UltraKeys", (*) => UpdAbout())
    tray.Add("E&xit", (*) => ExitApp())
    tray.Default := "&Settings"
    RefreshTray()
}

RefreshTray() {
    tray := A_TrayMenu
    A_IsSuspended ? tray.Check("&Pause") : tray.Uncheck("&Pause")
    StartupEnabled() ? tray.Check("Start with &Windows") : tray.Uncheck("Start with &Windows")
    ; Named by place: the item says something else while recording.
    tray.Rename("5&", MacRec ? "Stop &recording" : "&Record a macro")
    A_IconTip := AppName (MacRec ? " (recording a macro)" : A_IsSuspended ? " (paused)" : "")
}

TogglePause() {
    ; Pausing stops a macro too. A recording has UltraKeys paused already.
    if MacRec
        return MacRecStop(true)
    if MacPlaying
        MacPlaying.stop := true
    Suspend(-1)
    RefreshTray()
    Notify(A_IsSuspended ? "UltraKeys paused" : "UltraKeys resumed")
    if SetGui
        SettingsStatus()
}

; A shortcut in the user's Startup folder, which the uninstaller also removes.
StartupLink() => A_Startup "\" AppName ".lnk"
StartupEnabled() => FileExist(StartupLink()) != ""

StartupLinkCreate() {
    if A_IsCompiled
        FileCreateShortcut(A_ScriptFullPath, StartupLink(), A_ScriptDir)
    else
        FileCreateShortcut(A_AhkPath, StartupLink(), A_ScriptDir, '"' A_ScriptFullPath '"')
}

SetStartup(on) {
    try {
        if on {
            StartupLinkCreate()
        } else if StartupEnabled() {
            FileDelete(StartupLink())
        }
    } catch as err {
        MsgBox("Could not change the Startup shortcut:`n" err.Message, AppName, "IconX")
    }
    RefreshTray()
    if SetGui
        SettingsSyncGeneral()
}

AppExit(*) {
    ClipSave()
    StatsSave()
    ComSave()
}
