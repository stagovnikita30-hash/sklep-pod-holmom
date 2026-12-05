# Этап 9: текстуры моделей капитана — в сжатие видеокарты (VRAM) с уменьшенными копиями (mipmaps); карты нормалей —
# в режим нормалей. Godot при импорте без окна оставляет вынутые из .glb картинки «без потерь»: 2048² без сжатия —
# ~22 МБ видеопамяти на одну текстуру (сжатая — ~5 МБ).
# python -I -X utf8 tools/fix_custom_tex_import.py [папка ...]   (по умолчанию art/characters/custom и art/custom)
# Потом — импорт: sh tools/godot_import_locked.sh
import json, os, re, struct, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
dirs = sys.argv[1:] or [os.path.join(ROOT, "art", "characters", "custom"), os.path.join(ROOT, "art", "custom")]


def image_files(glb, stem):
	"""Имя файла картинки, которую Godot вынимает из .glb (<stem>_<имя картинки glTF> или <stem>_Image_<N>),
	→ это ли карта нормалей."""
	with open(glb, "rb") as f:
		b = f.read()
	ln = struct.unpack("<I", b[12:16])[0]
	j = json.loads(b[20:20 + ln])
	normals = set()
	for m in j.get("materials", []):
		t = m.get("normalTexture")
		if t is not None:
			src = j["textures"][t["index"]].get("source")
			if src is not None:
				normals.add(src)
	out = {}
	for i, im in enumerate(j.get("images", [])):
		nm = im.get("name") or ("Image_%d" % i)
		out[stem + "_" + nm] = i in normals
		out[stem + "_Image_%d" % i] = i in normals
	return out


changed = 0
for d in dirs:
	for base, _, files in os.walk(d):
		glbs = [f for f in files if f.endswith(".glb")]
		for g in glbs:
			stem = g[:-4]
			imgs = image_files(os.path.join(base, g), stem)
			for f in files:
				m = re.match(r"(.+)\.(webp|png|jpg|jpeg)\.import$", f)
				if not m or m.group(1) not in imgs:
					continue
				p = os.path.join(base, f)
				s = open(p, encoding="utf8").read()
				t = re.sub(r"(?m)^compress/mode=\d", "compress/mode=2", s)
				t = re.sub(r"(?m)^mipmaps/generate=\w+", "mipmaps/generate=true", t)
				if imgs[m.group(1)]:
					t = re.sub(r"(?m)^compress/normal_map=\d", "compress/normal_map=1", t)
				if t != s:
					with open(p, "w", encoding="utf8", newline="\n") as o:
						o.write(t)
					changed += 1
print("изменено файлов импорта:", changed)
