class_name Arrow
extends Node3D
## Стрела: летит с лёгким падением, втыкается в землю и стены; по герою — его защита решает:
## перекат — пролетает мимо, блок — отскакивает и падает, парирование — отбита в сторону, попадание — ранит.

const LIFE := 4.0
const GRAVITY := 3.0
var velocity := Vector3.ZERO
var shooter: Node3D
var damage := 1
var knockback := 2.0
var result := ""
var _t := 0.0
var _stuck := false
var _dodged := false
var style := {}             # заряд мага: {"color", "size", "effect": "slow", "slow_sec"}; пусто — стрела
var _grav := GRAVITY
## Отбита идеальным парированием (COMBAT_AND_AI.md §6): летит обратно в стрелка, бьёт врагов и отскакивает от стен.
var deflected := false
var bounces := 0
var _hit_ids := {}
const DEFLECT := {"max_bounces": 2, "wall_max_up": 0.55, "keep": 0.85, "damage": 2, "speed_mul": 1.15}
## Самонаведение сферы мага (рад/с); 0 — летит прямо.
var homing := 0.0


func launch(from_node: Node3D, pos: Vector3, vel: Vector3, dmg: int, kb: float) -> void:
	shooter = from_node
	global_position = pos
	velocity = vel
	damage = dmg
	knockback = kb
	if style.is_empty():
		_build()
	elif str(style.get("mesh", "")) == "quarrel":
		_build_quarrel()
	else:
		_build_bolt()
	if style.has("gravity"):
		_grav = float(style["gravity"])      # болт арбалета летит по дуге (стрелок целится выше)
	if style.has("homing"):
		homing = float(style["homing"])
	_orient()
	reset_physics_interpolation()   # без этого первый кадр стрела «тянется» из начала координат
	Trace.line("arrow launch from %s dir %s" % [str(from_node.name), str(vel.normalized())])


func _build() -> void:
	var shaft := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.025, 0.025, 0.7)
	shaft.mesh = bm
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.55, 0.4, 0.22)
	shaft.material_override = wood
	add_child(shaft)
	var tip := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(0.05, 0.09, 0.02)
	tip.mesh = pm
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.4, 0.4, 0.42)
	iron.metallic = 0.7
	tip.material_override = iron
	tip.rotation_degrees.x = -90.0
	tip.position = Vector3(0, 0, -0.38)
	add_child(tip)
	var trail := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(0.08, 0.005, 0.12)
	trail.mesh = fm
	var feather := StandardMaterial3D.new()
	feather.albedo_color = Color(0.85, 0.85, 0.8)
	trail.material_override = feather
	trail.position = Vector3(0, 0, 0.3)
	add_child(trail)


## Болт арбалетчика (COMBAT_AND_AI.md §5.2): свой — граненое древко, кованый наконечник-пирамида, три пера;
## тонкий светлый след, чтобы дугу было видно издали. Подмена: art/custom/crossbow_bolt.glb.
func _build_quarrel() -> void:
	var ov := ModelOverrides.instance("crossbow_bolt")
	if ov != null:
		add_child(ov)
	else:
		var k := MeshKit.new()
		var wood := Color(0.5, 0.36, 0.2)
		var iron := Color(0.36, 0.36, 0.4)
		var fl := Color(0.75, 0.2, 0.15)
		k.cylinder(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0, 0.22)), 0.014, 0.014, 0.5, 6, wood)
		k.cone(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0, -0.28)), 0.03, 0.12, 4, iron)
		for i in 3:
			var a := TAU * i / 3.0
			var o := Vector3(cos(a), sin(a), 0.0)
			k.quad(Vector3(0, 0, 0.2), o * 0.045 + Vector3(0, 0, 0.18), o * 0.04 + Vector3(0, 0, 0.06), Vector3(0, 0, 0.04), fl)
			k.quad(Vector3(0, 0, 0.04), o * 0.04 + Vector3(0, 0, 0.06), o * 0.045 + Vector3(0, 0, 0.18), Vector3(0, 0, 0.2), fl)
		var mi := k.instance("Болт")
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	var tr := Fx.fire_trail()
	tr.amount = 16
	tr.lifetime = 0.25
	tr.color_ramp = Fx._ramp(Color(1.0, 0.9, 0.8, 0.5), Color(1.0, 0.9, 0.8, 0.0))
	tr.mesh = Fx._quad(Color(1.0, 0.92, 0.85))
	add_child(tr)


## Заряд мага: светящийся шар со светом и шлейфом, летит прямо.
func _build_bolt() -> void:
	_grav = 0.0
	var col := Color(str(style.get("color", "#a060ff")))
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	var r := float(style.get("size", 0.18))
	sm.radius = r
	sm.height = r * 2.0
	ball.mesh = sm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col.lightened(0.4)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 3.0
	ball.material_override = m
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ball)
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = 1.5
	l.omni_range = 3.0
	add_child(l)
	var tr := Fx.fire_trail()
	tr.color_ramp = Fx._ramp(Color(col.lightened(0.3), 0.9), Color(col, 0.0))
	tr.mesh = Fx._quad(col)
	add_child(tr)


## Идеальное парирование: снаряд уходит обратно в стрелка (прямо в грудь), быстрее, чем летел.
func _deflect(by: Player) -> void:
	deflected = true
	result = ""
	_grav = 0.0
	var spd := velocity.length() * float(DEFLECT["speed_mul"])
	var aim := global_position - velocity.normalized() * 10.0
	if is_instance_valid(shooter):
		aim = shooter.global_position + Vector3.UP * 1.1
	velocity = (aim - global_position).normalized() * maxf(spd, 12.0)
	_hit_ids[by.get_instance_id()] = true
	Fx.spark(get_parent(), global_position, "parry")
	Trace.line("arrow deflected to %s" % (str(shooter.name) if is_instance_valid(shooter) else "?"))
	by.combat_event.emit("deflect")
	_orient()


## Отбитый снаряд бьёт врагов (в том числе стрелка) — с полями отскоков и «в спину», как кинжал.
func _deflect_hits(from: Vector3, to: Vector3) -> bool:
	for n in get_tree().get_nodes_in_group("hurtable"):
		var node := n as Node3D
		if node == null or _hit_ids.has(node.get_instance_id()) or not node.has_method("hurtbox"):
			continue
		var hb: Dictionary = node.call("hurtbox")
		if not SwordArc.blade_hits_capsule(from, to, 0.1, hb["base"], float(hb["height"]), float(hb["radius"])):
			continue
		_hit_ids[node.get_instance_id()] = true
		var fwd: Vector3 = node.call("forward_dir") if node.has_method("forward_dir") else Vector3.ZERO
		var player := get_tree().get_first_node_in_group("player")
		node.call("take_hit", {"source": player, "damage": int(DEFLECT["damage"]), "poise": 2.0, "knockback": 3.0, "kind": "deflect",
			"pos": to, "bounces": bounces, "from_behind": fwd != Vector3.ZERO and RicochetRules.from_behind(velocity, fwd, 70.0),
			"travel": velocity.normalized()})
		result = "deflect_hit"
		Fx.spark(get_parent(), to, "hit")
		queue_free()
		return true
	return false


func _orient() -> void:
	if velocity.length() > 0.01:
		look_at(global_position + velocity, Vector3.UP if absf(velocity.normalized().y) < 0.98 else Vector3.RIGHT)


func _physics_process(dt: float) -> void:
	_t += dt
	if _t > LIFE:
		queue_free()
		return
	if _stuck:
		return
	velocity.y -= _grav * dt
	if homing > 0.0 and not deflected and _t > 0.25:
		var hero := get_tree().get_first_node_in_group("player") as Node3D
		if hero != null:
			var want := (hero.global_position + Vector3.UP * 1.1 - global_position).normalized() * velocity.length()
			velocity = velocity.lerp(want, clampf(homing * dt, 0.0, 1.0))
	var from := global_position
	var to := from + velocity * dt
	if deflected and _deflect_hits(from, to):
		return
	SwingingChain.projectile_pass(get_tree(), from, to, velocity)    # цепи в подземельях качаются от пролетевшей стрелы
	# стена или земля
	var q := PhysicsRayQueryParameters3D.create(from, to, Player.LAYER_WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		if deflected and RicochetRules.can_bounce(bounces, hit["normal"], DEFLECT):
			bounces += 1
			velocity = RicochetRules.reflect(velocity, hit["normal"], float(DEFLECT["keep"]))
			global_position = (hit["position"] as Vector3) + (hit["normal"] as Vector3) * 0.05
			Fx.spark(get_parent(), hit["position"], "block")
			Audio.play_at("hit_wall", global_position, -8.0, 1.7)
			_orient()
			return
		global_position = hit["position"]
		if not style.is_empty() and str(style.get("mesh", "")) != "quarrel":
			Fx.spark(get_parent(), global_position, "hit")
			queue_free()
			return
		_stuck = true
		Trace.line("arrow stuck at %s" % str(global_position))
		Audio.play_at("hit_wall", global_position, -10.0, 1.6)
		return
	# герой
	var p := get_tree().get_first_node_in_group("player") as Player
	if p != null and not _dodged and result == "" and not deflected:
		var chest := p.global_position + Vector3.UP * 1.1
		if Geometry3D.get_closest_point_to_segment(chest, from, to).distance_to(chest) < 0.5:
			Trace.line("arrow reaches hero")
			result = p.receive_hit({"source": self, "damage": damage, "knockback": knockback, "kind": "arrow", "pos": chest})
			match result:
				"hit":
					if str(style.get("effect", "")) == "slow":
						p.slow(float(style.get("slow_mul", 0.55)), float(style.get("slow_sec", 2.0)))
					queue_free()
					return
				"ward":
					queue_free()
					return
				"dodged", "ignored":
					_dodged = true
					result = ""
				"block":
					if not style.is_empty() and str(style.get("mesh", "")) != "quarrel":
						Fx.spark(get_parent(), global_position, "block")
						queue_free()
						return
					velocity = -velocity * 0.15 + Vector3.UP * 2.5
				"parry":
					_deflect(p)
					return
	global_position = to
	_orient()
