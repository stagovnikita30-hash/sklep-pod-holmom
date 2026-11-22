// Трава: травинки качаются от ветра (сильнее к кончику), цвет от корня к кончику, подсветка на просвет.
// Нормаль — как у земли, чтобы поле освещалось ровно, без «ёжика».
shader_type spatial;
render_mode cull_disabled, diffuse_burley, world_vertex_coords;

uniform vec3 base_color : source_color = vec3(0.16, 0.27, 0.09);
uniform vec3 tip_color : source_color = vec3(0.47, 0.62, 0.25);
uniform float wind_strength = 0.13;
uniform float wind_speed = 1.3;
uniform vec2 wind_dir = vec2(0.9, 0.45);
uniform float fade_start = 28.0;
uniform float fade_end = 42.0;

varying float hfrac;
varying vec3 tint;

void vertex() {
	hfrac = UV.y;
	tint = COLOR.rgb;
	// вдали травинки плавно уходят в землю — край травы не «выскакивает»
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float far = smoothstep(fade_start, fade_end, distance(root.xz, CAMERA_POSITION_WORLD.xz));
	VERTEX.y = mix(VERTEX.y, root.y - 0.05, far);
	float ph = dot(VERTEX.xz, wind_dir) * 0.35;
	float w = sin(TIME * wind_speed + ph) * 0.65 + sin(TIME * wind_speed * 2.7 + VERTEX.x * 1.3 + VERTEX.z * 0.7) * 0.25 + 0.35;
	VERTEX.xz += normalize(wind_dir) * w * wind_strength * hfrac * hfrac;
	VERTEX.y -= abs(w) * wind_strength * 0.25 * hfrac * hfrac;
}

void fragment() {
	vec3 c = mix(base_color, tip_color, smoothstep(0.0, 1.0, hfrac)) * tint;
	ALBEDO = c;
	ROUGHNESS = 0.85;
	SPECULAR = 0.15;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	BACKLIGHT = vec3(0.35, 0.45, 0.12) * hfrac;
	AO = mix(0.35, 1.0, hfrac);
	AO_LIGHT_AFFECT = 0.6;
}
