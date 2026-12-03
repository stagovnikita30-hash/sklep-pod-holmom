class_name BodyJuice
extends RefCounted
## «Живость» тела поверх клипов (CHARACTER_PIPELINE.md §4): сжатие при приземлении, вытягивание при толчке и рывке,
## наклон корпуса в беге и разгоне, сальто при двойном прыжке. Меняет только преобразование узла вида (ActorView),
## кости и клипы не трогает — работает с любым телом. Пружина возвращает форму к 1 (своя, без Tween).
## Числа — data/player.json → juice.

var view: Node3D
var cfg := {}
var _sq := 0.0          # +сжатие / −вытягивание (доля высоты)
var _sq_v := 0.0
var _lean := 0.0        # наклон вперёд, рад
var _flip_t := -1.0     # время сальто (−1 — нет)
var _flip_len := 0.4
var pivot := 0.85       # центр вращения сальто над ступнями, м
var _takeoff_t := 0.0   # присед перед толчком (только картинка: прыжок уже идёт)
var _takeoff_k := 0.0


func _init(v: Node3D, c: Dictionary = {}) -> void:
	view = v
	cfg = c
	pivot = float(c.get("pivot", 0.85))


## Толчок формы: k > 0 — сжать (приземление), k < 0 — вытянуть (прыжок, рывок).
func punch(k: float) -> void:
	_sq = clampf(k, -0.35, 0.35)
	_sq_v = 0.0
	_takeoff_t = 0.0


## Толчок с приседом (как у Хиро: таз вниз на 43 % за 0,12 с, CHARACTER_PIPELINE.md §12): короткий присед crouch,
## через sec — вытягивание stretch. Ввод не ждёт: скорость прыжка уже дана, это только форма тела.
func takeoff(crouch: float, stretch: float, sec: float) -> void:
	_sq = clampf(crouch, 0.0, 0.35)
	_sq_v = 0.0
	_takeoff_t = sec
	_takeoff_k = -absf(stretch)


func flip(sec: float = -1.0) -> void:
	_flip_len = sec if sec > 0.0 else float(cfg.get("flip_time", 0.42))
	_flip_t = 0.0


func flipping() -> bool:
	return _flip_t >= 0.0


## Шаг: lean_target — желаемый наклон (доля от lean_deg, −1..1).
func tick(dt: float, lean_target: float) -> void:
	if view == null:
		return
	# пружина: частота w (рад/с), затухание zeta (<1 — лёгкий отскок, как у резинового мяча)
	var w := float(cfg.get("spring", 22.0))
	var zeta := float(cfg.get("damping", 0.38))
	if _takeoff_t > 0.0:
		_takeoff_t -= dt
		if _takeoff_t <= 0.0:
			punch(_takeoff_k)
	else:
		_sq_v += (-w * w * _sq - 2.0 * zeta * w * _sq_v) * dt
		_sq += _sq_v * dt
	if absf(_sq) < 0.001 and absf(_sq_v) < 0.001:
		_sq = 0.0
		_sq_v = 0.0
	var lean_max := deg_to_rad(float(cfg.get("lean_deg", 7.0)))
	_lean = lerpf(_lean, clampf(lean_target, -1.0, 1.0) * lean_max, 1.0 - exp(-10.0 * dt))
	var ang := -_lean                                   # минус: верх корпуса уходит вперёд (−Z героя)
	if _flip_t >= 0.0:
		_flip_t += dt
		var t := clampf(_flip_t / _flip_len, 0.0, 1.0)
		ang += -TAU * (t * t * (3.0 - 2.0 * t))          # плавный старт и конец оборота (вперёд)
		if t >= 1.0:
			_flip_t = -1.0
	var sy := 1.0 - _sq
	var sxz := 1.0 + _sq * 0.5
	var b := Basis(Vector3.RIGHT, ang).scaled(Vector3(sxz, sy, sxz)) if _flip_t < 0.0 else Basis(Vector3.RIGHT, ang)
	var p := Vector3(0.0, pivot, 0.0)
	view.transform = Transform3D(b, p - b * p if _flip_t >= 0.0 else Vector3.ZERO)


## Значения для проверок (сценарии, тесты).
func state() -> Dictionary:
	return {"squash": snappedf(_sq, 0.001), "lean": snappedf(rad_to_deg(_lean), 0.1), "flip": _flip_t >= 0.0}
