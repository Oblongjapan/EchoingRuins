@tool
class_name AmbushTrigger
extends Area2D
## An invisible area that starts an ambush when the player passes through it. It holds its Link ID active
## (like a Switch, so linked gates close) and sends waves to every EnemySpawner with the same link ID. Each
## wave spawns that spawner's Link Spawn enemies (its count and delays). Once the last wave has spawned and
## every enemy is dead, the Link ID is released (gates reopen) and the ambush is completed for good: it
## never triggers again, even after a respawn. The area is only drawn in the editor.

const AREA_COLOR := Color(1.0, 0.5, 0.1)

## Size of the trigger area in pixels, centered on this node.
@export var trigger_size := Vector2(16.0, 48.0):
	set(value):
		trigger_size = value.max(Vector2.ONE)
		_apply_trigger_size()
## Sends a wave to every EnemySpawner whose spawn_link_id matches.
@export var link_id: StringName = &""
@export_group("Waves")
## How many waves are sent. The first goes out as soon as the player enters.
@export_range(1, 4, 1) var wave_count := 1
## Seconds between the 1st and 2nd wave (when the count is 2 or more).
@export_range(0.0, 60.0, 0.05, "or_greater") var wave_delay_1 := 3.0
## Seconds between the 2nd and 3rd wave (when the count is 3 or more).
@export_range(0.0, 60.0, 0.05, "or_greater") var wave_delay_2 := 3.0
## Seconds between the 3rd and 4th wave (when the count is 4).
@export_range(0.0, 60.0, 0.05, "or_greater") var wave_delay_3 := 3.0
@export_group("")

var _active := false
var _completed := false
var _waves_remaining := 0
var _next_wave_time := 0.0

func _ready() -> void:
	_apply_trigger_size()
	if Engine.is_editor_hint():
		return
	add_to_group("ambush_trigger")
	set_physics_process(false)
	body_entered.connect(_on_body_entered)

func _physics_process(delta: float) -> void:
	if _waves_remaining > 0:
		_next_wave_time -= delta
		if _next_wave_time <= 0.0:
			_send_wave()
	elif _is_cleared():
		_complete()

## Called when the player respawns. An ambush still in progress is cancelled: its Link ID is released and
## it is armed again. A completed ambush stays completed.
func reset() -> void:
	if _completed:
		return
	_waves_remaining = 0
	set_physics_process(false)
	_set_link_active(false)

func _on_body_entered(body: Node2D) -> void:
	var player := body as PlayerCharacter
	if player == null or player.replaying or player.lingering:
		return
	if link_id == &"" or _active or _completed:
		return
	_set_link_active(true)
	_waves_remaining = wave_count
	set_physics_process(true)
	_send_wave()

func _send_wave() -> void:
	for target in _get_targets():
		if target.has_method("spawn_wave"):
			target.spawn_wave()
	_waves_remaining -= 1
	if _waves_remaining > 0:
		# Wave number `sent` has just gone out.
		var sent := wave_count - _waves_remaining
		_next_wave_time = [wave_delay_1, wave_delay_2, wave_delay_3][sent - 1]

# Everything is dead and nothing is still spawning, with the last wave already sent.
func _is_cleared() -> bool:
	for target in _get_targets():
		if target.has_method("spawn_wave") and (target.is_spawning() or target.get_enemy_count() > 0):
			return false
	return true

# The Link ID is released and the ambush is over for good.
func _complete() -> void:
	_completed = true
	set_physics_process(false)
	_set_link_active(false)

# Holds or releases the Link ID for everything that listens to it, like a Switch would (closing or
# opening gates). Spawners are skipped because they spawn waves instead.
func _set_link_active(active: bool) -> void:
	if _active == active:
		return
	_active = active
	for target in _get_targets():
		if not target.has_method("spawn_wave"):
			target.set_switch_pressed(active)

func _get_targets() -> Array[Node]:
	return get_tree().get_nodes_in_group(Door.LINK_GROUP_PREFIX + link_id)

# The shape is local to the scene, so each trigger resizes its own copy.
func _apply_trigger_size() -> void:
	if not is_node_ready():
		return
	var collision := get_node_or_null("CollisionShape2D") as CollisionShape2D
	var rectangle := collision.shape as RectangleShape2D if collision != null else null
	if rectangle != null:
		rectangle.size = trigger_size
	queue_redraw()

# Editor-only outline of the area.
func _draw() -> void:
	if not Engine.is_editor_hint():
		return
	var rect := Rect2(-trigger_size * 0.5, trigger_size)
	draw_rect(rect, Color(AREA_COLOR, 0.1))
	draw_rect(rect, Color(AREA_COLOR, 0.7), false, 1.0)
