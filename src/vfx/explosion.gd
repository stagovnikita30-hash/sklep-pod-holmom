class_name Explosion
extends RefCounted
## Взрыв (COMBAT_AND_AI.md §4.2): пороховая бочка, магический круг колдуна, удар босса. Всё своё, с нуля:
## вспышка света, огненный шар (растущая светящаяся сфера), ударное кольцо по земле, обломки и искры, дым,
## тёмное пятно гари на 10 с, толчок камеры (Fx.impulse) и тряска по расстоянию.
## Урон: полный ближе inner, к radius — ноль; стены гасят (Sight). Соседние бочки взрываются цепочкой,
## горючее загорается, цепи в подземельях раскачиваются. Каждый узел эффекта удаляет себя сам.

## Взрыв в точке pos. cfg — {radius, inner, damage, poise, knockback, flavor: fire|arcane|blood, hurt_player, impulse}.
## source — кто взорвал (для урона по герою). Ответ — сколько целей задело.
static func blast(parent: Node, pos: Vector3, cfg: Dictionary, source: Node3D = null) -> int:
	if parent == null or not parent.is_inside_tree():
		return 0
	var tree := parent.get_tree()
	var r := float(cfg.get("radius", 3.5))
	var flavor := str(cfg.get("flavor", "fire"))
	var col := _color(flavor)
	_visuals(parent, pos, r, col, flavor, cfg)
	var hit := 0
	var world := (parent as Node3D).get_world_3d() if parent is Node3D else null
	for n in tree.get_nodes_in_group("hurtable"):
		var node := n as Node3D
		if node == null or node == source or not node.has_method("hurtbox"):
			continue
		var hb: Dictionary = node.call("hurtbox")
		var c: Vector3 = (hb["base"] as Vector3) + Vector3.UP * float(hb["height"]) * 0.5
		var d := c.distance_to(pos)
		var k := falloff(d, float(cfg.get("inner", r * 0.4)), r)
		if k <= 0.0:
			continue
		if world != null and not Sight.clear(world, pos + Vector3.UP * 0.4, c, [node]):
			continue
		if node.has_method("arm_fuse"):
			node.call("arm_fuse", float(cfg.get("chain_delay", 0.22)))   # бочка рядом — тоже рванёт, чуть позже
			continue
		var res := str(node.call("take_hit", {"source": source, "damage": maxi(1, int(round(float(cfg.get("damage", 3)) * k))),
			"poise": float(cfg.get("poise", 4.0)) * k, "knockback": float(cfg.get("knockback", 8.0)) * k, "kind": "blast_" + flavor,
			"pos": c, "from_behind": false, "bounces": 0}))
		if res != "ignored":
			hit += 1
	for n in tree.get_nodes_in_group("flammable"):
		var f := n as Node3D
		if f != null and f.global_position.distance_to(pos) < r and f.has_method("ignite"):
			f.call("ignite")
	if bool(cfg.get("hurt_player", true)):
		var p := tree.get_first_node_in_group("player") as Player
		if p != null:
			var pc := p.global_position + Vector3.UP * 1.0
			var k := falloff(pc.distance_to(pos), float(cfg.get("inner", r * 0.4)), r)
			if k > 0.0 and (world == null or Sight.clear(world, pos + Vector3.UP * 0.4, pc, [p])):
				p.receive_hit({"source": source if is_instance_valid(source) else null, "damage": maxi(1, int(round(float(cfg.get("player_damage", 2)) * k))),
					"knockback": float(cfg.get("knockback", 8.0)) * k, "kind": "blast", "pos": pos,
					"unparryable": true, "unblockable": bool(cfg.get("unblockable", false))})
	SwingingChain.blast_at(tree, pos, r * 1.6, 3.0)
	Trace.line("explosion %s r=%.1f hits=%d" % [flavor, r, hit])
	return hit


## Доля урона на расстоянии d: 1 ближе inner, линейно к 0 на r.
static func falloff(d: float, inner: float, r: float) -> float:
	if d >= r:
		return 0.0
	if d <= inner:
		return 1.0
	return 1.0 - (d - inner) / maxf(0.01, r - inner)


static func _color(flavor: String) -> Color:
	match flavor:
		"arcane":
			return Color(0.72, 0.45, 1.0)
		"blood":
			return Color(1.0, 0.22, 0.28)
	return Color(1.0, 0.62, 0.25)


static func _visuals(parent: Node, pos: Vector3, r: float, col: Color, flavor: String, cfg: Dictionary) -> void:
	# вспышка
	var l := OmniLight3D.new()
	l.light_bake_mode = Light3D.BAKE_DISABLED
	l.light_color = col.lightened(0.2)
	l.light_energy = 9.0
	l.omni_range = r * 3.0
	parent.add_child(l)
	l.global_position = pos + Vector3.UP * 0.8
	var tl := l.create_tween()
	tl.tween_property(l, "light_energy", 0.0, 0.35)
	tl.tween_callback(l.queue_free)
	# огненный шар
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 20
	sm.rings = 10
	ball.mesh = sm
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bm.albedo_color = Color(col.lightened(0.35), 0.9)
	ball.material_override = bm
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ball.scale = Vector3.ONE * 0.2
	Fx._place(parent, ball)
	ball.global_position = pos + Vector3.UP * 0.6
	var tb := ball.create_tween().set_parallel(true)
	tb.tween_property(ball, "scale", Vector3.ONE * r * 0.75, 0.22).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tb.tween_property(bm, "albedo_color", Color(col.darkened(0.3), 0.0), 0.45).set_delay(0.08)
	tb.chain().tween_callback(ball.queue_free)
	ring(parent, pos + Vector3.UP * 0.08, r * 1.5, col, 0.45)
	# обломки и искры
	var deb := Fx._burst(parent, pos + Vector3.UP * 0.5, int(cfg.get("debris", 26)), 1.1, 9.0, 0.6,
		Color(0.25, 0.2, 0.16) if flavor == "fire" else col.darkened(0.4), Color(0.15, 0.12, 0.1, 0.0), 0.16, false)
	deb.gravity = Vector3(0, -16.0, 0)
	var sp := Fx._burst(parent, pos + Vector3.UP * 0.6, 30, 0.6, 11.0, 0.4, col.lightened(0.4), Color(col, 0.0), 0.07)
	sp.gravity = Vector3(0, -6.0, 0)
	# дым
	var smoke := Fx._burst(parent, pos + Vector3.UP * 0.9, 18, 2.6, 2.0, 1.2, Color(0.25, 0.23, 0.22, 0.6),
		Color(0.35, 0.34, 0.33, 0.0), r * 0.55, false)
	smoke.gravity = Vector3(0, 1.4, 0)
	smoke.damping_min = 1.0
	smoke.damping_max = 2.5
	scorch(parent, pos, r * 0.7, float(cfg.get("scorch_sec", 10.0)))
	# камера: толчок и тряска по расстоянию
	Fx.impulse(pos, float(cfg.get("impulse", 1.0)), r * 4.0)
	var cam := parent.get_viewport().get_camera_3d() if parent.get_viewport() != null else null
	if cam != null:
		Fx.shake(clampf(1.0 - cam.global_position.distance_to(pos) / (r * 5.0), 0.0, 1.0) * float(cfg.get("trauma", 0.7)))
	Audio.play_at(str(cfg.get("sound", "explosion")), pos, float(cfg.get("sound_db", 0.0)), randf_range(0.9, 1.05))


## Ударное кольцо по земле: плоское кольцо растёт до r и гаснет за sec.
static func ring(parent: Node, pos: Vector3, r: float, col: Color, sec: float) -> void:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.86
	tm.outer_radius = 1.0
	tm.rings = 40
	tm.ring_segments = 6
	mi.mesh = tm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(col.lightened(0.3), 0.85)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3(0.3, 0.12, 0.3)
	Fx._place(parent, mi)
	mi.global_position = pos
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(r, 0.25, r), sec).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color", Color(col, 0.0), sec)
	tw.chain().tween_callback(mi.queue_free)


static var _scorch_tex: GradientTexture2D


## Пятно гари на земле: тёмный круг с мягким краем, через sec медленно тает.
static func scorch(parent: Node, pos: Vector3, r: float, sec: float) -> void:
	if _scorch_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(0.03, 0.025, 0.02, 0.85))
		g.set_color(1, Color(0.05, 0.04, 0.03, 0.0))
		g.add_point(0.55, Color(0.06, 0.045, 0.03, 0.6))
		_scorch_tex = GradientTexture2D.new()
		_scorch_tex.gradient = g
		_scorch_tex.fill = GradientTexture2D.FILL_RADIAL
		_scorch_tex.fill_from = Vector2(0.5, 0.5)
		_scorch_tex.fill_to = Vector2(1.0, 0.5)
		_scorch_tex.width = 128
		_scorch_tex.height = 128
	var d := Decal.new()
	d.texture_albedo = _scorch_tex
	d.size = Vector3(r * 2.0, 2.0, r * 2.0)
	d.cull_mask = 1
	d.upper_fade = 0.3
	d.lower_fade = 0.3
	parent.add_child(d)
	d.global_position = pos
	d.add_to_group("scorch")
	var tw := d.create_tween()
	tw.tween_interval(sec)
	tw.tween_property(d, "modulate:a", 0.0, 2.0)
	tw.tween_callback(d.queue_free)
