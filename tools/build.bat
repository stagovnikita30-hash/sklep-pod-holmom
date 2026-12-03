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
rem отметка сборки в углу меню: дата и время (видно, какую версию играл капитан)
powershell -NoProfile -Command "[IO.File]::WriteAllText('data\build_stamp.txt', (Get-Date).ToString('dd.MM.yyyy HH:mm'))"
"%GODOT%" --headless --path . --import
rem чистота ассетов (GAME_BIBLE.md §1): ни одного файла-копии из C:\Work_Refs
python -I "%~dp0check_refs_clean.py"
if errorlevel 1 (
  echo СБОРКА НЕ УДАЛАСЬ: в проекте копия референса
  popd
  exit /b 1
)
rem земля мира запекается заново (art/terrain/world_bake.res, в git не хранится) — в сборку идёт свежая
"%GODOT%" --headless --path . --script res://tools/bake_terrain.gd
if errorlevel 1 (
  echo СБОРКА НЕ УДАЛАСЬ
  popd
  exit /b 1
)
"%GODOT%" --headless --path . --export-release "Windows Desktop" "build/Adventure_%TEAM%.exe"
if errorlevel 1 (
  echo СБОРКА НЕ УДАЛАСЬ
  popd
  exit /b 1
)
rem то же самое отдельным файлом данных .pck: его запускает подписанная программа Godot
rem (Windows «Интеллектуальное управление приложениями» не даёт открыть неподписанный .exe; ярлык — tools\make_shortcut.ps1)
"%GODOT%" --headless --path . --export-pack "Windows Desktop" "build/Adventure_%TEAM%.pck"
if errorlevel 1 (
  echo СБОРКА НЕ УДАЛАСЬ
  popd
  exit /b 1
)
rem ключей API в сборке быть не должно (в новой игре ИИ нет, проверка — на всякий случай)
python "%~dp0check_build_secrets.py" "build\Adventure_%TEAM%.exe" "build\Adventure_%TEAM%.pck"
if errorlevel 1 (
  echo В СБОРКЕ НАЙДЕНЫ КЛЮЧИ — НЕ ОТДАВАЙ ЕЁ. Проверь exclude_filter в export_presets.cfg
  popd
  exit /b 1
)
echo Готово: build\Adventure_%TEAM%.exe и build\Adventure_%TEAM%.pck
popd
exit /b 0
