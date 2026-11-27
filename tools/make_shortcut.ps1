# Ярлык «Склеп под холмом» на рабочем столе.
# Windows 11 («Интеллектуальное управление приложениями») не даёт открыть наш неподписанный .exe,
# поэтому ярлык запускает официальную подписанную программу Godot 4.7.2 с файлом данных игры build\Adventure_Team.pck
# (его собирает tools\build.bat). Игра та же, сохранения те же.
# Запуск: powershell -NoProfile -ExecutionPolicy Bypass -File tools\make_shortcut.ps1
$root = Split-Path -Parent $PSScriptRoot
$godot = if ($env:GODOT_GUI_BIN) { $env:GODOT_GUI_BIN } else { Join-Path (Split-Path -Parent $root) "_godot\Godot_v4.7.2-stable_win64.exe" }
$pck = Join-Path $root "build\Adventure_Team.pck"
foreach ($f in @($godot, $pck)) {
    if (-not (Test-Path $f)) { Write-Host "нет файла: $f"; exit 1 }
}
$sig = Get-AuthenticodeSignature $godot
if ($sig.Status -ne "Valid") { Write-Host "у программы Godot нет действительной подписи ($($sig.Status)) — Windows её тоже заблокирует"; exit 1 }
$lnk = Join-Path ([Environment]::GetFolderPath("Desktop")) "Склеп под холмом.lnk"
$ws = New-Object -ComObject WScript.Shell
$s = $ws.CreateShortcut($lnk)
$s.TargetPath = $godot
$s.Arguments = "--main-pack `"$pck`""
$s.WorkingDirectory = Join-Path $root "build"
$s.IconLocation = (Join-Path $root "art\icon\icon.ico") + ",0"
$s.Description = "Склеп под холмом"
$s.Save()
Write-Host "ярлык: $lnk"
Write-Host "  $godot --main-pack `"$pck`""
