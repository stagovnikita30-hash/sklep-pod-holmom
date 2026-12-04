class_name Boss
extends Enemy
## Босс: несколько ударов (data/combat.json → enemies.<тип>.attacks), вторая фаза ниже phase2 здоровья, призыв мелочи.
## melee — обычный удар; slam — удар оземь с кольцом по полу; summon — зовёт помощников.
## Очередь атак не спрашивает: бой один на один, помощники стоят в очереди сами.
## Этап 7 (COMBAT_AND_AI.md §5.4): фазы по порогам "phases" ([0.6, 0.3] → 3 фазы), при входе в фазу — удары из
## "phase_open"; vampire — каст вампиризма (VampireCast, сорвать — рикошетом в спину); volley — веер кровавых сфер;
## окно уязвимости: после оглушения (парирование, пролом стойкости, сорванный каст, серия ударов break_hits) урон ×vuln_mul.

signal phase_changed(phase: int)
signal summoned(count: int)
signal cast_broken
signal opened(sec: float)        # окно уязвимости

var phase := 1
var awake := false          # пока не разбужен (дверь закрылась) — стоит
var _last_atk := ""
var _want_summon := false
var _summons := 0
var _crown: Node3D
var vamp: VampireCast
var cast_anchor := Vector3.INF   # где кастовать (алтарь арены); INF — на месте
var _queue: Array = []           # удары, открытые входом в фазу
var _streak := 0
var _last_hit_at := -99.0
var _vuln_until := -1.0
var casts_broken := 0
var streak_breaks := 0
var shielded_hits := 0


func setup(kind_: String, defs: Dictionary, tok: AttackTokens, title: String = "") -> Enemy:
	super.setup(kind_, defs, tok, title)
	_bar.queue_free()
	_bar = null           # у босса полоса вверху экрана
	for a in (d.get("attacks", {}) as Dictionary).values():
		if str(a.get("type", "")) == "vampire" and vamp == null:
			vamp = VampireCast.new().setup(self)
			vamp.broken.connect(_on_cast_broken)
	return self


func wake() -> void:
	if awake:
		return
	awake = true
	alerted = true
	_cooldown = 1.6
	view.play_from(str(d.get("taunt_clip", "Taunt_Longer")), 0.0, 1.0, 0.1)
	_cry("alert")
	Fx.shake(0.5)
	_go(S.CHASE)


func reset_fight() -> void:
	super.reset_fight()
	awake = false
	phase = 1
	_want_summon = false
	_summons = 0
	_queue.clear()
	_streak = 0
	_vuln_until = -1.0
	if vamp != null:
		vamp._end()
	atk_id = str(d.get("first_attack", "chop"))


func _idle(dt: float) -> void:
	_slow(dt)
	if frozen:
		_face_player(dt, 10.0)
	view.play("2H_Melee_Idle", 0.2)
	if awake and not frozen:
		_go(S.CHASE)


func in_leash() -> bool:
	return true


func _sword_engage(dt: float) -> void:
	var dist := _player_dist()
	if _cooldown <= 0.0 and not _queue.is_empty():
		_begin(str(_queue.pop_front()))
		return
	if _cooldown <= 0.0:
		if _want_summon:
			_want_summon = false
			_begin("summon")
			return
		var next := AttackPick.choose(d["attacks"], dist, phase, history, _behind(), randf(), mood, d.get("bands", {}))
		if next != "":
			_begin(next)
			return
	var keep := float(d.get("circle_dist", 3.2))
	if dist > keep:
		_move_toward_player(dt, float(d.get("run_speed", 3.4)) if dist > keep + 3.0 else float(d.get("walk_speed", 2.0)), "Jog_Fwd" if dist > keep + 3.0 else "Walk")
	else:
		_slow(dt)
		view.play("2H_Melee_Idle", 0.2)


func phase_level() -> int:
	return phase


func _begin(id: String) -> void:
	_last_atk = id
	begin_attack(id)


## Сценарии: ударить выбранным ударом сейчас.
func start_attack_now() -> void:
	if state in [S.DEAD, S.STUNNED]:
		return
	awake = true
	_begin(atk_id)


func _telegraph(dt: float) -> void:
	# во второй фазе всё быстрее
	super._telegraph(dt * 1.0)
	if phase >= 2 and state == S.TELEGRAPH and _chain_tele < 0.0:
		var sp := float(d.get("phase3_speed", d.get("phase2_speed", 1.2))) if phase >= 3 else float(d.get("phase2_speed", 1.2))
		state_time += dt * (sp - 1.0)     # связки не ускоряем: их замах и так короче


## Перед кастом вампиризма — перенестись к алтарю кровавым туманом (если якорь задан).
func _start_telegraph() -> void:
	if str(atk_data().get("type", "")) == "vampire" and cast_anchor != Vector3.INF:
		var flat := Vector2(cast_anchor.x - global_position.x, cast_anchor.z - global_position.z)
		if flat.length() > 1.0:
			_mist(global_position)
			global_position = cast_anchor
			reset_physics_interpolation()
			velocity = Vector3.ZERO
			_mist(cast_anchor)
			Audio.play_at("teleport", cast_anchor, 0.0, 0.6)
	super._start_telegraph()


func _mist(at: Vector3) -> void:
	var p := Fx._burst(get_parent(), at + Vector3.UP * _height * 0.5, 34, 1.0, 3.5, 0.9,
		Color(0.7, 0.05, 0.1, 0.9), Color(0.2, 0.0, 0.02, 0.0), 0.45, false)
	p.gravity = Vector3(0, 1.2, 0)


func _attack(dt: float) -> void:
	var atk := atk_data()
	match str(atk.get("type", "melee")):
		"slam":
			_slow(dt)
			if not _atk_done:
				_atk_done = true
				var at := global_position + _forward() * float(atk.get("reach", 1.8))
				at.y = global_position.y + 0.05
				var w := RingWave.new()
				get_parent().add_child(w)
				w.launch(self, at, atk)
				Fx.shake(0.8)
				Audio.play_at("explosion", at, 0.0, 0.7)
				Audio.play_at("break_stone", at, 0.0, 0.8)
			if state_time >= float(atk.get("active", 0.2)):
				_go(S.RECOVER)
		"summon":
			_slow(dt)
			if not _atk_done:
				_atk_done = true
				_summons += 1
				summoned.emit(int(atk.get("count", 2)))
				_cry("alert")
				Fx.shake(0.4)
			if state_time >= float(atk.get("active", 0.1)):
				_go(S.RECOVER)
		"vampire":
			_slow(dt)
			if not _atk_done:
				_atk_done = true
				vamp.start(atk)
				view.play(str(atk.get("hold_clip", "Spellcasting")), 0.15)
			_face_player(dt, float(atk.get("turn_rate", 1.4)))
			if not vamp.step(dt):
				if state == S.ATTACK:
					_go(S.RECOVER)
		"volley":
			_slow(dt)
			if not _atk_done:
				_atk_done = true
				_volley(atk)
			if state_time >= float(atk.get("active", 0.2)):
				_go(S.RECOVER)
		_:
			super._attack(dt)


## Веер кровавых сфер: count штук в секторе spread_deg, медленно доворачивают к герою (отбиваются парированием).
func _volley(atk: Dictionary) -> void:
	var n := int(atk.get("count", 5))
	var spread := deg_to_rad(float(atk.get("spread_deg", 50.0)))
	var from := global_position + Vector3.UP * _height * 0.7 + _forward() * 0.8
	var aim := target.global_position + Vector3.UP * 1.1 if target != null else from + _forward()
	var dir := (aim - from).normalized()
	for i in n:
		var a := 0.0 if n == 1 else lerpf(-spread, spread, float(i) / (n - 1))
		var o := Arrow.new()
		o.style = atk.get("bolt", {"color": "#ff3040", "size": 0.24})
		o.homing = float(atk.get("homing", 0.9))
		get_parent().add_child(o)
		o.launch(self, from, dir.rotated(Vector3.UP, a) * float(atk.get("speed", 9.0)), int(atk.get("damage", 1)), float(atk.get("knockback", 3.0)))
	Audio.play_at("magic_shadow", from, 0.0, 0.7)
	Fx.shake(0.3)


func _on_cast_broken() -> void:
	casts_broken += 1
	cast_broken.emit()
	_stun(float(atk_data().get("broken_stun", 3.5)))
	view.restart("Hit_Chest", 0.04, 0.6)
	Fx.impact(0.12, 0.35, 0.5)
	Fx.impulse(global_position, 1.0, 20.0)


## Любое ошеломление босса — окно уязвимости: урон ×vuln_mul, пока стоит.
func _stun(sec: float) -> void:
	super._stun(sec)
	_vuln_until = _clock + sec
	_streak = 0
	opened.emit(sec)
	view.flash(Color(1.0, 0.85, 0.4), 0.35)


func is_vulnerable() -> bool:
	return _clock < _vuln_until and state == S.STUNNED


func _die() -> void:
	if vamp != null:
		vamp._end()
	super._die()


func take_hit(hit: Dictionary) -> String:
	if dormant:
		return super.take_hit(hit)
	if not awake and state != S.DEAD:
		wake()
	if vamp != null and vamp.active and state == S.ATTACK:
		if not vamp.on_hit(hit):
			shielded_hits += 1
			return "ignored"            # щит крови: спереди не пробить
	if is_vulnerable():
		hit = hit.duplicate()
		hit["damage"] = int(ceil(float(hit.get("damage", 1)) * float(d.get("vuln_mul", 1.0))))
	var was := state
	var r := super.take_hit(hit)
	if r == "hit" and state != S.DEAD and was != S.STUNNED and state != S.STUNNED and d.has("break_hits"):
		var bh: Dictionary = d["break_hits"]
		var st := ArchetypeRules.hit_streak(_streak, _clock - _last_hit_at, float(bh.get("window", 1.6)), int(bh.get("need", 5)))
		_streak = int(st["count"])
		if st["broken"]:
			streak_breaks += 1
			Fx.float_text(get_parent(), global_position + Vector3.UP * (_height + 0.7), "открылся!", Color(1.0, 0.85, 0.4))
			_stun(float(bh.get("stun", 2.2)))
	_last_hit_at = _clock
	_check_phase()
	return r


## Фаза по доле здоровья (пороги "phases", по умолчанию [phase2]); вход в фазу — удары из phase_open или призыв.
func _check_phase() -> void:
	if state == S.DEAD:
		return
	var th: Array = d.get("phases", [float(d.get("phase2", 0.5))])
	var ph := ArchetypeRules.phase_for(float(hp) / float(max_hp), th)
	if ph <= phase:
		return
	phase = ph
	var opens = (d.get("phase_open", {}) as Dictionary).get(str(ph), null)
	if opens is Array:
		_queue = (opens as Array).duplicate()
	elif ph == 2:
		_want_summon = true
	phase_changed.emit(ph)
	_cry("alert")
	view.flash(Color(0.6, 0.3, 1.0) if ph == 2 else Color(1.0, 0.15, 0.2), 0.6)
	Fx.shake(0.45)
	Trace.line("boss phase %d" % ph)


func debug_state() -> Dictionary:
	var s := super.debug_state()
	s["phase"] = phase
	s["attack"] = atk_id
	s["awake"] = awake
	s["parried"] = _parried
	s["vulnerable"] = is_vulnerable()
	s["streak"] = _streak
	s["casts_broken"] = casts_broken
	s["streak_breaks"] = streak_breaks
	s["shielded_hits"] = shielded_hits
	if vamp != null:
		s.merge(vamp.debug())
	return s
