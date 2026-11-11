class_name Dice
extends RefCounted
## Бросок d20 и исход.


## forced > 0 подменяет выпавшее число (для тестов).
static func roll(rng: RandomNumberGenerator, advantage: bool, forced: int = 0) -> Dictionary:
	var a := forced if forced > 0 else rng.randi_range(1, 20)
	var rolls := [a]
	var natural := a
	if advantage:
		var b := forced if forced > 0 else rng.randi_range(1, 20)
		rolls.append(b)
		natural = maxi(a, b)
	return {"rolls": rolls, "natural": natural, "advantage": advantage}


static func outcome(natural: int, dc: int) -> String:
	if natural >= 20:
		return "crit"
	if natural <= 1:
		return "fumble"
	return "success" if natural + Balance.ROLL_BONUS >= dc else "fail"
