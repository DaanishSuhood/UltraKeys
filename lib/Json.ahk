; ============================================================================
;  JSON - just enough for UltraKeys's own files
; ============================================================================
; Objects load as Map and arrays as Array; true/false load as 1/0 and null as "".
; Dumping writes Maps as objects (keys in Map order, which is sorted), Arrays as
; arrays, AHK numbers as numbers and everything else as strings.

JsonLoad(text) {
    pos := 1
    ; A UTF-8 BOM read as text.
    if SubStr(text, 1, 1) = Chr(0xFEFF)
        pos := 2
    v := _JsonValue(text, &pos)
    _JsonSkip(text, &pos)
    if pos <= StrLen(text)
        throw ValueError("unexpected text at position " pos)
    return v
}

_JsonSkip(s, &pos) {
    if RegExMatch(s, "A)[ \t\r\n]+", &m, pos)
        pos += m.Len
}

_JsonValue(s, &pos) {
    _JsonSkip(s, &pos)
    ch := SubStr(s, pos, 1)
    switch ch {
        case "{":
            obj := Map()
            pos++
            _JsonSkip(s, &pos)
            if SubStr(s, pos, 1) = "}" {
                pos++
                return obj
            }
            loop {
                _JsonSkip(s, &pos)
                if SubStr(s, pos, 1) != '"'
                    throw ValueError("expected a key at position " pos)
                key := _JsonString(s, &pos)
                _JsonSkip(s, &pos)
                if SubStr(s, pos, 1) != ":"
                    throw ValueError("expected : at position " pos)
                pos++
                obj[key] := _JsonValue(s, &pos)
                _JsonSkip(s, &pos)
                ch := SubStr(s, pos++, 1)
                if ch = "}"
                    return obj
                if ch != ","
                    throw ValueError("expected , or } at position " (pos - 1))
            }
        case "[":
            arr := []
            pos++
            _JsonSkip(s, &pos)
            if SubStr(s, pos, 1) = "]" {
                pos++
                return arr
            }
            loop {
                arr.Push(_JsonValue(s, &pos))
                _JsonSkip(s, &pos)
                ch := SubStr(s, pos++, 1)
                if ch = "]"
                    return arr
                if ch != ","
                    throw ValueError("expected , or ] at position " (pos - 1))
            }
        case '"':
            return _JsonString(s, &pos)
    }
    if RegExMatch(s, "A)-?\d+(\.\d+)?([eE][+-]?\d+)?", &m, pos) {
        pos += m.Len
        return m[1] = "" && !InStr(m[0], "e") && !InStr(m[0], "E") ? Integer(m[0]) : Float(m[0])
    }
    for word, val in Map("true", 1, "false", 0, "null", "") {
        if SubStr(s, pos, StrLen(word)) == word {
            pos += StrLen(word)
            return val
        }
    }
    throw ValueError("unexpected " (ch = "" ? "end of text" : "'" ch "'") " at position " pos)
}

_JsonString(s, &pos) {
    if !RegExMatch(s, 'A)"((?:[^"\\]++|\\.)*+)"', &m, pos)
        throw ValueError("unterminated string at position " pos)
    pos += m.Len
    raw := m[1]
    if !InStr(raw, "\")
        return raw
    out := "", i := 1
    while j := InStr(raw, "\", true, i) {
        out .= SubStr(raw, i, j - i)
        c := SubStr(raw, j + 1, 1)
        switch c, true {
            case "n": out .= "`n"
            case "r": out .= "`r"
            case "t": out .= "`t"
            case "b": out .= "`b"
            case "f": out .= "`f"
            case "u":
                out .= Chr(Integer("0x" SubStr(raw, j + 2, 4)))
                i := j + 6
                continue
            default: out .= c     ; \" \\ \/
        }
        i := j + 2
    }
    return out SubStr(raw, i)
}

JsonDump(v, indent := "  ", lvl := "") {
    inner := lvl indent
    if v is Map {
        if !v.Count
            return "{}"
        out := "{"
        for k, x in v
            out .= (A_Index > 1 ? "," : "") "`n" inner _JsonQuote(String(k)) ": " JsonDump(x, indent, inner)
        return out "`n" lvl "}"
    }
    if v is Array {
        if !v.Length
            return "[]"
        out := "["
        for x in v
            out .= (A_Index > 1 ? "," : "") "`n" inner JsonDump(IsSet(x) ? x : "", indent, inner)
        return out "`n" lvl "]"
    }
    if v is Number
        return String(v)
    return _JsonQuote(String(v))
}

_JsonQuote(s) {
    s := StrReplace(s, "\", "\\")
    s := StrReplace(s, '"', '\"')
    s := StrReplace(s, "`n", "\n")
    s := StrReplace(s, "`r", "\r")
    s := StrReplace(s, "`t", "\t")
    while RegExMatch(s, "[\x00-\x1F]", &m)
        s := StrReplace(s, m[0], Format("\u{:04x}", Ord(m[0])))
    return '"' s '"'
}
