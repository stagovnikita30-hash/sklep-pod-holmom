// Свечение облика для тел персонажей капитана (этап 9): кайма своего цвета и слабое свечение поверх обычного материала —
// второй проход (next_pass), текстуры и карты нормалей модели не трогает (прежняя перекраска заменяла материал целиком).
// Значения — из looks.json → recolor: rim, rim_color, emission, emission_energy.
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_back, unshaded;

uniform vec4 rim_color : source_color = vec4(0.6, 0.8, 1.0, 1.0);
uniform float rim = 0.0;
uniform float power = 3.2;
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;

void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), power);
	ALBEDO = rim_color.rgb * f * rim * 0.6 + emission.rgb * emission_energy;
}
