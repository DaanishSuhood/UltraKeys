; ============================================================================
;  Picker: a search box over a list, by the mouse
; ============================================================================
; Used for clipboard history and the snippet list. Type to filter (every word
; must appear), Up/Down to move, Enter or double-click to pick, Ctrl+Del to
; remove and Ctrl+P to pin (where the list allows it), Esc or clicking elsewhere
; to close. The pick goes to the window that was active before the picker
; opened. build() returns the items, {label, detail, value, pinned}; it is
; called again after a removal or pin, so the list always shows the real state.

; detailMain: the detail column is the main one (snippets: the abbreviation is
; short, its text long), rather than the item column (clipboard entries).
ShowPicker(title, build, onPick, onDelete := "", emptyText := "", detailMain := false, onPin := "") {
    global PickGui, PickTarget, PickItems, PickRows, PickOnPick, PickOnDelete, PickEmpty, PickDetailMain
    global PickBuildFn, PickOnPin
    PickTarget := WinExist("A")
    if !PickGui
        PickBuild()
    PickBuildFn := build, PickOnPick := onPick, PickOnDelete := onDelete, PickOnPin := onPin
    PickEmpty := emptyText, PickDetailMain := detailMain
    PickItems := build()
    PickGui.Title := title " - " AppName
    PickGui["Hint"].Text := "Enter inserts" (onPin ? " · Ctrl+P pins" : "") (onDelete ? " · Ctrl+Del removes" : "") " · Esc closes"
    PickGui["Search"].Value := ""
    PickFill()

    ; By the mouse, kept on its monitor.
    PickGui.Show("Hide AutoSize")
    PickGui.GetPos(, , &w, &h)
    CoordMode("Mouse", "Screen")
    MouseGetPos(&mx, &my)
    mon := MonitorGetPrimary()
    loop MonitorGetCount() {
        MonitorGetWorkArea(A_Index, &l, &t, &r, &b)
        if mx >= l && mx < r && my >= t && my < b
            mon := A_Index
    }
    MonitorGetWorkArea(mon, &l, &t, &r, &b)
    x := Min(Max(mx - w // 2, l), r - w), y := Min(Max(my - 40, t), b - h)
    PickGui.Show("x" x " y" y)
    PickGui["Search"].Focus()
}

PickBuild() {
    global PickGui, PickTarget := 0, PickItems := [], PickRows := [], PickOnPick := "", PickOnDelete := "", PickEmpty := "", PickDetailMain := false
    global PickBuildFn := "", PickOnPin := ""
    g := Gui("+AlwaysOnTop +ToolWindow -MinimizeBox", AppName)
    g.SetFont("s10", "Segoe UI")
    g.MarginX := 10, g.MarginY := 10
    search := g.AddEdit("vSearch w600")
    ; Grey prompt text inside the empty box (EM_SETCUEBANNER).
    SendMessage(0x1501, true, StrPtr("Type to filter..."), search)
    lv := g.AddListView("vList w600 r14 -Multi -Hdr +LV0x10000", ["Item", "Detail"])
    g.AddText("vHint w600 cGray", "")
    ok := g.AddButton("Default x0 y0 w0 h0", "OK")

    search.OnEvent("Change", (*) => PickFill())
    lv.OnEvent("DoubleClick", (*) => PickChoose())
    ok.OnEvent("Click", (*) => PickChoose())
    g.OnEvent("Escape", (*) => g.Hide())
    g.OnEvent("Close", (*) => g.Hide())
    PickGui := g

    ; Arrow keys move through the list while typing in the search box.
    HotIfWinActive("ahk_id " g.Hwnd)
    Hotkey("Up", (*) => PickMove(-1))
    Hotkey("Down", (*) => PickMove(1))
    Hotkey("PgUp", (*) => PickMove(-10))
    Hotkey("PgDn", (*) => PickMove(10))
    Hotkey("^Delete", (*) => PickDelete())
    Hotkey("^p", (*) => PickPin())
    HotIfWinActive()

    ; Clicking anywhere else closes it, like a menu.
    OnMessage(0x0006, PickActivate)     ; WM_ACTIVATE
}

PickActivate(wParam, lParam, msg, hwnd) {
    if PickGui && hwnd = PickGui.Hwnd && (wParam & 0xFFFF) = 0
        PickGui.Hide()
}

PickFill() {
    global PickRows
    lv := PickGui["List"]
    words := StrSplit(Trim(PickGui["Search"].Value), " ")
    lv.Opt("-Redraw")
    lv.Delete()
    PickRows := []
    for i, item in PickItems {
        hay := item.label " " item.detail (item.value is String ? " " item.value : "")
        for word in words
            if word != "" && !InStr(hay, word)
                continue 2
        PickRows.Push(i)
        lv.Add(, item.label, item.detail)
    }
    if PickRows.Length {
        lv.Modify(1, "Select Focus Vis")
    } else {
        lv.Add(, PickItems.Length ? "No matches." : PickEmpty, "")
    }
    ; The minor column is as wide as it needs (at most 40%; hidden when empty)
    ; and the main one takes the rest. Measured in pixels throughout, with the
    ; messages, so DPI scaling can't skew it.
    minor := PickDetailMain ? 0 : 1, main := 1 - minor
    hasMinor := false
    for item in PickItems
        hasMinor := hasMinor || (minor ? item.detail : item.label) != ""
    lv.ModifyCol(minor + 1, hasMinor ? "Auto" : 0)
    rc := Buffer(16)
    DllCall("GetClientRect", "Ptr", lv.Hwnd, "Ptr", rc)
    total := NumGet(rc, 8, "Int") - SysGet(2)
    minorW := Min(SendMessage(0x101D, minor, 0, lv), total * 2 // 5)   ; LVM_GETCOLUMNWIDTH
    SendMessage(0x101E, minor, minorW, lv)                            ; LVM_SETCOLUMNWIDTH
    SendMessage(0x101E, main, total - minorW, lv)
    lv.Opt("+Redraw")
}

PickMove(step) {
    if !PickRows.Length
        return
    lv := PickGui["List"]
    row := Min(Max(lv.GetNext(0) + step, 1), PickRows.Length)
    lv.Modify(0, "-Select")
    lv.Modify(row, "Select Focus Vis")
}

PickChoose() {
    row := PickGui["List"].GetNext(0)
    if !row || row > PickRows.Length
        return
    item := PickItems[PickRows[row]]
    PickGui.Hide()
    if PickTarget && WinExist(PickTarget) {
        try {
            WinActivate(PickTarget)
            WinWaitActive(PickTarget, , 1)
        }
    }
    PickOnPick(item)
}

PickDelete() {
    if PickOnDelete
        PickActOnSelected(PickOnDelete)
}

PickPin() {
    if PickOnPin
        PickActOnSelected(PickOnPin)
}

; Runs fn on the selected item, then rebuilds the list and keeps the selection
; near where it was.
PickActOnSelected(fn) {
    global PickItems
    lv := PickGui["List"]
    row := lv.GetNext(0)
    if !row || row > PickRows.Length
        return
    fn(PickItems[PickRows[row]])
    PickItems := PickBuildFn()
    PickFill()
    if PickRows.Length
        lv.Modify(0, "-Select"), lv.Modify(Min(row, PickRows.Length), "Select Focus Vis")
}
