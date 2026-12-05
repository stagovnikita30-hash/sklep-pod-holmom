// Живая вода (SHADERS_AND_POLISH.md §3): реки, озёра, пруд, подземные лужи. Пишется с нуля; приёмы, подсмотренные
// у Mini Ninjas (только идея, без кода и чисел): сумма направленных синусоид с нормалью «по формуле», две бегущие
// ряби разного масштаба, доля отражения по френелю с минимумом/максимумом/крутизной, искажение дна, которое гаснет
// у берега и не берёт то, что стоит перед водой, светлая полоса пены по линии берега.
// Что даёт кадр: волны (вершины + нормаль в каждом пикселе), рябь по течению, дно сквозь воду с поглощением по
// каналам (красное гаснет первым — бирюза у берега, синь в глубине), «сетка» солнечных бликов на дне (каустика),
// отражение неба и мира (отражения неба движка + отражения экрана SSR), свои блики солнца, луны, факелов
// (light(): узкий блик с потолком яркости — свечение не «мылит», мерцание по ряби), пена у берега, камней и опор
// мостов, мягкий край — вода не режет землю ступенькой.
// Числа — data/render.json → water (пресеты river, lake, pond, cave), материал — WaterLook.
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_always, specular_schlick_ggx;

uniform vec3 shallow : source_color = vec3(0.25, 0.65, 0.63);
uniform vec3 deep : source_color = vec3(0.06, 0.29, 0.36);
uniform float depth_fade = 1.2;            // м: с этой глубины цвет толщи — «глубокий»
uniform vec3 absorb = vec3(0.9, 0.35, 0.22); // поглощение дна на метр пути, по каналам
uniform float clarity : hint_range(0.0, 1.0) = 0.9;
uniform float rough : hint_range(0.0, 1.0) = 0.05;   // размытость отражения неба
uniform float wave = 0.04;                 // высота волн, м
uniform float wave_len = 6.0;              // длина главной волны, м
uniform float wind = 1.0;                  // SkyCycle: ветер и гроза — выше волны, быстрее рябь
uniform vec2 flow = vec2(0.0);             // снос ряби по течению, м/с
uniform float ripple = 0.5;
uniform float ripple_scale = 9.0;          // м на повтор ряби
uniform float refract = 0.03;
uniform float caustics = 0.5;
uniform float sun_k = 1.0;                 // яркость дня для каустики (ночью её нет)
uniform float foam_width = 0.3;
uniform float foam_amount = 0.7;
uniform vec3 foam_color : source_color = vec3(0.93, 0.96, 0.95);
uniform float glint = 1.0;
uniform float glint_sharp = 900.0;
uniform float glint_max = 6.0;
uniform vec3 fresnel = vec3(0.03, 0.75, 4.0); // доля отражения: в упор, по касательной, крутизна
uniform float edge = 0.06;                 // м: мягкий край у берега
uniform float quality : hint_range(0.0, 1.0) = 1.0;  // 0 — «Производительность»: без искажения дна, каустики и ряби пены
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D ripple_a : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D ripple_b : hint_normal, filter_linear_mipmap, repeat_enable;

varying vec3 wpos;
varying float v_spark;

// Одна направленная волна: высота и наклон (производные по x и z) в точке p.
void add_wave(vec2 p, vec2 dir, float len, float amp, float t, inout float h, inout vec2 g) {
	vec2 d = normalize(dir);
	float k = 6.2831853 / max(len, 0.05);
	float w = sqrt(9.8 * k) * 0.35;        // медленнее «настоящей» — вода спокойная, стилизованная
	float ph = k * dot(d, p) - w * t;
	h += amp * sin(ph);
	g += amp * k * cos(ph) * d;
}

// Сумма четырёх волн вокруг главного направления (ветер с запада); a — высота главной.
void waves(vec2 p, float t, float a, out float h, out vec2 g) {
	h = 0.0;
	g = vec2(0.0);
	add_wave(p, vec2(1.0, 0.28), wave_len, a, t, h, g);
	add_wave(p, vec2(0.62, -0.78), wave_len * 0.61, a * 0.52, t, h, g);
	add_wave(p, vec2(-0.3, 1.0), wave_len * 0.39, a * 0.3, t, h, g);
	add_wave(p, vec2(0.92, 0.58), wave_len * 0.23, a * 0.17, t, h, g);
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float a = wave * (0.6 + wind * 0.5);
	float h;
	vec2 g;
	waves(w.xz, TIME, a, h, g);
	VERTEX.y += h;
	wpos = w + vec3(0.0, h, 0.0);
}

// Точка за водой по глубине экрана (вид): что лежит под поверхностью в этом пикселе.
vec3 view_at(vec2 uv, mat4 inv_proj) {
	float z = texture(depth_tex, uv).r;
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, z, 1.0);
	return v.xyz / v.w;
}

void fragment() {
	vec2 p = wpos.xz;
	float spd = 0.6 + wind * 0.4;
	// нормаль: волны в каждом пикселе + две ряби (разный масштаб, разный снос)
	float a = wave * (0.6 + wind * 0.5);
	float h;
	vec2 g;
	waves(p, TIME, a, h, g);
	vec2 fl = flow * TIME;
	vec2 uv1 = (p - fl) / ripple_scale + TIME * vec2(0.013, 0.007) * spd;
	vec2 uv2 = (p * 1.37 - fl * 1.5) / ripple_scale + vec2(0.37, 0.11) + TIME * vec2(-0.011, 0.017) * spd;
	vec3 r1 = texture(ripple_a, uv1).xyz * 2.0 - 1.0;
	vec3 r2 = texture(ripple_b, uv2).xyz * 2.0 - 1.0;
	vec2 rip = (r1.xy + r2.xy) * 0.5 * ripple * (0.7 + 0.3 * wind);
	vec3 n = normalize(vec3(-g.x - rip.x, 1.0, -g.y - rip.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	// что под водой: глубина по вертикали (берег, пена) и путь луча в воде (поглощение)
	vec3 vb = view_at(SCREEN_UV, INV_PROJECTION_MATRIX);
	vec3 wb = (INV_VIEW_MATRIX * vec4(vb, 1.0)).xyz;
	float d_vert = max(wpos.y - wb.y, 0.0);
	float d_path = max(length(vb) - length(VERTEX), 0.0);
	// искажение дна: слабеет к берегу; не берём то, что стоит перед водой (герой, опора, камень)
	vec2 off = n.xz * refract * clamp(d_vert * 2.0, 0.0, 1.0) * quality;
	vec3 vb2 = view_at(SCREEN_UV + off, INV_PROJECTION_MATRIX);
	if (vb2.z > VERTEX.z) {
		off = vec2(0.0);
	} else {
		wb = (INV_VIEW_MATRIX * vec4(vb2, 1.0)).xyz;
	}
	vec3 bottom = texture(screen_tex, SCREEN_UV + off).rgb;
	// каустика: «сетка» света на дне на мелком месте, днём
	if (quality > 0.5 && caustics > 0.0) {
		vec2 cp = wb.xz / (ripple_scale * 0.45);
		vec2 c1 = texture(ripple_a, cp + TIME * vec2(0.021, 0.013)).xy;
		vec2 c2 = texture(ripple_b, cp * 1.31 - TIME * vec2(0.017, 0.019)).xy;
		float c = pow(clamp(1.0 - length(c1 - c2) * 2.2, 0.0, 1.0), 3.0);
		float cfade = smoothstep(0.03, 0.3, d_vert) * (1.0 - smoothstep(1.0, 3.0, d_vert));
		bottom *= 1.0 + c * caustics * cfade * sun_k * 2.0;
	}
	vec3 trans = exp(-absorb * d_path) * clarity;
	float tm = (trans.r + trans.g + trans.b) / 3.0;
	float dk = smoothstep(0.0, 1.0, clamp(d_vert / max(depth_fade, 0.01), 0.0, 1.0));
	vec3 body = mix(shallow, deep, dk);
	// доля отражения по френелю (отражает сам движок: небо, мир, SSR); остальное — дно и толща
	vec3 vw = normalize(CAMERA_POSITION_WORLD - wpos);
	float ndv = clamp(dot(n, vw), 0.0, 1.0);
	float fr = mix(fresnel.x, fresnel.y, pow(1.0 - ndv, fresnel.z));
	// пена: полоса у берега и у всего, что торчит из воды; бежит к берегу, рвётся рябью
	float fw = max(foam_width, 0.001);
	float shore = 1.0 - smoothstep(0.0, fw, d_vert);
	float bands = 0.5 + 0.5 * sin(d_vert / fw * 9.0 - TIME * 1.7 + r1.x * 4.0 * quality);
	float foam = shore * mix(1.0, bands, 0.55) * smoothstep(0.15, 0.75, shore + r2.y * 0.45 * quality);
	foam = clamp(foam * foam_amount, 0.0, 1.0);
	ALBEDO = body * (1.0 - tm) * (1.0 - fr) * (1.0 - foam) + foam_color * foam;
	EMISSION = bottom * trans * (1.0 - fr) * (1.0 - foam);
	ROUGHNESS = mix(rough, 0.55, foam);
	SPECULAR = 0.5 * (1.0 - foam);
	METALLIC = 0.0;
	ALPHA = smoothstep(0.0, max(edge, 0.001), d_vert) * COLOR.a;     // цвет вершины: края подземных луж тают
	// мерцание бликов: пятна ряби, где блик вспыхивает ярче
	v_spark = mix(0.55, 1.6, smoothstep(0.25, 0.85, 0.5 + 0.5 * (r1.x * r2.y * 4.0))) * (1.0 - foam);
}

void light() {
	// толща и пена: мягкое (обёрнутое) рассеяние, ночью вода тёмная, у огня тёплая
	float ndl = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += clamp((ndl + 0.35) / 1.35, 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI * 0.75;
	// блики солнца, луны, факелов: узкий «зеркальный» и широкий отсвет; потолок — чтобы свечение не расплывалось
	vec3 hv = normalize(LIGHT + VIEW);
	float ndh = clamp(dot(NORMAL, hv), 0.0, 1.0);
	float sharp = pow(ndh, glint_sharp) * v_spark;
	float broad = pow(ndh, glint_sharp * 0.05) * 0.06;
	float schl = 0.04 + 0.96 * pow(1.0 - clamp(dot(hv, VIEW), 0.0, 1.0), 5.0);
	vec3 s = LIGHT_COLOR * ATTENUATION * (sharp + broad) * (0.3 + schl) * glint * step(0.0, ndl);
	SPECULAR_LIGHT += min(s, vec3(glint_max));
}
