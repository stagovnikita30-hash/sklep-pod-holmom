class_name Player
extends CharacterBody3D
## Герой: ходьба, бег, спринт, перекат с неуязвимостью, автопрыжок с края, захват цели.
## Ввод читается опросом в _physics_process (так его можно подать сценарием через Input.action_press).
## Числа — data/player.json, чистая логика — PlayerRules и LockRules.

signal state_changed(state: String)
signal lock_changed(target: Node3D)

enum State { MOVE, ROLL, AIR }
const STATE_NAMES := {State.MOVE: "move", State.ROLL: "roll", State.AIR: "air"}
const LAYER_WORLD := 1
const LAYER_PLAYER := 2
const LAYER_ACTORS := 4

var cfg := {}
var view: ActorView
var camera_rig: CameraRig
var state := State.MOVE
var state_time := 0.0
var facing_yaw := 0.0
var lock_target: Node3D
var invulnerable := false
var buffer: InputBuffer
var _now := 0.0
var _roll_dir := Vector3.FORWARD
var _was_on_floor := true
var _unseen := 0.0
var _land_lock := 0.0


func _ready() -> void:
	cfg = Content.load_json("res://data/player.json")
	buffer = InputBuffer.new(float(cfg.get("buffer_sec", 0.15)))
	collision_layer = LAYER_PLAYER
	collision_mask = LAYER_WORLD | LAYER_ACTORS
	floor_snap_length = 0.45
	floor_max_angle = deg_to_rad(50.0)
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = float(cfg.get("capsule_radius", 0.32))
	cap.height = float(cfg.get("capsule_height", 1.75))
	col.shape = cap
	col.position.y = cap.height * 0.5
	add_child(col)
	view = ActorView.new()
	view.name = "View"
	add_child(view)
	view.setup(str(cfg.get("model", "")), float(cfg.get("model_height", 1.75)), float(cfg.get("model_yaw_deg", 0.0)))
	facing_yaw = rotation.y
	add_to_group("player")


func _physics_process(dt: float) -> void:
	_now += dt
	state_time += dt
	if Input.is_action_just_pressed("roll"):
		buffer.push("roll", _now)
	if Input.is_action_just_pressed("lock"):
		_toggle_lock()
	_update_lock(dt)
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var cam_yaw := camera_rig.yaw if camera_rig != null else 0.0
	var wish := PlayerRules.cam_relative(input, cam_yaw)
	match state:
		State.MOVE:
			_move(dt, input, wish)
		State.ROLL:
			_roll(dt)
		State.AIR:
			_air(dt, input, wish)
	velocity.y = maxf(velocity.y - float(cfg.get("gravity", 24.0)) * dt, -float(cfg.get("max_fall_speed", 40.0)))
	if is_on_floor() and velocity.y < 0.0:
		velocity.y = -0.5
	move_and_slide()
	_after_move()
	rotation.y = facing_yaw


func _move(dt: float, input: Vector2, wish: Vector3) -> void:
	_land_lock = maxf(0.0, _land_lock - dt)
	var horiz := Vector3(velocity.x, 0.0, velocity.z)
	var target := Vector3.ZERO
	if input.length() > 0.05:
		target = wish.normalized() * PlayerRules.target_speed(input.length(), Input.is_action_pressed("sprint") and lock_target == null, cfg)
	horiz = PlayerRules.approach(horiz, target, dt, cfg, true)
	velocity.x = horiz.x
	velocity.z = horiz.z
	# лицом: при захвате — к цели, иначе — по ходу
	if lock_target != null:
		facing_yaw = PlayerRules.turn_toward(facing_yaw, PlayerRules.yaw_of(lock_target.global_position - global_position), float(cfg.get("turn_rate", 14.0)), dt)
	elif horiz.length() > 0.3:
		facing_yaw = PlayerRules.turn_toward(facing_yaw, PlayerRules.yaw_of(horiz), float(cfg.get("turn_rate", 14.0)), dt)
	if buffer.consume("roll", _now):
		_start_roll(wish if input.length() > 0.2 else _forward())
		return
	_play_locomotion(horiz.length())


func _start_roll(dir: Vector3) -> void:
	_roll_dir = Vector3(dir.x, 0.0, dir.z).normalized()
	if _roll_dir.length() < 0.5:
		_roll_dir = _forward()
	if lock_target == null:
		facing_yaw = PlayerRules.yaw_of(_roll_dir)
	_set_state(State.ROLL)
	var length := view.clip_length("Roll")
	view.restart("Roll", 0.06, length / maxf(0.1, float(cfg.get("roll_time", 0.55))) if length > 0.0 else 1.0)


func _roll(_dt: float) -> void:
	invulnerable = PlayerRules.roll_invulnerable(state_time, cfg)
	var v := _roll_dir * PlayerRules.roll_speed_at(state_time, cfg)
	velocity.x = v.x
	velocity.z = v.z
	if state_time >= float(cfg.get("roll_time", 0.55)):
		invulnerable = false
		if buffer.peek(_now) == "roll":
			buffer.consume("roll", _now)
			var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
			var cam_yaw := camera_rig.yaw if camera_rig != null else 0.0
			_start_roll(PlayerRules.cam_relative(input, cam_yaw) if input.length() > 0.2 else _roll_dir)
		else:
			_set_state(State.MOVE)


func _air(dt: float, input: Vector2, wish: Vector3) -> void:
	var horiz := Vector3(velocity.x, 0.0, velocity.z)
	var target := wish.normalized() * horiz.length() if input.length() > 0.05 else horiz
	horiz = PlayerRules.approach(horiz, target, dt, cfg, false)
	velocity.x = horiz.x
	velocity.z = horiz.z
	if lock_target != null:
		facing_yaw = PlayerRules.turn_toward(facing_yaw, PlayerRules.yaw_of(lock_target.global_position - global_position), float(cfg.get("turn_rate", 14.0)), dt)
	view.play("Jump", 0.15)


## После шага физики: сошёл с края — автопрыжок или падение; приземлился — обратно в ходьбу.
func _after_move() -> void:
	var on_floor := is_on_floor()
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	if state == State.MOVE and not on_floor:
		if PlayerRules.should_auto_jump(_was_on_floor, on_floor, horiz_speed, velocity.y, cfg):
			velocity.y = float(cfg.get("auto_jump_speed", 6.0))
			view.restart("Jump_Start", 0.05)
			Trace.line("player auto_jump")
		_set_state(State.AIR)
	elif state == State.AIR and on_floor:
		_set_state(State.MOVE)
		view.restart("Jump_Land", 0.05, 1.4)
		_land_lock = 0.15
	_was_on_floor = on_floor


func _play_locomotion(speed: float) -> void:
	if _land_lock > 0.0 and view.current == "Jump_Land":
		return
	var lc := PlayerRules.locomotion_clip(speed, cfg)
	view.play(str(lc[0]), 0.18, float(lc[1]))


func _set_state(s: State) -> void:
	if s == state and s != State.ROLL:
		return
	state = s
	state_time = 0.0
	state_changed.emit(STATE_NAMES[s])


func _forward() -> Vector3:
	return Vector3(-sin(facing_yaw), 0.0, -cos(facing_yaw))


# ---------------------------------------------------------------- захват цели

func _toggle_lock() -> void:
	if lock_target != null:
		_set_lock(null)
		return
	var cands := _candidates()
	var cam := camera_rig.camera if camera_rig != null else null
	var cam_pos := cam.global_position if cam != null else global_position + Vector3(0, 2, 4)
	var cam_fwd := -cam.global_transform.basis.z if cam != null else _forward()
	var i := LockRules.pick(cam_pos, cam_fwd, global_position, cands, cfg.get("lock", {}))
	if i >= 0:
		_set_lock(cands[i]["node"])
	elif camera_rig != null:
		camera_rig.recenter(facing_yaw)   # некого брать — камера встаёт за спину


func switch_lock(side: int) -> void:
	if lock_target == null:
		return
	var cands := _candidates()
	var i := LockRules.switch_to(global_position, lock_target.global_position, cands, side, cfg.get("lock", {}))
	if i >= 0:
		_set_lock(cands[i]["node"])


func _set_lock(t: Node3D) -> void:
	lock_target = t
	_unseen = 0.0
	lock_changed.emit(t)
	Trace.line("player lock " + (str(t.name) if t != null else "off"))


func _update_lock(dt: float) -> void:
	if lock_target == null:
		return
	if not is_instance_valid(lock_target) or not lock_target.is_inside_tree() or not lock_target.is_in_group("lock_target"):
		_set_lock(null)
		return
	_unseen = 0.0 if _visible(lock_point(lock_target)) else _unseen + dt
	if LockRules.should_break(global_position, lock_target.global_position, _unseen, cfg.get("lock", {})):
		_set_lock(null)


func _candidates() -> Array:
	var out: Array = []
	for n in get_tree().get_nodes_in_group("lock_target"):
		var node := n as Node3D
		if node == null or not node.is_inside_tree():
			continue
		var p := lock_point(node)
		out.append({"id": str(node.name), "pos": p, "visible": _visible(p), "node": node})
	return out


static func lock_point(n: Node3D) -> Vector3:
	if n.has_method("lock_point"):
		return n.call("lock_point")
	return n.global_position + Vector3.UP * 1.2


## Видна ли точка с уровня глаз героя (стены и рельеф мешают).
func _visible(p: Vector3) -> bool:
	var from := global_position + Vector3.UP * 1.5
	var q := PhysicsRayQueryParameters3D.create(from, p, LAYER_WORLD)
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Состояние для сценариев и журнала.
func debug_state() -> Dictionary:
	return {
		"state": STATE_NAMES[state],
		"pos": [snappedf(global_position.x, 0.01), snappedf(global_position.y, 0.01), snappedf(global_position.z, 0.01)],
		"speed": snappedf(Vector2(velocity.x, velocity.z).length(), 0.01),
		"vy": snappedf(velocity.y, 0.01),
		"on_floor": is_on_floor(),
		"locked": lock_target != null,
		"lock": str(lock_target.name) if lock_target != null else "",
		"invulnerable": invulnerable,
		"clip": view.current if view != null else "",
		"yaw": snappedf(rad_to_deg(facing_yaw), 0.1),
		"pelvis_h": snappedf(_bone_height("pelvis"), 0.01),
		"head_h": snappedf(_bone_height("head"), 0.01),
		"low_h": snappedf(_lowest_bone_height(), 0.01),
	}


## Высота кости над подошвой героя (для проверки, что тело не уходит в землю).
func _bone_height(bone: String) -> float:
	if view == null or view.skeleton == null:
		return 0.0
	var i := view.skeleton.find_bone(bone)
	if i < 0:
		return 0.0
	return (view.skeleton.global_transform * view.skeleton.get_bone_global_pose(i)).origin.y - global_position.y


func _lowest_bone_height() -> float:
	if view == null or view.skeleton == null:
		return 0.0
	var lo := INF
	var sk := view.skeleton
	for i in sk.get_bone_count():
		lo = minf(lo, (sk.global_transform * sk.get_bone_global_pose(i)).origin.y - global_position.y)
	return lo
