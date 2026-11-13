param([string]$Jobs)
# Синтез речи голосами Windows OneCore (Pavel — мужской, Irina — женский) через WinRT.
# Jobs — JSON-файл: [{"out": "путь.wav", "voice": "Pavel", "ssml": "<speak ...>...</speak>"}, ...]
# Код выхода 3 — нужного голоса нет.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$null = [Windows.Media.SpeechSynthesis.SpeechSynthesizer, Windows.Media.SpeechSynthesis, ContentType = WindowsRuntime]
$null = [Windows.Storage.Streams.DataReader, Windows.Storage.Streams, ContentType = WindowsRuntime]
$asTaskGeneric = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
function Await($op, [Type]$t) {
    $task = $asTaskGeneric.MakeGenericMethod($t).Invoke($null, @($op))
    $task.Wait(-1) | Out-Null
    $task.Result
}
$all = [Windows.Media.SpeechSynthesis.SpeechSynthesizer]::AllVoices
$synth = New-Object Windows.Media.SpeechSynthesis.SpeechSynthesizer
$list = Get-Content -Raw -Encoding UTF8 $Jobs | ConvertFrom-Json
foreach ($j in $list) {
    $v = $all | Where-Object { $_.DisplayName -like ('*' + $j.voice + '*') -and $_.Language -like 'ru*' } | Select-Object -First 1
    if ($v -eq $null) { exit 3 }
    $synth.Voice = $v
    $st = Await ($synth.SynthesizeSsmlToStreamAsync([string]$j.ssml)) ([Windows.Media.SpeechSynthesis.SpeechSynthesisStream])
    $size = [uint32]$st.Size
    $rd = New-Object Windows.Storage.Streams.DataReader($st.GetInputStreamAt(0))
    $null = Await ($rd.LoadAsync($size)) ([UInt32])
    $bytes = New-Object byte[] $size
    $rd.ReadBytes($bytes)
    [IO.File]::WriteAllBytes([string]$j.out, $bytes)
    $rd.Dispose()
    $st.Dispose()
}
$synth.Dispose()
