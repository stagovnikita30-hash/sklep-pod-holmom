class_name Hazard
extends Node3D
## Лужа на полу после смерти врага: лава (жжёт), яд (жжёт реже), чернила (замедляют).
## Щит и парирование не помогают — только уйти (перекат даёт неуязвимость, как обычно).
## Живёт sec секунд, затем гаснет. Все лужи в группе "hazard": при возрождении героя уровень их убирает.

const KINDS := {
	"lava": {"color": Color(1.0, 0.35, 0.08), "energy": 2.2, "damage": 1, "tick": 0.8},
	"poison": {"color": Color(0.45, 0.9, 0.25), "energy": 1.2, "damage": 1, "tick": 1.4},
	"ink": {"color": Color(0.08, 0.05, 0.14), "energy": 0.0, "damage": 0, "tick": 0.2, "slow": 0.5},
}

var kind := "lava"
var radius := 1.8
var life := 6.0
var _t := 0.0
var _next_tick := 0.0
var _disc: MeshInstance3D
var _mat: StandardMaterial3D


func setup(kind_: String, r: float, sec: float) -> Hazard:
	kind = kind_ if KINDS.has(kind_) else "lava"
	radius = r
	life = sec
	add_to_group("hazard")
	var k: Dictionary = KINDS[kind]
	_disc = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = 0.04
	cm.radial_segments = 32
	_disc.mesh = cm
	_disc.position.y = 0.04
	_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = k["color"]
	_mat.roughness = 0.25 if kind != "ink" else 0.05
	if float(k["energy"]) > 0.0:
		_mat.emission_enabled = true
		_mat.emission = k["color"]
		_mat.emission_energy_multiplier = float(k["energy"])
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_disc.material_override = _mat
	add_child(_disc)
	if float(k["energy"]) > 0.0:
		var l := OmniLight3D.new()
		l.light_color = k["color"]
		l.light_energy = 1.2
		l.omni_range = radius * 2.5
		l.position.y = 0.6
		add_child(l)
	_disc.scale = Vector3(0.2, 1.0, 0.2)
	create_tween().tween_property(_disc, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return self


## Стоит ли герой в луже (по горизонтали, и не высоко над полом).
static func inside(center: Vector3, r: float, p: Vector3) -> bool:
	return Vector2(p.x - center.x, p.z - center.z).length() <= r and absf(p.y - center.y) < 1.2


func _physics_process(dt: float) -> void:
	_t += dt
	var fade := clampf((life - _t) / 0.8, 0.0, 1.0)
	_mat.albedo_color.a = 0.85 * fade
	if _t >= life:
		queue_free()
		return
	var p := get_tree().get_first_node_in_group("player") as Player
	if p == null or not inside(global_position, radius, p.global_position):
		_next_tick = 0.0
		return
	var k: Dictionary = KINDS[kind]
	if k.has("slow"):
		p.slow(float(k["slow"]), 0.3)
	_next_tick -= dt
	if int(k["damage"]) > 0 and _next_tick <= 0.0:
		_next_tick = float(k["tick"])
		p.receive_hit({"source": self, "damage": int(k["damage"]), "knockback": 0.0, "kind": "hazard",
			"unblockable": true, "unparryable": true, "pos": p.global_position + Vector3.UP * 0.3})
