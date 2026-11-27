// Небо мира: день, закат, ночь со звёздами и луной, облака (два слоя шума, плывут по ветру), тучи и вспышки молний.
// Значения ставит SkyCycle (время суток и погода); радианс (свет неба на предметы) облака не пересчитывают — без них дешевле.
shader_type sky;
render_mode use_debanding;

uniform vec3 day_top : source_color = vec3(0.25, 0.47, 0.84);
uniform vec3 day_horizon : source_color = vec3(0.74, 0.84, 0.94);
uniform vec3 sunset_horizon : source_color = vec3(1.0, 0.56, 0.32);
uniform vec3 night_top : source_color = vec3(0.008, 0.014, 0.035);
uniform vec3 night_horizon : source_color = vec3(0.05, 0.07, 0.12);
uniform vec3 storm_tint : source_color = vec3(0.42, 0.45, 0.5);
uniform float day_k = 1.0;          // 1 — день, 0 — ночь
uniform float sunset_k = 0.0;       // заря (утро и вечер)
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 moon_dir = vec3(0.0, -1.0, 0.0);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.86);
uniform float cloud_cover = 0.35;   // доля неба в облаках
uniform float cloud_dark = 0.0;     // тучи: дождь, гроза
uniform float flash = 0.0;          // вспышка молнии
uniform vec2 wind = vec2(0.006, 0.003);
uniform float cloud_time = 0.0;
uniform float stars = 0.0;
uniform sampler2D cloud_noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D cloud_detail : repeat_enable, filter_linear_mipmap;

float hash3(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

void sky() {
	vec3 dir = EYEDIR;
	float h = dir.y;
	vec3 flat_dir = normalize(vec3(dir.x, 0.0, dir.z) + vec3(1e-4, 0.0, 0.0));
	vec3 flat_sun = normalize(vec3(sun_dir.x, 0.0, sun_dir.z) + vec3(1e-4, 0.0, 0.0));
	float to_sun = max(dot(flat_dir, flat_sun), 0.0);
	// цвет неба: зенит и горизонт, на заре горизонт со стороны солнца — оранжевый
	vec3 top = mix(night_top, day_top, day_k);
	vec3 hor = mix(night_horizon, day_horizon, day_k);
	hor = mix(hor, sunset_horizon, sunset_k * (0.35 + 0.65 * to_sun));
	top = mix(top, mix(top, sunset_horizon * 0.5, 0.3), sunset_k * to_sun * 0.5);
	vec3 col = mix(hor, top, smoothstep(-0.02, 0.5, h));
	col = mix(col, hor * 0.75, smoothstep(0.0, -0.25, h));
	col = mix(col, col * storm_tint * 1.6, cloud_dark * 0.6);
	// солнце: диск и ореол
	float sd = dot(dir, sun_dir);
	float sun_vis = clamp(day_k + sunset_k, 0.0, 1.0) * (1.0 - cloud_dark * 0.9);
	col += sun_color * smoothstep(0.9994, 0.9997, sd) * 25.0 * sun_vis;
	col += sun_color * pow(max(sd, 0.0), 10.0) * 0.28 * sun_vis;
	// луна и звёзды
	float night = 1.0 - day_k;
	float md = dot(dir, moon_dir);
	col += vec3(0.85, 0.9, 1.0) * smoothstep(0.99955, 0.9998, md) * night * 1.4 * (1.0 - cloud_dark);
	col += vec3(0.25, 0.3, 0.45) * pow(max(md, 0.0), 24.0) * 0.18 * night;
	if (stars > 0.001 && h > 0.0 && !AT_CUBEMAP_PASS) {
		vec3 g = floor(dir * 260.0);
		float r = hash3(g);
		float tw = 0.75 + 0.25 * sin(TIME * (2.0 + r * 5.0) + r * 40.0);
		col += vec3(0.9, 0.93, 1.0) * step(0.9975, r) * tw * stars * smoothstep(0.0, 0.25, h) * (1.0 - cloud_cover);
	}
	// облака: плоский слой над головой, у горизонта тают в дымку
	if (h > 0.0) {
		vec2 uv = dir.xz / (h + 0.09) * 0.3;
		float n = texture(cloud_noise, uv * 0.55 + wind * cloud_time).r;
		float d = AT_CUBEMAP_PASS ? 0.5 : texture(cloud_detail, uv * 2.1 - wind * cloud_time * 1.7).r;
		float dens = n * 0.78 + d * 0.32;
		float c = smoothstep(1.02 - cloud_cover, 1.32 - cloud_cover * 0.7, dens);
		c *= smoothstep(0.0, 0.14, h);
		float thick = smoothstep(0.55, 1.0, dens);                 // толща облака темнее
		float lit = 0.7 + 0.3 * max(sd, 0.0);
		vec3 cday = mix(vec3(1.02, 1.01, 1.0), vec3(0.62, 0.64, 0.68), thick * 0.6) * lit;
		cday = mix(cday, storm_tint * 0.8, cloud_dark);
		cday = mix(cday, sunset_horizon * vec3(1.1, 0.85, 0.75), sunset_k * (0.4 + 0.5 * to_sun));
		vec3 cnight = vec3(0.04, 0.05, 0.08) + vec3(0.12, 0.14, 0.2) * pow(max(md, 0.0), 6.0) * (1.0 - thick);
		vec3 ccol = mix(cnight, cday, clamp(day_k + sunset_k * 0.6, 0.0, 1.0));
		ccol += vec3(0.85, 0.88, 1.0) * flash * (0.6 + thick);
		col = mix(col, ccol, c * 0.97);
	}
	col += vec3(0.55, 0.6, 0.75) * flash * 0.35;
	COLOR = col;
}
