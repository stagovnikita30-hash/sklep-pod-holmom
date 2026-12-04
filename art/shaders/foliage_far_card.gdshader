// Дальние пятна травы (FOLIAGE_AND_AMBIENCE.md §2, приём 7 — «рассыпанные карточки» Mini Ninjas ScatterBillboard,
// написано с нуля): одна карточка = 2 треугольника, повернута к камере вокруг вертикали; верх — зубчатый силуэт
// травинок (вырезается в фрагменте по шуму), цвет — от корня к кончику как у ближней травы. Карточки появляются там,
// где ближняя трава уходит в землю (mid_dist), и гаснут к far_dist — луга с горы читаются фактурой, а не гладкой краской.
// Исчезновение — дизеринг (без сортировки прозрачного). Ветер — общий порыв foliage_common, качается только верх.
shader_type spatial;
// Экземпляр MultiMesh — чистый сдвиг (единичный базис), размер карточки — в INSTANCE_CUSTOM: x — высота, y — ширина,
// z — зерно. Вершина считается в мире и возвращается в оси экземпляра вычитанием корня.
render_mode cull_disabled, diffuse_burley;

#include "res://art/shaders/foliage_common.gdshaderinc"

uniform vec3 color_root : source_color = vec3(0.10, 0.17, 0.06);
uniform vec3 color_tip : source_color = vec3(0.56, 0.74, 0.24);
uniform float fade_in_start = 50.0;
uniform float fade_in_end = 62.0;
uniform float fade_out_start = 120.0;
uniform float fade_out_end = 150.0;
uniform float blades = 9.0;

varying float v_fade;
varying float v_seed;
varying vec3 v_tint;

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 to_cam = CAMERA_POSITION_WORLD - root;
	vec2 fw = normalize(to_cam.xz + vec2(1e-4));
	vec3 right = vec3(-fw.y, 0.0, fw.x);
	float h = INSTANCE_CUSTOM.x;
	float w = INSTANCE_CUSTOM.y;
	vec3 p = root + right * VERTEX.x * w + vec3(0.0, VERTEX.y * h, 0.0);
	float g = fol_gust(root.xz, TIME);
	vec2 bend = fol_wind_bend(root.xz, INSTANCE_CUSTOM.z * 6.283, g, TIME, 1.3);
	p.xz += bend * VERTEX.y * h * 0.6;
	VERTEX = p - root;                                   // базис экземпляра единичный — обратно в его оси
	NORMAL = normalize(vec3(fw.x, 1.6, fw.y));
	float d = length(to_cam.xz);
	v_fade = smoothstep(fade_in_start, fade_in_end, d) * (1.0 - smoothstep(fade_out_start, fade_out_end, d));
	v_seed = INSTANCE_CUSTOM.z;
	v_tint = COLOR.rgb;
}

void fragment() {
	// силуэт: несколько травинок разной высоты по ширине карточки
	float x = UV.x * blades;
	float id = floor(x);
	float fx = fract(x) - 0.5;
	float hgt = 0.55 + 0.45 * fol_hash(vec2(id, v_seed * 17.0));
	float lean = (fol_hash(vec2(id + 3.1, v_seed)) - 0.5) * 0.5;
	float yy = 1.0 - UV.y;                               // 0 — земля, 1 — верх карточки
	float half_w = 0.5 * (1.0 - yy / hgt) + 0.04;
	float inside = step(abs(fx - lean * yy), half_w) * step(yy, hgt);
	inside = max(inside, step(yy, 0.28));               // низ — сплошная «щётка»
	// дизеринг исчезновения по расстоянию
	float dither = fol_hash(floor(FRAGCOORD.xy));
	if (inside < 0.5 || dither > v_fade) {
		discard;
	}
	vec3 root_c = fol_to_linear(color_root);
	vec3 tip_c = fol_to_linear(color_tip) * v_tint * 1.6;
	ALBEDO = mix(root_c, tip_c, smoothstep(0.0, 0.9, yy));
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	BACKLIGHT = vec3(0.25, 0.3, 0.08);
}
