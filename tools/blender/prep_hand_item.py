# Оружие и предметы капитана в руку персонажа (этап 9, CHARACTER_PIPELINE.md §13): оси — как у предметов KayKit в слоте
# руки (handslot): рукоять в начале координат, клинок вдоль +Y; щит — лицом к +Z, тыльная сторона у z ≈ 0.
# Blender без окна:
#   blender -b --factory-startup -P tools/blender/prep_hand_item.py -- sword  <вход.glb> <выход.glb> <длина_м> [tex=1024]
#   blender -b --factory-startup -P tools/blender/prep_hand_item.py -- shield <вход.glb> <выход.glb> <поперечник_м> [tex=1024]
#   blender -b --factory-startup -P tools/blender/prep_hand_item.py -- arrow  <вход.glb> <выход.glb> <длина_м> [tex=512]
#   blender -b --factory-startup -P tools/blender/prep_hand_item.py -- torch  <вход.glb> <выход.glb> <длина_м> [tex=1024]
# tris= — предел треугольников (по умолчанию 4000), metal= — металличность (1 — оставить карту).
# sword: рукоять — между гардой (самое широкое место) и навершием; arrow: острие к −Z glTF (+Y Blender), центр — середина;
# torch: огонь вверх (+Y), хват на трети от низа.
import bpy, sys, math
import numpy as np
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:]
mode, SRC, DST, SIZE = argv[0], argv[1], argv[2], float(argv[3])
OPT = dict(a.split("=", 1) for a in argv[4:] if "=" in a)


def log(*a):
	print("ITEM", *a, flush=True)


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
bpy.ops.object.select_all(action="DESELECT")
for o in meshes:
	o.select_set(True)
bpy.context.view_layer.objects.active = meshes[0]
bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
for o in list(bpy.context.scene.objects):
	if o.type != "MESH":
		bpy.data.objects.remove(o, do_unlink=True)
if len(meshes) > 1:
	bpy.ops.object.join()
ob = bpy.context.view_layer.objects.active


def V():
	co = np.empty(len(ob.data.vertices) * 3)
	ob.data.vertices.foreach_get("co", co)
	return co.reshape(-1, 3)


def xf(m):
	ob.data.transform(m)
	ob.data.update()


v = V()
size = v.max(0) - v.min(0)
ax = int(np.argmax(size))          # длинная ось файла (Blender)
# длинную ось — в Z Blender (= +Y glTF)
if ax == 0:
	xf(Matrix.Rotation(math.radians(90), 4, "Y"))
elif ax == 1:
	xf(Matrix.Rotation(math.radians(-90), 4, "X"))
v = V()
lo, hi = v.min(0), v.max(0)
L = hi[2] - lo[2]

if mode in ("sword", "torch", "arrow"):
	# профиль ширины вдоль длины: у меча гарда — самое широкое место; клинок длиннее рукояти
	bins = 60
	zs = np.linspace(lo[2], hi[2], bins + 1)
	width = np.zeros(bins)
	for i in range(bins):
		m = (v[:, 2] >= zs[i]) & (v[:, 2] < zs[i + 1])
		if m.sum() > 2:
			width[i] = (v[m, 0].max() - v[m, 0].min()) + (v[m, 1].max() - v[m, 1].min())
	if mode == "sword":
		g = int(np.argmax(width))
		z_guard = 0.5 * (zs[g] + zs[g + 1])
		# клинок — в сторону, где длиннее от гарды
		blade_up = (hi[2] - z_guard) > (z_guard - lo[2])
		if not blade_up:
			xf(Matrix.Rotation(math.radians(180), 4, "X"))
			v = V()
			lo, hi = v.min(0), v.max(0)
			z_guard = -z_guard
		grip_len = z_guard - lo[2]
		z_grip = z_guard - 0.45 * grip_len
		c = v[np.abs(v[:, 2] - z_grip) < 0.05 * L]
		cx, cy = (c[:, 0].mean(), c[:, 1].mean()) if len(c) else (0.0, 0.0)
		xf(Matrix.Translation((-cx, -cy, -z_grip)))
	elif mode == "torch":
		# огонь (широкое) — вверх
		top_w = width[-bins // 4:].mean()
		bot_w = width[:bins // 4].mean()
		if bot_w > top_w:
			xf(Matrix.Rotation(math.radians(180), 4, "X"))
			v = V()
			lo, hi = v.min(0), v.max(0)
		z_grip = lo[2] + 0.3 * (hi[2] - lo[2])
		c = v[np.abs(v[:, 2] - z_grip) < 0.05 * L]
		cx, cy = (c[:, 0].mean(), c[:, 1].mean()) if len(c) else (0.0, 0.0)
		xf(Matrix.Translation((-cx, -cy, -z_grip)))
	else:
		# стрела: оперение (широкое) — сзади; острие — к +Y Blender (−Z glTF)
		tail_hi = width[-bins // 5:].mean() > width[:bins // 5].mean()
		# сейчас длина вдоль Z: острие там, где нет оперения
		tip_up = not tail_hi
		xf(Matrix.Rotation(math.radians(-90 if tip_up else 90), 4, "X"))
		v = V()
		c = (v.max(0) + v.min(0)) * 0.5
		xf(Matrix.Translation((-c[0], -c[1], -c[2])))
	v = V()
	k = SIZE / (v.max(0) - v.min(0)).max()
	xf(Matrix.Scale(k, 4))
elif mode == "shield":
	# тонкая ось — толщина; лицо щита к −Y Blender (+Z glTF): выпуклость (умбон) в центре
	v = V()
	size = v.max(0) - v.min(0)
	thin = int(np.argmin(size))
	if thin == 0:
		xf(Matrix.Rotation(math.radians(90), 4, "Z"))
	elif thin == 2:
		xf(Matrix.Rotation(math.radians(90), 4, "X"))
	v = V()
	c = (v.max(0) + v.min(0)) * 0.5
	xf(Matrix.Translation((-c[0], -c[1], -c[2])))
	v = V()
	r = np.hypot(v[:, 0], v[:, 2])
	rmax = r.max()
	mid = v[r < 0.2 * rmax]
	rim = v[r > 0.8 * rmax]
	# умбон выступает сильнее обода в сторону лица
	front_neg = (mid[:, 1].min() - rim[:, 1].min()) < (rim[:, 1].max() - mid[:, 1].max())
	if not front_neg:
		xf(Matrix.Rotation(math.radians(180), 4, "Z"))
	v = V()
	# тыльная сторона (max Y Blender) — к началу координат (+чуть вперёд, рука за щитом)
	xf(Matrix.Translation((0, -v[:, 1].max() - 0.0, 0)))
	v = V()
	k = SIZE / max(np.ptp(v[:, 0]), np.ptp(v[:, 2]))
	xf(Matrix.Scale(k, 4))

# упростить сетку: предмет в руке мелкий на экране (щит капитана — 50 тыс. треугольников)
ob.data.calc_loop_triangles()
nt = len(ob.data.loop_triangles)
lim = int(OPT.get("tris", 4000))
if nt > lim:
	m = ob.modifiers.new("dec", "DECIMATE")
	m.ratio = lim / nt
	bpy.context.view_layer.objects.active = ob
	bpy.ops.object.modifier_apply(modifier=m.name)
	ob.data.calc_loop_triangles()
	log("decimate", nt, "->", len(ob.data.loop_triangles))
tex = int(OPT.get("tex", 1024))
for im in bpy.data.images:
	w, h = im.size
	if w and max(w, h) > tex:
		s = tex / max(w, h)
		im.scale(int(w * s), int(h * s))
metal = float(OPT.get("metal", "1.0"))
for mat in bpy.data.materials:
	if not mat.use_nodes:
		continue
	b = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
	if b is None:
		continue
	if metal < 0.999 and b.inputs["Metallic"].links:
		mat.node_tree.links.remove(b.inputs["Metallic"].links[0])
		b.inputs["Metallic"].default_value = metal
	es = b.inputs.get("Emission Strength")
	if es is not None:
		es.default_value = 0.0
v = V()
log(mode, "size_gltf(x,y,z)", tuple(round(float(c), 3) for c in (np.ptp(v[:, 0]), np.ptp(v[:, 2]), np.ptp(v[:, 1]))))
bpy.ops.export_scene.gltf(filepath=DST, export_format="GLB", export_yup=True, export_apply=True,
	export_animations=False, export_skins=False, export_image_format="WEBP", export_image_quality=90)
log("done", DST)
