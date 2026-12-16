# UltraKeys

Windows automation tray app in AutoHotkey v2. Its features are a text expander, auto-correct, auto-complete, an inline
calculator, shortcuts (hotkeys), popup menus, clipboard history, a snippet search list, mouse gestures, a macro
recorder, usage statistics and daily backups. Every item can be limited to (or kept out of) chosen programs. `UltraKeys.ahk`
holds the version, global state and start-up. Each feature lives in `lib\`.

| File | Holds |
|---|---|
| `lib\Json.ahk` | Minimal JSON parser and writer. Objects load as Map, true/false as 1/0. |
| `lib\Config.ahk` | `config.json` schema, defaults, load/normalize/save (atomic). The portable rule. |
| `lib\Actions.ahk` | `RunItem`/`RunAction` (run/text/keys/window/macro/app), variables, `{Key}` text (`KeyParts`), typing vs pasting. |
| `lib\FillIn.ahk` | Fill-in templates: field parsing, the form, placeholders, the editor's Add field menu. |
| `lib\Bindings.ahk` | Registers hotstrings and hotkeys under per-rule HotIf criteria; app matching (`AppMatch`, `ItemAllowedIn`). |
| `lib\AutoCorrect.ahk` | The typo list: hotstrings (one per case), the starter list `CommonTypos`, the Auto-correct tab. |
| `lib\Typing.ahk` | The one visible InputHook. Passes characters, caret keys and clicks to the calculator and auto-complete. |
| `lib\Calc.ahk` | Inline calculator: the trigger rules, a small expression parser. |
| `lib\Complete.ahk` | Auto-complete: learning (`words.json`), matching, the list at the caret, password and caret lookup, its tab, the starter words. |
| `lib\Stats.ahk` | Usage counts in `stats.json`, by item id; the Statistics tab. |
| `lib\Backup.ahk` | Daily copies of `config.json` in `backups\`, pruning, restore. |
| `lib\ClipHistory.ahk` | Clipboard history (text, images, files, pins, saving) and both pickers' item lists. |
| `lib\Picker.ahk` | Search-box-over-a-list window used by both pickers. |
| `lib\PopupMenu.ahk` | Popup menus, folder submenus, icons, the screen-edge watcher. |
| `lib\Gestures.ahk` | Gesture tracking (4 or 8 directions), the gesture format, matching. |
| `lib\Macro.ahk` | Macros: the step format, recording, playback with its safety checks, the bar at the bottom of the screen. |
| `lib\MacroEdit.ahk` | The Macros tab, the macro editor, the step editor, pointing at a spot. |
| `lib\Settings.ahk` | Settings window, the one item editor (`ItemEditor`), the gesture drawing pad, hotkey recorder, import/export. |
| `lib\Updates.ahk` | Self-updater. See below. |

## Build

- Run `UltraKeys.ahk` with AutoHotkey v2 to test it. `.\publish.ps1` builds `artifacts\publish\UltraKeys.exe` and
  `artifacts\installer\UltraKeys-Setup-<version>.exe` (Inno Setup 6, `installer\UltraKeys.iss`), then writes
  `artifacts\SHA256SUMS.txt`. Use `-SkipInstaller` to build only the exe.
- The version is set once, in `AppVersion := "x.y.z"` near the top of `UltraKeys.ahk`. The `;@Ahk2Exe-Let` line
  directly under it stamps the exe, and `publish.ps1` fails if the two disagree.
- Title release commits `UltraKeys x.y.z: <what changed>`.
- To syntax-check without running, run it from PowerShell, not Git Bash, which rewrites the `/` switches into
  paths: `AutoHotkey64.exe /ErrorStdOut /validate UltraKeys.ahk`.

## Releases and updates

The updater reads `releases/latest`, so every release needs these three things:
- the tag `v<version>`, matching `AppVersion`;
- a published release, not a draft or pre-release;
- the assets `UltraKeys.exe`, `UltraKeys-Setup-<version>.exe` and `SHA256SUMS.txt` listing both.

Never change the installer's `AppId`, because upgrades and the app use it to find the install.

The section under `;  Updates` in `lib\Updates.ahk` is the same as in SnagDL, MergeTool, SheetSplit and CSVSweep.
Only the hooks above it (`UpdBusyWith`, `UpdLock`, `UpdStatus`) are UltraKeys' own. Port fixes to it across the repos.

## Decisions to keep

- `UltraKeys.exe` embeds the AutoHotkey interpreter (GPLv2). `THIRD-PARTY-NOTICES.txt` (the notice plus the
  GPLv2 text) is in the repo root and the installer copies it beside `LICENSE.txt`. Keep both; the app's own
  code stays MIT. Attach the file to every release too: it is the portable exe's only copy, and the
  About box points to it.
- `config.json` key names (see the header of `lib\Config.ahk`) are the user's data. Keep them stable and add to
  `DefaultSettings()` rather than rename. `NormalizeConfig` fills in anything missing.
- Top-level lines in `lib\` files run at start-up because the `#Include`s come before the start-up code. Keep
  them there.
- Hotstrings use function replacements. AutoHotkey still backspaces the abbreviation and holds back the ending
  character (checked in its source, `hook.cpp`). `InsertSnippet` adds `A_EndChar` back, except when the text has
  `{cursor}`.
- Short single-line text is typed. Anything else is pasted through the clipboard, which is put back afterwards.
  `ClipBusy` keeps UltraKeys' own clipboard use out of the history.
- Every binding is registered under a HotIf criterion. Items that work everywhere use `BindingAllowed`, which checks
  the excluded programs. An item with a "works in" rule uses `CritFor(item)`, which is cached per rule.
  `BoundHotkeys`/`BoundHotstrings` keep `[criterion, key]` pairs, so `ApplyBindings` can switch each off under the
  criterion it was made with. Don't create criteria per save, or AutoHotkey's hotkey variants pile up.
- An app entry matches the exe name with or without `.exe`, or any part of the window title (`AppMatch`). The same
  rule applies to item rules, the global exclusions and the clipboard exclusions.
- Snippets with the same abbreviation, case option, in-word option and rule form one hotstring. If there is more than
  one, it shows a pick menu at the caret.
- A gesture is stored as moves separated by spaces (`"D R"`). A typed `DR` is one diagonal; `UD` splits into `U D`.
  See `GestureNormalize`.
- Clipboard images and copied files are kept whole as `ClipboardAll`, at most `ClipBinaryMax` of them. When the
  history is remembered, they're saved under `clips\` named by CRC. Pins are text only and live in `config.json`.
- 0.1.0's single `menu` + `settings.menuHotkey` and snippet `text` are migrated by `NormalizeConfig`. Keep that.
- Keyboard hotkeys get a `$` prefix so a shortcut that sends its own keys doesn't re-trigger.
- A shortcut whose action is "pause" is exempt from Suspend (option `S`), so it can resume.
- "Start with Windows" is a shortcut in the user's Startup folder that the app writes. The installer doesn't create
  it, so a silent upgrade can't turn it back on. The uninstaller deletes it.
- Fill-in values must stay literal. `FillResolve` swaps fields for private-use characters (U+E000…) before
  variables, `{cursor}` and `{Key}` handling, and `FillApply` puts the values in last. Any new text processing
  has to happen between those two steps, or it will act on what the user typed in the form.
- Nothing fires in UltraKeys' own windows (`BindingAllowed`), so typing snippet text in the editor or answers in a
  form never expands.
- Every snippet, shortcut, menu item, gesture and macro has an `id` (`NewId`), which `stats.json` counts by.
  `NormalizeConfig` gives missing or repeated ids new ones (`UniqueIds`); the first copy keeps its id. Statistics
  stay out of `config.json` so exports and backups don't carry them, and are written 30 s after a change and on exit.
- A typo in small letters is three case-sensitive hotstrings (`teh`, `Teh`, `TEH`, see `TypoVariants`) with
  function replacements, so the statistics can count them; AutoHotkey's own case matching only works with plain
  replacement text. A typo that is also a snippet's abbreviation is skipped: the snippet wins. They run under
  `AutoAllowed`, which adds the `autoExcluded` programs to `BindingAllowed`.
- A config file without `autocorrect` (from 1.0) gets `CommonTypos()`; an empty list stays empty. Import adds
  typos only when the file has its own list, so an old export can't bring back typos the user deleted.
- The InputHook uses `I1`, so UltraKeys' own sends never reach it but a test driver at `SendLevel 1`
  does. Arrows, Enter, Tab, Esc, Delete, a left click, a control character or another window clear what the
  calculator has seen, so its backspaces can't land on other text. Whole numbers stay 64-bit integers while they fit
  (`_CalcOp`); past 18 digits they are floats.
- Auto-complete sees everything typed, so what it keeps is narrow on purpose (the rules are at the top of
  `lib\Complete.ahk` and in the README): off by default, plain words ended by a space only, never from password boxes.
  `ComSecret` answers yes when it can't tell. Don't loosen these, and keep the README's list in step.
- `ComSecret` asks UI Automation each time and caches nothing, because a page can move the focus without a key or a
  click. Browsers only build that information once asked, so `ComWake` asks on the first letter in a window.
- The list takes Tab, Ctrl+Down, Ctrl+Up and Esc only while it is up (`ComKeysOn`). Plain Down and Up are never taken:
  browsers' own address bar lists need them. After a whole word (`ComIsWord`) nothing is highlighted and Tab isn't
  taken, so Tab in a form still moves on. `ComWhole` holds words for that check only; keep out fragments people
  type on the way to a longer word, such as "gov".
- With no caret position there is no list, rather than a list in the wrong place that still takes Tab.
- `completeExcluded` defaults use exe names with `.exe`, because entries also match window titles.
- A macro is a list of readable steps, not raw key events, so it can be edited. Key repeats, double-clicks and wheel
  turns are merged into one step; pauses under `MacGapMin` are dropped.
- Macros never hold passwords. `MacChar` asks `ComSecret` at every letter, and one yes turns the whole run of typing
  into an "ask" step. Don't loosen this: macros are in `config.json`, so in exports and backups.
- Recording suspends UltraKeys. Its own hotkeys (and the record hotkey, under `MacKeyAllowed`) are exempt with option `S`.
- Playback checks before every step (`MacReady`, `MacTarget`) that the window it last went to is in front and that the
  spot to click belongs to its program. It stops rather than type into the wrong window. Dialogs and folder windows
  need their exact title (`strict`), as "Save As" and "Delete File" have the same class.
- Mouse hotkeys for recording use `~` under their own HotIf. `~*LButton` also exists without one, for `TypingClick`.
- Other items refer to a macro by its id, so renaming one is safe. `MacPlay` runs it from a timer, because a hotkey
  can't fire again while its own thread runs, and a second press has to stop the macro.
- In AutoHotkey, `f(x) ["a", "b"][i]` indexes the result of `f`. Write a dot and brackets around the list.
- Backups skip a day when `config.json` is the same as the newest copy, so `backupKeep` counts versions, not days.
  A restore first copies the current file to `backups\before-restore-....json`, which pruning leaves alone.
- Running a second copy posts `UltraKeys.ShowSettings` to the first copy and exits.
- The screen-edge timer runs only while some menu has an edge. It waits 350 ms of resting, and does nothing while a
  mouse button is held.

## Testing

Don't send synthetic keys or clicks, and don't grab the screen: the user keeps working while tests run. Copy the
script to a scratch folder. In the copy, point `CfgDir` at the copy and change `Show()` to `Show("NA")`. Call
`Suspend(true)` after `ApplyBindings()` and replace `UpdCheck(false)` with an `#Include` of a test file that checks
functions and captures windows with PrintWindow. Leave `TypingInit()` out and stub `Hotkey`, `Send` and `SendText` in
`lib\Complete.ahk`, or the copy reacts to what the user is typing. In `lib\Macro.ahk` also stub `Click`, `MouseMove`,
`WinActivate` and `MacWindowAt`, and call `MacChar`, `MacKeyDown`, `MacPress` and the like directly. Stub `MsgBox`: a
real one shows on the user's screen and blocks the run.

For screenshots, show the window on-screen but invisible: `Opt("+E0x20")` (clicks pass through),
`WinSetTransparent(1)`, then `Show("NA x100 y100")`. A window placed off-screen captures some tabs' static text
with a black background, which a real window doesn't have. Write the capture as a BMP (`GetDIBits`) and convert
it with Python's Pillow; GDI+ `GdipSaveImageToFile` wrote empty files here.

Run typing tests (do snippets expand, do forms and pasting work) only when the user asks. Use a scratch copy with its
own `config.json` and unusual abbreviations (such as `zq…`), plus a driver script with `SendLevel 1` and `SendEvent`.
The driver types only into its own window, checks that window is in front before every send, stops otherwise, and
never uses the mouse. Gestures and screen-edge menus need real mouse movement, so the user checks those.

## Roadmap

Released: 1.0.0 (the five modules, works-in rules and fill-in templates); 1.1.0 (auto-correct, inline
calculator, usage statistics, daily backups); 1.2.0 (auto-complete that learns); 1.3.0 (macro recorder). Nothing further is planned yet.

Each release: the scratch checks, screenshots of anything new, a working build, then hand tests (or the typing test
above if the user asks). Then push, and the user runs `gh release create`. In `!` commands, use forward slashes,
because bash eats backslashes.

## Style

Comments and messages are plain and explain why. Use CRLF line endings for `.ahk`. Keep the README tables in step
with behaviour.
