class_name QuestItem
extends Interactable
## Вещь для задания жителя (data/world.json → quest_items): лежит в мире, пока задание quest на этапе stage; E — взять
## (+1 к вещи item, флаг got_<item>), подпись — title. Светится тёплым, чтобы её было видно издалека.

var item := ""
var title := ""


func setup(d: Dictionary) -> QuestItem:
	item = str(d["item"])
	title = str(d["title"])
	name = "Вещь-" + item
	prompt = "Взять: " + title
	reach = 2.2
	use_time = 0.4
	collision_layer = 0
	var ps := load("res://assets/kaykit/" + str(d.get("model", "hex/sack.gltf"))) as PackedScene
	if ps != null:
		var m := ps.instantiate() as Node3D
		m.scale = Vector3.ONE * float(d.get("scale", 2.2))
		add_child(m)
	var l := OmniLight3D.new()
	l.light_bake_mode = Light3D.BAKE_DISABLED
	l.light_color = Color(1.0, 0.8, 0.45)
	l.light_energy = 1.4
	l.omni_range = 3.0
	l.position.y = 1.0
	add_child(l)
	return self


## Лежит ли вещь сейчас: задание на нужном этапе и её ещё не брали.
static func wanted(d: Dictionary) -> bool:
	return Game.quest(str(d["quest"])) == int(d.get("stage", 1)) and not Game.has_flag("got_" + str(d["item"]))


func interact(_p: Player) -> void:
	Game.add_item(item)
	Game.set_flag("got_" + item)
	Audio.play_at("win", global_position, -8.0, 1.3)
	Game.toast.emit(title + " — у тебя")
	Fx.heal_burst(get_parent(), global_position + Vector3.UP * 0.5)
	queue_free()


func debug_state() -> Dictionary:
	return {"name": str(name)}
