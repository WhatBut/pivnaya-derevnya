@echo off
setlocal
rem Stage 9 checks plus later changes: unit tests (new game starts with Brewery plus Melnik and Badlight wells, reference villages, bot, self-play, audio, 3D sprite catalogue and graphics, modular walls, dynamic village roads and plaza-circle toggle, 3D rubble, LAN protocol, building animations, free movement, move orders, target lock, sticky ally help, unit separation, immediate in-range attacks, stacked deployment, 4-cell deployment buffer around buildings and walls including destroyed buildings, Layout Manager copy/palette/move-all/save validation), village with automatic well production and Layout Manager (small button, side panel, palette, walls, scout, photo, move-all, save and cancel), field-around-village backdrop, 0.18x minimum zoom and 360-degree camera orbit around the village center, battle with move orders and new deployment markers (green inside village zone, red near a building) plus the field backdrop with orbit disabled, defense, direct warrior abilities (Brewery 2 unlock, Egor long shots, Lev acceleration), match with a foreign reference village, bot, 3D graphics integration, two-process LAN match, live window input, two-process save restart.
set "PROJECT=%~dp0"
if "%PROJECT:~-1%"=="\" set "PROJECT=%PROJECT:~0,-1%"

set "GODOT_CONSOLE=%GODOT_CONSOLE%"
if not defined GODOT_CONSOLE if exist "%USERPROFILE%\Downloads\Godot_v4.8-stable_win64_console.exe" set "GODOT_CONSOLE=%USERPROFILE%\Downloads\Godot_v4.8-stable_win64_console.exe"
if not defined GODOT_CONSOLE if exist "%USERPROFILE%\Downloads\Godot_v4.8-stable_win64.exe" set "GODOT_CONSOLE=%USERPROFILE%\Downloads\Godot_v4.8-stable_win64.exe"
if not defined GODOT_CONSOLE set "GODOT_CONSOLE=godot"

echo [1/12] Unit tests: iso, grid, balance, building rules, village state and legacy save migration, new game starts with Brewery plus Melnik and Badlight wells, reference villages, army, battle, defense, abilities, match, bot, self-play, audio, 3D warrior models/animations/effects, building animations and cannon aiming/firing, free movement, immediate in-range attacks, stacked deployment, 4-cell deployment buffer around living buildings and walls, target lock and sticky ally help, Layout Manager copy/palette/move-all/save validation, graphics, modular walls, dynamic roads and plaza-circle toggle, 3D rubble, LAN protocol...
"%GODOT_CONSOLE%" --headless --path "%PROJECT%" -s res://tests/run_tests.gd
if errorlevel 1 goto fail

echo.
echo [2/12] Integration test of the main scene: new game starts with Brewery and two wells, building, automatic well production and buffer, upgrading, moving, saving, army, Layout Manager button, palette, walls, scout, photo, move-all, save and cancel, profile legend for the 4-cell deployment zone, field backdrop 6144x3072, 0.18x zoom and 360-degree camera orbit...
"%GODOT_CONSOLE%" --headless --path "%PROJECT%" --quit-after 1500 res://tests/integration_main.tscn
if errorlevel 1 goto fail

echo.
echo [3/12] Integration test of the battle scene: deploy anywhere outside the 4-cell building buffer (green inside village, red near brewery), select, attack and click-to-move orders, hold, walls, victory, return to village, field backdrop with the orbit disabled...
"%GODOT_CONSOLE%" --headless --path "%PROJECT%" --quit-after 9000 res://tests/integration_battle.tscn
if errorlevel 1 goto fail

echo.
echo [4/12] Integration test of defense: panel, limit 2, keys 1-5, 3 aim modes, cannon and crane fire, defeat...
"%GODOT_CONSOLE%" --headless --path "%PROJECT%" --quit-after 9000 res://tests/integration_defense.tscn
if errorlevel 1 goto fail

echo.
echo [5/12] Integration test of abilities: buttons, Brewery 2 unlock, immediate activation without a unit click, cooldown circles, Q, Space, Egor long shots, Lev acceleration, salvo, pressure, Artem...
"%GODOT_CONSOLE%" --headless --path "%PROJECT%" --quit-after 9000 res://tests/integration_abilities.tscn
if errorlevel 1 goto fail

echo.
echo [6/12] Integration test of the match: opponent selection, foreign reference village, two rounds, preparation 30 s, battle timer, stars, role swap, rewards, winner screen...
"%GODOT_CONSOLE%" --headless --path "%PROJECT%" --quit-after 12000 res://tests/integration_match.tscn
if errorlevel 1 goto fail

echo.
echo [7/12] Integration test of the bot: opponent and difficulty dialog, foreign reference village, defender picks 2 nearest, attacker deploys after delay, match result...
"%GODOT_CONSOLE%" --headless --path "%PROJECT%" --quit-after 12000 res://tests/integration_bot.tscn
if errorlevel 1 goto fail

echo.
echo [8/12] Integration test of 3D graphics and audio: map decor, Y-sort, 3D brewery level 2 sprite, lute and battle themes, 4 directions, cast and death animations, warrior attack/ability effects, building animations, cannon aiming and fire, occlusion, rubble puddle, sound events...
"%GODOT_CONSOLE%" --headless --path "%PROJECT%" --quit-after 6000 res://tests/integration_graphics.tscn
if errorlevel 1 goto fail

echo.
echo [9/12] LAN match in two real Godot processes: host creates a local game, guest joins by 127.0.0.1, host authority, commands, two rounds, final village...
"%GODOT_CONSOLE%" --headless --path "%PROJECT%" -s res://tests/lan_launcher.gd
if errorlevel 1 goto fail

echo.
echo [10/12] Live window input check: mouse, wheel, D key, drag, build menu and army clicks...
"%GODOT_CONSOLE%" --path "%PROJECT%" --quit-after 2400 res://tests/live_input_check.tscn
if errorlevel 1 goto fail

echo.
echo [11/12] Saving the village in a separate Godot process...
"%GODOT_CONSOLE%" --headless --path "%PROJECT%" --quit-after 300 res://tests/save_restart_check.tscn -- --phase=write --save-path=res://tests/.tmp/restart_village.json
if errorlevel 1 goto fail

echo.
echo [12/12] Loading the village in a NEW Godot process...
"%GODOT_CONSOLE%" --headless --path "%PROJECT%" --quit-after 300 res://tests/save_restart_check.tscn -- --phase=verify --save-path=res://tests/.tmp/restart_village.json
if errorlevel 1 goto fail

echo.
echo ALL STAGE 9 CHECKS PASSED.
exit /b 0

:fail
set "CODE=%ERRORLEVEL%"
echo.
echo STAGE 9 CHECKS FAILED. Exit code %CODE%.
exit /b 1
