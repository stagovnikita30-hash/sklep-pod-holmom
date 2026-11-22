@echo off
rem Прогон всех сценариев нажатий из tests\scenarios\*.json в окне (снимкам нужен рендер).
rem Снимки и журналы — в build\scenarios\<имя>\. Окно игры на время прогона забирает мышь.
chcp 65001 >nul
setlocal enabledelayedexpansion
set "GODOT=%GODOT_BIN%"
if "%GODOT%"=="" set "GODOT=%~dp0..\..\_godot\Godot_v4.7.2-stable_win64_console.exe"
pushd "%~dp0.."
if not exist build mkdir build
if not exist build\.gdignore type nul > build\.gdignore
set FAILED=0
for %%f in (tests\scenarios\*.json) do (
  "%GODOT%" --path . -- --scenario=res://tests/scenarios/%%~nxf --out=%CD%\build\scenarios\%%~nf > build\scenarios_%%~nf.log 2>&1
  if errorlevel 1 (
    echo ПРОВАЛ  %%~nf  ^(build\scenarios_%%~nf.log^)
    set FAILED=1
  ) else (
    echo ok      %%~nf
  )
)
"%GODOT%" --path . -- --ui-smoke > build\ui_smoke.log 2>&1
if errorlevel 1 (
  echo ПРОВАЛ  меню ^(build\ui_smoke.log^)
  set FAILED=1
) else (
  echo ok      меню
)
popd
if "%FAILED%"=="1" (
  echo СЦЕНАРИИ НЕ ПРОШЛИ
  exit /b 1
)
echo ВСЕ СЦЕНАРИИ ПРОШЛИ
exit /b 0
