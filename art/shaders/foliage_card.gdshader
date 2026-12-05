// Трава из спрайтов капитана (этап 9, FOLIAGE_AND_AMBIENCE.md §17): пучок — скрещённые карточки FoliageMeshes.card_clump
// с текстурой foliage_<вид>.png. Вершины — как у foliage_grass.gdshader (ветер, приминание, прореживание вдали, сжатие
// у объектива); цвет — из спрайта с оттенком пучка. Прозрачность — отсечение по alpha_cut (не смешивание: без
// сортировки и мерцания), альфа поднимается на дальних мипмапах, цвет краёв спрайта растянут заранее
// (tools/blender/prep_foliage_sprites.py) — без тёмных ореолов.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, world_vertex_coords;

uniform sampler2D sprite_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float alpha_cut = 0.5;
uniform float mip_alpha_boost = 0.3;
uniform float root_shade = 0.55;
uniform float tint_amount = 0.35;
uniform float palette_mix = 0.6;
uniform float sprite_lum = 0.22;
uniform float pale_dim = 0.75;
uniform float backlight_mul = 0.6;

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
	vec4 tx = texture(sprite_tex, vec2(UV.x, 1.0 - h));
	// мипмапы усредняют альфу тонких листьев — вдали пучок «тает»; поднимаем альфу с уровнем мипмапа
	vec2 tsz = vec2(textureSize(sprite_tex, 0));
	vec2 dx = dFdx(UV * tsz);
	vec2 dy = dFdy(UV * tsz);
	float mip = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy))));
	ALPHA = clamp(tx.a * (1.0 + mip * mip_alpha_boost), 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	// цвет — из спрайта; оттенок пучка: сухость → желтее, у воды сочнее, у корня темнее (переход к земле)
	vec3 tint = mix(vec3(1.0), color_tip_dry / max(color_tip, vec3(0.05)), v_dry * tint_amount);
	tint = mix(tint, color_tip_lush / max(color_tip, vec3(0.05)), v_lush * 0.5 * tint_amount);
	tint *= 0.9 + 0.2 * v_rnd;
	vec3 c = tx.rgb * tint;
	// зелень спрайта — к палитре луга (иначе светлый спрайт бледнее земли); рисунок листа — по яркости спрайта.
	// Не зелёное (метёлки, рогоз, лепестки, светлые кончики) остаётся своего цвета.
	float lum = dot(tx.rgb, vec3(0.2126, 0.7152, 0.0722));
	float green = clamp((tx.g - max(tx.r, tx.b)) * 10.0, 0.0, 1.0);
	vec3 pal = mix(color_base, color_tip, smoothstep(0.15, 1.0, h));
	pal = mix(pal, color_tip_dry, v_dry * smoothstep(0.4, 1.0, h) * 0.7);
	pal = mix(pal, color_tip_lush, v_lush * 0.4);
	pal *= clamp(lum / sprite_lum, 0.45, 1.7) * (0.9 + 0.2 * v_rnd);
	c = mix(c, pal, palette_mix * green);
	c *= mix(1.0, pale_dim, 1.0 - green);                                // светлые кромки листьев на солнце — не белые
	c = mix(mix(v_root, c, 0.5) * root_shade, c, smoothstep(0.0, 0.3, h));
	c += vec3(0.05, 0.06, 0.025) * v_gust * h * wind_strength;          // отлив верхушек в порыве
	c = mix(c, c * vec3(1.08, 1.06, 0.86), v_tr * 0.45);                // примятая — светлее (виден след)
	ALBEDO = c;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	BACKLIGHT = translucency_tint * translucency * backlight_mul * smoothstep(0.1, 1.0, h);
	AO = mix(0.5, 1.0, smoothstep(0.0, 0.5, h));
	AO_LIGHT_AFFECT = 0.5;
	vec3 n = FRONT_FACING ? NORMAL : -NORMAL;
	NORMAL = normalize(mix(n, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, 0.55));
}
