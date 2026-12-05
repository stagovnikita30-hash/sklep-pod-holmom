#!/bin/sh
# Импорт проекта Godot под замком (этап 9: две сессии готовят модели одновременно, импорт — по одному).
# sh tools/godot_import_locked.sh  — ждёт замок .import_lock, импортирует, снимает замок.
cd "$(dirname "$0")/.." || exit 1
while ! mkdir .import_lock 2>/dev/null; do sleep 3; done
trap 'rmdir .import_lock' EXIT
timeout 900 /c/GD/_godot/Godot_v4.7.2-stable_win64_console.exe --headless --path . --import > build/import_locked.log 2>&1
code=$?
git checkout -- project.godot 2>/dev/null
grep -E "ERROR|Error" build/import_locked.log | grep -v "Identifier not found" | head -20
exit $code
