class_name Boss
extends Enemy
## Босс: несколько ударов (data/combat.json → enemies.<тип>.attacks), вторая фаза ниже phase2 здоровья, призыв мелочи.
## melee — обычный удар; slam — удар оземь с кольцом по полу; summon — зовёт помощников.
## Очередь атак не спрашивает: бой один на один, помощники стоят в очереди сами.

signal phase_changed(phase: int)
signal summoned(count: int)

var atk_id := "chop"
var phase := 1
var awake := false          # пока не разбужен (дверь закрылась) — стоит
var _last_atk := ""
var _want_summon := false
var _summons := 0
var _crown: Node3D


func atk_data() -> Dictionary:
	return d.get("attacks", {}).get(atk_id, {})


func setup(kind_: String, defs: Dictionary, tok: AttackTokens, title: String = "") -> Enemy:
	super.setup(kind_, defs, tok, title)
	_bar.queue_free()
	_bar = null           # у босса полоса вверху экрана
	return self


func wake() -> void:
	if awake:
		return
	awake = true
	alerted = true
	_cooldown = 1.6
	view.play_from("Taunt_Longer", 0.0, 1.0, 0.1)
	_cry("alert")
	Fx.shake(0.5)
	_go(S.CHASE)


func reset_fight() -> void:
	super.reset_fight()
	awake = false
	phase = 1
	_want_summon = false
	_summons = 0
	atk_id = "chop"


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
	if _cooldown <= 0.0:
		if _want_summon:
			_want_summon = false
			_begin("summon")
			return
		var next := choose(dist, randf(), _last_atk, _behind())
		if next != "":
			_begin(next)
			return
	var keep := float(d.get("circle_dist", 3.2))
	if dist > keep:
		_move_toward_player(dt, float(d.get("run_speed", 3.4)) if dist > keep + 3.0 else float(d.get("walk_speed", 2.0)), "Jog_Fwd" if dist > keep + 3.0 else "Walk")
	else:
		_slow(dt)
		view.play("2H_Melee_Idle", 0.2)


## Что бить с этой дистанции (чистое правило): близко — рубит или кружит (со спины — только круговой), средне и далеко — оземь.
## Один и тот же удар дважды подряд — только рубящий.
static func choose(dist: float, roll: float, last: String, behind: bool) -> String:
	if dist <= 3.6:
		if behind and last != "spin":
			return "spin"
		if roll < 0.55 or last == "spin":
			return "slam" if last == "chop" and roll < 0.2 else "chop"
		return "spin"
	if dist <= 9.0 and last != "slam" and roll < 0.6:
		return "slam"
	if dist <= 4.4:
		return "chop"
	return ""


func _behind() -> bool:
	if target == null:
		return false
	var to := target.global_position - global_position
	to.y = 0.0
	return to.length() > 0.1 and _forward().angle_to(to.normalized()) > deg_to_rad(110.0)


func _begin(id: String) -> void:
	_last_atk = id
	atk_id = id
	_start_telegraph()


## Сценарии: ударить выбранным ударом сейчас.
func start_attack_now() -> void:
	if state in [S.DEAD, S.STUNNED]:
		return
	awake = true
	_begin(atk_id)


func _telegraph(dt: float) -> void:
	# во второй фазе всё быстрее
	super._telegraph(dt * 1.0)
	if phase >= 2 and state == S.TELEGRAPH:
		state_time += dt * (float(d.get("phase2_speed", 1.2)) - 1.0)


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
		_:
			super._attack(dt)


func take_hit(hit: Dictionary) -> String:
	if not awake and state != S.DEAD:
		wake()
	var r := super.take_hit(hit)
	if phase == 1 and state != S.DEAD and float(hp) <= float(max_hp) * float(d.get("phase2", 0.5)):
		phase = 2
		_want_summon = true
		phase_changed.emit(2)
		_cry("alert")
		view.flash(Color(0.6, 0.3, 1.0), 0.6)
		Trace.line("boss phase 2")
	return r


func debug_state() -> Dictionary:
	var s := super.debug_state()
	s["phase"] = phase
	s["attack"] = atk_id
	s["awake"] = awake
	s["parried"] = _parried
	return s
