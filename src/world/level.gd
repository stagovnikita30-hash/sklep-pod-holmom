class_name Level
extends Node3D
## Общая часть уровней (арена, склеп, мир): герой, камера, интерфейс, очередь атак, враги, возрождение,
## качество картинки из настроек. Переход на другой уровень — сигнал leave (ведёт Main).

signal leave(to: String, spawn: String)

var id := ""
var player: Player
var camera_rig: CameraRig
var hud: PlayHud
var dialogue: DialogueBox
var story: StoryDirector     # сюжетные триггеры, реплики и задания (data/story/triggers.json)
var tokens: AttackTokens
var combat := {}            # data/combat.json
var enemies: Array = []
var env: Environment
var respawn_pos := Vector3.ZERO
var respawn_yaw := 0.0
var _leaving := false


func build_level(_spawn: String = "") -> Level:
	return self


## Боевые данные и очередь атак — до врагов.
func init_combat() -> void:
	combat = Content.load_json("res://data/combat.json")
	tokens = AttackTokens.new(combat.get("tokens", {}))
	# этап 9: тела врагов, что появляются посреди боя (выводок, разбойники мира, голем, спутники), — на загрузке уровня
	CharRig.prewarm()


# ---------------------------------------------------------------- картинка

## Настройки изображения применяются сразу (окно настроек меняет Prefs на лету).
func use_environment(e: Environment) -> void:
	env = e
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	apply_prefs()
	Prefs.changed.connect(apply_prefs)


func apply_prefs() -> void:
	if env == null:
		return
	var q := str(Prefs.get_value("quality"))
	var f := RenderRules.flags(q)
	env.ssao_enabled = bool(f["ssao"])
	env.sdfgi_enabled = bool(f["gi"]) and wants_sdfgi()
	env.ssil_enabled = bool(f["gi"]) and not wants_sdfgi()     # отражённый свет факелов от стен и пола
	env.ssil_intensity = 1.2
	env.volumetric_fog_enabled = bool(f["volumetric_fog"])
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if sun != null:
		sun.shadow_enabled = bool(f["sun_shadow"])
	# шейдерный слой (SHADERS_AND_POLISH.md): ACES, свечение, цветокоррекция, тени, дымка — по месту и качеству
	RenderStyle.apply_quality(q, get_viewport() if is_inside_tree() else null)
	look = RenderStyle.apply(env, sun, look_place(), q, sun_is_static(), {
		"brightness": Prefs.get_value("brightness"), "contrast": Prefs.get_value("contrast"),
		"saturation": float(Prefs.get_value("saturation")) * 1.02})


## Вид шейдерного слоя: data/render.json → places (деревня, Дальние земли, подземелье, склеп…).
var look: Dictionary = {}


func look_place() -> String:
	return str({"world": "village", "dungeon": "cave", "lab": "char_lab"}.get(id, id))


## Солнце уровня стоит на месте (угол и цвет — из вида места); у деревни его ведёт SkyCycle по часам.
func sun_is_static() -> bool:
	return true


func wants_sdfgi() -> bool:
	return true


## Тёплая лампа без теней, мимо SDFGI (факел, жаровня).
func lamp(pos: Vector3, color: Color = Color(1.0, 0.66, 0.32), energy: float = 2.2, rng: float = 7.0, shadow: bool = false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_bake_mode = Light3D.BAKE_DISABLED
	if shadow and bool(RenderRules.flags(str(Prefs.get_value("quality")))["lamp_shadow"]):
		l.shadow_enabled = true
		l.shadow_bias = 0.06
		l.shadow_normal_bias = 1.2
		l.omni_shadow_mode = OmniLight3D.SHADOW_CUBE
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng
	l.position = pos
	add_child(l)
	return l


# ---------------------------------------------------------------- герой

func add_player(pos: Vector3, yaw: float) -> void:
	respawn_pos = pos
	respawn_yaw = yaw
	player = Player.new()
	player.name = "Hero"
	player.position = pos
	player.rotation.y = yaw
	add_child(player)
	Game.restore_hero(player)
	camera_rig = CameraRig.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	camera_rig.setup(player)
	player.died.connect(_on_player_died)
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	hud = PlayHud.new()
	layer.add_child(hud)
	hud.setup(player)
	dialogue = DialogueBox.new()
	dialogue.name = "Разговор"
	layer.add_child(dialogue)
	story = StoryDirector.attach(self)
	Companion.spawn_all(self, {"world": "town", "home": ""}.get(id, "dungeon"))     # спутники героя — рядом с ним


## Разговор из файла .dtl; [signal arg="…"] из разговора приходит в on_dialogue_signal.
func talk(path: String) -> void:
	if dialogue != null and not dialogue.talking:
		dialogue.open(path, player, func(arg: String) -> void:
			on_dialogue_signal(arg)
			if story != null:
				story.event({"on": "signal", "arg": arg}))


func on_dialogue_signal(_arg: String) -> void:
	pass


## Место отдыха: отсюда герой продолжит после гибели.
func set_respawn(pos: Vector3, yaw: float) -> void:
	respawn_pos = pos
	respawn_yaw = yaw


func _on_player_died() -> void:
	await get_tree().create_timer(float(combat.get("player", {}).get("respawn_sec", 2.5)), false).timeout
	if not is_inside_tree():
		return
	Fx.reset()
	tokens.clear()
	player.respawn(respawn_pos, respawn_yaw)
	for h in get_tree().get_nodes_in_group("hazard"):
		h.queue_free()
	on_respawn()


## После возрождения: закрытые бои начинаются заново (переопределяет уровень).
func on_respawn() -> void:
	pass


func go_to(to: String, spawn: String) -> void:
	if _leaving:
		return
	_leaving = true
	leave.emit(to, spawn)


# ---------------------------------------------------------------- враги

## inst — свой узел врага (подкласс Enemy/Boss, например VictimBoss подземелья); null — по полю boss в combat.json.
func spawn_enemy(kind: String, title: String, pos: Vector3, yaw: float = 0.0, inst: Enemy = null) -> Enemy:
	var defs: Dictionary = combat.get("enemies", {})
	var e: Enemy = inst
	if e == null:
		e = Boss.new() if bool(defs.get(kind, {}).get("boss", false)) else Enemy.new()
	e.position = pos
	add_child(e)
	e.setup(kind, defs, tokens, title)
	e.home = pos
	e.facing_yaw = yaw
	e.died.connect(_on_enemy_died)
	var xp := ProgressionRules.xp_for_enemy(ProgressionRules.data(), defs.get(kind, {}))
	e.died.connect(func(_x: Enemy) -> void: Game.add_xp(xp))      # ветки развития: опыт за победу
	e.died.connect(func(_x: Enemy) -> void:
		if story != null:
			story.event({"on": "enemy_died", "kind": kind, "name": title}))
	if e is Boss:
		(e as Boss).phase_changed.connect(func(ph: int) -> void:
			if story != null:
				story.event({"on": "boss_phase", "name": title, "phase": ph}))
		# этап 7: победа над боссом, сорванный каст, окно уязвимости — для заданий и реплик (COMBAT_AND_AI.md §7)
		e.died.connect(func(_x: Enemy) -> void:
			if story != null:
				story.event({"on": "boss_defeated", "kind": kind, "name": title}))
		(e as Boss).cast_broken.connect(func() -> void:
			if story != null:
				story.event({"on": "combat", "what": "cast_broken"}))
		(e as Boss).opened.connect(func(_s: float) -> void:
			if story != null:
				story.event({"on": "combat", "what": "boss_opened"}))
	enemies.append(e)
	return e


## Высота пола под точкой: луч вниз от y + 2,5 м (ниже потолка подземелья); нет пола — y как есть.
func ground_at(x: float, z: float, y: float = 0.0) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, y + 2.5, z), Vector3(x, y - 40.0, z), Player.LAYER_WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return (hit["position"] as Vector3).y if not hit.is_empty() else y


func enemy_named(title: String) -> Enemy:
	for e in enemies:
		if is_instance_valid(e) and str(e.name) == title:
			return e
	return null


func _on_enemy_died(_e: Enemy) -> void:
	pass


var _tips := {}


## Подсказка из data/tips.json — один раз за игру.
func tip(id: String) -> void:
	if hud == null or Game.has_flag("tip_" + id):
		return
	if _tips.is_empty():
		_tips = Content.load_json("res://data/tips.json")
	var text := str(_tips.get(id, ""))
	if text == "":
		return
	Game.set_flag("tip_" + id)
	hud.show_tip(text, id in ["slam", "danger", "low_hp", "first_enemy", "caves_open"])   # про опасность — сразу, без очереди


var _tip_check := 0.0


## Поводы для подсказок, общие для всех уровней: враг рядом, мало здоровья.
func _tips_tick(dt: float) -> void:
	_tip_check -= dt
	if _tip_check > 0.0 or player == null:
		return
	_tip_check = 0.4
	if player.hp > 0 and player.hp <= 3:
		tip("low_hp")
	for e in enemies:
		if is_instance_valid(e) and not e.is_dead() and e.alerted and e.global_position.distance_to(player.global_position) < 10.0:
			tip("first_enemy")
			break


func _process(dt: float) -> void:
	_tips_tick(dt)


## Обзорная камера сценария сверху: уровень может убрать потолок (склеп). on — обзор включён.
func set_overview(_on: bool) -> void:
	pass
