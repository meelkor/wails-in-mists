## Represents difficulty class for a roll. DC is represented as class rather
## than simple value since it can be modified by skills etc. and all that
## should be stored somewhere.
class_name DC
extends RefCounted


static func from_constant(val: int) -> DC:
	var dc := DC.new()
	dc.base = val
	return dc


static func from_bonus(i_bonus: SkillBonus, i_base: int = 0) -> DC:
	var dc := DC.new()
	dc.base = i_base
	dc.bonus = i_bonus
	return dc


var value: int:
	get: return base

var base: int = 0

var bonus: SkillBonus
