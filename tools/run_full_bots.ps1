# Прогон бота по всей игре: 3 расклада «знаток» и 3 «обычный игрок», без окна. Итог — tools/autoplay_summary.py.
Set-Location $PSScriptRoot\..
$g = "C:\GD\_godot\Godot_v4.7.2-stable_win64_console.exe"
foreach ($s in 1..3) { & $g --headless --fixed-fps 60 --path . -- --autoplay=res://tests/autoplay/full.json --seed=$s --out=$PWD\build\autoplay\full_$s > build\autoplay_full_$s.log 2>&1 }
foreach ($s in 1..3) { & $g --headless --fixed-fps 60 --path . -- --autoplay=res://tests/autoplay/full.json --seed=$s --skill=0.6 --out=$PWD\build\autoplay\full_s60_$s > build\autoplay_full_s60_$s.log 2>&1 }
$env:PYTHONIOENCODING = "utf-8"
python -I tools\autoplay_summary.py full full_s60 --seeds=3
