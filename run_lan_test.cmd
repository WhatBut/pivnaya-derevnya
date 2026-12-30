@echo off
setlocal
rem Stage 9 standalone LAN e2e check: launches its own host and guest Godot processes on 127.0.0.1.
set "PROJECT=%~dp0"
if "%PROJECT:~-1%"=="\" set "PROJECT=%PROJECT:~0,-1%"

set "GODOT_CONSOLE=%GODOT_CONSOLE%"
if not defined GODOT_CONSOLE if exist "%USERPROFILE%\Downloads\Godot_v4.8-stable_win64_console.exe" set "GODOT_CONSOLE=%USERPROFILE%\Downloads\Godot_v4.8-stable_win64_console.exe"
if not defined GODOT_CONSOLE if exist "%USERPROFILE%\Downloads\Godot_v4.8-stable_win64.exe" set "GODOT_CONSOLE=%USERPROFILE%\Downloads\Godot_v4.8-stable_win64.exe"
if not defined GODOT_CONSOLE set "GODOT_CONSOLE=godot"

"%GODOT_CONSOLE%" --headless --path "%PROJECT%" -s res://tests/lan_launcher.gd
exit /b %ERRORLEVEL%
