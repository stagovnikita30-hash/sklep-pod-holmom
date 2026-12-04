class_name LightShaft
extends Node3D
## Столб света из щели в своде с пылью (DUNGEONS_AND_PUZZLES.md §4.4): узкий холодный прожектор сверху вниз, в объёмном
## тумане — видимый луч; если объёмный туман выключен качеством (RenderRules), луч дорисовывает мягкий конус
## с яркостью, гаснущей к краям и к полу (свой шейдер-заменитель). В луче медленно плавают пылинки — читаются
## только на свету. Узел стоит на полу, height — до щели в своде. Числа — data/dungeon.json → shafts.

var height := 7.0
var radius := 1.2
var color := Color(0.75, 0.85, 1.0)
var energy := 3.0
var _spot: SpotLight3D
var _cone: MeshInstance3D
var _dust: CPUParticles3D


func setup(h: float, r: float, col: Color, e: float) -> LightShaft:
	height = h
	radius = r
	color = col
	energy = e
	return self


func _ready() -> void:
	_spot = SpotLight3D.new()
	_spot.name = "Луч"
	_spot.light_bake_mode = Light3D.BAKE_DISABLED
	_spot.light_color = color
	_spot.light_energy = energy
	_spot.spot_range = height + 2.0
	_spot.spot_angle = rad_to_deg(atan(radius / height)) * 1.4
	_spot.spot_angle_attenuation = 0.6
	_spot.light_volumetric_fog_energy = 4.0
	_spot.position = Vector3(0, height, 0)
	_spot.rotation_degrees = Vector3(-90, 0, 0)
	add_child(_spot)
	_cone = MeshInstance3D.new()
	_cone.name = "Конус"
	var cm := CylinderMesh.new()
	cm.top_radius = radius * 0.35
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 20
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	_cone.mesh = cm
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform vec3 col : source_color;
uniform float strength = 0.07;
varying float v_h;
void vertex() { v_h = UV.y; }
void fragment() {
	// мягкий луч: ярче в середине силуэта, гаснет к краям цилиндра, у щели в своде и у самого пола
	float edge = pow(clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 4.0);
	float fade = smoothstep(0.0, 0.3, v_h) * smoothstep(1.0, 0.75, v_h);
	ALBEDO = col * strength * edge * fade;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("col", color)
	_cone.material_override = m
	_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cone.position = Vector3(0, height * 0.5, 0)
	add_child(_cone)
	_dust = CPUParticles3D.new()
	_dust.name = "Пыль"
	_dust.amount = 40
	_dust.lifetime = 9.0
	_dust.preprocess = 9.0
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_dust.emission_box_extents = Vector3(radius * 0.7, height * 0.45, radius * 0.7)
	_dust.direction = Vector3(0.3, -0.2, 0.1)
	_dust.spread = 180.0
	_dust.initial_velocity_min = 0.02
	_dust.initial_velocity_max = 0.08
	_dust.gravity = Vector3(0, -0.01, 0)
	_dust.scale_amount_min = 0.012
	_dust.scale_amount_max = 0.03
	_dust.color_ramp = Fx._ramp(Color(1.0, 0.97, 0.9, 0.0), Color(1.0, 0.97, 0.9, 0.0))
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.8, 1.0])
	g.colors = PackedColorArray([Color(1, 0.97, 0.9, 0.0), Color(1, 0.97, 0.9, 0.85), Color(1, 0.97, 0.9, 0.85), Color(1, 0.97, 0.9, 0.0)])
	_dust.color_ramp = g
	_dust.mesh = Fx._quad(Color(0.9, 0.9, 0.85))
	_dust.position = Vector3(0, height * 0.5, 0)
	add_child(_dust)
	apply_quality()
	Prefs.changed.connect(apply_quality)


## Конус-заменитель — только без объёмного тумана (с туманом луч и так виден).
func apply_quality() -> void:
	if _cone == null:
		return
	var vol := bool(RenderRules.flags(str(Prefs.get_value("quality"))).get("volumetric_fog", false))
	(_cone.material_override as ShaderMaterial).set_shader_parameter("strength", 0.025 if vol else 0.05)
