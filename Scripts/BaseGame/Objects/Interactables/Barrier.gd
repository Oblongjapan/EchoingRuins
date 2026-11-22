@tool
class_name Barrier
extends Door
## A door that never opens from switches. It is destroyed by the Warrior's Hammer Smash (Z + down).

signal destroyed(barrier: Barrier)

const BARRIER_GROUP := "barrier"
const BREAK_FADE_DURATION := 0.3

var _destroyed := false

func _ready() -> void:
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
