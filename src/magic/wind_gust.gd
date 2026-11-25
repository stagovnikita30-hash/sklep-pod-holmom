class_name WindGust
extends RefCounted
## Порыв ветра: мгновенный конус перед героем. Отбрасывает врагов (сбивает равновесие), толкает блоки,
## гасит факелы (группа windable — метод on_wind), относит стрелы.


static func cast(caster: Node3D, origin: Vector3, forward: Vector3, spell: Dictionary) -> int:
	var rng := float(spell.get("range", 6.5))
	var half := float(spell.get("half_angle", 38.0))
	var push := float(spell.get("push", 10.0))
	var hits := 0
	for n in caster.get_tree().get_nodes_in_group("hurtable"):
		var node := n as Node3D
		if node == null or node == caster or not node.has_method("hurtbox"):
			continue
		var hb: Dictionary = node.call("hurtbox")
		var mid: Vector3 = hb["base"]
		if SpellRules.in_cone(origin, forward, mid, rng, half) and Sight.reaches(origin + Vector3.UP * 1.0, node, caster):
			node.call("take_hit", {"source": caster, "damage": int(spell.get("damage", 0)), "poise": float(spell.get("poise", 3)),
				"knockback": push, "kind": "wind", "pos": mid + Vector3.UP * float(hb["height"]) * 0.6})
			hits += 1
	for n in caster.get_tree().get_nodes_in_group("windable"):
		var w := n as Node3D
		if w != null and w.has_method("on_wind") and SpellRules.in_cone(origin, forward, w.global_position, rng, half) \
				and Sight.clear(caster.get_world_3d(), origin + Vector3.UP * 1.0, w.global_position + Vector3.UP * 0.6, [w, caster]):
			w.call("on_wind", forward, push)
	Fx.gust(caster.get_parent(), origin + Vector3.UP * 1.0, atan2(-forward.x, -forward.z), rng)
	Audio.play_at("magic_wind", origin, -2.0, randf_range(0.95, 1.1))
	return hits
