class_name MarksmanBrain
extends EnemyBrain
## Арбалетчик (COMBAT_AND_AI.md §5.2; у референса стрелки прячутся за укрытия — клипы «бег в укрытие», «из укрытия»).
## Держит дистанцию, после выстрела перебегает к ближайшей точке укрытия уровня (группа "cover_point"), которая не ближе
## к герою. Прицел читается: красный луч от арбалета к герою; за lock с до выстрела луч замирает и белеет — это знак
## «уходи с линии» (перекат/прыжок вбок). Болт летит по дуге (своя тяжесть) и упирается в стены и землю.

var _laser: MeshInstance3D
var _lmat: StandardMaterial3D
var _aim_dir := Vector3.FORWARD
var _locked := false
var _cover := Vector3.INF
var _cover_t := 0.0
var shots := 0
var relocations := 0


func _ready_brain() -> void:
	_laser = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.012
	cm.bottom_radius = 0.012
	cm.height = 1.0
	cm.radial_segments = 6
	cm.rings = 1
	_laser.mesh = cm
	_lmat = StandardMaterial3D.new()
	_lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_lmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_lmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_lmat.albedo_color = Color(1.0, 0.15, 0.1, 0.55)
	_laser.material_override = _lmat
	_laser.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_laser.top_level = true
	_laser.visible = false
	add_child(_laser)


func engage(dt: float) -> bool:
	if e.target == null:
		return false
	_cover_t -= dt
	var dist := e._player_dist()
	var lo := float(cfg.get("keep_min", 8.0))
	var hi := float(cfg.get("keep_max", 15.0))
	# перебежка в укрытие
	if _cover != Vector3.INF:
		var to := _cover - e.global_position
		to.y = 0.0
		if to.length() < 0.6 or _cover_t < -float(cfg.get("cover_timeout", 3.0)):
			_cover = Vector3.INF
		else:
			e.facing_yaw = PlayerRules.turn_toward(e.facing_yaw, PlayerRules.yaw_of(to), 10.0, dt)
			e._steer(e._avoid(to.normalized()) * float(e.d.get("run_speed", 4.0)), dt)
			e.view.play("Jog_Fwd", 0.15, 1.1)
			e.state = Enemy.S.CHASE
			return true
	e._face_player(dt, 9.0)
	if dist < lo:
		var away := e.global_position - e.target.global_position
		away.y = 0.0
		e._steer(e._avoid(away.normalized()) * float(e.d.get("walk_speed", 2.2)), dt)
		e.view.play("Walk", 0.2, 0.9)
		return true
	if dist > hi:
		e._move_toward_player(dt, float(e.d.get("run_speed", 3.6)), "Jog_Fwd")
		return true
	e._slow(dt)
	e.view.play("Idle", 0.2)
	if e._cooldown <= 0.0 and e._sees_player() and e.tokens != null and e.tokens.request(e.get_instance_id(), "ranged"):
		e._go(Enemy.S.DRAW)
		_locked = false
		e.view.play_from(str(e.d.get("shoot", {}).get("clip", "2H_Ranged_Aiming")), 0.0, 0.8, 0.1)
		Audio.play_at("chain_creak", e.global_position, -10.0, 1.6)        # взвод тетивы
	return true


func force(_id: String) -> bool:
	e._go(Enemy.S.DRAW)
	_locked = false
	e.view.play_from(str(e.d.get("shoot", {}).get("clip", "2H_Ranged_Aiming")), 0.0, 0.8, 0.1)
	return true


func draw(dt: float) -> bool:
	e._slow(dt)
	var sh: Dictionary = e.d.get("shoot", {})
	var aim_sec := float(sh.get("draw", 1.1))
	var lock := float(cfg.get("lock", 0.35))
	var from := muzzle()
	if not _locked:
		e._face_player(dt, 8.0)
		_aim_dir = (ballistic_aim(from) - from).normalized()
	if not _locked and e.state_time >= aim_sec - lock:
		_locked = true          # луч замер — герою пора уходить с линии
		_lmat.albedo_color = Color(1.0, 0.9, 0.85, 0.9)
		Audio.play_at("ui_quill", from, -3.0, 2.2)
		Fx.spark(e.get_parent(), from, "tell")
	if not _locked:
		_lmat.albedo_color = Color(1.0, 0.15, 0.1, 0.35 + 0.3 * clampf(e.state_time / maxf(0.1, aim_sec - lock), 0.0, 1.0))
	_show_laser(from, _aim_dir)
	if e.state_time > 0.4:
		e.view.play(str(sh.get("hold_clip", "2H_Ranged_Aiming")), 0.15)
	if e.state_time >= aim_sec:
		_fire(from)
		_laser.visible = false
		e._go(Enemy.S.RECOVER)
		e.view.play_from(str(sh.get("release_clip", "2H_Ranged_Shoot")), 0.0, 1.0, 0.05)
		_pick_cover()
	return true


func _process(_dt: float) -> void:
	if _laser.visible and (e.state != Enemy.S.DRAW or e.is_dead()):
		_laser.visible = false


func muzzle() -> Vector3:
	return e.global_position + Vector3.UP * e._height * 0.75 + e.forward_dir() * 0.55


## Куда целиться, чтобы болт с тяжестью g долетел до груди героя: поднять точку на g·t²/2 (t — время полёта).
func ballistic_aim(from: Vector3) -> Vector3:
	var to := hero_chest()
	var sh: Dictionary = e.d.get("shoot", {})
	var spd := float(sh.get("arrow_speed", 22.0))
	var g := float(sh.get("bolt", {}).get("gravity", 6.0))
	var t := from.distance_to(to) / maxf(1.0, spd)
	return to + Vector3.UP * 0.5 * g * t * t


func _show_laser(from: Vector3, dir: Vector3) -> void:
	var reach := float(cfg.get("laser_len", 24.0))
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * reach, Player.LAYER_WORLD | Player.LAYER_PLAYER)
	q.exclude = [e.get_rid()]
	var hit := e.get_world_3d().direct_space_state.intersect_ray(q)
	var end: Vector3 = hit["position"] if not hit.is_empty() else from + dir * reach
	var len := from.distance_to(end)
	if len < 0.05:
		_laser.visible = false
		return
	var mid := (from + end) * 0.5
	var y := (end - from).normalized()
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	_laser.global_transform = Transform3D(Basis(x, y * len, z), mid)
	_laser.visible = true


func _fire(from: Vector3) -> void:
	var sh: Dictionary = e.d.get("shoot", {})
	var arrow := Arrow.new()
	arrow.style = sh.get("bolt", {})
	e.get_parent().add_child(arrow)
	arrow.launch(e, from, _aim_dir * float(sh.get("arrow_speed", 22.0)), int(sh.get("damage", 1)), float(sh.get("knockback", 2.5)))
	Audio.play_at(str(sh.get("sound", "shoot")), from, -2.0, randf_range(0.8, 0.9))
	Fx.impulse(from, 0.15, 6.0)
	shots += 1


func _pick_cover() -> void:
	var covers: Array = []
	for n in e.get_tree().get_nodes_in_group("cover_point"):
		covers.append((n as Node3D).global_position)
	if covers.is_empty() or e.target == null:
		return
	var spot := ArchetypeRules.cover_spot(covers, e.global_position, e.target.global_position,
		float(cfg.get("keep_min", 8.0)), float(cfg.get("keep_max", 15.0)))
	if spot != Vector3.INF and Vector2(spot.x - e.global_position.x, spot.z - e.global_position.z).length() > 1.0:
		_cover = spot
		_cover_t = 0.0
		relocations += 1


func on_die() -> void:
	_laser.visible = false


func debug() -> Dictionary:
	return {"brain": "marksman", "shots": shots, "relocations": relocations, "laser": _laser.visible, "locked": _locked,
		"cover": _cover != Vector3.INF}
