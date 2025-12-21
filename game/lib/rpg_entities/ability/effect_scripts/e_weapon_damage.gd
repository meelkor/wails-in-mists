## Deal damage based on currently equiped weapon with some optional
## ability-based bonuses.
class_name AbilityEffectWeaponDamage
extends AbilityEffect

## Bonus to the attack skill the skill adds
@export var attack_bonus: int = 0

## Minimum damage on hit
@export var damage_bonus: int = 0


func execute(req: AbilityRequest) -> void:
	var target_char := req.target.get_character()
	var used_wpn := req.caster.equipment.get_weapon()
	var properties := used_wpn.ref().damage_properties
	# assuming all damage properties will always have same base (e.g.
	# Skills.DEFENSE)
	var dc_skill := properties[0].base
	var dc := DC.from_bonus(target_char.get_skill_bonus([dc_skill]))
	var bonus := req.caster.get_skill_bonus([Skills.ATTACK])
	if used_wpn.bonus > 0:
		bonus.add(Skills.ATTACK, used_wpn.item.name, used_wpn.bonus)
	if attack_bonus > 0:
		bonus.add(Skills.ATTACK, req.ability.name, attack_bonus)

	var hit := AbilityHit.new(target_char, req.caster, req.ability)
	hit.skill_check = Dice.skill_check(dc, bonus)
	hit.damage = Dice.roll(used_wpn.get_damage_dice())
	hit.damage.static_bonus = damage_bonus

	# 1. We do not want to manually show roll in every ability effect script.
	# 2. Roll should start rolling around the time character starts defending?
	target_char.get_controller().show_headline_roll(hit)
	req.combat.deal(hit)
