class_name RenderRules
## Одна точка решений шейдерного слоя (GAME_BIBLE.md §9, SHADERS_AND_POLISH.md): по уровню качества — что включено,
## по месту — какой вид (data/render.json). Чистая логика без узлов; применяет RenderStyle.
## Уровни (id прежние — сохранённые настройки игроков живут): low — «Производительность», medium — «Среднее»,
## high — «Высокое / Шейдерпак».

const LEVELS := ["low", "medium", "high"]
const DATA := "res://data/render.json"


## Флаги для уровня качества. Неизвестный уровень — как "high" (так было в настройках по умолчанию).
static func flags(quality: String) -> Dictionary:
	var q := quality if quality in LEVELS else "high"
	return {
		"ssao": q != "low",
		"gi": q == "high",               # SDFGI в подземельях или SSIL снаружи — выбирает уровень (Level.wants_sdfgi)
		"volumetric_fog": q == "high",
		"sun_shadow": q != "low",
		"lamp_shadow": q == "high",      # тени от факелов, которым они разрешены
		"photo_stone": q != "low",       # фото-камень подземелий (cave_pbr); low — прежний процедурный, он легче
		"glow": q != "low",              # свечение огня, магии, искр, бликов
		"water_fx": q != "low",          # вода: искажение и блики дна, пена с рябью (low — простая гладь)
		"ssr": q == "high",              # отражения экрана: мост и деревья в реке, мокрый камень
		"outdoor_vfog": q == "high",     # объёмный туман и лучи солнца на открытом воздухе (Дальние земли)
		"soft_shadows": q == "high",     # мягкие тени с полутенью (угловой размер солнца, фильтр «высокий»)
	}


## Вид места: base из data/render.json, поверх — правки places[place] (словари сливаются на один уровень вглубь).
static func look(place: String, d: Dictionary) -> Dictionary:
	var out: Dictionary = (d.get("base", {}) as Dictionary).duplicate(true)
	var p: Dictionary = d.get("places", {}).get(place, {})
	for k in p.keys():
		if p[k] is Dictionary and out.get(k) is Dictionary:
			var m: Dictionary = (out[k] as Dictionary).duplicate(true)
			for k2 in (p[k] as Dictionary).keys():
				m[k2] = p[k][k2]
			out[k] = m
		else:
			out[k] = p[k]
	out.erase("_comment")
	return out


## Числа качества (глобальные настройки отрисовки); неизвестный уровень — как high.
static func quality_numbers(quality: String, d: Dictionary) -> Dictionary:
	var q := quality if quality in LEVELS else "high"
	return d.get("quality", {}).get(q, {})


## Цветокоррекция одного канала (ch: 0 r, 1 g, 2 b) для x в 0..1: подъём теней, середина, света, мягкая S-кривая.
## Монотонна, 0 → ≈lift, 1 → ≈gain; одна и та же формула строит 1D-таблицу RenderStyle и проверяется тестом.
static func grade_channel(x: float, ch: int, g: Dictionary) -> float:
	var lift := float((g.get("lift", [0.0, 0.0, 0.0]) as Array)[ch])
	var gamma := maxf(0.05, float((g.get("gamma", [1.0, 1.0, 1.0]) as Array)[ch]))
	var gain := float((g.get("gain", [1.0, 1.0, 1.0]) as Array)[ch])
	var v := clampf(x, 0.0, 1.0)
	v = lift + (gain - lift) * v                     # тени и света
	v = pow(clampf(v, 0.0, 1.0), 1.0 / gamma)       # середина: gamma > 1 — светлее
	var s := clampf(float(g.get("s_curve", 0.0)), 0.0, 1.0)
	var sc := v * v * (3.0 - 2.0 * v)               # плавная S-кривая
	return clampf(lerpf(v, sc, s * 0.5), 0.0, 1.0)


## Солнце по часам в деревне (SkyCycle): та же дуга, но не выше peak_deg градусов — тени длиннее, рельеф глубже.
## to_sun — направление на солнце по прежней дуге; возвращает новое направление (азимут тот же).
static func flatten_sun(to_sun: Vector3, peak_deg: float) -> Vector3:
	if peak_deg <= 0.0 or peak_deg >= 89.0:
		return to_sun
	var elev := asin(clampf(to_sun.y, -1.0, 1.0))
	var k := deg_to_rad(peak_deg) / sun_arc_peak()
	var e2 := elev * k if elev > 0.0 else elev
	var flat := Vector2(to_sun.x, to_sun.z)
	if flat.length() < 0.001:
		flat = Vector2(0.0, 1.0)
	flat = flat.normalized() * cos(e2)
	return Vector3(flat.x, sin(e2), flat.y).normalized()


## Дуга солнца SkyCycle по часам (восход 6, закат 20): направление на солнце в час hour.
static func sun_arc(hour: float) -> Vector3:
	var th := (hour - 6.0) / 14.0 * PI
	return Vector3(cos(th), sin(th) * 0.86, sin(th) * 0.5 + 0.12).normalized()


## Наибольшая высота прежней дуги, радианы (≈54° около 13 часов).
static func sun_arc_peak() -> float:
	if _arc_peak < 0.0:
		var best := 0.0
		for i in 141:
			best = maxf(best, asin(sun_arc(6.0 + i * 0.1).y))
		_arc_peak = best
	return _arc_peak


static var _arc_peak := -1.0
