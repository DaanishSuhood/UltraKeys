; ============================================================================
;  Bindings: hotstrings, hotkeys, the gesture button, screen edges
; ============================================================================
; Every binding is registered under a HotIf criterion: BindingAllowed for the
; excluded programs (settings > General), or, for an item with its own "works
; in" rule, a criterion for that rule which checks both. A save switches every
; binding off under the criterion it was made with and registers the current
; set again. Criteria are cached by rule, so re-saving reuses them instead of
; piling up new hotkey variants.

ApplyBindings() {
    global BoundHotstrings, BoundHotkeys, BindErrors, ExcludedExes

    ExcludedExes := ParseApps(Setting("excluded"))

    for b in BoundHotstrings {
        HotIf(b[1])
        try Hotstring(b[2], , "Off")
    }
    for b in BoundHotkeys {
        HotIf(b[1])
        try Hotkey(b[2], "Off")
    }
    BoundHotstrings := [], BoundHotkeys := [], BindErrors := []

    ; Snippets that share an abbreviation (and rule) are one hotstring that
    ; offers a choice between them.
    groups := Map(), order := []
    for s in Cfg["snippets"] {
        abbr := s.Get("abbr", "")
        if !s.Get("enabled", 1) || abbr = ""
            continue
        gk := (s.Get("case", 0) ? "C|" abbr : "|" StrLower(abbr)) "|" s.Get("inWord", 0) "|" ContextKey(s)
        if !groups.Has(gk)
            groups[gk] := [], order.Push(gk)
        groups[gk].Push(s)
    }
    for gk in order {
        grp := groups[gk], s := grp[1]
        opts := (s.Get("instant", 0) ? "*" : "") (s.Get("case", 0) ? "C" : "") (s.Get("inWord", 0) ? "?" : "")
            . (s.Get("keepTyped", 0) ? "B0" : "")
        key := ":" opts ":" s["abbr"]
        crit := CritFor(s)
        HotIf(crit)
        try {
            Hotstring(key, ExpandHotstring.Bind(grp), "On")
            BoundHotstrings.Push([crit, key])
        } catch as err {
            BindErrors.Push("Snippet '" s["abbr"] "': " err.Message)
        }
    }
    AutoCorrectBind()
    ComBind()

    for sc in Cfg["shortcuts"] {
        if sc.Get("enabled", 1) && sc.Get("hotkey", "") != ""
            BindHotkey(sc["hotkey"], ShortcutFired.Bind(sc), "Shortcut '" sc.Get("name", sc["hotkey"]) "'",
                ; Pause must still work to resume.
                sc.Get("type", "") = "app" && sc.Get("value", "") = "pause", CritFor(sc))
    }
    for m in Cfg["menus"]
        BindHotkey(m.Get("hotkey", ""), MenuHotkeyFired.Bind(m), "Hotkey of the menu '" m["name"] "'")
    for m in Cfg["macros"]
        if m.Get("enabled", 1)
            BindHotkey(m["hotkey"], MacroFired.Bind(m), "Hotkey of the macro '" m["name"] "'", , CritFor(m))
    ; Exempt from the pause that a recording brings, or it couldn't end one.
    BindHotkey(Setting("macroHotkey"), (*) => MacToggle(), "Macro recording hotkey", true, MacKeyAllowed)
    BindHotkey(Setting("snippetHotkey"), (*) => ShowSnippetPicker(), "Snippet list hotkey")
    if Setting("clipEnabled")
        BindHotkey(Setting("clipHotkey"), (*) => ShowClipPicker(), "Clipboard history hotkey")
    if Setting("gesturesEnabled")
        BindHotkey(Setting("gestureButton"), GestureDown, "Gesture button")

    HotIf()
    EdgeWatchUpdate()
    return BindErrors
}

BindHotkey(key, fn, what, exempt := false, crit := BindingAllowed) {
    global BoundHotkeys, BindErrors
    if Trim(key) = ""
        return
    ; $ makes a keyboard hotkey use the hook, so a shortcut that sends its own
    ; keys doesn't trigger itself.
    prefix := RegExMatch(key, "^[~*$]*", &m) ? m[0] : ""
    if !InStr(prefix, "$")
        key := "$" key
    HotIf(crit)
    try {
        Hotkey(key, fn, "On" (exempt ? " S" : " S0"))
        BoundHotkeys.Push([crit, key])
    } catch as err {
        BindErrors.Push(what " (" HotkeyText(key) "): " err.Message)
    }
}

; --- Where things work ---------------------------------------------------------

; "chrome, Excel; notepad.exe" -> ["chrome", "excel", "notepad.exe"]
ParseApps(text) {
    list := []
    for name in StrSplit(text, [",", ";", "`n"]) {
        name := StrLower(Trim(name, " `t`r"))
        if name != ""
            list.Push(name)
    }
    return list
}

; True when the window belongs to one of the listed programs. An entry matches
; the program's exe name, with or without ".exe", or any part of the window title.
AppMatch(list, hwnd) {
    if !list.Length || !hwnd
        return false
    try {
        exe := StrLower(WinGetProcessName(hwnd))
        title := WinGetTitle(hwnd)
    } catch {
        return false
    }
    bare := RegExReplace(exe, "\.exe$")
    for name in list
        if name = exe || name = bare || InStr(title, name)
            return true
    return false
}

; "" when an item works everywhere; otherwise its rule, as a cache key.
ContextKey(item) {
    mode := item.Get("appsMode", "all")
    if mode = "all" || Trim(item.Get("apps", "")) = ""
        return ""
    return mode "|" StrLower(Trim(item["apps"]))
}

; Whether an item may act on this window (menu items and gestures check it
; themselves; hotkeys and hotstrings go through CritFor).
ItemAllowedIn(item, hwnd) {
    if ContextKey(item) = ""
        return true
    return AppMatch(ParseApps(item["apps"]), hwnd) = (item["appsMode"] = "only")
}

CritFor(item) {
    static cache := Map()
    key := ContextKey(item)
    if key = ""
        return BindingAllowed
    if !cache.Has(key)
        cache[key] := ContextAllowed.Bind(ParseApps(item["apps"]), item["appsMode"] = "only")
    return cache[key]
}

ContextAllowed(list, only, *) {
    if !BindingAllowed()
        return false
    return AppMatch(list, WinExist("A")) = only
}

; Nothing fires in excluded programs, nor in UltraKeys' own windows: typing a
; snippet's text in the editor (or an answer in a fill-in form) must not expand it.
BindingAllowed(*) {
    hwnd := WinExist("A")
    try if WinGetPID(hwnd) = ProcessExist()
        return false
    return !AppMatch(ExcludedExes, hwnd)
}

; --- What fires ----------------------------------------------------------------

ExpandHotstring(grp, *) {
    ; What was typed is about to be replaced, so there is no word to finish.
    ComReset()
    end := A_EndChar
    ; Kept text: the ending key was not held back, so it is not added again.
    if grp[1].Get("keepTyped", 0)
        end := ""
    typed := grp[1].Get("keepTyped", 0) ? "" : grp[1]["abbr"]
    if grp.Length = 1
        return RunItem(grp[1], end, typed)
    ; Several snippets share the abbreviation: a menu at the caret picks one.
    m := Menu()
    for i, s in grp {
        label := (i < 10 ? "&" i "  " : "") StrReplace(s.Get("name", "") != "" ? s["name"]
            : s.Get("type", "text") = "text" ? Preview(s.Get("value", ""), 60) : ActionSummary(s["type"], s["value"]), "&", "&&")
        m.Add(label, ((item, *) => RunItem(item, end, typed)).Bind(s))
    }
    CoordMode("Caret", "Screen"), CoordMode("Menu", "Screen")
    if CaretGetPos(&cx, &cy)
        m.Show(cx, cy + 20)
    else
        m.Show()
}

ShortcutFired(sc, *) {
    RunItem(sc)
}

MacroFired(m, *) {
    MacPlay(m)
}

MenuHotkeyFired(m, *) {
    ShowPopupMenu(m)
}

; "^!n" -> "Ctrl+Alt+N", for lists and labels.
HotkeyText(key) {
    if key = ""
        return ""
    RegExMatch(key, "^([~*$<>#^!+]*)(.*)$", &m)
    mods := m[1], name := m[2]
    if name = ""
        return key
    out := ""
    for pair in [["#", "Win"], ["^", "Ctrl"], ["!", "Alt"], ["+", "Shift"]]
        if InStr(mods, pair[1])
            out .= pair[2] "+"
    if StrLen(name) = 1
        name := StrUpper(name)
    else if InStr(name, " & ")
        name := StrReplace(name, " & ", " + ")
    return out name
}
