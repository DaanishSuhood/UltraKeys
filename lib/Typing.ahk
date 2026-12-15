; ============================================================================
;  Typing watcher: feeds the inline calculator and auto-complete
; ============================================================================
; One visible InputHook sees every character and the keys that move the caret,
; and passes them on. Nothing is kept here. It ignores what UltraKeys itself
; sends (I1): its own text never counts, while a test driver with SendLevel 1
; does, as for hotstrings. A key taken by a hotkey doesn't reach it.

TypingHook := ""

TypingInit() {
    global TypingHook
    ih := InputHook("V I1 L0")
    ih.OnChar := TypingChar
    ih.OnKeyDown := TypingKey
    ih.KeyOpt("{Left}{Right}{Up}{Down}{Home}{End}{PgUp}{PgDn}{Delete}{Enter}{NumpadEnter}{Tab}{Escape}{Backspace}", "N")
    ih.Start()
    TypingHook := ih
    ; A click can move the caret. The ~ lets the click through untouched.
    HotIf()
    Hotkey("~*LButton", TypingClick, "On S")
}

TypingChar(ih, ch) {
    CalcChar(ch)
    ComChar(ch)
}

TypingKey(ih, vk, sc) {
    key := GetKeyName(Format("vk{:x}sc{:x}", vk, sc))
    CalcKey(key)
    ComKey(key)
}

TypingClick(*) {
    CalcReset()
    ComClick()
}
