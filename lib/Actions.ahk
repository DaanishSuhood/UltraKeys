; ============================================================================
;  Actions
; ============================================================================
; Shortcuts, menu items and gestures all run an action: a type and a value.
;   run     a program, file, folder or URL (value: what to run, with arguments)
;   text    insert text (value: the text, with variables)
;   keys    send keys in AutoHotkey Send syntax (value: e.g. ^c or !{Left})
;   window  a window command on the active window (value: a WindowCmds key)
;   macro   play a macro (value: its id)
;   app     an UltraKeys command (value: an AppCmds key)
;
; Variables, in text and in run targets:
;   {date} {time} {date:yyyy-MM-dd} {time:HH:mm}   now, in any FormatTime format
;   {clipboard}   the clipboard's text
;   {selection}   the selected text (UltraKeys copies it with Ctrl+C)
;   {cursor}      text only: where the caret ends up
; In a run target that is a URL, the values are URL-encoded.
;
; Text normally goes in exactly as written. With sendKeys set, names in braces
; such as {Enter}, {Tab} or {Ctrl down} are pressed as keys instead (AutoHotkey
; Send syntax); the variables above are still text.

; The lists of types and commands are set at the top of UltraKeys.ahk, before start-up uses them.

; Runs a snippet, shortcut, menu item or gesture. endChar: see InsertSnippet.
; typed: what a hotstring erased, typed back if a fill-in form is cancelled.
RunItem(item, endChar := "", typed := "") {
    if item.Get("type", "text") != "text" {
        StatsItem(item)
        return RunAction(item.Get("type", ""), item.Get("value", ""))
    }
    try {
        text := item.Get("value", ""), fills := ""
        if FillHasFields(text) {
            title := item.Get("name", "") != "" ? item["name"] : item.Get("abbr", "") != "" ? item["abbr"] : "Fill in"
            r := FillForm(text, title " - " AppName)
            if !r {
                if typed != ""
                    SendText(typed endChar)
                return
            }
            text := r.text, fills := r.fills
        }
        n := InsertSnippet(text, endChar, item.Get("sendKeys", 0), fills)
        ; Typing saved: what went in, less the abbreviation that was typed.
        StatsItem(item, n - StrLen(typed))
    } catch as err {
        Notify("UltraKeys could not do that: " err.Message, 4000)
    }
}

RunAction(atype, value) {
    try {
        switch atype {
            case "run": RunTarget(value)
            case "text": InsertSnippet(value)
            case "keys": Send(value)
            case "window": WindowCommand(value)
            case "macro":
                if !(m := MacById(value))
                    throw ValueError("its macro was deleted")
                MacPlay(m)
            case "app": AppCommand(value)
            default: throw ValueError("unknown action type '" atype "'")
        }
    } catch as err {
        Notify("UltraKeys could not do that: " err.Message, 4000)
    }
}

; One line for lists: what an action does.
ActionSummary(atype, value) {
    switch atype {
        case "run": return value
        case "text": return "Text: " Preview(value, 80)
        case "keys": return "Keys: " value
        case "window": return LabelFor(WindowCmds, WindowCmdNames, value)
        case "macro": return "Macro: " ((m := MacById(value)) ? m["name"] : "(deleted)")
        case "app":
            cmds := AppCmdList()
            return LabelFor(cmds[1], cmds[2], value)
    }
    return ""
}

LabelFor(keys, names, key) {
    for i, k in keys
        if k = key
            return names[i]
    return key
}

; Single-line preview of possibly multi-line text.
Preview(text, maxLen := 100) {
    text := Trim(RegExReplace(text, "\R", " ⏎ "), " `t")
    text := RegExReplace(text, "[ `t]{2,}", " ")
    return StrLen(text) > maxLen ? SubStr(text, 1, maxLen - 1) "…" : text
}

RunTarget(value) {
    isUrl := RegExMatch(value, "i)^[a-z][a-z0-9+.-]*://")
    target := ExpandVars(ExpandEnv(value), isUrl)
    if Trim(target) = ""
        throw ValueError("nothing to run")
    Run(target)
}

ExpandEnv(s) {
    if !InStr(s, "%")
        return s
    n := DllCall("ExpandEnvironmentStrings", "Str", s, "Ptr", 0, "UInt", 0, "UInt")
    buf := Buffer(n * 2)
    DllCall("ExpandEnvironmentStrings", "Str", s, "Ptr", buf, "UInt", n, "UInt")
    return StrGet(buf)
}

ExpandVars(text, urlEncode := false) {
    out := "", pos := 1
    while p := RegExMatch(text, "i)\{(date|time|clipboard|selection)(?::([^{}]*))?\}", &m, pos) {
        out .= SubStr(text, pos, p - pos)
        switch m[1], false {
            case "date": val := FormatTime(, m[2] != "" ? m[2] : "ShortDate")
            case "time": val := FormatTime(, m[2] != "" ? m[2] : "Time")
            case "clipboard": val := A_Clipboard
            case "selection":
                ; Copied once, however often it appears.
                if !IsSet(sel)
                    sel := GetSelection()
                val := sel
        }
        out .= urlEncode ? UrlEncode(val) : val
        pos := p + m.Len
    }
    return out SubStr(text, pos)
}

UrlEncode(s) {
    buf := Buffer(StrPut(s, "UTF-8"))
    StrPut(s, buf, "UTF-8")
    out := ""
    loop buf.Size - 1 {
        b := NumGet(buf, A_Index - 1, "UChar")
        if (b >= 0x30 && b <= 0x39) || (b >= 0x41 && b <= 0x5A) || (b >= 0x61 && b <= 0x7A)
            || b = 0x2D || b = 0x2E || b = 0x5F || b = 0x7E
            out .= Chr(b)
        else
            out .= Format("%{:02X}", b)
    }
    return out
}

; Inserts snippet text where the caret is. endChar is the key that ended a
; hotstring (space, Enter, a comma...), which the hotstring held back.
; fills: fill-in values to put in last (see lib\FillIn.ahk). Returns how many
; characters went in (not counting endChar), for the statistics.
InsertSnippet(raw, endChar := "", keys := false, fills := "") {
    if keys
        return InsertWithKeys(raw, endChar, fills)
    parts := StrSplit(raw, "{cursor}", , 2)
    before := FillApply(ExpandVars(parts[1]), fills)
    after := parts.Length > 1 ? FillApply(ExpandVars(parts[2]), fills) : ""
    ; With {cursor} the ending key is dropped: it would land after the caret.
    text := NormalizeNewlines(before after (parts.Length > 1 ? "" : endChar))
    if text = ""
        return 0
    InsertText(text)
    if parts.Length > 1 && (n := StrLen(NormalizeNewlines(after)))
        Send("{Left " n "}")
    return StrLen(text) - (parts.Length > 1 ? 0 : StrLen(endChar))
}

; Splits sendKeys text into ["text", s], ["key", "{Name}"] and ["cursor", ""].
KeyParts(raw, endChar := "") {
    parts := [], pos := 1, hasCursor := false
    ; {{} and {}} are AutoHotkey's names for the brace keys themselves.
    while p := RegExMatch(raw, "\{\{\}|\{\}\}|\{[^{}\r\n]+\}", &m, pos) {
        if p > pos
            parts.Push(["text", SubStr(raw, pos, p - pos)])
        tok := m[0]
        if tok = "{cursor}" {
            parts.Push(["cursor", ""])
            hasCursor := true
        } else if RegExMatch(tok, "i)^\{(date|time|clipboard|selection)(:[^{}]*)?\}$") {
            parts.Push(["text", ExpandVars(tok)])
        } else {
            parts.Push(["key", tok])
        }
        pos := p + m.Len
    }
    if pos <= StrLen(raw)
        parts.Push(["text", SubStr(raw, pos)])
    if !hasCursor && endChar != ""
        parts.Push(["text", endChar])

    return parts
}

; sendKeys text: typed piece by piece, with the {Key} names pressed in between.
InsertWithKeys(raw, endChar, fills := "") {
    parts := KeyParts(raw, endChar)
    ; After {cursor}, count what moves the caret right, to step back over it.
    back := 0, counting := false, sent := 0
    for part in parts {
        switch part[1] {
            case "text":
                text := NormalizeNewlines(FillApply(part[2], fills))
                SendText(text)
                sent += StrLen(text)
                if counting
                    back += StrLen(text)
            case "key":
                Send(part[2])
                if counting && RegExMatch(part[2], "i)^\{(Enter|Tab|Space)\}$")
                    back += 1
            case "cursor": counting := true
        }
    }
    if back
        Send("{Left " back "}")
    return sent - (counting ? 0 : StrLen(endChar))
}

NormalizeNewlines(s) => StrReplace(StrReplace(s, "`r`n", "`n"), "`r", "`n")

; Short single lines are typed; anything longer is pasted, which is instant and
; keeps formatting tools such as auto-indent out of the way. Settings > General
; can force one or the other.
InsertText(text) {
    mode := Setting("insertMode")
    if mode = "type" || (mode != "paste" && StrLen(text) <= 40 && !InStr(text, "`n"))
        SendText(text)
    else
        PasteText(text)
}

PasteText(text) {
    global ClipBusy
    ClipBusy := true
    saved := ClipboardAll()
    try {
        A_Clipboard := text
        if !ClipWait(1) {
            SendText(text)
            return
        }
        ClipSettle()
        Send("^v")
        ; The target reads the clipboard when it handles Ctrl+V, which can be a
        ; moment later; putting the old content back too soon pastes that instead.
        Sleep(300)
    } finally {
        A_Clipboard := saved
        SetTimer(ClipUnbusy, -600)
    }
}

; Pastes saved clipboard content (an image, copied files), then puts back what
; the clipboard held.
PasteClipData(data) {
    global ClipBusy
    ClipBusy := true
    saved := ClipboardAll()
    try {
        A_Clipboard := data
        ClipSettle()
        Send("^v")
        Sleep(400)
    } finally {
        A_Clipboard := saved
        SetTimer(ClipUnbusy, -800)
    }
}

; Clipboard managers (and other copies of UltraKeys) read the clipboard as soon
; as it changes. If Ctrl+V arrives while one still has it open, the target
; can't open it and silently pastes nothing, so they get a moment first.
ClipSettle() => Sleep(150)

; The selected text, copied with Ctrl+C; the clipboard is put back afterwards.
GetSelection() {
    global ClipBusy
    ClipBusy := true
    saved := ClipboardAll()
    sel := ""
    try {
        A_Clipboard := ""
        Send("^c")
        if ClipWait(0.6)
            sel := A_Clipboard
    } finally {
        A_Clipboard := saved
        SetTimer(ClipUnbusy, -600)
    }
    return sel
}

ClipUnbusy() {
    global ClipBusy
    ClipBusy := false
}

WindowCommand(cmd) {
    hwnd := WinExist("A")
    if !hwnd
        return
    ; The desktop and the taskbar are windows too, but not ones to act on.
    if WinGetClass(hwnd) ~= "^(Progman|WorkerW|Shell_TrayWnd|Shell_SecondaryTrayWnd)$"
        return
    switch cmd {
        case "ontop":
            WinSetAlwaysOnTop(-1, hwnd)
            Notify("Always on top: " (WinGetExStyle(hwnd) & 0x8 ? "on" : "off"))
        case "minimize": WinMinimize(hwnd)
        case "maximize": WinGetMinMax(hwnd) = 1 ? WinRestore(hwnd) : WinMaximize(hwnd)
        case "close": WinClose(hwnd)
        case "center": CenterWindow(hwnd)
        case "transparent":
            WinSetTransparent(WinGetTransparent(hwnd) = "" ? 200 : "Off", hwnd)
        default: throw ValueError("unknown window command '" cmd "'")
    }
}

; Centres a window on the monitor it is mostly on.
CenterWindow(hwnd) {
    if WinGetMinMax(hwnd) != 0
        WinRestore(hwnd)
    WinGetPos(&x, &y, &w, &h, hwnd)
    cx := x + w // 2, cy := y + h // 2
    mon := 1
    loop MonitorGetCount() {
        MonitorGet(A_Index, &l, &t, &r, &b)
        if cx >= l && cx < r && cy >= t && cy < b {
            mon := A_Index
            break
        }
    }
    MonitorGetWorkArea(mon, &l, &t, &r, &b)
    WinMove(l + (r - l - w) // 2, t + (b - t - h) // 2, , , hwnd)
}

; The macros, for a list to choose from: [ids, names].
MacroList() {
    ids := [], names := []
    for m in Cfg["macros"]
        ids.Push(m["id"]), names.Push(m["name"])
    return [ids, names]
}

; The UltraKeys commands, with one "show menu" per popup menu: [keys, names].
AppCmdList() {
    keys := [], names := []
    for m in Cfg["menus"]
        keys.Push("menu:" m["name"]), names.Push("Show the menu: " m["name"])
    for i, k in AppCmds
        if k != "menu"
            keys.Push(k), names.Push(AppCmdNames[i])
    return [keys, names]
}

AppCommand(cmd) {
    if SubStr(cmd, 1, 5) = "menu:" {
        m := MenuByName(SubStr(cmd, 6))
        if !m
            throw ValueError("there is no menu called '" SubStr(cmd, 6) "'")
        return ShowPopupMenu(m)
    }
    switch cmd {
        case "menu": ShowPopupMenu()
        case "clipboard": ShowClipPicker()
        case "snippets": ShowSnippetPicker()
        case "settings": ShowSettings()
        case "pause": TogglePause()
        default: throw ValueError("unknown UltraKeys command '" cmd "'")
    }
}

; A tooltip by the mouse that goes away by itself.
Notify(text, ms := 1500) {
    ToolTip(text, , , 2)
    SetTimer(NotifyHide, -ms)
}

NotifyHide() => ToolTip(, , , 2)
