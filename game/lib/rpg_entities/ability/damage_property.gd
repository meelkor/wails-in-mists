## Defines single damage type. Single attack may have multiple damage
## properties (e.g. flaming sword: defense>steel & defense>fire). Character
## may have defense bonuses for various damage properties. When calculating
## damage the lowest defense bonus should be applied (so if defense>steel
## bonus = 10 but defense>fire = 2, only 2 is added to base defense)
class_name DamageProperty
extends Resource

## Visible name identifying this type. Should be noun for consistency (steel,
## fire...)
@export var name: String

## Skill whose value should be used as base to add this bonus to (usually
## defense or resilience).
@export var base: Skill
