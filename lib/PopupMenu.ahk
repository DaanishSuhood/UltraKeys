; ============================================================================
;  Popup menus
; ============================================================================
; Any number of menus (settings > Menu), each opened by its own hotkey, by
; resting the mouse on a screen edge or corner, or by an action. A menu is
; built fresh each time it opens, from the items that work in the active
; window. Items with a group go into a submenu of that name, placed where the
; group's first item is. An item named "-" is a separator. A Run item of a
; folder with "expand" set opens as a submenu of the folder's contents.

MenuEdges := ["", "top", "bottom", "left", "right", "topleft", "topright", "bottomleft", "bottomright"]
MenuEdgeNames := ["None", "Top edge", "Bottom edge", "Left edge", "Right edge",
    "Top-left corner", "Top-right corner", "Bottom-left corner", "Bottom-right corner"]

; menuObj: a menu from Cfg["menus"]; omitted, the first one.
ShowPopupMenu(menuObj := "") {
    if menuObj = "" {
        if !Cfg["menus"].Length {
            m := Menu()
            m.Add("(no menus - add one in UltraKeys settings)", (*) => ShowSettings("Menu"))
            return m.Show()
        }
        menuObj := Cfg["menus"][1]
    }
    hwnd := WinExist("A")
    m := Menu()
    subs := Map(), used := Map(), count := 0
    for item in menuObj["items"] {
        if !ItemAllowedIn(item, hwnd)
            continue
        name := Trim(item.Get("name", ""))
        group := Trim(item.Get("group", ""))
        target := m
        if group != "" {
            if !subs.Has(group) {
                subs[group] := Menu()
                m.Add(UniqueLabel(used, m, group), subs[group])
                TrySetIcon(m, group, "shell32.dll", 4)
            }
            target := subs[group]
        }
        if name = "-" || name = "" {
            target.Add()
            continue
        }
        label := UniqueLabel(used, target, name)
        if item.Get("type", "") = "run" && item.Get("expand", 0) && DirExist(folder := Trim(ExpandEnv(item.Get("value", "")))) {
            files := 0
            target.Add(label, FolderMenu(folder, 1, &files))
        } else {
            target.Add(label, MenuFired.Bind(item))
        }
        MenuIcon(target, label, item)
        count++
    }
    if !count
        m.Add("(nothing in this menu" (menuObj["items"].Length ? " for this program" : "") ")", (*) => ShowSettings("Menu"))
    m.Show()
}

; Menu items are found by name, so two items with the same name would merge.
UniqueLabel(used, menuObj, name) {
    key := ObjPtr(menuObj) "|" name
    n := used.Get(key, 0) + 1
    used[key] := n
    return n = 1 ? name : name " (" n ")"
}

MenuFired(item, *) {
    RunItem(item)
}

; A folder's contents, subfolders first, two levels deep and at most 300
; entries in all, so a huge folder can't freeze the menu. Hidden and system
; files are left out. "&" in names is doubled, or it would underline a letter.
FolderMenu(folder, depth, &count) {
    m := Menu()
    m.Add("Open " RegExReplace(RTrim(folder, "\"), ".*\\"), RunPath.Bind(folder))
    TrySetIcon(m, "Open " RegExReplace(RTrim(folder, "\"), ".*\\"), "shell32.dll", 4)
    m.Add()
    dirs := [], files := []
    loop files folder "\*", "DF" {
        if A_LoopFileAttrib ~= "[HS]"
            continue
        (InStr(A_LoopFileAttrib, "D") ? dirs : files).Push([A_LoopFileName, A_LoopFileFullPath])
    }
    used := Map()
    for d in dirs {
        if ++count > 300
            break
        label := UniqueLabel(used, m, StrReplace(d[1], "&", "&&"))
        if depth < 2
            m.Add(label, FolderMenu(d[2], depth + 1, &count))
        else
            m.Add(label, RunPath.Bind(d[2]))
        TrySetIcon(m, label, "shell32.dll", 4)
    }
    for f in files {
        if ++count > 300 {
            m.Add("(more...)", RunPath.Bind(folder))
            break
        }
        label := UniqueLabel(used, m, StrReplace(f[1], "&", "&&"))
        m.Add(label, RunPath.Bind(f[2]))
        if f[2] ~= "i)\.(exe|ico)$"
            TrySetIcon(m, label, f[2], 1)
    }
    if !dirs.Length && !files.Length {
        m.Add("(empty)", (*) => 0)
        m.Disable("(empty)")
    }
    return m
}

RunPath(path, *) {
    try Run('"' path '"')
    catch as err
        Notify("Could not open " path ": " err.Message, 4000)
}

; An item's own icon ("file" or "file,number"), else: programs show their own
; icon and folders a folder; other items go without.
MenuIcon(menuObj, label, item) {
    if (icon := Trim(item.Get("icon", ""))) != "" {
        num := 1
        if RegExMatch(icon, "^(.*?),\s*(-?\d+)$", &m)
            icon := m[1], num := Integer(m[2])
        return TrySetIcon(menuObj, label, ExpandEnv(icon), num)
    }
    if item.Get("type", "") != "run"
        return
    target := Trim(ExpandEnv(item.Get("value", "")))
    if RegExMatch(target, "i)^[a-z][a-z0-9+.-]*://")
        return
    if InStr(DirExist(target), "D")
        return TrySetIcon(menuObj, label, "shell32.dll", 4)
    ; The program part of "program arguments".
    if RegExMatch(target, '^"([^"]+)"', &m)
        exe := m[1]
    else if RegExMatch(target, "i)^(.+?\.exe)(\s|$)", &m)
        exe := m[1]
    else
        exe := target
    if !FileExist(exe) {
        exe := FindOnPath(exe)
        if exe = ""
            return
    }
    if exe ~= "i)\.(exe|ico|dll)$"
        TrySetIcon(menuObj, label, exe, 1)
}

TrySetIcon(menuObj, label, file, num) {
    try menuObj.SetIcon(label, file, num)
}

FindOnPath(name) {
    buf := Buffer(520 * 2)
    if DllCall("SearchPath", "Ptr", 0, "Str", name, "Str", ".exe", "UInt", 520, "Ptr", buf, "Ptr", 0, "UInt")
        return StrGet(buf)
    return ""
}

; --- Screen edges -------------------------------------------------------------
; A timer watches the mouse only while some menu has an edge. Resting on the
; edge for a moment opens the menu; it opens again only after the mouse has
; left. Nothing happens while a mouse button is held (dragging a window to the
; top edge to maximize it, say), while paused or a macro moves the mouse, or in
; an excluded program.

EdgeWatchUpdate() {
    on := false
    for m in Cfg["menus"]
        on := on || m.Get("edge", "") != ""
    SetTimer(EdgeWatch, on ? 100 : 0)
}

EdgeWatch() {
    static zone := "", since := 0, fired := false
    CoordMode("Mouse", "Screen")
    MouseGetPos(&x, &y)
    now := EdgeZone(x, y)
    if now = "" || A_IsSuspended || MacPlaying || GetKeyState("LButton", "P") || GetKeyState("RButton", "P") || GetKeyState("MButton", "P") {
        zone := "", fired := false
        return
    }
    if now != zone {
        zone := now, since := A_TickCount, fired := false
        return
    }
    if fired || A_TickCount - since < 350
        return
    fired := true
    if (m := EdgeMenu(now)) && BindingAllowed()
        ShowPopupMenu(m)
}

; Which edge or corner of its monitor the point is on, "" for none. Corners
; take a few pixels either way, since they are hard to hit exactly.
EdgeZone(x, y) {
    loop MonitorGetCount() {
        MonitorGet(A_Index, &l, &t, &r, &b)
        if x < l || x >= r || y < t || y >= b
            continue
        v := y <= t ? "top" : y >= b - 1 ? "bottom" : ""
        h := x <= l ? "left" : x >= r - 1 ? "right" : ""
        if v != "" && h = ""
            h := x <= l + 4 ? "left" : x >= r - 5 ? "right" : ""
        else if h != "" && v = ""
            v := y <= t + 4 ? "top" : y >= b - 5 ? "bottom" : ""
        return v h
    }
    return ""
}

; A corner opens its own menu if one is set, else the menu of either edge it is on.
EdgeMenu(zone) {
    for z in [zone, RegExReplace(zone, "(left|right)$"), RegExReplace(zone, "^(top|bottom)")]
        for m in Cfg["menus"]
            if z != "" && m.Get("edge", "") = z
                return m
    return ""
}
