# Скелет для модели персонажа капитана (этап 9, CHARACTER_PIPELINE.md §13): статичный меш → меш со скелетом KayKit
# Rig_Medium (имена костей как у Skeleton_Warrior.glb) в той позе, в какой модель сделана (руки вниз, «A-поза»).
# Клипы KayKit на эту позу садятся в игре (CharRig, режим "apose": кожа привязывается к T-позе через поворот звеньев).
#
# Blender без окна:
#   blender -b --factory-startup -P tools/blender/rig_custom_char.py -- <вход.glb> <выход.glb> <рост_м> [ключ=значение ...]
# Ключи (все необязательные):
#   tex=2048        — наибольшая сторона текстур (больше — ужать)
#   tris=24000      — бюджет треугольников (больше — упростить сеткой)
#   yaw=0|180|90    — поворот вокруг вертикали до разметки (иначе — сам, по носкам ступней)
#   crotch=0.24 neck=0.6 armpit=0.5 wrist=0.33 — доли роста/руки, если разметка ошиблась
#   metal=0.0       — множитель металличности (1 — как в файле)
#   joints=<путь.json> — куда записать суставы (оси glTF/Godot: x, y вверх, z вперёд)
# Оси: Blender Z вверх; перед модели — −Y Blender (+Z glTF). Левая рука персонажа — +X (как у KayKit).
import bpy, sys, math, json
import numpy as np
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index("--") + 1:]
SRC, DST, HEIGHT = argv[0], argv[1], float(argv[2])
OPT = {}
for a in argv[3:]:
	if "=" in a:
		k, v = a.split("=", 1)
		OPT[k] = v


def opt(k, d):
	return type(d)(OPT[k]) if k in OPT else d


def log(*a):
	print("RIG", *a, flush=True)


# ---------- загрузка и приведение к метрам ----------

def load(path):
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.ops.import_scene.gltf(filepath=path)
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
	ob.name = "Body"
	return ob


def verts_np(ob):
	co = np.empty(len(ob.data.vertices) * 3, dtype=np.float64)
	ob.data.vertices.foreach_get("co", co)
	return co.reshape(-1, 3)


def facing_yaw(V):
	h = V[:, 2].max() - V[:, 2].min()
	z0 = V[:, 2].min()
	low = V[V[:, 2] < z0 + 0.05 * h]
	shin = V[(V[:, 2] > z0 + 0.12 * h) & (V[:, 2] < z0 + 0.2 * h)]
	if len(low) < 10 or len(shin) < 10:
		return 0.0
	dy = np.median(low[:, 1]) - np.median(shin[:, 1])
	return 0.0 if dy < 0 else 180.0   # носки к −Y — уже смотрит вперёд glTF


def normalize(ob):
	V = verts_np(ob)
	yaw = opt("yaw", facing_yaw(V))
	if abs(yaw) > 0.01:
		ob.data.transform(Matrix.Rotation(math.radians(yaw), 4, "Z"))
		V = verts_np(ob)
	h = V[:, 2].max() - V[:, 2].min()
	s = HEIGHT / h
	z0 = V[:, 2].min()
	mid = V[(V[:, 2] > z0 + 0.3 * h) & (V[:, 2] < z0 + 0.5 * h)]
	cx = (np.percentile(mid[:, 0], 5) + np.percentile(mid[:, 0], 95)) * 0.5 if len(mid) else 0.0
	legs = V[V[:, 2] < z0 + 0.2 * h]
	cy = np.median(legs[:, 1]) if len(legs) else 0.0
	m = Matrix.Scale(s, 4) @ Matrix.Translation((-cx, -cy, -z0))
	ob.data.transform(m)
	ob.data.update()
	log("yaw", yaw, "scale", round(s, 4))
	return yaw, s


def decimate(ob, budget):
	ob.data.calc_loop_triangles()
	n = len(ob.data.loop_triangles)
	if n <= budget:
		return n
	mod = ob.modifiers.new("Dec", "DECIMATE")
	mod.ratio = budget / n
	mod.use_collapse_triangulate = True
	bpy.context.view_layer.objects.active = ob
	bpy.ops.object.modifier_apply(modifier=mod.name)
	ob.data.calc_loop_triangles()
	log("decimate", n, "->", len(ob.data.loop_triangles))
	return len(ob.data.loop_triangles)


# ---------- разметка суставов по срезам ----------

def clusters_x(pts, gap):
	if len(pts) == 0:
		return []
	order = np.argsort(pts[:, 0])
	xs = pts[order, 0]
	cuts = np.where(np.diff(xs) > gap)[0]
	out = []
	start = 0
	for c in list(cuts) + [len(xs) - 1]:
		idx = order[start:c + 1]
		out.append({"lo": xs[start], "hi": xs[c], "pts": pts[idx]})
		start = c + 1
	return out


def find_joints(V, H):
	g = 0.012 * H
	dz = 0.006 * H

	def band(z):
		return V[(V[:, 2] >= z - dz) & (V[:, 2] < z + dz)]

	# 1) промежность: ноги — два куска без точек на средней линии
	def legs_apart(z):
		cl = clusters_x(band(z), g)
		if not cl:
			return False
		for c in cl:
			if c["lo"] < 0.008 * H and c["hi"] > -0.008 * H:
				return False
		return any(c["hi"] < 0 for c in cl) and any(c["lo"] > 0 for c in cl)

	zc = None
	if legs_apart(0.06 * H):
		z = 0.06 * H
		while z < 0.5 * H:
			if not legs_apart(z):
				zc = z
				break
			z += 0.004 * H
	if "crotch" in OPT:
		zc = float(OPT["crotch"]) * H
	if zc is None:
		zc = 0.22 * H
		log("crotch: fallback")
	# 2) шея: самое узкое место центрального куска (уши и руки — отдельные куски или шире) в полосе 0,52–0,72 роста
	#    (у всех моделей капитана голова — около 40 % роста)
	def center_w(z):
		cl = clusters_x(band(z), g)
		center = [c for c in cl if c["lo"] < 0.01 * H and c["hi"] > -0.01 * H]
		return (center[0]["hi"] - center[0]["lo"]) if center else 1e9
	zz = np.arange(0.5 * H, 0.74 * H, 0.004 * H)
	cw = np.array([center_w(z) for z in zz])
	cw_s = np.convolve(np.pad(cw, 2, mode="edge"), np.ones(5) / 5.0, mode="valid")
	inner = (zz >= 0.52 * H) & (zz <= 0.72 * H)
	zn0 = float(zz[inner][int(np.argmin(cw_s[inner]))])
	if "neck" in OPT:
		zn0 = float(OPT["neck"]) * H
	# 3) руки (A-поза): кисть — самое выступающее вбок место ниже плеч и выше промежности; плечо — у края корпуса
	#    под шеей, внутрь на полтолщины руки
	z_sh = zn0 - float(OPT.get("sh_drop", 0.035)) * H
	arms = {}
	for side in (1.0, -1.0):
		zlo = max(zc + 0.02 * H, 0.2 * H)
		P = V[(side * V[:, 0] > 0.04 * H) & (V[:, 2] > zlo) & (V[:, 2] < z_sh - 0.06 * H)]
		if len(P) < 30:
			arms[side] = None
			continue
		zs = np.arange(zlo, z_sh - 0.06 * H, 0.005 * H)
		outer = np.array([(side * P[np.abs(P[:, 2] - z) < 0.004 * H, 0]).max() if (np.abs(P[:, 2] - z) < 0.004 * H).any() else 0.0 for z in zs])
		outer_s = np.convolve(np.pad(outer, 2, mode="edge"), np.ones(5) / 5.0, mode="valid")
		ih = int(np.argmax(outer_s))
		z_h = float(zs[ih])
		if "hand_z" in OPT:
			z_h = float(OPT["hand_z"]) * H
		x_out = side * float(outer_s[ih])
		d = np.hypot(P[:, 0] - x_out, P[:, 2] - z_h)
		hp = P[d < float(OPT.get("hand_r", 0.08)) * H]
		hc = Vector(hp.mean(0)) if len(hp) else Vector((x_out - side * 0.03 * H, 0.0, z_h))
		arms[side] = hc
	ok_arms = arms[1.0] is not None and arms[-1.0] is not None
	z_ap = z_sh - 0.05 * H
	if "armpit" in OPT:
		z_ap = float(OPT["armpit"]) * H
	zn = zn0
	J = {}

	def neck_y(z):
		# глубина шеи: середина центрального куска по глубине (поверхность полая — медиана и «передний кусок» врут)
		cl = clusters_x(band(z), g)
		center = [c for c in cl if c["lo"] < 0.01 * H and c["hi"] > -0.01 * H]
		if not center or len(center[0]["pts"]) < 4:
			return 0.0
		ys = center[0]["pts"][:, 1]
		return float(0.5 * (np.percentile(ys, 5) + np.percentile(ys, 95)))

	def trunk_half(z):
		cl = clusters_x(band(z), g)
		center = [c for c in cl if c["lo"] < 0.01 * H and c["hi"] > -0.01 * H]
		return (center[0]["hi"] - center[0]["lo"]) * 0.5 if center else 0.1 * H

	z_sh_top = z_sh
	J["root"] = Vector((0, 0, 0))
	# таз — по глубине верха ног (у героя за ногами плащ)
	tops = []
	for sd in (1.0, -1.0):
		b = band(0.75 * zc)
		b = b[(sd * b[:, 0] > 0.004 * H) & (np.abs(b[:, 0]) < 0.2 * H)]
		if len(b):
			tops.append(float(np.median(b[:, 1])))
	hip_y = float(np.mean(tops)) if tops else trunk_y(zc + 0.03 * H)
	J["hips"] = Vector((0, hip_y, zc + 0.02 * H))
	J["head"] = Vector((0, neck_y(zn), zn))

	def trunk_y(z):
		# позвоночник — прямая от таза к шее (у моделей капитана над грудью нависают подбородки, за спиной — плащи и сумки)
		t = (z - J["hips"].z) / max(1e-6, J["head"].z - J["hips"].z)
		return J["hips"].y + (J["head"].y - J["hips"].y) * t

	J["spine"] = Vector((0, trunk_y(zc + 0.35 * (z_sh_top - zc)), zc + 0.35 * (z_sh_top - zc)))
	J["chest"] = Vector((0, trunk_y(zc + 0.7 * (z_sh_top - zc)), zc + 0.7 * (z_sh_top - zc)))
	# ноги
	for side, sfx in ((1.0, "l"), (-1.0, "r")):
		def leg_at(z, side=side):
			cl = clusters_x(band(z), g)
			c = [k for k in cl if (k["lo"] > -0.004 * H if side > 0 else k["hi"] < 0.004 * H)]
			if not c:
				return None
			k = min(c, key=lambda k: abs(0.5 * (k["lo"] + k["hi"])))
			return Vector((0.5 * (k["lo"] + k["hi"]), float(np.median(k["pts"][:, 1])), z))
		knee_z = 0.5 * zc
		top = leg_at(0.75 * zc) or Vector((side * 0.06 * H, 0, 0.75 * zc))
		zul = zc + 0.01 * H
		J["upperleg." + sfx] = Vector((top.x, J["hips"].y, zul))
		za = max(0.035 * H, 0.2 * zc)
		ank = leg_at(za) or Vector((top.x, top.y, za))
		# глубина лодыжки — по голени над стопой: срез на высоте лодыжки у больших стоп мультяшек режет стопу
		# посередине, и сустав уезжал к носку
		shin = leg_at(max(za + 0.04 * H, 0.35 * zc))
		if shin is not None:
			ank = Vector((ank.x, shin.y, za))
		kn = leg_at(knee_z) or (J["upperleg." + sfx] + ank) * 0.5
		J["lowerleg." + sfx] = Vector((kn.x, kn.y, 0.5 * (zul + za)))
		J["foot." + sfx] = Vector((ank.x, ank.y, za))
		sole = V[(V[:, 2] < 0.03 * H) & ((V[:, 0] > 0) if side > 0 else (V[:, 0] < 0))]
		tip_y = float(np.percentile(sole[:, 1], 3)) if len(sole) else ank.y - 0.05 * H
		J["toes." + sfx] = Vector((ank.x, ank.y + 0.6 * (tip_y - ank.y), 0.015 * H))
	if OPT.get("legs") == "straight":
		# ноги прямые и одинаковые: полы куртки и плащ сбивают срезы (герой: колено уходило наружу, ноги — «иксом»)
		xs = [abs(J[k + s].x) for k in ("upperleg.", "foot.") for s in ("l", "r")]
		lx = float(OPT["leg_x"]) * H if "leg_x" in OPT else sum(xs) / len(xs)
		ys = {k: 0.5 * (J[k + "l"].y + J[k + "r"].y) for k in ("lowerleg.", "foot.", "toes.")}
		for side, sfx in ((1.0, "l"), (-1.0, "r")):
			for k in ("upperleg.", "lowerleg.", "foot.", "toes."):
				p = J[k + sfx]
				J[k + sfx] = Vector((side * lx, J["hips"].y if k == "upperleg." else ys[k], p.z))
		log("legs straight x", round(lx, 4))
	# руки
	for side, sfx in ((1.0, "l"), (-1.0, "r")):
		th = trunk_half(z_sh)
		sh = Vector((side * max(0.05 * H, th - float(OPT.get("sh_in", 0.045)) * H), trunk_y(z_sh), z_sh))
		hc = arms[side]
		if hc is None:
			hc = sh + Vector((side * 0.12 * H, 0, -0.24 * H))
			log("arm", sfx, "fallback")
		dirv = (sh - hc)
		dirv.normalize()
		wr = hc + dirv * float(OPT.get("wrist_off", 0.045)) * H
		el = sh.lerp(wr, 0.5)
		J["upperarm." + sfx] = sh
		J["lowerarm." + sfx] = el
		J["wrist." + sfx] = wr
		J["hand." + sfx] = wr.lerp(hc, 0.3)
		J["handslot." + sfx] = hc
	return J, {"crotch": zc / H, "armpit": z_ap / H, "neck": zn / H, "arms_ok": ok_arms}


PARENT = {"root": "", "hips": "root", "spine": "hips", "chest": "spine", "head": "chest",
	"upperarm.l": "chest", "lowerarm.l": "upperarm.l", "wrist.l": "lowerarm.l", "hand.l": "wrist.l", "handslot.l": "hand.l",
	"upperarm.r": "chest", "lowerarm.r": "upperarm.r", "wrist.r": "lowerarm.r", "hand.r": "wrist.r", "handslot.r": "hand.r",
	"upperleg.l": "hips", "lowerleg.l": "upperleg.l", "foot.l": "lowerleg.l", "toes.l": "foot.l",
	"upperleg.r": "hips", "lowerleg.r": "upperleg.r", "foot.r": "lowerleg.r", "toes.r": "foot.r"}
CHILD = {"hips": "spine", "spine": "chest", "chest": "head", "upperarm.l": "lowerarm.l", "lowerarm.l": "wrist.l",
	"wrist.l": "hand.l", "hand.l": "handslot.l", "upperarm.r": "lowerarm.r", "lowerarm.r": "wrist.r", "wrist.r": "hand.r",
	"hand.r": "handslot.r", "upperleg.l": "lowerleg.l", "lowerleg.l": "foot.l", "foot.l": "toes.l",
	"upperleg.r": "lowerleg.r", "lowerleg.r": "foot.r", "foot.r": "toes.r"}
NO_DEFORM = {"root", "handslot.l", "handslot.r"}


def build_armature(J, H):
	arm = bpy.data.armatures.new("Rig")
	ao = bpy.data.objects.new("Rig", arm)
	bpy.context.scene.collection.objects.link(ao)
	bpy.context.view_layer.objects.active = ao
	bpy.ops.object.mode_set(mode="EDIT")
	eb = {}
	for nm in PARENT:
		b = arm.edit_bones.new(nm)
		b.head = J[nm]
		eb[nm] = b
	for nm, b in eb.items():
		ch = CHILD.get(nm)
		tail = None
		if ch and (J[ch] - J[nm]).length > 0.004 * H:
			tail = J[ch]
		elif nm == "head":
			tail = J[nm] + Vector((0, 0, 0.2 * H))
		elif nm == "root":
			tail = J[nm] + Vector((0, 0, 0.05 * H))
		elif nm.startswith("toes"):
			tail = J[nm] + Vector((0, -0.04 * H, 0))
		elif nm.startswith("handslot"):
			par = J[PARENT[nm]]
			d = (J[nm] - par)
			tail = J[nm] + (d.normalized() * 0.03 * H if d.length > 1e-5 else Vector((0, 0, -0.03 * H)))
		else:
			tail = J[nm] + Vector((0, 0, 0.03 * H))
		b.tail = tail
		b.roll = 0.0
	for nm, b in eb.items():
		if PARENT[nm]:
			b.parent = eb[PARENT[nm]]
			b.use_connect = False
	bpy.ops.object.mode_set(mode="OBJECT")
	for nm in NO_DEFORM:
		arm.bones[nm].use_deform = False
	return ao


def seg_dist(P, a, b):
	ab = b - a
	t = np.clip(((P - a) @ ab) / max(ab @ ab, 1e-12), 0.0, 1.0)
	return np.linalg.norm(P - (a + t[:, None] * ab), axis=1)


def heat_on_copy(ob, ao, H):
	"""Тепловые веса на копии со склеенными вершинами → словарь {индекс вершины копии: [(группа, вес)]} и KD-дерево."""
	import bmesh
	from mathutils import kdtree
	me = ob.data.copy()
	cp = bpy.data.objects.new("HeatCopy", me)
	bpy.context.scene.collection.objects.link(cp)
	bm = bmesh.new()
	bm.from_mesh(me)
	bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.002 * H)
	# мелкие отдельные кусочки (глаза, заклёпки) тепло не находит — не страшно, их доберёт расстояние
	bm.to_mesh(me)
	bm.free()
	bpy.ops.object.select_all(action="DESELECT")
	cp.select_set(True)
	ao.select_set(True)
	bpy.context.view_layer.objects.active = ao
	bpy.ops.object.parent_set(type="ARMATURE_AUTO")
	kd = kdtree.KDTree(len(me.vertices))
	for v in me.vertices:
		kd.insert(v.co, v.index)
	kd.balance()
	gname = {g.index: g.name for g in cp.vertex_groups}
	w = {}
	for v in me.vertices:
		lst = [(gname[g.group], g.weight) for g in v.groups if g.weight > 1e-4]
		if lst:
			w[v.index] = lst
	return w, kd, len(me.vertices), cp


def weights(ob, ao, J, zn, H):
	hw, kd, ncopy, cp = heat_on_copy(ob, ao, H)
	bpy.data.objects.remove(cp, do_unlink=True)
	heat_ok = len(hw) > 0.5 * ncopy
	log("heat on copy: weighted", len(hw), "of", ncopy)
	bpy.ops.object.select_all(action="DESELECT")
	ob.select_set(True)
	ao.select_set(True)
	bpy.context.view_layer.objects.active = ao
	bpy.ops.object.parent_set(type="ARMATURE_NAME")
	names = [b.name for b in ao.data.bones if b.use_deform]
	for nm in names:
		if ob.vertex_groups.get(nm) is None:
			ob.vertex_groups.new(name=nm)
	for v in ob.data.vertices:
		co, idx, dist = kd.find(v.co)
		if idx is not None and dist < 0.004 * H and idx in hw:
			for gn, wt in hw[idx]:
				if gn in names:
					ob.vertex_groups[gn].add([v.index], wt, "REPLACE")
	for nm in names:
		if ob.vertex_groups.get(nm) is None:
			ob.vertex_groups.new(name=nm)
	gi = {ob.vertex_groups[nm].index: nm for nm in names}
	V = verts_np(ob)
	n = len(V)
	tot = np.zeros(n)
	for v in ob.data.vertices:
		s = 0.0
		for g in v.groups:
			if g.group in gi:
				s += g.weight
		tot[v.index] = s
	bad = np.where(tot < 1e-3)[0]
	log("heat", "ok" if heat_ok else "no", "unweighted", len(bad), "of", n)
	# запасная привязка: два ближайших звена, вес ~ 1/d^4, левые кости — только левой половине
	if len(bad):
		segs = []
		for nm in names:
			b = ao.data.bones[nm]
			segs.append((nm, np.array(b.head_local), np.array(b.tail_local)))
		P = V[bad]
		D = np.stack([seg_dist(P, a, b) for _, a, b in segs], 1)
		for j, (nm, _, _) in enumerate(segs):
			if nm.endswith(".r"):
				D[P[:, 0] > 0.02 * H, j] = 1e9
			if nm.endswith(".l"):
				D[P[:, 0] < -0.02 * H, j] = 1e9
		order = np.argsort(D, 1)[:, :2]
		for r, vi in enumerate(bad):
			d0 = D[r, order[r, 0]]
			d1 = D[r, order[r, 1]]
			w0 = 1.0 / (d0 + 0.01 * H) ** 4
			w1 = 1.0 / (d1 + 0.01 * H) ** 4
			s = w0 + w1
			ob.vertex_groups[segs[order[r, 0]][0]].add([int(vi)], w0 / s, "REPLACE")
			ob.vertex_groups[segs[order[r, 1]][0]].add([int(vi)], w1 / s, "REPLACE")
	# всё выше шеи (голова, шапка, уши, борода у лица) — жёстко на «head»
	hz = zn + 0.03 * H
	head_vs = [int(i) for i in np.where(V[:, 2] > hz)[0]]
	if head_vs:
		for nm in names:
			if nm != "head":
				ob.vertex_groups[nm].remove(head_vs)
		ob.vertex_groups["head"].add(head_vs, 1.0, "REPLACE")
	bpy.context.view_layer.objects.active = ob
	ob.select_set(True)
	bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
	bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
	bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)
	bpy.ops.object.mode_set(mode="OBJECT")
	return {"heat": heat_ok, "fallback_verts": int(len(bad)), "head_verts": len(head_vs)}


def textures(max_side, metal_mul):
	for im in bpy.data.images:
		w, h = im.size
		if w == 0:
			continue
		if max(w, h) > max_side:
			k = max_side / max(w, h)
			im.scale(max(1, int(w * k)), max(1, int(h * k)))
			log("tex", im.name, w, "->", im.size[0])
	for mat in bpy.data.materials:
		if not mat.use_nodes:
			continue
		bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
		if bsdf is None:
			continue
		# металличность из карты умножается на коэффициент: свой коэффициент 0 — нет «зеркала» на дереве и коже
		met = bsdf.inputs["Metallic"]
		if met.links:
			sep = met.links[0].from_node
			if metal_mul < 0.999:
				mat.node_tree.links.remove(met.links[0])
				met.default_value = 0.0 if metal_mul <= 0.001 else metal_mul
		else:
			met.default_value = met.default_value * metal_mul
		em = bsdf.inputs.get("Emission Strength")
		if em is not None:
			em.default_value = 0.0


def debug_png(path, V, J, H):
	"""Снимок разметки без рендера: точки меша спереди (x, z) и сбоку (y, z), суставы и звенья — красным."""
	S = 512
	img = np.zeros((S, 2 * S, 4), dtype=np.float32)
	img[..., 3] = 1.0
	img[..., :3] = 0.12
	k = (S - 20) / H

	def put(px, py, col, r=0):
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				x, y = px + dx, py + dy
				if 0 <= x < 2 * S and 0 <= y < S:
					img[y, x, :3] = col

	for view in (0, 1):
		ox = view * S + S // 2
		u = V[:, 0] if view == 0 else -V[:, 1]
		xs = np.clip((ox + u * k).astype(int), 0, 2 * S - 1)
		ys = np.clip((10 + V[:, 2] * k).astype(int), 0, S - 1)
		img[ys, xs, :3] = np.minimum(img[ys, xs, :3] + 0.25, 0.8)
		for nm, par in PARENT.items():
			a = J[nm]
			pa = J[par] if par else None
			if pa is not None:
				for t in np.linspace(0, 1, 40):
					q = pa.lerp(a, t)
					uu = q.x if view == 0 else -q.y
					put(int(ox + uu * k), int(10 + q.z * k), (1.0, 0.6, 0.1))
			uu = a.x if view == 0 else -a.y
			put(int(ox + uu * k), int(10 + a.z * k), (1.0, 0.1, 0.1), 2)
	im = bpy.data.images.new("dbg", 2 * S, S, alpha=True)
	im.pixels.foreach_set(img.ravel())
	im.filepath_raw = path
	im.file_format = "PNG"
	im.save()


def gltf_pos(v):
	return [round(v.x, 4), round(v.z, 4), round(-v.y, 4)]


def main():
	ob = load(SRC)
	yaw, s = normalize(ob)
	tris = decimate(ob, opt("tris", 24000))
	V = verts_np(ob)
	H = V[:, 2].max()
	J, meta = find_joints(V, H)
	log("joints", json.dumps({k: round(v, 3) if isinstance(v, float) else v for k, v in meta.items()}))
	debug_png(DST[:-4] + ".joints.png", V, J, H)
	ao = build_armature(J, H)
	w = weights(ob, ao, J, meta["neck"] * H, H)
	textures(opt("tex", 2048), opt("metal", 0.0))
	bpy.ops.object.select_all(action="SELECT")
	fmt = "WEBP"
	try:
		bpy.ops.export_scene.gltf(filepath=DST, export_format="GLB", export_yup=True, export_apply=False,
			export_animations=False, export_skins=True, export_def_bones=False, export_image_format=fmt,
			export_image_quality=90)
	except TypeError:
		bpy.ops.export_scene.gltf(filepath=DST, export_format="GLB", export_yup=True, export_apply=False,
			export_animations=False, export_skins=True, export_def_bones=False)
	out = {"src": SRC, "height": HEIGHT, "yaw": yaw, "scale": s, "tris": tris, "meta": meta, "weights": w,
		"joints": {k: gltf_pos(v) for k, v in J.items()}}
	jp = OPT.get("joints", DST[:-4] + ".joints.json")
	with open(jp, "w", encoding="utf8", newline="\n") as f:
		json.dump(out, f, ensure_ascii=False, indent=1)
	log("done", DST)


main()
