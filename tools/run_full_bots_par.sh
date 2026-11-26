#!/bin/sh
# Прогон бота по всей игре параллельно: 3 расклада «знаток» и 3 «обычный игрок», без окна (~6 мин вместо ~30).
# Запуск из Git Bash: sh tools/run_full_bots_par.sh   Итог — tools/autoplay_summary.py.
cd "$(dirname "$0")/.." || exit 1
G=/c/GD/_godot/Godot_v4.7.2-stable_win64_console.exe
for s in 1 2 3; do
  "$G" --headless --fixed-fps 60 --path . -- --autoplay=res://tests/autoplay/full.json --seed=$s --out="$PWD/build/autoplay/full_$s" > "build/autoplay_full_$s.log" 2>&1 &
  "$G" --headless --fixed-fps 60 --path . -- --autoplay=res://tests/autoplay/full.json --seed=$s --skill=0.6 --out="$PWD/build/autoplay/full_s60_$s" > "build/autoplay_full_s60_$s.log" 2>&1 &
done
wait
PYTHONIOENCODING=utf-8 python -I tools/autoplay_summary.py full full_s60 --seeds=3
