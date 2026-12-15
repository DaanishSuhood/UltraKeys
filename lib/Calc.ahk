; ============================================================================
;  Inline calculator: =12*7= turns into 84
; ============================================================================
; Hotstrings can't match a pattern, so a visible InputHook watches what is
; typed and keeps the last few characters. When an "=" closes "=<sum>=", the
; sum is worked out and the whole thing is replaced by the answer.
;
; Rules that keep it out of the way: no spaces inside; the first "=" must not
; follow a letter, digit, "_", "=" or a closing bracket (so a=1+2= in code stays);
; the sum needs at least one operation (so =5= stays). Anything that may move
; the caret - arrows, Enter, Tab, a click, another window, a paste - forgets
; what was typed, so the backspaces never land somewhere else.
;
; The hook ignores what UltraKeys itself sends (I1): its own text never
; counts, while a test driver with SendLevel 1 does, as for hotstrings.

CalcBuf := "", CalcWin := 0, CalcHook := ""

CalcInit() {
    global CalcHook
    ih := InputHook("V I1 L0")
    ih.OnChar := CalcChar
    ih.OnKeyDown := CalcKey
    ih.KeyOpt("{Left}{Right}{Up}{Down}{Home}{End}{PgUp}{PgDn}{Delete}{Enter}{NumpadEnter}{Tab}{Escape}{Backspace}", "N")
    ih.Start()
    CalcHook := ih
    ; A click can move the caret. The ~ lets the click through untouched.
    HotIf()
    Hotkey("~*LButton", (*) => CalcReset(), "On S")
}

CalcReset() {
    global CalcBuf := ""
}

CalcKey(ih, vk, sc) {
    global CalcBuf
    if GetKeyName(Format("vk{:x}", vk)) = "Backspace"
        CalcBuf := SubStr(CalcBuf, 1, -1)
    else
        CalcBuf := ""
}

CalcChar(ih, ch) {
    global CalcBuf, CalcWin
    if A_IsSuspended || !Setting("calcEnabled") {
        CalcBuf := ""
        return
    }
    hwnd := WinExist("A")
    if hwnd != CalcWin || Ord(ch) < 32 {
        ; Another window, or a control character such as Ctrl+V's.
        CalcWin := hwnd
        CalcBuf := ""
        if Ord(ch) < 32
            return
    }
    CalcBuf := SubStr(CalcBuf ch, -60)
    if ch != "=" || !RegExMatch(CalcBuf, "(?:^|[^\w)\].=])(=([^=\s]{1,50})=)$", &m)
        return
    r := CalcEval(m[2])
    if r = "" || !AutoAllowed()
        return
    CalcBuf := ""
    Send("{Backspace " StrLen(m[1]) "}")
    SendText(r)
    StatsCalc()
}

; The answer as text, or "" if it isn't a sum (letters, nothing to do,
; a division by zero).
CalcEval(expr) {
    expr := StrReplace(StrReplace(StrReplace(expr, "x", "*"), "×", "*"), "÷", "/")
    if !RegExMatch(expr, "^[0-9.+\-*/^%()]+$")
        return ""
    p := {s: expr, i: 1, ops: 0}
    try {
        v := _CalcSum(p)
        if p.i <= StrLen(p.s) || !p.ops || !(Abs(v) < 1e300)
            return ""
    } catch {
        return ""
    }
    return CalcFormat(v)
}

; 84, 0.5, 3.3333333333; no trailing zeros, no "-0".
CalcFormat(v) {
    if v is Integer
        return String(v)
    if Abs(v) >= 1e15
        return Abs(v) < 1e21 ? Format("{:.0f}", v) : Format("{:.15g}", v)
    v := Round(v, 10)
    if v = Integer(v)
        return String(Integer(v))
    s := RTrim(RTrim(Format("{:.10f}", v), "0"), ".")
    return s = "-0" ? "0" : s
}

; sum := term (("+" | "-") term)*
_CalcSum(p) {
    v := _CalcTerm(p)
    while (c := SubStr(p.s, p.i, 1)) = "+" || c = "-" {
        p.i++, p.ops++
        v := _CalcOp(c, v, _CalcTerm(p))
    }
    return v
}

; term := power (("*" | "/") power)*
_CalcTerm(p) {
    v := _CalcPower(p)
    while (c := SubStr(p.s, p.i, 1)) = "*" || c = "/" {
        p.i++, p.ops++
        r := _CalcPower(p)
        v := _CalcOp(c, v, r)
    }
    return v
}

; power := unary ("^" power)?      right to left: 2^3^2 is 2^9
_CalcPower(p) {
    v := _CalcUnary(p)
    if SubStr(p.s, p.i, 1) = "^" {
        p.i++, p.ops++
        e := _CalcPower(p)
        if v = 0 && e < 0
            throw ZeroDivisionError()
        if v < 0 && e != Integer(e)
            throw ValueError("no real root")
        v := _CalcOp("^", v, e)
    }
    return v
}

; unary := ("-" | "+") unary | atom "%"*
_CalcUnary(p) {
    c := SubStr(p.s, p.i, 1)
    if c = "-" || c = "+" {
        p.i++
        v := _CalcUnary(p)
        return c = "-" ? -v : v
    }
    v := _CalcAtom(p)
    while SubStr(p.s, p.i, 1) = "%" {
        p.i++, p.ops++
        v := Float(v) / 100
    }
    return v
}

; atom := number | "(" sum ")"
_CalcAtom(p) {
    if SubStr(p.s, p.i, 1) = "(" {
        p.i++
        v := _CalcSum(p)
        if SubStr(p.s, p.i, 1) != ")"
            throw ValueError("missing )")
        p.i++
        return v
    }
    if !RegExMatch(p.s, "A)(\d+\.?\d*|\.\d+)", &m, p.i)
        throw ValueError("number expected")
    p.i += m.Len
    ; Past 18 digits a whole number would overflow 64 bits.
    return InStr(m[1], ".") || StrLen(m[1]) > 18 ? Float(m[1]) : Integer(m[1])
}

; Whole numbers stay whole (64-bit) while the answer fits, so a big product
; isn't rounded off; anything else is worked out in floating point.
_CalcOp(op, a, b) {
    if op = "/" && b = 0
        throw ZeroDivisionError()
    whole := a is Integer && b is Integer
    switch op {
        case "+": f := Float(a) + b
        case "-": f := Float(a) - b
        case "*": f := Float(a) * b
        case "/": return whole && !Mod(a, b) ? a // b : Float(a) / b
        case "^":
            f := Float(a) ** b
            whole := whole && b >= 0
    }
    if !whole || Abs(f) >= 9e18
        return f
    switch op {
        case "+": return a + b
        case "-": return a - b
        case "*": return a * b
        case "^": return a ** b
    }
}
