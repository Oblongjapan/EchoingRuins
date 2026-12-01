extends "res://Scripts/BaseGame/Characters/PlayerCharacter.gd"

const SHIELD_TOSS_SCENE := preload("res://Scenes/BaseGame/Objects/Projectiles/ShieldToss.tscn")
const BLOCK_OFFSET := Vector2(11.0, -5.0)
const BLOCK_OVERHEAD_OFFSET := Vector2(0.0, -14.0)
## Gap left between the shield and an enemy that is pushed out past it.
const PUSH_OUT_MARGIN := 0.5
## Fall speed multiplier while holding the shield overhead in a downward Updraft.
const KITE_DOWNDRAFT_FALL_MULTIPLIER := 1.5
## How long a Shift Cancelled Guardian keeps blocking after the player shapeshifts away.
const SHIFT_CANCEL_BLOCK_SECONDS := 3.0
# Animation names shared by the three Guardian sprite frames.
const IDLE_ANIMATION := &"Idle"
const WALKING_ANIMATION := &"Walking"
const WALKING_NO_SHIELD_ANIMATION := &"Walking No Shield"
const BLOCK_ANIMATION := &"Block"
const OVERHEAD_ANIMATION := &"Overhead"
const OVERHEAD_WALK_ANIMATION := &"Overhead Walk"
const TOSS_ANIMATION := &"Toss"
const TOSS_HOLD_FRAME := 3
const TOSS_RELEASE_START_FRAME := 4
const TOSS_RELEASE_FRAME_COUNT := 2
const FLOAT_ANIMATION := &"Float"
const HURT_ANIMATION := &"Hurt"
# Animations that draw the shield held above the head.
const OVERHEAD_SPRITE_ANIMATIONS: Array[StringName] = [FLOAT_ANIMATION, OVERHEAD_ANIMATION, OVERHEAD_WALK_ANIMATION]

@export_group("Shield")
## Turns on once the Guardian boss is beaten: the Kite Shield replaces the Default Shield for the rest of the game
## and unlocks the overhead Block Stance (Kite).
@export var kite_shield_enabled := false:
	set(value):
		kite_shield_enabled = value
		if is_node_ready():
			_refresh_sprite_frames()
## Sprite frames while holding the Default Shield.
@export var default_shield_frames: SpriteFrames
## Sprite frames while holding the Kite Shield.
@export var kite_shield_frames: SpriteFrames
## Sprite frames while the shield is thrown (and the Guardian has empty hands).
@export var no_shield_frames: SpriteFrames
## Standalone sprite used by the thrown Default Shield.
@export var default_shield_toss_texture: Texture2D
## Standalone sprite used by the thrown Kite Shield.
@export var kite_shield_toss_texture: Texture2D

@export_group("Abilities")
@export var can_block := true
@export var can_shield_toss := true
## Special [X] + up or down: throw the shield at an angle instead of straight ahead.
@export var can_angled_toss := true
@export_range(0.0, 90.0, 1.0) var angled_toss_degrees := 30.0
## Action [Z] + up: hold the shield above your head to block attacks from above (Block Stance, Kite).
@export var can_kite := true
## Allows holding the shield overhead to slow the Guardian's fall.
@export var can_shield_float := true
## Multiplier applied to downward speed and gravity while shield floating.
@export_range(0.0, 1.0, 0.05) var slow_fall_multiplier := 0.5
## Upward speed (pixels per second) an Updraft carries the Guardian at while the shield is held overhead.
@export_range(0.0, 200.0, 1.0) var updraft_float_speed := 40.0
## Walk speed multiplier while blocking (0 = stand still, 1 = full speed). You can't jump or turn while blocking.
@export_range(0.0, 1.0, 0.05) var block_move_speed_multiplier := 0.4
## Walk animation speed multiplier while blocking (1 = normal walk animation speed).
@export_range(0.1, 1.0, 0.05) var block_walk_animation_speed := 0.5
@export_group("")

@onready var held_shield: HeldShield = $HeldShield
@onready var block_audio: AudioStreamPlayer2D = $BlockAudio

var blocking := false
var block_facing := 1
var overhead_shield: Node
var _toss_animation_remaining := 0.0
var _toss_release_animation_started := false
var _toss_movement_lock_active := false
var _toss_previous_movement_locked := false

func enable_debug_upgrades() -> void:
	kite_shield_enabled = true
	can_block = true
	can_shield_toss = true
	can_angled_toss = true
	can_kite = true
	can_shield_float = true

# The Kite stance unlocks with the Guardian boss; angled toss is a Special upgrade on the Collectible track.
func _apply_story_unlocks() -> void:
	var boss_defeated := Economy.is_story_form_unlocked(Economy.FORM_GUARDIAN_PLUS)
	kite_shield_enabled = boss_defeated
	can_kite = boss_defeated
	can_angled_toss = Economy.guardian_angled_toss_unlocked

# The raised shield stops enemy attacks coming from the side it faces. An overhead shield doesn't.
func take_hit(source: Node = null) -> void:
	try_take_hit(source)

func try_take_hit(source: Node = null) -> bool:
	if _is_blocking_enemy_attack(source):
		return false
	return super.try_take_hit(source)

func _is_blocking_enemy_attack(source: Node) -> bool:
	var attacker := source as Node2D
	var is_blockable := attacker != null and (
		attacker.is_in_group("enemy")
		or attacker.is_in_group("enemy_projectile")
		or attacker.is_in_group("boss_projectile")
	)
	if not blocking or not is_blockable or _is_shield_overhead():
		return false
	return (attacker.global_position.x - get_center().x) * block_facing >= 0.0

func _is_shield_overhead() -> bool:
	return can_kite and kite_shield_enabled and get_climb_input() > DIRECTION_INPUT_THRESHOLD

# Blocking can keep going after a Shapeshift, holding the same stance and walking the way it was. A Shield Toss that
# hasn't finished its throw animation plays it out too, so the Guardian doesn't vanish mid-throw.
func is_shift_cancellable() -> bool:
	return blocking or _is_toss_animation_playing()

func _is_toss_animation_playing() -> bool:
	return _toss_animation_remaining > 0.0 and _get_active_toss() != null

# A hit during the toss's startup interrupts it. Once the shield has been thrown, it carries on.
func apply_damage_feedback(source: Node = null) -> void:
	super.apply_damage_feedback(source)
	for toss in _get_own_tosses():
		if toss != overhead_shield and toss.elapsed < toss.HOLD_END:
			toss.queue_free()
	if _toss_movement_lock_active and _get_active_toss() == null:
		_toss_animation_remaining = 0.0
		_toss_release_animation_started = false
		_restore_toss_movement_lock()

func _get_lingering_input_state() -> Dictionary:
	if not blocking:
		return {"axis": 0.0, "climb": 0.0}
	return {
		"axis": get_input_axis(),
		"climb": get_climb_input(),
		"action": true,
	}

# A lingering toss has no timer: it ends once the throw animation has played (see _move).
func _get_lingering_duration() -> float:
	return SHIFT_CANCEL_BLOCK_SECONDS if blocking else 0.0

func _ready() -> void:
	super._ready()
	_apply_story_unlocks()
	Economy.story_changed.connect(_apply_story_unlocks)
	add_collision_exception_with(held_shield)
	held_shield.contacted.connect(_on_block_contact)
	block_audio.volume_db = SoundLevels.db(&"shield_block")
	_set_blocking(false)
	_refresh_sprite_frames()

func _move(delta: float) -> void:
	var toss := _get_active_toss()
	if toss == null:
		_toss_animation_remaining = 0.0
		_toss_release_animation_started = false
		_restore_toss_movement_lock()
	else:
		_toss_animation_remaining = maxf(0.0, _toss_animation_remaining - delta)
		if _toss_movement_lock_active and _toss_animation_remaining <= 0.0:
			_restore_toss_movement_lock()
	_update_animations()
	super._move(delta)
	toss = _get_active_toss()
	if toss != null and knockback_remaining <= 0.0:
		if toss.elapsed < toss.HOLD_END:
			animated_sprite.speed_scale = 1.0
			animated_sprite.play(TOSS_ANIMATION)
			animated_sprite.stop()
			var toss_frame := mini(
				_get_animation_frame_at_time(no_shield_frames, TOSS_ANIMATION, toss.elapsed),
				TOSS_HOLD_FRAME,
			)
			animated_sprite.set_frame_and_progress(toss_frame, 0.0)
		elif not _toss_release_animation_started:
			_toss_release_animation_started = true
			animated_sprite.speed_scale = 1.0
			var release_frame := maxi(
				0,
				no_shield_frames.get_frame_count(TOSS_ANIMATION) - TOSS_RELEASE_FRAME_COUNT,
			)
			_toss_animation_remaining = _get_animation_length(
				no_shield_frames,
				TOSS_ANIMATION,
				release_frame,
			)
			animated_sprite.play(TOSS_ANIMATION)
			animated_sprite.set_frame_and_progress(release_frame, 0.0)
	# Rising in an Updraft or hovering at a low speed isn't a fall, so the base animations don't cover it.
	if fall_animation == FLOAT_ANIMATION and is_airborne():
		_play_air_animation(FLOAT_ANIMATION)
	elif fall_animation == FALL_ANIMATION and is_airborne() and OVERHEAD_SPRITE_ANIMATIONS.has(animated_sprite.animation):
		# Slow falls don't switch animations by themselves, which would leave the shield drawn overhead.
		_play_air_animation(FALL_ANIMATION)
	if lingering and not fixed_lingering and not blocking and _toss_animation_remaining <= 0.0:
		end_lingering()

# Picks the sprite sheet and the animations the base character plays for standing, walking and falling.
func _update_animations() -> void:
	_refresh_sprite_frames()
	var idle := IDLE_ANIMATION
	var walk := WALKING_NO_SHIELD_ANIMATION if _is_shield_thrown() else WALKING_ANIMATION
	var fall := FALL_ANIMATION
	if blocking:
		idle = OVERHEAD_ANIMATION if _is_shield_overhead() else BLOCK_ANIMATION
		if _is_shield_overhead():
			walk = OVERHEAD_WALK_ANIMATION
	elif _is_overhead_shield_raised():
		fall = FLOAT_ANIMATION
	if _toss_animation_remaining > 0.0:
		idle = TOSS_ANIMATION
		walk = TOSS_ANIMATION
		fall = TOSS_ANIMATION
	if knockback_remaining > 0.0:
		idle = HURT_ANIMATION
		walk = HURT_ANIMATION
		fall = HURT_ANIMATION
	idle_animation = idle
	walk_animation = walk
	fall_animation = fall

# The shield flying around (or stuck in a wall) leaves the Guardian empty handed. The shield raised overhead while floating doesn't count.
func _is_shield_thrown() -> bool:
	return _get_active_toss() != null

func _get_active_toss() -> Node:
	for toss in _get_own_tosses():
		if toss != overhead_shield:
			return toss
	return null

func _is_overhead_shield_raised() -> bool:
	return is_instance_valid(overhead_shield) and not overhead_shield.is_queued_for_deletion()

# All three sheets share the same animations and frame positions, so swapping keeps the current animation going.
func _refresh_sprite_frames() -> void:
	var frames := no_shield_frames if _is_shield_thrown() else (kite_shield_frames if kite_shield_enabled else default_shield_frames)
	if frames == null or animated_sprite.sprite_frames == frames:
		return
	var animation := animated_sprite.animation
	var frame := animated_sprite.frame
	var progress := animated_sprite.frame_progress
	animated_sprite.sprite_frames = frames
	if frames.has_animation(animation):
		animated_sprite.animation = animation
		animated_sprite.set_frame_and_progress(frame, progress)

func _get_animation_length(
	frames: SpriteFrames,
	animation_name: StringName,
	first_frame := 0,
	last_frame := -1,
) -> float:
	var speed := frames.get_animation_speed(animation_name)
	if speed <= 0.0:
		return 0.0
	var duration := 0.0
	var end_frame := frames.get_frame_count(animation_name)
	if last_frame >= 0:
		end_frame = mini(last_frame, end_frame)
	for frame_index in range(first_frame, end_frame):
		duration += frames.get_frame_duration(animation_name, frame_index)
	return duration / speed

func _get_animation_frame_at_time(
	frames: SpriteFrames,
	animation_name: StringName,
	time: float,
) -> int:
	var speed := frames.get_animation_speed(animation_name)
	var frame_time := maxf(0.0, time) * speed
	for frame_index in frames.get_frame_count(animation_name):
		var duration := frames.get_frame_duration(animation_name, frame_index)
		if frame_time < duration:
			return frame_index
		frame_time -= duration
	return frames.get_frame_count(animation_name) - 1

func _before_move(_delta: float) -> void:
	var want_overhead_shield := can_shield_float and can_shield_toss and not is_on_floor() and is_action_held()
	if want_overhead_shield:
		if blocking:
			_set_blocking(false)
		_show_overhead_shield()
	else:
		_hide_overhead_shield()

	var toss_active := not _get_own_tosses().is_empty()
	var want_block := can_block and is_action_held() and not want_overhead_shield and not toss_active
	if want_block != blocking:
		_set_blocking(want_block)
	if blocking:
		_update_block_position()
		_push_enemies_out_of_shield()
	if is_special_just_pressed() and not want_overhead_shield:
		if toss_active:
			_recall_shield()
		elif can_shield_toss and not blocking:
			_shield_toss()

func _get_gravity_scale() -> float:
	return super() * _get_shield_float_fall_multiplier()

func _get_max_fall_speed() -> float:
	return super() * _get_shield_float_fall_multiplier()

# The shield held overhead slows a fall, but in a downward Updraft it catches the draft and speeds the fall instead.
func _get_shield_float_fall_multiplier() -> float:
	if not can_shield_float or velocity.y <= 0.0 or not is_action_held():
		return 1.0
	return KITE_DOWNDRAFT_FALL_MULTIPLIER if is_in_downdraft() else slow_fall_multiplier

func _is_side_draft_slowdown_negated() -> bool:
	return blocking

# The Kite Block Stance's overhead shield blocks a downward Updraft above it.
func get_downdraft_blocker() -> CollisionObject2D:
	if blocking and _is_shield_overhead():
		return held_shield
	return null

# Holding the shield overhead (Kite Block Stance, or the shield raised while airborne) lets an Updraft carry the Guardian up.
func _get_updraft_float_speed() -> float:
	if _is_overhead_shield_raised() or (blocking and _is_shield_overhead()):
		return updraft_float_speed
	return 0.0

# A replayed Guardian only manages the shields it threw. The live Guardian manages every shield that
# isn't a replay's (including ones left behind by an earlier form), and recalls replays' shields too.
func _get_own_tosses() -> Array[Node]:
	var tosses: Array[Node] = []
	for toss in get_tree().get_nodes_in_group("shield_toss"):
		var thrower_node = toss.thrower
		var thrown_by_replay: bool = is_instance_valid(thrower_node) and thrower_node.replaying
		var owned: bool = (toss.thrower == self) if replaying else not thrown_by_replay
		if owned and not toss.is_queued_for_deletion():
			tosses.append(toss)
	return tosses

func _show_overhead_shield() -> void:
	if is_instance_valid(overhead_shield):
		return
	overhead_shield = SHIELD_TOSS_SCENE.instantiate()
	overhead_shield.position = collision_shape.position + overhead_shield.OVERHEAD_OFFSET
	add_child(overhead_shield)
	add_collision_exception_with(overhead_shield)
	overhead_shield.add_collision_exception_with(self)
	overhead_shield.setup_held_overhead(get_center(), self)

func _hide_overhead_shield() -> void:
	if is_instance_valid(overhead_shield):
		# Freed at the end of the frame; the platform shouldn't linger until then.
		overhead_shield.platform_shape.disabled = true
		overhead_shield.queue_free()
	overhead_shield = null

func _recall_shield() -> void:
	var tosses := _get_own_tosses()
	if not replaying:
		tosses = get_tree().get_nodes_in_group("shield_toss")
	for toss in tosses:
		toss.recall()

func _set_blocking(active: bool) -> void:
	blocking = active
	jump_locked = active
	facing_locked = active
	speed_multiplier = block_move_speed_multiplier if active else 1.0
	walk_animation_scale = block_walk_animation_speed if active else 1.0
	held_shield.set_active(active)
	if not active:
		return

	block_audio.play()
	block_facing = get_facing()
	_update_block_position()
	held_shield.reset_physics_interpolation()

func _update_block_position() -> void:
	if _is_shield_overhead():
		held_shield.place(collision_shape.position + BLOCK_OVERHEAD_OFFSET, true)
	else:
		held_shield.place(collision_shape.position + Vector2(BLOCK_OFFSET.x * block_facing, BLOCK_OFFSET.y), false)

# The forward shield only holds enemies back from the front. An enemy that is between the Guardian and the shield when
# it goes up (a last-second Block) or that the shield walks into would stay stuck inside it, so it is moved out past it.
func _push_enemies_out_of_shield() -> void:
	if _is_shield_overhead() or held_shield.forward_shape.disabled:
		return
	var shield_rect: Rect2 = held_shield.forward_shape.global_transform * held_shield.forward_shape.shape.get_rect()
	var far_x := shield_rect.end.x if block_facing > 0 else shield_rect.position.x
	var near_x := get_center().x
	var zone := Rect2(minf(near_x, far_x), shield_rect.position.y, absf(far_x - near_x), shield_rect.size.y)
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Enemy
		if enemy == null or not enemy.is_alive():
			continue
		var enemy_shape := enemy.get_node_or_null("CollisionShape2D") as CollisionShape2D
		if enemy_shape == null:
			continue
		var enemy_rect: Rect2 = enemy_shape.global_transform * enemy_shape.shape.get_rect()
		if not zone.intersects(enemy_rect) or (enemy_rect.get_center().x - near_x) * block_facing < 0.0:
			continue
		var enemy_edge := enemy_rect.position.x if block_facing > 0 else enemy_rect.end.x
		enemy.add_collision_exception_with(held_shield)
		enemy.move_and_collide(Vector2(far_x - enemy_edge + block_facing * PUSH_OUT_MARGIN, 0.0))
		enemy.remove_collision_exception_with(held_shield)

func _on_block_contact(target: Node2D) -> void:
	if target.is_in_group("projectile"):
		target.queue_free()
	elif target.is_in_group("enemy") and target.has_method("repel"):
		var away := signf(target.global_position.x - held_shield.global_position.x)
		target.repel(away if away != 0.0 else float(block_facing))

func _shield_toss() -> void:
	var angle := 0.0
	if can_angled_toss:
		var vertical := get_climb_input()
		if vertical > DIRECTION_INPUT_THRESHOLD:
			angle = angled_toss_degrees
		elif vertical < -DIRECTION_INPUT_THRESHOLD:
			angle = -angled_toss_degrees
	var toss := SHIELD_TOSS_SCENE.instantiate()
	toss.position = toss.get_start_position(get_center(), get_facing())
	get_tree().current_scene.add_child(toss)
	toss.setup(get_center(), get_facing(), self, angle, _get_shield_toss_texture())
	_toss_previous_movement_locked = movement_locked
	_toss_movement_lock_active = true
	movement_locked = true
	_toss_animation_remaining = toss.HOLD_END + _get_animation_length(
		no_shield_frames,
		TOSS_ANIMATION,
		TOSS_RELEASE_START_FRAME,
	)
	_toss_release_animation_started = false

func _restore_toss_movement_lock() -> void:
	if not _toss_movement_lock_active:
		return
	movement_locked = _toss_previous_movement_locked
	_toss_movement_lock_active = false

func _get_shield_toss_texture() -> Texture2D:
	return kite_shield_toss_texture if kite_shield_enabled else default_shield_toss_texture
