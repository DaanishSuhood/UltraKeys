; ============================================================================
;  Auto-complete: word suggestions as you type
; ============================================================================
; After a few letters a small list under the caret offers words that start that
; way. The accept key (Tab, unless changed) inserts the highlighted one,
; Ctrl+Down and Ctrl+Up move through the list, a click picks, Esc hides it until
; the next word. Off until it is turned on in settings.
;
; The words are the ones the user types, plus a list of common English ones.
; Learned words live in words.json beside config.json, not in it: they are
; personal, and an export or a backup of the setup shouldn't carry them.
;   words   {word in small letters: {n, cap, low, text, last}}
;           n: times typed; cap / low: times typed with / without capitals where
;           that says something; text: how it is written with capitals; last: yyyyMMdd
;
; What is learned is kept narrow on purpose, as this sees everything typed:
;   - only whole words of letters (with ' or - inside), ended by a space. What
;     Tab, Enter or a click ends is often a name, a search or a password.
;   - nothing with a digit or symbol in it: no codes, addresses, links, paths.
;   - nothing from a password box, nor when it can't be told whether it is one.
;   - nothing in the excluded programs, nor while UltraKeys is paused.
; A word is offered once it has been typed twice, so a one-off typo isn't.

ComWordsMax := 5000      ; learned words kept
ComMinCount := 2         ; times typed before a word is offered
ComRowsMax := 5
ComKeys := ["Tab", "Right", "^Space"]
ComKeyNames := ["Tab", "Right arrow", "Ctrl+Space"]
; Tab completes by itself in these, or they hold secrets. Exe names, so that a
; window title with "code" in it doesn't match.
ComDefaultExcluded := "WindowsTerminal.exe, cmd.exe, powershell.exe, pwsh.exe, mintty.exe, Code.exe, devenv.exe, "
    . "idea64.exe, pycharm64.exe, notepad++.exe, KeePass.exe, KeePassXC.exe, Bitwarden.exe, 1Password.exe"
; A word: letters, with single apostrophes or hyphens inside.
ComWordRx := "[\p{L}\p{M}]+(?:['’-][\p{L}\p{M}]+)*"

ComWords := Map(), ComDirty := false
; What was typed lately, and the window it went to. It starts with a line break
; when the place typing began is known to be the start of a word.
ComBuf := "", ComWin := 0
; Esc was pressed: nothing more for this word.
ComDismissed := false
; The list on screen: its words, the highlighted one (0: none), when it was drawn.
ComGui := "", ComList := [], ComSel := 0, ComVisible := false, ComShownAt := 0
ComExcluded := [], ComSkip := Map(), ComKeyOn := ""

; Called by ApplyBindings: picks up the settings.
ComBind() {
    global ComExcluded, ComSkip
    ComReset()
    ComExcluded := ParseApps(Setting("completeExcluded"))
    ; Typos and abbreviations turn into something else, so they aren't words.
    ComSkip := Map()
    for t in Cfg["autocorrect"]
        ComSkip[StrLower(t["typo"])] := true
    for s in Cfg["snippets"]
        ComSkip[StrLower(s.Get("abbr", ""))] := true
}

; --- Watching what is typed -------------------------------------------------------

ComReset(start := "") {
    global ComBuf := start, ComDismissed := false
    SetTimer(ComSuggest, 0)
    ComHide()
}

ComClick() {
    ; A click on the list itself picks from it.
    if ComVisible {
        MouseGetPos(, , &win)
        if win = ComGui.Hwnd
            return
    }
    ComReset()
}

ComKey(key) {
    global ComBuf
    if key = "Backspace" && !GetKeyState("Ctrl") && !GetKeyState("Alt") {
        ComBuf := SubStr(ComBuf, 1, -1)
        ComLater()
    } else {
        ComReset(key = "Enter" || key = "NumpadEnter" || key = "Tab" ? "`n" : "")
    }
}

ComChar(ch) {
    global ComBuf, ComWin, ComDismissed
    if A_IsSuspended || !Setting("completeEnabled") {
        if ComBuf != ""
            ComReset()
        return
    }
    hwnd := WinExist("A")
    if hwnd != ComWin {
        ComWin := hwnd
        ComReset()
        SetTimer(ComWake, -1)
    }
    c := Ord(ch)
    if c = 9 || c = 10 || c = 13
        return ComReset("`n")
    ; Another control character: Ctrl+V, Ctrl+Z, Ctrl+Backspace...
    if c < 32 || c = 127
        return ComReset()
    ComBuf := SubStr(ComBuf ch, -150)
    if ch = " " {
        ComDismissed := false
        SetTimer(ComSuggest, 0)
        ComHide()
        ComLearn(ComBuf)
    } else {
        ComLater()
    }
}

; The list waits for a short pause, so fast typing doesn't make it flicker.
ComLater() {
    if ComPrefix(ComBuf) = "" {
        SetTimer(ComSuggest, 0)
        ComHide()
    } else {
        SetTimer(ComSuggest, -80)
    }
}

; The word being typed, or "" when it isn't one to finish: too short, or part
; of an address, a path, a number or code.
ComPrefix(buf) {
    if !RegExMatch(buf, "(?:^|\s)[`"'‘“(\[]*(" ComWordRx ")$", &m)
        return ""
    return StrLen(m[1]) >= Setting("completeMin") ? m[1] : ""
}

ComAllowed() => BindingAllowed() && !AppMatch(ComExcluded, WinExist("A"))

; Browsers only start describing their page when first asked, and the first
; answer can miss a password box. Asked on the first letter in a window, they
; are ready by the time there is something to offer or learn.
ComWake() => ComAllowed() && ComSecret()

; --- Learning ----------------------------------------------------------------------

; buf ends with the space that ended a word.
ComLearn(buf) {
    if !Setting("completeLearn") || !(w := ComLastWord(buf)) || !ComAllowed() || ComSecret()
        return
    ComNote(w.word, w.start)
}

; {word, start} for a word worth learning at the end of buf, else "". start:
; it opens a sentence, so its capital says nothing about how it is written.
ComLastWord(buf) {
    ; The white space before it shows that it was seen from its first letter.
    if !RegExMatch(buf, "s)^(.*\s)[`"'‘“(\[]*(" ComWordRx ")[`"'’”)\],.;:!?…]*\s$", &m)
        return ""
    word := StrReplace(m[2], "’", "'")
    if StrLen(word) < 4 || StrLen(word) > 30 || ComSkip.Has(StrLower(word)) || RegExMatch(word, "i)(.)\1\1")
        return ""
    return {word: word, start: RegExMatch(m[1], "(^|[.!?…:][`"'’”)\]]*|\n)\s*$") > 0}
}

ComNote(word, start := false, times := 1) {
    global ComDirty := true
    key := StrLower(word)
    if !ComWords.Has(key)
        ComWords[key] := Map("n", 0, "cap", 0, "low", 0, "text", key, "last", "")
    e := ComWords[key]
    e["n"] += times
    e["last"] := A_YYYY A_MM A_DD
    if word == key {
        e["low"] += times
    } else if !start && !GetKeyState("CapsLock", "T") {
        e["cap"] += times
        e["text"] := word
    }
    SetTimer(ComSave, -30000)
}

; How a learned word is written: with its capitals if that is how it is mostly typed.
ComText(key, e) => e["cap"] > e["low"] ? e["text"] : key

ComPath() => CfgDir "\words.json"

ComLoad() {
    global ComWords := Map()
    f := ""
    try f := JsonLoad(FileRead(ComPath(), "UTF-8"))
    if !(f is Map) || !(f.Get("words", "") is Map)
        return
    for key, e in f["words"] {
        if !(e is Map) || key = ""
            continue
        text := e.Get("text", ""), last := e.Get("last", "")
        ComWords[StrLower(key)] := Map("n", StatsNum(e, "n"), "cap", StatsNum(e, "cap"), "low", StatsNum(e, "low"),
            "text", text is Object || StrLower(text) != StrLower(key) ? StrLower(key) : String(text),
            "last", last is Object ? "" : String(last))
    }
}

ComSave() {
    global ComDirty
    if !ComDirty
        return
    ComPrune()
    try {
        WriteWhole(ComPath(), JsonDump(Map("words", ComWords)))
        ComDirty := false
    }
}

; Drops words typed once and not again for 60 days, then, over the limit, the
; least used.
ComPrune() {
    old := FormatTime(DateAdd(A_Now, -60, "Days"), "yyyyMMdd")
    drop := []
    for key, e in ComWords
        if e["n"] < ComMinCount && StrCompare(e["last"], old) < 0
            drop.Push(key)
    for key in drop
        ComWords.Delete(key)
    if ComWords.Count <= ComWordsMax
        return
    lines := ""
    for key, e in ComWords
        lines .= Format("{:09}", e["n"]) " " Format("{:8}", e["last"]) " " key "`n"
    over := ComWords.Count - ComWordsMax
    loop parse Sort(RTrim(lines, "`n")), "`n" {
        if A_Index > over
            break
        ComWords.Delete(SubStr(A_LoopField, 20))
    }
}

ComForget() {
    global ComWords := Map(), ComDirty := false
    ComReset()
    try FileDelete(ComPath())
}

; --- Finding words --------------------------------------------------------------------

; The best words that start with prefix and save at least two keys, written to
; match it: "Rep" offers "Report", "REP" "REPORT".
ComMatches(prefix) {
    p := StrLower(StrReplace(prefix, "’", "'")), n := StrLen(p)
    recent := FormatTime(DateAdd(A_Now, -14, "Days"), "yyyyMMdd")
    found := []
    for key, e in ComWords
        if SubStr(key, 1, n) == p && e["n"] >= ComMinCount && StrLen(key) >= n + 2
            found.Push({text: ComText(key, e), score: e["n"] * (StrCompare(e["last"], recent) >= 0 ? 2 : 1)})
    if Setting("completeCommon")
        for w in ComCommon()
            if SubStr(w.key, 1, n) == p && StrLen(w.key) >= n + 2 && !ComLearned(w.key)
                found.Push({text: w.text, score: -A_Index})
    found := SortIdx(found, (a, b) => b.score - a.score || StrLen(a.text) - StrLen(b.text))
    out := []
    for f in found {
        if A_Index > ComRowsMax
            break
        out.Push(ComCase(prefix, f.text))
    }
    return out
}

ComLearned(key) => ComWords.Has(key) && ComWords[key]["n"] >= ComMinCount

ComCase(prefix, text) {
    first := SubStr(prefix, 1, 1)
    if first == StrLower(first)
        return text
    return StrLen(prefix) > 1 && prefix == StrUpper(prefix) ? StrUpper(text) : TitleFirst(text)
}

; Whether what is typed is itself a word. Then nothing is highlighted, so that
; Tab after a finished word in a form still goes to the next box.
ComIsWord(prefix) {
    static common := ""
    if !common {
        common := Map()
        for w in ComCommon()
            common[w.key] := true
        for key in StrSplit(ComWhole(), " ")
            common[key] := true
    }
    key := StrLower(StrReplace(prefix, "’", "'"))
    return ComLearned(key) || common.Has(key)
}

; --- The list at the caret ---------------------------------------------------------------

ComSuggest() {
    prefix := ComPrefix(ComBuf)
    if prefix = "" || ComDismissed || WinExist("A") != ComWin || !ComAllowed()
        return ComHide()
    list := ComMatches(prefix)
    if !list.Length || ComSecret() || !ComCaret(&x, &y, &h)
        return ComHide()
    ComShow(list, ComIsWord(prefix) ? 0 : 1, x, y, h)
}

ComShow(list, sel, x, y, h) {
    global ComList := list, ComVisible := true, ComShownAt := A_TickCount
    if !ComGui
        ComBuild()
    ComSelect(sel)
    ; Sizes are in unscaled units, which the Gui scales for the screen.
    w := ComTextWidth(ComGui["Hint"]) + 12
    for word in list {
        ComGui.rows[A_Index].Text := "  " word
        w := Max(w, ComTextWidth(ComGui.rows[A_Index]) + 16)
    }
    for row in ComGui.rows {
        row.Visible := A_Index <= list.Length
        row.Move(1, 1 + (A_Index - 1) * 24, w - 2, 24)
    }
    ComGui["Hint"].Move(1, 1 + list.Length * 24, w - 2, 20)
    scale := A_ScreenDPI / 96
    pw := Round(w * scale) + 2, ph := Round((list.Length * 24 + 22) * scale) + 2
    ; Under the caret, or above it where there is no room; kept on its monitor.
    mon := MonitorGetPrimary()
    loop MonitorGetCount() {
        MonitorGet(A_Index, &l, &t, &r, &b)
        if x >= l && x < r && y >= t && y < b
            mon := A_Index
    }
    MonitorGetWorkArea(mon, &l, &t, &r, &b)
    top := y + h + 4
    if top + ph > b
        top := y - ph - 4
    ComGui.Show("NA x" Round(Max(Min(x, r - pw), l)) " y" Round(Max(top, t)) " w" w " h" (list.Length * 24 + 22))
    SetTimer(ComWatch, 200)
}

; It never takes the focus (WS_EX_NOACTIVATE): typing goes on underneath it.
ComBuild() {
    global ComGui
    g := Gui("+AlwaysOnTop -Caption +ToolWindow +Border +E0x08000000", AppName " suggestions")
    g.BackColor := "FFFFFF"
    g.MarginX := 0, g.MarginY := 0
    g.SetFont("s10", "Segoe UI")
    g.rows := []
    loop ComRowsMax {
        ; 0x200 centres the text in its row.
        row := g.AddText("x1 y1 w100 h24 0x200 BackgroundFFFFFF", "")
        row.OnEvent("Click", ((i, *) => ComAccept(i)).Bind(A_Index))
        g.rows.Push(row)
    }
    g.SetFont("s8")
    g.AddText("vHint x1 y1 w100 h20 0x200 c606060 BackgroundF5F5F5", "")
    ; Rounded corners, on Windows 11.
    try DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", g.Hwnd, "UInt", 33, "Int*", 3, "UInt", 4)
    ComGui := g
}

; The width of a Text control's text, in unscaled units.
ComTextWidth(ctl) {
    s := ctl.Text, size := Buffer(8, 0)
    dc := DllCall("GetDC", "Ptr", ctl.Hwnd, "Ptr")
    old := DllCall("SelectObject", "Ptr", dc, "Ptr", SendMessage(0x31, 0, 0, ctl), "Ptr")   ; WM_GETFONT
    DllCall("GetTextExtentPoint32", "Ptr", dc, "Str", s, "Int", StrLen(s), "Ptr", size)
    DllCall("SelectObject", "Ptr", dc, "Ptr", old)
    DllCall("ReleaseDC", "Ptr", ctl.Hwnd, "Ptr", dc)
    return Ceil(NumGet(size, 0, "Int") * 96 / A_ScreenDPI)
}

ComKeyIdx() => IndexOf(ComKeys, Setting("completeKey"), 1)

; Highlights a row; 0 for none. The accept key is only taken while one is.
ComSelect(i) {
    global ComSel := i
    for row in ComGui.rows {
        row.Opt("Background" (A_Index = i ? "CFE4FA" : "FFFFFF"))
        row.Redraw()
    }
    ComGui["Hint"].Text := "   " (i ? ComKeyNames[ComKeyIdx()] " inserts · Ctrl+↓ next" : "Ctrl+↓ picks") " · Esc hides"
    ComKeysOn(true, i > 0)
}

; The keys are ordinary hotkeys that exist only while the list is up, so they
; keep their usual meaning the rest of the time.
ComKeysOn(on, accept := false) {
    global ComKeyOn
    static others := false
    want := on && accept ? "$" ComKeys[ComKeyIdx()] : ""
    HotIf(ComShowing)
    if ComKeyOn != "" && ComKeyOn != want
        Hotkey(ComKeyOn, "Off")
    if want != "" && ComKeyOn != want
        Hotkey(want, (*) => ComAccept(), "On")
    ComKeyOn := want
    if others != on {
        Hotkey("$^Down", (*) => ComMove(1), on ? "On" : "Off")
        Hotkey("$^Up", (*) => ComMove(-1), on ? "On" : "Off")
        Hotkey("$Escape", (*) => ComDismiss(), on ? "On" : "Off")
        others := on
    }
    HotIf()
}

ComShowing(*) => ComVisible && WinExist("A") = ComWin

ComMove(step) {
    global ComShownAt := A_TickCount
    i := ComSel + step
    ComSelect(i > ComList.Length ? 1 : i < 1 ? ComList.Length : i)
}

ComDismiss() {
    global ComDismissed := true
    ComHide()
}

ComHide() {
    global ComVisible
    if !ComVisible
        return
    ComVisible := false
    ComKeysOn(false)
    SetTimer(ComWatch, 0)
    ComGui.Hide()
}

; Takes the list away when typing has moved on in some way that isn't a key:
; another window, a context menu, scrolling, or just a long pause.
ComWatch() {
    if A_IsSuspended || WinExist("A") != ComWin || A_TickCount - ComShownAt > 8000
        || GetKeyState("RButton", "P") || GetKeyState("MButton", "P")
        ComHide()
}

; Inserts a word from the list in place of what is typed of it. With no row
; given (so from the key) it is the highlighted one.
ComAccept(row := 0) {
    global ComBuf
    i := row || ComSel
    prefix := ComPrefix(ComBuf), n := StrLen(prefix)
    word := i >= 1 && i <= ComList.Length ? ComList[i] : ""
    SetTimer(ComSuggest, 0)
    ComHide()
    ; A letter typed since the list was drawn may have made it out of date.
    if word = "" || !n || StrLower(SubStr(word, 1, n)) != StrLower(StrReplace(prefix, "’", "'")) {
        ; The key was taken for nothing, so it is passed on.
        if !row
            Send(["{Tab}", "{Right}", "^{Space}"][ComKeyIdx()])
        return
    }
    if SubStr(word, 1, n) == prefix {
        SendText(SubStr(word, n + 1))
    } else {
        Send("{Backspace " n "}")
        SendText(word)
    }
    ComBuf := SubStr(ComBuf, 1, -n) word
    ; The typed half of the word mustn't count towards a typo, snippet or sum.
    CalcReset()
    Hotstring("Reset")
    StatsComplete(StrLen(word) - n - 1)
}

; --- Asking Windows about the place being typed in ----------------------------------------

; UI Automation, for what older ways can't tell about browsers and newer apps.
; Short time limits, so a program that hangs doesn't hold up everything else.
ComUia() {
    static uia := "", tried := false
    if !tried {
        tried := true
        try {
            uia := ComObject("{E22AD333-B25F-460C-83D0-0581107395C9}", "{34723AFF-0C9D-49D0-9896-7AB52DF8CD8A}")
            ComCall(61, uia, "UInt", 300)     ; ConnectionTimeout, ms
            ComCall(63, uia, "UInt", 300)     ; TransactionTimeout, ms
        }
    }
    return uia
}

; The element with the keyboard focus, as a COM pointer to release, or 0.
ComFocused() {
    el := 0
    if uia := ComUia()
        try ComCall(8, uia, "Ptr*", &el)
    return el
}

; True in a password box, and also when there is no telling.
ComSecret() {
    if !(el := ComFocused())
        return true
    secret := 1
    try ComCall(35, el, "Int*", &secret)      ; CurrentIsPassword
    ObjRelease(el)
    return secret != 0
}

; Where the caret is on the screen, and its height. False if nothing can tell.
ComCaret(&x, &y, &h) {
    ; Classic controls.
    info := Buffer(72, 0)
    NumPut("UInt", 72, info)
    thread := DllCall("GetWindowThreadProcessId", "Ptr", WinExist("A"), "Ptr", 0, "UInt")
    if !DllCall("GetGUIThreadInfo", "UInt", thread, "Ptr", info)
        return false
    focus := NumGet(info, 16, "Ptr"), owner := NumGet(info, 48, "Ptr")
    h := NumGet(info, 68, "Int") - NumGet(info, 60, "Int")
    if owner && h > 0 {
        pt := Buffer(8)
        NumPut("Int", NumGet(info, 56, "Int"), "Int", NumGet(info, 60, "Int"), pt)
        DllCall("ClientToScreen", "Ptr", owner, "Ptr", pt)
        x := NumGet(pt, 0, "Int"), y := NumGet(pt, 4, "Int")
        return true
    }
    return ComCaretAcc(focus, &x, &y, &h) || ComCaretUia(&x, &y, &h)
}

; Browsers and the many apps built on one.
ComCaretAcc(hwnd, &x, &y, &h) {
    iid := Buffer(16), acc := 0
    DllCall("ole32\CLSIDFromString", "Str", "{618736E0-3C3D-11CF-810C-00AA00389B71}", "Ptr", iid)
    if DllCall("oleacc\AccessibleObjectFromWindow", "Ptr", hwnd, "UInt", 0xFFFFFFF8, "Ptr", iid, "Ptr*", &acc) || !acc
        return false
    x := y := w := h := 0
    self := Buffer(24, 0)
    NumPut("UShort", 3, self)
    try ComCall(22, acc, "Int*", &x, "Int*", &y, "Int*", &w, "Int*", &h, "Ptr", self)     ; accLocation
    ObjRelease(acc)
    return h > 0 && (x || y)
}

; Everything else that offers its text: the right edge of the letter before the caret.
ComCaretUia(&x, &y, &h) {
    if !(el := ComFocused())
        return false
    pattern := ranges := range := rects := moved := 0, ok := false
    try {
        ComCall(16, el, "Int", 10014, "Ptr*", &pattern)                  ; TextPattern
        if pattern
            ComCall(5, pattern, "Ptr*", &ranges)                          ; GetSelection
        if ranges
            ComCall(4, ranges, "Int", 0, "Ptr*", &range)                  ; GetElement
        if range {
            ComCall(14, range, "Int", 0, "Int", 0, "Int", -1, "Int*", &moved)   ; start back one letter
            ComCall(10, range, "Ptr*", &rects)                            ; GetBoundingRectangles
        }
        if rects {
            n := NumGet(rects, 24, "UInt")                                ; SAFEARRAY of doubles, 4 to a line
            if n >= 4 {
                d := NumGet(rects, 16, "Ptr") + (n - 4) * 8
                x := Round(NumGet(d, 0, "Double") + NumGet(d, 16, "Double"))
                y := Round(NumGet(d, 8, "Double")), h := Round(NumGet(d, 24, "Double"))
                ok := h > 0
            }
        }
    }
    if rects
        DllCall("oleaut32\SafeArrayDestroy", "Ptr", rects)
    for p in [range, ranges, pattern, el]
        if p
            ObjRelease(p)
    return ok
}

; --- The Auto-complete tab -------------------------------------------------------------

ComTabBuild(g) {
    g.AddCheckbox("vComEnabled x25 y47", "Suggest words as I type").OnEvent("Click", (*) => SettingsSave())
    g.AddText("x250 y48", "after")
    g.AddEdit("vComMin x283 y44 w45 Number").OnEvent("Change", (*) => SettingsSaveSoon())
    g.AddUpDown("Range2-8", 3)
    g.AddText("x336 y48", "letters. Insert the highlighted one with:")
    g.AddDropDownList("vComKey x600 y44 w165 AltSubmit", ComKeyNames).OnEvent("Change", (*) => SettingsSave())
    g.AddText("x25 y73 w740 cGray", "Ctrl+↓ and Ctrl+↑ move through the list, a click picks, Esc hides it. "
        . "After a whole word nothing is highlighted, so the key keeps its usual job.")
    g.AddCheckbox("vComCommon x25 y98", "Suggest common English words too").OnEvent("Click", (*) => SettingsSave())
    g.AddCheckbox("vComLearn x250 y98", "Learn the words I type (offered once typed twice)").OnEvent("Click", (*) => SettingsSave())
    g.AddText("x25 y122 w740 r2 cGray", "Learned words stay on this PC, in words.json. Only plain words followed by a space are learned: "
        . "never from password boxes, nor anything with digits or symbols, or that you end with Tab or Enter.")

    lv := g.AddListView("vComWordList x25 y162 w625 h238 Multi +LV0x10000", ["Learned word", "Times typed", "Last typed"])
    lv.ModifyCol(1, 330), lv.ModifyCol(2, "110 Integer"), lv.ModifyCol(3, 150)
    lv.OnNotify(-155, (ctrl, lParam) => NumGet(lParam, 3 * A_PtrSize, "UShort") = 0x2E && ComTabDelete())
    filter := g.AddEdit("vComFilter x660 y162 w105")
    SendMessage(0x1501, true, StrPtr("Filter..."), filter)
    filter.OnEvent("Change", (*) => ComFill())
    g.AddButton("x660 y194 w105", "Add...").OnEvent("Click", (*) => ComTabAdd())
    g.AddButton("x660 y224 w105", "Delete").OnEvent("Click", (*) => ComTabDelete())
    g.AddButton("x660 y274 w105", "Forget all...").OnEvent("Click", (*) => ComTabForget())
    g.AddText("vComCount x660 y308 w105 r2 cGray", "")

    g.AddText("x25 y412 w720", "Don't suggest or learn in these programs (where Tab completes by itself, password managers):")
    g.AddEdit("vComExcluded x25 y432 w600 r1 -Wrap").OnEvent("Change", (*) => SettingsSaveSoon())
    g.AddButton("x635 y431 w130", "Add a running one...").OnEvent("Click",
        (*) => RunningProgramsMenu((name) => (AppendApp(SetGui["ComExcluded"], name), SettingsSave())))
}

ComTabLoad() {
    g := SetGui
    g["ComEnabled"].Value := Setting("completeEnabled")
    g["ComMin"].Value := Setting("completeMin")
    g["ComKey"].Value := ComKeyIdx()
    g["ComCommon"].Value := Setting("completeCommon")
    g["ComLearn"].Value := Setting("completeLearn")
    g["ComExcluded"].Value := Setting("completeExcluded")
    ComFill()
}

ComTabSave(st) {
    g := SetGui
    st["completeEnabled"] := g["ComEnabled"].Value
    n := g["ComMin"].Value
    st["completeMin"] := IsInteger(n) ? Min(Max(Integer(n), 2), 8) : 3
    st["completeKey"] := ComKeys[g["ComKey"].Value]
    st["completeCommon"] := g["ComCommon"].Value
    st["completeLearn"] := g["ComLearn"].Value
    st["completeExcluded"] := Trim(g["ComExcluded"].Value)
}

; Most typed first. A column header sorts by that column.
ComFill() {
    lv := SetGui["ComWordList"]
    filter := Trim(SetGui["ComFilter"].Value)
    lv.Opt("-Redraw")
    lv.Delete()
    for key, e in ComWords {
        if filter != "" && !InStr(key, filter)
            continue
        d := e["last"]
        lv.Add(, ComText(key, e), e["n"], d != "" ? SubStr(d, 1, 4) "-" SubStr(d, 5, 2) "-" SubStr(d, 7, 2) : "")
    }
    lv.ModifyCol(2, "SortDesc")
    lv.Opt("+Redraw")
    SetGui["ComCount"].Text := Plural(ComWords.Count, "word") (filter != "" ? ",`n" lv.GetCount() " shown" : "")
}

ComTabAdd() {
    r := InputBox("A word to suggest, written as it should appear:", AppName, "w340 h130")
    if r.Result != "OK" || Trim(r.Value) = ""
        return
    if !ComAddWord(Trim(r.Value)) {
        MsgBox("A word here is letters only (with ' or - inside), up to 30 of them. Longer texts work better as "
            . "snippets.", AppName, "Icon! Owner" SetGui.Hwnd)
        return
    }
    ComSave()
    ComFill()
}

; Adds a word by hand, spelled just as given. False if it isn't a word.
ComAddWord(word) {
    word := StrReplace(word, "’", "'")
    if !RegExMatch(word, "^" ComWordRx "$") || StrLen(word) > 30
        return false
    ComNote(word, , ComMinCount)
    e := ComWords[StrLower(word)]
    e["text"] := word
    e["cap"] := word == StrLower(word) ? 0 : e["low"] + ComMinCount
    return true
}

ComTabDelete() {
    global ComDirty
    lv := SetGui["ComWordList"], row := 0, n := 0
    while row := lv.GetNext(row) {
        ComWords.Delete(StrLower(lv.GetText(row)))
        ComDirty := true, n++
    }
    if !n
        return
    ComSave()
    ComFill()
    SettingsStatus(Plural(n, "word") " deleted.")
}

ComTabForget() {
    if MsgBox("Forget all " Plural(ComWords.Count, "learned word") "? This can't be undone.", AppName,
        "YesNo Icon? Default2 Owner" SetGui.Hwnd) != "Yes"
        return
    ComForget()
    ComFill()
    SettingsStatus("Learned words forgotten.")
}

; --- Common English words -------------------------------------------------------------------

; Longer everyday words, roughly most used first, so there is something to offer
; from the start: [{key, text}], key in small letters. Words spelled differently
; in British and American English are left out; the user's own spelling is
; learned soon enough.
ComCommon() {
    static list := ""
    if list
        return list
    words := "
    (Join`s
        because people should before through between another different something important without however
        including information following together against government business problem number during example
        support question possible understand available development company service national education
        community international experience several general research provide particular although
        everything university actually sometimes probably certainly necessary situation remember interest
        therefore management continue consider themselves yourself whether beginning tomorrow
        yesterday morning afternoon evening tonight weekend Monday Tuesday Wednesday Thursday Friday Saturday
        Sunday January February September October November December August
        meeting schedule update project report document message attached attachment regards sincerely
        please thanks appreciate appreciated confirm confirmation response respond discuss discussion
        feedback questions availability opportunity opportunities application
        requirement requirements additional additionally further furthermore forward
        looking regarding concerning according accordingly previous previously currently
        recently immediately eventually finally generally especially particularly usually
        approximately completely absolutely definitely unfortunately fortunately hopefully obviously
        apparently basically essentially exactly extremely frequently increasingly significantly
        similarly specifically successfully effectively efficiently directly carefully clearly quickly
        easily simply really nearly almost already always
        account address administration advantage advertisement agreement alternative amount analysis
        announcement annual answer anybody anything anywhere appearance applicable appointment approach
        appropriate approval approve approved argument arrangement arrangements article assessment
        assignment assistance assistant associated association assume assumption attempt attend attendance
        attention attitude audience authority average awareness background balance benefit
        beneficial beneficiaries beyond budget building calendar campaign candidate capacity category
        certificate challenge challenges challenging change character children choice circumstances
        citizen classroom collaborate collaboration colleague colleagues collection combination
        comfortable comment commercial commitment committee common communicate communication communications
        comparison compare compared competition competitive complaint complete completed complex
        complicated component comprehensive computer concept concern concerned conclusion condition
        conditions conference confidence confident confidential conflict confused connection consequence
        consequences considerable consideration consistent construction consultant contact contain
        content context contract contribute contribution control convenient conversation coordinate
        coordination coordinator correct corresponding could country couple course create created creative
        critical culture cultural current customer customers database deadline decision decrease
        dedicated definition deliver delivery demonstrate department depending describe described
        description design designed desktop despite detail detailed details determine develop developed
        developer difference difficult difficulty digital direction director disappointed discover
        discovered distance distribution district division documentation documents donation download
        economic economy educational effective efficient effort electronic element employee employees
        employment encourage engagement engineering enough ensure enterprise entertainment environment
        environmental equipment establish established estimate evaluate evaluation everybody everyone
        everywhere evidence examine examination excellent exchange excited exciting executive exercise
        existing expect expected expensive expertise explain explained explanation expression extension
        external facility facilities failure familiar family feature features federal feeling figure
        financial finance finished flexible focused follow foreign format foundation framework freedom
        frequent friend friendly function functional functions fundamental funding fundraising future generate
        generation global graduate graduation greater growth guarantee guidance guidelines happened
        happening healthcare health helpful highlight historical history holiday hospital household
        hundred identify identified identity imagine immediate impact implement implementation
        implications impossible impression improve improved improvement improvements inclusion income
        increase increased independent indicate individual individuals industrial industry influence
        initial initiative initiatives innovation innovative inside instance instead institution
        institute instruction instructions instrument insurance integration intelligence intended
        interested interesting internal internet interpretation intervention interview introduce
        introduction investigate investigation investment invitation involve involved involvement
        journey keyboard knowledge language laptop leadership learning lecture legislation
        library limited literature location machine magazine mailbox maintain maintenance majority
        manager manufacturing marketing material materials maximum measure measurement measures media
        medical medicine member members membership memory mention mentioned method methodology methods
        military million minimum minister minute minutes mission mobile monitor monitoring month monthly
        motivation movement multiple natural nature negative negotiate negotiation network
        nobody normal normally nothing notice notification nowhere objective objectives obtain obvious
        occasion occasionally offering office officer official online operate operation operations
        opinion option options order organic original otherwise ourselves outcome outcomes outside
        outstanding overall overview ownership package paragraph parent parents parliament participant
        participants participate participation partner partners partnership password patient patients
        pattern payment perfect perform performance perhaps period permanent permission person personal
        personally personnel perspective phone photograph physical picture planning platform pleasure
        policies policy political politics popular population position positive possibility possibly
        potential potentially practical practice preference preparation prepare prepared presence present
        presentation presented president pressure prevent primary principle principles printed priority
        priorities private problems procedure procedures process processes processing produce product
        production products profession professional professor profile profit progress promise promote
        promotion proper properly property proposal propose proposed protect protection provided
        provider provides providing public publication publications publish published purchase purpose
        quality quantity quarter quarterly quick quite random rather reading reality reason reasonable
        reasons receive received recent recipient recommend recommendation recommendations record
        recording records recovery recruitment reduce reduced reduction reference references reflect
        reflection regard regardless region regional register registered registration regular regularly
        regulation relate related relation relationship relationships relatively release relevant
        reliable religious remain remaining reminder remote remove replace replacement representative
        represent reputation request requested require required researcher researchers reservation
        resolution resolve resource resources responsibilities responsibility responsible restaurant
        result results retirement return revenue review revised revision satisfaction satisfied saving
        scheduled scholarship school science scientific scientist screen season second secondary secretary
        section sector secure security select selected selection selling semester senior sensitive sentence
        separate separately series serious seriously services session setting settings seventeen
        shopping shortly shoulder significant similar simple simultaneously single slightly small
        social society software solution solutions somebody someone somewhere source sources special
        specialist specific specification spreadsheet stakeholder stakeholders standard standards statement
        statistics status storage strategic strategies strategy strength strengthen strong structure
        student students studies subject submission submit submitted subscription subsequent substantial
        success successful suddenly sufficient suggest suggested suggestion suggestions suitable summary
        supervisor supplier suppliers supported supporting supposed surprise surprised
        surrounding survey sustainable sustainability system systems target teacher teachers teaching
        technical technique techniques technology technologies telephone template temperature temporary
        terrible theory thinking thirteen thought thoughts thousand throughout
        timeline towards traditional traffic training transaction transfer transition
        translation transport transportation travel treatment trouble turned typical typically ultimately
        understanding understood unexpected unique united unknown unless unlikely until upcoming updated
        updates upload urgent useful username vacation valuable value variety various vehicle version
        village visible vision visitor volunteer volunteers vulnerable wanted warning weather website
        wedding weekly welcome welfare whatever whenever wherever window windows wonderful wondering
        working workplace workshop workshops worried writing written wrong
        wouldn't couldn't shouldn't haven't doesn't didn't they're you're we've
    )"
    list := [], seen := Map()
    for w in StrSplit(words, " ") {
        if w = "" || seen.Has(w)
            continue
        seen[w] := true
        list.Push({key: StrLower(w), text: w})
    }
    return list
}

; Words that begin some of those above. Too short to be worth offering, they
; only tell ComIsWord that a word may be finished.
ComWhole() => "
    (Join`s
    able absolute accord act actual add addition admin advert after again age ago agree all allow alter analyse
    announce any app apparent appear apply appoint arrange art ask assess assign assist associate attach audit
    author avail aware back ball bar base basic bed began begin being bell beneficial best bet beyond board book
    both bring broad build bus busy but buy call came camp can cap car card care careful carry case cat certain
    chair chance chart chat check child circle city class clean clear click close code cold collaborate collect
    come comfort commit communicate community compete complain comprehend comprise concern conclude confer
    confirm confuse connect consequent consider consist construct consult contribute convene converse cook copy
    correspond cost count cover create credit cross cut data date day dead deal dear decide decree deep define
    definite demo depart depend desk detail determine did die differ dig direct disappoint discuss distant
    distribute divide does don donate done door down draft draw drive drop due each earn ease east easy edit
    educate effect end engage engine enter entertain equip even event ever every exact exam example excel except
    excite exercise exist expand expect expert explain export express extend extent extra extreme eye face fact
    fail fall familiar far fast fax feel few field file fill film final find fine fire firm first fit five flex
    fly focus for force form fort fortunate forty foster found four frame free fresh from front full fun fund
    further gain game gave get gift girl give glad goal god going gold good got govern graph great green group
    grow guarantee guest guide had half hand happen happy hard has have head heal hear heart held hell help her
    here herself high him hip his hit hold home hope host hot hour house how idea ill image imply import improve
    include increasing indeed industry inform initially innovate instruct instrumental insure integrate
    intelligent intend inter intern interpret intervene into invest investigate invite issue item its itself job
    join judge jump just keep key kid kind king know lack land large last late later lead learn leave left legal
    less let letter level life light like limit line link list lit live load local log long look lose loss lot
    love low mail main major make man manage manufacture many map march mark market mass master mat match mate
    matter may maybe mean meant meet men met might mile mill mind mini miss model modern mom money monitor mood
    more most mother motivate mouth move much multi must name nation nature near neat need net never new news
    next nice night nine none nor norm north not note notify now number object occasional odd off offer often
    oil old once one only onto open operate opt optional organ origin other our out outcome outline output
    outstand over own pack page paid pain pair paper park part particular party pass past path pay peace pen per
    perform perhaps permit phone photo phrase pick piece place plan plant plat play please plus point polite
    poor pop port pose post power prefer press pretty price prince print prior proceed program protect prove
    provide pull pure purpose push put quality quarter question quiet quit quote race rain raise ran range rate
    rather reach react read ready real reason recall recommend recover recruit red refer refuse register regret
    regulate reign relate relative relax relevance rely remain remark remember remind rent repair repeat reply
    represent research reserve resolution respect respond rest restore restrict retain retire reveal rich ride
    right ring rise risk road role room round row rule run safe sail sale same sand sat satisfy save saw say
    scale scar scene schedule scholar score search seat secret see seek seem seen self sell send sense sent
    serial serve service set settle seven shall shape share sharp she sheet ship shop short shot should show
    shut sick side sign signal signify silent similar since sing sir sister sit site six size skill sleep slight
    slow smart smile smooth soft sold solution solve some son song soon sort sound sour south space speak
    special specify speech speed spend spoke sport spot spread spring staff stage stake stand star start state
    station stay step still stock stone stop store story strange strategic street stress strict strike string
    study stuff style submit success such sudden suffer sugar suit sum sun super supervise supply support
    suppose sure surf surprise surround sustain swim switch tab table take talk tall tape task taste tax tea
    teach team tear tell ten tend term test text than thank that the them theme then theo there these they thin
    thing think third this those though three threw throw thus tick tie till time tip tired title today together
    told tone too took tool top total touch tour toward town track trade tradition trail train translate
    transport trap travel treat tree trial trip true trust truth try turn twelve twenty twice two type ultimate
    under understand unfortunate unit universe unlike upon urge use used user usual valid value van vary vast
    verse very via view villa visa visit voice volume vote wait walk wall want war warm warn was wash watch
    water way weak wear web wed week weigh well went were west wet what wheel when whence where whether which
    while white who whole whom whose why wide wife wild will win wind wine winter wise wish with within woman
    women won wonder wood word wore work worker world worry worse worst worth would write writer yard year
    yellow yes yet you young your yours youth zone
    )"
