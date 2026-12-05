# Снимки без кражи фокуса: окно игры за краем экрана и «без фокуса» (временный override.cfg, удаляется сразу).
# -Log — свой журнал (по умолчанию build\shot_quiet.log/.err; две сессии сразу — разные имена).
# Запуск: powershell -File tools\shot_quiet.ps1 -Args "--scenario=res://tests/scenarios/show_map.json --out=C:\папка"
param([string]$GameArgs, [string]$EngineArgs = "", [string]$Log = "build\shot_quiet")
Add-Type @"
using System; using System.Runtime.InteropServices; using System.Text;
public class Fg { [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
 [DllImport("user32.dll")] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
 public static string Title() { var sb = new StringBuilder(256); GetWindowText(GetForegroundWindow(), sb, 256); return sb.ToString(); } }
"@
Set-Location $PSScriptRoot\..
$before = [Fg]::Title()
"[display]`nwindow/size/no_focus=true`n" | Set-Content -Encoding ascii override.cfg
try {
  $g = "C:\GD\_godot\Godot_v4.7.2-stable_win64_console.exe"
  $p = Start-Process -FilePath $g -ArgumentList ("--position 5000,5000 " + $EngineArgs + " --path . -- " + $GameArgs) -PassThru -NoNewWindow -RedirectStandardOutput ($Log + ".log") -RedirectStandardError ($Log + ".err")
  Start-Sleep -Milliseconds 1500
  $mid = [Fg]::Title()
  $p.WaitForExit()
  "exit=" + $p.ExitCode
} finally { Remove-Item override.cfg -ErrorAction SilentlyContinue }
"focus before: $before | during: $mid | after: " + [Fg]::Title()
