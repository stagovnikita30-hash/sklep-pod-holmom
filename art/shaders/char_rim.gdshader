// Контурный свет персонажей: тонкая светлая кромка по силуэту (как в современных стилизованных играх) —
// второй проход поверх обычного материала (next_pass), складывается со светом сцены. Вспышки удара (material_overlay) не трогает.
// Кромка — от света (солнце, факелы) с учётом теней: в тени дома её нет, и тень честно ложится на персонажа
// (раньше кромка светилась сама по себе — в тени персонаж казался освещённым).
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_back, ambient_light_disabled;

uniform vec4 rim_color : source_color = vec4(1.0, 0.9, 0.78, 1.0);
uniform float strength = 0.2;
uniform float power = 3.2;

void fragment() {
	ALBEDO = vec3(0.0);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), power);
	float facing = clamp(dot(NORMAL, LIGHT) * 0.5 + 0.6, 0.0, 1.0);      // кромка со стороны света ярче
	SPECULAR_LIGHT += rim_color.rgb * LIGHT_COLOR * ATTENUATION * f * strength * facing * 1.6;
}
