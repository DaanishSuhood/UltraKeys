; ============================================================================
;  Fill-in templates
; ============================================================================
; Text can hold fields; when it is inserted, a small form asks for them first.
;   {input:Name}  {input:Name=default}     a one-line box
;   {inputlines:Notes}                     a box for several lines
;   {choose:Tone=Formal|Friendly|Short}    a list; the first choice is the default
;   {pickdate:Due}  {pickdate:Due=d MMM}   a date, in any FormatTime format
;   {optional:P.S.}...{/optional}          a tick box that keeps or drops the text
;                                          ({optional:P.S.=on} starts ticked)
; A field used more than once is asked once and filled in everywhere. Values are
; inserted exactly as typed: braces in them are not variables or keys.
;
; How the values stay literal: FillResolve swaps each field for a private-use
; character, the text then goes through variables, {cursor} and {Key} handling
; as usual, and FillApply puts the values in at the very end.

FillFieldPattern := "i)\{(input|inputlines|choose|pickdate):([^{}]+)\}"
FillCurrent := ""      ; the open form: {hwnd, ok}

FillHasFields(text) => RegExMatch(text, "i)\{(input|inputlines|choose|pickdate|optional):[^{}]+\}")

; The fields and optional sections, each once, in the order they first appear:
; [{kind, name, arg, within}]. arg is what follows "="; within is the name of
; the optional section a field is only used inside ("" if it is used outside
; one), so the form can grey it out while that section is unticked.
FillParse(text) {
    ; Where the optional sections are.
    spans := [], pos := 1
    while p := RegExMatch(text, "is)\{optional:([^{}]+)\}(.*?)\{/optional\}", &m, pos) {
        spans.Push({from: p, to: p + m.Len - 1, name: Trim(RegExReplace(m[1], "=.*$"))})
        pos := p + m.Len
    }
    fields := [], byKey := Map(), pos := 1
    while p := RegExMatch(text, "i)\{(input|inputlines|choose|pickdate|optional):([^{}]+)\}", &m, pos) {
        pos := p + m.Len
        kind := StrLower(m[1])
        eq := InStr(m[2], "=")
        name := Trim(eq ? SubStr(m[2], 1, eq - 1) : m[2])
        if name = ""
            continue
        within := ""
        if kind != "optional"
            for span in spans
                if p > span.from && p < span.to
                    within := span.name
        key := FillKey(kind, name)
        if byKey.Has(key) {
            ; Used in more than one place: it depends on a section only if every use is in that one.
            if byKey[key].within != within
                byKey[key].within := ""
            continue
        }
        byKey[key] := {kind: kind, name: name, arg: eq ? SubStr(m[2], eq + 1) : "", within: within}
        fields.Push(byKey[key])
    }
    return fields
}

; Values are looked up by this: fields share one value per name, whatever kind
; each use is; optional sections are separate.
FillKey(kind, name) => (kind = "optional" ? "opt|" : "f|") StrLower(Trim(name))

; Applies the answers (a Map of FillKey -> value) to the text: drops unticked
; optional sections, removes the markers, and swaps each field for a
; placeholder. Returns {text, fills}, fills mapping placeholder -> value.
FillResolve(text, values) {
    out := "", pos := 1
    while p := RegExMatch(text, "is)\{optional:([^{}]+)\}(.*?)\{/optional\}", &m, pos) {
        keep := values.Get(FillKey("optional", RegExReplace(m[1], "=.*$")), false)
        out .= SubStr(text, pos, p - pos) (keep ? m[2] : "")
        pos := p + m.Len
    }
    text := RegExReplace(out SubStr(text, pos), "i)\{optional:[^{}]+\}|\{/optional\}")

    places := Map(), out := "", pos := 1
    while p := RegExMatch(text, FillFieldPattern, &m, pos) {
        key := FillKey("field", RegExReplace(m[2], "=.*$"))
        if !places.Has(key)
            places[key] := Chr(0xE000 + places.Count)
        out .= SubStr(text, pos, p - pos) places[key]
        pos := p + m.Len
    }
    fills := Map()
    for key, ch in places
        fills[ch] := values.Get(key, "")
    return {text: out SubStr(text, pos), fills: fills}
}

FillApply(s, fills) {
    if fills
        for ch, value in fills
            s := StrReplace(s, ch, value, true)
    return s
}

; Shows the form for text and waits for it. Returns FillResolve's {text, fills},
; or "" if it was cancelled. The window that was active gets the focus back.
FillForm(text, title) {
    global FillCurrent
    target := WinExist("A")
    CoordMode("Caret", "Screen")
    hasCaret := CaretGetPos(&cx, &cy)
    result := ""
    form := FillBuild(FillParse(text), title, Done)
    g := form.gui
    FillCurrent := {hwnd: g.Hwnd, ok: (*) => Done(true)}

    ; Just under the caret if there is one, else by the mouse; kept on its monitor.
    g.Show("Hide AutoSize")
    g.GetPos(, , &w, &h)
    if !hasCaret {
        CoordMode("Mouse", "Screen")
        MouseGetPos(&cx, &cy)
    }
    mon := MonitorGetPrimary()
    loop MonitorGetCount() {
        MonitorGetWorkArea(A_Index, &l, &t, &r, &b)
        if cx >= l && cx < r && cy >= t && cy < b
            mon := A_Index
    }
    MonitorGetWorkArea(mon, &l, &t, &r, &b)
    g.Show("x" Min(Max(cx, l), r - w) " y" Min(Max(cy + 24, t), b - h))
    if form.first
        form.first.Focus()
    WinWaitClose(g.Hwnd)
    FillCurrent := ""

    if target && WinExist(target) {
        try {
            WinActivate(target)
            WinWaitActive(target, , 1)
        }
        Sleep(50)
    }
    return result

    Done(ok) {
        if ok
            result := FillResolve(text, form.values.Call())
        g.Destroy()
    }
}

; Builds the form (not shown). Returns {gui, first, values}: first is the
; control to focus, values() reads the answers as a Map of FillKey -> value.
FillBuild(fields, title, done) {
    g := Gui("+AlwaysOnTop +ToolWindow -MinimizeBox", title)
    g.SetFont("s10", "Segoe UI")
    g.MarginX := 14, g.MarginY := 12
    ctrls := [], hasLines := false, first := ""
    ; Each optional section's tick box, and the controls that only matter when it is ticked.
    boxes := Map(), deps := Map()
    for f in fields {
        ; Fields that belong to a section sit indented under its tick box.
        x := "x" (g.MarginX + (f.within != "" && boxes.Has(StrLower(f.within)) ? 22 : 0))
        w := f.within != "" ? " w338" : " w360"
        if f.kind != "optional"
            label := g.AddText(x w, f.name ":")
        switch f.kind {
            case "optional":
                c := g.AddCheckbox(x " w360" (f.arg ~= "i)^(on|yes|1)$" ? " Checked" : ""), f.name)
                boxes[StrLower(f.name)] := c
                deps[StrLower(f.name)] := []
                c.OnEvent("Click", SectionTicked)
            case "input":
                c := g.AddEdit(x " y+3" w, f.arg)
            case "inputlines":
                c := g.AddEdit(x " y+3 r4 WantTab" w, StrReplace(f.arg, "\n", "`n"))
                hasLines := true
            case "choose":
                choices := []
                for choice in StrSplit(f.arg, "|")
                    if Trim(choice) != ""
                        choices.Push(Trim(choice))
                c := choices.Length ? g.AddDropDownList(x " y+3 Choose1" w, choices) : g.AddEdit(x " y+3" w)
            case "pickdate":
                c := g.AddDateTime(x " y+3 w240", "LongDate")
        }
        if f.kind != "optional" && f.within != "" && deps.Has(StrLower(f.within)) {
            deps[StrLower(f.within)].Push(label, c)
            label.Enabled := c.Enabled := boxes[StrLower(f.within)].Value
        }
        ctrls.Push([f, c])
        if !first && f.kind != "optional"
            first := c
    }
    g.AddButton("xm y+18 w100 Default", "Insert").OnEvent("Click", (*) => done(true))
    g.AddButton("x+8 yp w100", "Cancel").OnEvent("Click", (*) => done(false))
    if hasLines
        g.AddText("x+12 yp+6 cGray", "Ctrl+Enter inserts")
    g.OnEvent("Escape", (*) => done(false))
    g.OnEvent("Close", (*) => done(false))
    FillInitKeys()
    return {gui: g, first: first, values: ReadValues}

    SectionTicked(box, *) {
        for ctrl in deps[StrLower(box.Text)]
            ctrl.Enabled := box.Value
    }

    ReadValues() {
        values := Map()
        for pair in ctrls {
            f := pair[1], c := pair[2]
            switch f.kind {
                case "optional": v := c.Value
                case "pickdate": v := FormatTime(c.Value, f.arg != "" ? f.arg : "ShortDate")
                case "choose": v := c.Text
                default: v := NormalizeNewlines(c.Value)
            }
            values[FillKey(f.kind, f.name)] := v
        }
        return values
    }
}

; Ctrl+Enter inserts from anywhere in the form, multi-line boxes included
; (where Enter makes a new line).
FillInitKeys() {
    static done := false
    if done
        return
    done := true
    HotIf((*) => FillCurrent && WinActive("ahk_id " FillCurrent.hwnd))
    Hotkey("^Enter", (*) => FillCurrent.ok.Call())
    HotIf()
}

; --- The editor's "Add field" button --------------------------------------------

AddFieldMenu(box) {
    m := Menu()
    m.Add("Text box...", (*) => AddField(box, "input"))
    m.Add("Box for several lines...", (*) => AddField(box, "inputlines"))
    m.Add("Choice list...", (*) => AddField(box, "choose"))
    m.Add("Date...", (*) => AddField(box, "pickdate"))
    m.Add()
    m.Add("Optional section (around the selected text)...", (*) => AddField(box, "optional"))
    m.Show()
}

AddField(box, kind) {
    prompt := Map("input", "Label for the text box (for example Name):",
        "inputlines", "Label for the box (for example Notes):",
        "choose", "Label for the list (for example Tone):",
        "pickdate", "Label for the date (for example Due date):",
        "optional", "Label for the tick box (for example Add a P.S.):")[kind]
    r := InputBox(prompt, "Add a field", "w380 h130")
    name := Trim(RegExReplace(r.Value, "[{}=]"))
    if r.Result != "OK" || name = ""
        return
    switch kind {
        case "choose":
            r := InputBox("The choices, separated by |   (the first is the default):", "Add a field", "w380 h130", "Yes|No")
            if r.Result != "OK" || Trim(r.Value, " |") = ""
                return
            code := "{choose:" name "=" RegExReplace(r.Value, "[{}]") "}"
        case "optional":
            ; Wrap whatever is selected in the box.
            start := Buffer(4), stop := Buffer(4)
            SendMessage(0xB0, start.Ptr, stop.Ptr, box)          ; EM_GETSEL
            raw := ControlGetText(box)
            s := NumGet(start, "UInt"), e := NumGet(stop, "UInt")
            code := "{optional:" name "}" SubStr(raw, s + 1, e - s) "{/optional}"
        default:
            code := "{" kind ":" name "}"
    }
    SendMessage(0xC2, true, StrPtr(code), box)                    ; EM_REPLACESEL
    box.Focus()
}
