; ============================================================================
;  Scheduled backups of config.json
; ============================================================================
; Once a day (checked at start-up and every hour), config.json is copied to
; backups\config-yyyy-MM-dd.json beside it, unless it is the same as the newest
; copy. The newest backupKeep copies are kept and older ones deleted. Because
; unchanged days are skipped, the copies are the last few different versions
; rather than the last few days. Settings > General can restore one.

BackupDir() => CfgDir "\backups"

BackupInit() {
    ; Two timers need two function objects: a second SetTimer on the same one
    ; would only change the first.
    SetTimer(() => BackupRun(), -15000)
    SetTimer(BackupRun, 3600000)
}

; The backups, newest first (their names sort by date).
BackupList() {
    names := []
    loop files BackupDir() "\config-????-??-??.json"
        names.Push(A_LoopFileName)
    return SortIdx(names, (a, b) => StrCompare(b, a))
}

BackupRun() {
    if !Setting("backupEnabled") || !FileExist(CfgPath)
        return
    try {
        today := "config-" FormatTime(, "yyyy-MM-dd") ".json"
        list := BackupList()
        if list.Length && list[1] = today
            return BackupPrune(list)
        now := FileRead(CfgPath, "RAW")
        if list.Length && BackupSame(now, BackupDir() "\" list[1])
            return BackupPrune(list)
        DirCreate(BackupDir())
        FileCopy(CfgPath, BackupDir() "\" today, true)
        list.InsertAt(1, today)
        BackupPrune(list)
    }
}

BackupSame(buf, path) {
    try other := FileRead(path, "RAW")
    catch
        return false
    return buf.Size = other.Size
        && DllCall("ntdll\RtlCompareMemory", "Ptr", buf, "Ptr", other, "UPtr", buf.Size, "UPtr") = buf.Size
}

BackupPrune(list) {
    keep := Max(1, Integer(Setting("backupKeep")))
    while list.Length > keep
        try FileDelete(BackupDir() "\" list.Pop())
}

; Replaces the setup with a backup the user picks. What it replaces is copied
; to the backups folder first, so a restore can be undone.
BackupRestore() {
    global Cfg
    DirCreate(BackupDir())
    path := FileSelect(1, BackupDir() "\", "Restore a backup of your UltraKeys setup", "JSON (*.json)")
    if path = ""
        return
    try incoming := ConfigFromFile(path)
    catch as err
        return MsgBox("Could not read " path ":`n" err.Message, AppName, "IconX Owner" SetGui.Hwnd)
    SplitPath(path, &name)
    if MsgBox("Replace your whole setup (settings included) with " name "?`n`nWhat you have now is kept in "
        . "the backups folder first.", AppName, "YesNo Icon? Owner" SetGui.Hwnd) != "Yes"
        return
    try FileCopy(CfgPath, BackupDir() "\before-restore-" FormatTime(, "yyyy-MM-dd-HHmmss") ".json")
    Cfg := incoming
    SettingsCommit()
    SettingsLoad()
    SettingsStatus("Restored " name ".")
}
