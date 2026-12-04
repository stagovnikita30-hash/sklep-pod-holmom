class_name Dagger
extends Node3D
## Метательный кинжал героя (COMBAT_AND_AI.md §6, «Рикошет»): летит почти прямо (слабая тяжесть), от стен отскакивает
## зеркально (RicochetRules — тот же расчёт, что у линии прицела), от пола — втыкается. Попал во врага — удар с полями
## bounces (сколько было отскоков) и from_behind (подлетел сзади): так срывается каст вампиризма (VampireRules).
## Цепи в подземельях качаются от пролёта. Облик — свой (кованый клинок, гарда, рукоять с обмоткой, кольцо);
## можно подменить своим art/custom/throw_dagger.glb (ModelOverrides). Убирает себя сам.

var velocity := Vector3.ZERO
var thrower: Node3D
var cfg := {}
var bounces := 0
var result := ""            # hit / ricochet_hit / blocked / stuck / missed — для сценариев
var _t := 0.0
var _state := "fly"         # fly / stuck / drop
var _hit_ids := {}
var _spin: Node3D


func launch(by: Node3D, pos: Vector3, vel: Vector3, cfg_: Dictionary) -> void:
	thrower = by
	cfg = cfg_
	name = "Кинжал"
	global_position = pos
	velocity = vel
	add_to_group("dagger")
	_build()
	_orient()
	reset_physics_interpolation()


func _build() -> void:
	_spin = Node3D.new()
	add_child(_spin)
	var ov := ModelOverrides.instance("throw_dagger")
	if ov != null:
		_spin.add_child(ov)
	else:
		_spin.add_child(mesh_node())
	var tr := CPUParticles3D.new()            # тонкий светлый след: видно, куда ушёл кинжал и куда отскочил
	tr.amount = 18
	tr.lifetime = 0.22
	tr.local_coords = false
	tr.gravity = Vector3.ZERO
	tr.initial_velocity_min = 0.0
	tr.initial_velocity_max = 0.05
	tr.scale_amount_min = 0.05
	tr.scale_amount_max = 0.08
	tr.color_ramp = Fx._ramp(Color(1.0, 0.95, 0.8, 0.7), Color(1.0, 0.8, 0.5, 0.0))
	tr.mesh = Fx._quad(Color(1.0, 0.9, 0.7))
	add_child(tr)


## Кованый кинжал вдоль −Z: ромбовидный клинок с долом, гарда, рукоять с обмоткой, кольцо-навершие. Цвет вершин.
static func mesh_node() -> MeshInstance3D:
	var k := MeshKit.new()
	var steel := Color(0.78, 0.8, 0.84)
	var edge := Color(0.93, 0.94, 0.97)
	var dark := Color(0.32, 0.27, 0.22)
	var wrap := Color(0.45, 0.2, 0.14)
	# клинок: ромб в сечении, сужается к острию
	var L := 0.24
	var tip := Vector3(0, 0, -L - 0.02)
	var base_l := Vector3(-0.028, 0, -0.02)
	var base_r := Vector3(0.028, 0, -0.02)
	var top := Vector3(0, 0.008, -0.02)
	var bot := Vector3(0, -0.008, -0.02)
	k.tri(base_l, top, tip, edge)
	k.tri(top, base_r, tip, steel)
	k.tri(base_r, bot, tip, edge)
	k.tri(bot, base_l, tip, steel)
	# гарда и рукоять
	k.box(Transform3D(Basis(), Vector3(0, 0, -0.012)), Vector3(0.09, 0.018, 0.022), dark)
	k.cylinder(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0, 0.0)), 0.012, 0.012, 0.1, 8, wrap)
	for i in 4:                                   # витки обмотки
		k.cylinder(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0, 0.012 + i * 0.022)), 0.0145, 0.0145, 0.008, 8, dark)
	# кольцо-навершие
	for i in 10:
		var a := TAU * i / 10.0
		var p := Vector3(cos(a) * 0.026, sin(a) * 0.026, 0.125)
		k.cube(p, Vector3(0.012, 0.012, 0.01), dark)
	var mi := k.instance("Кинжал")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _orient() -> void:
	if velocity.length() > 0.05:
		look_at(global_position + velocity, Vector3.UP if absf(velocity.normalized().y) < 0.98 else Vector3.RIGHT)


func _physics_process(dt: float) -> void:
	_t += dt
	if _t > float(cfg.get("life", 3.0)):
		queue_free()
		return
	match _state:
		"stuck":
			return
		"drop":
			velocity.y -= 18.0 * dt
			global_position += velocity * dt
			_spin.rotate_x(dt * 14.0)
			if _t > 0.0 and global_position.y < -50.0:
				queue_free()
			return
	velocity.y -= float(cfg.get("gravity", 2.0)) * dt
	var from := global_position
	var to := from + velocity * dt
	SwingingChain.projectile_pass(get_tree(), from, to, velocity)
	if _hit_actor(from, to):
		return
	var q := PhysicsRayQueryParameters3D.create(from, to, Player.LAYER_WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		var n: Vector3 = hit["normal"]
		var hp: Vector3 = hit["position"]
		if RicochetRules.can_bounce(bounces, n, cfg):
			bounces += 1
			velocity = RicochetRules.reflect(velocity, n, float(cfg.get("keep", 0.85)))
			global_position = hp + n * 0.05
			Fx.spark(get_parent(), hp, "block")
			Audio.play_at("hit_wall", hp, -6.0, randf_range(1.7, 1.9))
			Trace.line("dagger bounce %d at %s" % [bounces, str(hp)])
			_orient()
			return
		global_position = hp
		_state = "stuck"
		result = "stuck" if result == "" else result
		Audio.play_at("hit_wall", hp, -9.0, 2.0)
		var tw := create_tween()
		tw.tween_interval(1.6)
		tw.tween_property(self, "scale", Vector3.ONE * 0.01, 0.3)
		tw.tween_callback(queue_free)
		return
	global_position = to
	_orient()


## Попадание во врага (или разбиваемый предмет) на отрезке полёта. Ответ: попал — дальше не летит.
func _hit_actor(from: Vector3, to: Vector3) -> bool:
	for n in get_tree().get_nodes_in_group("hurtable"):
		var node := n as Node3D
		if node == null or node == thrower or _hit_ids.has(node.get_instance_id()) or not node.has_method("hurtbox"):
			continue
		var hb: Dictionary = node.call("hurtbox")
		if not SwordArc.blade_hits_capsule(from, to, 0.08, hb["base"], float(hb["height"]), float(hb["radius"])):
			continue
		_hit_ids[node.get_instance_id()] = true
		var fwd := Vector3.ZERO
		if node.has_method("forward_dir"):
			fwd = node.call("forward_dir")
		var behind := fwd != Vector3.ZERO and RicochetRules.from_behind(velocity, fwd, float(cfg.get("back_deg", 70.0)))
		var at := Geometry3D.get_closest_point_to_segment((hb["base"] as Vector3) + Vector3.UP * float(hb["height"]) * 0.6, from, to)
		var res := str(node.call("take_hit", {"source": thrower, "damage": RicochetRules.damage(int(cfg.get("damage", 1)), bounces, cfg),
			"poise": float(cfg.get("poise", 1.0)), "knockback": float(cfg.get("knockback", 1.5)), "kind": "dagger", "pos": at,
			"bounces": bounces, "from_behind": behind, "travel": velocity.normalized()}))
		Trace.line("dagger hit %s bounces=%d behind=%s -> %s" % [str(node.name), bounces, str(behind), res])
		if res in ["ignored", "blocked"]:
			result = "blocked"
			Fx.spark(get_parent(), at, "block")
			Audio.play_at("hit_wall", at, -4.0, 1.5)
		else:
			result = "ricochet_hit" if bounces > 0 else "hit"
			if bounces > 0 and is_instance_valid(thrower) and thrower is Player:
				(thrower as Player).ricochet_hits += 1
				(thrower as Player).combat_event.emit("ricochet_hit")
				Fx.float_text(get_parent(), at + Vector3.UP * 0.5, "рикошет ×%d" % bounces, Color(1.0, 0.75, 0.35))
		_state = "drop"
		velocity = -velocity.normalized() * 2.0 + Vector3.UP * 3.0
		return true
	return false
