; ============================================================
;  Nape Pro Trackball Lock (unofficial)
; ============================================================
; This script is for Keychron Nape Pro users who place the device below the spacebar.
; The main annoyance is that it is nearly impossible not to touch the trackball while typing.
; This script prevents unintended cursor movement from the Nape Pro only,
; while other mice keep working as usual.
;
; How it works:
;   - Raw Input tells the script which device each movement comes from.
;   - When the Nape Pro starts moving, the script blocks cursor movement
;     (and puts back any tiny movement that slipped through). Other mice are not affected.
;   - Holding the activation key (default: Right Ctrl) lets the trackball move the cursor.
;   - While holding the activation key, F/J act as left click (hold to drag)
;     and D/K act as right click.
;
; Requirements:
;   - Windows (tested on Windows 11)
;   - AutoHotkey v2 (https://www.autohotkey.com)
;   - Keychron Launcher, to assign the Right Ctrl keycode to a Nape Pro button
;
; Tested with:
;   - Nape Pro connected through the 2.4 GHz receiver
;     (Bluetooth and USB-C should work too: register each connection type once)
;
; How to use:
;   1. In Keychron Launcher, assign the "Right Ctrl" keycode to a Nape Pro button (e.g. M1).
;      Do NOT use "Scroll Lock": the Nape Pro firmware handles it internally
;      (it toggles trackball scroll mode) and never sends it to the PC.
;   2. Save this .ahk file in a folder you will keep, and run it with AutoHotkey v2.
;   3. On the first run, a tooltip asks you to roll the Nape Pro trackball for ~5 seconds.
;      Do not touch any other mouse during that time. The script identifies the Nape Pro
;      by its hardware ID and saves it to nape_rawinput_lock.ini in the same folder.
;   4. Done. Other mice work as usual, and the Nape Pro moves the cursor only while
;      the activation key is held. (You can change the activation key and click keys
;      in the settings below.)
;   5. (Optional) To start it automatically, put a shortcut to this .ahk file in the Startup folder:
;      Win + R -> shell:startup
;      (C:\Users\<username>\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Startup)
;
; Controls:
;   - Ctrl + Alt + Shift + L : turn the lock on/off
;   - Tray icon menu         : lock on/off, register the Nape Pro again, reset, reload, exit
;
; Notes:
;   - The activation key is matched by scan code (SC11D = Right Ctrl). This also works on
;     Korean keyboard layouts where Right Ctrl acts as the Hanja key.
;   - While the script is running, Right Ctrl and the click keys (while Right Ctrl is held)
;     are consumed by the script and not passed to other programs.
;   - Before replacing this file with a new version, exit the running script from the tray menu.
;   - The script does not log or send any input anywhere. The .ini file stores only the
;     Nape Pro's hardware ID.
;
; Not affiliated with or endorsed by Keychron.
; License: MIT
; ============================================================

#Requires AutoHotkey v2.0
#SingleInstance Force
Persistent

; Holding a key makes Windows send auto-repeat events, and each one counts as a hotkey.
; Raise AutoHotkey's limit so the "hotkeys have been received" warning does not appear.
A_MaxHotkeysPerInterval := 1000
A_HotkeyInterval        := 2000

; ---------------------- Settings ----------------------
ENABLE_KEY      := "SC11D"        ; activation key (scan code). SC11D = Right Ctrl
ENABLE_KEY_NAME := "Right Ctrl"   ; name shown in messages
TOGGLE_HOTKEY   := "^!+l"         ; Ctrl + Alt + Shift + L : lock on/off

; Keys that act as mouse buttons while the activation key is held (scan codes)
;   SC021 = F, SC024 = J, SC020 = D, SC025 = K, SC022 = G, SC023 = H
LEFT_CLICK_KEYS   := ["SC021", "SC024"]   ; F, J -> left click (hold to drag)
RIGHT_CLICK_KEYS  := ["SC020", "SC025"]   ; D, K -> right click
MIDDLE_CLICK_KEYS := []                   ; e.g. ["SC022", "SC023"] (G, H) -> middle click

NAPE_HOLD_MS    := 150      ; keep blocking for this long after the Nape Pro stops moving (ms)
FIX_LEAK        := true     ; put back tiny movement that slips through before blocking starts
LEARN_MS        := 5000     ; how long to roll the trackball during registration (ms)
RUN_AS_ADMIN    := false    ; true: restart as administrator (keeps working on admin windows; UAC prompt each run)
INI_FILE        := A_ScriptDir "\nape_rawinput_lock.ini"   ; registered hardware IDs
; ------------------------------------------------------

if (RUN_AS_ADMIN && !A_IsAdmin) {
    try Run('*RunAs "' A_AhkPath '" /restart "' A_ScriptFullPath '"')
    ExitApp()
}

; Keep input handling responsive even when other programs are busy
ProcessSetPriority("High")

APP_TITLE   := "Nape Pro Trackball Lock"
MENU_TOGGLE := "Lock enabled"
MENU_LEARN  := "Register Nape Pro (roll the trackball)"
MENU_RESET  := "Reset registered devices"

gEnabled       := true      ; lock on/off
gKeyHeld       := false     ; activation key is held
gLearning      := false     ; registration in progress
gElevatedFg    := false     ; an administrator window is in the foreground
gNapeActive    := false     ; the Nape Pro is moving, so blocking is needed
gBlocking      := false     ; physical cursor movement is currently blocked
gLastRawTick   := A_TickCount
gLastNapeTick  := 0         ; last Nape Pro movement (recorded only while armed)
gLastOtherTick := 0         ; last movement from another mouse
gLastX := 0, gLastY := 0, gPosValid := false   ; last known good cursor position
gNameCache     := Map()     ; Raw Input device handle -> device path
gLearnScore    := Map()     ; during registration: device path -> total movement
gNapeIds       := LoadIds() ; registered hardware IDs

; ---------------- Tray menu ----------------
A_TrayMenu.Delete()
A_TrayMenu.Add(MENU_TOGGLE, (*) => SetEnabled(!gEnabled))
A_TrayMenu.Check(MENU_TOGGLE)
A_TrayMenu.Add(MENU_LEARN, StartLearn)
A_TrayMenu.Add(MENU_RESET, ResetIds)
A_TrayMenu.Add()
A_TrayMenu.Add("Reload", (*) => Reload())
A_TrayMenu.Add("Exit", (*) => ExitApp())
UpdateTip()

; ---------------- Hotkeys ----------------
; Create hotkeys before using BlockInput, so the mouse hook stays installed
InstallMouseHook()
Hotkey("*" ENABLE_KEY, EnableKeyDown)       ; no '~': the activation key is not passed to other programs
Hotkey("*" ENABLE_KEY " up", EnableKeyUp)
Hotkey(TOGGLE_HOTKEY, (*) => SetEnabled(!gEnabled))

; ---------------- Keyboard keys as mouse clicks while the activation key is held ----------------
; These hotkeys also stay active while a click is held, so releasing the activation key
; first does not leave a mouse button stuck down.
gClickHeld := Map("Left", false, "Right", false, "Middle", false)
gClickKeys := Map("Left", LEFT_CLICK_KEYS, "Right", RIGHT_CLICK_KEYS, "Middle", MIDDLE_CLICK_KEYS)
gPhysOK      := ""   ; whether physical key state can be read reliably (checked on first press)
gClickPhysOK := ""
HotIf(ClickKeysActive)
for btn, keys in gClickKeys {
    for k in keys {
        Hotkey("*" k, ClickKeyDown.Bind(btn, k))
        Hotkey("*" k " up", ClickKeyUp.Bind(btn))
    }
}
HotIf()

; ---------------- Raw Input registration ----------------
if !RegisterRawMouse(A_ScriptHwnd, true) {
    MsgBox("Failed to register for Raw Input. The script will exit.", APP_TITLE, "Iconx")
    ExitApp()
}
OnMessage(0x00FF, OnRawInput)        ; WM_INPUT
OnMessage(0x00FE, OnDeviceChange)    ; WM_INPUT_DEVICE_CHANGE
OnExit(Cleanup)

SetTimer(Watchdog, 250)
SetTimer(SamplePos, 25)

; ---------------- Start ----------------
if (gNapeIds.Length = 0) {
    TrayTip("First run: let's register your Nape Pro.", APP_TITLE)
    SetTimer(StartLearn, -1500)
} else {
    TrayTip("Hold " ENABLE_KEY_NAME " to move the cursor with the Nape Pro.`n"
          . "Other mice work as usual.`n"
          . "Lock on/off: Ctrl + Alt + Shift + L", APP_TITLE)
}

; ============================================================
;  State management
; ============================================================

; Whether the lock is logically on (block the Nape Pro whenever it moves)
Armed() {
    return gEnabled && !gKeyHeld && !gLearning && !gElevatedFg && gNapeIds.Length > 0
}

; Turn physical cursor blocking on or off to match the current state
Apply() {
    global gBlocking
    want := Armed() && gNapeActive
    if (want = gBlocking)
        return
    gBlocking := want
    BlockInput(want ? "MouseMove" : "MouseMoveOff")
}

SetEnabled(state, note := "") {
    global gEnabled
    gEnabled := state
    if state
        A_TrayMenu.Check(MENU_TOGGLE)
    else
        A_TrayMenu.Uncheck(MENU_TOGGLE)
    Apply()
    if (note = "")
        note := state ? "Lock on" : "Lock off (all mice move freely)"
    TrayTip(note, APP_TITLE)
}

EnableKeyDown(*) {
    global gKeyHeld, gPhysOK
    if gKeyHeld                  ; ignore auto-repeat while the key is held
        return
    gKeyHeld := true
    Apply()
    if (gPhysOK = "")            ; first press: check whether physical key state is readable
        gPhysOK := GetKeyState(ENABLE_KEY, "P")
}

EnableKeyUp(*) {
    global gKeyHeld, gPosValid, gLastNapeTick
    gKeyHeld := false
    ; The Nape Pro may have just been used on purpose, so skip leak correction for a moment
    gPosValid := false
    gLastNapeTick := A_TickCount
    Apply()
}

; Click keys are active while the activation key is held, or while a click is held down
ClickKeysActive(*) {
    return gKeyHeld || gClickHeld["Left"] || gClickHeld["Right"] || gClickHeld["Middle"]
}

ClickKeyDown(btn, key, *) {
    global gClickPhysOK
    if gClickHeld[btn]                 ; send only one click even with auto-repeat
        return
    gClickHeld[btn] := true
    Click(btn " Down")
    if (gClickPhysOK = "")             ; first press: check whether physical key state is readable
        gClickPhysOK := GetKeyState(key, "P")
}

ClickKeyUp(btn, *) {
    if !gClickHeld[btn]
        return
    gClickHeld[btn] := false
    Click(btn " Up")
}

UpdateTip() {
    A_IconTip := APP_TITLE "`nRegistered devices: " gNapeIds.Length
}

; Stop blocking once the Nape Pro has been quiet for NAPE_HOLD_MS
NapeQuietCheck() {
    global gNapeActive
    if (A_TickCount - gLastNapeTick < NAPE_HOLD_MS)
        return
    gNapeActive := false
    SetTimer(NapeQuietCheck, 0)
    Apply()
}

; ============================================================
;  Cursor position record / leak correction
; ============================================================

; Record the cursor position while nothing is blocked and the Nape Pro is quiet
SamplePos() {
    global gLastX, gLastY, gPosValid
    if gBlocking || (A_TickCount - gLastNapeTick < 200)
        return
    static pt := Buffer(8, 0)
    if DllCall("GetPhysicalCursorPos", "Ptr", pt) {
        gLastX := NumGet(pt, 0, "Int")
        gLastY := NumGet(pt, 4, "Int")
        gPosValid := true
    }
}

; If Nape Pro movement reached the cursor right before blocking started, put the cursor back
FixLeak() {
    if !FIX_LEAK || !gPosValid
        return
    if (A_TickCount - gLastOtherTick < 60)   ; don't touch it if another mouse was moving
        return
    static pt := Buffer(8, 0)
    if !DllCall("GetPhysicalCursorPos", "Ptr", pt)
        return
    if (NumGet(pt, 0, "Int") != gLastX || NumGet(pt, 4, "Int") != gLastY)
        DllCall("SetPhysicalCursorPos", "Int", gLastX, "Int", gLastY)
}

; ============================================================
;  Raw Input
; ============================================================

RegisterRawMouse(hwnd, on) {
    rid := Buffer(8 + A_PtrSize, 0)                    ; RAWINPUTDEVICE
    NumPut("UShort", 0x01, rid, 0)                     ; Usage Page: Generic Desktop
    NumPut("UShort", 0x02, rid, 2)                     ; Usage: Mouse
    NumPut("UInt", on ? 0x2100 : 0x0001, rid, 4)       ; on: INPUTSINK|DEVNOTIFY / off: REMOVE
    NumPut("Ptr", on ? hwnd : 0, rid, 8)
    return DllCall("RegisterRawInputDevices", "Ptr", rid, "UInt", 1, "UInt", rid.Size)
}

OnRawInput(wParam, lParam, msg, hwnd) {
    Critical                                           ; don't let the next message interrupt this one
    global gLastRawTick, gLastNapeTick, gLastOtherTick, gNapeActive
    static HDR := 8 + 2 * A_PtrSize                    ; sizeof(RAWINPUTHEADER)
    static buf := Buffer(HDR + 24, 0)                  ; + RAWMOUSE (24 bytes)

    size := buf.Size
    if (DllCall("GetRawInputData", "Ptr", lParam, "UInt", 0x10000003      ; RID_INPUT
              , "Ptr", buf, "UInt*", &size, "UInt", HDR, "UInt") = 0xFFFFFFFF)
        return
    if (NumGet(buf, 0, "UInt") != 0)                   ; not RIM_TYPEMOUSE
        return
    hDev := NumGet(buf, 8, "Ptr")
    if !hDev                                           ; injected input (including this script's own)
        return
    gLastRawTick := A_TickCount

    flags := NumGet(buf, HDR, "UShort")                ; usFlags
    dx    := NumGet(buf, HDR + 12, "Int")              ; lLastX
    dy    := NumGet(buf, HDR + 16, "Int")              ; lLastY
    if (dx = 0 && dy = 0)                              ; button/wheel-only event
        return

    if gLearning {
        name := DeviceName(hDev)
        gLearnScore[name] := gLearnScore.Get(name, 0) + Abs(dx) + Abs(dy)
        return
    }
    if !Armed()                                        ; lock is off: everything moves normally
        return

    if IsNape(hDev) {
        gLastNapeTick := A_TickCount
        if !gBlocking {
            ; The Nape Pro started moving: block now, and undo any leaked movement shortly
            gNapeActive := true
            Apply()
            SetTimer(FixLeak, -8)
            SetTimer(NapeQuietCheck, 50)
        }
        return                                         ; drop Nape Pro movement
    }

    ; Other mice
    gLastOtherTick := A_TickCount
    if gBlocking                                       ; re-send only while blocking (otherwise they move normally)
        ReinjectMove(dx, dy, flags)
}

OnDeviceChange(wParam, lParam, *) {
    gNameCache.Clear()                                 ; device added/removed: clear handle cache
}

DeviceName(hDev) {
    if gNameCache.Has(hDev)
        return gNameCache[hDev]
    size := 0
    DllCall("GetRawInputDeviceInfoW", "Ptr", hDev, "UInt", 0x20000007, "Ptr", 0, "UInt*", &size)   ; RIDI_DEVICENAME
    name := ""
    if (size > 0) {
        b := Buffer(size * 2, 0)
        if (DllCall("GetRawInputDeviceInfoW", "Ptr", hDev, "UInt", 0x20000007
                  , "Ptr", b, "UInt*", &size, "Int") > 0)
            name := StrGet(b, "UTF-16")
    }
    gNameCache[hDev] := name
    return name
}

IsNape(hDev) {
    name := DeviceName(hDev)
    for id in gNapeIds
        if InStr(name, id)                             ; case-insensitive
            return true
    return false
}

ReinjectMove(dx, dy, rawFlags) {
    static SZ := (A_PtrSize = 8) ? 40 : 28             ; sizeof(INPUT)
    static O  := A_PtrSize                             ; offset of MOUSEINPUT
    static inp := Buffer(SZ, 0)
    f := 0x0001                                        ; MOUSEEVENTF_MOVE (relative: Windows speed/acceleration apply)
    if (rawFlags & 0x01) {                             ; MOUSE_MOVE_ABSOLUTE
        f |= 0x8000                                    ; MOUSEEVENTF_ABSOLUTE
        if (rawFlags & 0x02)                           ; MOUSE_VIRTUAL_DESKTOP
            f |= 0x4000                                ; MOUSEEVENTF_VIRTUALDESK
    }
    NumPut("UInt", 0, inp, 0)                          ; INPUT_MOUSE
    NumPut("Int", dx, inp, O)
    NumPut("Int", dy, inp, O + 4)
    NumPut("UInt", f, inp, O + 12)
    DllCall("SendInput", "UInt", 1, "Ptr", inp, "Int", SZ)
}

; ============================================================
;  Nape Pro registration
; ============================================================

StartLearn(*) {
    global gLearning, gLearnScore
    if gLearning
        return
    gLearnScore := Map()
    gLearning := true
    Apply()                                            ; no blocking during registration
    ToolTip("Roll ONLY the Nape Pro trackball for " (LEARN_MS // 1000) " seconds.`n"
          . "(Do not move any other mouse.)")
    SetTimer(FinishLearn, -LEARN_MS)
}

FinishLearn() {
    global gLearning
    gLearning := false

    best := "", bestScore := 0
    for name, score in gLearnScore
        if (score > bestScore)
            best := name, bestScore := score

    ; Device path example: \\?\HID#VID_xxxx&PID_yyyy&MI_02&Col01#<instance>#{GUID}
    ; Save the second part (hardware ID). It stays the same on any USB port.
    parts := StrSplit(best, "#")
    if (bestScore < 100 || parts.Length < 3) {
        ToolTip()
        Apply()
        TrayTip("Not enough trackball movement was detected.`n"
              . "Try again from the tray menu.", "Registration failed", "Icon!")
        return
    }
    id := StrUpper(parts[2])

    already := false
    for x in gNapeIds
        if (x = id)
            already := true
    if !already {
        gNapeIds.Push(id)
        SaveIds()
    }
    UpdateTip()
    Apply()

    ToolTip("Registration complete!`n" id "`n`n"
          . "The Nape Pro now moves the cursor only while " ENABLE_KEY_NAME " is held.`n"
          . "Other mice should move as usual.`n"
          . "If anything goes wrong, press Ctrl + Alt + Shift + L to turn the lock off.")
    SetTimer(() => ToolTip(), -10000)
}

ResetIds(*) {
    global gNapeIds
    gNapeIds := []
    SaveIds()
    UpdateTip()
    Apply()
    TrayTip("Registered devices cleared. The lock stays off until you register again.", APP_TITLE)
}

LoadIds() {
    ids := []
    raw := IniRead(INI_FILE, "Nape", "ids", "")
    for s in StrSplit(raw, "|", " `t")
        if (s != "")
            ids.Push(s)
    return ids
}

SaveIds() {
    s := ""
    for id in gNapeIds
        s .= (s = "" ? "" : "|") id
    IniWrite(s, INI_FILE, "Nape", "ids")
}

; ============================================================
;  Safeguards
; ============================================================

Watchdog() {
    global gElevatedFg
    ; 1) Unlock while an administrator window is in the foreground
    ;    (a non-admin script cannot re-send movement to it)
    if !A_IsAdmin {
        e := IsForegroundElevated()
        if (e != gElevatedFg) {
            gElevatedFg := e
            Apply()
        }
    }
    ; 2) Turn the lock off if physical mouse input exists but no Raw Input arrives for 1.5 s
    if (gBlocking && A_TimeIdleMouse < 300 && A_TickCount - gLastRawTick > 1500)
        SetEnabled(false, "Raw Input stopped arriving, so the lock was turned off for safety.")

    ; 3) Recover if a key release was missed and a key is stuck in the "held" state
    ;    (otherwise F/D/J/K would keep acting as click keys)
    if (gPhysOK = true && gKeyHeld && !GetKeyState(ENABLE_KEY, "P"))
        EnableKeyUp()
    if (gClickPhysOK = true) {
        for btn, held in gClickHeld {
            if !held
                continue
            anyDown := false
            for k in gClickKeys[btn]
                if GetKeyState(k, "P")
                    anyDown := true
            if !anyDown
                ClickKeyUp(btn)
        }
    }
}

IsForegroundElevated() {
    hwnd := DllCall("GetForegroundWindow", "Ptr")
    if !hwnd
        return false
    pid := 0
    DllCall("GetWindowThreadProcessId", "Ptr", hwnd, "UInt*", &pid)
    hProc := DllCall("OpenProcess", "UInt", 0x1000, "Int", 0, "UInt", pid, "Ptr")   ; PROCESS_QUERY_LIMITED_INFORMATION
    if !hProc
        return true                                    ; can't open it: assume elevated (safe side)
    elevated := true
    hTok := 0
    if DllCall("Advapi32\OpenProcessToken", "Ptr", hProc, "UInt", 0x0008, "Ptr*", &hTok) {   ; TOKEN_QUERY
        el := 0, ret := 0
        if DllCall("Advapi32\GetTokenInformation", "Ptr", hTok, "Int", 20                     ; TokenElevation
                 , "UInt*", &el, "UInt", 4, "UInt*", &ret)
            elevated := (el != 0)
        DllCall("CloseHandle", "Ptr", hTok)
    }
    DllCall("CloseHandle", "Ptr", hProc)
    return elevated
}

Cleanup(*) {
    ; Release any mouse button still held down, then remove blocking
    for btn, held in gClickHeld
        if held
            Click(btn " Up")
    BlockInput "MouseMoveOff"
    RegisterRawMouse(0, false)
}
