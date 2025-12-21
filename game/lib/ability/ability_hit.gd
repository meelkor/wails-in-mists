## Structure containing all information about resolved ability effect (roll,
## dc, damage to deal, buffs to grant, related rolls etc.) so we can easily log
## which ability did what effect for what reason.
##
## Should be created for unsuccessful rolls as well so we can log that roll in
## the same place as we log successful ones.
##
## Single casted ability may result in multiple ability hits if it targets
## multiple characters.
class_name AbilityHit
extends RefCounted

## Skill check that needs to succeed for the effect to be applied
## (damage/buffs)
var skill_check: Dice.SkillCheck

var buffs: Dictionary[Buff, int]

var damage: Dice.Result

var heal: Dice.Result

var source: Ability

var target: GameCharacter

## Optional, some damage just so happens such as AoO
var caster: GameCharacter

var source_name: String:
	get:
		if source:
			return source.name
		elif source_name:
			return source_name
		else:
			return "Missing AbilityHit name"


func _init(i_target: GameCharacter, i_caster: GameCharacter, i_source: Ability = null) -> void:
	target = i_target
	caster = i_caster
	source = i_source


## Whether the effect should be considered as attack and thus target should
## react such as start combat.
func is_attack() -> bool:
	var negative_buff := buffs.keys().any(func (buff: Buff) -> bool: return !buff.positive)
	return damage != null or negative_buff
