@echo off
rem Screenshots for the description and qwrt.ca page (5-15 frames, Polozhenie 8.3).
rem Scenes are listed in tools\screenshots.txt; frames go to build\screenshots\.
rem Offline spell parsing so frames do not depend on the network. Window 1920x1080.
setlocal
set "GODOT=%GODOT_BIN%"
if "%GODOT%"=="" set "GODOT=%~dp0..\..\_godot\Godot_v4.7.2-stable_win64_console.exe"
pushd "%~dp0.."
if not exist build mkdir build
if not exist build\.gdignore type nul > build\.gdignore
"%GODOT%" --path . --resolution 1920x1080 -- --offline --shots=res://tools/screenshots.txt
echo Done: build\screenshots\
popd
