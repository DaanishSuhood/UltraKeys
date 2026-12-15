; ============================================================================
;  Auto-correct: a typo list fixed as you type
; ============================================================================
; Cfg["autocorrect"] is [{typo, fix}]. Each typo is a whole-word hotstring that
; fires on a space, Enter or punctuation, like a snippet. A typo written in
; small letters also catches the word typed Capitalised or in CAPITALS, and the
; fix follows suit ("teh" -> "the", "Teh" -> "The", "TEH" -> "THE"); a typo with
; capitals in it matches only exactly as written. AutoHotkey can match case
; itself, but only for plain replacement text, and these must be functions so
; the statistics can count them: so each case gets its own case-sensitive
; hotstring.
;
; They work wherever snippets do, except in the programs in autoExcluded
; (settings > Auto-correct), which also stops the inline calculator there. A
; typo that is also a snippet's abbreviation is left to the snippet.

AutoExcludedApps := []

; Nothing fires in excluded programs (settings > General) nor in the ones
; listed for auto-correct and the calculator.
AutoAllowed(*) => BindingAllowed() && !AppMatch(AutoExcludedApps, WinExist("A"))

; Registers the typo hotstrings. Called by ApplyBindings, which switches them
; off again with the rest.
AutoCorrectBind() {
    global AutoExcludedApps, BoundHotstrings, BindErrors
    AutoExcludedApps := ParseApps(Setting("autoExcluded"))
    if !Setting("autocorrectEnabled")
        return
    taken := Map()
    for s in Cfg["snippets"]
        if s.Get("enabled", 1) && s.Get("abbr", "") != ""
            taken[StrLower(s["abbr"])] := true
    HotIf(AutoAllowed)
    for t in Cfg["autocorrect"] {
        if taken.Has(StrLower(t["typo"]))
            continue
        for v in TypoVariants(t["typo"], t["fix"]) {
            key := ":C:" v[1]
            try {
                Hotstring(key, AutoFix.Bind(t["typo"], v[2]), "On")
                BoundHotstrings.Push([AutoAllowed, key])
            } catch as err {
                BindErrors.Push("Typo '" t["typo"] "': " err.Message)
            }
        }
    }
    HotIf()
}

; [[typed, fix], ...]: what to catch and what each becomes.
TypoVariants(typo, fix) {
    if !(typo == StrLower(typo))
        return [[typo, fix]]
    out := [[typo, fix]], seen := Map(typo, true)
    for pair in [[TitleFirst(typo), TitleFirst(fix)], [StrUpper(typo), StrUpper(fix)]] {
        ; "i" -> "I": typing "I" already is the fix.
        if seen.Has(pair[1]) || pair[1] == pair[2]
            continue
        seen[pair[1]] := true
        out.Push(pair)
    }
    return out
}

; "the" -> "The"; the rest is left as it is ("iphone" -> "IPhone" stays the
; user's choice of fix).
TitleFirst(s) => StrUpper(SubStr(s, 1, 1)) SubStr(s, 2)

AutoFix(typo, fix, *) {
    ; The hotstring erased the typo and held back the key that ended it.
    SendText(fix A_EndChar)
    StatsTypo(typo)
}

; Keeps well-formed entries, the first of each typo.
TypoListNormalize(list) {
    out := [], seen := Map()
    if !(list is Array)
        return out
    for t in list {
        if !(t is Map)
            continue
        typo := t.Get("typo", ""), fix := t.Get("fix", "")
        if typo is Object || fix is Object || TypoProblem(typo, fix) != ""
            continue
        if seen.Has(TypoKey(typo))
            continue
        seen[TypoKey(typo)] := true
        out.Push(Map("typo", typo, "fix", fix))
    }
    return out
}

; Typos in small letters are one entry whatever the case; others are exact.
TypoKey(typo) => typo == StrLower(typo) ? typo : "=" typo

; "" when a typo and its fix can be used; otherwise why not.
TypoProblem(typo, fix) {
    if typo = ""
        return "Type the typo."
    if RegExMatch(typo, "\s")
        return "A typo is one word: it can't hold spaces, tabs or line breaks."
    if StrLen(typo) > 40
        return "A typo can be at most 40 characters long."
    if fix = ""
        return "Type the fix."
    if RegExMatch(fix, "[\r\n\t]")
        return "A fix is one line."
    if fix == typo
        return "The fix is the same as the typo."
    return ""
}

TypoIndex(typo, except := 0) {
    for i, t in Cfg["autocorrect"]
        if i != except && TypoKey(t["typo"]) == TypoKey(typo)
            return i
    return 0
}

; A starter list of common English misspellings. Only words that are never
; right as typed: no "cant", "wont", "ill" or "were".
CommonTypos() {
    static pairs := "
    (Join|
        abotu=about|abscence=absence|accomodate=accommodate|accomodation=accommodation|accross=across
        acheive=achieve|acheived=achieved|acknowlege=acknowledge|adn=and|adress=address|agian=again
        agressive=aggressive|alot=a lot|allready=already|alwasy=always|alwyas=always|amoung=among
        apparantly=apparently|appearence=appearance|arguement=argument|aroudn=around|basicly=basically
        becasue=because|becuase=because|beacuse=because|begining=beginning|beleive=believe|belive=believe
        buisness=business|calender=calendar|catagory=category|certianly=certainly|cheif=chief
        collegue=colleague|comming=coming|commitee=committee|completly=completely|concious=conscious
        couldnt=couldn't|definately=definitely|definitly=definitely|desicion=decision|didnt=didn't
        diffrent=different|dilemna=dilemma|disapear=disappear|disapoint=disappoint|doesnt=doesn't
        dont=don't|embarass=embarrass|enviroment=environment|exagerate=exaggerate|excercise=exercise
        existance=existence|experiance=experience|familar=familiar|finaly=finally|foriegn=foreign
        freind=friend|goverment=government|gaurd=guard|happend=happened|harrass=harass|havent=haven't
        hte=the|immediatly=immediately|independant=independent|interupt=interrupt|isnt=isn't
        knowlege=knowledge|liason=liaison|libary=library|maintainance=maintenance|millenium=millennium
        mispell=misspell|neccessary=necessary|necesary=necessary|noticable=noticeable|occassion=occasion
        occured=occurred|occurence=occurrence|ocurred=occurred|peice=piece|perhpas=perhaps
        persistant=persistent|posession=possession|prefered=preferred|probaly=probably|probelm=problem
        publically=publicly|realy=really|reccomend=recommend|recomend=recommend|recieve=receive
        recieved=received|refered=referred|relevent=relevant|remeber=remember|responsability=responsibility
        rythm=rhythm|seperate=separate|seperately=separately|shouldnt=shouldn't|sieze=seize
        similiar=similar|sincerly=sincerely|speach=speech|succesful=successful|successfull=successful
        suprise=surprise|teh=the|tehy=they|theyre=they're|thier=their|thsi=this|tihs=this
        threshhold=threshold|tommorow=tomorrow|tomorow=tomorrow|tounge=tongue|truely=truly|untill=until
        usualy=usually|wasnt=wasn't|whcih=which|wich=which|wierd=weird|wiht=with|wouldnt=wouldn't
        yuo=you|youre=you're
    )"
    out := []
    for pair in StrSplit(RegExReplace(pairs, "\s+"), "|") {
        kv := StrSplit(pair, "=")
        ; "a lot" lost its space with the rest of the white space.
        out.Push(Map("typo", kv[1], "fix", kv[1] = "alot" ? "a lot" : kv[2]))
    }
    return out
}

; --- The Auto-correct tab ----------------------------------------------------

AutoTabBuild(g) {
    g.AddCheckbox("vAcEnabled x25 y47", "Fix typos as I type").OnEvent("Click", (*) => SettingsSave())
    filter := g.AddEdit("vAcFilter x290 y44 w250")
    SendMessage(0x1501, true, StrPtr("Filter..."), filter)
    filter.OnEvent("Change", (*) => AutoFill())
    g.AddText("vAcCount x550 y47 w100 cGray", "")
    g.AddText("x25 y72 w740 r2 cGray", "Whole words only, fixed when you type a space, Enter or punctuation after them. "
        . "A typo in small letters also catches it Capitalised or in CAPITALS.")
    lv := g.AddListView("vAcList x25 y108 w625 h222 -Multi +LV0x10000", ["Typo", "Fix"])
    lv.ModifyCol(1, 220), lv.ModifyCol(2, 380)
    lv.OnEvent("DoubleClick", (*) => AutoEdit())
    lv.OnNotify(-155, (ctrl, lParam) => NumGet(lParam, 3 * A_PtrSize, "UShort") = 0x2E && AutoDelete())
    lv.OnNotify(-4, (*) => AutoEdit())
    g.AddButton("x660 y108 w105", "Add...").OnEvent("Click", (*) => AutoEditor(0))
    g.AddButton("x660 y138 w105", "Edit...").OnEvent("Click", (*) => AutoEdit())
    g.AddButton("x660 y168 w105", "Delete").OnEvent("Click", (*) => AutoDelete())
    g.AddButton("x660 y218 w105", "Common typos...").OnEvent("Click", (*) => AutoAddCommon())

    g.AddCheckbox("vCalcEnabled x25 y347", "Inline calculator: type =12*7= anywhere and it turns into 84")
        .OnEvent("Click", (*) => SettingsSave())
    g.AddText("x43 y368 w720 cGray", "+ - * / and ^ (power), brackets, and % (200*15% is 30). x works for *. "
        . "No spaces inside, and the first = can't follow a letter, so code like a=1+2= is left alone.")
    g.AddText("x25 y405 w720", "Don't fix typos or calculate in these programs (code editors, terminals):")
    g.AddEdit("vAutoExcluded x25 y425 w600").OnEvent("Change", (*) => SettingsSaveSoon())
    g.AddButton("x635 y424 w130", "Add a running one...").OnEvent("Click",
        (*) => RunningProgramsMenu((name) => (AppendApp(SetGui["AutoExcluded"], name), SettingsSave())))
}

AutoTabLoad() {
    SetGui["AcEnabled"].Value := Setting("autocorrectEnabled")
    SetGui["CalcEnabled"].Value := Setting("calcEnabled")
    SetGui["AutoExcluded"].Value := Setting("autoExcluded")
    AutoFill()
}

AutoTabSave(st) {
    st["autocorrectEnabled"] := SetGui["AcEnabled"].Value
    st["calcEnabled"] := SetGui["CalcEnabled"].Value
    st["autoExcluded"] := Trim(SetGui["AutoExcluded"].Value)
}

; Fills the list, sorted by typo; AcRows maps list rows to Cfg["autocorrect"].
AutoFill(select := "") {
    global AcRows := []
    lv := SetGui["AcList"]
    filter := Trim(SetGui["AcFilter"].Value)
    order := []
    for i, t in Cfg["autocorrect"]
        if filter = "" || InStr(t["typo"] " " t["fix"], filter)
            order.Push(i)
    order := SortIdx(order, (a, b) => StrCompare(Cfg["autocorrect"][a]["typo"], Cfg["autocorrect"][b]["typo"]))
    lv.Opt("-Redraw")
    lv.Delete()
    for i in order {
        t := Cfg["autocorrect"][i]
        lv.Add(t["typo"] == select ? "Select Focus Vis" : "", t["typo"], t["fix"])
        AcRows.Push(i)
    }
    lv.Opt("+Redraw")
    n := Cfg["autocorrect"].Length
    SetGui["AcCount"].Text := (filter != "" ? order.Length " of " : "") n (n = 1 ? " typo" : " typos")
}

; Sorts a short list of indexes with a compare function (insertion sort).
SortIdx(arr, cmp) {
    out := []
    for x in arr {
        j := out.Length
        while j >= 1 && cmp(out[j], x) > 0
            j--
        out.InsertAt(j + 1, x)
    }
    return out
}

AutoSelected() {
    row := SetGui["AcList"].GetNext(0)
    return row && row <= AcRows.Length ? AcRows[row] : 0
}

AutoEdit() {
    if i := AutoSelected()
        AutoEditor(i)
}

AutoDelete() {
    if !(i := AutoSelected())
        return
    t := Cfg["autocorrect"][i]
    if MsgBox("Stop fixing '" t["typo"] "'?", AppName, "YesNo Icon? Owner" SetGui.Hwnd) != "Yes"
        return
    Cfg["autocorrect"].RemoveAt(i)
    SettingsCommit()
    AutoFill()
}

AutoEditor(idx) {
    t := idx ? Cfg["autocorrect"][idx] : Map("typo", "", "fix", "")
    d := EditorOpen(idx ? "Edit typo" : "New typo")
    d.AddText("xm", "Typo - the word as it is mistyped:")
    typo := d.AddEdit("xm w380", t["typo"])
    d.AddText("xm y+12", "Fix - what it becomes:")
    fix := d.AddEdit("xm w380", t["fix"])
    d.AddText("xm w380 cGray", "Write the typo in small letters to catch every case, or with capitals to "
        . "catch only exactly that.")
    EditorButtons(d, Save)
    d.Show()
    typo.Focus()

    Save(*) {
        ty := Trim(typo.Value), fx := Trim(fix.Value)
        if (why := TypoProblem(ty, fx)) != ""
            return EditorError(d, why)
        if other := TypoIndex(ty, idx)
            return EditorError(d, "'" Cfg["autocorrect"][other]["typo"] "' is already fixed to '"
                . Cfg["autocorrect"][other]["fix"] "'.")
        for s in Cfg["snippets"]
            if s.Get("enabled", 1) && StrLower(s.Get("abbr", "")) = StrLower(ty)
                return EditorError(d, "'" ty "' is a snippet's abbreviation; the snippet would win.")
        if idx {
            t["typo"] := ty, t["fix"] := fx
        } else {
            Cfg["autocorrect"].Push(Map("typo", ty, "fix", fx))
        }
        EditorClose(d)
        SettingsCommit()
        SetGui["AcFilter"].Value := ""
        AutoFill(ty)
    }
}

; Adds the starter list's typos that aren't in the list yet.
AutoAddCommon() {
    added := 0
    for t in CommonTypos() {
        if TypoIndex(t["typo"])
            continue
        Cfg["autocorrect"].Push(t)
        added++
    }
    if !added
        return SettingsStatus("Every common typo is already in the list.")
    SettingsCommit()
    AutoFill()
    SettingsStatus("Added " added " common typos.")
}
