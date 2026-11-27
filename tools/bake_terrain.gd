extends SceneTree
## Запечь землю мира заново (art/terrain/world_bake.res) — вызывает tools/build.bat перед сборкой.
## Запуск: Godot --headless --path . --script res://tools/bake_terrain.gd


func _init() -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	var wt := WorldTerrain.new(d)
	var b := TerrainBake.make(wt, d, true)
	print("земля запечена: %d кусков, ключ %s" % [b.chunks.size(), b.key])
	quit(0 if ResourceLoader.exists(TerrainBake.PATH) else 1)
