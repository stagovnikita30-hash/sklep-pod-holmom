// Деревья и кусты верхнего мира (NatureKit): цвет из вершин, альфа вершин — затенение глубины кроны (1 — снаружи).
// Ветер (FOLIAGE_AND_AMBIENCE.md §5): изгиб растёт с высотой как доля^1,5 (как у деревьев Ghost of a Tale),
// порыв — тот же бегущий фронт, что у травы, поэтому волна идёт по лугу и по лесу вместе. Листва слегка «шуршит»
// (маленькое гладкое смещение вдоль нормали). Каждое дерево — свой оттенок (тёплый сдвиг до tree_hue_var).
// Кусты (is_bush = 1) ещё и приминаются героем и лошадью — по той же карте следов, что и трава.
shader_type spatial;
render_mode diffuse_burley, cull_disabled;

#include "res://art/shaders/foliage_common.gdshaderinc"

uniform float tree_wind = 1.0;
uniform float sway_height = 9.0;
uniform float tree_hue_var = 0.1;
uniform float crown_occlusion = 0.55;
uniform float is_bush = 0.0;
uniform float bush_bend = 0.45;
uniform vec3 backlight_tint : source_color = vec3(0.20, 0.27, 0.08);

varying float v_leafy;
varying float v_hue;
varying float v_ao;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float sc2 = max(dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz), 1e-4);
	float hk = clamp(VERTEX.y / sway_height, 0.0, 1.0);
	hk = pow(hk, 1.5);
	v_leafy = COLOR.g > COLOR.r ? 1.0 : 0.0;
	v_ao = COLOR.a;
	float hsh = fol_hash(root.xz);
	v_hue = hsh;
	float t = TIME;
	float g = fol_gust(root.xz, t);
	vec2 wd = normalize(wind_dir + vec2(1e-5));
	float ph = root.x * 0.37 + root.z * 0.23;
	float sway = sin(t * 0.9 * wind_speed + ph) * 0.6 + sin(t * 2.1 * wind_speed + ph * 1.7) * 0.25;
	vec2 bend = wd * (0.035 + 0.02 * sway + 0.06 * g * gust_strength) * wind_strength * tree_wind;
	bend += vec2(-wd.y, wd.x) * 0.012 * sin(t * 1.3 * wind_speed + ph * 2.0) * wind_strength * tree_wind;
	if (is_bush > 0.5) {
		vec3 tr = fol_trample(root.xz);
		bend = bend * (1.0 - min(tr.z, 1.0) * 0.6) + tr.xy * min(tr.z, 1.0) * bush_bend;
	}
	// сдвиг в мире → в координаты модели (поворот и равный масштаб: обратная = транспонированная / масштаб²)
	vec3 wdisp = vec3(bend.x, 0.0, bend.y) * VERTEX.y * sqrt(sc2) * hk;
	vec3 ldisp = (transpose(mat3(MODEL_MATRIX)) * wdisp) / sc2;
	VERTEX += ldisp;
	VERTEX.y -= length(ldisp) * 0.25 * hk;
	if (v_leafy > 0.5) {
		float r = sin(t * 5.3 * wind_speed + dot(VERTEX, vec3(3.1, 1.7, 2.3)) + hsh * 6.0);
		VERTEX += NORMAL * r * 0.035 * wind_strength * tree_wind * (0.4 + hk);
	}
}

void fragment() {
	vec3 c = fol_to_linear(COLOR.rgb);
	vec3 warm = c * vec3(1.10, 1.0, 0.78);
	c = mix(c, warm, v_leafy * v_hue * tree_hue_var * 4.0);
	c *= mix(1.0, v_ao, crown_occlusion * v_leafy);
	ALBEDO = c;
	ROUGHNESS = 0.86;
	SPECULAR = 0.2;
	BACKLIGHT = backlight_tint * v_leafy * mix(0.5, 1.0, v_ao);
	AO = mix(1.0, v_ao, 0.5 * v_leafy);
	AO_LIGHT_AFFECT = 0.4;
}
