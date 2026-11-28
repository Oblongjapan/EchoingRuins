extends "res://Scripts/BaseGame/Characters/PlayerCharacter.gd"
class_name WarriorCharacter

## Emitted for everything the Hammer Smash touches (breakable walls will listen for this).
signal hammer_hit(target: Node)

@export_group("Abilities")
## Action [Z]: a single sword slash.
@export var can_slash := true
## Special [X]: three sword strikes in a row, stepping forward between them.
@export var can_slash_combo := true
## Action [Z] + down: a slower swing than the slash, with more knockback.
@export var can_hammer_smash := true
## Special [X] + down: slam the hammer down to damage nearby enemies and launch into the air. Grounded only.
@export var can_rocket_jump := true
@export_group("Warrior")
@export var lunge_speed := 110.0
## How many times further the Hammer Smash knocks enemies back than the sword.
@export var hammer_knockback_multiplier := 2.0
## Upward launch speed of the Rocket Jump (negative is up). About 1.5 times the Scout's jump height.
@export var rocket_jump_velocity := -282.0
## Damage each Slash Combo strike deals to regular enemies (before the frozen damage multiplier).
@export_range(1, 10, 1) var slash_combo_damage := 2
@export_group("")

@onready var sword_pivot: Node2D = $SwordPivot
@onready var sword: Sprite2D = $SwordPivot/Sword
@onready var sword_hitbox: Area2D = $SwordPivot/SwordHitbox
# Mirrors the hammer for facing left; the pivot inside it swings.
@onready var hammer_facing: Node2D = $HammerFacing
@onready var hammer_pivot: Node2D = $HammerFacing/HammerPivot
@onready var hammer: Node2D = $HammerFacing/HammerPivot/Hammer
@onready var hammer_hitbox: Area2D = $HammerFacing/HammerPivot/HammerHitbox
@onready var blast_area: Area2D = $BlastArea
@onready var animation_player: AnimationPlayer = $AnimationPlayer

## Read by Enemy to scale how far a hit knocks it back.
var knockback_multiplier := 1.0
var _locked_facing := 1
var _sword_pivot_right_position := Vector2.ZERO
var _hammer_facing_right_position := Vector2.ZERO
var lunge_moving := false
var _previous_movement_locked := false
var _previous_facing_locked := false
var _hit_targets: Array[Node] = []
var _attack_active := false
var _attack_damage := 1

func enable_debug_upgrades() -> void:
	can_slash = true
	can_slash_combo = true
	can_hammer_smash = true
	can_rocket_jump = true

func set_facing(direction: int) -> void:
	super.set_facing(direction)
	if is_node_ready():
		_update_weapon_facing(direction)

func is_attacking() -> bool:
	return animation_player.is_playing()

# Getting hit knocks the Warrior out of a Slash Combo.
func apply_damage_feedback(source: Node = null) -> void:
	super.apply_damage_feedback(source)
	if animation_player.is_playing() and animation_player.current_animation == &"SlashCombo":
		animation_player.stop()
		_on_animation_finished(&"SlashCombo")

# Only the long moves can outlast the Warrior's time on screen.
func is_shift_cancellable() -> bool:
	return animation_player.is_playing() and (
		animation_player.current_animation == &"SlashCombo"
		or animation_player.current_animation == &"HammerSmash"
	)

func _ready() -> void:
	super._ready()
	_sword_pivot_right_position = sword_pivot.position
	_hammer_facing_right_position = hammer_facing.position
	_update_weapon_facing(get_facing())
	sword_hitbox.add_to_group("weapon_hitbox")
	sword_hitbox.body_entered.connect(_on_sword_contact)
	sword_hitbox.area_entered.connect(_on_sword_contact)
	hammer_hitbox.add_to_group("weapon_hitbox")
	hammer_hitbox.body_entered.connect(_on_hammer_contact)
	hammer_hitbox.area_entered.connect(_on_hammer_contact)
	blast_area.add_to_group("weapon_hitbox")
	blast_area.body_entered.connect(_on_sword_contact)
	blast_area.area_entered.connect(_on_sword_contact)
	animation_player.animation_finished.connect(_on_animation_finished)
	sword.visible = false
	hammer.visible = false
	sword_hitbox.monitoring = false
	hammer_hitbox.monitoring = false
	blast_area.monitoring = false

func _before_move(_delta: float) -> void:
	_release_facing_after_swing()
	if not animation_player.is_playing():
		var holding_down := get_climb_input() < -DIRECTION_INPUT_THRESHOLD
		if is_special_just_pressed():
			if holding_down:
				if can_rocket_jump and is_on_floor():
					_start_attack(&"RocketJump")
			elif can_slash_combo:
				_start_attack(&"SlashCombo")
		elif is_action_just_pressed():
			if holding_down:
				if can_hammer_smash:
					_start_attack(&"HammerSmash")
			elif can_slash:
				_start_attack(&"Attack")

	horizontal_movement_override = lunge_moving
	horizontal_velocity_override = _locked_facing * lunge_speed if lunge_moving else 0.0

# Makes sure a finished attack never leaves its locks behind, and lets the Warrior turn again once a slash's
# sword is away (the rest of the animation is only recovery).
func _release_facing_after_swing() -> void:
	if not _attack_active:
		return
	if not animation_player.is_playing():
		_on_animation_finished(animation_player.current_animation)
	elif animation_player.current_animation == &"Attack" and not sword.visible:
		facing_locked = _previous_facing_locked

func _start_attack(animation_name: StringName) -> void:
	# Only the first start of a chain remembers the locks to restore, so a start that lands before the last
	# attack's cleanup can't save that attack's own locks as the originals.
	if not _attack_active:
		_previous_movement_locked = movement_locked
		_previous_facing_locked = facing_locked
	_attack_active = true
	var held_direction := get_input_axis()
	if can_move and not facing_locked and held_direction != 0.0:
		set_facing(-1 if held_direction < 0.0 else 1)
	_locked_facing = get_facing()
	facing_locked = true
	_update_weapon_facing(_locked_facing)
	_hit_targets.clear()
	_attack_damage = slash_combo_damage if animation_name == &"SlashCombo" else 1
	if animation_name == &"Attack":
		sword_pivot.rotation = 0.0
		sword.visible = true
		sword_hitbox.monitoring = true
		lunge_moving = true
	else:
		movement_locked = true
		if animation_name == &"HammerSmash":
			knockback_multiplier = hammer_knockback_multiplier
	animation_player.play(animation_name)

func _begin_swing() -> void:
	_hit_targets.clear()

# Called by the RocketJump animation when the hammer lands: the blast hits and the launch frees the Warrior to move.
func _rocket_launch() -> void:
	velocity.y = _scale_jump_velocity(rocket_jump_velocity)
	movement_locked = _previous_movement_locked

func _on_sword_contact(target: Node) -> void:
	_hit_enemy(target)

func _on_hammer_contact(target: Node) -> void:
	if target.is_in_group("player") or _hit_targets.has(target):
		return
	if target.is_in_group("barrier") and target.has_method("take_hit"):
		_hit_targets.append(target)
		target.take_hit(self)
	elif not _hit_enemy(target):
		_hit_targets.append(target)
	hammer_hit.emit(target)

# Returns whether the target was something that can be hit.
func _hit_enemy(target: Node) -> bool:
	if target.is_in_group("enemy_projectile") and target.has_method("reflect"):
		target.reflect(self)
		return true
	var hittable := target.is_in_group("enemy") or target.is_in_group("switch")
	if not hittable or not target.has_method("take_hit"):
		return false
	if not _hit_targets.has(target):
		_hit_targets.append(target)
		if _attack_damage > 1 and target is Enemy:
			(target as Enemy).take_damage(_attack_damage, self)
		else:
			target.take_hit(self)
	return true

func _on_animation_finished(_animation_name: StringName) -> void:
	_attack_active = false
	sword.visible = false
	hammer.visible = false
	sword_hitbox.set_deferred("monitoring", false)
	hammer_hitbox.set_deferred("monitoring", false)
	blast_area.set_deferred("monitoring", false)
	knockback_multiplier = 1.0
	lunge_moving = false
	horizontal_movement_override = false
	movement_locked = _previous_movement_locked
	facing_locked = _previous_facing_locked
	sword_pivot.rotation = 0.0
	hammer_pivot.rotation = 0.0
	_update_weapon_facing(get_facing())
	if lingering:
		end_lingering()

func _update_weapon_facing(direction: int) -> void:
	var mirror_x := 2.0 * animated_sprite.position.x
	sword_pivot.position.x = (
		_sword_pivot_right_position.x
		if direction >= 0
		else mirror_x - _sword_pivot_right_position.x
	)
	sword_pivot.scale.x = -1.0 if direction < 0 else 1.0
	hammer_facing.position.x = (
		_hammer_facing_right_position.x
		if direction >= 0
		else mirror_x - _hammer_facing_right_position.x
	)
	hammer_facing.scale.x = -1.0 if direction < 0 else 1.0
