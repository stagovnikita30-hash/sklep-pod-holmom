class_name Chest
extends Interactable
## Сундук: E — открыть, крышка откидывается, из него поднимается находка.
## Содержимое item: key (ключ), heart (здоровье), mana (мана), coin. Открыт один раз — помнит Game (флаг chest_<id>).

signal opened(item: String)

var item := "key"
var id := ""
var is_open := false
var _lid: Node3D
var _gold := false


func setup(item_: String, id_: String, gold: bool = false) -> Chest:
	item = item_
	id = id_
	_gold = gold
	name = "Сундук" if id == "" else "Сундук-" + id
	prompt = "Открыть"
	var m := Prop.model("chest_gold.glb" if gold else "chest.glb", 0.62)
	add_child(m)
	_lid = Prop.find_mesh(m, "chest_gold_lid" if gold else "chest_lid")
	add_child(Prop.box_shape(Vector3(1.0, 0.75, 0.85)))
	if Game.has_flag("chest_" + id):
		_open_now()
	return self


func can_interact(_p: Player) -> bool:
	return not is_open


func interact(p: Player) -> void:
	if is_open:
		return
	is_open = true
	Game.set_flag("chest_" + id)
	Audio.play_at("prop", global_position, -2.0, 0.9)
	if _lid != null:
		var tw := create_tween()
		tw.tween_property(_lid, "rotation_degrees:x", -110.0, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Fx.spark(get_parent(), global_position + Vector3.UP * 0.9, "tell")
	get_tree().create_timer(0.5, false).timeout.connect(func(): _give(p))


func _give(p: Player) -> void:
	if not is_inside_tree():
		return
	var text := ""
	match item:
		"key":
			Game.add_item("key")
			text = "Ключ!"
			_pop("key.gltf.glb")
		"boss_key":
			Game.add_item("boss_key")
			text = "Багровый ключ!"
			_pop("keyring.gltf.glb")
		"shard":
			Game.add_hp_bonus(2, p)
			Game.set_flag("shard")
			text = "Осколок зари: здоровья больше!"
			_pop("coin_stack_large.gltf.glb")
		"shard_caves":
			Game.add_hp_bonus(2, p)
			Game.set_flag("shard_caves")
			text = "Осколок глубин: здоровья больше!"
			_pop("coin_stack_large.gltf.glb")
		"spell:wind", "spell:ward", "spell:golem":
			var sp := item.trim_prefix("spell:")
			Game.learn(sp)
			if sp == "golem" and p.get_parent() is Level:
				(p.get_parent() as Level).tip("golem")
			text = "Свиток: %s (клавиша %d)" % [{"wind": "ветер", "ward": "оберег", "golem": "каменный голем"}[sp], {"wind": 2, "ward": 3, "golem": 5}[sp]]
			_pop("plate_small.gltf.glb")
		"heart":
			if is_instance_valid(p):
				p.heal(3)
			text = "Здоровье +3"
			_pop("bottle_A_brown.gltf.glb")
		"mana":
			if is_instance_valid(p):
				p._give_mana(99.0)
			text = "Мана восстановлена"
			_pop("bottle_B_green.gltf.glb")
		_:
			Game.add_item(item)
			text = "Найдено: монета"
			_pop("coin_stack_small.gltf.glb")
	Audio.play_at("win", global_position, -6.0)
	Game.toast.emit(text)
	opened.emit(item)


## Находка поднимается над сундуком, крутится и исчезает.
func _pop(model_file: String) -> void:
	var m := Prop.model(model_file, 0.9 if model_file.begins_with("key") else 0.7)
	m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # двигает Tween по кадрам экрана
	get_parent().add_child(m)
	m.global_position = global_position + Vector3.UP * 0.7
	var tw := m.create_tween().set_parallel(true)
	tw.tween_property(m, "global_position:y", global_position.y + 1.7, 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(m, "rotation:y", TAU * 2.0, 1.5)
	tw.chain().tween_interval(0.5)
	tw.chain().tween_callback(m.queue_free)


func _open_now() -> void:
	is_open = true
	if _lid != null:
		_lid.rotation_degrees.x = -110.0


func debug_state() -> Dictionary:
	return {"name": str(name), "open": is_open, "item": item}
