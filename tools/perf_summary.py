# Сводка замеров кадров из trace.jsonl прогонов tools/perf_runs.ps1 (INTEGRATION_AND_PLAYTEST.md §7).
# python -I -X utf8 tools/perf_summary.py <папка_до> [<папка_после>]  — таблица Markdown: кадры/с, кадр средний и худший (мс),
# 99-й процентиль кадра, вызовы отрисовки, видеопамять, загрузка до игры (с). Первые 3 с прогона не считаются (загрузка).
import json, os, sys


def stats(path):
	rows = []
	load = None
	res = "?"
	with open(path, encoding="utf8") as f:
		for line in f:
			try:
				d = json.loads(line)
			except ValueError:
				continue
			if "result" in d:
				res = d["result"]
				continue
			if "load_ms" in d and load is None:
				load = d["load_ms"] / 1000.0
			rows.append(d)
	body = [r for r in rows if r.get("t", 0) >= 3.0 and "ms" in r]
	if not body:
		body = [r for r in rows if "fps" in r]
	if not body:
		return None
	fps = sum(r["fps"] for r in body) / len(body)
	ms = [r.get("ms", 0.0) for r in body if r.get("ms", 0.0) > 0]
	mx = [r.get("ms_max", 0.0) for r in body]
	mx_sorted = sorted(mx)
	p99 = mx_sorted[min(len(mx_sorted) - 1, int(len(mx_sorted) * 0.99))] if mx_sorted else 0
	draw = [r.get("draw", 0) for r in body]
	vram = [r.get("vram_mb", 0.0) for r in body]
	return {"fps": fps, "ms": (sum(ms) / len(ms)) if ms else 0, "worst": max(mx) if mx else 0, "p99": p99,
		"draw": (sum(draw) / len(draw)) if draw else 0, "vram": max(vram) if vram else 0, "load": load, "res": res}


def collect(root):
	out = {}
	if not os.path.isdir(root):
		return out
	for n in sorted(os.listdir(root)):
		p = os.path.join(root, n, "trace.jsonl")
		if os.path.isfile(p):
			s = stats(p)
			if s:
				out[n] = s
	return out


def fmt(s):
	if s is None:
		return "—"
	ld = "%.1f" % s["load"] if s["load"] is not None else "—"
	return "%.0f | %.1f | %.0f | %.0f | %.0f | %.0f | %s | %s" % (s["fps"], s["ms"], s["p99"], s["worst"], s["draw"], s["vram"], ld, s["res"])


a = collect(sys.argv[1])
b = collect(sys.argv[2]) if len(sys.argv) > 2 else {}
head = "кадры/с | кадр, мс | 99%, мс | худший, мс | отрисовок | видеопамять, МБ | загрузка, с | итог"
if b:
	print("| сценарий | ДО: " + head + " | ПОСЛЕ: " + head + " |")
	print("|---" * 17 + "|")
	for n in sorted(set(a) | set(b)):
		print("| %s | %s | %s |" % (n, fmt(a.get(n)), fmt(b.get(n))))
else:
	print("| сценарий | " + head + " |")
	print("|---" * 9 + "|")
	for n in sorted(a):
		print("| %s | %s |" % (n, fmt(a[n])))
