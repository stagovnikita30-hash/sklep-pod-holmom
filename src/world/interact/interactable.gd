class_name Interactable
extends StaticBody3D
## Предмет мира, с которым герой взаимодействует по E: сундук, рычаг, табличка, дверь с ключом.
## Потомок переопределяет can_interact и interact; подсказка — prompt; reach — расстояние (м).

var prompt := "Взаимодействовать"
var reach := 1.9
var use_time := 0.5          # сколько герой тянется к предмету (0 — сразу, без движения)


func _init() -> void:
	collision_layer = Player.LAYER_WORLD
	collision_mask = 0


func _enter_tree() -> void:
	add_to_group("interactable")


func can_interact(_p: Player) -> bool:
	return true


func interact(_p: Player) -> void:
	pass
