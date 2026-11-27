// Контурный свет персонажей: тонкая светлая кромка по силуэту (как в современных стилизованных играх) —
// второй проход поверх обычного материала (next_pass), складывается со светом сцены. Вспышки удара (material_overlay) не трогает.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;

uniform vec4 rim_color : source_color = vec4(1.0, 0.9, 0.78, 1.0);
uniform float strength = 0.2;
uniform float power = 3.2;

void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), power);
	ALBEDO = rim_color.rgb * f * strength;
}
