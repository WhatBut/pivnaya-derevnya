@echo off
setlocal
rem Stage 7 headless self-play report: bot vs bot, 1000 battles by default.
set "PROJECT=%~dp0"
if "%PROJECT:~-1%"=="\" set "PROJECT=%PROJECT:~0,-1%"

set "GODOT_CONSOLE=%GODOT_CONSOLE%"
if not defined GODOT_CONSOLE if exist "%USERPROFILE%\Downloads\Godot_v4.8-stable_win64_console.exe" set "GODOT_CONSOLE=%USERPROFILE%\Downloads\Godot_v4.8-stable_win64_console.exe"
if not defined GODOT_CONSOLE if exist "%USERPROFILE%\Downloads\Godot_v4.8-stable_win64.exe" set "GODOT_CONSOLE=%USERPROFILE%\Downloads\Godot_v4.8-stable_win64.exe"
if not defined GODOT_CONSOLE set "GODOT_CONSOLE=godot"

"%GODOT_CONSOLE%" --headless --path "%PROJECT%" -s res://bot/self_play.gd -- %*
exit /b %ERRORLEVEL%
