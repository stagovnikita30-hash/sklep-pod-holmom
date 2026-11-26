// Вода: цвет по глубине (мелко — бирюза, глубоко — синь), пена у берега, бегущая рябь, блики.
shader_type spatial;
render_mode cull_back, specular_schlick_ggx;

uniform vec3 shallow : source_color = vec3(0.30, 0.66, 0.62);
uniform vec3 deep : source_color = vec3(0.04, 0.20, 0.30);
uniform float depth_fade = 1.6;
uniform float rough = 0.05;          // мир — выше: иначе солнечные блики на ряби светятся «шариками»
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;
uniform sampler2D ripple_a : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D ripple_b : hint_normal, filter_linear_mipmap, repeat_enable;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	view.xyz /= view.w;
	float under = -view.z - (-VERTEX.z);
	float d = clamp(under / depth_fade, 0.0, 1.0);
	vec2 uv = wpos.xz * 0.09;
	vec3 n1 = texture(ripple_a, uv + TIME * vec2(0.018, 0.011)).rgb;
	vec3 n2 = texture(ripple_b, uv * 1.7 - TIME * vec2(0.013, 0.021)).rgb;
	NORMAL_MAP = mix(n1, n2, 0.5);
	NORMAL_MAP_DEPTH = 0.35;
	vec3 c = mix(shallow, deep, d);
	float foam = 1.0 - smoothstep(0.0, 0.22, under);
	ALBEDO = mix(c, vec3(0.92, 0.96, 0.95), foam * 0.7);
	ROUGHNESS = rough;
	SPECULAR = 0.55;
	ALPHA = mix(0.5, 0.93, d) + foam * 0.2;
}
