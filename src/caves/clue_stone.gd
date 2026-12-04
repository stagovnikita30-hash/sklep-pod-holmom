class_name ClueStone
extends Interactable
## Находка для «Дешифровки» (DUNGEONS_AND_PUZZLES.md §5.3): знак архитектора, который можно прочесть, когда он
## открыт (revealed): фреска после огней, табличка в нише за пустой стеной, оборот подвешенной таблички.
## E — герой читает знак (время — HeirRules.decode_time, ветка «Наследие» ускоряет), штрихи разгораются;
## прочитан — флаг Game (flag), надпись «Знак прочитан: Венец — кольцо I» и звук. Отошёл — чтение сбивается.
## Сам знак (пластина) может быть где угодно — plate_node; этот узел — место, откуда читать (reach).

signal read_done(flag: String)

var glyph := "crown"
var ring := 1
var flag := ""
var revealed := false
var done := false
var plate_node: Node3D
var reading := false
var read_t := 0.0
var _hero: Player
var _need := 1.1


func setup(g: String, ring_: int, flag_: String, plate: Node3D, reach_: float = 2.2) -> ClueStone:
	glyph = g
	ring = ring_
	flag = flag_
	plate_node = plate
	reach = reach_
	use_time = 0.3
	name = "Знак_" + flag
	prompt = "Прочесть знак"
	done = Game.has_flag(flag)
	if done and plate_node != null:
		GlyphArt.set_glow(plate_node, 1.0)
	return self


func can_interact(_p: Player) -> bool:
	return revealed and not done and not reading


func reveal() -> void:
	if revealed:
		return
	revealed = true
	if plate_node != null and not done:
		GlyphArt.set_glow(plate_node, 0.25)


func interact(p: Player) -> void:
	if not revealed or done:
		return
	_hero = p
	reading = true
	read_t = 0.0
	_need = HeirRules.decode_time({"glyphs": 2}, p.stats, ProgressionRules.data())
	Audio.play_at("magic_light", global_position, -10.0, 1.4)


func _process(dt: float) -> void:
	if not reading:
		return
	if _hero == null or not is_instance_valid(_hero) or _hero.global_position.distance_to(global_position) > reach + 1.0:
		reading = false
		if plate_node != null:
			GlyphArt.set_glow(plate_node, 0.25)
		return
	read_t += dt
	if plate_node != null:
		GlyphArt.set_glow(plate_node, 0.25 + 0.75 * clampf(read_t / _need, 0.0, 1.0))
	if read_t >= _need:
		reading = false
		done = true
		Game.set_flag(flag)
		Audio.play_at("glyph_read", global_position, -2.0, 1.0)
		var lv := _level()
		if lv != null and lv.hud != null:
			lv.hud.banner("Знак прочитан: %s — кольцо %s" % [GlyphArt.NAMES.get(glyph, glyph), ["", "I", "II", "III"][clampi(ring, 0, 3)]], 3.0)
		Trace.line("clue read %s %s" % [flag, glyph])
		read_done.emit(flag)


func _level() -> Level:
	var n: Node = self
	while n != null and not (n is Level):
		n = n.get_parent()
	return n as Level


func debug_state() -> Dictionary:
	return {"name": str(name), "revealed": revealed, "done": done, "reading": reading}
