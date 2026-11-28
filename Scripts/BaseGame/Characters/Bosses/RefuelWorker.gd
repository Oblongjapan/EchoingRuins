class_name RefuelWorker
extends Enemy
## A worker that helps the Guardian boss refuel. It walks in from off screen to its spot, stands there
## while a purple bar fills, and adds a Fuel Stack for the boss if it is still alive when the bar is full.
## Any hit destroys it. A projectile slows its work to half speed instead.

signal finished(worker: RefuelWorker, refueled: bool)

enum Phase { ARRIVING, WORKING, DONE }

const WORK_PURPLE := Color(0.6, 0.2, 0.8, 0.7)
const VALVE_ANIMATION := &"Valveturn"
const BAR_HEIGHT := 16.0
const BAR_BOTTOM := 5.0
const SLOWED_SPEED := 0.5

## Seconds of work needed before the Fuel Stack is added. A projectile hit doubles it.
@export var work_duration := 2.0
@export var arrival_speed := 70.0

var _phase := Phase.ARRIVING
var _target_x := 0.0
var _exit_x := 0.0
var _leaving := false
var _progress := 0.0
var _slowed := false

## Call after adding to the tree. The worker walks horizontally to target_x at its current height,
## ignoring gravity until it gets there.
func setup(target_x: float) -> void:
	_target_x = target_x
	_exit_x = global_position.x
	_set_direction(signf(target_x - global_position.x))
	_play(WALK_ANIMATION, 1.0)

func _physics_process(delta: float) -> void:
	_ignore_players()
	match _phase:
		Phase.ARRIVING:
			var offset := _target_x - global_position.x
			var step := arrival_speed * delta
			if absf(offset) <= step:
				global_position.x = _target_x
				_begin_work()
			else:
				global_position.x += signf(offset) * step
		Phase.DONE:
			if _leaving:
				_walk_away(delta)
		Phase.WORKING:
			velocity.x = 0.0
			if not is_on_floor():
				velocity += get_gravity() * gravity_scale * delta
			move_and_slide()
			_progress += delta * (SLOWED_SPEED if _slowed else 1.0)
			_update_bar()
			if _progress >= work_duration:
				_finish(true)

func is_alive() -> bool:
	return _phase != Phase.DONE

# Any hit that isn't a projectile destroys the worker.
func take_hit(_source: Node = null) -> void:
	_play_damage_sound()
	_destroy()

func take_damage(_amount: int, source: Node = null) -> void:
	_play_damage_sound()
	if source != null and source.is_in_group("projectile"):
		_slowed = true
		animated_sprite.speed_scale = SLOWED_SPEED
	else:
		_destroy()

# The Guardian's shield can't push workers away.
func repel(_direction_x: float) -> void:
	pass

func _begin_work() -> void:
	_phase = Phase.WORKING
	velocity = Vector2.ZERO
	_play(VALVE_ANIMATION, SLOWED_SPEED if _slowed else 1.0)
	indicator.color = WORK_PURPLE
	_update_bar()
	indicator.visible = true

func _update_bar() -> void:
	var fill := clampf(_progress / work_duration, 0.0, 1.0)
	indicator.offset_bottom = BAR_BOTTOM
	indicator.offset_top = BAR_BOTTOM - BAR_HEIGHT * fill

func _destroy() -> void:
	if _phase == Phase.DONE:
		return
	remove_from_group("enemy")
	set_deferred("collision_layer", 0)
	animated_sprite.pause()
	_show_indicator(INDICATOR_RED)
	indicator.offset_top = BAR_BOTTOM - BAR_HEIGHT
	_finish(false)

func _finish(refueled: bool) -> void:
	if _phase == Phase.DONE:
		return
	_phase = Phase.DONE
	finished.emit(self, refueled)
	if refueled:
		_start_leaving()
		return
	await get_tree().create_timer(DEATH_DURATION, false).timeout
	queue_free()

# A worker that finished its job walks back the way it came and is removed once it is there.
func _start_leaving() -> void:
	_leaving = true
	remove_from_group("enemy")
	indicator.visible = false
	_set_direction(signf(_exit_x - global_position.x))
	_play(WALK_ANIMATION, 1.0)

func _walk_away(delta: float) -> void:
	var offset := _exit_x - global_position.x
	var step := arrival_speed * delta
	if absf(offset) <= step:
		queue_free()
		return
	global_position.x += signf(offset) * step
