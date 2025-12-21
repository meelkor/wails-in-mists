@tool
class_name ItemWeapon
extends ItemEquipment

## If 0, the damage dice is omitted from tooltip and no weapon's abilities
## should be refence it for computing their effect
@export var damage_dice: int = 0

## Base reach each skill may or may not use to calculate their reach
@export var reach: float = 1

## List of damage properties that should be applied on damage caused by this
## weapon skills.
@export var damage_properties: Array[DamageProperty]:
	get = _get_damage_properties


func get_heading() -> String:
	var type_i := modifiers.find(func (mod: Modifier) -> bool: return mod is ModifierWeaponType)
	if type_i >= 0:
		return "Weapon: %s" % (modifiers[type_i] as ModifierWeaponType).type.name
	else:
		return "Weapon"


func _get_damage_properties() -> Array[DamageProperty]:
	if damage_properties.size() > 0:
		return damage_properties
	else:
		# Placeholder for incorrectly configured weapons
		return [preload("res://game_resources/damage_properties/none.tres")]
