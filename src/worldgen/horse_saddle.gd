class_name HorseSaddle
extends Interactable
## Точка взаимодействия на лошади (E): пока лошадь ничья — купить, своя — сесть. Форм столкновения нет.

var horse: Horse


func _ready() -> void:
	reach = 2.4
	use_time = 0.0


func can_interact(_p: Player) -> bool:
	return horse != null and horse.rider == null


func interact(p: Player) -> void:
	horse.use_by(p)


func _process(_dt: float) -> void:
	if horse == null:
		return
	prompt = "Сесть на лошадь" if horse.is_owned() else "Купить лошадь — %d монет" % int(horse.cfg.get("price", 120))
