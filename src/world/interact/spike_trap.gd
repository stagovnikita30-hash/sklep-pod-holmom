class_name SpikeTrap
extends Node3D
## Шипы в полу: прячутся, предупреждают (чуть показались и скрежетнули), выскакивают. Урон один раз за выскакивание.
## Щит не держит; перекат проносит. Круг: down → warn → up (секунды), phase — сдвиг по времени.

var down := 1.7
var warn := 0.5
var up := 0.9
var _t := 0.0
var _spikes: Node3D
var _hit := false
var _state := ""
const HALF := 1.75
const HIDE_Y := -2.1
const WARN_Y := -1.72
const UP_Y := -0.75


func setup(title: String, phase: float = 0.0) -> SpikeTrap:
	name = title
	_t = phase
	var m := Prop.model("floor_tile_big_spikes.glb", 1.0)
	m.position.y = -0.04
	add_child(m)
	_spikes = Prop.find_mesh(m, "spikes")
	if _spikes != null:
		_spikes.position.y = HIDE_Y
		_spikes.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	return self


## Чистое правило: в какой части круга ловушка ("down", "warn", "up").
static func phase_at(t: float, down_: float, warn_: float, up_: float) -> String:
	var k := fposmod(t, down_ + warn_ + up_)
	if k < down_:
		return "down"
	return "warn" if k < down_ + warn_ else "up"


func _physics_process(dt: float) -> void:
	_t += dt
	var s := phase_at(_t, down, warn, up)
	if s != _state:
		_state = s
		_hit = false
		var y: float = {"down": HIDE_Y, "warn": WARN_Y, "up": UP_Y}[s]
		if _spikes != null:
			create_tween().tween_property(_spikes, "position:y", y, 0.07 if s == "up" else 0.25)
		var p0 := get_tree().get_first_node_in_group("player") as Node3D
		if p0 != null and p0.global_position.distance_to(global_position) < 14.0:
			if s == "warn":
				Audio.play_at("prop", global_position, -10.0, 1.6)
			elif s == "up":
				Audio.play_at("break_metal", global_position, -10.0, 1.4)
	if s != "up" or _hit:
		return
	var p := get_tree().get_first_node_in_group("player") as Player
	if p == null:
		return
	var to := p.global_position - global_position
	if absf(to.x) < HALF and absf(to.z) < HALF and to.y < 0.8:
		var res := p.receive_hit({"source": self, "damage": 1, "knockback": 5.0, "kind": "trap", "pos": p.global_position + Vector3.UP * 0.3, "unblockable": true})
		if res != "ignored":
			_hit = true


func debug_state() -> Dictionary:
	return {"name": str(name), "state": _state}
