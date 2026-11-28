#Requires AutoHotkey v2.0
#SingleInstance Force
; ==========================================================
;   DUM MUS  –  Stupid Hackathon 2026 (Total Shuffle - 5x5)
; ----------------------------------------------------------
;   Muspekaren är stenhårt fastlåst.
;   De 5 input-sätten (Vänster, Höger, Scroll ner, Scroll upp, Skaka)
;   styr de 5 funktionerna (Upp, Ner, Höger, Vänster, Klicka).
;
;     Mittenklick       -> SHUFFLAR ALLA 5 FUNKTIONER!
;     Ctrl + Esc        -> NÖDSTOPP (avslutar skriptet)
;     Ctrl + Alt + P    -> PAUS (av/på)
; ==========================================================

CoordMode "Mouse", "Screen"
SetDefaultMouseSpeed 0

STEG            := 15     ; pixlar per steg
KLICK_PAUS_MS   := 400    ; nedkylning efter en skak-trigger
SKAK_DISTANS    := 120    ; hur mycket du måste skaka musen
SKAK_TID_MS     := 400    ; tidsfönster för skakningen

global pausad       := false
global senasteKlick := 0
global skakStartTid := 0
global skakSumma    := 0

; Alla 5 funktioner: [typ, dx, dy, namn]
; Ordning i arrayen motsvarar input:
;   [1] Vänsterklick
;   [2] Högerklick
;   [3] Scroll ner
;   [4] Scroll upp
;   [5] Skaka musen
global funktioner := [
    ["flytt",  0, -STEG, "UPP"],
    ["flytt",  0,  STEG, "NER"],
    ["flytt",  STEG,  0, "HÖGER"],
    ["flytt", -STEG,  0, "VÄNSTER"],
    ["klick",  0,     0, "KLICKA"]
]

MouseGetPos &fastX, &fastY
global fastX, fastY

; 1. Blockera all fysisk musrörelse i Windows direkt
BlockInput "MouseMove"

; 2. Registrera Raw Input så vi läser musens laser direkt
doltFonster := Gui()
rid := Buffer(8 + A_PtrSize, 0)
NumPut("UShort", 1, rid, 0)          ; Generic Desktop
NumPut("UShort", 2, rid, 2)          ; Mouse
NumPut("UInt", 0x00000100, rid, 4)   ; RIDEV_INPUTSINK
NumPut("Ptr", doltFonster.Hwnd, rid, 8)
DllCall("RegisterRawInputDevices", "Ptr", rid, "UInt", 1, "UInt", rid.Size)
OnMessage(0x00FF, FangaRawInput)     ; WM_INPUT

OnExit(StadaUpp)
TrayTip "Dum mus (5-way Shuffle) igång!", "Mittenklick = slumpa ALLT. Ctrl+Esc = nödstopp", 1

; ---------- Knapparna ----------
#HotIf !pausad
LButton::   KorFunktion(1)
RButton::   KorFunktion(2)
WheelDown:: KorFunktion(3)
WheelUp::   KorFunktion(4)

MButton:: {
    ShufflaFunktioner()
    ToolTip "🎲 ALLT SHUFFLAT!`n"
        . "Vänster: "    funktioner[1][4] "`n"
        . "Höger: "      funktioner[2][4] "`n"
        . "Scroll ner: " funktioner[3][4] "`n"
        . "Scroll upp: " funktioner[4][4] "`n"
        . "Skaka mus: "  funktioner[5][4]
    SetTimer () => ToolTip(), -2500
}

XButton1::return
XButton2::return
#HotIf

^Esc::ExitApp

^!p:: {
    global pausad := !pausad
    if pausad {
        BlockInput "MouseMoveOff"
        ToolTip "⏸ Pausad"
    } else {
        global fastX, fastY
        MouseGetPos &fastX, &fastY
        BlockInput "MouseMove"
        ToolTip "▶ Igång igen"
    }
    SetTimer () => ToolTip(), -1000
}

; ---------- Funktioner ----------
KorFunktion(index) {
    global funktioner
    vald := funktioner[index]
    if (vald[1] = "flytt") {
        Flytta(vald[2], vald[3])
    } else {
        SetTimer UtforRiktigtKlick, -1
    }
}

ShufflaFunktioner() {
    global funktioner
    gammalOrdning := ""
    for f in funktioner
        gammalOrdning .= f[4]

    ; Fisher-Yates shuffle över alla 5 platser
    loop {
        i := funktioner.Length
        while (i > 1) {
            j := Random(1, i)
            temp := funktioner[i]
            funktioner[i] := funktioner[j]
            funktioner[j] := temp
            i--
        }
        nyOrdning := ""
        for f in funktioner
            nyOrdning .= f[4]
    } until (nyOrdning != gammalOrdning)
}

Flytta(dx, dy) {
    global fastX, fastY
    fastX := Clamp(fastX + dx, SysGet(76), SysGet(76) + SysGet(78) - 1)
    fastY := Clamp(fastY + dy, SysGet(77), SysGet(77) + SysGet(79) - 1)
    MouseMove fastX, fastY, 0
}

FangaRawInput(wParam, lParam, msg, hwnd) {
    global pausad, senasteKlick, skakStartTid, skakSumma
    if (pausad)
        return

    storlek := 0
    DllCall("GetRawInputData", "Ptr", lParam, "UInt", 0x10000003, "Ptr", 0, "UInt*", &storlek, "UInt", 8 + 2 * A_PtrSize)
    if (storlek = 0)
        return

    buf := Buffer(storlek, 0)
    if (DllCall("GetRawInputData", "Ptr", lParam, "UInt", 0x10000003, "Ptr", buf, "UInt*", &storlek, "UInt", 8 + 2 * A_PtrSize) = -1)
        return

    if (NumGet(buf, 0, "UInt") = 0) {
        headerStorlek := 8 + 2 * A_PtrSize
        usFlags := NumGet(buf, headerStorlek, "UShort")
        if !(usFlags & 0x01) {
            dx := Abs(NumGet(buf, headerStorlek + 12, "Int"))
            dy := Abs(NumGet(buf, headerStorlek + 16, "Int"))

            if (dx > 0 || dy > 0) {
                nu := A_TickCount
                if (nu - skakStartTid > SKAK_TID_MS) {
                    skakStartTid := nu
                    skakSumma := 0
                }

                skakSumma += (dx + dy)

                if (skakSumma >= SKAK_DISTANS && (nu - senasteKlick > KLICK_PAUS_MS)) {
                    senasteKlick := nu
                    skakSumma := 0
                    ; Kör funktion nummer 5 (vad skakningen nu råkar vara!)
                    KorFunktion(5)
                }
            }
        }
    }
}

UtforRiktigtKlick() {
    global fastX, fastY
    Click fastX, fastY, "Down"
    Sleep 40
    Click fastX, fastY, "Up"
}

StadaUpp(*) {
    BlockInput "MouseMoveOff"
}

Clamp(v, lo, hi) => v < lo ? lo : v > hi ? hi : v