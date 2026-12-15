; ============================================================================
;  Config
; ============================================================================
; Everything the user sets up lives in one file, config.json:
;   settings   Map of the options in DefaultSettings()
;   snippets   [{abbr, instant, case, inWord, keepTyped, ...item}]
;   shortcuts  [{hotkey, ...item}]
;   gestures   [{gesture, ...item}]     gesture: moves separated by spaces, "D R"
;   menus      [{name, hotkey, edge, items: [{group, icon, expand, ...item}]}]
;   clipPins   [text]                   pinned clipboard entries
; where every item also has:
;   name, type, value, sendKeys    the action (see lib\Actions.ahk)
;   apps, appsMode                 where it works: appsMode all / only / except
;   enabled                        (menu items ignore it)
; A menu item named "-" is a separator. Keep the key names stable, or people
; lose what they set up; NormalizeConfig fills in whatever a file leaves out.
;
; The file is in %APPDATA%\UltraKeys, unless a config.json sits beside the script
; or exe: then that one is used (a portable copy, on a USB stick say).

DefaultSettings() => Map(
    "clipEnabled", 1,
    "clipHotkey", "^!v",
    "clipMax", 50,
    "clipPersist", 0,
    "clipImages", 1,
    "clipExcluded", "",
    "snippetHotkey", "",
    "gesturesEnabled", 0,
    "gestureButton", "RButton",
    "gesture8", 0,
    "insertMode", "auto",
    "excluded", ""
)

ItemDefaults(kind) {
    d := Map("name", "", "type", kind = "snippets" ? "text" : "run", "value", "", "sendKeys", 0,
        "apps", "", "appsMode", "all", "enabled", 1)
    switch kind {
        case "snippets":
            for k, v in Map("abbr", "", "instant", 0, "case", 0, "inWord", 0, "keepTyped", 0)
                d[k] := v
        case "shortcuts": d["hotkey"] := ""
        case "gestures": d["gesture"] := ""
        case "menu":
            for k, v in Map("group", "", "icon", "", "expand", 0)
                d[k] := v
    }
    return d
}

; A new item of a kind, with the given keys set.
NewItem(kind, pairs*) {
    item := ItemDefaults(kind)
    loop pairs.Length // 2
        item[pairs[A_Index * 2 - 1]] := pairs[A_Index * 2]
    return item
}

; What a first run starts with: a few of each, so every tab shows how it works.
DefaultConfig() {
    return Map(
        "settings", DefaultSettings(),
        "snippets", [
            NewItem("snippets", "abbr", "btw", "value", "by the way"),
            NewItem("snippets", "abbr", ";date", "value", "{date:yyyy-MM-dd}", "instant", 1, "inWord", 1),
            NewItem("snippets", "abbr", ";time", "value", "{time:HH:mm}", "instant", 1, "inWord", 1),
            NewItem("snippets", "abbr", ";mail", "value", "Hi {cursor},`n`nThanks,`n", "instant", 1, "inWord", 1),
            NewItem("snippets", "abbr", ";reply", "name", "Reply with a form", "instant", 1, "inWord", 1,
                "value", "Hi {input:Name},`n`nThanks for your {choose:About=message|order|question}. "
                . "{optional:Promise a date}I'll get back to you by {pickdate:Reply by=dddd d MMMM}.{/optional}`n`nBest regards,`n")
        ],
        "shortcuts", [
            NewItem("shortcuts", "hotkey", "^!n", "name", "Notepad", "value", "notepad.exe"),
            NewItem("shortcuts", "hotkey", "^!t", "name", "Always on top", "type", "window", "value", "ontop"),
            NewItem("shortcuts", "hotkey", "^!g", "name", "Search the web for the selection",
                "value", "https://www.google.com/search?q={selection}")
        ],
        "menus", [Map("name", "Main", "hotkey", "^!Space", "edge", "", "items", [
            NewItem("menu", "name", "Notepad", "value", "notepad.exe"),
            NewItem("menu", "name", "Calculator", "value", "calc.exe"),
            NewItem("menu", "name", "Downloads", "value", "%USERPROFILE%\Downloads", "expand", 1),
            NewItem("menu", "name", "Documents", "group", "Folders", "value", "%USERPROFILE%\Documents"),
            NewItem("menu", "name", "Desktop", "group", "Folders", "value", "%USERPROFILE%\Desktop"),
            NewItem("menu", "name", "-", "type", ""),
            NewItem("menu", "name", "Insert today's date", "type", "text", "value", "{date:d MMMM yyyy}"),
            NewItem("menu", "name", "Insert a snippet...", "type", "app", "value", "snippets"),
            NewItem("menu", "name", "Clipboard history...", "type", "app", "value", "clipboard")
        ])],
        "gestures", [
            NewItem("gestures", "gesture", "L", "name", "Back", "type", "keys", "value", "!{Left}"),
            NewItem("gestures", "gesture", "R", "name", "Forward", "type", "keys", "value", "!{Right}"),
            NewItem("gestures", "gesture", "U D", "name", "Refresh", "type", "keys", "value", "{F5}"),
            NewItem("gestures", "gesture", "D", "name", "Minimize", "type", "window", "value", "minimize"),
            NewItem("gestures", "gesture", "U", "name", "Maximize / restore", "type", "window", "value", "maximize"),
            NewItem("gestures", "gesture", "D R", "name", "Close window", "type", "window", "value", "close")
        ],
        "clipPins", []
    )
}

LoadConfig() {
    global Cfg, CfgDir, CfgPath, ClipPath, FirstRun

    CfgDir := FileExist(A_ScriptDir "\config.json") ? A_ScriptDir : A_AppData "\" AppName
    CfgPath := CfgDir "\config.json"
    ClipPath := CfgDir "\clipboard.json"

    if !FileExist(CfgPath) {
        FirstRun := true
        Cfg := DefaultConfig()
        SaveConfig()
        return
    }
    try {
        Cfg := JsonLoad(FileRead(CfgPath, "UTF-8"))
        if !(Cfg is Map)
            throw ValueError("the file does not hold a JSON object")
    } catch as err {
        ; Keep the broken file for the user to fix or recover from, and start clean.
        keep := CfgDir "\config.broken-" FormatTime(, "yyyyMMdd-HHmmss") ".json"
        try FileCopy(CfgPath, keep)
        MsgBox(CfgPath " could not be read (" err.Message ").`n`nUltraKeys starts with the "
            . "default setup. Your file was kept as:`n" keep, AppName, "Icon!")
        Cfg := DefaultConfig()
        SaveConfig()
        return
    }
    NormalizeConfig(Cfg)
}

; Fills in whatever an older or hand-edited file leaves out, and drops what
; isn't the right shape rather than tripping up later code.
NormalizeConfig(c) {
    if !c.Has("settings") || !(c["settings"] is Map)
        c["settings"] := Map()
    st := c["settings"]
    for k, v in DefaultSettings()
        if !st.Has(k)
            st[k] := v

    ; 0.1.0 had one menu ("menu" + settings.menuHotkey) and snippets with "text".
    if !c.Has("menus") && c.Has("menu") && c["menu"] is Array
        c["menus"] := [Map("name", "Main", "hotkey", st.Get("menuHotkey", ""), "edge", "", "items", c["menu"])]
    if c.Has("menu")
        c.Delete("menu")
    if st.Has("menuHotkey")
        st.Delete("menuHotkey")

    for kind in ["snippets", "shortcuts", "gestures"]
        c[kind] := NormalizeItems(kind, c.Get(kind, []))
    for item in c["snippets"] {
        if item.Has("text") {
            if item["value"] = ""
                item["value"] := item["text"]
            item.Delete("text")
        }
    }

    menus := []
    for m in (c.Has("menus") && c["menus"] is Array ? c["menus"] : []) {
        if !(m is Map)
            continue
        for k, v in Map("name", "Menu " (menus.Length + 1), "hotkey", "", "edge", "")
            if !m.Has(k)
                m[k] := v
        m["items"] := NormalizeItems("menu", m.Get("items", []))
        menus.Push(m)
    }
    c["menus"] := menus

    pins := []
    for p in (c.Has("clipPins") && c["clipPins"] is Array ? c["clipPins"] : [])
        if !(p is Object) && p != ""
            pins.Push(String(p))
    c["clipPins"] := pins
}

NormalizeItems(kind, list) {
    out := []
    if !(list is Array)
        return out
    for item in list {
        if !(item is Map)
            continue
        for k, v in ItemDefaults(kind)
            if !item.Has(k)
                item[k] := v
        out.Push(item)
    }
    return out
}

; Written to a temp file and moved over, so a crash mid-write never leaves half a file.
SaveConfig() {
    try {
        DirCreate(CfgDir)
        tmp := CfgPath ".tmp"
        if FileExist(tmp)
            FileDelete(tmp)
        FileAppend(JsonDump(Cfg), tmp, "UTF-8-RAW")
        FileMove(tmp, CfgPath, true)
    } catch as err {
        MsgBox("Could not save " CfgPath ":`n" err.Message, AppName, "IconX")
        return false
    }
    return true
}

; Shorthand for one setting.
Setting(name) => Cfg["settings"].Get(name, DefaultSettings().Get(name, ""))

MenuByName(name) {
    for m in Cfg["menus"]
        if m["name"] = name
            return m
    return ""
}
