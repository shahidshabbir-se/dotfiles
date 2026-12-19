#Requires AutoHotkey v2.0
#SingleInstance Force

; WSL-managed AutoHotkey config.
; Runs elevated so hotkeys can affect administrator windows too.

if !A_IsAdmin {
	Run '*RunAs "' A_AhkPath '" "' A_ScriptFullPath '"'
	ExitApp
}

; Reload this script with Ctrl+Alt+R.
^!r::Reload

; Stop a bare Windows key press from opening Start while preserving Win+key hotkeys.
~LWin::Send "{Blind}{vkE8}"
~RWin::Send "{Blind}{vkE8}"


; Intercept Win+number and Win+B before Explorer handles them.
#UseHook True
#1::Desktop(1)
#2::OpenZen("2")
#b::OpenZen("b")
#3::Desktop(3)
#4::Desktop(4)
#5::Desktop(5)
#6::Desktop(6)
#7::Desktop(7)
#8::Desktop(8)
#9::Desktop(9)
#+1::MoveAndFollowDesktop(1)
#+2::MoveAndFollowDesktop(2)
#+3::MoveAndFollowDesktop(3)
#+4::MoveAndFollowDesktop(4)
#+5::MoveAndFollowDesktop(5)
#+6::MoveAndFollowDesktop(6)
#+7::MoveAndFollowDesktop(7)
#+8::MoveAndFollowDesktop(8)
#+9::MoveAndFollowDesktop(9)
#UseHook False

OpenZen(key) {
	KeyWait key
	OpenAppOnDesktop(2, "Zen Browser", "zen.exe", [
		EnvGet("ProgramFiles") "\Zen Browser\zen.exe",
		EnvGet("LOCALAPPDATA") "\Programs\Zen Browser\zen.exe"
	])
}

MoveAndFollowDesktop(number) {
	hwnd := WinExist("A")
	if hwnd && Desktop(number, hwnd) && Desktop(number) {
		if WinExist("ahk_id " hwnd)
			try WinActivate "ahk_id " hwnd
	}
}

Desktop(number, hwnd := unset) {
	static lastError := ""
	try {
		result := IsSet(hwnd) ? SwitchDesktop(number, hwnd) : SwitchDesktop(number)
		lastError := ""
		return result
	} catch as err {
		if err.Message != lastError
			TrayTip err.Message, "Virtual desktops"
		lastError := err.Message
		return false
	}
}

SwitchDesktop(number, hwnd := unset) {
	if IsSet(hwnd) && !hwnd
		return false
	static dll := EnvGet("LOCALAPPDATA") "\AutoHotkey\VirtualDesktopAccessor\VirtualDesktopAccessor.dll"
	static module := 0
	if !module {
		if !FileExist(dll)
			throw Error("VirtualDesktopAccessor.dll missing: " dll)
		module := DllCall("LoadLibraryW", "Str", dll, "Ptr")
		if !module
			throw Error("Couldn't load VirtualDesktopAccessor.dll from " dll)
	}
	count := DllCall(dll "\GetDesktopCount", "Int")
	if count < 1
		throw Error("Couldn't read the Windows virtual desktop count")
	Loop Max(0, number - count) {
		if DllCall(dll "\CreateDesktop", "Int") < 0
			throw Error("Couldn't create a Windows virtual desktop")
	}
	if IsSet(hwnd) {
		if DllCall(dll "\MoveWindowToDesktopNumber", "Ptr", hwnd, "Int", number - 1, "Int") < 0
			throw Error("Windows couldn't move the window to desktop " number ".")
		return true
	}
	if DllCall(dll "\GetCurrentDesktopNumber", "Int") = number - 1
		return true

	; Hand focus to Explorer before the direct jump to avoid VDA's taskbar flash (#101).
	taskbar := WinExist("ahk_class Shell_TrayWnd")
	if taskbar
		DllCall("SetForegroundWindow", "Ptr", taskbar)
	if DllCall(dll "\GoToDesktopNumber", "Int", number - 1, "Int") < 0
		throw Error("Windows couldn't switch to desktop " number ".")
	if taskbar && WinActive("ahk_id " taskbar) {
		for candidate in WinGetList() {
			if candidate != taskbar && !DllCall("IsIconic", "Ptr", candidate)
				&& DllCall(dll "\IsWindowOnDesktopNumber", "Ptr", candidate, "Int", number - 1, "Int") = 1
				&& DllCall("SetForegroundWindow", "Ptr", candidate)
				break
		}
	}
	return true
}

; Win+Enter opens or focuses Rex on desktop 1.
#Enter:: {
	KeyWait "Enter"
	OpenAppOnDesktop(1, "Rex", "rexapp.exe", [
		EnvGet("ProgramFiles") "\Superlogical\Rex\rexapp.exe",
		EnvGet("LOCALAPPDATA") "\Superlogical\Rex\rexapp.exe"
	])
}

; Win+M opens or focuses Limusic on desktop 6, instead of minimizing everything.
#m:: {
	KeyWait "m"
	OpenAppOnDesktop(6, "Limusic", "limusic-app.exe", [
		EnvGet("LOCALAPPDATA") "\limusic\limusic-app.exe",
		EnvGet("LOCALAPPDATA") "\Programs\limusic\limusic-app.exe",
		EnvGet("ProgramFiles") "\limusic\limusic-app.exe"
	])
}

OpenAppOnDesktop(number, name, exeName, paths) {
	target := "ahk_exe " exeName
	hwnd := FindAppWindow(target)
	onTargetDesktop := Desktop(number)
	if !hwnd {
		exe := ""
		for path in paths {
			if FileExist(path) {
				exe := path
				break
			}
		}
		if !exe {
			TrayTip name " wasn't found in the standard install locations.", name
			return
		}
		try Run '"' exe '"'
		catch as err {
			TrayTip err.Message, name
			return
		}
		deadline := A_TickCount + 10000
		while !(hwnd := FindAppWindow(target)) && A_TickCount < deadline
			Sleep 100
	}
	if hwnd {
		if onTargetDesktop
			Desktop(number, hwnd)
		try WinActivate "ahk_id " hwnd
	}
}

FindAppWindow(target) {
	previous := A_DetectHiddenWindows
	DetectHiddenWindows true
	try {
		; Include windows cloaked by another desktop, but skip hidden/tool windows.
		for hwnd in WinGetList(target) {
			id := "ahk_id " hwnd
			try {
				if (WinGetStyle(id) & 0x10000000) && !(WinGetExStyle(id) & 0x80)
					return hwnd
			}
		}
	} finally {
		DetectHiddenWindows previous
	}
	return 0
}

; Open Task Manager with F10 or Ctrl+Shift+Esc.
F10::Run "taskmgr.exe"
^+Esc::Run "taskmgr.exe"

; Close active window with Win+Q. Spotify can hang on graceful close after Spicetify injection.
#q:: {
	if WinActive("ahk_exe Spotify.exe") {
		RunWait "taskkill.exe /IM Spotify.exe /F", , "Hide"
	} else {
		WinClose "A"
	}
}

; Esc acts as CapsLock.
Esc::CapsLock

; CapsLock acts as Ctrl when held and Esc when tapped.
*CapsLock:: {
	Send "{Blind}{Ctrl down}"
	KeyWait "CapsLock"
	Send "{Blind}{Ctrl up}"

	if (A_PriorKey = "CapsLock")
		Send "{Esc}"
}
