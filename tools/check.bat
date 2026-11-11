@echo off
rem Проверка перед коммитом: импорт проекта и тесты правил без окна.
rem Путь к Godot берётся из переменной GODOT_BIN или из C:\GD\_godot.
chcp 65001 >nul
setlocal
set "GODOT=%GODOT_BIN%"
if "%GODOT%"=="" set "GODOT=%~dp0..\..\_godot\Godot_v4.7.2-stable_win64_console.exe"
if not exist "%GODOT%" (
  echo Не найден Godot: %GODOT%
  echo Укажи путь: set GODOT_BIN=C:\path\to\Godot_v4.7.2-stable_win64_console.exe
  exit /b 2
)
pushd "%~dp0.."
echo [1/2] Импорт проекта...
"%GODOT%" --headless --path . --import
if errorlevel 1 goto fail
echo [2/2] Тесты правил...
"%GODOT%" --headless --path . res://tests/test_runner.tscn
if errorlevel 1 goto fail
echo.
echo ВСЁ ЗЕЛЁНОЕ
popd
exit /b 0
:fail
echo.
echo ПРОВЕРКА НЕ ПРОШЛА
popd
exit /b 1
