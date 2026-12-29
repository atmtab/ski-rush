@echo off
setlocal
cd /d "%~dp0"
set "GODOT="
for /d %%D in ("%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_*") do for %%F in ("%%D\Godot_v4*_win64.exe") do set "GODOT=%%F"
if not defined GODOT for %%X in (godot.exe) do set "GODOT=%%~$PATH:X"
if not defined GODOT (
  echo Godot 4.7+ not found. Install: winget install GodotEngine.GodotEngine
  pause
  exit /b 1
)
if not exist ".godot\imported" "%GODOT%" --headless --path . --import
start "" "%GODOT%" --path .
