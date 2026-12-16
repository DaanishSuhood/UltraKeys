; ============================================================================
;  Settings window
; ============================================================================
; One window, a tab per feature. Every change is saved and put into effect at
; once: there is no Apply button. Problems registering a hotkey or hotstring
; show in the status bar (click it for the full list).

ListCtrlName := Map("snippets", "SnipList", "shortcuts", "ShortList", "menu", "MenuList", "gestures", "GestList",
    "macros", "MacList")
GestureButtons := ["RButton", "MButton", "XButton1", "XButton2"]
GestureButtonNames := ["Right button", "Middle button", "Back button (X1)", "Forward button (X2)"]
InsertModes := ["auto", "type", "paste"]
InsertModeNames := ["Type short text, paste long text (recommended)", "Always type", "Always paste"]
AppsModes := ["all", "only", "except"]
AppsModeNames := ["All programs", "Only these programs", "All but these programs"]
; The menu shown on the Menu tab (an index into Cfg["menus"]).
SetMenuIdx := 1

ShowSettings(tab := "") {
    if !SetGui
        SettingsBuild()
    SettingsLoad()
    if tab != ""
        try SetGui["Tabs"].Choose(tab)
    SetGui.Show()
}

SettingsBuild() {
    global SetGui, SetRows := Map(), SetFilling := false
    g := Gui(, AppName " settings")
    g.SetFont("s9", "Segoe UI")
    UpdAddMenu(g)
    if UpdLatest != ""
        try UpdMenu.Rename("1&", "&Install " AppName " " UpdLatest "...")
    g.OnEvent("Close", (*) => SettingsClose())
    g.OnEvent("Escape", (*) => SettingsClose())
    SetGui := g

    tabs := g.AddTab3("vTabs x10 y10 w770 h480", ["Text Expander", "Auto-correct", "Auto-complete", "Shortcuts", "Menu",
        "Gestures", "Macros", "Clipboard", "Statistics", "General"])
    tabs.OnEvent("Change", (*) => (tabs.Text = "Statistics" && StatsFill(), tabs.Text = "Auto-complete" && ComFill()))

    ; --- Text Expander ------------------------------------------------------
    tabs.UseTab(1)
    g.AddText("x25 y45 w630", "Type an abbreviation anywhere and it is replaced by its text, or runs an action. "
        . "Untick a snippet to switch it off.")
    filter := g.AddEdit("vSnipFilter x25 y70 w260")
    SendMessage(0x1501, true, StrPtr("Filter..."), filter)
    filter.OnEvent("Change", (*) => SettingsFill("snippets"))
    g.AddText("vSnipCount x295 y73 w300 cGray", "")
    ListTab(g, "snippets", 100, 370, ["Abbreviation", "Does", "Options", "Works in"], [105, 285, 125, 90])

    ; --- Auto-correct and the calculator (lib\AutoCorrect.ahk) -----------------
    tabs.UseTab(2)
    AutoTabBuild(g)

    ; --- Auto-complete (lib\Complete.ahk) ------------------------------------------
    tabs.UseTab(3)
    ComTabBuild(g)

    ; --- Shortcuts -----------------------------------------------------------
    tabs.UseTab(4)
    g.AddText("x25 y45 w630", "Hotkeys that run programs, open files, folders and web pages, insert text, send keys or act on windows.")
    ListTab(g, "shortcuts", 70, 400, ["Hotkey", "Name", "Action", "Works in"], [110, 150, 255, 90])

    ; --- Menu ------------------------------------------------------------------
    tabs.UseTab(5)
    g.AddText("x25 y48", "Menu:")
    g.AddDropDownList("vMenuPick x80 y45 w180 AltSubmit").OnEvent("Change", (*) => MenuPicked())
    g.AddButton("x270 y44 w70", "New...").OnEvent("Click", (*) => MenuNew())
    g.AddButton("x345 y44 w75", "Rename...").OnEvent("Click", (*) => MenuRename())
    g.AddButton("x425 y44 w70", "Delete").OnEvent("Click", (*) => MenuDelete())
    g.AddText("x25 y81", "Open it with:")
    HotkeyField(g, "MenuHotkey", 110, 78, 150)
    g.AddText("x520 y81", "or the screen:")
    g.AddDropDownList("vMenuEdge x600 y78 w165 AltSubmit", MenuEdgeNames).OnEvent("Change", (*) => SettingsSave())
    g.AddText("x25 y110 w740 cGray", "Opens at the mouse. Group items under a submenu name; a folder item can list its files.")
    ListTab(g, "menu", 135, 335, ["Name", "Submenu", "Action", "Works in"], [160, 90, 265, 85])
    g.AddButton("x660 y235 w105", "Add &separator").OnEvent("Click", (*) => MenuAddSeparator())
    g.AddButton("x660 y275 w50", "▲").OnEvent("Click", (*) => MenuMove(-1))
    g.AddButton("x715 y275 w50", "▼").OnEvent("Click", (*) => MenuMove(1))

    ; --- Gestures --------------------------------------------------------------
    tabs.UseTab(6)
    g.AddCheckbox("vGestEnabled x25 y47", "Turn on mouse gestures").OnEvent("Click", (*) => SettingsSave())
    g.AddText("x220 y48", "Draw with the:")
    g.AddDropDownList("vGestButton x305 y44 w170 AltSubmit", GestureButtonNames).OnEvent("Change", (*) => SettingsSave())
    g.AddCheckbox("vGest8 x25 y75", "Recognise diagonals too (8 directions)").OnEvent("Click", (*) => SettingsSave())
    g.AddText("x25 y100 w740 cGray", "Hold the button, draw, release - a click without moving is still a click. "
        . "A gesture is the moves you make: ↓→ is D R.")
    ListTab(g, "gestures", 135, 335, ["Gesture", "Name", "Action", "Works in"], [100, 150, 265, 85])

    ; --- Macros (lib\MacroEdit.ahk) --------------------------------------------------
    tabs.UseTab(7)
    MacTabBuild(g)

    ; --- Clipboard ------------------------------------------------------------
    tabs.UseTab(8)
    g.AddCheckbox("vClipEnabled x25 y47", "Keep a history of what I copy").OnEvent("Click", (*) => SettingsSave())
    g.AddText("x25 y80", "Show it with:")
    HotkeyField(g, "ClipHotkey", 140, 77)
    g.AddText("x25 y113", "Keep the last")
    g.AddEdit("vClipMax x140 y110 w60 Number").OnEvent("Change", (*) => SettingsSaveSoon())
    g.AddUpDown("Range5-500", 50)
    g.AddText("x208 y113", "items")
    g.AddCheckbox("vClipImages x25 y145", "Also keep images and copied files (the " ClipBinaryMax " most recent)").OnEvent("Click", (*) => SettingsSave())
    g.AddCheckbox("vClipPersist x25 y172", "Remember the history after UltraKeys closes (saved in clipboard.json and the clips folder)").OnEvent("Click", (*) => SettingsSave())
    g.AddText("x25 y207 w720", "Don't record copies made in these programs (names, comma-separated - password managers, banking apps):")
    g.AddEdit("vClipExcluded x25 y227 w600").OnEvent("Change", (*) => SettingsSaveSoon())
    g.AddButton("x635 y226 w130", "Add a running one...").OnEvent("Click",
        (*) => RunningProgramsMenu((name) => (AppendApp(SetGui["ClipExcluded"], name), SettingsSave())))
    g.AddButton("x25 y267 w120", "Clear history").OnEvent("Click", (*) => (ClipClear(), SettingsStatus("Clipboard history cleared.")))
    g.AddText("x25 y310 w740 cGray", "In the history window: type to filter, Enter pastes, Ctrl+P pins a text so it stays at the top "
        . "for good, Ctrl+Del removes, Esc closes.`nCopies that password managers mark as private are never recorded, nor is "
        . "anything copied while UltraKeys is paused.")

    ; --- Statistics (lib\Stats.ahk) -------------------------------------------------
    tabs.UseTab(9)
    StatsTabBuild(g)

    ; --- General ----------------------------------------------------------------
    tabs.UseTab(10)
    g.AddCheckbox("vStartup x25 y47", "Start UltraKeys when I sign in to Windows").OnEvent("Click", (*) => SetStartup(SetGui["Startup"].Value))
    g.AddText("x25 y82", "Insert text by:")
    g.AddDropDownList("vInsertMode x140 y79 w320 AltSubmit", InsertModeNames).OnEvent("Change", (*) => SettingsSave())
    g.AddText("x25 y115", "Snippet search list:")
    HotkeyField(g, "SnipHotkey", 140, 112)
    g.AddText("x25 y150 w720", "Don't run in these programs (names or window-title words, comma-separated - games, remote desktops):")
    g.AddEdit("vExcluded x25 y170 w600").OnEvent("Change", (*) => SettingsSaveSoon())
    g.AddButton("x635 y169 w130", "Add a running one...").OnEvent("Click",
        (*) => RunningProgramsMenu((name) => (AppendApp(SetGui["Excluded"], name), SettingsSave())))

    g.AddGroupBox("x25 y215 w740 h130", "Your setup")
    g.AddText("vDataPath x40 y240 w710", "")
    g.AddCheckbox("vBackupEnabled x40 y268", "Back it up once a day, keeping the last").OnEvent("Click", (*) => SettingsSave())
    g.AddEdit("vBackupKeep x283 y265 w55 Number").OnEvent("Change", (*) => SettingsSaveSoon())
    g.AddUpDown("Range1-365", 14)
    g.AddText("x346 y268 w400", "copies that differ (in the backups folder)")
    g.AddButton("x40 y303 w110", "Open folder").OnEvent("Click", (*) => Run(CfgDir))
    g.AddButton("x158 y303 w110", "Export...").OnEvent("Click", (*) => ExportConfig())
    g.AddButton("x276 y303 w110", "Import...").OnEvent("Click", (*) => ImportConfig())
    g.AddButton("x394 y303 w140", "Restore a backup...").OnEvent("Click", (*) => BackupRestore())

    g.AddLink("x25 y365 w740", AppName " " AppVersion " · "
        . '<a href="https://github.com/' AppRepo '">github.com/' AppRepo '</a>')

    tabs.UseTab()
    sb := g.AddStatusBar("vStatus")
    sb.OnEvent("Click", (*) => ShowBindErrors())
    g.Show("Hide w790 h515")
}

; A list with Add / Edit / Delete beside it. Menu items have no on/off box.
ListTab(g, kind, y, h, cols, widths) {
    lv := g.AddListView("v" ListCtrlName[kind] " x25 y" y " w625 h" h " -Multi +LV0x10000"
        . (kind = "menu" ? "" : " Checked"), cols)
    for i, w in widths
        lv.ModifyCol(i, w)
    lv.OnEvent("DoubleClick", (*) => ListEdit(kind))
    lv.OnEvent("ItemCheck", (ctrl, row, checked) => ListChecked(kind, row, checked))
    ; Del deletes (LVN_KEYDOWN), Enter edits (NM_RETURN).
    lv.OnNotify(-155, (ctrl, lParam) => ListKey(kind, NumGet(lParam, 3 * A_PtrSize, "UShort")))
    lv.OnNotify(-4, (*) => ListEdit(kind))
    g.AddButton("x660 y" y " w105", "&Add...").OnEvent("Click", (*) => ListAdd(kind))
    g.AddButton("x660 y" (y + 30) " w105", "&Edit...").OnEvent("Click", (*) => ListEdit(kind))
    g.AddButton("x660 y" (y + 60) " w105", "&Delete").OnEvent("Click", (*) => ListDelete(kind))
}

; A hotkey box with a Record button and a readable version of what is in it.
HotkeyField(g, name, x, y, labelW := 300) {
    e := g.AddEdit("v" name " x" x " y" y " w140")
    lbl := g.AddText("v" name "Text x" (x + 245) " y" (y + 3) " w" labelW " cGray", "")
    g.AddButton("v" name "Rec x" (x + 148) " y" (y - 1) " w90", "Record...").OnEvent("Click",
        (*) => RecordHotkey(e, lbl, SettingsSave))
    e.OnEvent("Change", (*) => (lbl.Text := HotkeyText(e.Value), SettingsSaveSoon()))
}

SettingsClose() {
    ; A setting typed a moment ago is saved before the window goes.
    SetTimer(SettingsSave, 0)
    SettingsSave()
    SetGui.Hide()
}

; Puts Cfg into the window.
SettingsLoad() {
    g := SetGui
    for kind in ["snippets", "shortcuts", "gestures", "macros"]
        SettingsFill(kind)
    MenuTabLoad()
    g["ClipHotkey"].Value := Setting("clipHotkey")
    g["SnipHotkey"].Value := Setting("snippetHotkey")
    g["MacHotkey"].Value := Setting("macroHotkey")
    for name in ["ClipHotkey", "SnipHotkey", "MacHotkey"]
        g[name "Text"].Text := HotkeyText(g[name].Value)
    g["ClipEnabled"].Value := Setting("clipEnabled")
    g["ClipMax"].Value := Setting("clipMax")
    g["ClipImages"].Value := Setting("clipImages")
    g["ClipPersist"].Value := Setting("clipPersist")
    g["ClipExcluded"].Value := Setting("clipExcluded")
    g["GestEnabled"].Value := Setting("gesturesEnabled")
    g["GestButton"].Value := IndexOf(GestureButtons, Setting("gestureButton"), 1)
    g["Gest8"].Value := Setting("gesture8")
    g["InsertMode"].Value := IndexOf(InsertModes, Setting("insertMode"), 1)
    g["Excluded"].Value := Setting("excluded")
    g["BackupEnabled"].Value := Setting("backupEnabled")
    g["BackupKeep"].Value := Setting("backupKeep")
    AutoTabLoad()
    ComTabLoad()
    StatsFill()
    g["DataPath"].Text := "Saved in " CfgPath (CfgDir = A_ScriptDir ? "  (portable: beside UltraKeys)" : "")
    SettingsSyncGeneral()
    SettingsStatus()
}

SettingsSyncGeneral() {
    SetGui["Startup"].Value := StartupEnabled()
}

IndexOf(arr, value, fallback := 0) {
    for i, v in arr
        if v = value
            return i
    return fallback
}

SettingsSaveSoon() => SetTimer(SettingsSave, -800)

; Reads the option controls back into Cfg; saves and re-binds only if something changed.
SettingsSave(*) {
    g := SetGui
    st := Cfg["settings"]
    m := CurMenu()
    before := JsonDump(st) (m ? m["hotkey"] "|" m["edge"] : "")
    if m {
        m["hotkey"] := Trim(g["MenuHotkey"].Value)
        m["edge"] := MenuEdges[g["MenuEdge"].Value]
    }
    st["clipHotkey"] := Trim(g["ClipHotkey"].Value)
    st["snippetHotkey"] := Trim(g["SnipHotkey"].Value)
    st["macroHotkey"] := Trim(g["MacHotkey"].Value)
    st["clipEnabled"] := g["ClipEnabled"].Value
    n := g["ClipMax"].Value
    st["clipMax"] := IsInteger(n) ? Min(Max(Integer(n), 5), 500) : 50
    st["clipImages"] := g["ClipImages"].Value
    st["clipExcluded"] := Trim(g["ClipExcluded"].Value)
    st["gesturesEnabled"] := g["GestEnabled"].Value
    st["gestureButton"] := GestureButtons[g["GestButton"].Value]
    st["gesture8"] := g["Gest8"].Value
    st["insertMode"] := InsertModes[g["InsertMode"].Value]
    st["excluded"] := Trim(g["Excluded"].Value)
    st["backupEnabled"] := g["BackupEnabled"].Value
    n := g["BackupKeep"].Value
    st["backupKeep"] := IsInteger(n) ? Min(Max(Integer(n), 1), 365) : 14
    AutoTabSave(st)
    ComTabSave(st)
    persist := g["ClipPersist"].Value
    if persist != st["clipPersist"] {
        st["clipPersist"] := persist
        if persist
            ClipSave()
        else
            ClipForgetSaved()
    }
    if JsonDump(st) (m ? m["hotkey"] "|" m["edge"] : "") != before {
        SettingsCommit()
        if st["backupEnabled"]
            SetTimer(BackupRun, -2000)
    }
}

SettingsCommit() {
    SaveConfig()
    ApplyBindings()
    if SetGui
        SettingsStatus()
}

SettingsStatus(note := "") {
    if !SetGui
        return
    if BindErrors.Length {
        text := "⚠ " BindErrors[1] (BindErrors.Length > 1 ? "  (+" BindErrors.Length - 1 " more - click)" : "")
    } else if note != "" {
        text := note
    } else {
        items := 0
        for m in Cfg["menus"]
            items += m["items"].Length
        text := Cfg["snippets"].Length " snippets · " Cfg["shortcuts"].Length " shortcuts · "
            . Cfg["menus"].Length (Cfg["menus"].Length = 1 ? " menu" : " menus") " (" items " items) · "
            . Plural(Cfg["macros"].Length, "macro") " · gestures " (Setting("gesturesEnabled") ? "on" : "off") (A_IsSuspended ? " · PAUSED (tray menu > Pause)" : " · all saved")
    }
    SetGui["Status"].SetText("  " text)
}

ShowBindErrors() {
    if !BindErrors.Length
        return
    text := ""
    for e in BindErrors
        text .= "• " e "`n"
    MsgBox("These could not be turned on:`n`n" text "`nA hotkey may be mistyped, or already taken by "
        . "another item.", AppName, "Icon! Owner" SetGui.Hwnd)
}

; --- Menus -------------------------------------------------------------------

CurMenu() => Cfg["menus"].Length ? Cfg["menus"][Min(Max(SetMenuIdx, 1), Cfg["menus"].Length)] : ""

MenuTabLoad() {
    global SetMenuIdx
    g := SetGui
    names := []
    for m in Cfg["menus"]
        names.Push(m["name"])
    SetMenuIdx := Min(Max(SetMenuIdx, 1), Max(names.Length, 1))
    g["MenuPick"].Delete()
    g["MenuPick"].Add(names)
    m := CurMenu()
    if m
        g["MenuPick"].Value := SetMenuIdx
    for name in ["MenuPick", "MenuHotkey", "MenuHotkeyRec", "MenuEdge"]
        g[name].Enabled := m != ""
    g["MenuHotkey"].Value := m ? m["hotkey"] : ""
    g["MenuHotkeyText"].Text := HotkeyText(g["MenuHotkey"].Value)
    g["MenuEdge"].Value := m ? IndexOf(MenuEdges, m["edge"], 1) : 1
    SettingsFill("menu")
}

MenuPicked() {
    global SetMenuIdx
    ; What was typed for the menu shown so far is saved to that menu first.
    SetTimer(SettingsSave, 0)
    SettingsSave()
    SetMenuIdx := SetGui["MenuPick"].Value
    MenuTabLoad()
}

MenuAskName(prompt, default := "", except := "") {
    loop {
        r := InputBox(prompt, AppName, "w320 h130", default)
        if r.Result != "OK"
            return ""
        name := Trim(r.Value)
        if name = ""
            continue
        m := MenuByName(name)
        if !m || m == except
            return name
        MsgBox("There is already a menu called '" name "'.", AppName, "Icon! Owner" SetGui.Hwnd)
        default := name
    }
}

MenuNew() {
    global SetMenuIdx
    SettingsSave()
    if (name := MenuAskName("Name of the new menu:")) = ""
        return
    Cfg["menus"].Push(Map("name", name, "hotkey", "", "edge", "", "items", []))
    SetMenuIdx := Cfg["menus"].Length
    SettingsCommit()
    MenuTabLoad()
}

MenuRename() {
    if !(m := CurMenu())
        return
    old := m["name"]
    if (name := MenuAskName("New name for the menu '" old "':", old, m)) = "" || name == old
        return
    m["name"] := name
    ; Actions that open this menu follow the new name.
    for kind in ["snippets", "shortcuts", "gestures"]
        MenuRenameRefs(Cfg[kind], old, name)
    for each in Cfg["menus"]
        MenuRenameRefs(each["items"], old, name)
    SettingsCommit()
    MenuTabLoad()
}

MenuRenameRefs(items, old, new) {
    for it in items
        if it.Get("type", "") = "app" && it.Get("value", "") = "menu:" old
            it["value"] := "menu:" new
}

MenuDelete() {
    if !(m := CurMenu())
        return
    if Cfg["menus"].Length = 1
        return MsgBox("Keep at least one menu; you can empty it instead.", AppName, "Iconi Owner" SetGui.Hwnd)
    if MsgBox("Delete the menu '" m["name"] "' and its " m["items"].Length " items?", AppName,
        "YesNo Icon? Owner" SetGui.Hwnd) != "Yes"
        return
    Cfg["menus"].RemoveAt(SetMenuIdx)
    SettingsCommit()
    MenuTabLoad()
}

MenuAddSeparator() {
    if !CurMenu()
        return
    items := CurMenu()["items"]
    i := ListSelected("menu")
    at := i ? i + 1 : items.Length + 1
    items.InsertAt(at, NewItem("menu", "name", "-", "type", "", "group", i ? items[i]["group"] : ""))
    SettingsCommit()
    SettingsFill("menu", at)
}

MenuMove(step) {
    if !CurMenu()
        return
    items := CurMenu()["items"]
    i := ListSelected("menu")
    j := i + step
    if !i || j < 1 || j > items.Length
        return
    item := items[i]
    items[i] := items[j]
    items[j] := item
    SettingsCommit()
    SettingsFill("menu", j)
}

; --- Lists -----------------------------------------------------------------

ListArr(kind) {
    if kind != "menu"
        return Cfg[kind]
    m := CurMenu()
    return m ? m["items"] : []
}

WhereText(it) {
    if ContextKey(it) = ""
        return ""
    return (it["appsMode"] = "only" ? "only " : "not ") it["apps"]
}

ListColumns(kind, it) {
    summary := it.Get("type", "") = "text" && kind = "snippets" ? Preview(it.Get("value", ""), 90)
        : ActionSummary(it.Get("type", ""), it.Get("value", ""))
    switch kind {
        case "snippets":
            opts := ""
            for pair in [["instant", "instant"], ["case", "case"], ["inWord", "in words"], ["keepTyped", "keeps typed"], ["sendKeys", "keys"]]
                if it.Get(pair[1], 0) && (pair[1] != "sendKeys" || it["type"] = "text")
                    opts .= (opts = "" ? "" : ", ") pair[2]
            if it.Get("type", "") = "text" && FillHasFields(it.Get("value", ""))
                opts .= (opts = "" ? "" : ", ") "form"
            return [it.Get("abbr", ""), summary, opts, WhereText(it)]
        case "shortcuts":
            return [HotkeyText(it.Get("hotkey", "")), it.Get("name", ""), summary, WhereText(it)]
        case "menu":
            if it.Get("name", "") = "-"
                return ["――――――――", it.Get("group", ""), "", ""]
            if it.Get("expand", 0) && it["type"] = "run"
                summary .= "  (lists files)"
            return [it.Get("name", ""), it.Get("group", ""), summary, WhereText(it)]
        case "gestures":
            gs := GestureNormalize(it.Get("gesture", ""))
            return [GestureArrows(gs) "  " gs, it.Get("name", ""), summary, WhereText(it)]
        case "macros": return [it["name"], HotkeyText(it["hotkey"]), MacStepsLabel(it), WhereText(it)]
    }
}

SettingsFill(kind, selectIdx := 0) {
    global SetFilling
    lv := SetGui[ListCtrlName[kind]]
    filter := kind = "snippets" ? Trim(SetGui["SnipFilter"].Value) : ""
    SetFilling := true
    lv.Opt("-Redraw")
    lv.Delete()
    rows := []
    for i, item in ListArr(kind) {
        cols := ListColumns(kind, item)
        if filter != "" && !InStr(cols[1] " " cols[2] " " item.Get("name", "") " " item.Get("value", ""), filter)
            continue
        rows.Push(i)
        lv.Add(kind != "menu" && item.Get("enabled", 1) ? "Check" : "", cols*)
        if i = selectIdx
            lv.Modify(rows.Length, "Select Focus Vis")
    }
    SetRows[kind] := rows
    lv.Opt("+Redraw")
    SetFilling := false
    if kind = "snippets"
        SetGui["SnipCount"].Text := (filter != "" ? rows.Length " of " : "") Cfg["snippets"].Length " snippets"
}

ListSelected(kind) {
    row := SetGui[ListCtrlName[kind]].GetNext(0)
    return row && row <= SetRows[kind].Length ? SetRows[kind][row] : 0
}

ListChecked(kind, row, checked) {
    if SetFilling || kind = "menu" || row > SetRows[kind].Length
        return
    item := ListArr(kind)[SetRows[kind][row]]
    if item["enabled"] = (checked ? 1 : 0)
        return
    item["enabled"] := checked ? 1 : 0
    SettingsCommit()
}

ListKey(kind, vk) {
    if vk = 0x2E        ; Del
        ListDelete(kind)
}

ListAdd(kind) {
    if kind = "menu" && !CurMenu()
        return
    if kind = "macros"
        return MacEditor(0)
    ItemEditor(kind, 0)
}

ListEdit(kind) {
    if !(i := ListSelected(kind))
        return
    if kind = "menu" && ListArr("menu")[i].Get("name", "") = "-"
        return
    if kind = "macros"
        return MacEditor(i)
    ItemEditor(kind, i)
}

ListDelete(kind) {
    if !(i := ListSelected(kind))
        return
    arr := ListArr(kind)
    cols := ListColumns(kind, arr[i])
    if kind != "menu" || arr[i].Get("name", "") != "-" {
        uses := kind = "macros" ? MacUses(arr[i]) : 0
        if MsgBox("Delete " (cols[1] != "" ? "'" cols[1] "'" : "this item") "?"
            . (uses ? "`n`n" Plural(uses, "item") " of yours played it and will do nothing." : ""), AppName,
            "YesNo Icon? Owner" SetGui.Hwnd) != "Yes"
            return
    }
    arr.RemoveAt(i)
    SettingsCommit()
    SettingsFill(kind, Min(i, arr.Length))
}

; --- The item editor -----------------------------------------------------------

EditorOpen(title) {
    SetGui.Opt("+Disabled")
    d := Gui("+Owner" SetGui.Hwnd " -MinimizeBox", title)
    d.SetFont("s9", "Segoe UI")
    d.OnEvent("Close", (*) => EditorClose(d))
    d.OnEvent("Escape", (*) => EditorClose(d))
    return d
}

EditorClose(d) {
    global GesturePad := ""
    SetGui.Opt("-Disabled")
    d.Destroy()
    try WinActivate(SetGui)
}

EditorButtons(d, onSave) {
    ok := d.AddButton("xm y+16 w90 Default", "OK")
    ok.OnEvent("Click", onSave)
    cancel := d.AddButton("x+8 yp w90", "Cancel")
    cancel.OnEvent("Click", (*) => EditorClose(d))
    return [ok, cancel]
}

EditorError(d, msg) => MsgBox(msg, d.Title, "Icon! Owner" d.Hwnd)

; The "works in" part of an editor. key(): the rule, for ContextKey comparisons;
; problem(): what is wrong with it, "" for nothing.
WhereFields(d, item, label) {
    d.AddText("xm y+14", label)
    ddl := d.AddDropDownList("xm w170 AltSubmit", AppsModeNames)
    ddl.Value := IndexOf(AppsModes, item["appsMode"], 1)
    apps := d.AddEdit("x+8 yp w282", item["apps"])
    pick := d.AddButton("x+8 yp-1 w92", "Running...")
    d.AddText("xm w560 cGray", "Program names (chrome, excel.exe) or words from window titles, comma-separated.")
    Enable(*) {
        apps.Enabled := pick.Enabled := ddl.Value > 1
    }
    ddl.OnEvent("Change", Enable)
    pick.OnEvent("Click", (*) => RunningProgramsMenu((n) => AppendApp(apps, n)))
    Enable()
    mode := (*) => AppsModes[ddl.Value]
    list := (*) => ddl.Value = 1 ? "" : Trim(apps.Value)
    return {mode: mode, list: list,
        key: (*) => ContextKey(Map("appsMode", mode(), "apps", list())),
        problem: (*) => ddl.Value > 1 && list() = "" ? "List the programs it works in, or choose All programs." : ""}
}

; Why an item can't have this hotkey, "" when it can. ctx: its "works in" rule;
; self: the item, which may keep the hotkey it has.
HotkeyProblem(k, ctx, self) {
    try Hotkey("$" RegExReplace(k, "^[~*$]+"), (*) => 0, "Off")
    catch as err
        return "'" k "' is not a hotkey UltraKeys understands (" err.Message ")."
    for o in Cfg["shortcuts"]
        if o != self && o["hotkey"] = k && ContextKey(o) = ctx
            return HotkeyText(k) " is already used by '" o["name"] "'."
    for o in Cfg["macros"]
        if o != self && o["hotkey"] = k && ContextKey(o) = ctx
            return HotkeyText(k) " already plays the macro '" o["name"] "'."
    if ctx = "" {
        for s, what in Map("clipHotkey", "opens clipboard history", "snippetHotkey", "opens the snippet list",
            "macroHotkey", "records a macro")
            if Setting(s) = k
                return HotkeyText(k) " already " what "."
        for m in Cfg["menus"]
            if m["hotkey"] = k
                return HotkeyText(k) " already opens the menu '" m["name"] "'."
    }
    return ""
}

; One editor for all lists but macros: the trigger (abbreviation, hotkey, gesture or
; submenu), a name, where it works, and the action.
ItemEditor(kind, idx) {
    global GesturePad
    arr := ListArr(kind)
    item := idx ? arr[idx] : ItemDefaults(kind)
    what := Map("snippets", "snippet", "shortcuts", "shortcut", "menu", "menu item", "gestures", "gesture")[kind]
    d := EditorOpen((idx ? "Edit " : "New ") what)

    ; --- Trigger
    switch kind {
        case "snippets":
            d.AddText("xm", "Abbreviation - what you type:")
            key := d.AddEdit("xm w250", item["abbr"])
            inst := d.AddCheckbox("xm y+10 w275 Checked" item["instant"], "Fire at once (no space or Enter needed)")
            cas := d.AddCheckbox("x+10 yp w275 Checked" item["case"], "Case-sensitive")
            inw := d.AddCheckbox("xm y+6 w275 Checked" item["inWord"], "Also inside words (for abbreviations like `;date)")
            keep := d.AddCheckbox("x+10 yp w275 Checked" item["keepTyped"], "Keep the abbreviation, add after it")
        case "shortcuts":
            d.AddText("xm", "Hotkey:")
            key := d.AddEdit("xm w200", item["hotkey"])
            rec := d.AddButton("x+8 yp-1 w90", "Record...")
            keyText := d.AddText("x+10 yp+4 w250 cGray", HotkeyText(key.Value))
            rec.OnEvent("Click", (*) => RecordHotkey(key, keyText))
            key.OnEvent("Change", (*) => keyText.Text := HotkeyText(key.Value))
            d.AddText("xm w560 cGray", "Record, then press the keys - or type them in AutoHotkey syntax: ^ Ctrl, ! Alt, "
                . "+ Shift, # Win. Examples: ^!n, #F2, XButton1, MButton.")
        case "gestures":
            d.AddText("xm w560", "Gesture - moves separated by spaces: U D L R, and UL UR DL DR for diagonals:")
            key := d.AddEdit("xm w200", GestureNormalize(item["gesture"]))
            keyText := d.AddText("x+10 yp+3 w340", "")
            pad := d.AddText("xm y+10 w560 h90 Border Center 0x200 0x100 BackgroundWhite",
                "Or draw it here: hold the left mouse button and move")
            ShowArrows(key.Value)
            key.OnEvent("Change", (*) => ShowArrows(GestureNormalize(key.Value)))
            GesturePad := {hwnd: pad.Hwnd, done: (path) => (key.Value := path, ShowArrows(path)), move: ShowArrows}
        case "menu":
            d.AddText("xm", "Submenu - optional:")
            d.AddText("x300 yp", "Icon - optional (a file, or file,number):")
            key := d.AddEdit("xm w250", item["group"])
            icon := d.AddEdit("x300 yp w172", item["icon"])
            iconBrowse := d.AddButton("x+8 yp-1 w80", "Browse...")
            iconBrowse.OnEvent("Click", (*) => BrowseIcon())
    }

    ; --- Name and where it works
    d.AddText("xm y+14", kind = "snippets" ? "Description - optional, shown in lists:" : "Name:")
    name := d.AddEdit("xm w560", item["name"])
    where := WhereFields(d, item, "Works in:")

    ; --- Action
    d.AddText("xm y+14", "Action:")
    typeDdl := d.AddDropDownList("xm w300 AltSubmit", ActionTypeNames)
    opt := d.AddCheckbox("x+12 yp+3 w248", "")
    hint := d.AddText("xm y+10 w460 r2 cGray", "")
    addField := d.AddButton("x+8 yp w92", "Add field...")
    ; The value box changes with the action: one line, several lines, or a list.
    line := d.AddEdit("xm y+6 w462")
    line.GetPos(&vx, &vy)
    browse := d.AddButton("x+8 yp-1 w90", "Browse...")
    textBox := d.AddEdit("x" vx " y" vy " w560 r8 WantTab")
    addField.OnEvent("Click", (*) => AddFieldMenu(textBox))
    cmd := d.AddDropDownList("x" vx " y" vy " w320 AltSubmit")
    btns := EditorButtons(d, Save)
    dlgSize := ""

    curType := item["type"] != "" ? item["type"] : (kind = "snippets" ? "text" : "run")
    typeDdl.Value := IndexOf(ActionTypes, curType, 1)
    value := item["value"]
    switch curType {
        case "text": textBox.Value := value
        case "window", "macro", "app": ; set by ShowType
        default: line.Value := value
    }
    typeDdl.OnEvent("Change", (*) => ShowType())
    browse.OnEvent("Click", (*) => BrowseTarget())
    ShowType(value)
    d.Show(dlgSize)
    (kind = "menu" ? name : key).Focus()

    ShowType(initial := "") {
        t := ActionTypes[typeDdl.Value]
        line.Visible := t = "run" || t = "keys"
        browse.Visible := t = "run"
        textBox.Visible := addField.Visible := t = "text"
        hint.Move(, , t = "text" ? 460 : 560)
        cmd.Visible := t = "window" || t = "macro" || t = "app"
        if cmd.Visible {
            lists := t = "window" ? [WindowCmds, WindowCmdNames] : t = "macro" ? MacroList() : AppCmdList()
            cmd.Delete()
            cmd.Add(lists[2])
            ; "menu" (0.1.0) meant the first menu.
            cmd.Value := IndexOf(lists[1], initial = "menu" && Cfg["menus"].Length ? "menu:" Cfg["menus"][1]["name"] : initial,
                ; A deleted macro shows as none rather than as some other one.
                t = "macro" && (initial != "" || !lists[1].Length) ? 0 : 1)
        }
        if t = "text" {
            opt.Text := "{Enter}, {Tab} and the like are keys"
            opt.Value := item["sendKeys"]
        } else if t = "run" && kind = "menu" {
            opt.Text := "A folder opens as a submenu of its files"
            opt.Value := item["expand"]
        }
        opt.Visible := t = "text" || (t = "run" && kind = "menu")
        hint.Text := Map(
            "run", "A program, file, folder or web address, with arguments if needed. %USERPROFILE% and the like work, "
                . "and so do {selection}, {clipboard} and {date} - URL-encoded in a web address.",
            "text", "Variables: {date} {time} {date:yyyy-MM-dd} {clipboard} {selection} {cursor}. "
                . "Add field puts in boxes, lists and dates to fill in when it's inserted.",
            "keys", "AutoHotkey Send syntax: ^c is Ctrl+C, !{Left} Alt+Left, #d Win+D, {F5}, {Enter}, {Tab 3}.",
            "window", "Acts on the active window" (kind = "gestures" ? " - for a gesture, the one you drew on." : "."),
            "macro", Cfg["macros"].Length ? "Macros are recorded and edited on the Macros tab."
                : "There are no macros yet. Record one on the Macros tab first.",
            "app", "")[t]
        ; OK and Cancel go under whichever value box shows, and the dialog fits them.
        shown := textBox.Visible ? textBox : cmd.Visible ? cmd : line
        shown.GetPos(, &cy, , &ch)
        btns[1].Move(, cy + ch + 16)
        btns[2].Move(, cy + ch + 16)
        btns[1].GetPos(, , , &bh)
        dlgSize := "w" (560 + 2 * d.MarginX) " h" (cy + ch + 16 + bh + d.MarginY)
        if DllCall("IsWindowVisible", "Ptr", d.Hwnd)
            d.Show(dlgSize)
    }

    BrowseIcon() {
        f := FileSelect(3, , "Choose an icon, program or DLL", "Icons (*.ico; *.exe; *.dll)")
        if f != ""
            icon.Value := f
    }

    ShowArrows(path) {
        keyText.Text := GestureArrows(path) (GestureHasDiagonal(path) && !Setting("gesture8")
            ? "   (diagonals need 8 directions on)" : "")
    }

    BrowseTarget() {
        f := FileSelect(3, , "Choose a program or file")
        if f != ""
            line.Value := InStr(f, " ") ? '"' f '"' : f
    }

    Save(*) {
        t := ActionTypes[typeDdl.Value]
        k := Trim(key.Value)
        if (why := where.problem()) != ""
            return EditorError(d, why)
        ctx := where.key()

        switch kind {
            case "snippets":
                a := key.Value
                if Trim(a) = ""
                    return EditorError(d, "Type the abbreviation.")
                if a != Trim(a) || RegExMatch(a, "[\r\n\t]")
                    return EditorError(d, "An abbreviation can't start or end with a space, or hold a tab or line break.")
                if StrLen(a) > 40
                    return EditorError(d, "An abbreviation can be at most 40 characters long.")
            case "shortcuts":
                if k = ""
                    return EditorError(d, "Set the hotkey: click Record and press it, or type it.")
                if (why := HotkeyProblem(k, ctx, item)) != ""
                    return EditorError(d, why)
            case "gestures":
                k := GestureNormalize(k)
                if k = ""
                    return EditorError(d, "Type the gesture as moves (U, D, L, R - for example D R), or draw it.")
                for i, o in Cfg["gestures"]
                    if i != idx && GestureNormalize(o["gesture"]) == k && ContextKey(o) = ctx
                        return EditorError(d, GestureArrows(k) " is already used by '" o["name"] "'.")
        }
        n := Trim(name.Value)
        if kind = "menu" && n = ""
            return EditorError(d, "Give the menu item a name.")
        if kind = "menu" && n = "-"
            return EditorError(d, "Use Add separator for a separator.")
        switch t {
            case "text": v := NormalizeNewlines(textBox.Value)
            case "window": v := WindowCmds[cmd.Value]
            case "macro": v := cmd.Value ? MacroList()[1][cmd.Value] : ""
            case "app": v := AppCmdList()[1][cmd.Value]
            default: v := Trim(line.Value)
        }
        if v = ""
            return EditorError(d, t = "text" ? "Type the text to insert." : t = "run" ? "Type or browse for what to run."
                : t = "macro" ? "Choose a macro. They are recorded on the Macros tab." : "Type the keys to send.")
        if n = "" && kind != "snippets"
            n := cmd.Visible ? ActionSummary(t, v) : Preview(v, 40)

        it := idx ? item : ItemDefaults(kind)
        switch kind {
            case "snippets":
                it["abbr"] := key.Value
                it["instant"] := inst.Value, it["case"] := cas.Value, it["inWord"] := inw.Value, it["keepTyped"] := keep.Value
            case "shortcuts": it["hotkey"] := k
            case "gestures": it["gesture"] := k
            case "menu":
                it["group"] := k
                it["icon"] := Trim(icon.Value)
                it["expand"] := t = "run" ? opt.Value : 0
        }
        it["name"] := n
        it["type"] := t
        it["value"] := v
        it["sendKeys"] := t = "text" ? opt.Value : 0
        it["appsMode"] := where.mode()
        it["apps"] := where.list()
        if !idx {
            ; A new menu item goes below the selected one.
            if kind = "menu" && (sel := ListSelected("menu")) {
                arr.InsertAt(sel + 1, it)
                idx := sel + 1
            } else {
                arr.Push(it)
                idx := arr.Length
            }
        }
        EditorClose(d)
        SettingsCommit()
        if kind = "snippets"
            SetGui["SnipFilter"].Value := ""
        SettingsFill(kind, idx)
    }
}

; The gesture editor's drawing pad: a left-button press on it is followed like
; a gesture, and the moves go into the gesture box.
GesturePadMsg(wParam, lParam, msg, hwnd) {
    if !GesturePad || hwnd != GesturePad.hwnd
        return
    path := GestureTrack("LButton", GesturePad.move)
    if path != "" && GesturePad
        GesturePad.done.Call(path)
    return 0
}

; Waits for one key combination and puts it in editCtrl. All UltraKeys hotkeys
; are paused meanwhile, so recording one that is already in use doesn't fire it.
RecordHotkey(editCtrl, labelCtrl, onDone := "") {
    static busy := false
    if busy
        return
    busy := true
    was := A_IsSuspended
    Suspend(true)
    old := labelCtrl.Text
    labelCtrl.Text := "Press the keys now... (Esc cancels)"
    ih := InputHook("L0 T8")
    ih.KeyOpt("{All}", "ES")
    ih.KeyOpt("{LCtrl}{RCtrl}{LAlt}{RAlt}{LShift}{RShift}{LWin}{RWin}", "-E")
    ih.Start()
    ih.Wait()
    mods := (GetKeyState("LWin", "P") || GetKeyState("RWin", "P") ? "#" : "")
        . (GetKeyState("Ctrl", "P") ? "^" : "") (GetKeyState("Alt", "P") ? "!" : "") (GetKeyState("Shift", "P") ? "+" : "")
    Suspend(was)
    busy := false
    if ih.EndReason != "EndKey" || (ih.EndKey = "Escape" && mods = "") {
        labelCtrl.Text := old
        return
    }
    editCtrl.Value := mods ih.EndKey
    labelCtrl.Text := HotkeyText(editCtrl.Value)
    if onDone
        onDone()
}

; --- Helpers ---------------------------------------------------------------------

; A menu of the programs with windows open now; picking one calls onPick(name).
RunningProgramsMenu(onPick) {
    names := Map()
    for hwnd in WinGetList() {
        try {
            if WinGetTitle(hwnd) = "" || WinGetPID(hwnd) = ProcessExist()
                continue
            names[StrLower(RegExReplace(WinGetProcessName(hwnd), "i)\.exe$"))] := true
        }
    }
    m := Menu()
    for exe in names
        if exe != "explorer"
            m.Add(exe, ((n, *) => onPick(n)).Bind(exe))
    if !names.Count
        m.Add("(no programs found)", (*) => 0)
    m.Show()
}

AppendApp(ctrl, name) {
    for n in ParseApps(ctrl.Value)
        if n = name
            return
    ctrl.Value := Trim(ctrl.Value) = "" ? name : RTrim(ctrl.Value, ", ") ", " name
}

ExportConfig() {
    path := FileSelect("S16", "UltraKeys-setup.json", "Export your UltraKeys setup", "JSON (*.json)")
    if path = ""
        return
    if !RegExMatch(path, "i)\.json$")
        path .= ".json"
    try {
        if FileExist(path)
            FileDelete(path)
        FileAppend(JsonDump(Cfg), path, "UTF-8-RAW")
        SettingsStatus("Exported to " path)
    } catch as err {
        MsgBox("Could not export:`n" err.Message, AppName, "IconX Owner" SetGui.Hwnd)
    }
}

ImportConfig() {
    global Cfg
    path := FileSelect(1, , "Import an UltraKeys setup", "JSON (*.json)")
    if path = ""
        return
    try {
        incoming := ConfigFromFile(path, &hadTypos)
    } catch as err {
        MsgBox("Could not read " path ":`n" err.Message, AppName, "IconX Owner" SetGui.Hwnd)
        return
    }
    menuItems := 0
    for m in incoming["menus"]
        menuItems += m["items"].Length
    counts := incoming["snippets"].Length " snippets, " incoming["shortcuts"].Length " shortcuts, "
        . incoming["menus"].Length " menus (" menuItems " items), " incoming["gestures"].Length " gestures, "
        . Plural(incoming["macros"].Length, "macro") " and " incoming["autocorrect"].Length " typos"
    answer := MsgBox("The file has " counts ".`n`nYes: add them to what you have (a menu with the same name as one of "
        . "yours gets its items added).`nNo: replace your whole setup (settings included) with it.", AppName,
        "YesNoCancel Icon? Owner" SetGui.Hwnd)
    if answer = "Cancel"
        return
    if answer = "Yes" {
        for kind in ["snippets", "shortcuts", "gestures", "macros"]
            for item in incoming[kind]
                Cfg[kind].Push(item)
        for m in incoming["menus"] {
            if mine := MenuByName(m["name"]) {
                for item in m["items"]
                    mine["items"].Push(item)
            } else {
                Cfg["menus"].Push(m)
            }
        }
        for p in incoming["clipPins"]
            Cfg["clipPins"].Push(p)
        ; A file from before auto-correct would bring back typos someone deleted.
        for t in (hadTypos ? incoming["autocorrect"] : [])
            if !TypoIndex(t["typo"])
                Cfg["autocorrect"].Push(t)
        ; Items copied from this same setup come in with ids it already has.
        UniqueIds(Cfg)
    } else {
        Cfg := incoming
    }
    SettingsCommit()
    SettingsLoad()
    SettingsStatus("Imported " counts ".")
}

; A setup read from a file and filled in like config.json; throws if it isn't one.
; hadTypos: whether the file had a typo list of its own.
ConfigFromFile(path, &hadTypos := false) {
    c := JsonLoad(FileRead(path, "UTF-8"))
    if !(c is Map)
        throw ValueError("it does not hold an UltraKeys setup")
    hadTypos := c.Has("autocorrect")
    NormalizeConfig(c)
    return c
}
