class_name InputSetup
extends RefCounted
## Действия ввода задаются кодом (а не правкой project.godot): так их легко проверить и переназначить.
## Клавиши — по физическому положению (WASD работает и в русской раскладке).

const KEYS := {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"sprint": [KEY_SHIFT],
	"roll": [KEY_SPACE],
	"jump": [KEY_C],          # прыжок (CHARACTER_PIPELINE.md §4; перенос на пробел — вопрос капитану)
	"dash": [KEY_R],          # уклон-рывок
	"lock": [KEY_TAB],
	"grab": [KEY_F],
	"interact": [KEY_E],
	"spell_1": [KEY_1],
	"spell_2": [KEY_2],
	"spell_3": [KEY_3],
	"spell_4": [KEY_4],
	"spell_5": [KEY_5],
	"potion": [KEY_Q],
	"feed": [KEY_G],          # покормить лошадь верхом (этап 5, WORLD_GEN_PLAN.md §7)
	"throw": [KEY_V],         # метательный кинжал: держать — прицел с рикошетом, отпустить — бросок (COMBAT_AND_AI.md §6)
}
const MOUSE := {
	"attack": MOUSE_BUTTON_LEFT,
	"block": MOUSE_BUTTON_RIGHT,
	"lock": MOUSE_BUTTON_MIDDLE,
}
const PAD_BUTTONS := {
	"roll": JOY_BUTTON_A,
	"attack": JOY_BUTTON_X,
	"interact": JOY_BUTTON_Y,
	"grab": JOY_BUTTON_B,
	"lock": JOY_BUTTON_RIGHT_SHOULDER,
	"sprint": JOY_BUTTON_LEFT_STICK,
	"jump": JOY_BUTTON_LEFT_SHOULDER,
	"dash": JOY_BUTTON_RIGHT_STICK,
	"throw": JOY_BUTTON_DPAD_UP,
}
const PAD_AXES := {
	"move_forward": [JOY_AXIS_LEFT_Y, -1.0],
	"move_back": [JOY_AXIS_LEFT_Y, 1.0],
	"move_left": [JOY_AXIS_LEFT_X, -1.0],
	"move_right": [JOY_AXIS_LEFT_X, 1.0],
}


## Создать недостающие действия. Повторный вызов ничего не дублирует.
static func install() -> void:
	for action in KEYS.keys():
		_ensure(action)
		for k in KEYS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			_add(action, ev)
	for action in MOUSE.keys():
		_ensure(action)
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE[action]
		_add(action, mb)
	for action in PAD_BUTTONS.keys():
		_ensure(action)
		var jb := InputEventJoypadButton.new()
		jb.button_index = PAD_BUTTONS[action]
		_add(action, jb)
	for action in PAD_AXES.keys():
		_ensure(action)
		var jm := InputEventJoypadMotion.new()
		jm.axis = PAD_AXES[action][0]
		jm.axis_value = PAD_AXES[action][1]
		_add(action, jm)


static func _ensure(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)


static func _add(action: String, ev: InputEvent) -> void:
	for e in InputMap.action_get_events(action):
		if e.is_match(ev, true):
			return
	InputMap.action_add_event(action, ev)
