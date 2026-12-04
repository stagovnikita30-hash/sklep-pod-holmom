// Общее для растительности верхнего мира (FOLIAGE_AND_AMBIENCE.md §4–5): ветер и приминание.
// Подключают foliage_grass.gdshader и foliage_tree.gdshader. Значения ставит FoliageSystem из data/foliage.tres.
//
// Ветер = ровный наклон по ветру + два несовпадающих колебания (своя фаза у каждого пучка по месту и случайному числу)
// + порывы — пятна, бегущие по ветру: быстро нарастают и медленно спадают. Всё — гладкие функции времени и места
// корня, поэтому пучок движется целиком, без дрожания вершин на месте.
//
// Приминание — карта следов вокруг героя (FoliageTrample): R — сила, GB — направление, A — время следа (по кругу
// trample_wrap с). Сила спадает за trample_recover с; четыре соседние точки смешиваются вручную (время нельзя
// смешивать фильтром текстуры).

uniform vec2 wind_dir = vec2(0.894, 0.447);
uniform float wind_strength = 0.5;
uniform float wind_speed = 1.0;
uniform float gust_strength = 0.75;
uniform float gust_scale = 0.03;
uniform float gust_speed = 7.0;
uniform float flutter = 0.22;
uniform sampler2D gust_noise : filter_linear_mipmap, repeat_enable;

uniform sampler2D trample_map : filter_nearest, repeat_enable;
uniform float trample_on = 1.0;
uniform float trample_cell = 0.4;
uniform float trample_px = 320.0;
uniform float trample_now = 0.0;
uniform float trample_recover = 4.5;
uniform float trample_wrap = 64.0;
uniform vec2 trample_center = vec2(0.0);
uniform float trample_reach = 56.0;

vec3 fol_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

// Порыв в точке мира 0..1 (t — время). Фронты идут по ветру со скоростью gust_speed, рваные пятнами шума.
float fol_gust(vec2 xz, float t) {
	vec2 d = normalize(wind_dir + vec2(1e-5));
	float ph = dot(xz, d) * gust_scale - t * gust_speed * gust_scale;
	float n = textureLod(gust_noise, xz / 170.0 - d * t * gust_speed / 170.0, 0.0).r;
	float s = fract(-ph + n * 1.7);
	float env = smoothstep(0.0, 0.2, s) * (1.0 - smoothstep(0.25, 0.95, s));   // быстрый подъём, медленный спад
	return env * smoothstep(0.3, 0.72, n);
}

// Ровный ветер + колебания + порыв: вектор наклона по земле (радианы). ph — своя фаза, g — порыв (0..1).
vec2 fol_wind_bend(vec2 root_xz, float ph, float g, float t, float stiffness) {
	vec2 d = normalize(wind_dir + vec2(1e-5));
	float sp = wind_speed;
	float sway = sin(t * 3.9 * sp + ph) * 0.6 + sin(t * 3.2 * sp + ph * 1.7 + 1.3) * 0.4;
	float along = wind_strength * (0.3 + 0.16 * sway) + gust_strength * wind_strength * g * 1.1;
	float across = wind_strength * 0.1 * sin(t * 2.7 * sp + ph * 2.3);
	return (d * along + vec2(-d.y, d.x) * across) / max(stiffness, 0.05);
}

// Сила примятия по возрасту следа (та же формула — FoliageRules.decay).
float fol_trample_decay(float s0, float age) {
	return s0 * (1.0 - smoothstep(0.12, 1.0, clamp(age / max(trample_recover, 0.01), 0.0, 1.0)));
}

// Примятие в точке мира: xy — направление по земле, z — сила (0..1,5).
vec3 fol_trample(vec2 xz) {
	if (trample_on < 0.5) {
		return vec3(0.0);
	}
	float far = distance(xz, trample_center);
	if (far > trample_reach) {
		return vec3(0.0);
	}
	vec2 g = xz / trample_cell - 0.5;
	vec2 f = fract(g);
	vec2 i0 = floor(g);
	vec3 acc = vec3(0.0);
	for (int k = 0; k < 4; k++) {
		vec2 off = vec2(float(k & 1), float(k >> 1));
		vec2 c = mod(i0 + off, trample_px);
		vec4 tx = texelFetch(trample_map, ivec2(c), 0);
		float age = mod(trample_now - tx.a + trample_wrap, trample_wrap);
		float st = fol_trample_decay(tx.r, age);
		vec2 w2 = mix(1.0 - f, f, off);
		float w = w2.x * w2.y;
		acc.xy += tx.gb * st * w;
		acc.z += st * w;
	}
	vec2 dir = length(acc.xy) > 1e-4 ? normalize(acc.xy) : vec2(0.0);
	return vec3(dir, min(acc.z, 1.5) * (1.0 - smoothstep(trample_reach - 8.0, trample_reach, far)));
}

// Наклонить точку local (относительно корня) на угол a в сторону dir (по земле).
vec3 fol_bend(vec3 local, vec2 dir, float a) {
	vec3 D = vec3(dir.x, 0.0, dir.y);
	float xp = dot(local, D);
	float yp = local.y;
	vec3 rest = local - D * xp - vec3(0.0, yp, 0.0);
	float ca = cos(a);
	float sa = sin(a);
	return D * (xp * ca + yp * sa) + vec3(0.0, -xp * sa + yp * ca, 0.0) + rest;
}

float fol_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
