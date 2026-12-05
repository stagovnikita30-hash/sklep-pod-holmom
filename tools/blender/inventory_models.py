# Опись моделей капитана (этап 9, art/custom/README.md): габариты, треугольники, текстуры, металличность/шероховатость,
# куда смотрит перед. Blender без окна:
#   blender -b --factory-startup -P tools/blender/inventory_models.py -- <папка_с_glb> <выход.jsonl>
# Ничего не пишет в модели. Одна строка JSON на файл.
import bpy, sys, os, json
import numpy as np

argv = sys.argv[sys.argv.index("--") + 1:]
src_dir, out_path = argv[0], argv[1]


def one(path):
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.ops.import_scene.gltf(filepath=path)
	meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
	tris = 0
	verts = []
	for o in meshes:
		m = o.data
		m.calc_loop_triangles()
		tris += len(m.loop_triangles)
		co = np.empty(len(m.vertices) * 3, dtype=np.float32)
		m.vertices.foreach_get("co", co)
		co = co.reshape(-1, 3)
		mw = np.array(o.matrix_world)
		co = co @ mw[:3, :3].T + mw[:3, 3]
		verts.append(co)
	v = np.concatenate(verts) if verts else np.zeros((1, 3))
	lo, hi = v.min(0), v.max(0)
	size = hi - lo
	h = size[2]
	# перед: носки ступней выступают вперёд сильнее пяток — сравнить центр нижней полосы и полосы голени по Y
	low = v[v[:, 2] < lo[2] + 0.05 * h]
	shin = v[(v[:, 2] > lo[2] + 0.12 * h) & (v[:, 2] < lo[2] + 0.2 * h)]
	fwd = None
	if len(low) > 10 and len(shin) > 10:
		dy = float(np.median(low[:, 1]) - np.median(shin[:, 1]))
		fwd = "-Y" if dy < 0 else "+Y"
		fwd_d = round(float(dy / max(h, 1e-6)), 3)
	else:
		fwd_d = 0
	imgs = []
	for im in bpy.data.images:
		if im.size[0] == 0:
			continue
		imgs.append({"name": im.name, "w": int(im.size[0]), "h": int(im.size[1])})
	mats = []
	for mat in bpy.data.materials:
		if not mat.use_nodes:
			continue
		bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
		if bsdf is None:
			continue
		info = {"name": mat.name, "metal": round(bsdf.inputs["Metallic"].default_value, 3),
			"rough": round(bsdf.inputs["Roughness"].default_value, 3),
			"blend": getattr(mat, "surface_render_method", "")}
		# средние каналы карты металличности/шероховатости (glTF: G — шероховатость, B — металличность)
		mr = None
		for lk in mat.node_tree.links:
			if lk.to_socket.name in ("Metallic", "Roughness"):
				n = lk.from_node
				while n is not None and n.type != "TEX_IMAGE":
					n = n.inputs[0].links[0].from_node if n.inputs and n.inputs[0].links else None
				if n is not None and n.image is not None:
					mr = n.image
		if mr is not None and mr.size[0] > 0:
			px = np.empty(mr.size[0] * mr.size[1] * 4, dtype=np.float32)
			mr.pixels.foreach_get(px)
			px = px.reshape(-1, 4)[::97]
			info["mr_img"] = mr.name
			info["mr_rough_mean"] = round(float(px[:, 1].mean()), 3)
			info["mr_metal_mean"] = round(float(px[:, 2].mean()), 3)
			info["mr_metal_p90"] = round(float(np.percentile(px[:, 2], 90)), 3)
			info["mr_rough_p10"] = round(float(np.percentile(px[:, 1], 10)), 3)
		mats.append(info)
	arm = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]
	return {"file": os.path.basename(path), "objects": len(meshes), "tris": tris, "verts": int(len(v)),
		"size": [round(float(c), 4) for c in size], "lo": [round(float(c), 4) for c in lo],
		"fwd": fwd, "fwd_d": fwd_d, "images": imgs, "mats": mats, "armature": len(arm),
		"anims": len(bpy.data.actions)}


files = sorted(f for f in os.listdir(src_dir) if f.lower().endswith(".glb"))
only = argv[2].split("|") if len(argv) > 2 and argv[2] else None
with open(out_path, "w", encoding="utf8", newline="\n") as out:
	for f in files:
		if only and os.path.splitext(f)[0] not in only:
			continue
		try:
			d = one(os.path.join(src_dir, f))
		except Exception as e:
			d = {"file": f, "error": str(e)}
		out.write(json.dumps(d, ensure_ascii=False) + "\n")
		out.flush()
		print("INV", f, d.get("tris"), d.get("size"), flush=True)
