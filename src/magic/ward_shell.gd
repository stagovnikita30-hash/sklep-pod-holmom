class_name WardShell
extends RefCounted
## Прозрачная светящаяся сфера вокруг героя, пока действует оберег.


static func make() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "WardShell"
	var sm := SphereMesh.new()
	sm.radius = 1.15
	sm.height = 2.3
	mi.mesh = sm
	mi.position = Vector3(0, 0.95, 0)
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled;
uniform vec4 col : source_color = vec4(0.45, 0.75, 1.0, 1.0);
void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.6);
	float bands = 0.75 + 0.25 * sin((VERTEX.y * 9.0) + TIME * 3.0);
	ALBEDO = col.rgb;
	ALPHA = clamp(f * bands + 0.05, 0.0, 1.0) * 0.7;
}
"""
	mat.shader = sh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	return mi
