// Земля мира: PBR-текстуры (Poly Haven, CC0) — трава на ровном, тропа и площадь по маскам (UV2: x — тропа, y — площадь),
// мшистый камень на склонах (проекция с трёх сторон). Две шкалы одной текстуры и пятна шума — против заметных повторов.
// Цвет вершин (регионы) слегка подкрашивает траву, чтобы поля не были одинаковыми.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D grass_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D path_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D path_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D path_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cobble_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cobble_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cobble_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro : filter_linear_mipmap, repeat_enable;     // крупный шум — пятна
uniform float grass_size = 3.2;
uniform float path_size = 3.0;
uniform float rock_size = 5.0;
uniform float cobble_size = 2.4;
uniform vec3 grass_tint : source_color = vec3(0.86, 0.95, 0.78);
uniform float tint_amount = 0.35;
uniform float recolor = 0.7;      // сколько цвета травы брать своего (0 — как на фото)
uniform float slope_lo = 0.80;     // normal.y ниже — начинается камень
uniform float slope_hi = 0.66;     // ниже — только камень
uniform float snow_line = 40.0;    // выше — снег на ровных уступах и вершинах (м)
uniform float snow_amount = 1.0;   // 0 — без снега (подземелье, арена)
uniform float wetness = 0.0;       // дождь: земля темнее и блестит

varying vec3 wpos;
varying vec3 wnrm;
varying vec2 masks;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	masks = UV2;
	// касательные для карт нормалей при проекции сверху (u — вдоль x, v — вдоль z). На отвесной скале, глядящей вдоль x,
	// (1,0,0) − N·Nx почти ноль → normalize давал NaN, и свечение раздувало такие точки в белые шары: там берём ось z.
	vec3 ref = abs(NORMAL.x) < 0.9 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 0.0, 1.0);
	vec3 t = normalize(ref - NORMAL * dot(NORMAL, ref));
	TANGENT = t;
	BINORMAL = normalize(cross(NORMAL, t));
}

vec2 rot(vec2 p, float a) {
	float c = cos(a), s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// одна текстура на двух шкалах с поворотом — повторы почти не видны
vec4 two_scale(sampler2D tex, vec2 uv, float k) {
	vec4 a = texture(tex, uv);
	vec4 b = texture(tex, rot(uv, 1.1) * 0.37 + vec2(0.31, 0.17));
	return mix(a, b, k);
}

void fragment() {
	float m = texture(macro, wpos.xz * 0.012).r;
	float k = smoothstep(0.35, 0.65, texture(macro, wpos.xz * 0.031 + vec2(0.4)).r) * 0.5;
	vec2 g_uv = wpos.xz / grass_size;
	vec3 g_a = two_scale(grass_alb, g_uv, k).rgb;
	vec3 g_n = two_scale(grass_nrm, g_uv, k).rgb;
	vec3 g_r = two_scale(grass_arm, g_uv, k).rgb;
	// подкраска по региону (цвет вершин в sRGB) и пятна
	// clamp: при сглаживании (MSAA) у тонких треугольников скал цвет вершин берётся за краем треугольника и бывает < 0,
	// pow от отрицательного — NaN, и свечение раздувало такую точку в белый шар (капитан видел «яйцо» у ограды)
	vec3 region = pow(clamp(COLOR.rgb, vec3(0.0), vec3(1.0)), vec3(2.2));
	float lum = max(0.001, dot(region, vec3(0.3, 0.59, 0.11)));
	// перекраска: яркость (рельеф) от фото, цвет — свой (регион + grass_tint), чтобы трава была сочной, а не соломенной
	float gl = dot(g_a, vec3(0.3, 0.59, 0.11));
	vec3 own = (region / lum) * grass_tint * gl * 1.1;
	g_a = mix(g_a, own, recolor) * (0.85 + 0.3 * m);
	g_a *= mix(vec3(1.0), (region / lum), tint_amount * 0.3);

	vec2 p_uv = wpos.xz / path_size;
	vec3 p_a = texture(path_alb, p_uv).rgb;
	vec3 p_n = texture(path_nrm, p_uv).rgb;
	vec3 p_r = texture(path_arm, p_uv).rgb;

	vec2 c_uv = wpos.xz / cobble_size;
	vec3 c_a = texture(cobble_alb, c_uv).rgb;
	vec3 c_n = texture(cobble_nrm, c_uv).rgb;
	vec3 c_r = texture(cobble_arm, c_uv).rgb;

	// нормаль заново к длине 1: на острых гребнях скал соседние нормали смотрят в разные стороны, между ними
	// интерполяция даёт почти ноль — без этого 0/0 в весах проекции давало NaN, и свечение раздувало точку в белый шар
	float nl = length(wnrm);
	vec3 nw = nl > 1e-4 ? wnrm / nl : vec3(0.0, 1.0, 0.0);
	// камень: проекция с трёх сторон по нормали
	vec3 bw = pow(abs(nw), vec3(4.0));
	bw /= max(bw.x + bw.y + bw.z, 1e-5);
	vec3 r_a = texture(rock_alb, wpos.zy / rock_size).rgb * bw.x + texture(rock_alb, wpos.xz / rock_size).rgb * bw.y + texture(rock_alb, wpos.xy / rock_size).rgb * bw.z;
	vec3 r_r = texture(rock_arm, wpos.zy / rock_size).rgb * bw.x + texture(rock_arm, wpos.xz / rock_size).rgb * bw.y + texture(rock_arm, wpos.xy / rock_size).rgb * bw.z;
	vec3 r_n = texture(rock_nrm, wpos.xz / rock_size).rgb;
	// вдали та же порода крупнее — повтор текстуры не виден
	float dist = length(wpos - CAMERA_POSITION_WORLD);
	float far_k = smoothstep(25.0, 110.0, dist);
	vec3 r_big = texture(rock_alb, wpos.zy / (rock_size * 5.0)).rgb * bw.x + texture(rock_alb, wpos.xz / (rock_size * 5.0)).rgb * bw.y
		+ texture(rock_alb, wpos.xy / (rock_size * 5.0)).rgb * bw.z;
	r_a = mix(r_a, r_big, far_k * 0.65);
	// скалы не одним цветом: тёплые и серые массивы, слои-пласты по высоте, мох — только на пологом, отвесное — голый камень
	float mk = texture(macro, wpos.xz * 0.0025 + vec2(0.31, 0.17)).r;
	float strata = sin(wpos.y * 0.85 + texture(macro, wpos.xz * 0.006).r * 7.0) * 0.5 + 0.5;
	vec3 grey = vec3(dot(r_a, vec3(0.3, 0.59, 0.11)));
	r_a = mix(r_a, grey * vec3(1.03, 0.98, 0.93), smoothstep(0.45, 0.1, nw.y) * 0.6);
	r_a *= mix(vec3(0.74, 0.74, 0.76), vec3(1.08, 0.93, 0.78), mk) * mix(0.8, 1.1, strata);

	// маски: тропа с рваным краем по шуму, площадь, склон
	float edge = (texture(macro, wpos.xz * 0.21).r - 0.5) * 0.5;
	float path = smoothstep(0.25, 0.75, masks.x + edge);
	float square = smoothstep(0.3, 0.7, masks.y + edge * 0.5);
	float rock = smoothstep(slope_lo, slope_hi, nw.y);

	vec3 alb = mix(g_a, p_a, path);
	vec3 nrm = mix(g_n, p_n, path);
	vec3 arm = mix(g_r, p_r, path);
	alb = mix(alb, c_a, square);
	nrm = mix(nrm, c_n, square);
	arm = mix(arm, c_r, square);
	alb = mix(alb, r_a, rock);
	nrm = mix(nrm, r_n, rock);
	arm = mix(arm, r_r, rock);
	// снег на вершинах: выше линии снега, только где не отвесно; край неровный
	float sh = wpos.y + (texture(macro, wpos.xz * 0.02).r - 0.5) * 12.0;
	float snow = smoothstep(snow_line, snow_line + 7.0, sh) * smoothstep(0.5, 0.78, nw.y) * snow_amount;
	alb = mix(alb, vec3(0.9, 0.92, 0.96), snow);
	arm = mix(arm, vec3(1.0, 0.55, 0.0), snow);

	float wet_k = wetness * (1.0 - snow) * (0.6 + 0.4 * path);
	alb *= mix(1.0, 0.62, wet_k);
	ALBEDO = alb;
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = 1.0;
	AO = arm.r;
	AO_LIGHT_AFFECT = 0.4;
	// камень матовый: на рваных скалах блики солнца с неба HDR мерцали белыми искрами
	ROUGHNESS = clamp(mix(arm.g, max(arm.g, 0.8), rock), 0.4, 1.0) * mix(1.0, 0.45, wet_k);
	METALLIC = 0.0;
	SPECULAR = mix(0.35, 0.1, rock);
}
