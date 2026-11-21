@echo off
rem Сборка одного .exe в build\. Нужны шаблоны экспорта Godot 4.7.2
rem (Editor > Manage Export Templates > Download, или файл .tpz с сайта Godot).
rem Имя файла по правилам джема: команда и проект — поменяй TEAM ниже.
chcp 65001 >nul
setlocal
set PYTHONIOENCODING=utf-8
set "TEAM=Team"
set "GODOT=%GODOT_BIN%"
if "%GODOT%"=="" set "GODOT=%~dp0..\..\_godot\Godot_v4.7.2-stable_win64_console.exe"
pushd "%~dp0.."
if not exist build mkdir build
if not exist build\.gdignore type nul > build\.gdignore
if not exist build mkdir build
"%GODOT%" --headless --path . --import
"%GODOT%" --headless --path . --export-release "Windows Desktop" "build/Slovoplet_%TEAM%.exe"
if errorlevel 1 (
  echo СБОРКА НЕ УДАЛАСЬ
  popd
  exit /b 1
)
rem свой ИИ: llama.cpp и модель — рядом с игрой, в build\ai (игра запускает его сама)
if exist ai\ollama\ollama.exe (
  robocopy ai build\ai /E /XF .gdignore >nul
  echo Свой ИИ положен в build\ai
) else (
  echo ВНИМАНИЕ: нет ai\ollama — запусти tools\get_local_ai.ps1, иначе без интернета будет только словарь
)
rem ключей API в сборке быть не должно: облака — через посредника (docs/AI_PROXY.md)
python "%~dp0check_build_secrets.py" "build\Slovoplet_%TEAM%.exe"
if errorlevel 1 (
  echo В СБОРКЕ НАЙДЕНЫ КЛЮЧИ — НЕ ОТДАВАЙ ЕЁ. Проверь exclude_filter в export_presets.cfg
  popd
  exit /b 1
)
echo Готово: build\Slovoplet_%TEAM%.exe
popd
exit /b 0
