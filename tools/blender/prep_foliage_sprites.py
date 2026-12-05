# Спрайты растительности капитана → текстуры травы (этап 9, FOLIAGE_AND_AMBIENCE.md §17).
# Blender без окна (нужен только его numpy и загрузка картинок):
#   blender -b --factory-startup -P tools/blender/prep_foliage_sprites.py -- <папка_png> <папка_вывода> [сторона=512]
# Для каждого foliage_<вид>.png: обрезка по непрозрачному (низ картинки — корень пучка), «растяжка» цвета краёв
# в прозрачную зону (иначе на мипмапах чёрные ореолы: у прозрачных пикселей исходника цвет чёрный), уменьшение до
# стороны N. Альфа сохраняется как есть (в игре — отсечение по 0,5, без полупрозрачного смешивания).
import bpy, sys, os, json
import numpy as np

argv = sys.argv[sys.argv.index("--") + 1:]
src, dst = argv[0], argv[1]
side = int(argv[2]) if len(argv) > 2 else 512
os.makedirs(dst, exist_ok=True)
meta = {}


def bleed(rgb, a, passes):
	"""Цвет непрозрачных пикселей растекается в прозрачные: среднее соседей с уже известным цветом."""
	known = a > 0.5
	col = rgb * known[..., None]
	w = known.astype(np.float32)
	for _ in range(passes):
		if known.all():
			break
		acc = np.zeros_like(col)
		cnt = np.zeros_like(w)
		for dy in (-1, 0, 1):
			for dx in (-1, 0, 1):
				if dx == 0 and dy == 0:
					continue
				acc += np.roll(np.roll(col * w[..., None], dy, 0), dx, 1)
				cnt += np.roll(np.roll(w, dy, 0), dx, 1)
		new = (~known) & (cnt > 0)
		col[new] = acc[new] / cnt[new][:, None]
		w = np.where(new, 1.0, w)
		known = known | new
	# что не дотянулось — средний цвет непрозрачного
	if not known.all():
		mean = rgb[a > 0.5].mean(0) if (a > 0.5).any() else np.array([0.2, 0.3, 0.1])
		col[~known] = mean
	return col


def resize(arr, nw, nh):
	"""Уменьшение усреднением по блокам (точный коэффициент не нужен: билинейная выборка по сетке)."""
	h, w = arr.shape[:2]
	ys = (np.arange(nh) + 0.5) * h / nh - 0.5
	xs = (np.arange(nw) + 0.5) * w / nw - 0.5
	# предварительно размыть, чтобы не было «лесенки» при сильном уменьшении
	k = max(1, int(round(w / nw)))
	if k > 1:
		pad = np.pad(arr, ((k, k), (k, k), (0, 0)), mode="edge")
		cs = pad.cumsum(0).cumsum(1)
		r = k // 2
		y0 = np.arange(h) + k - r - 1
		x0 = np.arange(w) + k - r - 1
		y1 = y0 + k
		x1 = x0 + k
		arr = (cs[y1][:, x1] - cs[y0][:, x1] - cs[y1][:, x0] + cs[y0][:, x0]) / (k * k)
	y0 = np.clip(np.floor(ys).astype(int), 0, h - 1)
	x0 = np.clip(np.floor(xs).astype(int), 0, w - 1)
	y1 = np.clip(y0 + 1, 0, h - 1)
	x1 = np.clip(x0 + 1, 0, w - 1)
	fy = (ys - np.floor(ys))[:, None, None]
	fx = (xs - np.floor(xs))[None, :, None]
	top = arr[y0][:, x0] * (1 - fx) + arr[y0][:, x1] * fx
	bot = arr[y1][:, x0] * (1 - fx) + arr[y1][:, x1] * fx
	return top * (1 - fy) + bot * fy


for f in sorted(os.listdir(src)):
	if not (f.startswith("foliage_") and f.endswith(".png")):
		continue
	im = bpy.data.images.load(os.path.join(src, f))
	w, h = im.size
	px = np.empty(w * h * 4, dtype=np.float32)
	im.pixels.foreach_get(px)
	px = px.reshape(h, w, 4)[::-1]            # Blender хранит снизу вверх
	a = px[..., 3]
	ys, xs = np.where(a > 0.05)
	y0, y1 = ys.min(), ys.max() + 1
	x0, x1 = xs.min(), xs.max() + 1
	pad = int(0.01 * max(w, h))
	y0 = max(0, y0 - pad); x0 = max(0, x0 - pad); x1 = min(w, x1 + pad); y1 = min(h, y1 + 1)
	crop = px[y0:y1, x0:x1].copy()
	ch, cw = crop.shape[:2]
	rgb = bleed(crop[..., :3], crop[..., 3], 64)
	full = np.concatenate([rgb, crop[..., 3:4]], 2)
	k = side / max(cw, ch)
	nw, nh = max(8, int(round(cw * k))), max(8, int(round(ch * k)))
	small = resize(full, nw, nh)
	# после уменьшения ещё раз растянуть цвет (края смешались с фоном при усреднении — фон уже цветной, но на всякий)
	small[..., :3] = bleed(small[..., :3], small[..., 3], 8)
	out = bpy.data.images.new(f[:-4] + "_prep", nw, nh, alpha=True)
	out.pixels.foreach_set(np.ascontiguousarray(small[::-1]).astype(np.float32).ravel())
	out.filepath_raw = os.path.join(dst, f)
	out.file_format = "PNG"
	out.save()
	cover = float((small[..., 3] > 0.5).mean())
	meta[f[:-4]] = {"w": nw, "h": nh, "aspect": round(nw / nh, 4), "src_crop": [int(x0), int(y0), int(cw), int(ch)],
		"cover": round(cover, 3)}
	print("SPR", f, w, "x", h, "->", nw, "x", nh, "cover", round(cover, 3), flush=True)

with open(os.path.join(dst, "sprites.json"), "w", encoding="utf8", newline="\n") as fo:
	json.dump(meta, fo, ensure_ascii=False, indent=1)
