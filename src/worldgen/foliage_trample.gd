class_name FoliageTrample
extends RefCounted
## Карта следов в траве (FOLIAGE_AND_AMBIENCE.md §4): квадрат map_m × map_m метров, px × px точек, «заворачивается» по
## краям (точка мира → точка карты по модулю), поэтому её не надо двигать за героем.
## В точке — R: сила примятия в момент следа, G/B: направление (куда легла трава), A: время следа по кругу WRAP с.
## Затухание считает шейдер (fol_trample_decay) — здесь пишутся только новые пятна, это несколько десятков точек за кадр.
## Старые следы (старше recover) стираются по журналу, иначе через WRAP секунд они «ожили» бы.
## Формулы силы — FoliageRules (kernel, decay), под тестами.

const WRAP := 64.0

var s: FoliageSettings
var px := 320
var cell := 0.4
var img: Image
var tex: ImageTexture
var now := 0.0                      # секунды с начала (не по кругу)
var stamps_this_frame := 0
var _s0 := PackedFloat32Array()
var _tm := PackedFloat32Array()
var _log := PackedInt32Array()
var _log_t := PackedFloat32Array()
var _head := 0
var _dirty := false


func setup(settings: FoliageSettings) -> FoliageTrample:
	s = settings
	px = s.trample_map_px
	cell = s.trample_map_m / px
	img = Image.create_empty(px, px, false, Image.FORMAT_RGBAH)
	img.fill(Color(0, 0, 0, 0))
	tex = ImageTexture.create_from_image(img)
	_s0.resize(px * px)
	_tm.resize(px * px)
	_tm.fill(-1000.0)
	return self


func _pix(x: float, z: float) -> int:
	return posmod(int(floor(z / cell)), px) * px + posmod(int(floor(x / cell)), px)


## Пятно: центр p, push = {r, s} (FoliageRules), move — направление движения по земле (трава ложится вперёд и в стороны).
## ring — только в стороны от центра (всплеск приземления).
func stamp(p: Vector3, push: Dictionary, move: Vector2 = Vector2.ZERO, ring: bool = false) -> void:
	var r := float(push.get("r", 0.0))
	var st := float(push.get("s", 0.0))
	if r <= 0.0 or st <= 0.0:
		return
	var mv := move.normalized() if move.length() > 0.05 else Vector2.ZERO
	var k0x := int(floor((p.x - r) / cell))
	var k1x := int(floor((p.x + r) / cell))
	var k0z := int(floor((p.z - r) / cell))
	var k1z := int(floor((p.z + r) / cell))
	for kz in range(k0z, k1z + 1):
		for kx in range(k0x, k1x + 1):
			var q := Vector2((kx + 0.5) * cell - p.x, (kz + 0.5) * cell - p.z)
			var d := q.length()
			var k := FoliageRules.kernel(d, r, st)
			if k <= 0.01:
				continue
			var i := posmod(kz, px) * px + posmod(kx, px)
			var cur := FoliageRules.decay(_s0[i], now - _tm[i], s.recover_sec)
			if k <= cur:
				continue
			var radial := q / maxf(d, 0.05) if d > 0.05 else mv
			var dir := radial if ring else (radial * clampf(d / r * 1.6, 0.25, 1.0) + mv * 0.8)
			if dir.length() < 0.01:
				dir = Vector2(1, 0)
			dir = dir.normalized()
			_s0[i] = k
			_tm[i] = now
			img.set_pixel(posmod(kx, px), posmod(kz, px), Color(k, dir.x, dir.y, fmod(now, WRAP)))
			_log.append(i)
			_log_t.append(now)
			_dirty = true
			stamps_this_frame += 1


## Сила примятия в точке сейчас (для проверок и сценариев).
func strength_at(x: float, z: float) -> float:
	var i := _pix(x, z)
	return FoliageRules.decay(_s0[i], now - _tm[i], s.recover_sec)


## Шаг времени: стереть поднявшиеся следы и отдать карту видеокарте, если что-то менялось.
func update(dt: float) -> void:
	now += dt
	stamps_this_frame = 0
	var limit := s.recover_sec + 0.5
	while _head < _log.size() and now - _log_t[_head] > limit:
		var i := _log[_head]
		if _s0[i] > 0.0 and now - _tm[i] > limit:
			_s0[i] = 0.0
			img.set_pixel(i % px, i / px, Color(0, 0, 0, 0))
			_dirty = true
		_head += 1
	if _head > 8192:
		_log = _log.slice(_head)
		_log_t = _log_t.slice(_head)
		_head = 0
	if _dirty:
		tex.update(img)
		_dirty = false


func wrapped_now() -> float:
	return fmod(now, WRAP)


func active_count() -> int:
	return _log.size() - _head
