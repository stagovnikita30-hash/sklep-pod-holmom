class_name Spinner
extends Node3D
## Крутит узел вокруг своей оси (крылья мельницы). speed — радиан в секунду.

@export var axis := Vector3(0, 0, 1)
@export var speed := 0.5


func _process(dt: float) -> void:
	rotate_object_local(axis.normalized(), speed * dt)
