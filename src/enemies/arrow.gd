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


func launch(from_node: Node3D, pos: Vector3, vel: Vector3, dmg: int, kb: float) -> void:
	shooter = from_node
	global_position = pos
	velocity = vel
	damage = dmg
	knockback = kb
	if style.is_empty():
		_build()
	else:
		_build_bolt()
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
	var from := global_position
	var to := from + velocity * dt
	SwingingChain.projectile_pass(get_tree(), from, to, velocity)    # цепи в подземельях качаются от пролетевшей стрелы
	# стена или земля
	var q := PhysicsRayQueryParameters3D.create(from, to, Player.LAYER_WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		global_position = hit["position"]
		if not style.is_empty():
			Fx.spark(get_parent(), global_position, "hit")
			queue_free()
			return
		_stuck = true
		Trace.line("arrow stuck at %s" % str(global_position))
		Audio.play_at("hit_wall", global_position, -10.0, 1.6)
		return
	# герой
	var p := get_tree().get_first_node_in_group("player") as Player
	if p != null and not _dodged and result == "":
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
					if not style.is_empty():
						Fx.spark(get_parent(), global_position, "block")
						queue_free()
						return
					velocity = -velocity * 0.15 + Vector3.UP * 2.5
				"parry":
					if not style.is_empty():
						Fx.spark(get_parent(), global_position, "parry")
						queue_free()
						return
					velocity = velocity.reflect(Vector3.UP).rotated(Vector3.UP, randf_range(-1.0, 1.0)) * -0.6 + Vector3.UP * 4.0
	global_position = to
	_orient()
