class_name VampireCast
extends Node3D
## Каст вампиризма (COMBAT_AND_AI.md §5.4) — общий компонент, не код одного босса: любой враг с ударом
## "type": "vampire" в data/combat.json получает его. Враг стоит (у якоря-алтаря, если он задан), перед ним —
## щит крови, к герою тянется пульсирующая нить; правила — VampireRules (лечение врага, сток с героя по тикам).
## Удар спереди щит гасит; сорвать каст можно только попаданием в спину отскочившим снарядом (рикошет кинжала).
## Сорван — враг оглушён надолго (окно уязвимости), сигнал broken. Закончился сам — враг вылечился, сигнал finished.

signal broken
signal finished

var owner_enemy: Enemy
var atk := {}
var active := false
var t := 0.0
var healed := 0.0
var drained := 0
var _heal_frac := 0.0
var _flash := 0.0               # вспышка щита от погашенного удара
var _shield: MeshInstance3D
var _smat: StandardMaterial3D
var _tether: MeshInstance3D
var _tmat: StandardMaterial3D
var _flow: CPUParticles3D
var _aura: CPUParticles3D


func setup(e: Enemy) -> VampireCast:
	owner_enemy = e
	name = "Вампиризм"
	e.add_child(self)
	_build()
	return self


func _build() -> void:
	var h := owner_enemy._height
	# щит крови: выпуклая «линза» перед грудью — полусфера, приплюснутая по глубине
	_shield = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.is_hemisphere = true
	sm.radial_segments = 24
	sm.rings = 8
	_shield.mesh = sm
	_smat = StandardMaterial3D.new()
	_smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_smat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_smat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_smat.albedo_color = Color(1.0, 0.12, 0.18, 0.12)
	_shield.material_override = _smat
	_shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shield.rotation_degrees.x = -90.0          # купол смотрит вперёд (−Z модели — взгляд врага)
	_shield.scale = Vector3(h * 0.36, h * 0.16, h * 0.4)
	_shield.position = Vector3(0, h * 0.55, -h * 0.18)
	_shield.visible = false
	add_child(_shield)
	# нить к герою
	_tether = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.035
	cm.bottom_radius = 0.06
	cm.height = 1.0
	cm.radial_segments = 6
	cm.rings = 1
	_tether.mesh = cm
	_tmat = StandardMaterial3D.new()
	_tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_tmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_tmat.albedo_color = Color(1.0, 0.1, 0.2, 0.6)
	_tether.material_override = _tmat
	_tether.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tether.top_level = true
	_tether.visible = false
	add_child(_tether)
	# капли крови текут по нити от героя к врагу
	_flow = CPUParticles3D.new()
	_flow.emitting = false
	_flow.amount = 40
	_flow.lifetime = 0.6
	_flow.local_coords = false
	_flow.direction = Vector3.ZERO
	_flow.spread = 10.0
	_flow.gravity = Vector3.ZERO
	_flow.scale_amount_min = 0.05
	_flow.scale_amount_max = 0.1
	_flow.color_ramp = Fx._ramp(Color(1.0, 0.2, 0.25, 1.0), Color(0.6, 0.0, 0.05, 0.0))
	_flow.mesh = Fx._quad(Color(1.0, 0.2, 0.25))
	_flow.top_level = true
	add_child(_flow)
	# аура вокруг врага, пока кастует
	_aura = CPUParticles3D.new()
	_aura.emitting = false
	_aura.amount = 30
	_aura.lifetime = 1.0
	_aura.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_aura.emission_ring_axis = Vector3.UP
	_aura.emission_ring_radius = h * 0.45
	_aura.emission_ring_inner_radius = h * 0.3
	_aura.emission_ring_height = 0.1
	_aura.direction = Vector3.UP
	_aura.initial_velocity_min = 0.8
	_aura.initial_velocity_max = 1.8
	_aura.gravity = Vector3(0, 0.6, 0)
	_aura.scale_amount_min = 0.05
	_aura.scale_amount_max = 0.12
	_aura.color_ramp = Fx._ramp(Color(1.0, 0.15, 0.2, 0.9), Color(0.4, 0.0, 0.05, 0.0))
	_aura.mesh = Fx._quad(Color(1.0, 0.15, 0.2))
	add_child(_aura)


func start(a: Dictionary) -> void:
	atk = a
	active = true
	t = 0.0
	healed = 0.0
	drained = 0
	_shield.visible = true
	_shield.scale = Vector3.ZERO
	var h := owner_enemy._height
	var tw := _shield.create_tween()
	tw.tween_property(_shield, "scale", Vector3(h * 0.36, h * 0.16, h * 0.4), 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_aura.emitting = true
	Audio.play_at("magic_shadow", owner_enemy.global_position, 0.0, 0.6)
	Trace.line("vampire cast start")


## Шаг каста: dt. Ответ — true, пока идёт.
func step(dt: float) -> bool:
	if not active:
		return false
	var e := owner_enemy
	var hero := e.target
	var t0 := t
	t += dt
	var in_range := false
	if hero != null and hero.state != Player.State.DEAD:
		var dist := e._player_dist()
		in_range = VampireRules.in_range(dist, e._sees_player(), atk)
	var r := VampireRules.tick(t0, t, atk, in_range)
	_heal_frac += float(r["heal"])
	var whole := int(floor(_heal_frac))
	if whole > 0 and e.hp < e.max_hp:
		_heal_frac -= whole
		e.hp = mini(e.max_hp, e.hp + whole)
		healed += whole
	if int(r["drain"]) > 0 and hero != null:
		hero.drain(int(r["drain"]), e)
		drained += int(r["drain"])
	_draw_tether(in_range)
	_flash = maxf(0.0, _flash - dt * 2.5)
	_smat.albedo_color = Color(1.0, 0.12, 0.18, 0.1 + 0.05 * sin(t * 9.0)).lerp(Color(1.0, 0.6, 0.6, 0.5), _flash)
	if t >= float(atk.get("cast_sec", 5.0)):
		_end()
		finished.emit()
		return false
	return true


func _draw_tether(on: bool) -> void:
	var e := owner_enemy
	if not on or e.target == null:
		_tether.visible = false
		_flow.emitting = false
		return
	var from := e.global_position + Vector3.UP * e._height * 0.6
	var to := e.target.global_position + Vector3.UP * 1.1
	var len := from.distance_to(to)
	var y := (from - to).normalized()
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	_tether.global_transform = Transform3D(Basis(x, y * len, x.cross(y)), (from + to) * 0.5)
	_tether.visible = true
	_tmat.albedo_color.a = 0.45 + 0.25 * sin(t * 14.0)
	# частицы рождаются у героя и летят к врагу
	_flow.global_position = to
	var v := (from - to) / maxf(0.1, _flow.lifetime)
	_flow.direction = v.normalized()
	_flow.initial_velocity_min = v.length() * 0.9
	_flow.initial_velocity_max = v.length() * 1.05
	_flow.emitting = true


## Попадание во время каста: сорвано (ответ true) или погашено щитом.
func on_hit(hit: Dictionary) -> bool:
	if VampireRules.interrupts(hit, atk):
		_end()
		var e := owner_enemy
		Fx._burst(e.get_parent(), e.global_position + Vector3.UP * e._height * 0.6, 40, 0.8, 6.0, 0.8,
			Color(1.0, 0.25, 0.3, 1.0), Color(0.5, 0.0, 0.05, 0.0), 0.12)
		Explosion.ring(e.get_parent(), e.global_position + Vector3.UP * 0.1, 4.0, Color(1.0, 0.2, 0.25), 0.5)
		Audio.play_at("break_glass", e.global_position, 2.0, 0.6)
		Fx.float_text(e.get_parent(), e.global_position + Vector3.UP * (e._height + 0.7), "каст сорван!", Color(1.0, 0.85, 0.4))
		Trace.line("vampire cast broken (bounces %d)" % int(hit.get("bounces", 0)))
		broken.emit()
		return true
	var e2 := owner_enemy
	Fx.spark(e2.get_parent(), hit.get("pos", e2.global_position + Vector3.UP * e2._height * 0.6), "block")
	_flash = 1.0
	Audio.play_at("hit_water", e2.global_position, -2.0, 0.5)
	if e2.get_parent() is Level:
		(e2.get_parent() as Level).tip("vampire")
	return false


func _end() -> void:
	active = false
	_shield.visible = false
	_tether.visible = false
	_flow.emitting = false
	_aura.emitting = false


func debug() -> Dictionary:
	return {"casting": active, "cast_t": snappedf(t, 0.01), "healed": healed, "drained": drained}
