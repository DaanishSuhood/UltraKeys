; ============================================================================
;  Macros: recording and playing back
; ============================================================================
; A macro is a list of steps that can be read and edited, not a log of raw key
; events. Cfg["macros"] holds them: [{steps, repeat, speed, hotkey, ...item}].
;   repeat   times to play it, 0: until Esc is pressed
;   speed    recorded waits are divided by this, 0: no waits
; Each step is a Map with "do" and, by kind (see MacStepDefaults):
;   text     text, vars               typed as written; vars: {date} and so on work
;   keys     keys, times              AutoHotkey Send syntax
;   click    button, count, x, y, rel, mods
;   drag     button, x, y, x2, y2, rel, mods
;   scroll   dir, times, x, y, rel, mods
;   move     x, y, rel
;   wait     ms
;   window   exe, title, cls, strict, size, wait     go to a window, or wait for it
;   run      value                    like the Run action
;   ask      text                     stop until the user says to go on
; rel "window" counts x and y from the active window's corner, "screen" from the
; main screen's. mods are held during a click: ^ ! + #.
;
; Passwords are never recorded. A run of typing in which any letter went to a
; password box becomes an "ask" step, and what was typed is dropped (MacChar).
; So is typing where Windows can't tell what kind of box it is.

MacStepNames := Map("text", "Type", "keys", "Press", "click", "Click", "drag", "Drag", "scroll", "Scroll",
    "move", "Move the mouse", "wait", "Wait", "window", "Go to window", "run", "Run", "ask", "Wait for me")
MacStepOrder := ["text", "keys", "click", "drag", "scroll", "move", "wait", "window", "run", "ask"]
MacButtons := ["Left", "Right", "Middle", "X1", "X2"]
MacDirs := ["Up", "Down", "Left", "Right"]
MacMods := [["^", "Ctrl"], ["!", "Alt"], ["+", "Shift"], ["#", "LWin"]]
; Pauses shorter than this aren't recorded: they are only how fast someone works.
MacGapMin := 500
MacAskText := "Type your password"

; The recording and the playback in progress, "" for none.
MacRec := "", MacPlaying := ""
MacBar := ""

MacStepDefaults(kind) {
    switch kind {
        case "text": return Map("text", "", "vars", 0)
        case "keys": return Map("keys", "", "times", 1)
        case "click": return Map("button", "Left", "count", 1, "x", 0, "y", 0, "rel", "window", "mods", "")
        case "drag": return Map("button", "Left", "x", 0, "y", 0, "x2", 0, "y2", 0, "rel", "window", "mods", "")
        case "scroll": return Map("dir", "Down", "times", 1, "x", 0, "y", 0, "rel", "window", "mods", "")
        case "move": return Map("x", 0, "y", 0, "rel", "window")
        case "wait": return Map("ms", 1000)
        case "window": return Map("exe", "", "title", "", "cls", "", "strict", 0, "size", "", "wait", 10)
        case "run": return Map("value", "")
        case "ask": return Map("text", MacAskText)
    }
    return ""
}

MacStep(kind, pairs*) {
    step := MacStepDefaults(kind)
    step["do"] := kind
    loop pairs.Length // 2
        step[pairs[A_Index * 2 - 1]] := pairs[A_Index * 2]
    return step
}

; Steps from a file: unknown kinds go, missing or misshapen values get defaults.
MacStepsNormalize(list) {
    out := []
    if !(list is Array)
        return out
    for step in list {
        if !(step is Map) || step.Get("do", "") is Object || !(defs := MacStepDefaults(step.Get("do", "")))
            continue
        for k, v in defs {
            have := step.Get(k, v)
            if have is Object || (v is Integer && !IsInteger(have))
                have := v
            step[k] := v is Integer ? Integer(have) : String(have)
        }
        for k in ["times", "count"]
            if step.Has(k)
                step[k] := Min(Max(step[k], 1), 999)
        if step.Has("ms")
            step["ms"] := Min(Max(step["ms"], 0), 3600000)
        if step.Has("rel") && step["rel"] != "screen"
            step["rel"] := "window"
        if step.Has("button")
            step["button"] := MacButtons[IndexOf(MacButtons, step["button"], 1)]
        if step.Has("dir")
            step["dir"] := MacDirs[IndexOf(MacDirs, step["dir"], 2)]
        out.Push(step)
    }
    return out
}

MacNormalize(m) {
    m["type"] := "macro", m["value"] := ""
    m["steps"] := MacStepsNormalize(m["steps"])
    m["repeat"] := IsInteger(m["repeat"]) ? Min(Max(Integer(m["repeat"]), 0), 9999) : 1
    m["speed"] := IsInteger(m["speed"]) ? Min(Max(Integer(m["speed"]), 0), 10) : 1
}

MacById(id) {
    for m in Cfg["macros"]
        if m["id"] = id
            return m
    return ""
}

; --- What a step says in lists ------------------------------------------------------

; [what, details]
MacStepText(s) {
    what := MacStepNames[s["do"]], d := ""
    switch s["do"] {
        case "text": d := Preview(s["text"], 150)
        case "keys": d := MacKeysText(s["keys"]) (s["times"] > 1 ? "  × " s["times"] : "")
        case "click":
            what := MacModsText(s["mods"]) . (["Click", "Double-click", "Triple-click"][Min(s["count"], 3)])
            d := (s["button"] = "Left" ? "" : StrLower(s["button"]) " button, ") "at " MacAt(s, "x", "y") MacRelText(s)
        case "drag":
            what := MacModsText(s["mods"]) what
            d := (s["button"] = "Left" ? "" : StrLower(s["button"]) " button, ") "from " MacAt(s, "x", "y") " to "
                . MacAt(s, "x2", "y2") MacRelText(s)
        case "scroll":
            what := MacModsText(s["mods"]) what " " StrLower(s["dir"])
            d := s["times"] (s["times"] = 1 ? " notch" : " notches") ", at " MacAt(s, "x", "y") MacRelText(s)
        case "move": d := "to " MacAt(s, "x", "y") MacRelText(s)
        case "wait": d := MacSeconds(s["ms"])
        case "window":
            d := s["title"] = "" ? "any window" : "'" Preview(s["title"], 80) "'"
            if s["exe"] != ""
                d .= " of " s["exe"]
        case "run": d := s["value"]
        case "ask": d := Preview(s["text"], 120)
    }
    return [what, d]
}

MacAt(s, kx, ky) => s[kx] ", " s[ky]
MacRelText(s) => s["rel"] = "screen" ? " on the screen" : ""
MacSeconds(ms) => RTrim(RTrim(Format("{:.2f}", ms / 1000), "0"), ".") " s"

MacModsText(mods) {
    out := ""
    for m in MacMods
        if InStr(mods, m[1])
            out .= StrReplace(m[2], "LWin", "Win") "+"
    return out
}

; "^{Left}" -> "Ctrl+Left"; anything but a single key press is shown as it is.
MacKeysText(keys) {
    if RegExMatch(keys, "^([\^!+#]*)(?:\{([^{} ]+|\{|\})\}|([^{}]))$", &m)
        return MacModsText(m[1]) (m[2] != "" ? m[2] : StrUpper(m[3]))
    return keys
}

MacStepsLabel(m) => Plural(m["steps"].Length, "step") (m["repeat"] = 1 ? "" : m["repeat"] ? ", " m["repeat"] " times" : ", until Esc")

; --- Recording ----------------------------------------------------------------------
; An InputHook brings the keys, hotkeys that let everything through (~) the mouse.
; The rest of UltraKeys is paused meanwhile, so a macro holds what was really
; typed: playing it back doesn't set off abbreviations either.

MacMouseKeys := ["LButton", "RButton", "MButton", "XButton1", "XButton2"]
MacWheelKeys := ["WheelUp", "WheelDown", "WheelLeft", "WheelRight"]

; onDone(steps) gets the recording; steps is empty if nothing was recorded.
MacRecStart(onDone) {
    global MacRec
    if MacRec || MacPlaying
        return false
    MacRec := MacRecNew(onDone)
    Suspend(true)
    ComReset(), CalcReset()
    MacMouseOn(true)
    for k in ["LCtrl", "RCtrl", "LAlt", "RAlt", "LShift", "RShift", "LWin", "RWin"]
        if GetKeyState(k, "P")
            MacRec.mods[k] := true
    ih := InputHook("V I1 L0")
    ih.KeyOpt("{All}", "N")
    ih.OnChar := (h, ch) => MacChar(ch)
    ih.OnKeyDown := (h, vk, sc) => MacKeyDown(GetKeyName(Format("vk{:x}sc{:x}", vk, sc)), vk)
    ih.OnKeyUp := (h, vk, sc) => MacKeyUp(GetKeyName(Format("vk{:x}sc{:x}", vk, sc)))
    ih.Start()
    MacRec.hook := ih
    ; See ComWake: browsers need to be asked once before they know their password boxes.
    SetTimer(ComSecret, -1)
    MacBarShow("Recording - 0 steps", "Stop", (*) => MacRecStop())
    RefreshTray()
    return true
}

; run: the typing in progress, {step, secret}. down: pressed buttons and their
; steps. tap: a Win or Alt key pressed on its own so far. at: the last event.
MacRecNew(onDone := "") => {steps: [], at: 0, win: 0, run: "", down: Map(), clickAt: 0, wheel: 0,
    mods: Map(), tap: "", paused: A_IsSuspended, onDone: onDone, hook: ""}

; byTray: stopped from the tray menu, so the clicks on the taskbar that led
; there aren't part of the macro.
MacRecStop(byTray := false) {
    global MacRec
    if !(r := MacRec)
        return
    MacRec := ""
    if r.hook
        r.hook.Stop()
    MacMouseOn(false)
    MacBarHide()
    Suspend(r.paused)
    RefreshTray()
    if byTray
        while r.steps.Length && (s := r.steps[r.steps.Length]) && (s["do"] = "wait" || (s["do"] = "click" && s["rel"] = "screen"))
            r.steps.Pop()
    steps := MacTidy(r.steps)
    if r.onDone
        r.onDone.Call(steps)
}

MacRecording(*) => MacRec != ""

MacMouseOn(on) {
    static made := false
    if !made && !on
        return
    HotIf(MacRecording)
    state := on ? "On S" : "Off"
    for k in MacMouseKeys {
        Hotkey("~*" k, MacMouseDown, state)
        Hotkey("~*" k " Up", MacMouseUp, state)
    }
    for k in MacWheelKeys
        Hotkey("~*" k, MacWheel, state)
    HotIf()
    made := true
}

; Adds a step that happened in win (0: no window to go back to, such as the
; taskbar). A pause before it and a change of window become steps of their own.
MacAdd(step, win) {
    r := MacRec, now := A_TickCount
    if r.steps.Length && now - r.at >= MacGapMin
        r.steps.Push(MacStep("wait", "ms", Round(now - r.at, -2)))
    if win && win != r.win {
        r.steps.Push(MacWindowStep(win))
        SetTimer(ComSecret, -1)
    }
    r.win := win, r.at := now, r.run := ""
    r.steps.Push(step)
    MacBarText("Recording - " Plural(r.steps.Length, "step"))
    return step
}

MacLast() => MacRec.steps.Length ? MacRec.steps[MacRec.steps.Length] : Map("do", "")

; What kind of window this is: "own" or "out" (a program on the General tab's
; list) aren't recorded, "shell" is the desktop and the taskbar.
MacKind(hwnd) {
    if !hwnd
        return "shell"
    try {
        if WinGetPID(hwnd) = ProcessExist()
            return "own"
        if WinGetClass(hwnd) ~= "^(Progman|WorkerW|Shell_TrayWnd|Shell_SecondaryTrayWnd)$"
            return "shell"
    } catch {
        return "shell"
    }
    return AppMatch(ExcludedExes, hwnd) ? "out" : "win"
}

; The window keys go to: {skip, win}.
MacKeyWindow() {
    hwnd := WinExist("A"), kind := MacKind(hwnd)
    return {skip: kind = "own" || kind = "out", win: kind = "win" ? hwnd : 0}
}

MacWindowStep(hwnd) {
    exe := title := cls := size := ""
    try exe := WinGetProcessName(hwnd)
    try title := WinGetTitle(hwnd)
    try cls := WinGetClass(hwnd)
    try if WinGetStyle(hwnd) & 0x40000 {        ; WS_THICKFRAME: can be resized
        WinGetPos(, , &w, &h, hwnd)
        size := WinGetMinMax(hwnd) = 1 ? "max" : w "x" h
    }
    ; Titles change with the document or the page, so another window of the same
    ; kind will do. Not for dialogs and folders: "Save As" isn't "Delete File".
    return MacStep("window", "exe", exe, "title", title, "cls", cls, "size", size,
        "strict", title != "" && cls ~= "^(#32770|CabinetWClass)$" ? 1 : 0)
}

MacChar(ch) {
    if !(r := MacRec) || Ord(ch) < 32 || Ord(ch) = 127
        return
    w := MacKeyWindow()
    r.tap := ""
    if w.skip
        return
    run := r.run
    if !run || w.win != r.win || MacLast() != run.step {
        step := MacAdd(MacStep("text"), w.win)
        r.run := run := {step: step, secret: false}
    }
    r.at := A_TickCount
    if run.secret
        return
    ; The whole run counts as secret if any letter was: the page can move on
    ; before the last one is asked about, and a browser's first answer can be wrong.
    if ComSecret() {
        run.secret := true
        run.step.Clear()
        for k, v in MacStep("ask")
            run.step[k] := v
        return
    }
    run.step["text"] .= ch
}

MacKeyDown(name, vk := 0) {
    if !(r := MacRec) || name = ""
        return
    if name ~= "^[LR](Ctrl|Alt|Shift|Win)$" || name ~= "^(Control|LControl|RControl|Alt|Shift|Ctrl)$" {
        name := StrReplace(name, "Control", "Ctrl")
        if !r.mods.Has(name)
            r.tap := r.mods.Count ? "" : name
        r.mods[name] := true
        return
    }
    r.tap := ""
    if name ~= "^(CapsLock|NumLock|ScrollLock)$"
        return
    mods := MacHeld()
    ; What types a character arrives through MacChar.
    if !RegExMatch(mods, "[\^!#]") {
        if StrLen(name) = 1 || name = "Space" || name ~= "^Numpad(\d|Dot|Div|Mult|Add|Sub)$"
            return
    } else if InStr(mods, "^") && InStr(mods, "!") && MacAltGr(vk, InStr(mods, "+")) {
        return
    }
    ; The window step that follows says where Alt+Tab led. Win+L can't be sent.
    if (name = "Tab" && InStr(mods, "!")) || (mods = "#" && name = "l")
        return
    MacKey(mods, name)
}

MacKeyUp(name) {
    if !(r := MacRec)
        return
    name := StrReplace(name, "Control", "Ctrl")
    if !r.mods.Has(name)
        return
    r.mods.Delete(name)
    ; Win or Alt on its own opens the Start menu or the menu bar.
    if r.tap = name && name ~= "(Win|Alt)$"
        MacKey("", name)
    r.tap := ""
}

; The modifiers held, as "^!+#".
MacHeld() {
    out := ""
    for m in MacMods
        for k in MacRec.mods
            if InStr(k, StrReplace(m[2], "LWin", "Win")) {
                out .= m[1]
                break
            }
    return out
}

MacKey(mods, name) {
    r := MacRec, w := MacKeyWindow()
    if w.skip
        return
    if name = "Backspace" && mods = "" && r.run && w.win = r.win && MacLast() == r.run.step {
        if r.run.secret
            return
        if r.run.step["text"] != "" {
            r.run.step["text"] := SubStr(r.run.step["text"], 1, -1)
            r.at := A_TickCount
            return
        }
    }
    keys := mods MacKeyToken(name)
    last := MacLast()
    if last["do"] = "keys" && last["keys"] == keys && w.win = r.win && A_TickCount - r.at < MacGapMin {
        last["times"] += 1
        r.at := A_TickCount
        return
    }
    MacAdd(MacStep("keys", "keys", keys), w.win)
    ; These lead somewhere else, so the next step says which window it is about.
    if InStr(mods, "#") || name ~= "Win$"
        r.win := 0
}

; A key name in Send syntax.
MacKeyToken(name) {
    if StrLen(name) = 1 && !InStr("^+!#{}", name)
        return StrLower(name)
    return "{" name "}"
}

; Whether a key types a character with AltGr (Ctrl+Alt) on the active window's
; keyboard layout.
MacAltGr(vk, shift) {
    static layouts := Map()
    thread := DllCall("GetWindowThreadProcessId", "Ptr", WinExist("A"), "Ptr", 0, "UInt")
    hkl := DllCall("GetKeyboardLayout", "UInt", thread, "Ptr")
    if !layouts.Has(hkl) {
        found := Map()
        loop 0x2100 - 0x20 {
            code := DllCall("VkKeyScanExW", "UShort", A_Index + 0x20, "Ptr", hkl, "Short")
            if code != -1 && (code >> 8 & 6) = 6
                found[code & 0x7FF] := true
        }
        layouts[hkl] := found
    }
    return layouts[hkl].Has(vk | (shift ? 0x700 : 0x600))
}

; Where the mouse is: {skip, win, rel, ox, oy}. Its position counts from the
; window's corner, so the macro still works when the window has moved.
MacSpot(x, y) {
    hwnd := MacWindowAt(x, y), kind := MacKind(hwnd), active := WinExist("A")
    if kind = "own" || kind = "out"
        return {skip: true}
    win := 0
    if kind = "win" {
        if hwnd = active {
            win := hwnd
        } else try {
            style := WinGetStyle(hwnd), ex := WinGetExStyle(hwnd)
            ; A window of its own, with a title bar or a sizing frame, is gone to
            ; first. Menus and drop-down lists aren't: that would close them.
            ; They count from the window they belong to.
            if style & 0xC40000 && !(ex & 0x08000080) && WinGetClass(hwnd) != "#32768"
                win := hwnd
            else if MacKind(active) = "win" && WinGetPID(hwnd) = WinGetPID(active)
                win := active
        }
    }
    if win {
        try WinGetPos(&ox, &oy, , , win)
        catch
            win := 0
    }
    return {skip: false, win: win, rel: win ? "window" : "screen", ox: win ? ox : 0, oy: win ? oy : 0}
}

; The top-level window at a point of the screen.
MacWindowAt(x, y) {
    hwnd := DllCall("WindowFromPoint", "Int64", (x & 0xFFFFFFFF) | (y << 32), "Ptr")
    return hwnd ? DllCall("GetAncestor", "Ptr", hwnd, "UInt", 2, "Ptr") : 0
}

MacMouseAt(&x, &y) {
    CoordMode("Mouse", "Screen")
    MouseGetPos(&x, &y)
}

MacButtonOf(hk) {
    RegExMatch(hk, "(LButton|RButton|MButton|XButton1|XButton2)", &m)
    return MacButtons[IndexOf(MacMouseKeys, m[1], 1)]
}

MacMouseDown(hk) {
    MacMouseAt(&x, &y)
    MacPress(MacButtonOf(hk), x, y)
}

MacMouseUp(hk) {
    MacMouseAt(&x, &y)
    MacRelease(MacButtonOf(hk), x, y)
}

MacWheel(hk) {
    turned := A_EventInfo
    MacMouseAt(&x, &y)
    RegExMatch(hk, "Wheel(\w+)", &m)
    MacScroll(m[1], turned / 120, x, y)
}

MacPress(button, x, y) {
    if !(r := MacRec)
        return
    r.tap := ""
    at := MacSpot(x, y)
    if at.skip
        return
    mods := MacHeld(), last := MacLast(), px := x - at.ox, py := y - at.oy
    again := last["do"] = "click" && last["button"] = button && last["mods"] = mods && last["count"] < 3
        && at.win = r.win && Abs(last["x"] - px) <= 4 && Abs(last["y"] - py) <= 4
        && A_TickCount - r.clickAt <= DllCall("GetDoubleClickTime")
    if again {
        last["count"] += 1
        r.at := A_TickCount
        step := last
    } else {
        step := MacAdd(MacStep("click", "button", button, "x", px, "y", py, "rel", at.rel, "mods", mods), at.win)
    }
    r.clickAt := A_TickCount
    r.down[button] := {step: step, x: x, y: y, at: at}
}

MacRelease(button, x, y) {
    if !(r := MacRec) || !r.down.Has(button)
        return
    d := r.down[button]
    r.down.Delete(button)
    r.at := A_TickCount
    if d.step["count"] > 1 || (Abs(x - d.x) <= 8 && Abs(y - d.y) <= 8)
        return
    ; It moved while held, so it was a drag. Both ends count from where the
    ; window was at the start: dragging a title bar takes the window along.
    d.step["do"] := "drag"
    d.step.Delete("count")
    d.step["x2"] := x - d.at.ox, d.step["y2"] := y - d.at.oy
}

; notches can be a fraction: touchpads scroll in many small parts.
MacScroll(dir, notches, x, y) {
    if !(r := MacRec)
        return
    r.tap := ""
    at := MacSpot(x, y)
    if at.skip
        return
    mods := MacHeld(), last := MacLast()
    if last["do"] = "scroll" && last["dir"] = dir && last["mods"] = mods && at.win = r.win && A_TickCount - r.at < 1000 {
        r.wheel += notches
        r.at := A_TickCount
    } else {
        r.wheel := notches
        last := MacAdd(MacStep("scroll", "dir", dir, "x", x - at.ox, "y", y - at.oy, "rel", at.rel, "mods", mods), at.win)
    }
    last["times"] := Max(1, Round(r.wheel))
}

; Clears up a recording: typing that was all taken back, windows nothing
; happened in, sizes nobody needs.
MacTidy(steps) {
    out := []
    for s in steps {
        if s["do"] = "text" && s["text"] = ""
            continue
        if s["do"] = "wait" && out.Length && out[out.Length]["do"] = "wait" {
            out[out.Length]["ms"] += s["ms"]
            continue
        }
        ; A window that was only passed through.
        if s["do"] = "window" && out.Length && out[out.Length]["do"] = "window"
            out.Pop()
        out.Push(s)
    }
    while out.Length && (out[out.Length]["do"] = "wait" || out[out.Length]["do"] = "window")
        out.Pop()
    ; Only the mouse cares how big a window is.
    for i, s in out
        if s["do"] = "window" && !MacMouseIn(out, i)
            s["size"] := ""
    ; Without the mouse, a macro starts in whatever window is active, so that
    ; "select the line and make it bold" works everywhere.
    if out.Length && out[1]["do"] = "window" && !MacMouseIn(out, 1)
        out.RemoveAt(1)
    return out
}

; Whether the mouse is used in the window that step i goes to.
MacMouseIn(steps, i) {
    loop steps.Length - i {
        s := steps[i + A_Index]
        if s["do"] = "window"
            return false
        if s.Get("rel", "") = "window"
            return true
    }
    return false
}

; The record hotkey and the tray menu: starts a recording or ends it.
MacToggle(byTray := false) {
    if MacRec
        return MacRecStop(byTray)
    if MacPlaying
        return Notify("A macro is playing. Esc stops it.")
    ; A dialog of the settings window is open (it disables the window).
    if SetGui && !DllCall("IsWindowEnabled", "Ptr", SetGui.Hwnd)
        return Notify("Close the window that is open in UltraKeys' settings first.", 3000)
    MacRecStart(MacRecorded)
}

; A new recording goes into the editor, to be named and saved.
MacRecorded(steps) {
    if !steps.Length
        return Notify("Nothing was recorded.")
    ShowSettings("Macros")
    MacEditor(0, steps)
}

; The record hotkey also works while a recording has UltraKeys paused, but not
; when the user paused it.
MacKeyAllowed(*) => MacRec != "" || (!A_IsSuspended && BindingAllowed())

; --- Playing back ---------------------------------------------------------------------
; Keys typed into the wrong window can do damage, so each step checks first: the
; window it is about has to be in front, and the spot to click must belong to it.
; If not, the macro stops and says at which step.

; onEnd() is called when it is over. Playing the same or another macro while one
; plays stops it.
MacPlay(m, onEnd := "") {
    global MacPlaying
    if MacRec
        return Notify("Stop the recording first.")
    if MacPlaying {
        MacPlaying.stop := true
        return
    }
    ; A copy, so that editing the macro meanwhile doesn't matter.
    p := {name: m["name"], steps: JsonLoad(JsonDump(m["steps"])), repeat: m["repeat"], speed: m["speed"],
        id: m["id"], stop: false, go: false, step: 0, win: 0, exe: "", onEnd: onEnd}
    MacPlaying := p
    ; In a thread of its own, so that the hotkey that started it can also stop it.
    SetTimer(() => MacRun(p), -1)
}

MacRun(p) {
    global MacPlaying
    ComReset(), CalcReset()
    MacEscOn(true)
    SetTimer(MacPlayBar, -700)
    SendMode("Input"), CoordMode("Mouse", "Screen"), SetDefaultMouseSpeed(0)
    err := "", typed := 0
    try {
        MacLetGo(p)
        loop {
            for i, step in p.steps {
                if p.stop
                    break 2
                p.step := i
                MacDo(step, p)
                if step["do"] = "text"
                    typed += StrLen(step["text"])
                MacWait(step["do"] = "click" || step["do"] = "drag" ? 60 : 20, p)
            }
            if p.repeat && A_Index >= p.repeat
                break
            MacWait(50, p)
        }
    } catch as e {
        err := e.Message
    }
    MacKeysUp()
    MacEscOn(false)
    SetTimer(MacPlayBar, 0)
    MacBarHide()
    MacPlaying := ""
    ; The calculator and the hotstrings mustn't go by what came before it.
    ComReset(), CalcReset()
    Hotstring("Reset")
    if m := MacById(p.id)
        StatsItem(m, typed)
    if p.onEnd
        p.onEnd.Call()
    if err != ""
        Notify("'" p.name "' stopped at step " p.step " of " p.steps.Length ": " err, 6000)
    else if p.stop
        Notify("'" p.name "' stopped.")
}

MacPlayBar() {
    if MacPlaying && !MacBar
        MacBarShow("Playing '" Preview(MacPlaying.name, 40) "' - Esc stops it")
}

MacIsPlaying(*) => MacPlaying != ""

; Esc as pressed by the user; the macro's own {Esc} doesn't trigger a hotkey.
MacEscOn(on) {
    HotIf(MacIsPlaying)
    Hotkey("$*Escape", MacEsc, on ? "On S" : "Off")
    HotIf()
}

MacEsc(*) {
    if MacPlaying
        MacPlaying.stop := true
}

; Waits in short bits, so that Esc works at once. True when the macro was stopped.
MacWait(ms, p) {
    end := A_TickCount + ms
    while !p.stop && (left := end - A_TickCount) > 0
        Sleep(Min(left, 40))
    return p.stop
}

; The hotkey that started it may still be held, and Ctrl would turn its clicks
; into Ctrl+clicks.
MacLetGo(p) {
    start := A_TickCount
    while !p.stop && (GetKeyState("Ctrl", "P") || GetKeyState("Alt", "P") || GetKeyState("Shift", "P")
        || GetKeyState("LWin", "P") || GetKeyState("RWin", "P")) {
        if A_TickCount - start > 5000
            throw Error("Ctrl, Alt, Shift or Win was held down")
        Sleep(20)
    }
}

; Nothing stays pressed after a macro, whatever its steps were.
MacKeysUp() {
    for k in ["LCtrl", "RCtrl", "LAlt", "RAlt", "LShift", "RShift", "LWin", "RWin"]
        if GetKeyState(k) && !GetKeyState(k, "P")
            Send("{Blind}{" k " up}")
}

MacDo(s, p) {
    switch s["do"] {
        case "text":
            if MacReady(p)
                SendText(NormalizeNewlines(s["vars"] ? ExpandVars(s["text"]) : s["text"]))
        case "keys":
            loop s["times"] {
                if !MacReady(p)
                    return
                Send(s["keys"])
                Sleep(15)
            }
            ; The Start menu, the Run box and so on: what is in front now isn't known.
            if InStr(s["keys"], "#") || InStr(s["keys"], "Win")
                p.win := 0
        case "click":
            if at := MacTarget(s, p)
                MacWithMods(s["mods"], () => (MouseMove(at.x, at.y), Sleep(20), Click(at.x, at.y, s["button"], s["count"])))
            if s["rel"] = "screen"
                p.win := 0
        case "drag":
            if at := MacTarget(s, p)
                MacWithMods(s["mods"], () => MacDrag(at.x, at.y, at.x + s["x2"] - s["x"], at.y + s["y2"] - s["y"], s["button"], p))
        case "scroll":
            if at := MacTarget(s, p)
                MacWithMods(s["mods"], () => (MouseMove(at.x, at.y), Sleep(20), Click("Wheel" s["dir"], s["times"])))
        case "move":
            if at := MacTarget(s, p, false)
                MouseMove(at.x, at.y)
        case "wait":
            if p.speed
                MacWait(s["ms"] // p.speed, p)
        case "window": MacGoTo(s, p)
        case "run":
            RunTarget(s["value"])
            p.win := 0
        case "ask": MacAsk(s["text"], p)
    }
}

MacWithMods(mods, fn) {
    down := up := ""
    for m in MacMods
        if InStr(mods, m[1])
            down .= "{" m[2] " down}", up .= "{" m[2] " up}"
    if down = ""
        return fn()
    Send(down)
    try fn()
    finally Send(up)
}

; In small moves: many programs take one jump for a click.
MacDrag(x, y, x2, y2, button, p) {
    MouseMove(x, y)
    Sleep(30)
    Click(button, "Down")
    try {
        Sleep(60)
        loop 12 {
            if p.stop
                break
            MouseMove(x + (x2 - x) * A_Index // 12, y + (y2 - y) * A_Index // 12)
            Sleep(12)
        }
        Sleep(60)
    } finally {
        Click(button, "Up")
    }
}

MacExe(hwnd) {
    try return StrLower(WinGetProcessName(hwnd))
    return ""
}

; True when the window the macro last went to, or another one of its program, is
; in front. Waits a moment for it. False: the macro was stopped.
MacReady(p) {
    loop 20 {
        if p.stop
            return false
        a := WinExist("A")
        if !p.win || a = p.win || (a && p.exe != "" && MacExe(a) = p.exe)
            return true
        MacWait(50, p)
    }
    throw Error("another window came in front")
}

; Where on the screen a mouse step goes: {x, y}, or "" when the macro was stopped.
MacTarget(s, p, check := true) {
    x := s["x"], y := s["y"]
    if s["rel"] = "screen"
        return p.stop ? "" : {x: x, y: y}
    ; The very window, not just its program: positions count from its corner.
    hwnd := p.win ? p.win : WinExist("A")
    if MacKind(hwnd) != "win"
        throw Error("there is no window to click in")
    loop 20 {
        if p.stop
            return ""
        if WinExist("A") = hwnd
            break
        if A_Index = 20
            throw Error("another window came in front")
        if A_Index = 4
            try WinActivate(hwnd)
        MacWait(50, p)
    }
    WinGetPos(&wx, &wy, , , hwnd)
    x += wx, y += wy
    ; Whatever is at that spot has to belong to the same program.
    loop (check ? 20 : 0) {
        if p.stop
            return ""
        if MacExe(MacWindowAt(x, y)) = MacExe(hwnd)
            break
        if A_Index = 20
            throw Error("the spot to click isn't in the window, or something covers it")
        MacWait(50, p)
    }
    return {x: x, y: y}
}

; Goes to a window that is open, or waits for it to open.
MacGoTo(s, p) {
    start := A_TickCount
    loop {
        ; The exact title first; one like it after a second.
        hwnd := MacFind(s, A_TickCount - start >= 1000)
        if hwnd {
            if WinExist("A") != hwnd
                try WinActivate(hwnd)
            loop 10 {
                if WinExist("A") = hwnd
                    break
                if MacWait(50, p)
                    return
            }
            if WinExist("A") = hwnd {
                p.win := hwnd, p.exe := MacExe(hwnd)
                MacResize(hwnd, s["size"])
                return
            }
        }
        if A_TickCount - start > s["wait"] * 1000
            throw Error((hwnd ? "could not go to the window " : "could not find the window ") MacStepText(s)[2])
        if MacWait(100, p)
            return
    }
}

; The best open window for a window step, 0 for none; the active one wins a tie.
MacFind(s, loose) {
    like := 0
    active := WinExist("A")
    list := active ? [active] : []
    for hwnd in WinGetList()
        list.Push(hwnd)
    for hwnd in list {
        try {
            if WinGetPID(hwnd) = ProcessExist() || MacCloaked(hwnd)
                continue
            if s["exe"] != "" && MacExe(hwnd) != StrLower(s["exe"])
                continue
            title := WinGetTitle(hwnd)
            if title == s["title"] || (s["title"] = "" && (title != "" || hwnd = active))
                return hwnd
            if loose && !s["strict"] && !like && title != "" && (InStr(title, s["title"])
                || (s["exe"] != "" && (s["cls"] = "" || WinGetClass(hwnd) = s["cls"])))
                like := hwnd
        }
    }
    return like
}

; Windows keeps some windows "open" but hidden this way: the closed Start menu,
; store apps in the background, other virtual desktops.
MacCloaked(hwnd) {
    cloaked := 0
    DllCall("dwmapi\DwmGetWindowAttribute", "Ptr", hwnd, "UInt", 14, "UInt*", &cloaked, "UInt", 4)
    return cloaked
}

; Back to the size it had, or the recorded positions would be off.
MacResize(hwnd, size) {
    try {
        if size = "max" {
            if WinGetMinMax(hwnd) != 1
                WinMaximize(hwnd), Sleep(250)
        } else if RegExMatch(size, "^(\d+)\s*x\s*(\d+)$", &m) {
            if WinGetMinMax(hwnd) = 1
                WinRestore(hwnd), Sleep(250)
            WinGetPos(, , &w, &h, hwnd)
            if w != m[1] || h != m[2]
                WinMove(, , m[1], m[2], hwnd), Sleep(100)
        }
    }
}

; Stops until the user presses Ctrl+Enter or the bar's button.
MacAsk(text, p) {
    MacBarShow(text ", then press Ctrl+Enter", "Continue", (*) => MacGo())
    HotIf(MacIsPlaying)
    Hotkey("$^Enter", (*) => MacGo(), "On S")
    p.go := false
    while !p.go && !p.stop
        Sleep(30)
    Hotkey("$^Enter", "Off")
    HotIf()
    MacBarHide()
    MacLetGo(p)
    SetTimer(MacPlayBar, -700)
}

MacGo() {
    if MacPlaying
        MacPlaying.go := true
}

; --- The bar at the bottom of the screen -------------------------------------------------

; Says what is going on. It never takes the focus. Without a button the mouse
; goes through it, so that it can't get in the way of a macro's clicks.
MacBarShow(text, button := "", onClick := "") {
    global MacBar
    MacBarHide()
    ; WS_EX_NOACTIVATE, and WS_EX_TRANSPARENT without a button.
    g := Gui("+AlwaysOnTop -Caption +ToolWindow +Border +E0x08000000" (button = "" ? " +E0x20" : ""), AppName " macro")
    g.BackColor := "FFFFFF"
    g.SetFont("s10", "Segoe UI")
    g.MarginX := 12, g.MarginY := 8
    g.AddText("x12 y8 w14 h26 0x200 c" (MacRec ? "D00000" : "0067C0"), "●")
    label := g.AddText("vLabel x30 y8 w" (MacRec ? 170 : Min(Max(StrLen(text) * 7, 170), 420)) " h26 0x200", text)
    ; Drag it out of the way by its text.
    label.OnEvent("Click", (*) => PostMessage(0xA1, 2, 0, , g.Hwnd))
    if button != ""
        g.AddButton("x+10 y8 w90 h26", button).OnEvent("Click", onClick)
    try DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", g.Hwnd, "UInt", 33, "Int*", 3, "UInt", 4)
    g.Show("Hide AutoSize")
    g.GetPos(, , &w, &h)
    MonitorGetWorkArea(MonitorGetPrimary(), &l, &t, &r, &b)
    if button = ""
        WinSetTransparent(235, g)
    g.Show("NA x" l + (r - l - w) // 2 " y" b - h - 12)
    MacBar := g
}

MacBarText(text) {
    if MacBar
        MacBar["Label"].Text := text
}

MacBarHide() {
    global MacBar
    if MacBar
        MacBar.Destroy()
    MacBar := ""
}
