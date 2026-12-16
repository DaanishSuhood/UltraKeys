; ============================================================================
; Update hooks (the updater itself is under Updates below)
; ============================================================================
; A macro is the only job here that an update could cut off.
UpdBusyWith() {
    return MacRec ? "recording" : MacPlaying ? "macro" : ""
}

UpdLock(locked) {
}

; "" puts the status line back to its resting text.
UpdStatus(text) {
    A_IconTip := text = "" ? AppName (A_IsSuspended ? " (paused)" : "") : SubStr(text, 1, 120)
    if SetGui
        SettingsStatus(text)
}

; ============================================================================
;  Updates
; ============================================================================
; Ported from SnagDL; this section is the same in every app that has it; only
; UpdBusyWith, UpdLock and UpdStatus above it are written per app.
; A check runs at every start and asks the GitHub API for the latest release.
; An update downloads the matching asset, checks it against the release's
; SHA256SUMS.txt while the app is still open, and only then hands over to a
; helper that waits for the app to close, swaps it, and starts the new version.

; Help menu: Check for updates (renamed to Install <version> once one is found)
; and About. Call before the window is first shown.
UpdAddMenu(g) {
    global UpdMenu
    UpdMenu := Menu()
    UpdMenu.Add("&Check for updates...", (*) => UpdClicked())
    UpdMenu.Add()
    UpdMenu.Add("&About " AppName, (*) => UpdAbout())
    bar := MenuBar()
    bar.Add("&Help", UpdMenu)
    g.MenuBar := bar
}

UpdAbout() {
    if MsgBox(AppName " " AppVersion (A_IsCompiled ? "" : " (running as a script)")
        . "`n`nIncludes AutoHotkey v2, licensed under the GNU GPL v2. See THIRD-PARTY-NOTICES.txt in the"
        . " install folder or on the project page."
        . "`n`nhttps://github.com/" AppRepo "`n`nOpen the project page?", "About " AppName, "YesNo Iconi") = "Yes"
        Run("https://github.com/" AppRepo)
}

UpdClicked() {
    if UpdPID && ProcessExist(UpdPID) {
        MsgBox(AppName " is already downloading its update.", AppName, "Icon!")
        return
    }
    if UpdLatest != ""
        UpdOffer(true)
    else
        UpdCheck(true)
}

UpdCheck(manual) {
    global UpdCheckPID, UpdCheckManual

    if UpdCheckPID && ProcessExist(UpdCheckPID) {
        ; Asking from the menu during the start-up check takes over its reporting.
        UpdCheckManual := UpdCheckManual || manual
        return
    }

    scriptPath := UpdWriteScript(A_Temp "\" AppName "-update-check.ps1", UpdCheckScriptText())
    if scriptPath = ""
        return
    outPath := A_Temp "\" AppName "-update-check.txt"
    if FileExist(outPath)
        try FileDelete(outPath)

    cmd := 'cmd.exe /c ""powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "' scriptPath '"'
        . ' -Repo "' AppRepo '" -App "' AppName '" -Out "' outPath '" > nul 2>&1"'
    try {
        Run(cmd, A_Temp, "Hide", &pid)
    } catch as err {
        if manual
            MsgBox("Failed to start the update check: " err.Message, AppName, "IconX")
        return
    }

    UpdCheckPID := pid
    UpdCheckManual := manual
    if manual && UpdBusyWith() = ""
        UpdStatus("Checking for an update...")
    SetTimer(UpdPollCheck, 500)
}

UpdPollCheck() {
    global UpdCheckPID, UpdLatest, UpdLatestTag, UpdLatestPage

    if ProcessExist(UpdCheckPID)
        return
    SetTimer(UpdPollCheck, 0)
    UpdCheckPID := 0
    if UpdCheckManual && UpdBusyWith() = ""
        UpdStatus("")

    tag := "", page := "", errMsg := ""
    try {
        Loop Parse FileRead(A_Temp "\" AppName "-update-check.txt", "UTF-8"), "`n", "`r" {
            parts := StrSplit(A_LoopField, "|", , 2)
            if parts.Length < 2
                continue
            switch parts[1] {
                case "TAG": tag := parts[2]
                case "PAGE": page := parts[2]
                case "CHECK-ERR": errMsg := parts[2]
            }
        }
    } catch
        errMsg := "the check produced no output - is PowerShell blocked?"

    ; Tags are "v1.2.3"; anything that is not a plain version is not trusted.
    latest := RegExReplace(tag, "^[vV]")
    if errMsg = "" && !RegExMatch(latest, "^\d+(\.\d+){0,3}$")
        errMsg := "the latest release has an unexpected tag (" tag ")"

    if errMsg != "" {
        if UpdCheckManual
            MsgBox("Could not check for an update:`n" errMsg, AppName, "IconX")
        return
    }

    if VerCompare(latest, AppVersion) <= 0 {
        if UpdCheckManual
            MsgBox(AppName " " AppVersion " is the latest version.", AppName, "Iconi")
        return
    }

    UpdLatest := latest
    UpdLatestTag := tag
    UpdLatestPage := page
    try UpdMenu.Rename("1&", "&Install " AppName " " latest "...")
    UpdOffer(UpdCheckManual)
}

; The start-up check only asks while nothing is running, so it never pops up in
; the middle of a job; the Help menu still offers it afterwards.
UpdOffer(manual) {
    busy := UpdBusyWith()
    if busy != "" {
        if manual
            MsgBox(AppName " " UpdLatest " is available. Finish the current " busy
                . " first, then choose Help > Install " AppName " " UpdLatest ".", AppName, "Iconi")
        return
    }

    ; A script run by AutoHotkey has no exe to swap - it is usually a git
    ; checkout, so it gets pointed at the release instead.
    if !A_IsCompiled {
        if MsgBox(AppName " " UpdLatest " is available (this is " AppVersion ", running as a script).`n`n"
            . "Open the release page?", AppName, "YesNo Iconi") = "Yes"
            Run(UpdLatestPage != "" ? UpdLatestPage : "https://github.com/" AppRepo "/releases/latest")
        return
    }

    how := UpdIsInstalled() ? "runs its installer" : "replaces " AppName ".exe"
    if MsgBox(AppName " " UpdLatest " is available - you have " AppVersion ".`n`n"
        . "Update now? " AppName " downloads it, checks it, then closes, " how ", and reopens.",
        AppName, "YesNo Iconi") = "Yes"
        UpdStart()
}

; Installed copies go through the installer, so the uninstaller and its record
; stay in step; anything else is a portable copy and is swapped in place.
UpdIsInstalled() {
    try {
        loc := RegRead(InstallerKey, "InstallLocation")
        return RTrim(loc, "\") = A_ScriptDir
    }
    return false
}

UpdStart() {
    global UpdPID

    busy := UpdBusyWith()
    if busy != "" {
        MsgBox("Finish the current " busy " first.", AppName, "Icon!")
        return
    }

    scriptPath := UpdWriteScript(A_Temp "\" AppName "-self-update.ps1", UpdScriptText())
    if scriptPath = ""
        return

    mode := UpdIsInstalled() ? "installer" : "portable"
    cmd := 'cmd.exe /c ""powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "' scriptPath '"'
        . ' -Stage download -Mode ' mode ' -App "' AppName '" -Repo "' AppRepo '" -Tag "' UpdLatestTag '"'
        . ' -Work "' UpdWorkDir() '" > "' UpdLogPath() '" 2>&1"'
    try {
        Run(cmd, A_Temp, "Hide", &pid)
    } catch as err {
        MsgBox("Failed to start the update: " err.Message, AppName, "IconX")
        return
    }

    UpdPID := pid
    ; Nothing new may start: the app closes the moment the download is checked.
    UpdLock(true)
    UpdStatus("Downloading " AppName " " UpdLatest " - it closes and reopens by itself when ready...")
    SetTimer(UpdPollDownload, 500)
}

UpdPollDownload() {
    global UpdPID

    if ProcessExist(UpdPID)
        return
    ; A job that started during the download (a file dropped on the window, say)
    ; is let finish first, since the app closes next.
    if UpdBusyWith() != ""
        return
    SetTimer(UpdPollDownload, 0)
    UpdPID := 0

    logText := ""
    try logText := FileRead(UpdLogPath())
    ready := RegExMatch(logText, "m)^UPDATE-READY\|(.+?)\s*$", &m) ? m[1] : ""

    if ready = "" || !FileExist(ready) {
        UpdLock(false)
        UpdStatus("")
        errLine := RegExMatch(logText, "m)^ERROR: (.+?)\s*$", &e) ? e[1] : "the download stopped without saying why"
        MsgBox("The update was not applied - " AppName " " AppVersion " is unchanged.`n`n"
            . errLine "`n`nThe log is at " UpdLogPath(), AppName, "IconX")
        return
    }

    ; From here the helper carries on alone: it waits for this process to end,
    ; so the app must close right after starting it.
    mode := UpdIsInstalled() ? "installer" : "portable"
    cmd := 'cmd.exe /c ""powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "'
        . A_Temp '\' AppName '-self-update.ps1" -Stage apply -Mode ' mode ' -App "' AppName '"'
        . ' -File "' ready '" -Exe "' A_ScriptFullPath '" -AppPid ' ProcessExist()
        . ' -Work "' UpdWorkDir() '" >> "' UpdLogPath() '" 2>&1"'
    try {
        Run(cmd, A_Temp, "Hide")
    } catch as err {
        UpdLock(false)
        UpdStatus("")
        MsgBox("Failed to start the update: " err.Message, AppName, "IconX")
        return
    }
    ExitApp()
}

UpdLogPath() => A_Temp "\" AppName "-self-update.log"
UpdWorkDir() => A_Temp "\" AppName "-self-update"

UpdWriteScript(path, text) {
    try {
        if FileExist(path)
            FileDelete(path)
        FileAppend(text, path, "UTF-8")
    } catch as err {
        MsgBox("Could not write the helper script to " path ":`n" err.Message, AppName, "IconX")
        return ""
    }
    return path
}

UpdJoin(lines) {
    out := ""
    for line in lines
        out .= line "`n"
    return out
}

; The helper scripts are kept free of double quotes and backticks so they need
; no escaping here.
UpdCheckScriptText() {
    return UpdJoin([
        "param(",
        "    [Parameter(Mandatory = $true)][string]$Repo,",
        "    [Parameter(Mandatory = $true)][string]$App,",
        "    [Parameter(Mandatory = $true)][string]$Out",
        ")",
        "",
        "$ErrorActionPreference = 'Stop'",
        "$ProgressPreference = 'SilentlyContinue'",
        "[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12",
        "$lines = @()",
        "try {",
        "    # releases/latest skips drafts and pre-releases, so only a published",
        "    # release is ever offered.",
        "    $r = Invoke-RestMethod -Uri ('https://api.github.com/repos/' + $Repo + '/releases/latest') -Headers @{ 'User-Agent' = $App } -TimeoutSec 20",
        "    $lines += 'TAG|' + $r.tag_name",
        "    $lines += 'PAGE|' + $r.html_url",
        "}",
        "catch { $lines += 'CHECK-ERR|' + ($_.Exception.Message -replace '[\r\n\|]', ' ') }",
        "[IO.File]::WriteAllText($Out, ($lines -join [char]10), (New-Object Text.UTF8Encoding $false))"
    ])
}

; One script, two stages. download: fetch the release asset for this kind of
; copy and check it against SHA256SUMS.txt, ending with UPDATE-READY|<file>.
; apply: wait for the app to exit, run the installer or swap the exe, restart it.
; If apply fails, the old copy is started again and the error shown, since the
; app itself is no longer open to show it.
UpdScriptText() {
    return UpdJoin([
        "param(",
        "    [Parameter(Mandatory = $true)][ValidateSet('download', 'apply')][string]$Stage,",
        "    [Parameter(Mandatory = $true)][ValidateSet('installer', 'portable')][string]$Mode,",
        "    [Parameter(Mandatory = $true)][string]$App,",
        "    [Parameter(Mandatory = $true)][string]$Work,",
        "    [string]$Repo = '',",
        "    [string]$Tag = '',",
        "    [string]$File = '',",
        "    [string]$Exe = '',",
        "    [int]$AppPid = 0",
        ")",
        "",
        "$ErrorActionPreference = 'Stop'",
        "$ProgressPreference = 'SilentlyContinue'",
        "[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12",
        "$hdr = @{ 'User-Agent' = $App }",
        "",
        "if ($Stage -eq 'download') {",
        "    try {",
        "        $r = Invoke-RestMethod -Uri ('https://api.github.com/repos/' + $Repo + '/releases/tags/' + $Tag) -Headers $hdr -TimeoutSec 30",
        "        $name = [regex]::Escape($App)",
        "        $pattern = if ($Mode -eq 'installer') { '^' + $name + '-Setup-.+\.exe$' } else { '^' + $name + '\.exe$' }",
        "        $asset = $r.assets | Where-Object { $_.name -match $pattern } | Select-Object -First 1",
        "        if (-not $asset) { throw ('release ' + $Tag + ' has no ' + $Mode + ' download') }",
        "        $sums = $r.assets | Where-Object { $_.name -eq 'SHA256SUMS.txt' } | Select-Object -First 1",
        "        if (-not $sums) { throw ('release ' + $Tag + ' has no SHA256SUMS.txt to check the download against') }",
        "",
        "        if (Test-Path -LiteralPath $Work) { Remove-Item -LiteralPath $Work -Recurse -Force }",
        "        New-Item -ItemType Directory -Path $Work | Out-Null",
        "        $dl = Join-Path $Work $asset.name",
        "        $sumFile = Join-Path $Work 'SHA256SUMS.txt'",
        "",
        "        Write-Output ('Downloading ' + $asset.name + ' from ' + $Tag + ' ...')",
        "        Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $dl -Headers $hdr -UseBasicParsing",
        "        Invoke-WebRequest -Uri $sums.browser_download_url -OutFile $sumFile -Headers $hdr -UseBasicParsing",
        "",
        "        # sha256sum format: hash, two spaces (or space and *), file name.",
        "        $expected = ''",
        "        foreach ($line in Get-Content -LiteralPath $sumFile) {",
        "            $p = $line.Trim() -split '\s+', 2",
        "            if ($p.Count -eq 2 -and $p[1].TrimStart('*') -eq $asset.name) { $expected = $p[0].ToLowerInvariant() }",
        "        }",
        "        if (-not $expected) { throw ($asset.name + ' is not listed in SHA256SUMS.txt') }",
        "        $actual = (Get-FileHash -LiteralPath $dl -Algorithm SHA256).Hash.ToLowerInvariant()",
        "        if ($actual -ne $expected) { throw ('checksum mismatch for ' + $asset.name + ' - expected ' + $expected + ', got ' + $actual) }",
        "        Write-Output ('Checksum OK: ' + $actual)",
        "        Write-Output ('UPDATE-READY|' + $dl)",
        "    }",
        "    catch {",
        "        Write-Output ('ERROR: ' + $_.Exception.Message)",
        "        exit 1",
        "    }",
        "    exit 0",
        "}",
        "",
        "try {",
        "    Write-Output ('Waiting for ' + $App + ' to close ...')",
        "    try { Wait-Process -Id $AppPid -Timeout 30 -ErrorAction Stop } catch {}",
        "",
        "    if ($Mode -eq 'installer') {",
        "        # Setup reuses the folder and the shortcut choices of the install it",
        "        # upgrades; under /SILENT its own launch checkbox does not run.",
        "        Write-Output 'Running the installer ...'",
        "        $p = Start-Process -FilePath $File -ArgumentList '/SILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/NOCANCEL' -Wait -PassThru",
        "        if ($p.ExitCode -ne 0) { throw ('Setup exited with code ' + $p.ExitCode) }",
        "    }",
        "    else {",
        "        # The old exe is moved aside rather than overwritten, so a failed copy",
        "        # can put it back. Windows can hold it for a moment after exit.",
        "        $backup = $Exe + '.old'",
        "        if (Test-Path -LiteralPath $backup) { Remove-Item -LiteralPath $backup -Force }",
        "        $moved = $false",
        "        for ($i = 0; $i -lt 20 -and -not $moved; $i++) {",
        "            try { Move-Item -LiteralPath $Exe -Destination $backup -Force; $moved = $true }",
        "            catch { Start-Sleep -Milliseconds 500 }",
        "        }",
        "        if (-not $moved) { throw ($Exe + ' is still in use') }",
        "        try { Copy-Item -LiteralPath $File -Destination $Exe -Force }",
        "        catch {",
        "            if (Test-Path -LiteralPath $Exe) { Remove-Item -LiteralPath $Exe -Force }",
        "            Move-Item -LiteralPath $backup -Destination $Exe -Force",
        "            throw",
        "        }",
        "        Remove-Item -LiteralPath $backup -Force -ErrorAction SilentlyContinue",
        "    }",
        "",
        "    Write-Output ('Starting the new ' + $App + ' ...')",
        "    Start-Process -FilePath $Exe",
        "    try { Remove-Item -LiteralPath $Work -Recurse -Force -ErrorAction Stop } catch {}",
        "    Write-Output 'UPDATE-DONE'",
        "}",
        "catch {",
        "    $msg = $_.Exception.Message",
        "    Write-Output ('ERROR: ' + $msg)",
        "    if ($Exe -and (Test-Path -LiteralPath $Exe)) { Start-Process -FilePath $Exe }",
        "    Add-Type -AssemblyName System.Windows.Forms",
        "    [void][Windows.Forms.MessageBox]::Show(($App + ' could not update: ' + $msg + [Environment]::NewLine + [Environment]::NewLine + 'The log is at ' + (Join-Path $env:TEMP ($App + '-self-update.log'))), $App, 'OK', 'Error')",
        "    exit 1",
        "}"
    ])
}
