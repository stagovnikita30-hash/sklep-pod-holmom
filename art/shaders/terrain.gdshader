// Земля арены: цвет из вершин (sRGB) + мелкая и крупная пятнистость из шума, мягкий матовый свет.
shader_type spatial;
render_mode diffuse_burley;

uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform float detail_scale = 0.18;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float n = texture(detail, wpos.xz * detail_scale).r;
	float n2 = texture(detail, wpos.xz * detail_scale * 0.11).r;
	vec3 c = pow(clamp(COLOR.rgb, vec3(0.0), vec3(1.0)), vec3(2.2));   // MSAA: за краем треугольника цвет < 0 → NaN
	c *= (0.78 + 0.34 * n) * (0.86 + 0.26 * n2);
	ALBEDO = c;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
