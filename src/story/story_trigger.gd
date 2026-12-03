@tool
class_name StoryTrigger
extends Area3D
## Сюжетная точка, которую ставят руками в сцене (редактор Godot): герой входит в объём — срабатывает.
## Два режима:
##   trigger_id — узел шлёт событие {"on": "signal", "arg": trigger_id}, а что делать, пишется в data/story/triggers.json
##     триггером с "on": "signal", "arg": "<trigger_id>" (условия, варианты реплик, задержка — там);
##   или прямо в узле: lines (id реплик из data/dialogue/lines.json), quest/quest_stage, flag — без записи в данных.
## Однократность — флаг story_<имя узла или trigger_id> в Game (сохраняется), если once.
## Нужен уровень со StoryDirector (создаётся в Level.add_player).

@export var trigger_id := ""
@export var lines: PackedStringArray = []
@export var pick_one := false
@export var quest := ""
@export var quest_stage := 0
@export var flag := ""
@export var condition := ""          ## условие как в разговорах: {quest.bell} == 1
@export var once := true
@export var radius := 4.0:
	set(v):
		radius = v
		_shape()


func _ready() -> void:
	_shape()
	if Engine.is_editor_hint():
		return
	collision_layer = 0
	collision_mask = 0xFFFFFFFF
	monitoring = true
	body_entered.connect(_on_body)


func _shape() -> void:
	var cs := get_node_or_null("Shape") as CollisionShape3D
	if cs == null:
		cs = CollisionShape3D.new()
		cs.name = "Shape"
		add_child(cs)
	var s := cs.shape as SphereShape3D
	if s == null:
		s = SphereShape3D.new()
		cs.shape = s
	s.radius = radius


func key() -> String:
	return trigger_id if trigger_id != "" else str(name)


## Действия узла в формате триггера (StoryRules): реплики, этап задания, флаг.
func actions() -> Array:
	var out: Array = []
	if not lines.is_empty():
		out.append({"say_one" if pick_one else "say": Array(lines)})
	if quest != "" and quest_stage > 0:
		out.append({"quest": [quest, quest_stage]})
	if flag != "":
		out.append({"flag": flag})
	return out


func _on_body(body: Node) -> void:
	if not body is Player:
		return
	var d := get_tree().get_first_node_in_group(StoryDirector.GROUP) as StoryDirector
	if d == null:
		return
	if once and Game.has_flag("story_" + key()):
		return
	if not Dtl.check(condition, DialogueVars.get_var):
		return
	if once:
		Game.flags["story_" + key()] = true
	if trigger_id != "":
		d.event({"on": "signal", "arg": trigger_id})
	var acts := actions()
	if not acts.is_empty():
		d.run({"id": key(), "do": acts})
