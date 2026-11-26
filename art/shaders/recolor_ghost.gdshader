// Полупрозрачный вариант перекраски (призраки: Эхо). Перекраска моделей KayKit под персонажей: кожа (светлый персиковый) — в свой цвет, всё цветное — сдвиг оттенка,
// серое (металл) — свой оттенок; общая яркость и насыщенность. Свечение (маги, призраки) и полупрозрачность (эхо).
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, depth_prepass_alpha;

uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform vec3 skin : source_color = vec3(1.0, 0.8, 0.65);
uniform float skin_on = 0.0;            // 1 — перекрашивать кожу
uniform float hue_shift = 0.0;          // 0..1 — поворот оттенка цветных частей
uniform float sat_mul = 1.0;
uniform float val_mul = 1.0;
uniform vec3 metal : source_color = vec3(1.0);   // множитель для серого (металл, камень)
uniform vec3 emission : source_color = vec3(0.0);
uniform float emission_energy = 0.0;
uniform float alpha = 1.0;
uniform float rim = 0.0;                // контурный свет (призраки, маги)
uniform vec3 rim_color : source_color = vec3(0.6, 0.8, 1.0);

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 hsv2rgb(vec3 c) {
	vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
	vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
	return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}

void fragment() {
	vec3 c = texture(tex, UV).rgb;
	vec3 lin = c;
	vec3 hsv = rgb2hsv(pow(c, vec3(1.0 / 2.2)));      // оттенки считаем в sRGB — как видит глаз
	// кожа: тёплый оттенок 15–45°, светлая, умеренно насыщенная
	float is_skin = skin_on * step(0.04, hsv.x) * step(hsv.x, 0.13) * step(0.18, hsv.y) * step(hsv.y, 0.55) * step(0.75, hsv.z);
	float grey = 1.0 - smoothstep(0.08, 0.18, hsv.y);
	vec3 shifted = hsv2rgb(vec3(fract(hsv.x + hue_shift), clamp(hsv.y * sat_mul, 0.0, 1.0), clamp(hsv.z * val_mul, 0.0, 1.0)));
	shifted = pow(shifted, vec3(2.2));
	vec3 g = lin * metal * val_mul;
	vec3 col = mix(shifted, g, grey);
	float skl = dot(lin, vec3(0.3, 0.59, 0.11)) / 0.62;
	col = mix(col, skin * skl, is_skin);
	ALBEDO = col;
	ROUGHNESS = mix(0.75, 0.45, grey);
	METALLIC = grey * 0.15;
	EMISSION = emission * emission_energy;
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION += rim_color * f * rim;
	ALPHA = alpha;
}
