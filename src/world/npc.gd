class_name Npc
extends Interactable
## Житель деревни: стоит, дышит, поворачивается к герою; E — разговор из файла .dtl (data/world.json → npcs).
## Не враг: не в группах hurtable и lock_target — меч, магия и захват цели его не трогают.

const TURN_RATE := 6.0

var id := ""
var title := ""
var dialogue := ""
var view: ActorView
var _home_yaw := 0.0
var _want_yaw := 0.0
var _talk_until := 0.0


func setup(d: Dictionary) -> Npc:
	id = str(d["id"])
	title = str(d.get("name", id))
	name = title
	dialogue = str(d["dialogue"])
	prompt = "Говорить: " + title
	reach = 2.6
	use_time = 0.0
	view = ActorView.new()
	view.name = "View"
	add_child(view)
	view.setup(str(d["model"]), float(d.get("height", 2.0)), 180.0)
	if view.scene_mode:
		view.show_items(d.get("items", []))
	view.play("Idle", 0.0)
	add_child(Prop.box_shape(Vector3(0.9, 1.9, 0.9)))
	return self


func place(pos: Vector3, yaw: float) -> void:
	position = pos
	rotation.y = yaw
	_home_yaw = yaw
	_want_yaw = yaw


func interact(p: Player) -> void:
	var to := p.global_position - global_position
	to.y = 0.0
	if to.length() > 0.1:
		_want_yaw = PlayerRules.yaw_of(to)
	var lvl := get_parent() as Level
	if lvl != null:
		lvl.talk(dialogue)
		if not lvl.dialogue.closed.is_connected(_on_closed):
			lvl.dialogue.closed.connect(_on_closed)


func _on_closed() -> void:
	_talk_until = Time.get_ticks_msec() / 1000.0 + 3.0     # постоит лицом к герою и отвернётся


func _physics_process(dt: float) -> void:
	var lvl := get_parent() as Level
	if lvl != null and not lvl.dialogue.talking and Time.get_ticks_msec() / 1000.0 > _talk_until:
		_want_yaw = _home_yaw
	rotation.y = PlayerRules.turn_toward(rotation.y, _want_yaw, TURN_RATE, dt)


func debug_state() -> Dictionary:
	return {"name": str(name), "yaw": snappedf(rad_to_deg(rotation.y), 0.1)}
