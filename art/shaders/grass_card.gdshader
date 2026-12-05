// Трава деревни (акт I) из спрайта капитана (этап 9): пучок — скрещённые карточки FoliageMeshes.card_clump высотой 1
// (рост — card_h × масштаб экземпляра), ветер и уход в землю вдали — как у прежних травинок (grass.gdshader), цвет —
// спрайт, зелень которого подогнана к палитре деревни (base_color → tip_color) — как в Дальних землях
// (foliage_card.gdshader). Прозрачность — отсечение, без смешивания.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, world_vertex_coords;

uniform sampler2D sprite_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float alpha_cut = 0.5;
uniform float mip_alpha_boost = 0.3;
uniform float palette_mix = 0.6;
uniform float sprite_lum = 0.22;
uniform float pale_dim = 0.75;
uniform float card_h = 0.55;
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
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 local = (VERTEX - root) * card_h;
	// вдали пучок уходит в землю — край травы не «выскакивает»
	float far = smoothstep(fade_start, fade_end, distance(root.xz, CAMERA_POSITION_WORLD.xz));
	local.y *= 1.0 - far;
	float ph = dot(root.xz, wind_dir) * 0.35;
	float w = sin(TIME * wind_speed + ph) * 0.65 + sin(TIME * wind_speed * 2.7 + root.x * 1.3 + root.z * 0.7) * 0.25 + 0.35;
	local.xz += normalize(wind_dir) * w * wind_strength * hfrac * hfrac * card_h * 2.0;
	local.y -= abs(w) * wind_strength * 0.25 * hfrac * hfrac;
	VERTEX = root + local;
}

void fragment() {
	vec4 tx = texture(sprite_tex, vec2(UV.x, 1.0 - hfrac));
	vec2 tsz = vec2(textureSize(sprite_tex, 0));
	vec2 dx = dFdx(UV * tsz);
	vec2 dy = dFdy(UV * tsz);
	float mip = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy))));
	ALPHA = clamp(tx.a * (1.0 + mip * mip_alpha_boost), 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	float lum = dot(tx.rgb, vec3(0.2126, 0.7152, 0.0722));
	float green = clamp((tx.g - max(tx.r, tx.b)) * 10.0, 0.0, 1.0);
	vec3 pal = mix(base_color, tip_color, smoothstep(0.1, 1.0, hfrac)) * clamp(lum / sprite_lum, 0.45, 1.7);
	vec3 c = mix(tx.rgb, pal, palette_mix * green);
	c *= mix(1.0, pale_dim, 1.0 - green);
	ALBEDO = c * tint;
	ROUGHNESS = 0.85;
	SPECULAR = 0.15;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	BACKLIGHT = vec3(0.35, 0.45, 0.12) * hfrac * 0.6;
	AO = mix(0.45, 1.0, smoothstep(0.0, 0.5, hfrac));
	AO_LIGHT_AFFECT = 0.6;
}
