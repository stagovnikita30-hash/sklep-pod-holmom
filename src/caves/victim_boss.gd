class_name VictimBoss
extends Boss
## «Жертва» (DUNGEONS_AND_PUZZLES.md §6; правила — VictimRules). Прикованный пленник Инкубатора: цепи держат его
## у центра зала (leash_r), коконы пьют его кровь — здоровье утекает само; каст вампиризма (общий VampireCast этапа 7,
## тип удара "vampire" в combat.json) тянет жизнь из героя и лечит его, сорвать — кинжалом рикошетом в спину.
## На 10 % здоровья — на колени: утечка, каст и удары встают, урон ниже порога не проходит, над ним подсказка
## «ЛКМ — добить · E — снять цепи». Удар героя после grace с — добить (смерть, свой звук death_victim);
## E у пленника — цепи лопаются, он свободен (сигнал chose("spare")). Числа — data/combat.json → enemies.victim.victim.

signal choice_ready
signal chose(what: String)

var vcfg: Dictionary = {}
var hp_f := 0.0
var choosing := false
var choice := ""
var since_kneel := 0.0
var anchor := Vector3.ZERO
var leaked := 0.0
var _hp_seen := 0                ## целое здоровье, выставленное в прошлом кадре (рост сверх него — лечение кастом)
var _free_t := -1.0


func setup(kind_: String, defs: Dictionary, tok: AttackTokens, title: String = "") -> Enemy:
	super.setup(kind_, defs, tok, title)
	vcfg = d.get("victim", {})
	hp_f = float(hp)
	_hp_seen = hp
	return self


func _ready() -> void:
	anchor = global_position


func reset_fight() -> void:
	super.reset_fight()
	choosing = false
	choice = ""
	since_kneel = 0.0
	hp = max_hp
	hp_f = float(max_hp)
	_hp_seen = hp
	frozen = false


func _physics_process(dt: float) -> void:
	if choice == "spare":
		_freed(dt)
		return
	if choosing:
		since_kneel += dt
		velocity = Vector3.ZERO
		_face_player(dt, 2.0)
		rotation.y = facing_yaw
		_update_bar()
		return
	super._physics_process(dt)
	if state == S.DEAD:
		return
	# цепи держат у центра
	var off := Vector3(global_position.x - anchor.x, 0, global_position.z - anchor.z)
	var lr := float(vcfg.get("leash_r", 3.6))
	if off.length() > lr:
		global_position = Vector3(anchor.x, global_position.y, anchor.z) + off.normalized() * lr
	# утечка крови — только когда бой идёт
	if awake and not dormant:
		# каст вампиризма возвращает кровь: VampireCast прибавляет к целому hp — переносим прибавку в дробное
		hp_f = VictimRules.healed(hp_f, hp, _hp_seen, max_hp)
		var before := hp_f
		hp_f = VictimRules.bleed(hp_f, dt, max_hp, vcfg, choosing)
		leaked += before - hp_f
		hp = clampi(int(ceil(hp_f)), 1, max_hp)
		_hp_seen = hp
		if hp <= VictimRules.choice_floor(max_hp, vcfg):
			_kneel()


func take_hit(hit: Dictionary) -> String:
	if choice != "":
		return "ignored"
	if choosing:
		if str(hit.get("kind", "")) in ["dagger", "wind"] or not VictimRules.kill_counts(since_kneel, vcfg):
			return "ignored"
		_decide("kill")
		return "hit"
	var was := hp
	var r := super.take_hit(hit)
	if state == S.DEAD:
		# урон «насквозь» порога не убивает: поднимаем к порогу и встаём на колени
		state = S.STUNNED
	var fl := VictimRules.choice_floor(max_hp, vcfg)
	if hp < fl or (was > fl and hp <= fl):
		hp = fl
	hp_f = minf(hp_f, float(hp))
	if hp <= fl:
		_kneel()
	return r


func _die() -> void:
	if choice == "kill":
		super._die()
		return
	# любая смерть до выбора — это падение на колени (порог)
	hp = VictimRules.choice_floor(max_hp, vcfg)
	_kneel()


func _kneel() -> void:
	if choosing or choice != "":
		return
	choosing = true
	since_kneel = 0.0
	if vamp != null:
		vamp._end()
	_drop_token()
	_go(S.IDLE)
	awake = false
	view.play("Sit_Floor_Idle", 0.35)
	view.flash(Color(0.6, 0.9, 1.0), 0.5)
	Fx.shake(0.4)
	_cry("hurt")
	Trace.line("victim kneels hp=%d" % hp)
	choice_ready.emit()


func _decide(what: String) -> void:
	if choice != "":
		return
	choice = what
	choosing = false
	Trace.line("victim choice " + what)
	if what == "kill":
		hp = 0
		hp_f = 0.0
		super._die()
	else:
		_free_t = 0.0
		remove_from_group("lock_target")
		remove_from_group("hurtable")
		remove_from_group("enemy")
		if _bar != null:
			_bar.visible = false
		view.flash(Color(1.0, 0.9, 0.6), 0.6)
	chose.emit(what)


## E у пленника (узел «Цепи пленника» на уровне).
func spare() -> void:
	if choosing:
		_decide("spare")


func _freed(dt: float) -> void:
	_free_t += dt
	velocity = Vector3.ZERO
	if _free_t > 2.2 and _free_t < 2.3:
		view.play("Idle", 0.6)


func debug_state() -> Dictionary:
	var s := super.debug_state()
	s["choosing"] = choosing
	s["choice"] = choice
	s["hp_f"] = hp_f
	s["leaked"] = leaked
	s["floor"] = VictimRules.choice_floor(max_hp, vcfg)
	return s
