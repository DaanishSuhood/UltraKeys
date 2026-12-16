; ============================================================================
;  Usage statistics
; ============================================================================
; How often each snippet, shortcut, menu item, gesture and macro is used, by its id
; (see lib\Config.ahk), how much typing the text saved, and how many typos and
; sums were fixed. Kept in stats.json beside config.json, not in it: it changes
; all the time, and an export or a backup of the setup shouldn't carry it.
;   since    yyyyMMddHHmmss, when counting started (or was last reset)
;   items    {id: {count, saved, last}}    saved: characters, last: yyyyMMddHHmmss
;   typos    {typo: count}
;   calc     count
;   complete {count, saved}                suggested words taken (lib\Complete.ahk)
; Written a little after a change and when UltraKeys exits. Items deleted from
; the setup drop out the next time it is written.

Stats := Map()
StatsDirty := false
StatsShowUnused := false

StatsPath() => CfgDir "\stats.json"

StatsLoad() {
    global Stats
    s := ""
    try s := JsonLoad(FileRead(StatsPath(), "UTF-8"))
    Stats := s is Map ? s : Map()
    if !Stats.Has("since") || Stats["since"] is Object
        Stats["since"] := A_Now
    for k in ["items", "typos"]
        if !Stats.Has(k) || !(Stats[k] is Map)
            Stats[k] := Map()
    if !Stats.Has("calc") || !IsInteger(Stats["calc"])
        Stats["calc"] := 0
    if !Stats.Has("complete") || !(Stats["complete"] is Map)
        Stats["complete"] := Map()
}

; An item was used; saved is the typing it spared (text snippets).
StatsItem(item, saved := 0) {
    id := item.Get("id", "")
    if id = "" || !Stats.Count
        return
    items := Stats["items"]
    if !items.Has(id) || !(items[id] is Map)
        items[id] := Map("count", 0, "saved", 0, "last", "")
    e := items[id]
    e["count"] := StatsNum(e, "count") + 1
    e["saved"] := StatsNum(e, "saved") + Max(0, saved)
    e["last"] := A_Now
    StatsChanged()
}

StatsTypo(typo) {
    if !Stats.Count
        return
    t := Stats["typos"]
    t[typo] := (t.Has(typo) && IsInteger(t[typo]) ? t[typo] : 0) + 1
    StatsChanged()
}

StatsCalc() {
    if !Stats.Count
        return
    Stats["calc"] += 1
    StatsChanged()
}

; A suggested word was taken; saved is the rest of it, less the key that took it.
StatsComplete(saved) {
    if !Stats.Count
        return
    c := Stats["complete"]
    c["count"] := StatsNum(c, "count") + 1
    c["saved"] := StatsNum(c, "saved") + Max(0, saved)
    StatsChanged()
}

StatsNum(m, key) => m.Has(key) && IsInteger(m[key]) ? Integer(m[key]) : 0

StatsChanged() {
    global StatsDirty := true
    SetTimer(StatsSave, -30000)
    if SetGui && DllCall("IsWindowVisible", "Ptr", SetGui.Hwnd) && SetGui["Tabs"].Text = "Statistics"
        SetTimer(StatsFill, -300)
}

StatsSave() {
    global StatsDirty
    if !StatsDirty
        return
    ; Only what the setup still has.
    live := Map()
    for item in AllItems()
        live[item["id"]] := true
    items := Map()
    for id, e in Stats["items"]
        if live.Has(id)
            items[id] := e
    Stats["items"] := items
    typos := Map()
    for t in Cfg["autocorrect"]
        if Stats["typos"].Has(t["typo"])
            typos[t["typo"]] := Stats["typos"][t["typo"]]
    Stats["typos"] := typos
    try {
        WriteWhole(StatsPath(), JsonDump(Stats))
        StatsDirty := false
    }
}

StatsReset() {
    global Stats := Map(), StatsDirty := true
    Stats["since"] := A_Now
    Stats["items"] := Map(), Stats["typos"] := Map(), Stats["calc"] := 0, Stats["complete"] := Map()
    StatsSave()
}

; --- The Statistics tab ---------------------------------------------------------

StatsTabBuild(g) {
    g.AddText("vStatsSummary x25 y45 w740 h36", "")
    lv := g.AddListView("vStatsList x25 y90 w625 h340 -Multi +LV0x10000",
        ["Item", "Kind", "Times used", "Typing saved", "Last used"])
    for i, w in [235, 85, 75, 85, 120]
        lv.ModifyCol(i, w)
    lv.ModifyCol(3, "Integer")
    lv.ModifyCol(4, "Integer")
    g.AddButton("x660 y90 w105", "Refresh").OnEvent("Click", (*) => StatsFill())
    g.AddButton("x660 y120 w105", "Reset...").OnEvent("Click", (*) => StatsAskReset())
    g.AddCheckbox("vStatsUnused x25 y440", "Also list what was never used").OnEvent("Click",
        (*) => (StatsShowUnusedSet(SetGui["StatsUnused"].Value), StatsFill()))
    g.AddText("x300 y441 w465 cGray", "Typing saved: the characters inserted, less the abbreviation typed.")
}

StatsShowUnusedSet(on) {
    global StatsShowUnused := on
}

StatsAskReset() {
    if MsgBox("Set every count back to zero?", AppName, "YesNo Icon? Owner" SetGui.Hwnd) != "Yes"
        return
    StatsReset()
    StatsFill()
}

; One row per item: [label, kind, count, saved, last].
StatsRows() {
    rows := []
    kinds := [["snippets", "Snippet"], ["shortcuts", "Shortcut"], ["gestures", "Gesture"], ["macros", "Macro"]]
    for k in kinds
        for item in Cfg[k[1]]
            rows.Push(StatsRow(item, k[2], StatsLabel(k[1], item)))
    for m in Cfg["menus"]
        for item in m["items"]
            if item.Get("name", "") != "-"
                rows.Push(StatsRow(item, "Menu item", m["name"] " > " item["name"]))
    for t in Cfg["autocorrect"] {
        n := Stats["typos"].Get(t["typo"], 0)
        rows.Push([t["typo"] " → " t["fix"], "Typo", IsInteger(n) ? Integer(n) : 0, 0, ""])
    }
    return rows
}

StatsRow(item, kind, label) {
    e := Stats["items"].Get(item["id"], Map())
    if !(e is Map)
        e := Map()
    return [label, kind, StatsNum(e, "count"), StatsNum(e, "saved"), e.Get("last", "")]
}

StatsLabel(kind, item) {
    name := item.Get("name", "")
    switch kind {
        case "snippets":
            what := name != "" ? name : item.Get("type", "text") = "text" ? Preview(item.Get("value", ""), 40)
                : ActionSummary(item["type"], item["value"])
            return item["abbr"] "  -  " what
        case "shortcuts": return HotkeyText(item["hotkey"]) "  -  " name
        case "gestures": return GestureArrows(GestureNormalize(item["gesture"])) "  " name
    }
    return name
}

StatsFill() {
    if !SetGui
        return
    rows := StatsRows()
    uses := 0, saved := 0, fixes := 0, plays := 0
    for r in rows {
        if r[2] = "Typo"
            fixes += r[3]
        ; Counted apart: the shortcut or menu item that plays one counts as well.
        else if r[2] = "Macro"
            plays += r[3]
        else
            uses += r[3], saved += r[4]
    }
    ; Most used first; on a tie typos come after the rest (there are many of
    ; them), then by name.
    order := []
    loop rows.Length
        if rows[A_Index][3] || StatsShowUnused
            order.Push(A_Index)
    order := SortIdx(order, (a, b) => rows[b][3] - rows[a][3]
        || (rows[a][2] = "Typo") - (rows[b][2] = "Typo") || StrCompare(rows[a][1], rows[b][1]))

    lv := SetGui["StatsList"]
    lv.Opt("-Redraw")
    lv.Delete()
    for i in order {
        r := rows[i]
        lv.Add("", r[1], r[2], r[3], r[2] = "Typo" ? "" : r[4], r[5] != "" ? FormatTime(r[5], "d MMM yyyy HH:mm") : "")
    }
    lv.Opt("+Redraw")

    calc := Stats.Count ? Stats["calc"] : 0
    comp := Stats.Get("complete", Map())
    SetGui["StatsSummary"].Text := "Since " FormatTime(Stats.Get("since", A_Now), "d MMMM yyyy") ": "
        . Plural(uses, "use") " of your snippets, shortcuts, menus and gestures, saving about "
        . Plural(saved, "keystroke") ".`n" Plural(fixes, "typo") " fixed and " Plural(calc, "sum") " worked out. "
        . Plural(StatsNum(comp, "count"), "suggested word") " taken, saving about " Plural(StatsNum(comp, "saved"), "keystroke") ". "
        . Plural(plays, "macro") " played."
    SetGui["StatsUnused"].Value := StatsShowUnused
}

; 1 use, 2 uses, 1,234 uses
Plural(n, word) => Thousands(n) " " word (n = 1 ? "" : "s")

Thousands(n) {
    s := String(n)
    while RegExMatch(s, "^(-?\d+)(\d{3})", &m)
        s := m[1] "," m[2] SubStr(s, m.Len + 1)
    return s
}
