// Опадающий лист (FoliageAmbience): частица-ромб кувыркается и раскачивается «маятником» — своя фаза у каждой
// частицы (по номеру частицы). Цвет — из цвета частицы.
shader_type spatial;
render_mode cull_disabled, diffuse_burley;

varying vec3 v_col;

void vertex() {
	float ph = fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453) * 37.0;
	float t = TIME;
	float a = sin(t * 2.3 + ph) * 1.1;
	float b = t * (1.2 + fract(ph) * 1.5) + ph;
	vec3 v = VERTEX;
	v = vec3(v.x, v.y * cos(a) - v.z * sin(a), v.y * sin(a) + v.z * cos(a));
	v = vec3(v.x * cos(b) + v.z * sin(b), v.y, -v.x * sin(b) + v.z * cos(b));
	VERTEX = v;
	v_col = COLOR.rgb;
}

void fragment() {
	ALBEDO = v_col;
	ROUGHNESS = 0.8;
	BACKLIGHT = v_col * 0.5;
}
