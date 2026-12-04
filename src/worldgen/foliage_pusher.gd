class_name FoliagePusher
extends Node3D
## «Толкатель» травы (FOLIAGE_AND_AMBIENCE.md §4): добавь этот узел ребёнком к любой движущейся штуке — тележке,
## жителю, врагу, лодке у берега — и она будет приминать траву и кусты. Герой и лошадь подключены без него
## (FoliageSystem читает их состояние сам). Положение берётся у самого узла: ставь его туда, где колесо/ноги.

## Радиус пятна, м, и сила (1 — трава ложится почти полностью; больше — дольше не поднимается).
@export_range(0.1, 6.0, 0.05) var radius := 0.9
@export_range(0.0, 2.0, 0.05) var strength := 1.0
## Приминать и стоя (иначе стоящий толкатель слабее).
@export var always := false

var speed := 0.0                    # считает FoliageSystem по смещению за кадр
var move := Vector2.ZERO
var last := Vector3.INF


func _enter_tree() -> void:
	add_to_group("foliage_pushers")
