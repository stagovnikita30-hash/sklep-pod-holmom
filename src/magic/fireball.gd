class_name Fireball
extends Node3D
## Огненный шар: летит вперёд, взрывается от стен, врагов и по времени. Взрыв бьёт врагов вокруг и поджигает
## всё горючее (группа flammable): факелы, кусты, бочки.

var caster: Node3D
var velocity := Vector3.ZERO
var spell := {}
var _t := 0.0
var _done := false


func launch(by: Node3D, pos: Vector3, dir: Vector3, sp: Dictionary) -> void:
	caster = by
	spell = sp
	global_position = pos
	velocity = dir.normalized() * float(sp.get("speed", 15.0))
	var r := float(sp.get("radius", 0.35))
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r * 0.75
	sm.height = r * 1.5
	sm.radial_segments = 16
	sm.rings = 8
	ball.mesh = sm
	ball.material_override = _material()
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ball)
	var light := OmniLight3D.new()
	light.light_bake_mode = Light3D.BAKE_DISABLED   # мимо SDFGI: дешевле и без вспышек-артефактов
	light.light_color = Color(1.0, 0.6, 0.25)
	light.light_energy = 2.0
	light.omni_range = 6.0
	add_child(light)
	add_child(Fx.fire_trail())
	reset_physics_interpolation()
	Audio.play_at("magic_fire", pos, -3.0, randf_range(0.95, 1.1))


static var _mat: ShaderMaterial

## Раскалённое ядро и оранжевый край, поверхность «кипит».
static func _material() -> ShaderMaterial:
	if _mat == null:
		var sh := Shader.new()
		sh.code = """shader_type spatial;
render_mode unshaded, shadows_disabled;
void vertex() {
	VERTEX += NORMAL * 0.07 * sin(VERTEX.x * 23.0 + TIME * 17.0) * sin(VERTEX.y * 19.0 - TIME * 13.0);
}
void fragment() {
	float f = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float boil = 0.5 + 0.5 * sin(UV.x * 40.0 + TIME * 9.0) * sin(UV.y * 30.0 - TIME * 12.0);
	vec3 rim = vec3(1.6, 0.28, 0.03);
	vec3 core = vec3(3.2, 1.9, 0.6);
	ALBEDO = mix(rim, core, smoothstep(0.25, 0.95, f + 0.18 * (boil - 0.5)));
}
"""
		_mat = ShaderMaterial.new()
		_mat.shader = sh
	return _mat


func _physics_process(dt: float) -> void:
	if _done:
		return
	_t += dt
	var from := global_position
	var to := from + velocity * dt
	SwingingChain.projectile_pass(get_tree(), from, to, velocity)    # снаряд героя тоже качает цепи
	# враги по пути
	var r := float(spell.get("radius", 0.35))
	for n in get_tree().get_nodes_in_group("hurtable"):
		var node := n as Node3D
		if node == null or node == caster or not node.has_method("hurtbox"):
			continue
		var hb: Dictionary = node.call("hurtbox")
		var mid: Vector3 = hb["base"] + Vector3.UP * float(hb["height"]) * 0.5
		var closest := Geometry3D.get_closest_point_to_segment(mid, from, to)
		var flat := Vector2(closest.x - mid.x, closest.z - mid.z).length()
		if flat < float(hb["radius"]) + r and absf(closest.y - mid.y) < float(hb["height"]) * 0.5 + r:
			global_position = closest
			_explode()
			return
	var q := PhysicsRayQueryParameters3D.create(from, to, Player.LAYER_WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		global_position = hit["position"] + (hit["normal"] as Vector3) * 0.1
		_explode()
		return
	global_position = to
	if _t > float(spell.get("life", 2.5)):
		_explode()


func _explode() -> void:
	_done = true
	var pos := global_position
	var blast := float(spell.get("blast", 1.6))
	SwingingChain.blast_at(get_tree(), pos, blast + 0.6)        # взрывная волна раскачивает цепи рядом
	for n in get_tree().get_nodes_in_group("hurtable"):
		var node := n as Node3D
		if node == null or node == caster or not node.has_method("hurtbox"):
			continue
		var hb: Dictionary = node.call("hurtbox")
		if CombatRules.sphere_hits_capsule(pos, blast, hb["base"], float(hb["height"]), float(hb["radius"])) and Sight.reaches(pos, node):
			node.call("take_hit", {"source": self, "damage": int(spell.get("damage", 2)), "poise": float(spell.get("poise", 2)),
				"knockback": float(spell.get("knockback", 3.0)), "kind": "fire", "pos": pos})
	for n in get_tree().get_nodes_in_group("flammable"):
		var f := n as Node3D
		if f != null and f.global_position.distance_to(pos) < blast + 0.9 and f.has_method("ignite") \
				and Sight.clear(get_world_3d(), pos, f.global_position + Vector3.UP * 0.8, [f]):
			f.call("ignite")
	Fx.fire_burst(get_parent(), pos, blast)
	Fx.shake(0.35)
	Audio.play_at("explosion", pos, -4.0, randf_range(1.0, 1.15))
	queue_free()
