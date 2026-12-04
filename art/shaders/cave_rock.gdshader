// Камень пещер и подземелий (DUNGEONS_AND_PUZZLES.md §3.3) — свой процедурный материал, без чужих текстур.
// Трёхплоскостная проекция двух своих шумовых карт (CaveLook: «трещины» — ячеистый шум F2−F1, «пятна» — фрактал):
// слоистые пласты породы по высоте, тёмные трещины и сколы с рельефом (нормаль из шума), холодный серо-синий камень
// с тёплыми охристыми прожилками, на полу — утоптанная земля и мелкий щебень, в низинах у пола — сырость (меньше
// шероховатость — факелы дают живые блики), мох пятнами на горизонтальных уступах. Цвет вершин от CaveMesher:
// r — затенение щелей, g — «пол», b — пятна тона.
shader_type spatial;
render_mode diffuse_burley;

uniform sampler2D tex_cells : filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_fbm : filter_linear_mipmap, repeat_enable;
uniform vec3 rock_a : source_color = vec3(0.36, 0.36, 0.38);
uniform vec3 rock_b : source_color = vec3(0.25, 0.25, 0.28);
uniform vec3 vein : source_color = vec3(0.46, 0.37, 0.27);
uniform vec3 floor_col : source_color = vec3(0.30, 0.27, 0.23);
uniform vec3 moss : source_color = vec3(0.20, 0.27, 0.13);
uniform float scale = 0.22;
uniform float strata = 1.35;          // пластов на метр высоты
uniform float crack_depth = 0.5;
uniform float bump = 0.55;
uniform float wet_band = 0.9;         // высота сырой полосы над полом (м, через цвет «пол» и шум)
uniform float moss_amount = 0.35;
uniform float ao_strength = 0.75;
uniform bool masonry = false;         // тёсаные блоки: цвет из вершин (MeshKit), без пола и затенения щелей

varying vec3 w_pos;
varying vec3 w_nrm;

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 tri_w(vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	return w / max(w.x + w.y + w.z, 1e-4);
}

float tri(sampler2D t, vec3 p, vec3 w) {
	return texture(t, p.zy).r * w.x + texture(t, p.xz).r * w.y + texture(t, p.xy).r * w.z;
}

void fragment() {
	vec3 w = tri_w(w_nrm);
	vec3 p = w_pos * scale;
	float cells = tri(tex_cells, p, w);
	float cells2 = tri(tex_cells, p * 2.7 + vec3(3.1), w);
	float fbm = tri(tex_fbm, p * 0.6, w);
	float fine = tri(tex_fbm, p * 3.2 + vec3(1.7), w);
	// пласты: синусоида по высоте, изогнутая шумом
	float s = sin((w_pos.y + fbm * 1.8) * strata * 6.2831);
	float layer = smoothstep(-0.2, 0.9, s);
	vec3 col = mix(rock_b, rock_a, layer * 0.45 + fine * 0.35 + 0.1);
	col = mix(col, vein, smoothstep(0.62, 0.9, fbm) * 0.55);
	col *= mix(0.86, 1.12, COLOR.b);
	// трещины: узкие тёмные линии F2−F1 близко к нулю
	float crack = 1.0 - smoothstep(0.02, 0.11, cells);
	float crack2 = 1.0 - smoothstep(0.02, 0.07, cells2);
	float cr = max(crack, crack2 * 0.6);
	col *= 1.0 - cr * crack_depth;
	// пол: земля и щебень, мох на уступах
	float fl = COLOR.g;
	vec3 ground = floor_col * mix(0.8, 1.15, fine) * (1.0 - crack2 * 0.35);
	col = mix(col, ground, smoothstep(0.25, 0.85, fl));
	float mossy = smoothstep(0.55, 0.85, fbm + fl * 0.35) * moss_amount * smoothstep(0.3, 0.9, fl + 0.3 * (1.0 - abs(w_nrm.y)));
	col = mix(col, moss * mix(0.7, 1.2, fine), clamp(mossy, 0.0, 1.0));
	// сырость у пола и в низинах: темнее и глаже
	float wet = clamp(fl * 0.7 + smoothstep(0.45, 0.8, fbm) * 0.5, 0.0, 1.0) * wet_band;
	wet = clamp(wet, 0.0, 1.0);
	col *= 1.0 - wet * 0.25;
	// затенение щелей из сетки
	float ao = mix(1.0, COLOR.r, ao_strength);
	if (masonry) {
		// тёсаный камень (StoneKit): цвет из вершин, поверх — зерно и мелкие сколы того же камня
		col = pow(COLOR.rgb, vec3(2.2)) * mix(0.78, 1.12, fine) * (1.0 - crack2 * 0.45) * mix(0.92, 1.06, fbm);
		wet = 0.15 * smoothstep(0.6, 0.9, fbm);
		ao = 1.0;
		cr = crack2 * 0.5;
	}
	ALBEDO = col;
	AO = ao;
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = mix(0.93, 0.42, wet) - cr * 0.05;
	SPECULAR = mix(0.3, 0.55, wet);
	// рельеф: наклон нормали по разнице шума (трещины вдавлены)
	// рельеф берём из крупных слоёв (пятна, трещины, пласты): мелкий шум через производные даёт «пиксельную» рябь
	float hgt = fbm * 0.5 + fine * 0.12 + (1.0 - cr) * 0.4 + layer * 0.2;
	vec3 dpx = dFdx(w_pos);
	vec3 dpy = dFdy(w_pos);
	float dhx = dFdx(hgt);
	float dhy = dFdy(hgt);
	vec3 r1 = cross(dpy, w_nrm);
	vec3 r2 = cross(w_nrm, dpx);
	float det = dot(dpx, r1);
	vec3 grad = (r1 * dhx + r2 * dhy) * sign(det);
	vec3 n = normalize(abs(det) * w_nrm - grad * bump);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
