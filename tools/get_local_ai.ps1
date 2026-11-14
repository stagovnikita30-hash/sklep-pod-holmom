# Скачивает свой ИИ игры в папку ai\: llama.cpp (сервер, сборка Vulkan: видеокарты NVIDIA/AMD/Intel, иначе процессор)
# и модель Qwen3.5-4B (Q4_K_M, ~2,7 ГБ, лицензия Apache 2.0). Нужен один раз на компьютере разработчика;
# tools\build.bat кладёт папку ai\ рядом с собранной игрой.
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$llama = Join-Path $root "ai\llama"
$models = Join-Path $root "ai\models"
New-Item -ItemType Directory -Force $llama, $models | Out-Null
$build = "b12377"
$zip = Join-Path $env:TEMP "llama-$build-vulkan.zip"
Invoke-WebRequest "https://github.com/ggml-org/llama.cpp/releases/download/$build/llama-$build-bin-win-vulkan-x64.zip" -OutFile $zip
Add-Type -AssemblyName System.IO.Compression.FileSystem
$z = [System.IO.Compression.ZipFile]::OpenRead($zip)
foreach ($e in $z.Entries) {
  $n = $e.Name
  if ($n -in @("llama-server.exe", "llama-server-impl.dll", "llama.dll", "llama-common.dll", "mtmd.dll", "libomp.dll") -or ($n -like "ggml*.dll" -and $n -notlike "*rpc*") -or $n -like "LICENSE*") {
    [System.IO.Compression.ZipFileExtensions]::ExtractToFile($e, (Join-Path $llama $n), $true)
  }
}
$z.Dispose()
$gguf = Join-Path $models "qwen3.5-4b-q4_k_m.gguf"
if (-not (Test-Path $gguf)) {
  Invoke-WebRequest "https://huggingface.co/unsloth/Qwen3.5-4B-GGUF/resolve/main/Qwen3.5-4B-Q4_K_M.gguf" -OutFile $gguf
}
Write-Output "Свой ИИ готов: $llama, $gguf"
