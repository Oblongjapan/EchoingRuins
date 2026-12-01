extends "res://Scripts/BaseGame/Characters/PlayerCharacter.gd"
class_name WarriorCharacter

## Emitted for everything the Hammer Smash touches (breakable walls will listen for this).
signal hammer_hit(target: Node)

const IDLE_ANIMATION := &"idle"
const WALKING_ANIMATION := &"Walking"
const ATTACK_ANIMATION := &"Attack"
const LUNGE_ANIMATION := &"Lunge"
const HURT_ANIMATION := &"Hurt"
const HAMMER_SMASH_ANIMATION := &"HammerSmash"
const HAMMER_BLAST_ANIMATION := &"HammerBlast"
# Hammer head centers and shaft angles for each 32x32 HammerSmash sprite frame.
const HAMMER_SMASH_TIP_POSITIONS := [
	Vector2(0, 27.5),
	Vector2(5.5, 10.5),
	Vector2(7.5, 4.5),
	Vector2(29.5, 23.5),
]
const HAMMER_SMASH_TIP_ANGLES := [0.436332, -2.443461, -2.129302, 0.436332]
const LUNGE_STRIKE_SOUNDS: Array[AudioStream] = [
	preload("res://Audio/SFX/Lunge strike 1.wav"),
	preload("res://Audio/SFX/Lunge strike 2.wav"),
	preload("res://Audio/SFX/Lunge strike 3.wav"),
]
const LUNGE_STRIKE_SOUND_LEVELS: Array[StringName] = [
	&"lunge_strike_1",
	&"lunge_strike_2",
	&"lunge_strike_3",
]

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
@onready var sword_hitbox_shape: CollisionShape2D = $SwordPivot/SwordHitbox/CollisionShape2D
@onready var sword_strike_audio: AudioStreamPlayer2D = $SwordStrikeAudio
@onready var lunge_hitboxes: Array[Area2D] = [
	$SwordPivot/LungeHitbox1,
	$SwordPivot/LungeHitbox2,
	$SwordPivot/LungeHitbox3,
]
# Mirrors the hammer for facing left; the pivot inside it swings.
@onready var hammer_facing: Node2D = $HammerFacing
@onready var hammer_pivot: Node2D = $HammerFacing/HammerPivot
@onready var hammer: Node2D = $HammerFacing/HammerPivot/Hammer
@onready var hammer_hitbox: Area2D = $HammerFacing/HammerPivot/HammerHitbox
@onready var hammer_hitbox_shape: CollisionShape2D = $HammerFacing/HammerPivot/HammerHitbox/CollisionShape2D
@onready var blast_area: Area2D = $BlastArea
@onready var animation_player: AnimationPlayer = $AnimationPlayer

## Read by Enemy to scale how far a hit knocks it back.
var knockback_multiplier := 1.0
var _locked_facing := 1
var _sword_pivot_right_position := Vector2.ZERO
var _sword_hitbox_rest_position := Vector2.ZERO
var _sword_hitbox_shape_center := Vector2.ZERO
var _hammer_facing_right_position := Vector2.ZERO
var _hammer_pivot_rest_position := Vector2.ZERO
var _hammer_pivot_rest_rotation := 0.0
var _hammer_hitbox_center_in_pivot := Vector2.ZERO
var lunge_moving := false
var _previous_movement_locked := false
var _previous_facing_locked := false
var _hit_targets: Array[Node] = []
var _attack_active := false
var _attack_damage := 1
var _basic_sword_strike_stream: AudioStream
var _slash_combo_strike_index := 0
var _lunge_segment_end_frame := -1
var _rocket_jump_active := false
var _rocket_jump_launched := false
# The sprite animation playing for the current attack, or empty when the usual ones apply.
var _attack_sprite_animation := &""

func enable_debug_upgrades() -> void:
	can_slash = true
	can_slash_combo = true
	can_hammer_smash = true
	can_rocket_jump = true

# Hammer Smash unlocks with the Warrior boss; Rocket Jump is a Special upgrade on the Collectible track.
func _apply_story_unlocks() -> void:
	can_hammer_smash = Economy.is_story_form_unlocked(Economy.FORM_WARRIOR_PLUS)
	can_rocket_jump = Economy.warrior_rocket_jump_unlocked

func set_facing(direction: int) -> void:
	super.set_facing(direction)
	if is_node_ready():
		_update_weapon_facing(direction)

func is_attacking() -> bool:
	return animation_player.is_playing() or _rocket_jump_active

# Getting hit knocks the Warrior out of a Slash Combo.
func apply_damage_feedback(source: Node = null) -> void:
	super.apply_damage_feedback(source)
	sword_strike_audio.stop()
	_attack_sprite_animation = &""
	_rocket_jump_active = false
	_rocket_jump_launched = false
	if animation_player.is_playing():
		var interrupted_animation := animation_player.current_animation
		animation_player.stop()
		_on_animation_finished(interrupted_animation)
	elif _attack_active:
		_on_animation_finished(&"")
	else:
		sword_hitbox.set_deferred("monitoring", false)
		for hitbox in lunge_hitboxes:
			hitbox.set_deferred("monitoring", false)
		hammer_hitbox.set_deferred("monitoring", false)
		blast_area.set_deferred("monitoring", false)

# Only the long moves can outlast the Warrior's time on screen.
func is_shift_cancellable() -> bool:
	return animation_player.is_playing() and (
		animation_player.current_animation == &"SlashCombo"
		or animation_player.current_animation == &"HammerSmash"
	)

func _ready() -> void:
	super._ready()
	_apply_story_unlocks()
	Economy.story_changed.connect(_apply_story_unlocks)
	_sword_pivot_right_position = sword_pivot.position
	_sword_hitbox_rest_position = sword_hitbox.position
	_sword_hitbox_shape_center = sword_hitbox.to_local(sword_hitbox_shape.global_position)
	_hammer_facing_right_position = hammer_facing.position
	_hammer_pivot_rest_position = hammer_pivot.position
	_hammer_pivot_rest_rotation = hammer_pivot.rotation
	_hammer_hitbox_center_in_pivot = hammer_pivot.to_local(hammer_hitbox_shape.global_position)
	_update_weapon_facing(get_facing())
	_basic_sword_strike_stream = sword_strike_audio.stream
	sword_strike_audio.position = animated_sprite.position
	sword_strike_audio.volume_db = SoundLevels.db(&"sword_strike")
	sword_hitbox.add_to_group("weapon_hitbox")
	sword_hitbox.body_entered.connect(_on_sword_contact)
	sword_hitbox.area_entered.connect(_on_sword_contact)
	for hitbox in lunge_hitboxes:
		hitbox.add_to_group("weapon_hitbox")
		hitbox.body_entered.connect(_on_sword_contact)
		hitbox.area_entered.connect(_on_sword_contact)
	hammer_hitbox.add_to_group("weapon_hitbox")
	hammer_hitbox.body_entered.connect(_on_hammer_contact)
	hammer_hitbox.area_entered.connect(_on_hammer_contact)
	blast_area.add_to_group("weapon_hitbox")
	blast_area.body_entered.connect(_on_sword_contact)
	blast_area.area_entered.connect(_on_sword_contact)
	animation_player.animation_finished.connect(_on_animation_finished)
	animated_sprite.frame_changed.connect(_on_attack_sprite_frame_changed)
	animated_sprite.animation_finished.connect(_on_attack_sprite_finished)
	sword.visible = false
	hammer.visible = false
	sword_hitbox.monitoring = false
	for hitbox in lunge_hitboxes:
		hitbox.monitoring = false
	hammer_hitbox.monitoring = false
	blast_area.monitoring = false

func _move(delta: float) -> void:
	var hurt := knockback_remaining > 0.0
	if _rocket_jump_active and _rocket_jump_launched and velocity.y > 0.0:
		if animated_sprite.animation != FALL_ANIMATION:
			_play_attack_sprite(FALL_ANIMATION)
	else:
		_update_animations(hurt)
	super._move(delta)
	if _rocket_jump_active and _rocket_jump_launched and is_on_floor():
		if animation_player.is_playing() and animation_player.current_animation == &"RocketJump":
			animation_player.stop()
		_on_animation_finished(&"RocketJump")
	if hurt and animated_sprite.animation != HURT_ANIMATION:
		animated_sprite.speed_scale = 1.0
		animated_sprite.play(HURT_ANIMATION)

# Picks the animations the base character plays for standing, walking and falling. While a sword attack's sprite
# animation is playing it takes all three over, so the base keeps it going instead of restarting it.
func _update_animations(hurt: bool) -> void:
	var idle := IDLE_ANIMATION
	var walk := WALKING_ANIMATION
	var fall := FALL_ANIMATION
	if hurt:
		idle = HURT_ANIMATION
		walk = HURT_ANIMATION
		fall = HURT_ANIMATION
	elif _attack_sprite_animation != &"":
		if animated_sprite.animation == _attack_sprite_animation:
			idle = _attack_sprite_animation
			walk = _attack_sprite_animation
			fall = _attack_sprite_animation
		else:
			# Something else (like climbing) took over the sprite.
			_attack_sprite_animation = &""
	idle_animation = idle
	walk_animation = walk
	fall_animation = fall

func _play_attack_sprite(animation_name: StringName, start_frame: int = 0) -> void:
	_attack_sprite_animation = animation_name
	animated_sprite.speed_scale = 1.0
	animated_sprite.play(animation_name)
	animated_sprite.set_frame_and_progress(start_frame, 0.0)
	_on_attack_sprite_frame_changed()

# The Slash Combo waits in the first Lunge frame until its next strike.
func _hold_lunge_ready_pose() -> void:
	_play_attack_sprite(LUNGE_ANIMATION)
	animated_sprite.stop()
	animated_sprite.set_frame_and_progress(0, 0.0)

func _on_attack_sprite_finished() -> void:
	if animated_sprite.animation != _attack_sprite_animation:
		return
	if _attack_sprite_animation == LUNGE_ANIMATION and animation_player.is_playing():
		_stop_lunge_segment()
	else:
		if _attack_sprite_animation == ATTACK_ANIMATION:
			sword_hitbox.set_deferred("monitoring", false)
		elif _attack_sprite_animation == HAMMER_SMASH_ANIMATION:
			hammer_hitbox.set_deferred("monitoring", false)
		_attack_sprite_animation = &""

func _on_attack_sprite_frame_changed() -> void:
	if animated_sprite.animation == ATTACK_ANIMATION:
		if _attack_active and animated_sprite.frame >= 2:
			if animated_sprite.frame == 2:
				_center_sword_hitbox_on_warrior()
			else:
				sword_hitbox.position = _sword_hitbox_rest_position
			sword_hitbox.set_deferred("monitoring", true)
		else:
			sword_hitbox.position = _sword_hitbox_rest_position
			sword_hitbox.set_deferred("monitoring", false)
	elif animated_sprite.animation == HAMMER_SMASH_ANIMATION:
		_update_hammer_smash_hitbox()
	if animated_sprite.animation == LUNGE_ANIMATION \
			and _lunge_segment_end_frame >= 0 \
			and animated_sprite.frame > _lunge_segment_end_frame:
		_stop_lunge_segment()

func _center_sword_hitbox_on_warrior() -> void:
	var shape_offset := _sword_hitbox_shape_center.rotated(sword_hitbox.rotation) * sword_hitbox.scale
	sword_hitbox.position = sword_pivot.to_local(collision_shape.global_position) - shape_offset

func _update_hammer_smash_hitbox() -> void:
	var frame := animated_sprite.frame
	if not _attack_active or frame < 0 or frame >= HAMMER_SMASH_TIP_POSITIONS.size():
		hammer_hitbox.set_deferred("monitoring", false)
		return
	var frame_texture := animated_sprite.sprite_frames.get_frame_texture(HAMMER_SMASH_ANIMATION, frame)
	var frame_size := Vector2(frame_texture.get_size())
	var tip_position: Vector2 = HAMMER_SMASH_TIP_POSITIONS[frame]
	if animated_sprite.flip_h:
		tip_position.x = frame_size.x - tip_position.x
	var tip_local_position: Vector2 = animated_sprite.offset + (
		tip_position - frame_size * 0.5
	) * animated_sprite.scale
	var tip_in_hammer_facing := hammer_facing.to_local(animated_sprite.to_global(tip_local_position))
	var tip_angle: float = HAMMER_SMASH_TIP_ANGLES[frame]
	hammer_pivot.rotation = tip_angle - hammer_hitbox.rotation
	var shape_center_offset := _hammer_hitbox_center_in_pivot.rotated(hammer_pivot.rotation)
	hammer_pivot.position = tip_in_hammer_facing - shape_center_offset
	hammer_hitbox.set_deferred("monitoring", true)

func _stop_lunge_segment() -> void:
	if _lunge_segment_end_frame < 0:
		return
	var end_frame := _lunge_segment_end_frame
	_lunge_segment_end_frame = -1
	animated_sprite.stop()
	animated_sprite.set_frame_and_progress(end_frame, 0.0)

func _before_move(_delta: float) -> void:
	_release_facing_after_swing()
	if not animation_player.is_playing() and not _rocket_jump_active:
		var holding_down := get_climb_input() < -DIRECTION_INPUT_THRESHOLD
		# A locked directional variant falls back to the plain Action or Special.
		if is_special_just_pressed():
			if holding_down and can_rocket_jump:
				if is_on_floor():
					_start_attack(&"RocketJump")
			elif can_slash_combo:
				_start_attack(&"SlashCombo")
		elif is_action_just_pressed():
			if holding_down and can_hammer_smash:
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
	sword_hitbox.monitoring = false
	for hitbox in lunge_hitboxes:
		hitbox.monitoring = false
	hammer_hitbox.monitoring = false
	blast_area.monitoring = false
	var held_direction := get_input_axis()
	if can_move and not facing_locked and held_direction != 0.0:
		set_facing(-1 if held_direction < 0.0 else 1)
	_locked_facing = get_facing()
	facing_locked = true
	_update_weapon_facing(_locked_facing)
	_hit_targets.clear()
	_attack_damage = slash_combo_damage if animation_name == &"SlashCombo" else 1
	if animation_name == &"SlashCombo":
		_slash_combo_strike_index = 0
		_lunge_segment_end_frame = -1
	if animation_name == &"Attack":
		sword_pivot.rotation = 0.0
		sword.visible = true
		lunge_moving = true
		movement_locked = true
		_play_attack_sprite(ATTACK_ANIMATION)
	else:
		movement_locked = true
		if animation_name == &"HammerSmash":
			knockback_multiplier = hammer_knockback_multiplier
			_play_attack_sprite(HAMMER_SMASH_ANIMATION)
		elif animation_name == &"RocketJump":
			_rocket_jump_active = true
			_rocket_jump_launched = false
			_play_attack_sprite(HAMMER_BLAST_ANIMATION)
		elif animation_name == &"SlashCombo":
			_hold_lunge_ready_pose()
	animation_player.play(animation_name)

# Called when a swing begins. Each Slash Combo strike plays the Lunge animation from its start.
func _begin_swing() -> void:
	var combo_strike_index := -1
	if animation_player.current_animation == &"SlashCombo":
		if _slash_combo_strike_index >= LUNGE_STRIKE_SOUNDS.size():
			return
		combo_strike_index = _slash_combo_strike_index
	_play_sword_strike_sound(combo_strike_index)
	_hit_targets.clear()
	if animation_player.current_animation == &"SlashCombo":
		var start_frame := _slash_combo_strike_index * 6
		var end_frame := mini(start_frame + 5, 14)
		_slash_combo_strike_index += 1
		_lunge_segment_end_frame = end_frame
		_play_attack_sprite(LUNGE_ANIMATION, start_frame)

func _play_sword_strike_sound(combo_strike_index: int) -> void:
	if combo_strike_index >= 0:
		sword_strike_audio.stream = LUNGE_STRIKE_SOUNDS[combo_strike_index]
		sword_strike_audio.volume_db = SoundLevels.db(LUNGE_STRIKE_SOUND_LEVELS[combo_strike_index])
	else:
		sword_strike_audio.stream = _basic_sword_strike_stream
		sword_strike_audio.volume_db = SoundLevels.db(&"sword_strike")
	sword_strike_audio.play()

# Called by the RocketJump animation when the hammer lands: the blast hits and the launch frees the Warrior to move.
func _rocket_launch() -> void:
	if not _rocket_jump_active or _rocket_jump_launched:
		return
	_rocket_jump_launched = true
	velocity.y = _scale_jump_velocity(rocket_jump_velocity)

func _on_sword_contact(target: Node) -> void:
	if not _attack_active:
		return
	_hit_enemy(target)

func _on_hammer_contact(target: Node) -> void:
	if not _attack_active or target.is_in_group("player") or _hit_targets.has(target):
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
	if _animation_name == &"RocketJump" and _rocket_jump_active and not is_on_floor():
		return
	_rocket_jump_active = false
	_rocket_jump_launched = false
	_attack_active = false
	_attack_sprite_animation = &""
	_lunge_segment_end_frame = -1
	sword.visible = false
	sword_hitbox.position = _sword_hitbox_rest_position
	hammer.visible = false
	sword_hitbox.set_deferred("monitoring", false)
	for hitbox in lunge_hitboxes:
		hitbox.set_deferred("monitoring", false)
	hammer_hitbox.set_deferred("monitoring", false)
	blast_area.set_deferred("monitoring", false)
	knockback_multiplier = 1.0
	lunge_moving = false
	horizontal_movement_override = false
	movement_locked = _previous_movement_locked
	facing_locked = _previous_facing_locked
	sword_pivot.rotation = 0.0
	hammer_pivot.position = _hammer_pivot_rest_position
	hammer_pivot.rotation = _hammer_pivot_rest_rotation
	_update_weapon_facing(get_facing())
	if lingering and not fixed_lingering:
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
