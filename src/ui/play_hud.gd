class_name PlayHud
extends Control
## Игровой интерфейс: здоровье героя (ряд своих ромбов-«самоцветов»), метка захваченной цели, подсказка по клавишам,
## короткая надпись при смерти. Метка цели — кольцо с четырьмя засечками, слегка «дышит».

var player: Player
var boss: Enemy
var boss_title := ""
var _boss_show := 0.0
var _boss_lag := 1.0
var _hint: Label
var _banner: Label
var _prompt: Label
var _say: PanelContainer
var _quests: Label
var _quest_data := {}
var _say_text: Label
var _say_t := 0.0
var _banner_tw: Tween
var _deny := {}
var _t := 0.0
var _flash := 0.0
var _last_hp := -1


func setup(p: Player) -> void:
	player = p
	# именно and_offsets: иначе у узла, уже стоящего в дереве, размер остаётся нулевым и всё нижнее уезжает за экран
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint = UiKit.label("WASD — идти · Shift — бег · Пробел — перекат · C — прыжок · R — рывок · ЛКМ — меч (держать — сильный) · ПКМ — щит (вовремя — парирование, затем ЛКМ) · F — схватить / бросить · 1–5 — магия · Q — зелье · E — действие · Tab — захват цели · Esc — пауза", 15, Color(UiKit.INK, 0.85))
	_hint.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_left = 20
	_hint.offset_top = -30
	add_child(_hint)
	_banner = UiKit.label("", 44, Color(1.0, 0.85, 0.6))
	_banner.set_anchors_preset(Control.PRESET_CENTER)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.offset_left = -400
	_banner.offset_right = 400
	_banner.offset_top = -290         # выше головы героя, чтобы надпись не закрывала бой
	_banner.offset_bottom = -230
	_banner.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_banner.visible = false
	add_child(_banner)
	_prompt = UiKit.label("", 22, Color(1.0, 0.9, 0.7))
	_prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.offset_left = -300
	_prompt.offset_right = 300
	_prompt.offset_top = -170
	_prompt.offset_bottom = -135
	add_child(_prompt)
	_say = PanelContainer.new()
	_say.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.06, 0.045, 0.04, 0.93), UiKit.ACCENT, 10))
	_say.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_say.offset_left = -430
	_say.offset_right = 430
	_say.offset_top = -270
	_say.offset_bottom = -190
	_say_text = UiKit.label("", 22, UiKit.INK)
	_say_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_say.add_child(_say_text)
	_say.visible = false
	add_child(_say)
	Game.toast.connect(func(t: String): banner(t, 1.6))
	Game.say.connect(_on_say)
	_quests = UiKit.label("", 18, Color(1.0, 0.92, 0.78))
	_quests.anchor_left = 1.0
	_quests.anchor_right = 1.0
	_quests.offset_left = -600
	_quests.offset_right = -24
	_quests.offset_top = 70
	_quests.offset_bottom = 200
	_quests.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_quests.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quests.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_quests.add_theme_constant_override("shadow_offset_x", 1)
	_quests.add_theme_constant_override("shadow_offset_y", 1)
	add_child(_quests)
	_quest_data = Content.load_json("res://data/quests.json")
	Game.changed.connect(_update_quests)
	_update_quests()
	p.spell_denied.connect(func(id: String): _deny[id] = 1.0)
	p.hp_changed.connect(_on_hp)
	p.died.connect(func(): banner("Повержен…", 2.2))


var _clock: Label
var _tip: PanelContainer
var _tip_text: Label
var _tip_queue: Array = []
var _tip_t := 0.0


var _bars: Array = []
var _sub: Label


## Сценка: чёрные полосы сверху и снизу, субтитр «Имя: реплика». on = false — убрать.
func cinema(on: bool, speaker: String = "", line: String = "") -> void:
	if _bars.is_empty():
		for top in [true, false]:
			var r := ColorRect.new()
			r.color = Color(0, 0, 0, 0.92)
			r.set_anchors_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
			r.offset_bottom = 0.0 if not top else 0.0
			if top:
				r.offset_top = -110
				r.offset_bottom = 0
			else:
				r.offset_top = 0
				r.offset_bottom = 110
			r.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(r)
			_bars.append(r)
		_sub = UiKit.label("", 26, UiKit.INK)
		_sub.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_sub.offset_left = -560
		_sub.offset_right = 560
		_sub.offset_top = -100
		_sub.offset_bottom = -20
		add_child(_sub)
	for i in 2:
		var r: ColorRect = _bars[i]
		var tw := r.create_tween()
		if i == 0:
			tw.tween_property(r, "offset_bottom", 110.0 if on else 0.0, 0.35)
			tw.parallel().tween_property(r, "offset_top", 0.0 if on else -110.0, 0.35)
		else:
			tw.tween_property(r, "offset_top", -110.0 if on else 0.0, 0.35)
			tw.parallel().tween_property(r, "offset_bottom", 0.0 if on else 110.0, 0.35)
	_sub.text = ("%s: %s" % [speaker, line]) if on and line != "" else ""
	_hint.visible = not on
	if on:
		_banner.visible = false
		if _tip != null:
			_tip.visible = false
	queue_redraw()


var _subt: Label
var _subt_tw: Tween


## Строка «Имя: реплика» внизу экрана на sec секунд (крик босса в бою).
func subtitle(text: String, sec: float) -> void:
	if _subt == null:
		_subt = UiKit.label("", 24, UiKit.INK)
		_subt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		_subt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_subt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_subt.offset_left = -560
		_subt.offset_right = 560
		_subt.offset_top = -190
		_subt.offset_bottom = -140
		_subt.add_theme_constant_override("outline_size", 8)
		_subt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		add_child(_subt)
	_subt.text = text
	_subt.modulate.a = 1.0
	_subt.visible = true
	if _subt_tw != null:
		_subt_tw.kill()
	_subt_tw = create_tween()
	_subt_tw.tween_interval(sec)
	_subt_tw.tween_property(_subt, "modulate:a", 0.0, 0.4)
	_subt_tw.tween_callback(func(): _subt.visible = false)


func cinema_on() -> bool:
	return _sub != null and _sub.text != ""


## Подсказка: панель вверху по центру на ~7 с; несколько — по очереди.
func show_tip(text: String, urgent: bool = false) -> void:
	if cinema_on():
		_tip_queue.append(text)          # во время сценки — после неё
		return
	if _tip == null:
		_tip = PanelContainer.new()
		_tip.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.06, 0.045, 0.04, 0.9), UiKit.ACCENT, 10))
		_tip.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_tip.offset_left = -440
		_tip.offset_right = 440
		_tip.offset_top = 96
		_tip.offset_bottom = 170
		_tip_text = UiKit.label("", 21, UiKit.INK)
		_tip_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_tip_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_tip.add_child(_tip_text)
		_tip.visible = false
		add_child(_tip)
	if _tip.visible and not urgent:
		_tip_queue.append(text)
		return
	if _tip.visible:
		_tip_queue.push_front(_tip_text.text)   # срочная — поверх, прежняя покажется после
	_tip_text.text = text
	_tip.visible = true
	_tip_t = maxf(6.0, text.length() * 0.075)


## Убрать подсказку и очередь (развязка: старые советы про бой больше не к месту).
func clear_tips() -> void:
	_tip_queue.clear()
	if _tip != null:
		_tip.visible = false


func _tip_tick(dt: float) -> void:
	if _tip == null or not _tip.visible:
		return
	_tip_t -= dt
	if _tip_t <= 0.0:
		_tip.visible = false
		if not _tip_queue.is_empty():
			show_tip(str(_tip_queue.pop_front()))


## Часы испытания под полосой босса; пустая строка — спрятать.
func set_trial_clock(text: String) -> void:
	if _clock == null:
		_clock = UiKit.label("", 22, Color(1.0, 0.9, 0.7))
		_clock.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_clock.offset_left = -200
		_clock.offset_right = 200
		_clock.offset_top = 46
		_clock.offset_bottom = 76
		_clock.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
		add_child(_clock)
	_clock.text = text
	_clock.visible = text != ""


func banner(text: String, sec: float) -> void:
	_banner.text = text
	_banner.visible = true
	_banner.modulate.a = 1.0
	# прошлую надпись отменяем, иначе её затухание спрячет новую
	if _banner_tw != null:
		_banner_tw.kill()
	_banner_tw = create_tween()
	_banner_tw.tween_interval(sec)
	_banner_tw.tween_property(_banner, "modulate:a", 0.0, 0.4)
	_banner_tw.tween_callback(func(): _banner.visible = false)


func _on_hp(hp: int, _max: int) -> void:
	if _last_hp >= 0 and hp < _last_hp:
		_flash = 1.0
	_last_hp = hp


## Задания в углу: название и текущий этап (из data/quests.json); законченные — бледнее.
func _update_quests() -> void:
	if _quests == null:
		return
	var lines: PackedStringArray = []
	for id in _quest_data.keys():
		if str(id).begins_with("_"):
			continue
		var q: Dictionary = _quest_data[id]
		var st := Game.quest(str(id))
		if st <= 0:
			continue
		var text := str(q.get("stages", {}).get(str(st), ""))
		text = Dtl.fill(text, DialogueVars.get_var, false)
		var done := st >= int(q.get("done", 999))
		lines.append(("✓ " if done else "◆ ") + str(q.get("title", id)) + ": " + text)
	_quests.text = "
".join(lines)


func _on_say(text: String) -> void:
	_say_text.text = text
	_say.visible = true
	_say_t = maxf(3.5, text.length() * 0.07)


func _process(dt: float) -> void:
	_tip_tick(dt)
	_t += dt
	if _say.visible:
		_say_t -= dt
		if _say_t <= 0.0:
			_say.visible = false
	for id in _deny.keys():
		_deny[id] = maxf(0.0, float(_deny[id]) - dt * 2.5)
	if player != null:
		_prompt.text = ("E — " + player.nearest.prompt) if player.nearest != null and player.state == Player.State.MOVE else ""
	_flash = maxf(0.0, _flash - dt * 3.0)
	queue_redraw()


func _draw() -> void:
	if player == null or cinema_on():
		return
	_draw_health()
	_draw_mana()
	_draw_spells()
	_draw_keys()
	_draw_purse()
	_draw_boss()
	if player.lock_target == null or player.camera_rig == null:
		return
	var cam := player.camera_rig.camera
	var p := Player.lock_point(player.lock_target)
	if cam.is_position_behind(p):
		return
	var sp := cam.unproject_position(p)
	var r := 22.0 + sin(_t * 5.0) * 2.0
	var col := Color(1.0, 0.78, 0.35, 0.95)
	draw_arc(sp, r, 0.0, TAU, 48, Color(col, 0.55), 2.0, true)
	for i in 4:
		var a := TAU * i / 4.0 + PI * 0.25
		var d := Vector2(cos(a), sin(a))
		draw_line(sp + d * (r + 3.0), sp + d * (r + 11.0), col, 3.0, true)
	draw_circle(sp, 2.5, col)


## Мана: короткие синие дольки под здоровьем.
func _draw_mana() -> void:
	var n := int(player.max_mana)
	for i in n:
		var c := Vector2(36 + i * 22.0, 72.0)
		var fill := clampf(player.mana - float(i), 0.0, 1.0)
		var pts := PackedVector2Array([c + Vector2(0, -7), c + Vector2(6, 0), c + Vector2(0, 7), c + Vector2(-6, 0)])
		draw_colored_polygon(pts, Color(0.08, 0.1, 0.2, 0.65))
		if fill > 0.02:
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -6 * fill), c + Vector2(5 * fill, 0), c + Vector2(0, 6 * fill), c + Vector2(-5 * fill, 0)]), Color(0.3, 0.6, 1.0))
		pts.append(pts[0])
		draw_polyline(pts, Color(0.05, 0.1, 0.3, 0.9), 1.5, true)


## Четыре заклинания внизу: значок, клавиша, цена; тускнеет без маны, вспыхивает красным при отказе.
func _draw_spells() -> void:
	var list: Array = []
	for id in player.scfg.get("spells", {}).keys():
		list.append([id, player.scfg["spells"][id]])
	list.sort_custom(func(a, b): return int(a[1]["key"]) < int(b[1]["key"]))
	var size_px := 54.0
	var y := size.y - 112.0
	var x0 := size.x * 0.5 - list.size() * (size_px + 10.0) * 0.5
	var colors := {"fire": Color(1.0, 0.5, 0.2), "wind": Color(0.6, 0.9, 1.0), "ward": Color(0.45, 0.65, 1.0), "heal": Color(0.4, 1.0, 0.5),
		"golem": Color(0.8, 0.75, 0.65)}
	for i in list.size():
		var id: String = list[i][0]
		var sp: Dictionary = list[i][1]
		var rect := Rect2(x0 + i * (size_px + 10.0), y, size_px, size_px)
		var known := Game.knows(id)
		var afford := known and SpellRules.can_cast(player.mana, float(sp["cost"]))
		draw_rect(rect, Color(0.07, 0.06, 0.06, 0.75))
		var deny := float(_deny.get(id, 0.0))
		draw_rect(rect, Color(1.0, 0.2, 0.15, deny) if deny > 0.0 else Color(0.85, 0.7, 0.4, 0.85 if afford else 0.3), false, 2.0)
		if not known:
			draw_string(ThemeDB.fallback_font, rect.position + Vector2(0, 36), "?", HORIZONTAL_ALIGNMENT_CENTER, size_px, 26, Color(1, 1, 1, 0.18))
			continue
		_icon(id, rect.get_center(), 15.0, Color(colors.get(id, Color.WHITE), 1.0 if afford else 0.25))
		draw_string(ThemeDB.fallback_font, rect.position + Vector2(5, 17), str(int(sp["key"])), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1, 0.85))
		draw_string(ThemeDB.fallback_font, rect.position + Vector2(size_px - 13, size_px - 5), str(int(sp["cost"])), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.5, 0.75, 1.0, 0.95))
		draw_string_outline(ThemeDB.fallback_font, rect.position + Vector2(-5, size_px + 15), str(sp["name"]), HORIZONTAL_ALIGNMENT_CENTER, size_px + 10, 13, 4, Color(0, 0, 0, 0.8))
		draw_string(ThemeDB.fallback_font, rect.position + Vector2(-5, size_px + 15), str(sp["name"]), HORIZONTAL_ALIGNMENT_CENTER, size_px + 10, 13, Color(1, 0.97, 0.88, 0.95 if afford else 0.4))


## Значки рисуются кодом: пламя, вихрь, щит, крест.
func _icon(id: String, c: Vector2, r: float, col: Color) -> void:
	match id:
		"fire":
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.6, 0), c + Vector2(r * 0.5, r * 0.7), c + Vector2(0, r), c + Vector2(-r * 0.5, r * 0.7), c + Vector2(-r * 0.6, 0)]), col)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r * 0.2), c + Vector2(r * 0.25, r * 0.4), c + Vector2(0, r * 0.75), c + Vector2(-r * 0.25, r * 0.4)]), Color(1, 0.95, 0.6, col.a))
		"wind":
			# три струи с завитком на конце
			for k in 3:
				var w: float = r * [1.5, 1.9, 1.2][k]
				var a := c + Vector2(-r, (k - 1) * r * 0.6)
				var pts := PackedVector2Array()
				for j in 9:
					pts.append(a + Vector2(w * j / 8.0, sin(j / 8.0 * TAU) * 1.5))
				draw_polyline(pts, col, 2.5, true)
				draw_arc(a + Vector2(w, -r * 0.22), r * 0.22, -PI * 0.9, PI * 0.5, 10, col, 2.5, true)
		"ward":
			draw_arc(c, r * 0.85, 0.0, TAU, 28, col, 3.0, true)
			draw_circle(c, r * 0.28, Color(col, col.a * 0.6))
		"golem":
			# каменная фигура: голова, плечи-глыбы, туловище
			draw_rect(Rect2(c + Vector2(-r * 0.3, -r * 0.95), Vector2(r * 0.6, r * 0.5)), col)
			draw_rect(Rect2(c + Vector2(-r * 0.95, -r * 0.35), Vector2(r * 0.55, r * 0.6)), col)
			draw_rect(Rect2(c + Vector2(r * 0.4, -r * 0.35), Vector2(r * 0.55, r * 0.6)), col)
			draw_rect(Rect2(c + Vector2(-r * 0.4, -r * 0.4), Vector2(r * 0.8, r * 1.3)), Color(col, col.a * 0.85))
		"heal":
			draw_rect(Rect2(c + Vector2(-r * 0.22, -r * 0.8), Vector2(r * 0.44, r * 1.6)), col)
			draw_rect(Rect2(c + Vector2(-r * 0.8, -r * 0.22), Vector2(r * 1.6, r * 0.44)), col)


## Ключи: значок и число справа сверху.
func _draw_keys() -> void:
	var bk := Game.item_count("boss_key")
	if bk > 0:
		var b := Vector2(size.x - 92, 84)
		draw_circle(b, 13.0, Color(0.9, 0.25, 0.2))
		draw_circle(b, 5.5, Color(0.15, 0.05, 0.05))
		draw_line(b + Vector2(9, 4), b + Vector2(40, 22), Color(0.9, 0.25, 0.2), 6.0)
		draw_line(b + Vector2(32, 17), b + Vector2(27, 27), Color(0.9, 0.25, 0.2), 5.0)
	var n := Game.item_count("key")
	if n <= 0:
		return
	var c := Vector2(size.x - 92, 40)
	draw_circle(c, 11.0, Color(1.0, 0.82, 0.3))
	draw_circle(c, 5.0, Color(0.15, 0.1, 0.05))
	draw_line(c + Vector2(8, 4), c + Vector2(34, 20), Color(1.0, 0.82, 0.3), 5.0)
	draw_line(c + Vector2(28, 16), c + Vector2(24, 24), Color(1.0, 0.82, 0.3), 4.0)
	draw_string(ThemeDB.fallback_font, c + Vector2(44, 10), "× %d" % n, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(1, 0.95, 0.8))


## Кошелёк под маной (монеты, кристаллы гильдии) и зелья (Q) — слева от заклинаний.
func _draw_purse() -> void:
	var coins := Game.item_count("coin")
	var c := Vector2(36, 100)
	draw_circle(c, 9.0, Color(1.0, 0.8, 0.25))
	draw_circle(c, 6.0, Color(0.85, 0.62, 0.15))
	draw_string_outline(ThemeDB.fallback_font, c + Vector2(16, 7), str(coins), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 4, Color(0, 0, 0, 0.8))
	draw_string(ThemeDB.fallback_font, c + Vector2(16, 7), str(coins), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 0.93, 0.7))
	var crys := Game.item_count("crystal")
	if crys > 0 or Game.has_flag("guild_met"):
		var g := c + Vector2(78, 0)
		draw_colored_polygon(PackedVector2Array([g + Vector2(0, -11), g + Vector2(7, -2), g + Vector2(0, 11), g + Vector2(-7, -2)]), Color(0.72, 0.4, 1.0))
		draw_colored_polygon(PackedVector2Array([g + Vector2(0, -11), g + Vector2(7, -2), g + Vector2(0, 0), g + Vector2(-7, -2)]), Color(0.88, 0.7, 1.0))
		draw_string_outline(ThemeDB.fallback_font, g + Vector2(13, 7), str(crys), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 4, Color(0, 0, 0, 0.8))
		draw_string(ThemeDB.fallback_font, g + Vector2(13, 7), str(crys), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.9, 0.8, 1.0))
	var pots := Game.item_count("potion")
	var n_spells: int = player.scfg.get("spells", {}).size()
	var size_px := 54.0
	var x0 := size.x * 0.5 - n_spells * (size_px + 10.0) * 0.5 - size_px - 22.0
	var rect := Rect2(x0, size.y - 112.0, size_px, size_px)
	draw_rect(rect, Color(0.07, 0.06, 0.06, 0.75))
	draw_rect(rect, Color(0.85, 0.7, 0.4, 0.85 if pots > 0 else 0.3), false, 2.0)
	var ctr := rect.get_center() + Vector2(0, 4)
	var col := Color(0.95, 0.3, 0.35, 1.0 if pots > 0 else 0.25)
	draw_circle(ctr + Vector2(0, 4), 12.0, col)
	draw_rect(Rect2(ctr + Vector2(-4, -16), Vector2(8, 10)), Color(0.8, 0.8, 0.85, col.a))
	draw_string(ThemeDB.fallback_font, rect.position + Vector2(5, 17), "Q", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1, 0.85))
	draw_string(ThemeDB.fallback_font, rect.position + Vector2(size_px - 18, size_px - 5), "×%d" % pots, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 0.9, 0.85, 0.95))
	draw_string_outline(ThemeDB.fallback_font, rect.position + Vector2(-5, size_px + 15), "Зелье", HORIZONTAL_ALIGNMENT_CENTER, size_px + 10, 13, 4, Color(0, 0, 0, 0.8))
	draw_string(ThemeDB.fallback_font, rect.position + Vector2(-5, size_px + 15), "Зелье", HORIZONTAL_ALIGNMENT_CENTER, size_px + 10, 13, Color(1, 0.97, 0.88, 0.95 if pots > 0 else 0.4))


## Полоса здоровья босса вверху по центру, с именем; жёлтая «догоняет» красную.
func _draw_boss() -> void:
	if boss == null or not is_instance_valid(boss) or boss.is_dead():
		_boss_show = maxf(0.0, _boss_show - 0.03)
		if _boss_show <= 0.0:
			return
	else:
		_boss_show = minf(1.0, _boss_show + 0.03)
	var w := minf(760.0, size.x * 0.5)
	var rect := Rect2(size.x * 0.5 - w * 0.5, 64.0, w, 16.0)
	var k := 0.0
	if boss != null and is_instance_valid(boss):
		k = clampf(float(boss.hp) / maxf(1.0, float(boss.max_hp)), 0.0, 1.0)
	_boss_lag = maxf(k, _boss_lag - 0.004)
	draw_rect(rect.grow(3.0), Color(0.05, 0.03, 0.03, 0.8 * _boss_show))
	draw_rect(Rect2(rect.position, Vector2(w * _boss_lag, rect.size.y)), Color(0.95, 0.75, 0.3, 0.8 * _boss_show))
	draw_rect(Rect2(rect.position, Vector2(w * k, rect.size.y)), Color(0.8, 0.16, 0.14, _boss_show))
	draw_rect(rect.grow(3.0), Color(0.8, 0.65, 0.4, 0.9 * _boss_show), false, 2.0)
	draw_string_outline(ThemeDB.fallback_font, Vector2(rect.position.x, 56.0), boss_title, HORIZONTAL_ALIGNMENT_CENTER, w, 24, 6, Color(0, 0, 0, 0.8 * _boss_show))
	draw_string(ThemeDB.fallback_font, Vector2(rect.position.x, 56.0), boss_title, HORIZONTAL_ALIGNMENT_CENTER, w, 24, Color(1.0, 0.9, 0.75, _boss_show))


func show_boss(b: Enemy, title: String) -> void:
	boss = b
	boss_title = title
	_boss_lag = 1.0


## Здоровье: ромбы слева сверху; полный — янтарный, пустой — тёмный контур; при ранении вспыхивают.
func _draw_health() -> void:
	var origin := Vector2(36, 40)
	for i in player.max_hp:
		var c := origin + Vector2(i * 30.0, 0.0)
		var pts := PackedVector2Array([c + Vector2(0, -12), c + Vector2(9, 0), c + Vector2(0, 12), c + Vector2(-9, 0)])
		if i < player.hp:
			var fill := Color(0.95, 0.62, 0.22).lerp(Color(1, 1, 1), _flash * 0.6)
			draw_colored_polygon(pts, fill)
			draw_line(c + Vector2(-3, -4), c + Vector2(0, -8), Color(1, 0.95, 0.8, 0.8), 2.0)
		else:
			draw_colored_polygon(pts, Color(0.1, 0.07, 0.05, 0.6))
		pts.append(pts[0])
		draw_polyline(pts, Color(0.2, 0.12, 0.05, 0.9), 2.0, true)
