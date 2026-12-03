extends SceneTree
## Проба генератора мира без окна: сколько чего построено, время по этапам, видимость ориентиров, якоря пещер.
##   godot --headless --path . --script res://tools/worldgen_probe.gd -- [--seed=7] [--size=1024] [--cell=2] [--json=путь]
## --json — записать якоря (ориентиры и входы в пещеры) для этапа 6.


func _init() -> void:
	var seed_ := -1
	var size_ := 0.0
	var cell_ := 0.0
	var json_out := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			seed_ = a.trim_prefix("--seed=").to_int()
		elif a.begins_with("--size="):
			size_ = a.trim_prefix("--size=").to_float()
		elif a.begins_with("--cell="):
			cell_ = a.trim_prefix("--cell=").to_float()
		elif a.begins_with("--json="):
			json_out = a.trim_prefix("--json=")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/overworld.json"))
	var g := WorldGen.generate(data, seed_, size_, cell_)
	print("seed %d size %d cell %.1f  total %d ms  %s" % [g.seed_value, int(g.t.size), g.t.cell, g.total_ms(), str(g.times)])
	var lo := INF
	var hi := -INF
	var steep := 0
	for i in g.t.h.size():
		lo = minf(lo, g.t.h[i])
		hi = maxf(hi, g.t.h[i])
	var k := 0
	var z := -g.play
	while z < g.play:
		var x := -g.play
		while x < g.play:
			if g.t.slope(x, z) > 0.6:
				steep += 1
			k += 1
			x += 8.0
		z += 8.0
	print("heights %.1f..%.1f  steep share in play area %.1f%%" % [lo, hi, 100.0 * steep / maxf(1, k)])
	print("settlements %d, landmarks %d, caves %d, roads %d, bridges %d, houses %d, trees %d, rocks %d" % [
		g.settlements.size(), g.landmarks.size(), g.caves.size(), g.roads.size(), g.bridges.size(), g.houses.size(),
		g.trees.size(), g.rocks.size()])
	for b in g.bridges:
		print("  bridge %s over %s span %.1f  a.y %.1f b.y %.1f  road %s" % [b["kind"], b["over"], b["span"], (b["a"] as Vector3).y, (b["b"] as Vector3).y, b["road"]])
	for r in g.roads:
		var pts: PackedVector3Array = r["pts"]
		var worst := 0.0
		var wi := 0
		var fixed: PackedByteArray = r["fixed"]
		for i in range(1, pts.size()):
			if fixed[i] == 2 or fixed[i - 1] == 2:
				continue
			var d := Vector2(pts[i].x, pts[i].z).distance_to(Vector2(pts[i - 1].x, pts[i - 1].z))
			var gy := absf(g.t.height(pts[i].x, pts[i].z) - g.t.height(pts[i - 1].x, pts[i - 1].z)) / maxf(d, 0.01)
			if gy > worst:
				worst = gy
				wi = i
		var wp := pts[wi]
		print("  road %s→%s  %d pts  worst ground grade %.2f at %d %s road_y %.1f ground %.1f/%.1f fixed %d/%d gorge %s water %d road_d %.1f" % [
			r["a"], r["b"], pts.size(), worst, wi, str(wp), wp.y, g.t.height(wp.x, wp.z), g.t.height(pts[wi - 1].x, pts[wi - 1].z),
			fixed[wi - 1], fixed[wi], str(g.t.is_gorge(wp.x, wp.z)), g.t.water_kind(wp.x, wp.z), g.t.road_d[g.t.near_idx(wp.x, wp.z)]])
		var ni := g.t.near_idx(wp.x, wp.z)
		var pi := g.t.near_idx(pts[wi - 1].x, pts[wi - 1].z)
		print("      river_d %.1f/%.1f gorge_d %.1f/%.1f busy %d/%d" % [g._river_d[ni], g._river_d[pi], g._gorge_d[ni], g._gorge_d[pi], g.t.busy[ni], g.t.busy[pi]])
	print("spawn %s  sees %s" % [str(g.spawn), str(g.visible_landmarks(g.spawn))])
	for s in g.settlements:
		print("  settlement %s at %s y %.1f" % [s["id"], str(s["c"]), float(s["y"])])
	print(JSON.stringify(g.anchors()))
	if json_out != "":
		var f := FileAccess.open(json_out, FileAccess.WRITE)
		f.store_string(JSON.stringify(g.anchors(), "  "))
	quit(0)
