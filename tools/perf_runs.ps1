# Замер кадров по набору сценариев (INTEGRATION_AND_PLAYTEST.md §7): окно за краем экрана, без фокуса.
# powershell -ExecutionPolicy Bypass -File tools\perf_runs.ps1 -Out C:\GD\shots\9_before [-Names "world,journey"]
# Сводка: python -I -X utf8 tools/perf_summary.py C:\GD\shots\9_before
param([string]$Out, [string]$Names = "world,journey,foliage,living_world,dungeon_tour,show_caves,brawl,combat_lab_enemies,dungeon_boss_kill")
Set-Location $PSScriptRoot\..
foreach ($n in $Names.Split(",")) {
  $dir = Join-Path $Out $n
  New-Item -ItemType Directory -Force $dir | Out-Null
  $o = $dir.Replace("\", "/")
  "== $n"
  powershell -ExecutionPolicy Bypass -File tools\shot_quiet.ps1 -GameArgs "--scenario=res://tests/scenarios/$n.json --out=$o" -Log (Join-Path $dir "run")
}
