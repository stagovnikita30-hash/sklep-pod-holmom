class_name ModelOverrides
extends RefCounted
## Подмена процедурных моделей своими .glb (data/living_world.json → models, FOLIAGE_AND_AMBIENCE.md §14).
## Порядок поиска: res://art/custom/<id>.glb (импортирован редактором) → user://custom/<id>.glb (грузится на ходу через
## GLTFDocument, без импорта). Нет ни одного — null, и вызывающий строит свою процедурную модель. Пайплайны,
## которые ничего не кладут в эти папки, работают как прежде.

const CFG := "res://data/living_world.json"

static var _cfg: Dictionary = {}
static var _cache: Dictionary = {}       # id → PackedScene или null (не найден)


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		_cfg = Content.load_json(CFG)
	return _cfg


## Путь найденного файла или "" — для проверок и панели.
static func path_for(id: String) -> String:
	var m: Dictionary = cfg().get("models", {})
	var res_p := str(m.get("dir", "res://art/custom/")) + id + ".glb"
	if ResourceLoader.exists(res_p):
		return res_p
	var user_p := str(m.get("user_dir", "user://custom/")) + id + ".glb"
	if FileAccess.file_exists(user_p):
		return user_p
	return ""


static func has(id: String) -> bool:
	return path_for(id) != ""


## Новый экземпляр модели id или null. Своё имя узла «Модель_<id>», чтобы проверки и сцены его находили.
static func instance(id: String) -> Node3D:
	if not _cache.has(id):
		_cache[id] = _load(path_for(id))
	var ps: PackedScene = _cache[id]
	if ps == null:
		return null
	var n := ps.instantiate() as Node3D
	if n == null:
		return null
	n.name = "Модель_" + id
	var sc: Dictionary = cfg().get("models", {}).get("scale", {})
	if sc.has(id):
		n.scale = Vector3.ONE * float(sc[id])
	return n


static func _load(path: String) -> PackedScene:
	if path == "":
		return null
	if path.begins_with("res://"):
		return load(path) as PackedScene
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(path, st) != OK:
		push_warning("ModelOverrides: не прочитан %s" % path)
		return null
	var root := doc.generate_scene(st)
	if root == null:
		return null
	var ps := PackedScene.new()
	_own(root, root)
	ps.pack(root)
	root.free()
	return ps


static func _own(n: Node, owner_: Node) -> void:
	for c in n.get_children():
		c.owner = owner_
		_own(c, owner_)


## Сбросить кэш (после того как файл положили во время игры — F1 пересоберёт мир уже с ним).
static func reset() -> void:
	_cache.clear()
	_cfg = {}
