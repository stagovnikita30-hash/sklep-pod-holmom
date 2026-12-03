# Сборка тел своего конвейера (CHARACTER_PIPELINE.md §5): профиль -> суставы -> болванка Blender -> .glb -> импорт Godot.
# Запуск:  powershell -File tools\build_characters.ps1            (все профили)
#          powershell -File tools\build_characters.ps1 hero grunt (выбранные)
# Blender запускается без окна и с заводскими настройками: открытые файлы капитана не трогает.
param([Parameter(ValueFromRemainingArguments = $true)][string[]]$Ids)
$ErrorActionPreference = "Continue"
Set-Location $PSScriptRoot\..
$godot = "C:\GD\_godot\Godot_v4.7.2-stable_win64_console.exe"
$blender = "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe"
if (-not (Test-Path $blender)) { throw "Нет Blender: $blender" }

"1/3 суставы из data/characters/profiles.json"
& $godot --headless --path . --script res://tools/char_joints.gd -- @Ids 2>&1 | Select-String "^joints"
if (-not $Ids -or $Ids.Count -eq 0) {
  $Ids = Get-ChildItem art\characters -Directory | Where-Object { $_.Name -ne "_src" } | ForEach-Object { $_.Name }
}
$files = $Ids | ForEach-Object { "art\characters\$_\$_.joints.json" }

"2/3 болванки в Blender"
& $blender -b --factory-startup -P tools\blender\gen_blockout.py -- @files 2>&1 | Select-String "^BLOCKOUT|Error|Traceback"

"3/3 импорт в Godot"
& $godot --headless --path . --import 2>&1 | Select-String "ERROR" | Select-Object -First 10
# Dialogic при импорте может очистить dtl_directory в project.godot (см. CLAUDE.md) — вернуть
git diff --quiet -- project.godot
if ($LASTEXITCODE -ne 0) { git checkout -- project.godot; "project.godot восстановлен (Dialogic)" }
"готово: " + ($Ids -join ", ")
