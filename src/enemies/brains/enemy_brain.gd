class_name EnemyBrain
extends Node3D
## Сменный «мозг» врага (COMBAT_AND_AI.md §5): общий Enemy даёт тело, здоровье, стойкость, удары по герою, обход
## препятствий и смерть; мозг решает, куда идти и что делать в бою. Подключается полем "brain" в data/combat.json:
##   marksman — арбалетчик (укрытия, лазер прицела, баллистический болт); mage — колдун (телепорт, щит, круги, сферы).
## Без поля — как раньше (мечник/лучник). Мозг — дочерний узел врага, уходит вместе с ним.

var e: Enemy
var cfg := {}


static func make(id: String, enemy: Enemy) -> EnemyBrain:
	var b: EnemyBrain = null
	match id:
		"marksman":
			b = MarksmanBrain.new()
		"mage":
			b = MageBrain.new()
	if b == null:
		push_warning("EnemyBrain: нет мозга %s" % id)
		return null
	b.name = "Мозг"
	b.e = enemy
	b.cfg = enemy.d.get(id, {})
	enemy.add_child(b)
	b._ready_brain()
	return b


func _ready_brain() -> void:
	pass


## Бой (CHASE/CIRCLE): true — мозг сам управлял движением в этом кадре.
func engage(_dt: float) -> bool:
	return false


## Подготовка выстрела/заклинания (DRAW): true — мозг ведёт сам.
func draw(_dt: float) -> bool:
	return false


## Сценарии: начать приём id сейчас (у колдуна — teleport/shield/zone/orbs, у стрелка — выстрел). true — начал.
func force(_id: String) -> bool:
	return false


## Удар по врагу до урона: "" — обычная обработка; иначе ответ удара ("ignored" — погашено).
func on_hit(_hit: Dictionary) -> String:
	return ""


func on_die() -> void:
	pass


func debug() -> Dictionary:
	return {}


func level() -> Level:
	return e.get_parent() as Level


## Зоны безопасности уровня (куда враги не телепортируются и не заходят), если уровень их знает.
func safe_zones() -> Array:
	var lvl := level()
	if lvl == null:
		return []
	var z = lvl.get("safe_zones")
	return z if z is Array else []


func hero_chest() -> Vector3:
	return e.target.global_position + Vector3.UP * 1.15 if e.target != null else e.global_position
