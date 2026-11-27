// Вода: цвет по глубине (мелко — бирюза, глубоко — синь), дно видно сквозь воду и чуть колышется (преломление),
// мелкие волны (вершины качаются), бегущая рябь, пена у берега, блики и отражения (SSR мира).
shader_type spatial;
render_mode cull_back, specular_schlick_ggx, depth_draw_always;

uniform vec3 shallow : source_color = vec3(0.24, 0.62, 0.6);
uniform vec3 deep : source_color = vec3(0.03, 0.17, 0.28);
uniform float depth_fade = 2.2;
uniform float rough = 0.05;          // мир — выше: иначе солнечные блики на ряби светятся «шариками»
uniform float wave = 0.05;           // высота волн, м
uniform float wind = 1.0;            // SkyCycle: в ветер и грозу волны выше
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D ripple_a : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D ripple_b : hint_normal, filter_linear_mipmap, repeat_enable;

varying vec3 wpos;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float a = wave * (0.6 + wind * 0.5);
	VERTEX.y += sin(w.x * 0.35 + TIME * 1.3) * a + sin(w.z * 0.5 - TIME * 1.1) * a * 0.6;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = wpos.xz * 0.09;
	float spd = 0.6 + wind * 0.4;
	vec3 n1 = texture(ripple_a, uv + TIME * vec2(0.018, 0.011) * spd).rgb;
	vec3 n2 = texture(ripple_b, uv * 1.7 - TIME * vec2(0.013, 0.021) * spd).rgb;
	vec3 nm = mix(n1, n2, 0.5);
	// глубина под водой в этой точке
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	view.xyz /= view.w;
	float under = -view.z - (-VERTEX.z);
	// преломление: дно сдвигается по ряби (только там, где под водой что-то есть, а не предмет перед водой)
	vec2 off = (nm.xy - 0.5) * 0.035 * clamp(under, 0.0, 1.0);
	float d2 = texture(depth_tex, SCREEN_UV + off).r;
	vec4 v2 = INV_PROJECTION_MATRIX * vec4((SCREEN_UV + off) * 2.0 - 1.0, d2, 1.0);
	v2.xyz /= v2.w;
	if (-v2.z < -VERTEX.z) {
		off = vec2(0.0);
	}
	vec3 bottom = texture(screen_tex, SCREEN_UV + off).rgb;
	float d = clamp(under / depth_fade, 0.0, 1.0);
	float k = smoothstep(0.0, 1.0, d);
	vec3 water_c = mix(shallow, deep, d);
	float foam = (1.0 - smoothstep(0.0, 0.25, under)) * (0.65 + 0.35 * sin(TIME * 2.0 + wpos.x * 1.7 + wpos.z * 1.3));
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = 0.35 + wind * 0.15;
	// дно сквозь воду (уже освещённое — как есть, подкрашенное), глубже — цвет воды (его освещает сцена: ночью тёмная)
	ALBEDO = water_c * k + vec3(0.85, 0.9, 0.9) * foam * 0.6;
	EMISSION = bottom * mix(vec3(0.7, 0.92, 0.9), shallow * 1.4, 0.4) * (1.0 - k) * (1.0 - foam * 0.6);
	ROUGHNESS = rough;
	SPECULAR = 0.6;
	ALPHA = 1.0;
}
