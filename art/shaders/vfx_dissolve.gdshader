// Растворение побеждённого (COMBAT_AND_AI.md §4.1). Своё, с нуля: шум в мировых координатах + наклон по высоте тела,
// пиксели ниже порога отбрасываются, у края — светящаяся кайма (огонь, свет, пепел — цвет из данных).
// Ставится вместо материалов сеток врага на время распада (DeathFx), после — враг скрыт и убирается.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform bool use_tex = false;
uniform bool use_vcol = false;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 edge_color : source_color = vec4(1.0, 0.62, 0.25, 1.0);
uniform float edge_width = 0.07;
uniform float edge_energy = 5.0;
uniform float noise_scale = 3.2;
uniform float height_bias = 0.55;   // 0 — шум везде одинаково, 1 — строго по высоте
uniform float dir = 1.0;            // 1 — тает сверху вниз (уходит светом вверх), -1 — снизу вверх
uniform float y0 = 0.0;             // низ тела (мир)
uniform float y1 = 2.0;             // верх тела (мир)
uniform vec4 char_tint : source_color = vec4(0.0, 0.0, 0.0, 1.0);   // обугливание у края
varying vec3 wpos;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.17, 0.13));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i + vec3(0, 0, 0)), hash3(i + vec3(1, 0, 0)), f.x),
				   mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
			   mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x),
				   mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 base = albedo;
	if (use_tex) {
		base *= texture(albedo_tex, UV);
	}
	if (use_vcol) {
		base *= COLOR;
	}
	float h = clamp((wpos.y - y0) / max(0.01, y1 - y0), 0.0, 1.0);
	if (dir > 0.0) {
		h = 1.0 - h;
	}
	float n = vnoise(wpos * noise_scale) * 0.65 + vnoise(wpos * noise_scale * 2.7 + 3.1) * 0.35;
	float m = mix(n, h, height_bias);
	float cut = progress * 1.12 - 0.06;
	if (m < cut) {
		discard;
	}
	float e = 1.0 - smoothstep(0.0, edge_width, m - cut);
	float charred = 1.0 - smoothstep(0.0, edge_width * 3.0, m - cut);
	ALBEDO = mix(base.rgb, char_tint.rgb, charred * 0.7 * step(0.001, progress)) * (1.0 - e);
	EMISSION = edge_color.rgb * e * edge_energy * step(0.001, progress);
	ROUGHNESS = 0.75;
}
