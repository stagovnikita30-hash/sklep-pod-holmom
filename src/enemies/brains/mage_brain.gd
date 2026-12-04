class_name MageBrain
extends EnemyBrain
## Колдун (COMBAT_AND_AI.md §5.3). Держит дистанцию и выбирает приём (ArchetypeRules.mage_action):
##   teleport — герой слишком близко: схлопывается дымом и появляется в стороне (не в зоне безопасности);
##   shield   — светящийся пузырь: гасит удары спереди из списка blocks (меч, кинжал) hits раз; удар в спину,
##              тяжёлый, с прыжка, взрыв, магия ломают его сразу;
##   zone     — круг рун под героем: светится delay с (видно, куда не стоять), потом магический взрыв (щит не держит);
##   orbs     — веер медленных самонаводящихся сфер (можно отбить парированием обратно).
## Каст — состояние DRAW: удар по колдуну во время каста сбивает его (как сбивают лучника).

var cd := {"teleport": 0.0, "shield": 3.0, "zone": 1.5, "orbs": 0.5}
var action := ""
var shield_left := 0
var _shield_t := 0.0
var _bubble: MeshInstance3D
var _bmat: StandardMaterial3D
var casts := {}
var _zone_at := Vector3.ZERO


func _ready_brain() -> void:
	_bubble = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 24
	sm.rings = 12
	_bubble.mesh = sm
	_bmat = StandardMaterial3D.new()
	_bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_bmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bmat.albedo_color = Color(0.55, 0.35, 1.0, 0.22)
	_bubble.material_override = _bmat
	_bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bubble.scale = Vector3(0.9, 1.25, 0.9) * e._height * 0.62
	_bubble.position.y = e._height * 0.55
	_bubble.visible = false
	add_child(_bubble)


func _physics_process(dt: float) -> void:
	for k in cd:
		cd[k] = maxf(0.0, float(cd[k]) - dt)
	if shield_left > 0:
		_shield_t -= dt
		_bmat.albedo_color.a = 0.16 + 0.06 * sin(Time.get_ticks_msec() * 0.008)
		if _shield_t <= 0.0 or e.is_dead():
			_break_shield(false)


func engage(dt: float) -> bool:
	if e.target == null:
		return false
	var dist := e._player_dist()
	e._face_player(dt, 8.0)
	action = ArchetypeRules.mage_action(dist, cd, shield_left > 0, cfg)
	if action == "keep" or not e._sees_player() and action in ["zone", "orbs"]:
		_keep(dt, dist)
		return true
	if action in ["zone", "orbs"] and (e._cooldown > 0.0 or e.tokens == null or not e.tokens.request(e.get_instance_id(), "ranged")):
		_keep(dt, dist)
		return true
	begin(action)
	return true


## Начать приём act: состояние DRAW (каст), клип, у круга — руны под героем сразу (видно, куда не стоять).
func begin(act: String) -> void:
	action = act
	e._go(Enemy.S.DRAW)
	var c: Dictionary = cfg.get(action, {})
	e.view.play_from(str(c.get("clip", "Spellcast_Raise")), 0.0, float(c.get("clip_speed", 1.0)), 0.08)
	if action == "zone" and e.target != null:
		_zone_at = e.target.global_position
		_rune(_zone_at, float(c.get("radius", 2.6)), float(c.get("cast", 0.5)) + float(c.get("delay", 1.1)))
	Audio.play_at("conjure" if action != "teleport" else "levitate", e.global_position, -4.0, 1.1)


func force(id: String) -> bool:
	if not cfg.has(id) or e.target == null:
		return false
	begin(id)
	return true


## Держать дистанцию: ближе keep_min — пятиться, дальше keep_max — подойти, между — переступать вбок.
func _keep(dt: float, dist: float) -> void:
	var to := e.target.global_position - e.global_position
	to.y = 0.0
	var want := Vector3.ZERO
	if dist < float(cfg.get("keep_min", 6.0)):
		want = e._avoid(-to.normalized()) * float(e.d.get("walk_speed", 2.0))
	elif dist > float(cfg.get("keep_max", 11.0)):
		want = e._avoid(to.normalized()) * float(e.d.get("run_speed", 3.4))
	else:
		want = e._avoid(to.normalized().cross(Vector3.UP) * e._circle_dir) * float(e.d.get("walk_speed", 2.0)) * 0.6
	e._steer(want, dt)
	e.view.play("Walk" if want.length() > 0.3 else "Idle", 0.2, 0.8)


func draw(dt: float) -> bool:
	e._slow(dt)
	e._face_player(dt, 6.0)
	var c: Dictionary = cfg.get(action, {})
	var cast := float(c.get("cast", 0.6))
	if e.state_time > 0.35:
		e.view.play(str(c.get("hold_clip", "Spellcasting")), 0.15)
	if e.state_time < cast:
		return true
	casts[action] = int(casts.get(action, 0)) + 1
	match action:
		"teleport":
			_teleport()
		"shield":
			shield_left = int(c.get("hits", 2))
			_shield_t = float(c.get("sec", 6.0))
			_bubble.visible = true
			_bubble.scale = Vector3.ZERO
			var tw := _bubble.create_tween()
			tw.tween_property(_bubble, "scale", Vector3(0.9, 1.25, 0.9) * e._height * 0.62, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			Audio.play_at("ward", e.global_position, -2.0, 0.9)
		"zone":
			var at := _zone_at
			var delay := float(c.get("delay", 1.1))
			var blast: Dictionary = c.get("blast", {})
			var lvl := e.get_parent()
			e.get_tree().create_timer(delay, false).timeout.connect(func() -> void:
				if is_instance_valid(lvl):
					Explosion.blast(lvl, at + Vector3.UP * 0.2, blast, e if is_instance_valid(e) else null))
		"orbs":
			_orbs(c)
	cd[action] = float(c.get("cooldown", 4.0))
	e._go(Enemy.S.RECOVER)
	e.view.play_from(str(c.get("release_clip", "Spellcast_Shoot")), 0.0, 1.0, 0.05)
	return true


## Круг рун на земле: кольцо рисуется и сжимается к центру за sec — где стоять нельзя.
func _rune(at: Vector3, r: float, sec: float) -> void:
	var col := Color(0.7, 0.45, 1.0)
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.9
	tm.outer_radius = 1.0
	tm.rings = 40
	tm.ring_segments = 4
	mi.mesh = tm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(col, 0.0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = "Руны"
	mi.add_to_group("rune_zone")
	Fx._place(e.get_parent(), mi)
	mi.global_position = at + Vector3.UP * 0.06
	mi.scale = Vector3(r, 0.2, r)
	var inner := mi.duplicate() as MeshInstance3D
	inner.remove_from_group("rune_zone")
	var im := m.duplicate() as StandardMaterial3D
	inner.material_override = im
	mi.add_child(inner)
	inner.scale = Vector3(1.0, 1.0, 1.0)
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(m, "albedo_color", Color(col, 0.95), sec * 0.3)
	tw.tween_property(im, "albedo_color", Color(col.lightened(0.4), 0.9), sec * 0.3)
	tw.tween_property(inner, "scale", Vector3(0.05, 1.0, 0.05), sec).set_trans(Tween.TRANS_LINEAR)
	tw.chain().tween_callback(mi.queue_free)


func _teleport() -> void:
	if e.target == null:
		return
	var hero := e.target.global_position
	var cands: Array = []
	var want := float(cfg.get("teleport_want", 10.0))
	var lvl := level()
	for i in 12:
		var a := TAU * i / 12.0 + randf() * 0.3
		for rr in [want - 2.0, want, want + 2.0]:
			var p: Vector3 = hero + Vector3(cos(a), 0.0, sin(a)) * float(rr)
			if lvl != null:
				var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 6.0, p - Vector3.UP * 10.0, Player.LAYER_WORLD)
				var h := e.get_world_3d().direct_space_state.intersect_ray(q)
				if h.is_empty():
					continue
				p = h["position"]
				if absf(p.y - e.global_position.y) > 3.0:
					continue
			if Sight.clear(e.get_world_3d(), p + Vector3.UP * 1.4, hero + Vector3.UP * 1.2, [e, e.target]):
				cands.append(p)
	var spot := ArchetypeRules.teleport_spot(cands, hero, safe_zones(), cfg)
	if spot == Vector3.INF:
		return
	_puff(e.global_position)
	e.global_position = spot + Vector3.UP * 0.05
	e.reset_physics_interpolation()
	e.velocity = Vector3.ZERO
	_puff(spot)
	Audio.play_at("teleport", spot, -2.0)


func _puff(at: Vector3) -> void:
	var p := Fx._burst(e.get_parent(), at + Vector3.UP * e._height * 0.5, 22, 0.7, 3.0, 0.6,
		Color(0.6, 0.4, 1.0, 0.9), Color(0.25, 0.15, 0.4, 0.0), 0.3, false)
	p.gravity = Vector3(0, 1.5, 0)
	Explosion.ring(e.get_parent(), at + Vector3.UP * 0.1, 1.6, Color(0.7, 0.45, 1.0), 0.35)


func _orbs(c: Dictionary) -> void:
	var n := int(c.get("count", 3))
	var spread := deg_to_rad(float(c.get("spread_deg", 30.0)))
	var from := e.global_position + Vector3.UP * e._height * 0.8 + e.forward_dir() * 0.6
	var dir := (hero_chest() - from).normalized()
	for i in n:
		var a := 0.0 if n == 1 else lerpf(-spread, spread, float(i) / (n - 1))
		var o := Arrow.new()
		o.style = c.get("bolt", {"color": "#b070ff", "size": 0.22})
		o.homing = float(c.get("homing", 1.4))
		e.get_parent().add_child(o)
		o.launch(e, from, dir.rotated(Vector3.UP, a) * float(c.get("speed", 8.0)), int(c.get("damage", 1)), float(c.get("knockback", 2.5)))
	Audio.play_at("magic_shadow", from, -2.0, 0.9)


func on_hit(hit: Dictionary) -> String:
	if shield_left <= 0:
		return ""
	var kind := str(hit.get("kind", ""))
	var src := hit.get("source") as Node3D
	var behind := bool(hit.get("from_behind", false))
	var blocks: Array = cfg.get("shield", {}).get("blocks", ["light1", "light2", "light3", "counter", "dagger", "deflect"])
	if not behind and is_instance_valid(src):
		var to := src.global_position - e.global_position
		to.y = 0.0
		behind = to.length() > 0.1 and e.forward_dir().angle_to(to.normalized()) > deg_to_rad(110.0)
	if kind == "script":
		return ""             # проверки сценариев: удар проходит, щит стоит
	if behind or not kind in blocks:
		_break_shield(true)
		return ""             # удар со спины, тяжёлый, с прыжка, взрыв, магия — ломают щит и проходят
	shield_left -= 1
	Fx.spark(e.get_parent(), hit.get("pos", e.global_position + Vector3.UP), "block")
	_bmat.albedo_color = Color(0.9, 0.8, 1.0, 0.6)
	Audio.play_at("hit_ice", e.global_position, -4.0, 1.4)
	Fx.float_text(e.get_parent(), e.global_position + Vector3.UP * (e._height + 0.5), "щит", Color(0.75, 0.6, 1.0))
	if shield_left <= 0:
		_break_shield(true)
	return "ignored"


func _break_shield(loud: bool) -> void:
	shield_left = 0
	_bubble.visible = false
	if loud:
		Fx._burst(e.get_parent(), e.global_position + Vector3.UP * e._height * 0.55, 26, 0.5, 5.0, 0.6,
			Color(0.8, 0.7, 1.0, 1.0), Color(0.5, 0.3, 1.0, 0.0), 0.08)
		Audio.play_at("break_glass", e.global_position, -2.0, 1.2)


func on_die() -> void:
	_break_shield(false)


func debug() -> Dictionary:
	return {"brain": "mage", "action": action, "shield": shield_left, "casts": casts.duplicate(),
		"cast_zone": int(casts.get("zone", 0)), "cast_orbs": int(casts.get("orbs", 0)),
		"cast_shield": int(casts.get("shield", 0)), "cast_teleport": int(casts.get("teleport", 0)),
		"cast_total": int(casts.values().reduce(func(a, b): return a + int(b), 0)),
		"cd": {"teleport": snappedf(cd["teleport"], 0.1), "zone": snappedf(cd["zone"], 0.1), "orbs": snappedf(cd["orbs"], 0.1)}}
