extends "res://Scripts/BaseGame/Characters/PlayerCharacter.gd"

## Feet probe: starts this far above the feet and ends this far below them.
const FLOOR_PROBE_UP := 1.0
const FLOOR_PROBE_DOWN := 3.0

@export_group("Abilities")
## Action [Z] + down: fall through a one-way platform. Doesn't work on solid terrain, which jumps instead.
@export var can_drop_through := false
## Seconds one-way platforms are ignored after dropping through.
@export var drop_through_time := 0.25
@export_group("")

var _drop_through_remaining := 0.0
# The base Alien scene shares this script; only Scout.tscn adds jump audio.
@onready var jump_audio: AudioStreamPlayer2D = get_node_or_null("JumpAudio") as AudioStreamPlayer2D

func _ready() -> void:
	super._ready()
	_apply_story_unlocks()
	Economy.story_changed.connect(_apply_story_unlocks)
	if jump_audio != null:
		jump_audio.volume_db = SoundLevels.db(&"scout_jump")

func _launch_jump() -> void:
	super._launch_jump()
	if jump_audio != null:
		jump_audio.play()


func enable_debug_upgrades() -> void:
	can_drop_through = true


func _apply_story_unlocks() -> void:
	can_drop_through = Economy.scout_drop_through_unlocked


func _before_move(delta: float) -> void:
	_update_drop_through(delta)
	super._before_move(delta)
	if lingering and not fixed_lingering and not _shoot_animation_active:
		end_lingering()

# The shoot animation plays out beside the next form, so shooting doesn't delay a Shapeshift.
func is_shift_cancellable() -> bool:
	return _shoot_animation_active

func _update_drop_through(delta: float) -> void:
	if _drop_through_remaining > 0.0:
		_drop_through_remaining = maxf(_drop_through_remaining - delta, 0.0)
		if _drop_through_remaining == 0.0:
			set_collision_mask_value(ONE_WAY_PLATFORM_COLLISION_LAYER, true)
		return
	var wants_drop := is_jump_just_pressed() and get_climb_input() < -DIRECTION_INPUT_THRESHOLD
	if (
		can_drop_through
		and Economy.scout_drop_through_unlocked
		and wants_drop
		and not movement_locked
		and is_on_floor()
		and _is_standing_on_one_way_platform()
	):
		_drop_through_remaining = drop_through_time
		set_collision_mask_value(ONE_WAY_PLATFORM_COLLISION_LAYER, false)
		# The press drops instead of jumping.
		input_state["jump"] = false

func _is_standing_on_one_way_platform() -> bool:
	var feet := collision_shape.to_global(Vector2(0.0, collision_shape.shape.get_rect().end.y))
	var one_way_bit := 1 << (ONE_WAY_PLATFORM_COLLISION_LAYER - 1)
	return (
		not _probe_floor(feet, collision_mask & ~one_way_bit)
		and _probe_floor(feet, one_way_bit)
	)

func _probe_floor(feet: Vector2, mask: int) -> bool:
	if mask == 0:
		return false
	var query := PhysicsRayQueryParameters2D.create(
		feet + Vector2.UP * FLOOR_PROBE_UP,
		feet + Vector2.DOWN * FLOOR_PROBE_DOWN,
		mask,
	)
	query.exclude = [get_rid()]
	query.collide_with_areas = false
	return not get_world_2d().direct_space_state.intersect_ray(query).is_empty()
