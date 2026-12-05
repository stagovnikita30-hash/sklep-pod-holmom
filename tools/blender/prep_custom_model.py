# Подготовка своей модели капитана к подмене art/custom/<id>.glb (art/custom/README.md).
# Blender без окна: blender -b --factory-startup -P tools/blender/prep_custom_model.py -- <режим> <вход.glb> <выход.glb> [параметры]
#   info  <вход.glb>                       — только габариты (ничего не пишет)
#   leaf  <вход> <выход> <ширина> <высота> <толщина> [half=left|right] — створка: центр по X, низ y=0, ширина вдоль X,
#         толщина вдоль Z, лицо (кольцо-ручка) остаётся к +Z игры; half — половина двойных ворот (разрез по середине X)
#   horse <вход> <выход> <высота> [поворот_град] — лошадь: поворот вокруг вертикали (чтобы морда смотрела к +Z игры),
#         низ y=0, центр по X/Z, общая высота в метрах
#   prop  <вход> <выход> [ключ=значение …] — постройки, мосты, деревья, предметы мира (этап 9): размер в метрах, низ y=0,
#         центр по следу, упрощение до бюджета треугольников, уменьшение текстур, металличность 0 у не-металла.
#         Ключи и порядок — tools/blender/prep_prop.py; список моделей — tools/world_models.json (tools/prep_world_models.py).
# Оси Blender: Z вверх, −Y «вперёд» glTF (+Z glTF = −Y Blender). Экспорт glTF сам переводит Z-up → Y-up.
import bpy, bmesh, sys, math
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index("--") + 1:]
mode = argv[0]


def log(*a):
	print("PREP", *a, flush=True)


def load(path):
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.ops.import_scene.gltf(filepath=path)
	meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
	# снять родителей с сохранением мирового положения и применить преобразования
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
	return bpy.context.view_layer.objects.active


def bounds(o):
	vs = [o.matrix_world @ v.co for v in o.data.vertices]
	lo = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
	hi = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
	return lo, hi


def apply(o, m):
	o.data.transform(m)
	o.data.update()


def report(o, tag):
	lo, hi = bounds(o)
	sz = hi - lo
	log(tag, "verts", len(o.data.vertices), "size_xyz(blender)", tuple(round(c, 3) for c in sz),
		"lo", tuple(round(c, 3) for c in lo), "hi", tuple(round(c, 3) for c in hi), "mats", len(o.data.materials))


def export(path):
	bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_apply=True,
		export_animations=False, export_skins=False)
	log("wrote", path)


o = load(argv[1])
report(o, "in")
if mode == "info":
	o.data.calc_loop_triangles()
	imgs = [(im.name, im.size[0], im.size[1]) for im in bpy.data.images if im.size[0] > 0]
	log("info tris", len(o.data.loop_triangles), "imgs", imgs)
	sys.exit(0)

if mode == "prop":
	import os
	sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
	import prep_prop
	prep_prop.run(o, argv, log, bounds, apply, report, export)
	sys.exit(0)

if mode == "leaf":
	w, h, th = float(argv[3]), float(argv[4]), float(argv[5])
	half = argv[6].split("=")[1] if len(argv) > 6 else ""
	lo, hi = bounds(o)
	sz = hi - lo
	# толщина — наименьшая из горизонтальных осей; ширина — другая; высота — Z
	if sz.y > sz.x:  # ширина лежит вдоль Y — повернуть на 90° вокруг Z
		apply(o, Matrix.Rotation(math.pi / 2, 4, "Z"))
	if half:
		lo, hi = bounds(o)
		mid = (lo.x + hi.x) * 0.5
		bm = bmesh.new()
		bm.from_mesh(o.data)
		geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
		keep_left = half == "left"
		bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(mid, 0, 0), plane_no=(1, 0, 0),
			clear_outer=keep_left, clear_inner=not keep_left)
		bm.to_mesh(o.data)
		bm.free()
		o.data.update()
	lo, hi = bounds(o)
	c = (lo + hi) * 0.5
	apply(o, Matrix.Translation(Vector((-c.x, -c.y, -lo.z))))
	lo, hi = bounds(o)
	sz = hi - lo
	apply(o, Matrix.Diagonal(Vector((w / sz.x, th / sz.y, h / sz.z, 1.0))))
	report(o, "out")
	export(argv[2])

if mode == "horse":
	target_h = float(argv[3])
	if len(argv) > 4:
		apply(o, Matrix.Rotation(math.radians(float(argv[4])), 4, "Z"))
	lo, hi = bounds(o)
	c = (lo + hi) * 0.5
	apply(o, Matrix.Translation(Vector((-c.x, -c.y, -lo.z))))
	lo, hi = bounds(o)
	s = target_h / (hi.z - lo.z)
	apply(o, Matrix.Scale(s, 4))
	report(o, "out")
	export(argv[2])
