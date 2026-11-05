extends CharacterBody2D
class_name PlayerCharacter

@export var character_name: String = "Default"
@export var walking_texture: Texture2D
@export var idle_texture: Texture2D

@export_group("Movement")
## Turn off to lock horizontal movement entirely.
@export var can_move := true
## Horizontal speed in pixels per second.
@export var walk_speed := 100.0
## How fast horizontal speed drops to zero when no direction is held (pixels per second, per frame step).
@export var deceleration := 100.0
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
@export_group("")

const DAMAGE_FLASH_DURATION := 0.6
const DAMAGE_FLASH_INTERVAL := 0.08
const DAMAGE_KNOCKBACK_SPEED := 120.0
const DAMAGE_KNOCKBACK_LIFT := 120.0
const DAMAGE_KNOCKBACK_DURATION := 0.2
const DAMAGE_KNOCKBACK_DECELERATION := 600.0
const DEATH_ANIMATION_DURATION := 0.8

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D

var movement_locked := false
# Set by abilities (like blocking) that allow slower walking but no jumping or turning.
var jump_locked := false
var facing_locked := false
var idle_animation := &"idle"
var walk_animation_scale := 1.0
var speed_multiplier := 1.0
var air_boost := 0.0
var horizontal_movement_override := false
var horizontal_velocity_override := 0.0
var damage_flash_remaining := 0.0
var damage_flash_elapsed := 0.0
var damage_flash_visible := false
var damage_base_modulate := Color.WHITE
var knockback_remaining := 0.0
var knockback_velocity_x := 0.0

# Time Shift: set recording_buffer to capture this player's inputs, or set replaying
# with replay_frames (before adding to the tree) to play recorded inputs back instead of the keyboard.
var recording_buffer: Array[Dictionary] = []
var is_recording := false
var replaying := false
var replay_frames: Array[Dictionary] = []
var replay_index := 0
var input_state: Dictionary = {}

func _ready() -> void:
	add_to_group("player")
	platform_on_leave = CharacterBody2D.PLATFORM_ON_LEAVE_DO_NOTHING
	var frames := SpriteFrames.new()
	frames.add_animation("Walking")
	frames.set_animation_speed("Walking", 5.0)
	frames.set_animation_loop("Walking", true)
	for frame_x in [8, 16]:
		frames.add_frame("Walking", _get_frame(walking_texture, frame_x))

	frames.add_animation("idle")
	frames.set_animation_speed("idle", 5.0)
	frames.set_animation_loop("idle", true)
	frames.add_frame("idle", _get_frame(idle_texture, 0), 3.0)
	frames.add_frame("idle", _get_frame(idle_texture, 8))
	animated_sprite.sprite_frames = frames
	animated_sprite.play("idle")

func _get_frame(texture: Texture2D, frame_x: int) -> AtlasTexture:
	var frame := AtlasTexture.new()
	frame.atlas = texture
	frame.region = Rect2(frame_x, 0, 8, 8)
	return frame

func get_center() -> Vector2:
	return collision_shape.global_position

func get_facing() -> int:
	return -1 if animated_sprite.flip_h else 1

func take_hit(_source: Node = null) -> void:
	if replaying:
		return
	var game := get_tree().get_first_node_in_group("game")
	if game == null or not game.has_method("take_player_hit"):
		push_error("Player hit requires a Game node with take_player_hit().")
		return
	game.call("take_player_hit", self, _source)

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

func begin_dying() -> void:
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
	if not _update_input():
		return
	_before_move(delta)
	_move(delta)

# Latches this frame's inputs: live from the keyboard, or from the recording when replaying.
# Returns false once a replay has run out of frames (the ghost removes itself).
func _update_input() -> bool:
	if replaying:
		if replay_index >= replay_frames.size():
			queue_free()
			return false
		input_state = replay_frames[replay_index]
		replay_index += 1
		return true

	input_state = {
		"axis": Input.get_axis("ui_left", "ui_right"),
		"jump": Input.is_action_just_pressed("ui_up"),
		"action": Input.is_action_pressed("action"),
		"action_just": Input.is_action_just_pressed("action"),
		"special_just": Input.is_action_just_pressed("special"),
	}
	if is_recording:
		recording_buffer.append(input_state)
	return true

func get_input_axis() -> float:
	return input_state.get("axis", 0.0)

func is_jump_just_pressed() -> bool:
	return input_state.get("jump", false)

func is_action_held() -> bool:
	return input_state.get("action", false)

func is_action_just_pressed() -> bool:
	return input_state.get("action_just", false)

func is_special_just_pressed() -> bool:
	return input_state.get("special_just", false)

# Hook for form abilities; runs after inputs are latched and before movement.
func _before_move(_delta: float) -> void:
	pass

func _move(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * gravity_scale * delta
		if max_fall_speed > 0.0:
			velocity.y = minf(velocity.y, max_fall_speed)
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
	if not movement_locked:
		if can_jump and not jump_locked and is_jump_just_pressed() and is_on_floor():
			air_boost = _get_shield_jump_boost()
			velocity.y = jump_velocity
		if can_move:
			direction = get_input_axis()

	if is_knocked_back:
		velocity.x = knockback_velocity_x
	elif horizontal_movement_override:
		velocity.x = horizontal_velocity_override
	elif direction:
		velocity.x = direction * walk_speed * speed_multiplier + air_boost
		if not facing_locked:
			set_facing(-1 if direction < 0 else 1)
	else:
		velocity.x = move_toward(velocity.x - air_boost, 0, deceleration) + air_boost

	if is_on_floor() and not movement_locked:
		if velocity.x != 0:
			animated_sprite.speed_scale = walk_animation_scale
			animated_sprite.play("Walking")
		else:
			animated_sprite.speed_scale = 1.0
			animated_sprite.play(idle_animation)

	move_and_slide()
