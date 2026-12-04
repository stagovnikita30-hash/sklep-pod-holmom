// Трава, высокая трава, камыш, цветы и папоротник верхнего мира (FOLIAGE_AND_AMBIENCE.md §2, §4).
// Сетки — FoliageMeshes (UV.y — доля высоты травинки, UV2 — случайное и метка), экземпляры — FoliageField.scatter_chunk
// (COLOR — цвет земли у корня или лепестков; INSTANCE_CUSTOM: x сухость, y сочность, z случайное, w порядок 0..1).
//
// Вершины: ветер и приминание гнут травинку вокруг корня пучка (угол растёт к кончику как доля^1,5); вдали пучки
// по одному уходят в землю (сначала те, у кого порядок больше mid_keep, затем все к mid_dist); у объектива камеры
// пучки сжимаются, чтобы высокая трава не закрывала кадр.
// Цвет: тёмный у земли → основной → сочный кончик (сухие пятна желтее, у воды сочнее), просвет на солнце сзади,
// светлый отлив кончиков в порыве, примятая трава чуть светлее (виден след).
shader_type spatial;
render_mode cull_disabled, diffuse_burley, world_vertex_coords;

#include "res://art/shaders/foliage_common.gdshaderinc"

uniform vec3 color_root : source_color = vec3(0.10, 0.17, 0.06);
uniform vec3 color_base : source_color = vec3(0.24, 0.40, 0.11);
uniform vec3 color_tip : source_color = vec3(0.56, 0.74, 0.24);
uniform vec3 color_tip_dry : source_color = vec3(0.80, 0.72, 0.36);
uniform vec3 color_tip_lush : source_color = vec3(0.40, 0.70, 0.22);
uniform vec3 head_color : source_color = vec3(0.70, 0.62, 0.38);
uniform float stiffness = 1.0;
uniform float petal_mode = 0.0;
uniform float translucency = 0.7;
uniform vec3 translucency_tint : source_color = vec3(0.62, 0.72, 0.20);
uniform float max_bend = 1.29;
uniform float near_dist = 26.0;
uniform float mid_dist = 62.0;
uniform float fade_band = 12.0;
uniform float mid_keep = 0.42;
uniform float cam_fade_near = 0.7;
uniform float cam_fade_far = 2.4;

varying float v_h;
varying vec3 v_root;
varying float v_dry;
varying float v_lush;
varying float v_rnd;
varying float v_flag;
varying float v_blade;
varying float v_gust;
varying float v_tr;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float hf = UV.y;
	v_h = hf;
	v_flag = UV2.y;
	v_blade = UV2.x;
	v_root = fol_to_linear(COLOR.rgb);
	v_dry = INSTANCE_CUSTOM.x;
	v_lush = INSTANCE_CUSTOM.y;
	v_rnd = INSTANCE_CUSTOM.z;
	float order = INSTANCE_CUSTOM.w;
	vec3 local = VERTEX - root;
	vec3 nrm = NORMAL;

	// дальность: прореживание к средней зоне и уход в землю к краю (у каждого пучка свой порог — без резкой границы)
	float dc = distance(root.xz, CAMERA_POSITION_WORLD.xz);
	float keep = 1.0;
	if (order > mid_keep) {
		keep = 1.0 - smoothstep(near_dist - fade_band * 0.6, near_dist, dc + v_rnd * fade_band * 0.4);
	}
	float inst_end = mid_dist - fade_band * v_rnd;
	keep *= 1.0 - smoothstep(inst_end - fade_band * 0.5, inst_end, dc);
	// у объектива камеры (приём «ближнего затухания» разбрасывателя Mini Ninjas)
	float d3 = distance(root + vec3(0.0, length(local) * 0.5, 0.0), CAMERA_POSITION_WORLD);
	keep *= mix(0.12, 1.0, smoothstep(cam_fade_near, cam_fade_far, d3));
	local *= keep;

	// ветер + приминание → один наклон
	float g = fol_gust(root.xz, TIME);
	v_gust = g;
	vec2 wd = normalize(wind_dir + vec2(1e-5));
	float ph = dot(root.xz, wd) * 0.35 + v_rnd * 2.1;
	vec2 bw = fol_wind_bend(root.xz, ph, g, TIME, stiffness);
	vec3 tr = fol_trample(root.xz);
	float ts = min(tr.z, 1.0);
	v_tr = ts;
	vec2 B = bw * (1.0 - ts * 0.85) + tr.xy * ts * max_bend / max(stiffness * 0.8, 0.5);
	float ang = length(B);
	vec2 bd = ang > 1e-4 ? B / ang : wd;
	ang = min(ang, 1.4);
	float fl = flutter * wind_strength * 0.3 * sin(TIME * 8.5 * wind_speed + v_blade * 31.0 + v_rnd * 7.0) * (1.0 - ts);
	float a = ang * pow(hf, 1.5) + fl * hf;
	local = fol_bend(local, bd, a);
	nrm = fol_bend(nrm, bd, a * 0.7);
	local.y *= 1.0 - 0.18 * ts;
	VERTEX = root + local;
	NORMAL = nrm;
}

void fragment() {
	float h = v_h;
	vec3 root_c = mix(v_root, color_root, petal_mode);
	vec3 tip = mix(color_tip, color_tip_dry, v_dry);
	tip = mix(tip, color_tip_lush, v_lush * 0.5);
	tip *= 0.82 + 0.34 * v_blade;
	vec3 base = color_base * (0.88 + 0.24 * v_rnd);
	vec3 c = mix(root_c, base, smoothstep(0.0, 0.35, h));
	c = mix(c, tip, smoothstep(0.3, 1.0, h));
	float is_head = step(0.75, v_flag);
	float is_center = step(0.25, v_flag) * (1.0 - is_head);
	c = mix(c, mix(head_color, tip, 0.3) * (0.8 + 0.4 * v_blade), is_head * (1.0 - petal_mode));
	c = mix(c, v_root * (0.9 + 0.2 * v_blade), is_head * petal_mode);
	c = mix(c, vec3(0.95, 0.72, 0.12), is_center * petal_mode);
	c += vec3(0.05, 0.06, 0.025) * v_gust * h * wind_strength;          // отлив кончиков в порыве
	c = mix(c, c * vec3(1.08, 1.06, 0.86), v_tr * 0.45);                // примятая — светлее (виден след)
	ALBEDO = c;
	ROUGHNESS = 0.8;
	SPECULAR = 0.22;
	BACKLIGHT = translucency_tint * translucency * smoothstep(0.1, 1.0, h) * (1.0 - is_head * 0.5);
	AO = mix(0.45, 1.0, smoothstep(0.0, 0.6, h));
	AO_LIGHT_AFFECT = 0.5;
	vec3 n = FRONT_FACING ? NORMAL : -NORMAL;
	NORMAL = normalize(mix(n, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, 0.45));
}
