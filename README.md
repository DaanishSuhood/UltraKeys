# UltraKeys

Windows automation: a text expander, auto-correct, auto-complete, hotkeys, popup menus,
clipboard history, mouse gestures and a macro recorder. It runs from the tray. Built with AutoHotkey v2.

*Last updated: 2026-12-16 (1.3.0)*

## Features

| Feature | What it does | Default trigger |
|---|---|---|
| Text Expander | Type an abbreviation anywhere and it turns into text, or runs any action. Variables cover the date and time, the clipboard, the selected text and where the caret ends up. `{Enter}`, `{Tab}` and other keys can be pressed in the middle of the text. Snippets that share an abbreviation show a list to pick from. | `btw`, `;date`, `;time`, `;mail` |
| Auto-correct | Fixes typos from a list as you type, on whole words. A typo in small letters also catches it Capitalised or in CAPITALS, and the fix follows. It comes with a list of about 130 common English misspellings to edit or clear. | `teh` → `the` |
| Auto-complete | Offers words in a small list under the caret after a few letters, from the words you type often and about 1,000 common English ones. `Ctrl+↓` and `Ctrl+↑` move through the list, and Esc hides it. Off by default. | Turn it on in settings; `Tab` inserts |
| Inline calculator | Type a sum between two `=` signs anywhere and it turns into the answer. It handles `+ - * /`, `^` for powers, brackets and `%`. | `=12*7=` → `84` |
| Fill-in templates | Text with boxes, choice lists, dates and optional sections. When it's inserted, a small form at the caret asks for them first. | `;reply` |
| Shortcuts | Hotkeys that run programs, open files, folders and web pages, insert text, send keys or act on the active window. | `Ctrl+Alt+N` Notepad, `Ctrl+Alt+T` always on top, `Ctrl+Alt+G` search the web for the selection |
| Popup menus | As many menus as you like, at the mouse. Each opens with its own hotkey or by resting the mouse on a screen edge or corner. Items can be grouped into submenus and can have icons. A folder item can list the folder's files. | `Ctrl+Alt+Space` |
| Clipboard history | Text, images and copied files, newest first and searchable. Enter pastes, and pinned texts stay at the top. Copies that password managers mark as private, and copies made in programs you list, are skipped. | `Ctrl+Alt+V` |
| Snippet list | Search your snippets and insert one without remembering its abbreviation. | Popup menu or tray |
| Usage statistics | How often each snippet, shortcut, menu item, gesture, macro and typo fix is used, when it was last used, and roughly how many keystrokes your snippets saved. Settings > Statistics also lists what you never use. | |
| Daily backups | A dated copy of your setup each day it changes, keeping the last 14 (you can change the number). Settings > General restores one. | |
| Mouse gestures | Hold the right (or middle, X1, X2) button, draw moves such as ← or ↓→ (diagonals too, if you turn them on), and release. You can type a gesture or draw it in the editor. Off by default. | Turn it on in settings |
| Macros | Records what you do with the keyboard and mouse, as steps you can edit: type, press, click, drag, scroll, wait, go to a window. Plays them back once, many times or until you press Esc, at the recorded speed or faster. | Settings > Macros, or the tray menu |

Every snippet, shortcut, menu item and gesture can work everywhere, only in some programs, or everywhere except
some programs. You name the programs by exe name or by words from their window titles. Settings > General has a
list of programs where UltraKeys stays out of the way completely, such as games. Settings > Auto-correct has its
own list for programs where typos and sums are left alone, such as code editors.

Auto-complete has its own list too, which starts with terminals, code editors and password managers.

You can change all of these in the settings window. Double-click the tray icon to open it. Changes are saved
and take effect as soon as you make them.

## What auto-complete learns

Learned words are kept in `words.json` on your PC, and exports and backups leave them out. A word is learned only if:

- it is made of letters (with `'` or `-` inside), at least four of them, and you end it with a space;
- it isn't in a password box, or anywhere UltraKeys can't tell whether it is one;
- the program isn't on auto-complete's list.

So nothing with digits or symbols is kept, nor anything you end with Tab or Enter. A word is offered once you have
typed it twice. Settings > Auto-complete lists every learned word. You can delete words there, forget them all, or turn
learning off and keep the suggestions.

## Macros

Click **Record a macro** on the Macros tab, do the thing, and click Stop on the small bar at the bottom of the screen.
You can also set one hotkey that starts and stops a recording. The steps then open in the editor, where you can name
the macro, give it a hotkey, change, add or remove steps, and try it out.

- **Passwords are not recorded.** At a password box (or where UltraKeys can't tell whether it is one) the macro gets a
  "Wait for me" step instead: it stops there until you have typed the password and pressed `Ctrl+Enter`.
- Anything else you type is saved with your setup, so it is in exports and backups too.
- Clicks are counted from the window's corner, so the window may have moved. It is put back to its recorded size first.
- A macro without clicks starts in whatever window is active.
- Each step first checks that the right window is in front, and that nothing covers the spot to click. If not, the macro
  stops and tells you at which step.
- While you record, the rest of UltraKeys is paused, so abbreviations don't expand.
- Programs that run as administrator can't be recorded or controlled, unless UltraKeys does too.

## Actions

Snippets, shortcuts, menu items and gestures all run one of these:

| Action | Value | Example |
|---|---|---|
| Run | A program, file, folder or URL, with arguments | `%USERPROFILE%\Downloads`, `https://www.google.com/search?q={selection}` |
| Insert text | Text with variables | `Regards,{cursor}` |
| Send keys | AutoHotkey `Send` syntax | `!{Left}`, `^+t`, `{F5}` |
| Window command | Always on top, minimize, maximize/restore, close, center, transparency | |
| Play a macro | One of your macros | |
| UltraKeys command | Show a popup menu, clipboard history, snippet list, settings, pause | |

## Variables

| Variable | Becomes |
|---|---|
| `{date}` `{time}` | The date or time, in your Windows format |
| `{date:yyyy-MM-dd}` `{time:HH:mm}` | The date or time in any [FormatTime](https://www.autohotkey.com/docs/v2/lib/FormatTime.htm) format |
| `{clipboard}` | The clipboard's text |
| `{selection}` | The selected text (UltraKeys copies it with Ctrl+C) |
| `{cursor}` | Text only: where the caret ends up |

In a web address, variables are URL-encoded. With "{Enter}, {Tab} and the like are keys" ticked, any other name in
braces is pressed as a key, in AutoHotkey [Send](https://www.autohotkey.com/docs/v2/lib/Send.htm) syntax.

## Fill-in fields

Any text UltraKeys inserts can hold fields. The snippet editor's **Add field** button puts them in for you.

| Field | In the form |
|---|---|
| `{input:Name}` or `{input:Name=default}` | A one-line box |
| `{inputlines:Notes}` | A box for several lines |
| `{choose:Tone=Formal\|Friendly\|Short}` | A list; the first choice is the default |
| `{pickdate:Due}` or `{pickdate:Due=d MMMM yyyy}` | A date, in your Windows format or any FormatTime format |
| `{optional:Add a P.S.}…{/optional}` | A tick box that keeps or drops the text between the markers (`=on` starts it ticked) |

A field used more than once is asked once. Enter (or Ctrl+Enter in a multi-line box) inserts; Esc cancels and
types back the abbreviation. What you type in the form goes in exactly as written.

## Install

Download `UltraKeys-Setup-<version>.exe` from [Releases](https://github.com/DaanishSuhood/UltraKeys/releases/latest).
It installs for your user account only and doesn't need admin rights. You can also run the portable `UltraKeys.exe`
on its own. Either copy checks for updates when it starts, and you can check from the tray menu (Check for
updates). Downloads are checked against the release's `SHA256SUMS.txt`.

Your setup is saved in `%APPDATA%\UltraKeys\config.json`. Settings > General can export and import it, and restore
one of the daily copies in the `backups` folder beside it. The statistics are kept separately in `stats.json`, and learned words in `words.json`. If a
`config.json` sits next to `UltraKeys.exe`, UltraKeys uses that file instead, which makes a USB-stick copy possible.

## Build

AutoHotkey v2 and Inno Setup 6 are needed (`winget install AutoHotkey.AutoHotkey JRSoftware.InnoSetup`).

| Command | Result |
|---|---|
| Run `UltraKeys.ahk` | Runs from source |
| `.\publish.ps1` | Builds `artifacts\publish\UltraKeys.exe`, `artifacts\installer\UltraKeys-Setup-<version>.exe` and `artifacts\SHA256SUMS.txt` |
| `.\publish.ps1 -SkipInstaller` | Builds only the exe |

## License

MIT.

The released exe contains the AutoHotkey v2 interpreter, which is under the GNU GPL v2. See [THIRD-PARTY-NOTICES.txt](THIRD-PARTY-NOTICES.txt).
