; ============================================================================
;  Clipboard history
; ============================================================================
; Newest first, no duplicates (copying something again moves it to the top).
; Text entries are strings; images and copied files are objects holding the
; whole clipboard ({kind, label, data, crc, size}), so pasting one gives back
; exactly what was copied. At most ClipBinaryMax of those are kept, since a
; screenshot can be tens of megabytes.
;
; Kept in memory unless settings > Clipboard asks to remember it: then also in
; clipboard.json, with images and files in the clips folder beside it.
; Pinned texts live in config.json (clipPins) and are never dropped.
; Never recorded: copies that password managers mark as private, copies made
; in the programs settings > Clipboard lists, anything while paused.

ClipBinaryMax := 10
ClipBinaryMaxSize := 64 * 1024 * 1024

ClipInit() {
    if Setting("clipPersist")
        ClipLoad()
    OnClipboardChange(ClipChanged)
}

ClipLoad() {
    global ClipHist
    if !FileExist(ClipPath)
        return
    try loaded := JsonLoad(FileRead(ClipPath, "UTF-8"))
    catch
        return
    if !(loaded is Array)
        return
    for entry in loaded {
        if entry is Map {
            path := ClipDir() "\" entry.Get("file", "")
            if entry.Get("file", "") = "" || !FileExist(path)
                continue
            try {
                data := ClipboardAll(FileRead(path, "RAW"))
                ClipHist.Push({kind: entry.Get("kind", "image"), label: entry.Get("label", "Image"), data: data,
                    crc: ClipCrc(data), size: data.Size})
            }
        } else if !(entry is Object) && entry != "" {
            ClipHist.Push(String(entry))
        }
    }
}

ClipDir() => CfgDir "\clips"

ClipChanged(dataType) {
    if ClipBusy || A_IsSuspended || !Setting("clipEnabled")
        return
    if ClipIsPrivate() || AppMatch(ParseApps(Setting("clipExcluded")), WinExist("A"))
        return

    ; Files copied in Explorer read as text too (their paths), but pasting the
    ; files back is what is wanted, so they are kept whole.
    if ClipHasFormat(15) {          ; CF_HDROP
        if Setting("clipImages")
            ClipAddBinary("files", ClipFilesLabel())
        return
    }
    if dataType = 1 {
        try text := A_Clipboard
        catch
            return
        ; Very large copies (a whole log file, say) would make the list and the
        ; saved file slow; they are left out.
        if Trim(text, " `t`r`n") = "" || StrLen(text) > 100000
            return
        ClipAdd(text)
    } else if dataType = 2 && Setting("clipImages") && (ClipHasFormat(8) || ClipHasFormat(2) || ClipHasFormat(17)) {
        ClipAddBinary("image", ClipImageLabel())
    }
}

ClipHasFormat(fmt) => DllCall("IsClipboardFormatAvailable", "UInt", fmt)

ClipAdd(text) {
    global ClipHist
    for item in ClipHist {
        if item is String && item == text {
            ClipHist.RemoveAt(A_Index)
            break
        }
    }
    ClipHist.InsertAt(1, text)
    ClipTrim()
}

ClipAddBinary(kind, label) {
    global ClipHist
    try data := ClipboardAll()
    catch
        return
    if !data.Size || data.Size > ClipBinaryMaxSize
        return
    crc := ClipCrc(data)
    for item in ClipHist {
        if !(item is String) && item.crc = crc && item.size = data.Size {
            ClipHist.RemoveAt(A_Index)
            break
        }
    }
    ClipHist.InsertAt(1, {kind: kind, label: label, data: data, crc: crc, size: data.Size})
    ClipTrim()
}

ClipCrc(data) => DllCall("ntdll\RtlComputeCrc32", "UInt", 0, "Ptr", data.Ptr, "UInt", data.Size, "UInt")

ClipTrim() {
    global ClipHist
    limit := Max(1, Integer(Setting("clipMax")))
    binaries := 0
    kept := []
    for item in ClipHist {
        if kept.Length >= limit
            break
        if !(item is String) && ++binaries > ClipBinaryMax
            continue
        kept.Push(item)
    }
    ClipHist := kept
    ClipSaveSoon()
}

ClipImageLabel() {
    w := 0, h := 0
    if DllCall("OpenClipboard", "Ptr", A_ScriptHwnd) {
        if hData := DllCall("GetClipboardData", "UInt", 8, "Ptr") {     ; CF_DIB: BITMAPINFOHEADER first
            if p := DllCall("GlobalLock", "Ptr", hData, "Ptr") {
                w := NumGet(p, 4, "Int"), h := Abs(NumGet(p, 8, "Int"))
                DllCall("GlobalUnlock", "Ptr", hData)
            }
        }
        DllCall("CloseClipboard")
    }
    return "🖼 Image" (w ? "  " w " × " h : "")
}

ClipFilesLabel() {
    names := []
    try {
        for path in StrSplit(A_Clipboard, "`n", "`r")
            if path != ""
                names.Push(RegExReplace(path, ".*\\"))
    }
    label := "📁 " names.Length (names.Length = 1 ? " file: " : " files: ")
    for n in names {
        if A_Index > 3 {
            label .= ", …"
            break
        }
        label .= (A_Index > 1 ? ", " : "") n
    }
    return label
}

; The formats Windows' own clipboard history honours: password managers set
; them on secrets they copy.
ClipIsPrivate() {
    for fmt in ["ExcludeClipboardContentFromMonitorProcessing", "Clipboard Viewer Ignore"]
        if ClipHasFormat(DllCall("RegisterClipboardFormat", "Str", fmt, "UInt"))
            return true
    id := DllCall("RegisterClipboardFormat", "Str", "CanIncludeInClipboardHistory", "UInt")
    if !ClipHasFormat(id)
        return false
    ; A DWORD: 0 means "keep this out of clipboard history".
    allowed := 1
    if DllCall("OpenClipboard", "Ptr", A_ScriptHwnd) {
        if h := DllCall("GetClipboardData", "UInt", id, "Ptr") {
            if p := DllCall("GlobalLock", "Ptr", h, "Ptr") {
                allowed := NumGet(p, "UInt")
                DllCall("GlobalUnlock", "Ptr", h)
            }
        }
        DllCall("CloseClipboard")
    }
    return !allowed
}

ClipSaveSoon() {
    if Setting("clipPersist")
        SetTimer(ClipSave, -2000)
}

; Text goes into clipboard.json; each image or set of files into its own file
; in the clips folder, named by its checksum so an unchanged one isn't rewritten.
ClipSave() {
    if !Setting("clipPersist")
        return
    try {
        DirCreate(CfgDir)
        entries := [], keep := Map()
        for item in ClipHist {
            if item is String {
                entries.Push(item)
                continue
            }
            name := Format("{:08x}-{}.bin", item.crc, item.size)
            keep[name] := true
            path := ClipDir() "\" name
            if !FileExist(path) {
                DirCreate(ClipDir())
                f := FileOpen(path, "w")
                f.RawWrite(item.data)
                f.Close()
            }
            entries.Push(Map("kind", item.kind, "label", item.label, "file", name))
        }
        loop files ClipDir() "\*.bin"
            if !keep.Has(A_LoopFileName)
                FileDelete(A_LoopFilePath)
        tmp := ClipPath ".tmp"
        if FileExist(tmp)
            FileDelete(tmp)
        FileAppend(JsonDump(entries), tmp, "UTF-8-RAW")
        FileMove(tmp, ClipPath, true)
    }
}

; What is on disk goes when the history is cleared or no longer remembered.
ClipForgetSaved() {
    try FileDelete(ClipPath)
    try DirDelete(ClipDir(), true)
}

ClipClear() {
    global ClipHist
    ClipHist := []
    ClipForgetSaved()
}

; --- The picker --------------------------------------------------------------

ShowClipPicker() {
    ShowPicker("Clipboard history", ClipPickerItems, ClipPicked, ClipRemove,
        Setting("clipEnabled") ? "Nothing copied yet." : "Clipboard history is off (UltraKeys settings > Clipboard).",
        false, ClipTogglePin)
}

; Pinned texts first, then the history (without what is already pinned).
ClipPickerItems() {
    items := [], pinned := Map()
    for text in Cfg["clipPins"] {
        pinned[text] := true
        items.Push({label: "📌 " Preview(text, 136), detail: "", value: text, pinned: true})
    }
    for entry in ClipHist {
        if entry is String {
            if !pinned.Has(entry)
                items.Push({label: Preview(entry, 140), detail: StrLen(entry) > 140 ? StrLen(entry) " chars" : "",
                    value: entry, pinned: false})
        } else {
            items.Push({label: entry.label, detail: Round(entry.size / 1024) " KB", value: entry, pinned: false})
        }
    }
    return items
}

ClipPicked(item) {
    if item.value is String {
        PasteText(item.value)
        if !item.pinned
            ClipAdd(item.value)
    } else {
        PasteClipData(item.value.data)
        ClipMoveToTop(item.value)
    }
}

ClipMoveToTop(entry) {
    global ClipHist
    for e in ClipHist {
        if e == entry {
            ClipHist.RemoveAt(A_Index)
            ClipHist.InsertAt(1, entry)
            break
        }
    }
}

ClipRemove(item) {
    global ClipHist
    if item.pinned
        return ClipTogglePin(item)
    for e in ClipHist {
        if e == item.value {
            ClipHist.RemoveAt(A_Index)
            break
        }
    }
    ClipSaveSoon()
}

ClipTogglePin(item) {
    if !(item.value is String) {
        Notify("Only text can be pinned.")
        return
    }
    pins := Cfg["clipPins"]
    for p in pins {
        if p == item.value {
            pins.RemoveAt(A_Index)
            SaveConfig()
            return
        }
    }
    pins.InsertAt(1, item.value)
    SaveConfig()
}

ShowSnippetPicker() {
    ShowPicker("Insert a snippet", SnippetPickerItems, (item) => RunItem(item.value), "",
        "No snippets yet (UltraKeys settings > Text Expander).", true)
}

SnippetPickerItems() {
    items := []
    for s in Cfg["snippets"] {
        if s.Get("abbr", "") = "" || !s.Get("enabled", 1) || !ItemAllowedIn(s, PickTarget)
            continue
        what := s.Get("type", "text") = "text" ? Preview(s.Get("value", ""), 120) : ActionSummary(s["type"], s["value"])
        items.Push({label: s["abbr"], detail: s.Get("name", "") != "" ? s["name"] " - " what : what, value: s, pinned: false})
    }
    return items
}
