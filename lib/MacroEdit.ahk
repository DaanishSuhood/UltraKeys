; ============================================================================
;  Macros: the Macros tab, the macro editor and the step editor
; ============================================================================
; What a macro is, and how it is recorded and played, is in lib\Macro.ahk.

MacSpeeds := [1, 2, 4, 0]
MacSpeedNames := ["As recorded", "Twice as fast", "Four times as fast", "Without waiting"]
MacRels := ["window", "screen"]
MacRelNames := ["From the window's corner", "From the screen's corner"]
MacPicking := false, MacPicked := false

; --- The Macros tab --------------------------------------------------------------

MacTabBuild(g) {
    g.AddButton("x25 y44 w130", "● Record a macro").OnEvent("Click", (*) => MacTabRecord())
    g.AddText("x172 y49", "Start and stop with:")
    HotkeyField(g, "MacHotkey", 290, 46, 225)
    g.AddText("x25 y76 w740 r2 cGray", "Do something once, then replay it with a hotkey, shortcut, menu item or gesture. The steps can be edited.`n"
        . "Esc stops a macro. Passwords aren't recorded: it waits there for you to type them.")
    ListTab(g, "macros", 112, 358, ["Name", "Hotkey", "Steps", "Works in"], [245, 125, 140, 90])
    g.AddButton("x660 y212 w105", "&Play").OnEvent("Click", (*) => MacTabPlay())
}

; The settings window goes away, so that what is under it can be used.
MacTabRecord() {
    SettingsClose()
    MacToggle()
}

MacTabPlay() {
    if !(i := ListSelected("macros"))
        return SettingsStatus("Select a macro to play.")
    m := Cfg["macros"][i]
    SettingsClose()
    ; The window underneath needs a moment to come to the front.
    SetTimer(() => MacPlay(m), -400)
}

; How many shortcuts, menu items, gestures and snippets play a macro.
MacUses(m) {
    n := 0
    for item in AllItems()
        if item.Get("type", "") = "macro" && item.Get("value", "") = m["id"]
            n++
    return n
}

; --- The macro editor ----------------------------------------------------------------

; idx: which of Cfg["macros"], 0 for a new one; recorded: its steps then.
MacEditor(idx, recorded := "") {
    item := idx ? Cfg["macros"][idx] : ItemDefaults("macros")
    ; Edited as a copy, so that Cancel leaves the macro as it was.
    steps := recorded ? recorded : JsonLoad(JsonDump(item["steps"]))
    d := EditorOpen(idx ? "Edit macro" : "New macro")
    d.AddText("xm", "Name:")
    name := d.AddEdit("xm w300", item["name"])
    d.AddText("xm y+12", "Hotkey - optional:")
    key := d.AddEdit("xm w200", item["hotkey"])
    rec := d.AddButton("x+8 yp-1 w92", "Record...")
    keyText := d.AddText("x+10 yp+4 w250 cGray", HotkeyText(key.Value))
    rec.OnEvent("Click", (*) => RecordHotkey(key, keyText))
    key.OnEvent("Change", (*) => keyText.Text := HotkeyText(key.Value))
    where := WhereFields(d, item, "The hotkey works in:")

    d.AddText("xm y+14", "Steps:")
    lv := d.AddListView("xm w560 h250 Multi NoSortHdr +LV0x10000", ["", "Step", "Details"])
    lv.ModifyCol(1, 34), lv.ModifyCol(2, 125), lv.ModifyCol(3, 375)
    lv.OnEvent("DoubleClick", (ctl, row) => row && EditStep(row))
    lv.OnNotify(-155, (ctl, lParam) => NumGet(lParam, 3 * A_PtrSize, "UShort") = 0x2E && DeleteSteps())
    d.AddButton("xm y+8 w80", "Add...").OnEvent("Click", (*) => AddMenu())
    d.AddButton("x+6 yp w80", "Edit...").OnEvent("Click", (*) => (row := lv.GetNext(0)) && EditStep(row))
    d.AddButton("x+6 yp w80", "Delete").OnEvent("Click", (*) => DeleteSteps())
    d.AddButton("x+6 yp w34", "▲").OnEvent("Click", (*) => MoveStep(-1))
    d.AddButton("x+6 yp w34", "▼").OnEvent("Click", (*) => MoveStep(1))
    d.AddButton("x+6 yp w110", "Record more...").OnEvent("Click", (*) => RecordMore())
    count := d.AddText("x+10 yp+5 w90 cGray", "")

    d.AddText("xm y+20", "Play it")
    times := d.AddEdit("x+8 yp-3 w60 Number", item["repeat"])
    d.AddUpDown("Range0-9999 0x80", item["repeat"])
    d.AddText("x+8 yp+3", "times (0: until Esc)")
    d.AddText("x+30 yp", "Waits:")
    speed := d.AddDropDownList("x+8 yp-3 w170 AltSubmit", MacSpeedNames)
    speed.Value := IndexOf(MacSpeeds, item["speed"], 1)
    EditorButtons(d, Save)
    d.AddButton("x+8 yp w90", "Try it").OnEvent("Click", (*) => TryIt())
    Fill()
    d.Show()
    name.Focus()

    Fill(select := 0) {
        lv.Opt("-Redraw")
        lv.Delete()
        for i, s in steps {
            t := MacStepText(s)
            lv.Add(i = select ? "Select Focus Vis" : "", i, t[1], t[2])
        }
        lv.Opt("+Redraw")
        count.Text := Plural(steps.Length, "step")
    }

    ; New steps go below the selected one, or at the end.
    Insert(new) {
        at := lv.GetNext(0) || steps.Length
        for s in new
            steps.InsertAt(at + A_Index, s)
        Fill(at + new.Length)
    }

    AddMenu() {
        m := Menu()
        for kind in MacStepOrder
            m.Add(MacMenuNames[kind], ((k, *) => MacStepEditor(d, MacStep(k), true, (s) => Insert([s]))).Bind(kind))
        m.Show()
    }

    EditStep(row) {
        MacStepEditor(d, steps[row], false, (s) => (steps[row] := s, Fill(row)))
    }

    DeleteSteps() {
        rows := [], row := 0
        while row := lv.GetNext(row)
            rows.InsertAt(1, row)
        for r in rows
            steps.RemoveAt(r)
        if rows.Length
            Fill(Min(rows[rows.Length], steps.Length))
    }

    MoveStep(by) {
        i := lv.GetNext(0), j := i + by
        if !i || j < 1 || j > steps.Length
            return
        s := steps[i], steps[i] := steps[j], steps[j] := s
        Fill(j)
    }

    RecordMore() {
        if MacRec || MacPlaying
            return
        back := MacHideAll([d])
        MacRecStart((new) => (back(), new.Length && Insert(new)))
    }

    TryIt() {
        if !steps.Length || MacRec || MacPlaying
            return
        m := ItemDefaults("macros")
        m["id"] := "", m["name"] := Trim(name.Value) != "" ? Trim(name.Value) : "New macro"
        m["steps"] := steps, m["repeat"] := Repeats(), m["speed"] := MacSpeeds[speed.Value]
        back := MacHideAll([d])
        SetTimer(() => MacPlay(m, back), -400)
    }

    Repeats() => IsInteger(times.Value) ? Min(Integer(times.Value), 9999) : 1

    Save(*) {
        k := Trim(key.Value), n := Trim(name.Value)
        if n = ""
            return EditorError(d, "Give the macro a name.")
        if !steps.Length
            return EditorError(d, "Add at least one step, or record some.")
        if (why := where.problem()) != ""
            return EditorError(d, why)
        if k != "" && (why := HotkeyProblem(k, where.key(), item)) != ""
            return EditorError(d, why)
        item["name"] := n, item["hotkey"] := k
        item["appsMode"] := where.mode(), item["apps"] := where.list()
        item["steps"] := steps, item["repeat"] := Repeats(), item["speed"] := MacSpeeds[speed.Value]
        if !idx {
            Cfg["macros"].Push(item)
            idx := Cfg["macros"].Length
        }
        EditorClose(d)
        SettingsCommit()
        SettingsFill("macros", idx)
    }
}

; Hides the settings window and the dialogs on it; returns what shows them again.
MacHideAll(dialogs) {
    for g in [dialogs*]
        g.Hide()
    SetGui.Hide()
    return (*) => MacShowAll(dialogs)
}

MacShowAll(dialogs) {
    SetGui.Show("NA")
    for g in dialogs
        g.Show()
}

; --- The step editor ---------------------------------------------------------------------

MacMenuNames := Map("text", "Type text...", "keys", "Press keys...", "click", "Click...", "drag", "Drag...",
    "scroll", "Scroll...", "move", "Move the mouse...", "wait", "Wait...", "window", "Go to a window...",
    "run", "Run a program or file...", "ask", "Wait for me...")

; A dialog for one step. onSave gets a new step; the one given isn't changed.
MacStepEditor(owner, step, isNew, onSave) {
    kind := step["do"]
    owner.Opt("+Disabled")
    d := Gui("+Owner" owner.Hwnd " -MinimizeBox", (isNew ? "New step: " : "Edit step: ") StrLower(MacStepNames[kind]))
    d.SetFont("s9", "Segoe UI")
    d.OnEvent("Close", Done), d.OnEvent("Escape", Done)
    ; What reads each value back from its control, by the step's key.
    read := Map()

    switch kind {
        case "text":
            d.AddText("xm", "Text to type:")
            e := d.AddEdit("xm w420 r6 WantTab", step["text"])
            read["text"] := () => NormalizeNewlines(e.Value)
            Check("vars", "Variables work: {date}, {time}, {clipboard}, {selection}")
        case "keys":
            d.AddText("xm", "Keys:")
            e := d.AddEdit("xm w300", step["keys"])
            rec := d.AddButton("x+8 yp-1 w112", "Record...")
            ; RecordHotkey writes the way hotkeys are written, which isn't quite the same.
            got := d.AddEdit("xp yp w10 Hidden")
            hint := d.AddText("xm y+14 w420 r3 cGray", "")
            show := (*) => hint.Text := (Trim(e.Value) = "" ? "" : MacKeysText(Trim(e.Value)) "`n")
                . "AutoHotkey Send syntax: ^c is Ctrl+C, !{Left} Alt+Left, +{End} Shift+End, {F5}, {Enter}."
            e.OnEvent("Change", show)
            rec.OnEvent("Click", (*) => RecordHotkey(got, hint, () => (e.Value := MacHotkeyToSend(got.Value), show())))
            show()
            read["keys"] := () => Trim(e.Value)
            NumberRow("times", "Times:", 1, 999)
        case "click":
            Pick("button", "Button:", MacButtons, MacButtons)
            Pick("count", "How often:", [1, 2, 3], ["Once", "Double-click", "Triple-click"])
            Place(["x", "y"])
            Mods()
        case "drag":
            Pick("button", "Button:", MacButtons, MacButtons)
            Place(["x", "y"], ["x2", "y2"])
            Mods()
        case "scroll":
            Pick("dir", "Direction:", MacDirs, MacDirs)
            NumberRow("times", "Notches:", 1, 999)
            Place(["x", "y"])
            Mods()
        case "move":
            Place(["x", "y"])
        case "wait":
            d.AddText("xm w110", "Seconds:")
            e := d.AddEdit("x110 yp-3 w80", RTrim(MacSeconds(step["ms"]), " s"))
            read["ms"] := () => IsNumber(StrReplace(e.Value, ",", ".")) ? Round(StrReplace(e.Value, ",", ".") * 1000) : -1
        case "window":
            d.AddText("xm w110", "Title:")
            title := d.AddEdit("x110 yp-3 w310", step["title"])
            d.AddText("xm y+10 w110", "Program:")
            exe := d.AddEdit("x110 yp-3 w190", step["exe"])
            cls := step["cls"]
            d.AddButton("x+8 yp-1 w112", "Open windows...").OnEvent("Click", (*) => PickWindow())
            read["title"] := () => Trim(title.Value), read["exe"] := () => Trim(exe.Value), read["cls"] := () => cls
            Check("strict", "Only a window with exactly this title")
            d.AddText("xm y+12 w110", "Size:")
            size := d.AddEdit("x110 yp-3 w80", step["size"])
            d.AddText("x+8 yp+3 w230 cGray", "Such as 1200x800, or max. Blank: as it is")
            read["size"] := () => StrLower(StrReplace(Trim(size.Value), " "))
            NumberRow("wait", "Wait up to:", 1, 600, "seconds for it to open")
            d.AddText("xm y+12 w420 r2 cGray", "Goes to a window that is open, or waits until one opens. Without a title, any window of the program will do.")
        case "run":
            d.AddText("xm", "A program, file, folder or web address:")
            e := d.AddEdit("xm w322", step["value"])
            d.AddButton("x+8 yp-1 w90", "Browse...").OnEvent("Click", (*) => (f := FileSelect(3, , "Choose a program or file")) != ""
                && e.Value := InStr(f, " ") ? '"' f '"' : f)
            read["value"] := () => Trim(e.Value)
        case "ask":
            d.AddText("xm w420", "Stops the macro until you press Ctrl+Enter, so that you can do something yourself. What to show:")
            e := d.AddEdit("xm w420", step["text"])
            read["text"] := () => Trim(e.Value)
    }
    ok := d.AddButton("xm y+16 w90 Default", "OK")
    ok.OnEvent("Click", Save)
    d.AddButton("x+8 yp w90", "Cancel").OnEvent("Click", Done)
    d.Show()

    Done(*) {
        owner.Opt("-Disabled")
        d.Destroy()
        try WinActivate(owner)
    }

    Save(*) {
        new := MacStep(kind)
        for k, fn in read
            new[k] := fn()
        if (why := MacStepProblem(new)) != ""
            return EditorError(d, why)
        Done()
        onSave(MacStepsNormalize([new])[1])
    }

    Check(k, label) {
        c := d.AddCheckbox("xm y+10 Checked" step[k], label)
        read[k] := () => c.Value
        return c
    }

    NumberRow(k, label, lo, hi, after := "") {
        d.AddText("xm y+12 w100", label)
        n := d.AddEdit("x110 yp-3 w70 Number", step[k])
        d.AddUpDown("Range" lo "-" hi " 0x80", step[k])
        if after != ""
            d.AddText("x+8 yp+3 w230", after)
        read[k] := () => IsInteger(n.Value) ? Min(Max(Integer(n.Value), lo), hi) : lo
    }

    Pick(k, label, values, names) {
        d.AddText("xm y+12 w100", label)
        c := d.AddDropDownList("x110 yp-3 w160 AltSubmit", names)
        c.Value := IndexOf(values, step[k], 1)
        read[k] := () => values[c.Value]
    }

    ; One or two points, what they count from, and buttons to point at them.
    Place(points*) {
        edits := []
        for pt in points {
            d.AddText("xm y+12 w100", points.Length = 1 ? "Where:" : A_Index = 1 ? "From:" : "To:")
            ex := d.AddEdit("x110 yp-3 w60", step[pt[1]])
            ey := d.AddEdit("x+6 yp w60", step[pt[2]])
            d.AddButton("x+8 yp-1 w112", "Point at it...").OnEvent("Click", PointAt.Bind(A_Index))
            edits.Push([ex, ey])
            read[pt[1]] := ReadWhole.Bind(ex), read[pt[2]] := ReadWhole.Bind(ey)
        }
        d.AddText("xm y+12 w100", "Counted:")
        rel := d.AddDropDownList("x110 yp-3 w190 AltSubmit", MacRelNames)
        rel.Value := IndexOf(MacRels, step["rel"], 1)
        read["rel"] := () => MacRels[rel.Value]

        PointAt(i, *) {
            at := MacPick([owner, d])
            if !at
                return
            ; The second point counts from the same corner as the first.
            if i = 1
                rel.Value := at.win ? 1 : 2
            else if rel.Value = 2
                at.ox := at.oy := 0
            edits[i][1].Value := at.x - at.ox, edits[i][2].Value := at.y - at.oy
        }
    }

    ReadWhole(ctl) => IsInteger(Trim(ctl.Value)) ? Integer(Trim(ctl.Value)) : ""

    Mods() {
        d.AddText("xm y+12 w100", "While holding:")
        boxes := []
        for m in MacMods
            boxes.Push(d.AddCheckbox((A_Index = 1 ? "x110" : "x+10") " yp Checked" (InStr(step["mods"], m[1]) ? 1 : 0),
                StrReplace(m[2], "LWin", "Win")))
        read["mods"] := () => ModsOf(boxes)
    }

    ModsOf(boxes) {
        out := ""
        for c in boxes
            if c.Value
                out .= MacMods[A_Index][1]
        return out
    }

    PickWindow() {
        m := Menu(), seen := 0
        for hwnd in WinGetList() {
            try {
                if WinGetTitle(hwnd) = "" || MacKind(hwnd) = "own" || MacKind(hwnd) = "shell" || MacCloaked(hwnd)
                    continue
                w := MacWindowStep(hwnd)
                m.Add(++seen ".  " StrReplace(Preview(w["title"], 60), "&", "&&") "`t" w["exe"],
                    ((w, *) => (title.Value := w["title"], exe.Value := w["exe"], cls := w["cls"])).Bind(w))
            }
        }
        if !seen
            m.Add("(no windows are open)", (*) => 0)
        m.Show()
    }
}

; What is wrong with a step as it was filled in, "" for nothing.
MacStepProblem(s) {
    switch s["do"] {
        case "text": return s["text"] = "" ? "Type the text." : ""
        case "keys":
            return s["keys"] = "" ? "Type the keys, or click Record and press them." : ""
        case "wait": return s["ms"] < 0 || s["ms"] > 3600000 ? "Type the seconds to wait, such as 1.5 (at most 3600)." : ""
        case "window":
            if s["title"] = "" && s["exe"] = ""
                return "Type the title or the program, or choose an open window."
            if s["strict"] && s["title"] = ""
                return "Type the exact title, or untick that box."
            return s["size"] = "" || s["size"] = "max" || s["size"] ~= "^\d{2,5}x\d{2,5}$" ? ""
                : "Type the size as width x height, such as 1200x800, or max, or leave it blank."
        case "run": return s["value"] = "" ? "Type or browse for what to run." : ""
        case "ask": return s["text"] = "" ? "Type what to show." : ""
    }
    for k in ["x", "y", "x2", "y2"]
        if s.Has(k) && s[k] = ""
            return "Type the position as two whole numbers, or click Point at it."
    return ""
}

; "^!n" or "F5", as hotkeys are written, in Send syntax: "^!n", "{F5}".
MacHotkeyToSend(hk) {
    RegExMatch(hk, "^([\^!+#]*)(.+)$", &m)
    return m[1] MacKeyToken(m[2])
}

; Hides the dialogs and waits for a click on the spot, which nothing else gets
; to see. Returns MacSpot's answer with x and y, or "" after Esc.
MacPick(dialogs) {
    global MacPicking, MacPicked
    if MacPicking || MacRec || MacPlaying
        return ""
    back := MacHideAll(dialogs)
    MacPicking := true, MacPicked := false
    HotIf(MacIsPicking)
    Hotkey("*LButton", (*) => MacPickEnd(true), "On S")
    Hotkey("$*Escape", (*) => MacPickEnd(false), "On S")
    HotIf()
    while MacPicking {
        MacMouseAt(&x, &y)
        ToolTip("Click the spot. Esc cancels.", , , 4)
        Sleep(30)
    }
    ToolTip(, , , 4)
    HotIf(MacIsPicking)
    Hotkey("*LButton", "Off"), Hotkey("$*Escape", "Off")
    HotIf()
    at := ""
    if MacPicked {
        at := MacSpot(MacPicked.x, MacPicked.y)
        if at.skip
            at := {win: 0, ox: 0, oy: 0}
        at.x := MacPicked.x, at.y := MacPicked.y
    }
    back()
    return at
}

MacIsPicking(*) => MacPicking

MacPickEnd(ok) {
    global MacPicking, MacPicked
    if ok {
        MacMouseAt(&x, &y)
        MacPicked := {x: x, y: y}
    }
    MacPicking := false
}
