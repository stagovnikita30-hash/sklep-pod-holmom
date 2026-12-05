class_name OatBin
extends Interactable
## Ларь с овсом у конюшни (E): мера овса за feed_price монет, с собой не больше feed_carry_max.
## Минимальный узел покупки по заданию этапа 5 — не лавка (лавки — свой этап).

var cfg: Dictionary = {}


func setup(c: Dictionary) -> OatBin:
	cfg = c
	name = "ЛарьСОвсом"
	reach = 2.2
	use_time = 0.4
	prompt = "Купить меру овса — %d монет" % int(cfg.get("feed_price", 45))
	var oid := str(ModelFit.cfg().get("oat_bin", ""))
	if oid != "" and ModelOverrides.has(oid):         # своя модель ларя с мешком (этап 9)
		var inst := ModelOverrides.instance(oid)
		add_child(inst)
		BuildingKit.set_vis(inst, float(ModelFit.cfg().get("vis_prop", 120.0)))
		BuildingKit.no_shadow(inst)
	else:
		var kit := MeshKit.new()
		kit.cube(Vector3(0, 0.45, 0), Vector3(1.3, 0.9, 0.8), Color(0.42, 0.30, 0.18))
		kit.cube(Vector3(0, 0.93, 0), Vector3(1.4, 0.08, 0.9), Color(0.30, 0.21, 0.13))
		kit.cube(Vector3(0, 0.92, 0), Vector3(1.1, 0.06, 0.6), Color(0.80, 0.70, 0.42))
		kit.cube(Vector3(-0.9, 0.3, 0.1), Vector3(0.5, 0.6, 0.5), Color(0.62, 0.50, 0.30))       # мешок
		add_child(kit.instance("Вид"))
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.4, 0.95, 0.9)
	cs.shape = bs
	cs.position = Vector3(0, 0.47, 0)
	add_child(cs)
	var lb := Label3D.new()
	lb.text = "Овёс — %d" % int(cfg.get("feed_price", 45))
	lb.font_size = 48
	lb.pixel_size = 0.006
	lb.outline_size = 10
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.position = Vector3(0, 1.5, 0)
	lb.visibility_range_end = 30.0
	add_child(lb)
	return self


func interact(_p: Player) -> void:
	var r := HorseRules.buy_feed(Game.item_count("coin"), Game.item_count("horse_feed"), cfg)
	if not r["ok"]:
		Game.toast.emit(HorseRules.reason_text(r["reason"], cfg))
		return
	Game.use_item("coin", int(cfg.get("feed_price", 45)))
	Game.add_item("horse_feed", 1)
	Game.toast.emit("Мера овса: %d из %d. Верхом G — покормить" % [Game.item_count("horse_feed"), int(cfg.get("feed_carry_max", 3))])
