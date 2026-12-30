@echo off
setlocal
rem Launches the game with Godot 4.8. You can also open project.godot in Godot Editor.
set "PROJECT=%~dp0"
if "%PROJECT:~-1%"=="\" set "PROJECT=%PROJECT:~0,-1%"

set "GODOT_RUN=%GODOT_EXE%"
if not defined GODOT_RUN if exist "%USERPROFILE%\Downloads\Godot_v4.8-stable_win64.exe" set "GODOT_RUN=%USERPROFILE%\Downloads\Godot_v4.8-stable_win64.exe"
if not defined GODOT_RUN for %%G in (godot.exe godot4.exe) do if not defined GODOT_RUN for /f "delims=" %%I in ('where %%G 2^>nul') do if not defined GODOT_RUN set "GODOT_RUN=%%I"
if not defined GODOT_RUN (
  echo Godot 4.8 was not found. Set GODOT_EXE to the full path of Godot_v4.8-stable_win64.exe
  echo or open project.godot from Godot Editor.
  pause
  exit /b 1
)

start "" "%GODOT_RUN%" --path "%PROJECT%"
exit /b 0
