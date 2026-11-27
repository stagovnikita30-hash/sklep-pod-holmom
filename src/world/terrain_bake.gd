class_name TerrainBake
extends Resource
## Запечённая земля мира: таблица высот и куски сетки (с цветом и масками дорог). Считать всё это в GDScript — секунды,
## поэтому результат лежит в res://art/terrain/world_bake.res и берётся готовым, пока данные рельефа не менялись
## (ключ — WorldTerrain.bake_key). Пересчитывается сам при запуске из исходников; build.bat печёт заново перед сборкой.

const PATH := "res://art/terrain/world_bake.res"
const CHUNK := 55              # куски по 55 м: дальние вне кадра не рисуются

@export var key := ""
@export var size := 0
@export var heights := PackedFloat32Array()
@export var chunks: Array[ArrayMesh] = []
@export var grass := PackedByteArray()


static var _kept: TerrainBake       # держим в памяти: возврат из склепа в мир не грузит землю с диска заново


## Готовая земля для этих данных: из памяти или файла, если ключ совпал, иначе посчитать (и сохранить, если можно писать в res://).
static func load_or_make(wt: WorldTerrain, cfg: Dictionary) -> TerrainBake:
	var key := WorldTerrain.bake_key(cfg)
	if _kept != null and _kept.key == key and _kept.size == wt.size:
		wt.use_grid(_kept.heights)
		wt.use_grass(_kept.grass)
		return _kept
	if ResourceLoader.exists(PATH):
		var b := ResourceLoader.load(PATH, "", ResourceLoader.CACHE_MODE_REPLACE) as TerrainBake
		if b != null and b.key == key and b.size == wt.size and b.heights.size() == (wt.size + 1) * (wt.size + 1):
			wt.use_grid(b.heights)
			wt.use_grass(b.grass)
			_kept = b
			return b
	_kept = make(wt, cfg, not OS.has_feature("template"))
	return _kept


static func make(wt: WorldTerrain, cfg: Dictionary, save: bool) -> TerrainBake:
	var t0 := Time.get_ticks_msec()
	wt.bake()
	var nb := TerrainBake.new()
	nb.key = WorldTerrain.bake_key(cfg)
	nb.size = wt.size
	nb.heights = wt.grid()
	wt.bake_grass()
	nb.grass = wt.grass_bytes()
	var iz := 0
	while iz < wt.size:
		var ix := 0
		while ix < wt.size:
			nb.chunks.append(wt.build_chunk(ix, iz, CHUNK))
			ix += CHUNK
		iz += CHUNK
	print("terrain bake ms ", Time.get_ticks_msec() - t0)
	if save:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PATH.get_base_dir()))
		var err := ResourceSaver.save(nb, PATH, ResourceSaver.FLAG_COMPRESS)
		if err != OK:
			push_warning("земля не сохранена (%s): %d" % [PATH, err])
	return nb
