// Деревья верхнего мира (src/worldgen/nature_kit.gd): цвет из вершин, крона качается от ветра — чем выше над корнем,
// тем сильнее; у каждого дерева своя фаза по месту в мире. Свой шейдер, без текстур.
shader_type spatial;
render_mode diffuse_burley, cull_disabled;

uniform float wind = 1.0;
uniform float sway_height = 6.0;     // на какой высоте (м, до масштаба дерева) качание полное
uniform vec3 backlight_tint : source_color = vec3(0.16, 0.22, 0.07);

varying float leafy;

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float ph = root.x * 0.37 + root.z * 0.23;
	float hk = clamp(VERTEX.y / sway_height, 0.0, 1.0);
	hk *= hk;
	float sway = sin(TIME * (0.9 + wind * 0.3) + ph) * 0.6 + sin(TIME * 2.3 + ph * 1.7) * 0.2;
	VERTEX.x += sway * 0.09 * wind * hk;
	VERTEX.z += cos(TIME * 1.1 + ph) * 0.05 * wind * hk;
	leafy = COLOR.g > COLOR.r ? 1.0 : 0.0;
}

void fragment() {
	ALBEDO = to_linear(COLOR.rgb);
	ROUGHNESS = 0.88;
	SPECULAR = 0.2;
	BACKLIGHT = backlight_tint * leafy;
}
