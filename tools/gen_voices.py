"""Озвучка реплик врагов и помощников: берёт data/enemies.json и data/summons.json, синтезирует каждую реплику
голосом Windows (Microsoft Irina, ru-RU) и «переодевает» её под героя: чем выше pitch в voice, тем выше и быстрее голос
(гном пищит, огр бубнит). Результат — audio/voice/<id>_<вид>_<номер>.wav (id врага, вид: death/hurt/taunt/spawn).
Запуск:  python tools/gen_voices.py        (нужен Windows с русским голосом; готовые файлы лежат в репозитории)
Только стандартная библиотека Python и PowerShell.
"""
import array, json, os, subprocess, sys, tempfile, wave

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "audio", "voice")
PS = r"""
param([string]$Jobs)
Add-Type -AssemblyName System.Speech
$s = New-Object System.Speech.Synthesis.SpeechSynthesizer
$v = $s.GetInstalledVoices() | Where-Object { $_.VoiceInfo.Culture.Name -like 'ru*' } | Select-Object -First 1
if ($v -eq $null) { exit 3 }
$s.SelectVoice($v.VoiceInfo.Name)
$list = Get-Content -Raw -Encoding UTF8 $Jobs | ConvertFrom-Json
foreach ($j in $list) {
    $s.Rate = [int]$j.rate
    $s.SetOutputToWaveFile($j.out)
    $s.Speak($j.text)
}
$s.Dispose()
"""


def load(name):
    with open(os.path.join(ROOT, "data", name), encoding="utf-8") as f:
        return json.load(f)


def resample(samples, factor):
    """Линейная передискретизация: factor > 1 — выше и быстрее, < 1 — ниже и медленнее."""
    n = int(len(samples) / factor)
    out = array.array("h")
    for i in range(n):
        x = i * factor
        j = int(x)
        frac = x - j
        a = samples[j] if j < len(samples) else 0
        b = samples[j + 1] if j + 1 < len(samples) else a
        out.append(int(a + (b - a) * frac))
    return out


def main():
    os.makedirs(OUT, exist_ok=True)
    jobs = []
    meta = []
    tmp = tempfile.mkdtemp(prefix="voices_")
    for src in ("enemies.json", "summons.json"):
        for key, d in load(src).items():
            if key.startswith("_") or not isinstance(d, dict):
                continue
            pitch = float(d.get("voice", {}).get("pitch", 1.0))
            for kind, lines in d.get("lines", {}).items():
                for i, text in enumerate(lines):
                    raw = os.path.join(tmp, "%s_%s_%d.wav" % (key, kind, i))
                    jobs.append({"out": raw, "text": text, "rate": -1 if pitch < 1.0 else 0})
                    meta.append((raw, os.path.join(OUT, "%s_%s_%d.wav" % (key, kind, i)), pitch))
    jobs_path = os.path.join(tmp, "jobs.json")
    with open(jobs_path, "w", encoding="utf-8") as f:
        json.dump(jobs, f, ensure_ascii=False)
    ps_path = os.path.join(tmp, "say.ps1")
    with open(ps_path, "w", encoding="utf-8-sig") as f:
        f.write(PS)
    r = subprocess.run(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", ps_path, jobs_path])
    if r.returncode == 3:
        print("Нет русского голоса Windows (нужен Microsoft Irina).")
        sys.exit(3)
    for raw, dst, pitch in meta:
        with wave.open(raw, "rb") as w:
            ch, rate, frames = w.getnchannels(), w.getframerate(), w.readframes(w.getnframes())
        s = array.array("h")
        s.frombytes(frames)
        if ch == 2:
            s = array.array("h", [(s[i] + s[i + 1]) // 2 for i in range(0, len(s) - 1, 2)])
        # обрезаем тишину по краям: синтезатор оставляет паузы до и после фразы
        thr = max(1, int(max((abs(v) for v in s), default=1) * 0.03))
        first = next((i for i, v in enumerate(s) if abs(v) > thr), 0)
        last = len(s) - next((i for i, v in enumerate(reversed(s)) if abs(v) > thr), 0)
        pad = int(rate * 0.05)
        s = s[max(0, first - pad):min(len(s), last + pad)]
        s = resample(s, pitch)
        peak = max(1, max(abs(v) for v in s)) if len(s) else 1
        k = 26000.0 / peak
        s = array.array("h", [int(v * k) for v in s])
        with wave.open(dst, "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(rate)
            w.writeframes(s.tobytes())
        print("%-40s %.2f c" % (os.path.basename(dst), len(s) / rate))


if __name__ == "__main__":
    main()
