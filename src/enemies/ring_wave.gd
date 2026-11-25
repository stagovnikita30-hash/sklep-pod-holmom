class_name RingWave
extends Node3D
## Кольцо по полу от удара босса: растёт до wave_range, бьёт героя один раз, когда проходит через него.
## Щит не держит; перекат (неуязвимость) проносит сквозь. Стена между центром и героем гасит.

var source: Node3D
var atk := {}
var _r := 0.4
var _done := false
var _mi: MeshInstance3D
var _mat: StandardMaterial3D
const THICK := 0.55


func launch(by: Node3D, pos: Vector3, atk_: Dictionary) -> void:
	source = by
	atk = atk_
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	global_position = pos
	_mi = MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.86
	t.outer_radius = 1.0
	t.rings = 48
	t.ring_segments = 8
	_mi.mesh = t
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat.albedo_color = Color(1.0, 0.35, 0.15, 0.9)
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mi)
	_resize()
	Fx.dust_ring(get_parent(), pos, 2.0)


static func hits(radius: float, thick: float, dist: float, height: float) -> bool:
	return absf(dist - radius) <= thick and height < 0.7


func _physics_process(dt: float) -> void:
	_r += float(atk.get("wave_speed", 8.5)) * dt
	var rng := float(atk.get("wave_range", 8.5))
	if _r >= rng:
		queue_free()
		return
	_mat.albedo_color.a = 0.9 * (1.0 - _r / rng * 0.7)
	_resize()
	if _done:
		return
	var p := get_tree().get_first_node_in_group("player") as Player
	if p == null:
		return
	var to := p.global_position - global_position
	if not hits(_r, THICK, Vector2(to.x, to.z).length(), to.y):
		return
	if not Sight.clear(get_world_3d(), global_position + Vector3.UP * 0.6, p.global_position + Vector3.UP * 0.6, [p, source]):
		return
	var res := p.receive_hit({"source": source if is_instance_valid(source) else self, "damage": int(atk.get("damage", 2)),
		"knockback": float(atk.get("knockback", 6.0)), "kind": "wave", "pos": p.global_position + Vector3.UP * 0.4, "unblockable": true})
	if res != "ignored":
		_done = true
	if source is Enemy and is_instance_valid(source):
		(source as Enemy).last_result = res


func _resize() -> void:
	_mi.scale = Vector3(_r, 0.9, _r)
