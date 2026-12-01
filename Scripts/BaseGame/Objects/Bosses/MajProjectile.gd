extends Area2D
## A projectile fired by MAJ. It flies straight across the screen, ignoring terrain and the Obstacle Course. A Guardian's
## raised shield stops it (it is in the 'projectile' group); anything else it touches is hit and knocked back.

@export var speed := 70.0
@export var lifetime := 8.0
@export var visual_rotation_speed := 0.5

var _direction := 1.0

@onready var _visual: Node2D = $Visual


func _ready() -> void:
	add_to_group("projectile")
	add_to_group("boss_projectile")


func _process(delta: float) -> void:
	_visual.rotation += visual_rotation_speed * delta


## Call after adding to the tree.
func launch(direction: float, launch_speed: float) -> void:
	_direction = signf(direction) if direction != 0.0 else 1.0
	speed = launch_speed
	reset_physics_interpolation()

func _physics_process(delta: float) -> void:
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()
		return
	global_position.x += _direction * speed * delta
	for body in get_overlapping_bodies():
		var player := body as PlayerCharacter
		if player != null and not player.replaying:
			player.take_hit(self)
			queue_free()
			return
