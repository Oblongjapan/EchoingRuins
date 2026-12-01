extends CharacterBody2D
class_name PlayerCharacter

const TERRAIN_COLLISION_LAYER := 2
const ENEMY_PLATFORM_COLLISION_LAYER := 4
## Platforms that can be stood on and jumped up through. Scouts can drop through them.
const ONE_WAY_PLATFORM_COLLISION_LAYER := 5
## Blocks players and enemies but not projectiles (see PeepholeCollision).
const PEEPHOLE_COLLISION_LAYER := 6
## How far up or down a stick or d-pad must be held to count as a direction in a move (Z + down, X + up...).
const DIRECTION_INPUT_THRESHOLD := 0.5
const CLIMBING_Z_INDEX := 1
## Time spent in free fall without moving, inside solid collision, before an UnblockerMagnet starts pulling.
const STUCK_SECONDS := 0.3
const STUCK_MOVE_EPSILON := 0.25
## Solid bodies a stuck character is checked against: terrain, plus layer 1 for Doors and other fixed blocks.
const SOLID_OVERLAP_MASK := 1 | (1 << (TERRAIN_COLLISION_LAYER - 1))
## In an Updraft, gravity is scaled by this while falling...
const UPDRAFT_FALL_MULTIPLIER := 0.5
## ...and jumps reach this many times as high (the launch speed is scaled by its square root).
const UPDRAFT_JUMP_HEIGHT_MULTIPLIER := 1.5
## How quickly a character floating in an Updraft reaches its float speed.
const UPDRAFT_FLOAT_ACCELERATION := 300.0
## In a downward Updraft the inverse applies: gravity is scaled by this while rising (jumps reach less height)...
const DOWNDRAFT_RISE_GRAVITY_MULTIPLIER := UPDRAFT_JUMP_HEIGHT_MULTIPLIER
## ...and by this while falling.
const DOWNDRAFT_FALL_MULTIPLIER := 1.0 / UPDRAFT_FALL_MULTIPLIER
## In a sideways Updraft, walking speed is scaled by this with the current and by the other against it.
const SIDE_DRAFT_WITH_SPEED_MULTIPLIER := 1.5
const SIDE_DRAFT_AGAINST_SPEED_MULTIPLIER := 0.5
## The weak pushback of a sideways Updraft, as a fraction of the strong pushback that cancels out walking against it.
const SIDE_DRAFT_WEAK_PUSH_FRACTION := 0.5
## A High Power Updraft doubles every one of the effects above (a bonus of 1.5x becomes 2x, half the fall speed becomes a quarter...).
const HIGH_POWER_FACTOR := 2.0
const UPDRAFT_HIGH_POWER_FALL_MULTIPLIER := UPDRAFT_FALL_MULTIPLIER / HIGH_POWER_FACTOR
const UPDRAFT_HIGH_POWER_JUMP_HEIGHT_MULTIPLIER := 1.0 + (UPDRAFT_JUMP_HEIGHT_MULTIPLIER - 1.0) * HIGH_POWER_FACTOR
const DOWNDRAFT_HIGH_POWER_RISE_GRAVITY_MULTIPLIER := UPDRAFT_HIGH_POWER_JUMP_HEIGHT_MULTIPLIER
const DOWNDRAFT_HIGH_POWER_FALL_MULTIPLIER := DOWNDRAFT_FALL_MULTIPLIER * HIGH_POWER_FACTOR
const SIDE_DRAFT_HIGH_POWER_WITH_SPEED_MULTIPLIER := 1.0 + (SIDE_DRAFT_WITH_SPEED_MULTIPLIER - 1.0) * HIGH_POWER_FACTOR

@export var character_name: String = "Default"

@export_group("Movement")
## Turn off to lock horizontal movement entirely.
@export var can_move := true
## Horizontal speed in pixels per second.
@export var walk_speed := 100.0
## Vertical speed while climbing a ladder.
@export var climb_speed := 50.0
## Animation used on a ladder by forms with a dedicated climbing sprite.
@export var climb_animation: StringName = &""
## Offset to align the climbing sprite with the character's feet.
@export var climb_animation_offset := Vector2.ZERO
## Multiplier on the project gravity.
@export var gravity_scale := 1.0
## Terminal fall speed. 0 means uncapped.
@export var max_fall_speed := 0.0

@export_group("Jump")
## Turn off for characters that can't jump until upgraded.
@export var can_jump := true
## Upward launch speed (negative is up).
@export var jump_velocity := -200.0

@export_group("Shield Interaction")
## Scout-style forms enable this to be pushed by the thrown Shield when jumping off it.
@export var shield_jump_boost_enabled := false

@export_group("Carrying")
## Only the Scout can pick up Carryable objects; other forms show "My hands are full..".
@export var can_carry := false
@export_group("")

@export_group("Projectile")
## Special [X]: fire the projectile.
@export var can_shoot := true
## Special [X] + down: aim the projectile 45 degrees up when grounded, or 45 degrees down when airborne.
@export var can_angled_shot := false
@export var projectile_scene: PackedScene
@export_range(0.0, 1000.0, 1.0) var projectile_speed := 220.0
@export_range(1, 100, 1) var projectile_damage := 1
@export_range(0.0, 10.0, 0.05) var projectile_cooldown := 0.35
@export_range(0.1, 30.0, 0.1) var projectile_lifetime := 3.0
@export var projectile_spawn_offset := Vector2(12.0, 3.0)
@export var angled_projectile_spawn_offset := Vector2(12.0, 3.0)
@export_flags_2d_physics var projectile_collision_mask := 3
@export var projectile_hits_enemies := true
@export var projectile_hits_switches := true
@export var projectile_animation: StringName = &"fly"
@export var shoot_animation: StringName = &"Shoot"
@export var angled_shoot_animation: StringName = &""
@export_range(0, 100, 1) var projectile_fire_frame := 0
@export var can_shoot_while_climbing := true
@export_group("")

const DAMAGE_FLASH_DURATION := 0.6
const DAMAGE_FLASH_INTERVAL := 0.08
const DAMAGE_KNOCKBACK_SPEED := 120.0
const DAMAGE_KNOCKBACK_LIFT := 120.0
const DAMAGE_KNOCKBACK_DURATION := 0.2
const DAMAGE_KNOCKBACK_DECELERATION := 600.0
const HAZARD_LAUNCH_SPEED := 220.0
const HAZARD_LAUNCH_DURATION := 0.3
const ELECTRIC_SPARKS_SCRIPT := preload("res://Scripts/BaseGame/Characters/ElectricSparks.gd")
const BURNING_FLAMES_SCRIPT := preload("res://Scripts/BaseGame/Characters/BurningFlames.gd")
const DEATH_ANIMATION_DURATION := 0.8
const JUMP_ANIMATION := &"Jump"
const JUMP_START_ANIMATION := &"JumpStart"
const JUMP_RISE_ANIMATION := &"JumpRise"
const JUMP_RETURN_ANIMATION := &"JumpReturn"
const FALL_ANIMATION := &"Fall"
const LANDING_ANIMATION := &"Land"
const LANDING_CONTACT_ANIMATION := &"LandContact"
const LANDING_RAY_LENGTH := 4096.0
const LANDING_EARLY_MARGIN := 0.03
# Ignores the tiny downward speed gravity adds on the ground so standing doesn't trigger it.
const JUMP_ANIMATION_MIN_SPEED := 40.0
# A jump pressed this soon after walking off a ledge still counts as a ground jump.
const JUMP_COYOTE_TIME := 0.2

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D

var movement_locked := false
# Set by abilities (like blocking) that allow slower walking but no jumping or turning.
var jump_locked := false
var facing_locked := false
var idle_animation := &"idle"
var walk_animation := &"Walking"
var fall_animation := FALL_ANIMATION
var walk_animation_scale := 1.0
var speed_multiplier := 1.0
var air_boost := 0.0
var _jump_pending := false
var _jump_active := false
var _jump_windup_remaining := 0.0
var _jump_start_remaining := 0.0
var _coyote_time_remaining := 0.0
var _landing_animation_started := false
var _landing_contact_remaining := 0.0
var horizontal_movement_override := false
var horizontal_velocity_override := 0.0
var damage_flash_remaining := 0.0
var damage_flash_elapsed := 0.0
var damage_flash_visible := false
var damage_base_modulate := Color.WHITE
var knockback_remaining := 0.0
var knockback_velocity_x := 0.0
var _electric_sparks: Node2D
var _burning_flames: Node2D
var _projectile_cooldown_remaining := 0.0
var _shoot_animation_active := false
var _shoot_projectile_spawned := false
var _active_shoot_animation: StringName
var _shoot_facing := 1
var _shoot_aim := Vector2.RIGHT
var _default_z_index := 0
var _default_sprite_offset := Vector2.ZERO
var _is_ladder_climbing := false
var _terrain_collision_ignored := false
var _climbing_ladder: Node2D
var _top_collision_bypass_ladder: Node2D
var _updraft_physics_frame := -2
var _stuck_time := 0.0
var _stuck_last_position := Vector2.ZERO
var _unblock_magnet: UnblockerMagnet
var _downdraft_physics_frame := -2
var _side_draft_physics_frame := -2
var _side_draft_direction := 0.0
var _side_draft_strong_push := false
var _updraft_high_power := false
var _downdraft_high_power := false
var _side_draft_high_power := false

# Time Shift: set recording_buffer to capture this player's inputs, or set replaying
# with replay_frames (before adding to the tree) to play recorded inputs back instead of the keyboard.
var recording_buffer: Array[Dictionary] = []
var is_recording := false
var replaying := false
var replay_frames: Array[Dictionary] = []
var replay_index := 0
var input_state: Dictionary = {}
## While this isn't NAN the character ignores the keyboard and walks with it as its horizontal input (cutscenes).
var scripted_axis := NAN
## The Carryable this character is holding, set by the Carryable itself.
var carried_object: Carryable
## Process frame of the last pick up or drop; stops one interact press from dropping and re-grabbing.
var carry_changed_frame := -1
## True for a Shift Cancelled form: the player shapeshifted away mid-action, so this character plays the action out
## beside the active one on frozen inputs, then disappears. Any hit ends it early.
var lingering := false
## True while a lingering character stays for a fixed time rather than until its action is over.
var fixed_lingering := false
## Emitted just before a lingering character disappears, while it is still in the scene.
signal lingering_ended(player: PlayerCharacter)
var _lingering_input_state: Dictionary = {}
var _lingering_time_left := 0.0
## While true the keyboard's [Z] action is ignored (a queued action is waiting for the last Shapeshift).
var action_input_blocked := false
var _action_buffered := false

func _ready() -> void:
	add_to_group("player")
	platform_on_leave = CharacterBody2D.PLATFORM_ON_LEAVE_DO_NOTHING
	_default_z_index = z_index
	_default_sprite_offset = animated_sprite.offset
	set_collision_mask_value(TERRAIN_COLLISION_LAYER, true)
	set_collision_mask_value(ENEMY_PLATFORM_COLLISION_LAYER, true)
	set_collision_mask_value(ONE_WAY_PLATFORM_COLLISION_LAYER, true)
	set_collision_mask_value(PEEPHOLE_COLLISION_LAYER, true)
	animated_sprite.frame_changed.connect(_on_animated_sprite_frame_changed)
	animated_sprite.animation_finished.connect(_on_animated_sprite_animation_finished)
	animated_sprite.animation_looped.connect(_on_animated_sprite_animation_looped)

func get_center() -> Vector2:
	return collision_shape.global_position

func get_facing() -> int:
	return -1 if animated_sprite.flip_h else 1

func is_shoot_animation_active() -> bool:
	return _shoot_animation_active

## True while the character is in the middle of a melee attack (bosses defer to it on contact).
func is_attacking() -> bool:
	return false

## True while the character is in an action that can keep playing out after the player shapeshifts away (Shift Cancel).
func is_shift_cancellable() -> bool:
	return false

func enable_debug_upgrades() -> void:
	pass

## True in the air; climbing a ladder doesn't count.
func is_airborne() -> bool:
	return not is_on_floor() and not _is_ladder_climbing

## Keeps this character playing out its current action after the player shapeshifts away. With `fixed_seconds` it
## stays on screen, idle or not, for exactly that long instead (the Better Way fight's Shift Cancelling).
func begin_lingering(fixed_seconds := 0.0) -> void:
	lingering = true
	fixed_lingering = fixed_seconds > 0.0
	_lingering_input_state = _get_lingering_input_state()
	_lingering_time_left = fixed_seconds if fixed_lingering else _get_lingering_duration()

## Lets the next physics frame see a fresh [Z] action press, as if the key had just been hit.
func buffer_action() -> void:
	_action_buffered = true

func end_lingering() -> void:
	if is_queued_for_deletion():
		return
	lingering = false
	lingering_ended.emit(self)
	set_physics_process(false)
	drop_carried()
	queue_free()

# The inputs a lingering character keeps holding.
func _get_lingering_input_state() -> Dictionary:
	return {}

# Seconds a lingering character stays before disappearing. 0 means until its action finishes.
func _get_lingering_duration() -> float:
	return 0.0

func launch_away_from(incoming_direction: Vector2) -> void:
	var entry_direction := incoming_direction.normalized()
	if entry_direction.is_zero_approx():
		entry_direction = Vector2(float(get_facing()), 0.0)
	var launch_direction := -entry_direction
	knockback_velocity_x = launch_direction.x * HAZARD_LAUNCH_SPEED
	knockback_remaining = HAZARD_LAUNCH_DURATION
	velocity.y = launch_direction.y * HAZARD_LAUNCH_SPEED

## Electricity crackles over the character's body for `duration` seconds (see ElectricSparks.gd).
func start_electric_cooldown_effect(duration: float) -> void:
	if _electric_sparks == null:
		_electric_sparks = ELECTRIC_SPARKS_SCRIPT.new()
		add_child(_electric_sparks)
	var body := _get_visible_body_rect()
	# Whole pixels keep the sparks on the same pixel grid as the sprite.
	_electric_sparks.position = body.get_center().round()
	_electric_sparks.z_index = animated_sprite.z_index + 1
	_electric_sparks.start(duration, body.size * 0.5)

## Flames cling to the character for `duration` seconds (see BurningFlames.gd).
func start_burn_cooldown_effect(duration: float) -> void:
	if _burning_flames == null:
		_burning_flames = BURNING_FLAMES_SCRIPT.new()
		add_child(_burning_flames)
	var body := _get_visible_body_rect()
	_burning_flames.position = body.get_center().round()
	_burning_flames.z_index = animated_sprite.z_index + 1
	_burning_flames.start(duration, body.size * 0.5)

# The part of the current sprite frame that is actually drawn, in this character's coordinates.
func _get_visible_body_rect() -> Rect2:
	var frames := animated_sprite.sprite_frames
	if frames != null and frames.has_animation(animated_sprite.animation):
		var texture := frames.get_frame_texture(animated_sprite.animation, animated_sprite.frame)
		var image := texture.get_image() if texture != null else null
		if image != null:
			var used := Rect2(image.get_used_rect())
			if used.has_area():
				if animated_sprite.flip_h:
					used.position.x = image.get_width() - used.end.x
				var top_left := animated_sprite.position + animated_sprite.offset - Vector2(image.get_size()) * 0.5
				return Rect2(top_left + used.position, used.size)
	var shape_rect := collision_shape.shape.get_rect()
	return Rect2(collision_shape.position + shape_rect.position, shape_rect.size)

func take_hit(source: Node = null) -> void:
	try_take_hit(source)

func try_take_hit(_source: Node = null) -> bool:
	if lingering:
		var lingering_game := get_tree().get_first_node_in_group("game")
		if lingering_game != null and lingering_game.has_method("lingering_form_hit"):
			lingering_game.call("lingering_form_hit", self)
		else:
			end_lingering()
		return true
	if replaying:
		return false
	var game := get_tree().get_first_node_in_group("game")
	if game == null or not game.has_method("take_player_hit"):
		push_error("Player hit requires a Game node with take_player_hit().")
		return false
	return bool(game.call("take_player_hit", self, _source))

func apply_damage_feedback(source: Node = null) -> void:
	damage_base_modulate = animated_sprite.modulate
	damage_flash_remaining = DAMAGE_FLASH_DURATION
	damage_flash_elapsed = 0.0
	damage_flash_visible = true
	animated_sprite.modulate = Color(1.0, 0.25, 0.25, damage_base_modulate.a)

	var direction := -get_facing()
	if source is Node2D:
		direction = signf(global_position.x - (source as Node2D).global_position.x)
		if direction == 0.0:
			direction = -get_facing()
	knockback_velocity_x = direction * DAMAGE_KNOCKBACK_SPEED
	knockback_remaining = DAMAGE_KNOCKBACK_DURATION
	velocity.y = minf(velocity.y, -DAMAGE_KNOCKBACK_LIFT)

## Drops whatever is being carried in front of the character.
func drop_carried() -> void:
	if is_instance_valid(carried_object):
		carried_object.drop()
	carried_object = null

func begin_dying() -> void:
	drop_carried()
	if _electric_sparks != null:
		_electric_sparks.stop()
	if _burning_flames != null:
		_burning_flames.stop()
	set_physics_process(false)
	set_process(false)
	velocity = Vector2.ZERO
	animated_sprite.stop()
	var death_tween := create_tween().set_parallel(true)
	death_tween.tween_property(
		animated_sprite,
		"modulate",
		Color(1.0, 0.25, 0.25, 0.0),
		DEATH_ANIMATION_DURATION,
	)
	death_tween.tween_property(
		animated_sprite,
		"scale",
		Vector2.ZERO,
		DEATH_ANIMATION_DURATION,
	)
	death_tween.tween_property(
		animated_sprite,
		"rotation",
		TAU,
		DEATH_ANIMATION_DURATION,
	)

func _process(delta: float) -> void:
	if damage_flash_remaining <= 0.0:
		return
	damage_flash_remaining = maxf(0.0, damage_flash_remaining - delta)
	damage_flash_elapsed += delta
	while damage_flash_elapsed >= DAMAGE_FLASH_INTERVAL:
		damage_flash_elapsed -= DAMAGE_FLASH_INTERVAL
		damage_flash_visible = not damage_flash_visible
	if damage_flash_remaining == 0.0:
		animated_sprite.modulate = damage_base_modulate
	elif damage_flash_visible:
		animated_sprite.modulate = Color(1.0, 0.25, 0.25, damage_base_modulate.a)
	else:
		animated_sprite.modulate = damage_base_modulate

func set_facing(direction: int) -> void:
	animated_sprite.flip_h = direction < 0

# Horizontal velocity from a moving Shield platform we are standing on.
func _get_shield_jump_boost() -> float:
	if not shield_jump_boost_enabled:
		return 0.0
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		var collider = collision.get_collider()
		if collision.get_normal().y < -0.7 and collider is Node and collider.is_in_group("shield_platform"):
			return collider.get_jump_boost()
	return 0.0

func _physics_process(delta: float) -> void:
	if _unblock_magnet != null and _pull_toward_unblock_magnet(delta):
		return
	if lingering and _lingering_time_left > 0.0:
		_lingering_time_left -= delta
		if _lingering_time_left <= 0.0:
			end_lingering()
			return
	if not _update_input():
		return
	_before_move(delta)
	_move(delta)

# Latches this frame's inputs: live from the keyboard, or from the recording when replaying.
# Returns false once a replay has run out of frames (the ghost removes itself).
func _update_input() -> bool:
	if lingering:
		input_state = _lingering_input_state
		return true
	if replaying:
		if replay_index >= replay_frames.size():
			queue_free()
			return false
		input_state = replay_frames[replay_index]
		replay_index += 1
		return true
	if not is_nan(scripted_axis):
		input_state = {"axis": scripted_axis}
		return true

	var action_held := Input.is_action_pressed("action")
	var action_just := Input.is_action_just_pressed("action")
	if action_input_blocked:
		action_held = false
		action_just = false
	if _action_buffered:
		_action_buffered = false
		action_held = true
		action_just = true
	input_state = {
		"axis": Input.get_axis("ui_left", "ui_right"),
		"jump": Input.is_action_just_pressed("jump"),
		"climb": Input.get_axis("ui_down", "ui_up"),
		"action": action_held,
		"action_just": action_just,
		"special_just": Input.is_action_just_pressed("special"),
	}
	if is_recording:
		recording_buffer.append(input_state)
	return true

func get_input_axis() -> float:
	return input_state.get("axis", 0.0)

func is_jump_just_pressed() -> bool:
	return input_state.get("jump", false)

func get_climb_input() -> float:
	return input_state.get("climb", 0.0)

func is_action_held() -> bool:
	return input_state.get("action", false)

func is_action_just_pressed() -> bool:
	return input_state.get("action_just", false)

func is_special_just_pressed() -> bool:
	return input_state.get("special_just", false)

# Hook for form abilities; runs after inputs are latched and before movement.
func _before_move(delta: float) -> void:
	_projectile_cooldown_remaining = maxf(_projectile_cooldown_remaining - delta, 0.0)
	var climb_input := get_climb_input()
	var starting_ladder_climb := (
		climb_input != 0.0
		and get_input_axis() == 0.0
		and _get_overlapping_ladder(climb_input) != null
	)
	if (
		can_shoot
		and is_special_just_pressed()
		and (
			can_shoot_while_climbing
			or (not _is_ladder_climbing and not starting_ladder_climb)
		)
		and not movement_locked
		and not _shoot_animation_active
		and _projectile_cooldown_remaining == 0.0
	):
		_start_shoot_animation()

func _start_shoot_animation() -> void:
	var sprite_frames := animated_sprite.sprite_frames
	var angled_shot := (
		can_angled_shot
		and Economy.scout_angled_shot_unlocked
		and get_climb_input() < -DIRECTION_INPUT_THRESHOLD
	)
	_active_shoot_animation = (
		angled_shoot_animation if angled_shot and angled_shoot_animation != &"" else shoot_animation
	)
	if not sprite_frames.has_animation(_active_shoot_animation):
		push_error("%s has no shoot animation named '%s'." % [name, _active_shoot_animation])
		return
	if sprite_frames.get_frame_count(_active_shoot_animation) <= projectile_fire_frame:
		push_error(
			"%s shoot animation '%s' does not contain frame %d."
			% [name, _active_shoot_animation, projectile_fire_frame + 1]
		)
		return
	if sprite_frames.get_animation_speed(_active_shoot_animation) <= 0.0:
		push_error("%s shoot animation '%s' has no playback speed." % [name, _active_shoot_animation])
		return

	_shoot_animation_active = true
	_shoot_projectile_spawned = false
	_shoot_facing = get_facing()
	var input_direction := get_input_axis()
	if can_move and not facing_locked and input_direction != 0.0:
		_shoot_facing = -1 if input_direction < 0.0 else 1
		set_facing(_shoot_facing)
	_shoot_aim = Vector2(_shoot_facing, 0.0)
	if angled_shot:
		_shoot_aim = Vector2(_shoot_facing, 1.0 if not is_on_floor() else -1.0).normalized()
	animated_sprite.stop()
	animated_sprite.play(_active_shoot_animation)
	_on_animated_sprite_frame_changed()

func _on_animated_sprite_frame_changed() -> void:
	if (
		not _shoot_animation_active
		or _shoot_projectile_spawned
		or animated_sprite.animation != _active_shoot_animation
		or animated_sprite.frame != projectile_fire_frame
	):
		return
	_shoot_projectile_spawned = true
	_fire_projectile(_shoot_facing, _shoot_aim)

func _on_animated_sprite_animation_finished() -> void:
	if _shoot_animation_active and animated_sprite.animation == _active_shoot_animation:
		_shoot_animation_active = false

func _on_animated_sprite_animation_looped() -> void:
	if _shoot_animation_active and animated_sprite.animation == _active_shoot_animation:
		_shoot_animation_active = false
		animated_sprite.stop()

func _fire_projectile(facing: int, aim: Vector2) -> void:
	if projectile_scene == null:
		push_error("%s has no projectile scene assigned." % name)
		return

	var projectile_node := projectile_scene.instantiate()
	if not projectile_node is Area2D or not projectile_node.has_method("setup"):
		push_error("%s projectile scene must have an Area2D root with a setup method." % name)
		projectile_node.free()
		return
	var projectile_parent := get_tree().current_scene as Node2D
	if projectile_parent == null:
		projectile_parent = get_parent() as Node2D
	if projectile_parent == null:
		push_error("%s needs a Node2D parent to fire a projectile." % name)
		projectile_node.free()
		return

	var projectile := projectile_node as Area2D
	projectile.call(
		"setup",
		self,
		facing,
		projectile_speed,
		projectile_damage,
		projectile_lifetime,
		projectile_collision_mask,
		projectile_hits_enemies,
		projectile_hits_switches,
		projectile_animation,
		aim,
	)
	var spawn_offset := angled_projectile_spawn_offset if not is_zero_approx(aim.y) else projectile_spawn_offset
	projectile.position = projectile_parent.to_local(
		animated_sprite.global_position
		+ Vector2(spawn_offset.x * facing, spawn_offset.y)
	)
	projectile_parent.add_child(projectile)
	_projectile_cooldown_remaining = projectile_cooldown
	drop_carried()

func _get_gravity_scale() -> float:
	if is_in_updraft() and velocity.y > 0.0:
		return gravity_scale * _get_updraft_fall_multiplier()
	if is_in_downdraft():
		if velocity.y > 0.0:
			return gravity_scale * _get_downdraft_fall_multiplier()
		var rise_multiplier := DOWNDRAFT_HIGH_POWER_RISE_GRAVITY_MULTIPLIER if _downdraft_high_power else DOWNDRAFT_RISE_GRAVITY_MULTIPLIER
		return gravity_scale * rise_multiplier
	return gravity_scale

func _get_max_fall_speed() -> float:
	if velocity.y > 0.0 and is_in_updraft():
		return max_fall_speed * _get_updraft_fall_multiplier()
	if velocity.y > 0.0 and is_in_downdraft():
		return max_fall_speed * _get_downdraft_fall_multiplier()
	return max_fall_speed

func _get_updraft_fall_multiplier() -> float:
	return UPDRAFT_HIGH_POWER_FALL_MULTIPLIER if _updraft_high_power else UPDRAFT_FALL_MULTIPLIER

func _get_downdraft_fall_multiplier() -> float:
	return DOWNDRAFT_HIGH_POWER_FALL_MULTIPLIER if _downdraft_high_power else DOWNDRAFT_FALL_MULTIPLIER

## Called every physics frame by an Updraft the character is standing in. `direction` is where it blows.
## `strong_push` is set far enough into a sideways current that it cancels out walking against it.
## `high_power` doubles the current's effects; in a sideways current it pushes back even against walking.
func apply_updraft(direction := Vector2.UP, strong_push := false, high_power := false) -> void:
	var frame := Engine.get_physics_frames()
	if direction.x != 0.0:
		if _side_draft_physics_frame != frame:
			_side_draft_strong_push = false
			_side_draft_high_power = false
		_side_draft_physics_frame = frame
		_side_draft_direction = signf(direction.x)
		_side_draft_strong_push = _side_draft_strong_push or strong_push
		_side_draft_high_power = _side_draft_high_power or high_power
	elif direction.y > 0.0:
		if _downdraft_physics_frame != frame:
			_downdraft_high_power = false
		_downdraft_physics_frame = frame
		_downdraft_high_power = _downdraft_high_power or high_power
	else:
		if _updraft_physics_frame != frame:
			_updraft_high_power = false
		_updraft_physics_frame = frame
		_updraft_high_power = _updraft_high_power or high_power

## True inside an upward Updraft.
func is_in_updraft() -> bool:
	return Engine.get_physics_frames() - _updraft_physics_frame <= 1

## Carries over the Updraft `other` is in, so a Shapeshift doesn't spend frames outside the current while the
## Updraft finds the new body (walking against a sideways current would otherwise gain ground).
func inherit_draft_state(other: PlayerCharacter) -> void:
	_updraft_physics_frame = other._updraft_physics_frame
	_downdraft_physics_frame = other._downdraft_physics_frame
	_side_draft_physics_frame = other._side_draft_physics_frame
	_side_draft_direction = other._side_draft_direction
	_side_draft_strong_push = other._side_draft_strong_push
	_updraft_high_power = other._updraft_high_power
	_downdraft_high_power = other._downdraft_high_power
	_side_draft_high_power = other._side_draft_high_power

func is_in_downdraft() -> bool:
	return Engine.get_physics_frames() - _downdraft_physics_frame <= 1

func is_in_side_draft() -> bool:
	return Engine.get_physics_frames() - _side_draft_physics_frame <= 1

## Inside an Updraft that blows up or down, which carries the character through the air.
func is_in_vertical_draft() -> bool:
	return is_in_updraft() or is_in_downdraft()

## A body that holds back a downward Updraft while it is active (the Guardian's overhead Kite shield).
func get_downdraft_blocker() -> CollisionObject2D:
	return null

# Forms that can brace against a sideways Updraft don't walk slower against it.
func _is_side_draft_slowdown_negated() -> bool:
	return false

# Walk speed scale from a sideways Updraft for walking in `direction`.
func _get_side_draft_speed_multiplier(direction: float) -> float:
	if not is_in_side_draft() or direction == 0.0:
		return 1.0
	if signf(direction) == _side_draft_direction:
		return SIDE_DRAFT_HIGH_POWER_WITH_SPEED_MULTIPLIER if _side_draft_high_power else SIDE_DRAFT_WITH_SPEED_MULTIPLIER
	return 1.0 if _is_side_draft_slowdown_negated() else SIDE_DRAFT_AGAINST_SPEED_MULTIPLIER

# Horizontal speed a sideways Updraft adds. Its strong push exactly cancels walking against it (including a
# braced form's walk); the weak push, near the end of the current, is small enough to walk against.
# A High Power current always pushes at double the strong push, so walking against it still drifts backward.
func _get_side_draft_pushback() -> float:
	if not is_in_side_draft():
		return 0.0
	var negated := _is_side_draft_slowdown_negated()
	var against_speed := walk_speed * speed_multiplier * (1.0 if negated else SIDE_DRAFT_AGAINST_SPEED_MULTIPLIER)
	if _side_draft_high_power:
		return _side_draft_direction * against_speed * HIGH_POWER_FACTOR
	var strong := _side_draft_strong_push or negated
	return _side_draft_direction * against_speed * (1.0 if strong else SIDE_DRAFT_WEAK_PUSH_FRACTION)

# Scales an upward launch speed (negative is up) so a jump reaches more height while in an Updraft.
func _scale_jump_velocity(launch_velocity: float) -> float:
	if is_in_updraft():
		var height_multiplier := UPDRAFT_HIGH_POWER_JUMP_HEIGHT_MULTIPLIER if _updraft_high_power else UPDRAFT_JUMP_HEIGHT_MULTIPLIER
		return launch_velocity * sqrt(height_multiplier)
	return launch_velocity

# Upward speed an Updraft carries this character at, or 0 when it only slows their fall.
func _get_updraft_float_speed() -> float:
	return 0.0

func _get_time_to_landing() -> float:
	if velocity.y < 0.0 or collision_shape.shape == null:
		return INF

	var gravity := get_gravity().y * _get_gravity_scale()
	if gravity <= 0.0 and velocity.y <= 0.0:
		return INF

	var shape_bottom := collision_shape.shape.get_rect().end.y
	var feet_position := collision_shape.to_global(Vector2(0.0, shape_bottom))
	var query := PhysicsRayQueryParameters2D.create(
		feet_position,
		feet_position + Vector2.DOWN * LANDING_RAY_LENGTH,
		collision_mask,
	)
	query.exclude = [get_rid()]
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return INF

	var hit_position: Vector2 = hit["position"]
	var distance := maxf(feet_position.distance_to(hit_position), 0.0)
	if distance == 0.0:
		return 0.0
	if gravity <= 0.0:
		return distance / velocity.y

	var max_fall_speed := _get_max_fall_speed()
	if max_fall_speed > 0.0:
		if velocity.y >= max_fall_speed:
			return distance / max_fall_speed
		var time_to_speed_cap := (max_fall_speed - velocity.y) / gravity
		var distance_to_speed_cap := velocity.y * time_to_speed_cap + 0.5 * gravity * time_to_speed_cap * time_to_speed_cap
		if distance > distance_to_speed_cap:
			return time_to_speed_cap + (distance - distance_to_speed_cap) / max_fall_speed

	var discriminant := velocity.y * velocity.y + 2.0 * gravity * distance
	return 2.0 * distance / (velocity.y + sqrt(discriminant))

func _get_animation_duration(animation_name: StringName) -> float:
	var sprite_frames := animated_sprite.sprite_frames
	var animation_speed := sprite_frames.get_animation_speed(animation_name)
	if animation_speed <= 0.0:
		return 0.0

	var duration := 0.0
	for frame_index in sprite_frames.get_frame_count(animation_name):
		duration += sprite_frames.get_frame_duration(animation_name, frame_index)
	return duration / animation_speed

func _play_air_animation(animation_name: StringName) -> void:
	if animated_sprite.sprite_frames.has_animation(animation_name) and animated_sprite.animation != animation_name:
		animated_sprite.speed_scale = 1.0
		animated_sprite.play(animation_name)

func _is_landing_animation_active() -> bool:
	if _landing_animation_started or _landing_contact_remaining > 0.0:
		return true
	if not animated_sprite.is_playing():
		return false
	return (
		animated_sprite.animation == LANDING_ANIMATION
		or animated_sprite.animation == LANDING_CONTACT_ANIMATION
	)

func _launch_jump() -> void:
	air_boost = _get_shield_jump_boost()
	velocity.y = _scale_jump_velocity(jump_velocity)
	_jump_active = true
	_coyote_time_remaining = 0.0
	_jump_start_remaining = 0.0
	if animated_sprite.sprite_frames.has_animation(JUMP_START_ANIMATION):
		_jump_start_remaining = _get_animation_duration(JUMP_START_ANIMATION)
		_play_air_animation(JUMP_START_ANIMATION)
	else:
		_play_air_animation(JUMP_RISE_ANIMATION)

func _begin_jump() -> bool:
	_landing_contact_remaining = 0.0
	if animated_sprite.sprite_frames.has_animation(JUMP_ANIMATION):
		_jump_windup_remaining = _get_animation_duration(JUMP_ANIMATION)
		if _jump_windup_remaining > 0.0:
			_jump_pending = true
			velocity.y = 0.0
			animated_sprite.speed_scale = 1.0
			animated_sprite.play(JUMP_ANIMATION)
			return false
	_launch_jump()
	return true

func _update_air_animation(delta: float, just_launched: bool) -> void:
	if animated_sprite.animation == LANDING_ANIMATION or animated_sprite.animation == LANDING_CONTACT_ANIMATION:
		return
	if not _jump_active and absf(velocity.y) <= JUMP_ANIMATION_MIN_SPEED:
		return

	if velocity.y < 0.0:
		if animated_sprite.animation == JUMP_START_ANIMATION:
			if not just_launched:
				_jump_start_remaining = maxf(0.0, _jump_start_remaining - delta)
			if _jump_start_remaining > 0.0:
				return
		_play_air_animation(JUMP_RISE_ANIMATION)
		return

	var frames := animated_sprite.sprite_frames
	if frames.has_animation(LANDING_ANIMATION):
		var landing_duration := _get_animation_duration(LANDING_ANIMATION)
		var time_to_landing := _get_time_to_landing()
		if landing_duration > 0.0 and time_to_landing <= landing_duration + LANDING_EARLY_MARGIN:
			animated_sprite.speed_scale = landing_duration / maxf(time_to_landing, delta)
			_landing_animation_started = true
			animated_sprite.play(LANDING_ANIMATION)
			return
	if _jump_active and frames.has_animation(JUMP_RETURN_ANIMATION):
		_play_air_animation(JUMP_RETURN_ANIMATION)
	else:
		_play_air_animation(fall_animation)

func _move(delta: float) -> void:
	var input_locked := movement_locked or _shoot_animation_active
	var climb_input := get_climb_input() if not input_locked else 0.0
	var side_input := get_input_axis() if can_move and not input_locked else 0.0
	var candidate_ladder := _get_overlapping_ladder(climb_input)
	var jumping := _jump_pending or _jump_active or (not input_locked and is_jump_just_pressed())
	var landing_animation_active := _is_landing_animation_active()
	if jumping:
		_climbing_ladder = null
		_top_collision_bypass_ladder = null
	elif is_instance_valid(_climbing_ladder):
		if not bool(_climbing_ladder.call("is_player_in_climbable_area", self)):
			_climbing_ladder = null
	else:
		_climbing_ladder = null
	if (
		_climbing_ladder == null
		and candidate_ladder != null
		and not input_locked
		and not jumping
		and not landing_animation_active
		and climb_input != 0.0
		and side_input == 0.0
	):
		_climbing_ladder = candidate_ladder
	var ladder := candidate_ladder
	if is_instance_valid(_climbing_ladder):
		ladder = _climbing_ladder
	if (
		ladder != null
		and not input_locked
		and not jumping
		and climb_input != 0.0
		and side_input == 0.0
		and bool(ladder.call("is_player_in_top_input_area", self))
	):
		_top_collision_bypass_ladder = ladder
	var climbing := is_instance_valid(_climbing_ladder)
	var climb_moving := climbing and not input_locked and not jumping and climb_input != 0.0 and side_input == 0.0
	var keep_bottom_collision := false
	if climbing:
		var player_feet := collision_shape.to_global(Vector2(
			0.0,
			collision_shape.shape.get_rect().end.y,
		))
		# The bottom end of the Ladder only holds the character back from going further down. Climbing up
		# is never blocked, nor is going down while another Ladder continues below.
		keep_bottom_collision = (
			bool(ladder.call("is_point_in_bottom_half", player_feet))
			and climb_input <= 0.0
			and not _is_ladder_continuing_below(ladder, player_feet)
		)
	var ignore_terrain := (climbing or _is_bypassing_top_collision()) and not keep_bottom_collision
	var float_speed := _get_updraft_float_speed() if is_in_updraft() else 0.0
	if _updraft_high_power:
		float_speed *= HIGH_POWER_FACTOR
	if _is_ladder_climbing and not climbing:
		velocity.y = 0.0
	_set_ladder_state(climbing, ignore_terrain)
	if is_on_floor() and not _jump_pending:
		if _landing_animation_started or _jump_active:
			_landing_animation_started = false
			if animated_sprite.sprite_frames.has_animation(LANDING_CONTACT_ANIMATION):
				_landing_contact_remaining = _get_animation_duration(LANDING_CONTACT_ANIMATION)
				if not _shoot_animation_active:
					_play_air_animation(LANDING_CONTACT_ANIMATION)
		_jump_active = false
		_jump_start_remaining = 0.0
	if _jump_pending:
		velocity.y = 0.0
	elif float_speed > 0.0 and not climbing:
		velocity.y = move_toward(velocity.y, -float_speed, UPDRAFT_FLOAT_ACCELERATION * delta)
	elif not is_on_floor() and not climbing:
		velocity += get_gravity() * _get_gravity_scale() * delta
		var fall_speed_limit := _get_max_fall_speed()
		if fall_speed_limit > 0.0:
			velocity.y = minf(velocity.y, fall_speed_limit)
	else:
		air_boost = 0.0

	var is_knocked_back := knockback_remaining > 0.0
	if is_knocked_back:
		knockback_remaining = maxf(0.0, knockback_remaining - delta)
		knockback_velocity_x = move_toward(
			knockback_velocity_x,
			0.0,
			DAMAGE_KNOCKBACK_DECELERATION * delta,
		)

	var direction := 0.0
	var did_jump := false
	if is_on_floor():
		_coyote_time_remaining = JUMP_COYOTE_TIME
	elif _jump_active or climbing or velocity.y < 0.0:
		_coyote_time_remaining = 0.0
	else:
		_coyote_time_remaining = maxf(0.0, _coyote_time_remaining - delta)
	if _jump_pending:
		if input_locked or not is_on_floor():
			_jump_pending = false
			_jump_windup_remaining = 0.0
		else:
			_jump_windup_remaining = maxf(0.0, _jump_windup_remaining - delta)
			if _jump_windup_remaining == 0.0:
				_jump_pending = false
				_launch_jump()
				did_jump = true
	elif not input_locked and can_jump and not jump_locked and is_jump_just_pressed():
		if is_on_floor():
			if _begin_jump():
				did_jump = true
		elif _coyote_time_remaining > 0.0:
			# Just walked off a ledge: jump right away, skipping any windup that needs the floor.
			_landing_contact_remaining = 0.0
			_launch_jump()
			did_jump = true
	if not input_locked and can_move:
		direction = get_input_axis()

	if climb_moving:
		velocity.y = -climb_input * climb_speed
	elif climbing:
		velocity.y = 0.0

	if _shoot_animation_active:
		velocity.x = 0.0
	elif is_knocked_back:
		velocity.x = knockback_velocity_x
	elif horizontal_movement_override:
		velocity.x = horizontal_velocity_override
	elif direction:
		velocity.x = direction * walk_speed * speed_multiplier * _get_side_draft_speed_multiplier(direction) + air_boost
		if not facing_locked and not _shoot_animation_active:
			set_facing(-1 if direction < 0 else 1)
	else:
		velocity.x = air_boost

	if not climbing and not horizontal_movement_override:
		velocity.x += _get_side_draft_pushback()
	# Terrain is ignored while on a Ladder, so stepping off sideways mustn't carry the character into a wall.
	if climbing and velocity.x != 0.0 and _overlaps_solid_at(Vector2(velocity.x * delta, 0.0), SOLID_OVERLAP_MASK):
		velocity.x = 0.0
	if climbing and side_input == 0.0:
		var ladder_center_x := ladder.to_global(Vector2(8.0, 0.0)).x
		global_position.x += ladder_center_x - collision_shape.global_position.x
		velocity.x = 0.0

	if _shoot_animation_active and animated_sprite.animation != _active_shoot_animation:
		_shoot_animation_active = false

	var has_climb_animation := (
		climb_animation != &""
		and animated_sprite.sprite_frames.has_animation(climb_animation)
	)
	animated_sprite.offset = (
		_default_sprite_offset + climb_animation_offset
		if climbing and has_climb_animation
		else _default_sprite_offset
	)
	if climbing and has_climb_animation:
		if climb_moving:
			if animated_sprite.animation != climb_animation or not animated_sprite.is_playing():
				animated_sprite.speed_scale = 1.0
				animated_sprite.play(climb_animation)
		else:
			if animated_sprite.animation != climb_animation:
				animated_sprite.play(climb_animation)
			animated_sprite.stop()
			animated_sprite.frame = animated_sprite.sprite_frames.get_frame_count(climb_animation) - 1

	if not movement_locked:
		var airborne := not is_on_floor() and not climbing
		if _shoot_animation_active:
			pass
		elif climbing and has_climb_animation:
			pass
		elif _jump_pending:
			if animated_sprite.animation != JUMP_ANIMATION:
				animated_sprite.speed_scale = 1.0
				animated_sprite.play(JUMP_ANIMATION)
		elif did_jump:
			pass
		elif airborne:
			_update_air_animation(delta, false)
		elif _landing_contact_remaining > 0.0:
			_landing_contact_remaining = maxf(0.0, _landing_contact_remaining - delta)
			if animated_sprite.animation != LANDING_CONTACT_ANIMATION:
				_play_air_animation(LANDING_CONTACT_ANIMATION)
		elif direction != 0.0 or (horizontal_movement_override and velocity.x != 0.0):
			if is_on_floor():
				animated_sprite.speed_scale = walk_animation_scale
				animated_sprite.play(walk_animation)
		elif is_on_floor() or animated_sprite.animation == walk_animation:
			# Hard stop: no input means idle immediately, even if the floor check flickers.
			animated_sprite.speed_scale = 1.0
			animated_sprite.play(idle_animation)

	move_and_slide()
	_update_stuck_state(delta)

# Watches for being wedged inside a wall (a closing Door can push the character into one): airborne,
# not moving, and overlapping solid collision. An UnblockerMagnet in reach then pulls the character out.
func _update_stuck_state(delta: float) -> void:
	var moved := global_position.distance_to(_stuck_last_position) > STUCK_MOVE_EPSILON
	_stuck_last_position = global_position
	if replaying or lingering or moved or is_on_floor() or _is_ladder_climbing:
		_stuck_time = 0.0
		return
	_stuck_time += delta
	if _stuck_time < STUCK_SECONDS or not _is_overlapping_solid():
		return
	_unblock_magnet = UnblockerMagnet.find_near(get_tree(), get_center())
	_stuck_time = 0.0

# Moves a stuck character toward its magnet. Returns false once it is free (or the magnet is gone).
func _pull_toward_unblock_magnet(delta: float) -> bool:
	var offset := Vector2.ZERO
	if is_instance_valid(_unblock_magnet):
		offset = _unblock_magnet.global_position - get_center()
	if offset.length() < 0.5 or not _is_overlapping_solid():
		_unblock_magnet = null
		_stuck_time = 0.0
		_stuck_last_position = global_position
		return false
	velocity = Vector2.ZERO
	global_position += offset.limit_length(UnblockerMagnet.PULL_SPEED * delta)
	return true

func _is_overlapping_solid() -> bool:
	return _overlaps_solid_at(Vector2.ZERO, SOLID_OVERLAP_MASK)

# Whether the body, moved by `motion`, would overlap terrain or Doors. Works while the terrain bit is
# off the character's own mask (climbing a Ladder).
func _overlaps_solid_at(motion: Vector2, mask: int) -> bool:
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = collision_shape.shape
	query.transform = collision_shape.global_transform.translated(motion)
	query.collision_mask = mask
	query.exclude = [get_rid()]
	for hit in get_world_2d().direct_space_state.intersect_shape(query, 8):
		var collider: Object = hit["collider"]
		if collider is TileMapLayer or collider is Door or (collider is StaticBody2D and not collider is AnimatableBody2D):
			return true
	return false

func _is_ladder_continuing_below(current: Node2D, feet: Vector2) -> bool:
	var probe := feet + Vector2(0.0, Ladder.SECTION_SIZE / 2.0)
	for node in get_tree().get_nodes_in_group("ladders"):
		if node != current and node.has_method("contains_point") and bool(node.call("contains_point", probe)):
			return true
	return false

func _get_overlapping_ladder(climb_input: float) -> Node2D:
	for node in get_tree().get_nodes_in_group("ladders"):
		if node is Node2D and node.has_method("can_player_climb"):
			if node.call("can_player_climb", self, climb_input):
				return node
	return null

func _is_bypassing_top_collision() -> bool:
	if not is_instance_valid(_top_collision_bypass_ladder):
		_top_collision_bypass_ladder = null
		return false
	if bool(_top_collision_bypass_ladder.call("is_player_in_top_input_area", self)):
		return true
	_top_collision_bypass_ladder = null
	return false

func _set_ladder_state(climbing: bool, ignore_terrain: bool) -> void:
	if _is_ladder_climbing != climbing:
		_is_ladder_climbing = climbing
		z_index = CLIMBING_Z_INDEX if climbing else _default_z_index
	if _terrain_collision_ignored != ignore_terrain:
		_terrain_collision_ignored = ignore_terrain
		set_collision_mask_value(TERRAIN_COLLISION_LAYER, not ignore_terrain)
		set_collision_mask_value(ONE_WAY_PLATFORM_COLLISION_LAYER, not ignore_terrain)
