@echo off
rem Ежедневная дозапись голосов Gemini (бесплатный лимит). Запускает задача Windows «Slovoplet voices».
rem Лог: build\voices_daily.log. Удалить задачу: schtasks /Delete /TN "Slovoplet voices" /F
chcp 65001 >nul
set PYTHONIOENCODING=utf-8
set PYTHONUNBUFFERED=1
cd /d "%~dp0.."
if not exist build mkdir build
echo ==== %date% %time% >> build\voices_daily.log
"C:\UE\Tools\Python310\python.exe" tools\gen_voices.py >> build\voices_daily.log 2>&1
