# Режим prop для prep_custom_model.py (этап 9): модель капитана → art/custom/<id>.glb для мира.
# blender -b --factory-startup -P tools/blender/prep_custom_model.py -- prop <вход.glb> <выход.glb> [ключ=значение …]
# Оси игры: X — ширина, Y — вверх, Z — вперёд (в Blender: X, Z, −Y). Порядок обработки:
#   yaw=град      — поворот вокруг вертикали (чтобы перёд модели смотрел к +Z игры)
#   band=a:b      — след (ширина и глубина) мерить только по вершинам высотой a..b от общей высоты (у домов — стены без
#                   свеса крыши и крыльца); иначе — по всей модели
#   size=X,Y,Z    — размер в метрах по осям игры (след по band, высота — вся модель); 0 — среднее из заданных
#   deck=1        — мост: длина вдоль X; верх настила (полоса посередине ширины) выпрямляется в y=0 — изгиб и подъём
#                   настила задаёт игра (BridgeKit); rail=м — высота парапета/поручня над настилом после выпрямления
#   tris=N        — упростить до N треугольников (collapse)
#   tex=N         — наибольшая сторона текстур
#   metal=0|keep  — 0: металличность 0, карта металличности/шероховатости убирается, шероховатость = rough (по умолчанию 0,85)
#   rough=r       — шероховатость при metal=0
#   cull=0|1      — 1: односторонний материал (закрытые оболочки); 0 — двусторонний (тонкие листья, верёвки)
# В конце печатает строку PREPJSON с итогом (размер, треугольники, текстуры) — её собирает tools/prep_world_models.py.
import bpy, math, json
import numpy as np
from mathutils import Matrix, Vector


def _opts(args):
	d = {}
	for a in args:
		if "=" in a:
			k, v = a.split("=", 1)
			d[k] = v
	return d


def _co(o):
	m = o.data
	co = np.empty(len(m.vertices) * 3, dtype=np.float64)
	m.vertices.foreach_get("co", co)
	return co.reshape(-1, 3)


def _set_co(o, co):
	o.data.vertices.foreach_set("co", co.reshape(-1).astype(np.float32))
	o.data.update()


def _tris(o):
	o.data.calc_loop_triangles()
	return len(o.data.loop_triangles)


def _fix_materials(o, opts, log):
	metal = opts.get("metal", "0")
	rough = float(opts.get("rough", "0.85"))
	cull = opts.get("cull", "1") == "1"
	for slot in o.material_slots:
		m = slot.material
		if m is None:
			continue
		m.use_backface_culling = cull
		if hasattr(m, "blend_method"):
			m.blend_method = "OPAQUE"
		if not m.use_nodes:
			continue
		nt = m.node_tree
		bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
		if bsdf is None:
			continue
		for name in ("Alpha",):
			s = bsdf.inputs.get(name)
			if s is not None:
				for lk in list(s.links):
					nt.links.remove(lk)
				s.default_value = 1.0
		es = bsdf.inputs.get("Emission Strength")
		ec = bsdf.inputs.get("Emission Color")
		if es is not None:
			es.default_value = 0.0
		if ec is not None:
			for lk in list(ec.links):
				nt.links.remove(lk)
			ec.default_value = (0, 0, 0, 1)
		if metal == "0":
			for name in ("Metallic", "Roughness"):
				s = bsdf.inputs[name]
				for lk in list(s.links):
					nt.links.remove(lk)
			bsdf.inputs["Metallic"].default_value = 0.0
			bsdf.inputs["Roughness"].default_value = rough
			# узлы карты металличности без выходов больше не нужны — экспорт их не возьмёт
			for n in list(nt.nodes):
				if n.type in ("SEPARATE_COLOR", "SEPRGB", "SEPARATE_RGB") and not any(o_.links for o_ in n.outputs):
					nt.nodes.remove(n)
			for n in list(nt.nodes):
				if n.type == "TEX_IMAGE" and not any(o_.links for o_ in n.outputs):
					nt.nodes.remove(n)
	log("materials metal", metal, "rough", rough, "cull", cull)


def _scale_images(maxs, log):
	out = []
	for im in bpy.data.images:
		if im.users == 0 or im.size[0] == 0:
			continue
		w, h = im.size
		if max(w, h) > maxs:
			k = maxs / max(w, h)
			im.scale(max(1, int(w * k)), max(1, int(h * k)))
		out.append([im.name, im.size[0], im.size[1]])
	log("images", out)
	return out


def _deck_flatten(o, opts, log):
	co = _co(o)
	x, y, z = co[:, 0], co[:, 1], co[:, 2]
	x0, x1 = x.min(), x.max()
	half_w = max(abs(y.min()), abs(y.max()))
	band = float(opts.get("deckband", "0.3")) * half_w
	nb = 48
	prof = np.full(nb, np.nan)
	idx = np.clip(((x - x0) / (x1 - x0) * nb).astype(int), 0, nb - 1)
	mid = np.abs(y) < band
	for b in range(nb):
		sel = mid & (idx == b)
		if sel.any():
			prof[b] = z[sel].max()
	good = ~np.isnan(prof)
	xs = np.arange(nb)
	prof = np.interp(xs, xs[good], prof[good])
	sm = prof.copy()
	for b in range(nb):                          # медиана по 5 — без ступенек от отдельных досок
		sm[b] = np.median(prof[max(0, b - 2):b + 3])
	centers = x0 + (xs + 0.5) / nb * (x1 - x0)
	dz = np.interp(x, centers, sm)
	co[:, 2] = z - dz
	log("deck profile min/max", round(float(sm.min()), 3), round(float(sm.max()), 3))
	if "rail" in opts:
		edge = np.abs(co[:, 1]) > 0.6 * half_w
		inner = (co[:, 0] > x0 + 0.2 * (x1 - x0)) & (co[:, 0] < x1 - 0.2 * (x1 - x0))
		sel = edge & inner & (co[:, 2] > 0.05)
		if sel.any():
			# высота парапета: верхняя часть краевой полосы (медиана по участкам длины, без столбов)
			tops = []
			for b in range(nb):
				s2 = sel & (idx == b)
				if s2.any():
					tops.append(co[s2, 2].max())
			p = float(np.median(tops))
			k = float(opts["rail"]) / max(p, 0.05)
			co[:, 2] *= k
			log("rail", round(p, 3), "->", opts["rail"], "k", round(k, 3))
	_set_co(o, co)


def run(o, argv, log, bounds, apply, report, export):
	opts = _opts(argv[3:])
	out = argv[2]
	if "yaw" in opts:
		apply(o, Matrix.Rotation(math.radians(float(opts["yaw"])), 4, "Z"))
	_fix_materials(o, opts, log)
	co = _co(o)
	lo, hi = co.min(0), co.max(0)
	H = hi[2] - lo[2]
	ref = co
	if "band" in opts:
		a, b = [float(v) for v in opts["band"].split(":")]
		sel = (co[:, 2] >= lo[2] + a * H) & (co[:, 2] <= lo[2] + b * H)
		if sel.sum() > 20:
			ref = co[sel]
	rlo, rhi = ref.min(0), ref.max(0)
	cx, cy = (rlo[0] + rhi[0]) * 0.5, (rlo[1] + rhi[1]) * 0.5
	apply(o, Matrix.Translation(Vector((-cx, -cy, -lo[2]))))
	# размер: игра X → Blender X, игра Y → Blender Z (высота), игра Z → Blender Y (глубина)
	if "size" in opts:
		gx, gy, gz = [float(v) for v in opts["size"].split(",")]
		ks = {}
		if gx > 0:
			ks["x"] = gx / max(rhi[0] - rlo[0], 1e-6)
		if gz > 0:
			ks["y"] = gz / max(rhi[1] - rlo[1], 1e-6)
		if gy > 0:
			ks["z"] = gy / max(H, 1e-6)
		mean = sum(ks.values()) / max(len(ks), 1)
		apply(o, Matrix.Diagonal(Vector((ks.get("x", mean), ks.get("y", mean), ks.get("z", mean), 1.0))))
		log("scale", {k: round(v, 4) for k, v in ks.items()}, "mean", round(mean, 4))
	if opts.get("deck") == "1":
		_deck_flatten(o, opts, log)
	t0 = _tris(o)
	if "tris" in opts and t0 > int(opts["tris"]):
		md = o.modifiers.new("dec", "DECIMATE")
		md.decimate_type = "COLLAPSE"
		md.ratio = int(opts["tris"]) / t0
		md.use_collapse_triangulate = True
		bpy.context.view_layer.objects.active = o
		bpy.ops.object.modifier_apply(modifier=md.name)
	t1 = _tris(o)
	imgs = _scale_images(int(opts.get("tex", "1024")), log)
	report(o, "out")
	co = _co(o)
	lo, hi = co.min(0), co.max(0)
	try:
		bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, export_apply=True,
			export_animations=False, export_skins=False, export_image_format="WEBP", export_image_quality=85)
	except TypeError:
		bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, export_apply=True,
			export_animations=False, export_skins=False, export_image_format="WEBP")
	log("wrote", out)
	size = [round(float(hi[0] - lo[0]), 3), round(float(hi[2] - lo[2]), 3), round(float(hi[1] - lo[1]), 3)]
	print("PREPJSON " + json.dumps({"out": out, "tris_in": t0, "tris": t1, "size_xyz": size,
		"y_min": round(float(lo[2]), 3), "images": imgs}, ensure_ascii=False), flush=True)
