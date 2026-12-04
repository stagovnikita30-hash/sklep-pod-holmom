// Камень пещер, кладки и склепа на фото-текстурах CC0 (Poly Haven, docs/THIRD_PARTY.md) — DUNGEONS_AND_PUZZLES.md §3.3.
// Трёхплоскостная проекция по миру (швов тайлов нет): две породы A и B смешаны по крупному шуму (пятна другой породы,
// чтобы стена не повторялась), снизу — пол (земля с камешками) по маске «пол», у пола — сырость (темнее и глаже,
// факелы дают живые блики), мох пятнами на уступах и у сырого низа, под капелью — мокрые лужицы с сильным бликом.
// Нормали — «белое смешение» трёх проекций (Ben Golus, общеизвестный приём). Маска пола: у сетки пещеры — цвет вершин
// (CaveMesher: r — затенение щелей, g — пол, b — пятна тона), у стен склепа — высота над floor_y.
// Нет файлов текстур — уровень берёт старый процедурный камень (cave_rock.gdshader), см. CaveLook.
shader_type spatial;
render_mode diffuse_burley;

uniform sampler2D alb_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_a : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_a : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D alb_b : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D alb_f : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_f : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_f : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_fbm : filter_linear_mipmap, repeat_enable;

uniform float size_a = 3.0;            // метров на повтор породы A
uniform float size_b = 4.5;            // породы B
uniform float size_f = 2.5;            // пола
uniform vec3 tint_a : source_color = vec3(0.78, 0.80, 0.86);
uniform vec3 tint_b : source_color = vec3(0.70, 0.72, 0.78);
uniform vec3 tint_f : source_color = vec3(0.78, 0.74, 0.68);
uniform float gain_a = 1.0;            // яркость породы A (фото-текстуры темнее и рыжее нужного; средние — DUNGEONS_AND_PUZZLES.md §3.3)
uniform float gain_b = 1.0;
uniform float gain_f = 1.0;
uniform float desat_a = 0.0;           // обесцветить породы A и B к серому (0..1): рыжий песчаник → холодный камень
uniform float desat_f = 0.0;           // пол
uniform float mix_b = 0.45;            // доля породы B (0 — без неё, текстура B не читается)
uniform float macro = 0.22;            // крупные пятна тона (светлее/темнее)
uniform float normal_k = 1.0;          // сила рельефа
uniform bool use_floor = true;         // есть пол в этом материале
uniform bool vertex_floor = true;      // маска пола из цвета вершин (сетка пещеры); иначе — высота над floor_y
uniform bool vertex_tint = false;      // тёсаный камень StoneKit: цвет блоков из вершин
uniform float floor_y = 0.0;
uniform float wet_band = 0.8;          // высота сырой полосы над полом (м)
uniform float wet_amount = 0.6;
uniform vec3 moss : source_color = vec3(0.16, 0.22, 0.10);
uniform float moss_amount = 0.35;
uniform float ao_strength = 0.7;       // затенение щелей из вершин
uniform vec4 drips[12];                // капель: xyz — точка лужицы, w — радиус (0 — нет)
uniform int drip_count = 0;

varying vec3 w_pos;
varying vec3 w_nrm;

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 grey(vec3 c, float k) {
	return mix(c, vec3(dot(c, vec3(0.2126, 0.7152, 0.0722))), k);
}

vec3 tri_w(vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	return w / max(w.x + w.y + w.z, 1e-4);
}

vec3 unpack_n(vec4 t) {
	vec2 xy = t.xy * 2.0 - 1.0;
	return vec3(xy, sqrt(max(0.0, 1.0 - dot(xy, xy))));
}

// Цвет по трём проекциям; слабые проекции пропускаются (меньше выборок на стенах и полу).
vec3 tri_col(sampler2D t, vec3 p, vec3 w) {
	vec3 c = vec3(0.0);
	if (w.x > 0.02) c += texture(t, p.zy).rgb * w.x;
	if (w.y > 0.02) c += texture(t, p.xz).rgb * w.y;
	if (w.z > 0.02) c += texture(t, p.xy).rgb * w.z;
	return c / max(dot(w, vec3(float(w.x > 0.02), float(w.y > 0.02), float(w.z > 0.02))), 1e-4);
}

// Нормаль в мире по трём проекциям («белое смешение»).
vec3 tri_nrm(sampler2D t, vec3 p, vec3 w, vec3 n, float k) {
	vec3 s = sign(n + vec3(1e-5));
	vec3 acc = vec3(0.0);
	if (w.x > 0.02) {
		vec3 tn = unpack_n(texture(t, p.zy));
		tn.xy *= k;
		tn.x *= s.x;
		tn = vec3(tn.xy + n.zy, abs(tn.z) * n.x);
		acc += tn.zyx * w.x;
	}
	if (w.y > 0.02) {
		vec3 tn = unpack_n(texture(t, p.xz));
		tn.xy *= k;
		tn.x *= s.y;
		tn = vec3(tn.xy + n.xz, abs(tn.z) * n.y);
		acc += tn.xzy * w.y;
	}
	if (w.z > 0.02) {
		vec3 tn = unpack_n(texture(t, p.xy));
		tn.xy *= k;
		tn.x *= -s.z;
		tn = vec3(tn.xy + n.xy, abs(tn.z) * n.z);
		acc += tn.xyz * w.z;
	}
	return normalize(acc + n * 1e-3);
}

void fragment() {
	vec3 n = normalize(w_nrm);
	vec3 w = tri_w(n);
	vec3 pa = w_pos / size_a;
	// крупный шум: пятна породы B, тон, мох, сырость
	float big = texture(tex_fbm, w_pos.xz * 0.045 + w_pos.y * 0.03).r;
	float mid = texture(tex_fbm, w_pos.zy * 0.11 + w_pos.xz * 0.07 + vec2(0.37, 0.11)).r;
	vec3 col = grey(tri_col(alb_a, pa, w), desat_a) * tint_a * gain_a;
	vec3 arm = tri_col(arm_a, pa, w);
	vec3 nw = tri_nrm(nrm_a, pa, w, n, normal_k);
	if (mix_b > 0.001) {
		float kb = smoothstep(0.5 - mix_b * 0.35, 0.62, mid) * mix_b * 1.6;
		kb = clamp(kb, 0.0, 1.0);
		if (kb > 0.01) {
			vec3 cb = grey(tri_col(alb_b, w_pos / size_b, w), desat_a) * tint_b * gain_b;
			col = mix(col, cb, kb);
		}
	}
	if (vertex_tint) {
		col *= pow(COLOR.rgb, vec3(2.2)) * 3.4;
	}
	col *= mix(1.0 - macro, 1.0 + macro, big);
	// пол: маска по вершинам или по высоте
	float fl = 0.0;
	float above = 9.0;
	if (use_floor) {
		if (vertex_floor) {
			fl = smoothstep(0.25, 0.85, COLOR.g);
			above = COLOR.a * 4.0;
		} else {
			above = w_pos.y - floor_y;
			fl = smoothstep(0.55, 0.85, n.y) * (1.0 - smoothstep(0.05, 0.4, above));
		}
	}
	if (fl > 0.01) {
		vec2 pf = w_pos.xz / size_f;
		vec3 cf = grey(texture(alb_f, pf).rgb, desat_f) * tint_f * gain_f * mix(0.85, 1.12, mid);
		vec3 af = texture(arm_f, pf).rgb;
		vec3 tn = unpack_n(texture(nrm_f, pf));
		vec3 nf = normalize(vec3(tn.x, tn.z, -tn.y) * vec3(normal_k, 1.0, normal_k) + n * 0.6);
		col = mix(col, cf, fl);
		arm = mix(arm, af, fl);
		nw = normalize(mix(nw, nf, fl));
	}
	// сырость: полоса над полом, рваная по шуму, плюс «потёки» на вертикали
	float wet = 0.0;
	if (use_floor) {
		float band = 1.0 - smoothstep(wet_band * (0.45 + big * 0.8), wet_band * (1.0 + big), max(above, 0.0));
		// пятнами: сырые низины и потёки, а не весь пол сразу
		wet = band * wet_amount * smoothstep(0.42, 0.72, mid * 0.75 + big * 0.45);
	}
	// мох: на горизонтальных уступах и у сырого низа
	float up = smoothstep(0.35, 0.9, n.y);
	float mossy = smoothstep(0.52, 0.78, big * 0.6 + mid * 0.6 + wet * 0.3) * moss_amount * max(up * (1.0 - fl * 0.6), wet * 0.8);
	col = mix(col, moss * mix(0.7, 1.25, arm.r) * mix(0.8, 1.2, mid), clamp(mossy, 0.0, 0.85));
	// капель: мокрые лужицы с бликом
	float puddle = 0.0;
	for (int i = 0; i < drip_count; i++) {
		vec4 d = drips[i];
		float dd = length((w_pos - d.xyz) * vec3(1.0, 2.5, 1.0));
		puddle = max(puddle, 1.0 - smoothstep(d.w * (0.55 + mid * 0.4), d.w * 1.05, dd));
	}
	wet = max(wet, puddle);
	col *= 1.0 - wet * 0.32;
	float ao = mix(1.0, COLOR.r, vertex_floor && !vertex_tint ? ao_strength : 0.0) * mix(1.0, arm.r, 0.85);
	ALBEDO = col;
	AO = ao;
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = mix(clamp(arm.g, 0.35, 1.0), 0.12, wet * 0.85);
	METALLIC = 0.0;
	SPECULAR = mix(0.4, 0.75, wet);
	nw = normalize(mix(nw, n, puddle * 0.85));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
}
