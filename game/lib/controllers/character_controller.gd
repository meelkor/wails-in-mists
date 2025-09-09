## Handles character (both PC and NPC) mesh creation, movement and all the
## interactions.
##
## By itself isn't all that aware of the game's mechanics (combat etc) and the
## current animation etc. is all controlled by current CharacterAction, which
## then gives this node a command, what to do.
class_name CharacterController
extends CharacterBody3D

## Speed how quickly can blend of movement animations move
const BLEND_CHANGE_DURATION := 0.35

## Ugly constant, that is already ugly is rusty_fow.rs. GameCharacter
## property instead?
const CHAR_SIGHT_SQ = pow(7, 2)

const D20Projection = preload("res://gui/d20/d_20_projection.gd")

var di := DI.new(self, {
	CharacterController: ^"./",
})

@onready var _level_camera := di.inject(LevelCamera) as LevelCamera
@onready var _base_level: BaseLevel = di.inject(BaseLevel)
@onready var _combat: Combat = di.inject(Combat)

## Character we are controlling. Needs to be set before adding the node the
## tree to function correctly
var character: GameCharacter

@onready var navigation_agent: NavigationAgent3D = $NavigationAgent3D
@onready var sight_area := $SightArea as Area3D
@onready var reach_area := $ReachArea as Area3D

@onready var _reach_area_shape := $ReachArea/ReachAreaShape as CollisionShape3D
@onready var _overhead_ui := $OverheadUi as VBoxContainer

## Reference to the character scene, which contains the main character mesh and
## all the appendables. Completely removed and recreated when character's
## visuals change and thus can't be @onready hardcoded
var character_scene: CharacterScene

@onready var interaction_area := $InteractionReach as Area3D

signal _one_shot_ended()

signal _one_shot_changed(new_state: String)

## Computed movement vector befor avoidance
var _orig_movement: Vector3 = Vector3.ZERO
## Frame delta stored so the avoidance callback can use it
var _last_physics_delta: float

## Flag deciding to which bone the weapon should be attached
var _weapon_drawn: bool = false

## Whether ragdoll physics simulation is on since I haven't found a way to read
## it from the simulator
var _ragdoll_on: bool = false

## Simply set character's animation to one of the predefned state animations
func update_animation(state: AnimationState) -> void:
	if character_scene and character_scene.supports_combat_animations:
		character_scene.animation_tree["parameters/State/transition_request"] = AnimationState.find_key(state)


func set_defend_animation(state: bool) -> void:
	if character_scene.animation_tree.defend_animation:
		if state:
			character_scene.animation_tree["parameters/DefendState/transition_request"] = "DEFEND"
		else:
			character_scene.animation_tree["parameters/DefendState/transition_request"] = "DEFAULT"


## Run one of "well known" one-shot animations that all character scenes are
## expected to support. This method should be primarily called from ability
## visuals scripts.
##
## :return: whether the animation was available and thus fires
func fire_animation(animation: OneShotAnimation, filtered: bool) -> bool:
	var animation_name := OneShotAnimation.find_key(animation) as String
	if character_scene and character_scene.animation_tree.get(animation_name.to_lower() + "_animation"):
		character_scene.animation_tree.set("parameters/OneShotState/transition_request", animation_name)
		character_scene.animation_tree.set("parameters/OneShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
		var oneshot := (character_scene.animation_tree.tree_root as AnimationNodeBlendTree).get_node("OneShot") as AnimationNodeOneShot
		oneshot.filter_enabled = filtered
		return true
	else:
		return false



func abort_animation() -> void:
	if character_scene:
		character_scene.animation_tree.set("parameters/OneShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)


## Wait for given signal with additional timeout in case the animation doesn't
## fire it for whatever reason, so the logic doesn't get stuck.
func wait_for_animation_signal(sig: Signal, timeout: float = 50) -> void:
	if character_scene:
		var to := get_tree().create_timer(5)
		var merge := SignalMerge.new(sig, to.timeout)
		await merge.any


## Unless already drawn, run the draw weapon animation and update bones. Can be
## awaited to wait for the weapon to be ready.
func draw_weapon() -> void:
	if not _weapon_drawn:
		_weapon_drawn = true
		if fire_animation(OneShotAnimation.READY_WEAPON, false):
			await wait_for_animation_signal(character_scene.weapon_changed)
			_create_character_scene()
			await wait_for_animation_signal(character_scene.animation_tree.animation_finished)
		else:
			_create_character_scene()


## Unless already drawn, sheath weapon updating its bones. Can be awaited to
## wait for the weapon to be sheathed.
func sheath_weapon() -> void:
	if _weapon_drawn:
		_weapon_drawn = false
		if fire_animation(OneShotAnimation.READY_WEAPON, true):
			await wait_for_animation_signal(character_scene.weapon_changed)
			_create_character_scene()
			await wait_for_animation_signal(character_scene.animation_tree.animation_finished)
		else:
			_create_character_scene()


func show_headline_roll(roll_result: Dice.Result, source_name: String) -> void:
	var row := HBoxContainer.new()
	var d20proj := preload("res://gui/d20/d_20_projection.tscn").instantiate() as D20Projection
	d20proj.roll_result = roll_result
	row.add_child(d20proj)
	var label := Label.new()
	label.text = source_name
	label.theme = preload("res://resources/styles/overhead_text.tres")
	row.add_child(label)
	row.modulate.a = 0.
	_overhead_ui.add_child(row)
	var tween_pre := create_tween()
	tween_pre.tween_property(row, "modulate:a", 1., 0.3)
	tween_pre.set_ignore_time_scale(true)
	await get_tree().create_timer(1.5).timeout
	var tween_post := create_tween()
	tween_post.tween_property(row, "modulate:a", 0., 0.5)
	tween_post.tween_callback(row.queue_free)
	tween_post.set_ignore_time_scale(true)


## Show given text for given duration above character's head. Used primarily
## for saying something outside blocking dialogue.
func show_headline_text(text: String, duration: float) -> void:
	var label := Label.new()
	label.text = text
	label.label_settings = preload("res://resources/styles/overworld_dialogue_text.tres")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.material = preload("res://materials/noise_text/noise_text.tres")
	# todo: generalize fade effects since this logic is now in multiple nodes
	label.visible = false
	_overhead_ui.add_child(label)
	_fade_in(label)
	await global.wait(duration)
	await _fade_out(label)
	_overhead_ui.remove_child(label)
	label.queue_free()


func defend_against(caster: GameCharacter) -> void:
	look_at_standing(caster.position)
	set_defend_animation(true)


func receive_hit(caster: GameCharacter) -> void:
	look_at_standing(caster.position)
	fire_animation(OneShotAnimation.HIT, false)
	set_defend_animation(false)


## Fade out given node to transparent and then hide it
func _fade_out(node: Control) -> void:
	if node.visible:
		var tween := create_tween()
		tween.set_ignore_time_scale(true)
		tween.tween_property(node, "modulate", Color(1, 0.5, 0.75, 0), 0.25)
		await tween.finished
		node.visible = false


## Make node visible and fade it in from transparent
func _fade_in(node: Control) -> void:
	if not node.visible:
		node.modulate = Color(1, 0.5, 0.75, 0)
		node.visible = true
		var tween := create_tween()
		tween.set_ignore_time_scale(true)
		tween.tween_property(node, "modulate", Color(1, 1, 1, 1), 0.25)
		await tween.finished


## Enable ragdoll but keep the controller active.
func down_character(source: Vector3) -> void:
	# todo: or use rigged animation for this? Probably yeah because characters
	# without ragdoll wouldn't have dedicated down animation and would use
	# kill, which may disappear then
	_activate_ragdoll((global_position - source).normalized() * 1.5)


## Enable ragdoll and replace controller with lootable corpse
func kill_character(src: Vector3) -> void:
	character.alive = false # in case it wasn't set yet
	var lootable_mesh := preload("res://lib/level/lootable_mesh.tscn").instantiate() as LootableMesh
	lootable_mesh.lootable = Lootable.new()
	# todo: fill lootable according to npc's loot_table / gear
	_base_level.add_child(lootable_mesh)
	lootable_mesh.owner = _base_level
	lootable_mesh.global_transform = global_transform
	# character_scene.global_transform = Transform3D.IDENTITY
	# var skelly := character_scene.skeleton
	character_scene.reparent(lootable_mesh)
	character_scene.propagate_call("set", ["owner", lootable_mesh])
	character._controller = null
	# Addition of lootable into level needs to happen after the children are
	# all ready, since it connects on ready
	await _activate_ragdoll((global_position - src).normalized() * 5.5)
	lootable_mesh.scan_children()
	# Wait for eventual text to disappear from character's head position.
	#
	# todo: introduce some "text changed" signal a wait for it to actually
	# disapper
	await get_tree().create_timer(1).timeout
	get_parent().remove_child(self)
	self.queue_free()


## todo: implement animated version to use in ability visuals etc
func look_at_standing(target: Vector3) -> void:
	if target != global_position:
		look_at(target)
		rotation.x = 0
		rotation.z = 0


func _ready() -> void:
	_create_character_scene()
	character_scene.collision_shape.reparent(self)
	_reach_area_shape.shape = SphereShape3D.new()
	global_position = character.position
	character._controller = self
	character.equipment.changed.connect(func () -> void: _create_character_scene())
	character.changed.connect(_update_areas)
	character.position_changed.connect(_update_pos_if_not_same)
	character.action_changed.connect(_stop_old_action)
	reach_area.body_exited.connect(_on_reach_exit)
	_update_areas()


func _exit_tree() -> void:
	if character._controller == self:
		character._controller = null


func _process(delta: float) -> void:
	character.action.process(self, delta)
	# find out whether this should be in process or physics process somehow
	var anchor_3d := global_position + Vector3.UP * character_scene.body.get_aabb().size.y
	var anchor_2d := _level_camera.unproject_position(anchor_3d)
	_overhead_ui.position = anchor_2d + _overhead_ui.size * Vector2(-0.5, -1.)


## Character movement magic
func _physics_process(delta: float) -> void:
	_last_physics_delta = delta
	velocity = Vector3.ZERO
	var act := character.action

	var movement := act as CharacterMovement
	# todo: the whole movement thing is retarded that half of the logic is
	# there and half is here, rewrite...p
	var speed := character.combat_movement_speed if act is CharacterCombatMovement else character.free_movement_speed
	if movement:
		if movement.is_navigation_finished(self):
			movement.goal_reached.emit()
			character.action = movement.get_next_action(self)
		else:
			var vec := movement.get_velocity(self)
			velocity = vec * speed

	# Sometimes avoidance is used and sometimes not, so we need to support both
	_orig_movement = velocity
	if navigation_agent.avoidance_enabled:
		navigation_agent.velocity = velocity
	else:
		_apply_final_velocity(velocity)


func _look_in_direction(direction: Vector3) -> void:
	# Look in our direction
	var final_pos := global_position + direction
	if global_position != final_pos:
		look_at(final_pos)
	rotation.x = 0
	rotation.z = 0


## Update areas (reach etc) based on character properties
func _update_areas() -> void:
	var reach := character.get_aoo_reach()
	if reach > 0:
		# todo: decide wheter reach should be really on wpn or the AoO modifier
		# instead (probably option b is correct)
		(_reach_area_shape.shape as SphereShape3D).radius = reach
		_reach_area_shape.disabled = false
	else:
		_reach_area_shape.disabled = true


## Emit combat trigger whenever character moves outside this character's reach
## if combat active but this character is not active
func _on_reach_exit(body: Node3D) -> void:
	var leaving_ctrl := body as CharacterController
	if leaving_ctrl and leaving_ctrl != self and _combat.active and _combat.get_active_character() != character:
		var trigger := LeftReachTrigger.new()
		trigger.leaving_character = leaving_ctrl.character
		_combat.emit_trigger(trigger, character)


## Eitehr activate ragdoll if available or start death animation. Can be
## awaited to wait for the animation to finish.
func _activate_ragdoll(physics_velocity: Vector3 = global_transform.basis.z) -> void:
	if character_scene.simulator:
		_ragdoll_on = true
		character_scene.animation_tree.active = false
		for bone: PhysicalBone3D in character_scene.simulator.get_children():
			if not bone.is_in_group("leg_bone"):
				PhysicsServer3D.body_set_state(bone.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, physics_velocity)
		character_scene.simulator.physical_bones_start_simulation()
		# todo: find some way to check whether "simulation is done"
		await get_tree().create_timer(2).timeout
	elif character_scene.animation_tree.death_animation:
		character_scene.animation_tree.set("parameters/AliveState/transition_request", "DEAD")
		await character_scene.animation_tree.animation_finished


## Accept character mouse selection
func _input_event(_camera: Camera3D, e: InputEvent, _event_position: Vector3, _normal: Vector3, _shape_idx: int) -> void:
	var btn := e as InputEventMouseButton
	if character.alive:
		if btn and btn.button_index == MOUSE_BUTTON_LEFT and e.is_released():
			character.clicked.emit(GameCharacter.InteractionType.SELECT)


func _mouse_enter() -> void:
	if character.alive:
		character.hovered = true


func _mouse_exit() -> void:
	if character.alive:
		character.hovered = false


func _update_pos_if_not_same(pos: Vector3) -> void:
	if pos != global_position:
		global_position = pos


## Actually move the character once navigation agent calculates evasion (if
## enabled)
func _apply_final_velocity(v: Vector3) -> void:
	var moved_len := 0.
	var action := character.action as CharacterMovement
	if action:
		# Actually update position
		if v != Vector3.ZERO:
			velocity = v

		if action.max_length > 0:
			velocity.limit_length(action.max_length - action.moved)

		var pos_before := global_position
		move_and_slide()
		_look_in_direction(_orig_movement)

		# Always stick the character on the ground (tiny little bit below
		# infact so it feels like the ground has some depth)...
		#
		# todo: Maybe should be done per-material basis, so character moves
		# "in" grass, but always on stone floor.
		position.y = ($RayCast3D as RayCast3D).get_collision_point().y - 0.03

		character.position = global_position
		moved_len = global_position.distance_to(pos_before)
		action.moved_last_frame += moved_len
		action.moved += action.moved_last_frame
	else:
		velocity = Vector3.ZERO

	var curr_speed: float = max(0.4, moved_len / _last_physics_delta) if action else 0
	var current_blend := character_scene.animation_tree["parameters/RunBlend/blend_amount"] as float
	character_scene.animation_tree["parameters/RunBlend/blend_amount"] = move_toward(current_blend, curr_speed / character.free_movement_speed, _last_physics_delta / BLEND_CHANGE_DURATION)
	if character_scene.supports_combat_animations:
		var current_combat_blend := character_scene.animation_tree["parameters/CombatWalkBlend/blend_amount"] as float
		character_scene.animation_tree["parameters/CombatWalkBlend/blend_amount"] = move_toward(current_combat_blend, curr_speed / character.combat_movement_speed, _last_physics_delta / 0.1)


## Method which listens to the character resource's action and applies it to
## this controller.
func _stop_old_action(old_action: CharacterAction, _new_action: CharacterAction) -> void:
	old_action.end(self)
	_base_level.enqueue_character_action(character)


## Create character scene with models and all its equipment etc according to
## the current state of the GameCharacter instance. Should be only called
## whenever character.visuals change or character state such as equipment
## changes or combat participation.
func _create_character_scene() -> void:
	var new_scene := character.visuals.make_scene(character, _weapon_drawn) if character.visuals else null

	if not new_scene:
		new_scene = preload("res://models/characters/placeholder_character.tscn").instantiate()
		push_warning("Character %s has invalid visuals" % character)

	if new_scene != character_scene:
		if character_scene:
			remove_child(character_scene)
			character_scene.queue_free()
		add_child(new_scene)
		character_scene = new_scene
		character_scene.owner = self

	# Normalize physical bones for ragdolls, todo: maybe move into visuals
	var bones := character_scene.skeleton.find_children("", "PhysicalBone3D")
	for bone: PhysicalBone3D in bones:
		bone.collision_mask = 0b00100
		bone.collision_layer = 0b10000


func _to_string() -> String:
	return "<CharacterController:%s#%s>" % [character.name, get_instance_id()]


enum AnimationState {
	IDLE,
	COMBAT,
}

## Well known animations that each character scene's AnimationTree should
## contain to support all kind of abilities. Those one shot animations are then
## set using OneShotState transition node and fired using Ability oneshot node.
##
## :see fire_animation:
enum OneShotAnimation {
	READY_WEAPON,
	MELEE_1H_ATTACK,
	CAST_SELF,
	THROW,
	HIT,
}
