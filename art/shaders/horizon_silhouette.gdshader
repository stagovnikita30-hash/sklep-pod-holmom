// Дальний план верхнего мира (src/worldgen/horizon_layers.gd): силуэт гор без деталей, цвет растворяется в дымке —
// чем дальше кольцо, тем больше доля цвета дымки (воздушная перспектива). Низ силуэта гуще в дымке, чем вершины.
// Свой шейдер; наблюдение о «нарисованном заднике» — WORLD_GEN_PLAN.md §1.
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;

uniform vec3 base_color : source_color = vec3(0.3, 0.36, 0.42);
uniform vec3 haze_color : source_color = vec3(0.74, 0.8, 0.86);
uniform vec3 snow_color : source_color = vec3(0.93, 0.95, 0.98);
uniform float haze = 0.5;        // доля дымки на вершинах
uniform float snow = 0.0;        // снег на высоких вершинах (0 — нет)
uniform float light = 1.0;       // яркость по времени суток

varying float vh;                // 0 — низ кольца, 1 — самая высокая вершина
varying float vs;                // где на этой вершине может лежать снег

void vertex() {
	vh = COLOR.r;
	vs = COLOR.g;
}

void fragment() {
	vec3 c = base_color;
	float sn = snow * vs * smoothstep(0.62, 0.8, vh);
	c = mix(c, snow_color, sn);
	float k = haze + (1.0 - haze) * (1.0 - smoothstep(0.05, 0.75, vh)) * 0.7;
	c = mix(c, haze_color, clamp(k, 0.0, 1.0));
	ALBEDO = c * light;
}
