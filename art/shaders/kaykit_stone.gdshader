// Модели KayKit в склепе: серые «каменные» участки их текстуры заменяются камнем Poly Haven (проекция по миру),
// а дерево, железо и цветное остаётся как было. Так рамки решёток и дверей не выглядят игрушечными рядом со стенами.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D kk : source_color, filter_linear_mipmap;
uniform sampler2D st_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D st_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float size = 3.0;
uniform vec3 tint : source_color = vec3(0.85, 0.82, 0.78);
uniform float lum_lo = 0.05;     // яркость (линейная): прутья ~0,03 — железо, рамки 0,1+ — камень
uniform float sat_hi = 0.26;

varying vec3 wpos;
varying vec3 wn;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 tri(sampler2D t, vec3 bw) {
	return texture(t, wpos.zy / size).rgb * bw.x + texture(t, wpos.xz / size).rgb * bw.y + texture(t, wpos.xy / size).rgb * bw.z;
}

void fragment() {
	vec3 k = texture(kk, UV).rgb;
	float l = dot(k, vec3(0.3, 0.59, 0.11));
	float sat = max(k.r, max(k.g, k.b)) - min(k.r, min(k.g, k.b));
	float stone = smoothstep(lum_lo, lum_lo + 0.05, l) * (1.0 - smoothstep(sat_hi * 0.6, sat_hi, sat));
	vec3 nn = length(wn) > 1e-4 ? normalize(wn) : vec3(0.0, 1.0, 0.0);   // без 0/0 (NaN → белые шары свечения)
	vec3 bw = pow(abs(nn), vec3(4.0));
	bw /= max(bw.x + bw.y + bw.z, 1e-5);
	vec3 sa = tri(st_alb, bw) * tint;
	vec3 sr = tri(st_arm, bw);
	ALBEDO = mix(k, sa, stone);
	ROUGHNESS = mix(0.55, clamp(sr.g, 0.4, 1.0), stone);
	AO = mix(1.0, sr.r, stone);
	METALLIC = mix(0.25, 0.0, stone);
	SPECULAR = 0.4;
}
