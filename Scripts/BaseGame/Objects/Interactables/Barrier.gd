@tool
class_name Barrier
extends Door
## A door that never opens from switches. It is destroyed by the Warrior's Hammer Smash (Z + down).

signal destroyed(barrier: Barrier)

const BARRIER_GROUP := "barrier"
const BREAK_FADE_DURATION := 0.3

## Draws the sprite once over the whole barrier instead of repeating it for every tile, for art made at full size.
@export var stretch_sprite := false:
	set(value):
		stretch_sprite = value
		queue_redraw()

var _destroyed := false

func _draw() -> void:
	if not stretch_sprite:
		super._draw()
	elif door_sprite != null:
		draw_texture_rect(door_sprite, Rect2(0, 0, TILE_SIZE, height_tiles * TILE_SIZE), false)

func _ready() -> void:
	start_open = false
	super._ready()
	if not Engine.is_editor_hint():
		add_to_group(BARRIER_GROUP)

func set_switch_pressed(_pressed: bool) -> void:
	pass

func _physics_process(_delta: float) -> void:
	pass

# Called by the Warrior when the Hammer Smash connects.
func take_hit(_attacker: Node) -> void:
	if _destroyed:
		return
	_destroyed = true
	remove_from_group(BARRIER_GROUP)
	_collision.set_deferred("disabled", true)
	destroyed.emit(self)
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, BREAK_FADE_DURATION)
	tween.tween_callback(queue_free)
