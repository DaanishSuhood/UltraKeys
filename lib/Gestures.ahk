; ============================================================================
;  Mouse gestures
; ============================================================================
; Hold the gesture button (right by default), draw, release. A gesture is the
; moves made, separated by spaces: U D L R, plus the diagonals UL UR DL DR when
; settings > Gestures turns on 8 directions. "D R" is down then right; "DR" is
; one diagonal move. Releasing without moving is an ordinary click. Off until
; turned on in settings > Gestures.

GestureMoves := ["U", "D", "L", "R", "UL", "UR", "DL", "DR"]
GestureArrowMap := Map("U", "↑", "D", "↓", "L", "←", "R", "→", "UL", "↖", "UR", "↗", "DL", "↙", "DR", "↘")

GestureDown(thisHotkey) {
    btn := RegExReplace(thisHotkey, "^[~*$]+")
    CoordMode("Mouse", "Screen")
    MouseGetPos(, , &win)
    path := GestureTrack(btn, GestureTip)
    ToolTip(, , , 3)

    if path = "" {
        ; No gesture: give the app its click after all.
        Send("{" btn "}")
        return
    }
    g := GestureFind(path, win)
    if !g {
        Notify("No gesture for " GestureArrows(path))
        return
    }
    ; The gesture is about the window it was drawn on.
    try WinActivate(win)
    RunItem(g)
}

GestureTip(path) {
    MouseGetPos(, , &win)
    g := GestureFind(path, win)
    ToolTip(GestureArrows(path) (g ? "   " g.Get("name", "") : ""), , , 3)
}

; Follows the mouse while btn is held and returns the moves, "" if it barely
; moved. onMove(path) is called each time a move is added.
GestureTrack(btn, onMove := "") {
    eight := Setting("gesture8")
    ; Diagonals need a longer stretch, or a slightly wobbly line reads as two moves.
    step := eight ? 40 : 30
    CoordMode("Mouse", "Screen")
    MouseGetPos(&x0, &y0)
    moves := [], last := ""
    while GetKeyState(btn, "P") {
        MouseGetPos(&x, &y)
        dx := x - x0, dy := y - y0
        if dx * dx + dy * dy >= step * step {
            dir := GestureDir(dx, dy, eight)
            if dir != last {
                moves.Push(dir), last := dir
                if onMove
                    onMove(GestureJoin(moves))
            }
            x0 := x, y0 := y
        }
        Sleep(10)
    }
    return GestureJoin(moves)
}

GestureDir(dx, dy, eight) {
    if !eight
        return Abs(dx) > Abs(dy) ? (dx > 0 ? "R" : "L") : (dy > 0 ? "D" : "U")
    ; Eight 45° sectors, 0 = right, counting anticlockwise (screen y grows down).
    angle := DllCall("msvcrt\atan2", "Double", -dy, "Double", dx, "Cdecl Double") * 57.29578
    sector := Mod(Round(angle / 45) + 8, 8)
    return ["R", "UR", "U", "UL", "L", "DL", "D", "DR"][sector + 1]
}

GestureJoin(moves) {
    out := ""
    for m in moves
        out .= (A_Index > 1 ? " " : "") m
    return out
}

GestureFind(path, hwnd := 0) {
    for g in Cfg["gestures"]
        if g.Get("enabled", 1) && GestureNormalize(g.Get("gesture", "")) == path && ItemAllowedIn(g, hwnd)
            return g
    return ""
}

GestureArrows(path) {
    out := ""
    for m in StrSplit(path, " ")
        out .= GestureArrowMap.Get(m, m)
    return out
}

; What the user typed, cleaned up into moves separated by spaces. A token that
; is a diagonal (UL UR DL DR) stays one move; any other is split into letters,
; so "UD" is up then down. Repeats fold together.
GestureNormalize(text) {
    moves := []
    for tok in StrSplit(RegExReplace(StrUpper(text), "[^UDLR]+", " "), " ") {
        if tok = ""
            continue
        if tok ~= "^(UL|UR|DL|DR)$"
            parts := [tok]
        else
            parts := StrSplit(tok)
        for p in parts
            if !moves.Length || moves[moves.Length] != p
                moves.Push(p)
    }
    return GestureJoin(moves)
}

GestureHasDiagonal(path) => RegExMatch(" " path " ", " (UL|UR|DL|DR) ")
