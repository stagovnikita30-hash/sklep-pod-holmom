class_name RenderRules
## Одна точка решений шейдерного слоя (GAME_BIBLE.md §9): по уровню качества — что включено.
## Сейчас повторяет прежнее поведение Level.apply_prefs (low / medium / high) один в один;
## «ultra» и новые флаги (тени PCSS, отражения воды, LUT, DOF) добавляются сюда на этапе 9.

const LEVELS := ["low", "medium", "high"]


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
	}
