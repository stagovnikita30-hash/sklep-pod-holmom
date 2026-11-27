// Деревья KayKit качаются от ветра: верхушка сильнее, у каждого дерева своя фаза (по месту в мире). Сила ветра — wind (SkyCycle).
shader_type spatial;
render_mode diffuse_burley;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform float wind = 1.0;
uniform float wetness = 0.0;

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float ph = root.x * 0.37 + root.z * 0.23;
	float hk = clamp(VERTEX.y / 1.1, 0.0, 1.0);
	float sway = sin(TIME * (1.1 + wind * 0.35) + ph) * 0.6 + sin(TIME * 2.7 + ph * 1.7) * 0.25;
	VERTEX.x += sway * 0.022 * wind * hk * hk;
	VERTEX.z += cos(TIME * 1.3 + ph) * 0.012 * wind * hk * hk;
}

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	ALBEDO = c * mix(1.0, 0.72, wetness);
	ROUGHNESS = mix(0.85, 0.45, wetness);
	SPECULAR = 0.25;
	BACKLIGHT = vec3(0.12, 0.18, 0.06);
}
