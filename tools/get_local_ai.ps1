# Собирает свой ИИ игры в папке ai\ (один раз на компьютере разработчика; tools\build.bat кладёт ai\ рядом с игрой):
#  - ai\ollama  — переносной Ollama (подписанная программа: Smart App Control её пропускает), без CUDA/ROCm:
#                 видеокарты через Vulkan (NVIDIA, AMD, Intel), иначе процессор. ~120 МБ.
#  - ai\models\ollama — модель «slovoplet» = Qwen3.5-4B Q4_K_M (~2,7 ГБ, Apache 2.0).
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$ai = Join-Path $root "ai"
$ollamaDir = Join-Path $ai "ollama"
$models = Join-Path $ai "models"
New-Item -ItemType Directory -Force $ollamaDir, $models | Out-Null
$ver = "v0.40.16"
$zip = Join-Path $env:TEMP "ollama-$ver-windows-amd64.zip"
if (-not (Test-Path $zip)) {
  Invoke-WebRequest "https://github.com/ollama/ollama/releases/download/$ver/ollama-windows-amd64.zip" -OutFile $zip
}
Add-Type -AssemblyName System.IO.Compression.FileSystem
$z = [System.IO.Compression.ZipFile]::OpenRead($zip)
foreach ($e in $z.Entries) {
  $p = $e.FullName -replace '/', '\'
  if ($p -match '\(cuda_v\d+|rocm[^\]*)\' -or $e.Name -eq "") { continue }
  if ($p -eq "ollama.exe" -or $p.StartsWith("lib\ollama\")) {
    $dest = Join-Path $ollamaDir $p
    New-Item -ItemType Directory -Force (Split-Path $dest) | Out-Null
    [System.IO.Compression.ZipFileExtensions]::ExtractToFile($e, $dest, $true)
  }
}
$z.Dispose()
$gguf = Join-Path $models "qwen3.5-4b-q4_k_m.gguf"
if (-not (Test-Path $gguf)) {
  Invoke-WebRequest "https://huggingface.co/unsloth/Qwen3.5-4B-GGUF/resolve/main/Qwen3.5-4B-Q4_K_M.gguf" -OutFile $gguf
}
# модель в формате Ollama: временный сервер на свободном порту, create, затем сервер гасится и GGUF удаляется
$env:OLLAMA_HOST = "127.0.0.1:8690"
$env:OLLAMA_MODELS = Join-Path $models "ollama"
$srv = Start-Process (Join-Path $ollamaDir "ollama.exe") -ArgumentList "serve" -WindowStyle Hidden -PassThru
Start-Sleep -Seconds 5
Set-Content -Encoding ascii (Join-Path $models "Modelfile") "FROM ./qwen3.5-4b-q4_k_m.gguf`nPARAMETER num_ctx 16384`nPARAMETER temperature 0.8"
Push-Location $models
& (Join-Path $ollamaDir "ollama.exe") create slovoplet -f Modelfile
Pop-Location
taskkill /PID $srv.Id /T /F | Out-Null
Remove-Item $gguf
Write-Output "Свой ИИ готов: $ollamaDir, $($env:OLLAMA_MODELS)"
