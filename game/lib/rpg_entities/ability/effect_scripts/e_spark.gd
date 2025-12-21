## todo: whatever it's gonna be it should be generalized into "deals x dmg with
## y resistence + optional buffs"
class_name AbilityEffectSpark
extends AbilityEffect


func execute(req: AbilityRequest) -> void:
	var target_char := req.target.get_character()
	var dc := DC.from_bonus(target_char.get_skill_bonus([Skills.DEFENSE, Skills.FIRE_RESISTANCE]))
	var bonus := req.caster.get_skill_bonus([Skills.ACCURACY])
	var skill_check := Dice.skill_check(dc, bonus)
	# todo: this needs to get generalized, but dunno where... the effect script
	# should just say [roll against this, result is dmg] or [roll against DC,
	# if success result is dmg and debuff, else something]
	var hit := AbilityHit.new(target_char, req.caster, req.ability)
	hit.skill_check = skill_check
	hit.damage = Dice.roll(6)
	# todo: same issue as in weapon prof ability
	target_char.get_controller().show_headline_roll(hit)
	req.combat.deal(hit)
