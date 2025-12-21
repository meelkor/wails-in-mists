class_name Dice
extends Object


static func skill_check(dc: DC, bonus: SkillBonus = null) -> SkillCheck:
	var rolled := randi() % 20 + 1
	return SkillCheck.new(dc, rolled, bonus)


static func roll(sides: int, bonus: SkillBonus = null) -> Result:
	var rolled := randi() % sides + 1
	return Result.new(rolled, bonus)


## Dice roll result with its bonus
class Result:

	## Rolled number
	var roll: int

	## Skill bonus added to the roll
	var _bonus: SkillBonus

	var value: int:
		get: return roll + _bonus.get_total() + static_bonus

	var text: String:
		get: return "%s + %s bonus = %s" % [roll, _bonus.get_total(), value]

	## todo: ugly bonus without context, remove but currently the bonus needs
	## to be skill-based bonues a thus cannot be used for weapon base damage
	## bonus... generalize more ig
	var static_bonus: int = 0


	func _init(rolled: int, bonus: SkillBonus = null) -> void:
		roll = rolled
		_bonus = bonus if bonus else SkillBonus.new()


class SkillCheck:
	extends Result

	var dc: DC

	var succeed: bool:
		get: return value >= dc.value


	func _init(i_dc: DC, rolled: int, bonus: SkillBonus = null) -> void:
		super._init(rolled, bonus)
		dc = i_dc
