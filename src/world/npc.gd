class_name Npc
extends Interactable
## Житель деревни: стоит, дышит, поворачивается к герою; E — разговор из файла .dtl (data/world.json → npcs).
## path — маршрут [[x, z], …]: ходит по нему туда-обратно; герой рядом — останавливается и смотрит на него.
## look — облик из data/looks.json (гном-кузнец и т. п.).
## Не враг: не в группах hurtable и lock_target — меч, магия и захват цели его не трогают.

const TURN_RATE := 6.0

var id := ""
var title := ""
var dialogue := ""
var view: ActorView
var _home_yaw := 0.0
var _want_yaw := 0.0
var _talk_until := 0.0
var path: Array = []           # точки маршрута (Vector3), пусто — стоит
var _wp := 0
var _dir := 1
var _pause := 0.0
const WALK := 1.25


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
	var look := Enemy.look_of(d)
	view.setup(str(look.get("base", d.get("model", ""))), float(d.get("height", look.get("height", 2.0))), 180.0)
	if not look.is_empty():
		view.apply_look(look)
	elif view.scene_mode:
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
	var now := Time.get_ticks_msec() / 1000.0
	var hero: Node3D = lvl.player if lvl != null else null
	var near := hero != null and hero.global_position.distance_to(global_position) < 3.2
	if path.size() >= 2 and not near and now > _talk_until and not (lvl != null and lvl.dialogue.talking):
		_walk(dt)
		return
	if near and path.size() >= 2:
		var to := hero.global_position - global_position
		to.y = 0.0
		if to.length() > 0.1:
			_want_yaw = PlayerRules.yaw_of(to)
		view.play("Idle", 0.25)
	elif lvl != null and not lvl.dialogue.talking and now > _talk_until:
		_want_yaw = _home_yaw
	rotation.y = PlayerRules.turn_toward(rotation.y, _want_yaw, TURN_RATE, dt)


## Идти к следующей точке маршрута (по земле), в конце — пауза и обратно.
func _walk(dt: float) -> void:
	if _pause > 0.0:
		_pause -= dt
		view.play("Idle", 0.25)
		return
	var target: Vector3 = path[_wp]
	var to := target - global_position
	to.y = 0.0
	if to.length() < 0.25:
		_wp += _dir
		if _wp >= path.size() or _wp < 0:
			_dir = -_dir
			_wp = clampi(_wp + _dir * 2, 0, path.size() - 1)
			_pause = randf_range(1.5, 4.0)
		return
	var step := to.normalized() * minf(WALK * dt, to.length())
	global_position += step
	var par := get_parent()
	if par != null and par.has_method("ground_y"):
		global_position.y = float(par.call("ground_y", global_position.x, global_position.z))
	_want_yaw = PlayerRules.yaw_of(to)
	_home_yaw = _want_yaw
	rotation.y = PlayerRules.turn_toward(rotation.y, _want_yaw, TURN_RATE, dt)
	view.play("Walk", 0.25, 1.0)


func debug_state() -> Dictionary:
	return {"name": str(name), "yaw": snappedf(rad_to_deg(rotation.y), 0.1)}
