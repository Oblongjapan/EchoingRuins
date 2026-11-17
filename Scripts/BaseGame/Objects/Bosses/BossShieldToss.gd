extends Area2D
## The shield the Guardian boss throws: it flies in a straight line until it reaches max_distance or a wall,
## then returns to the boss. Players it touches are hit. A Guardian's raised shield stops it, because it
## is in the 'projectile' group. The boss waits for this node to leave the tree before it picks up the shield again.

const TERRAIN_COLLISION_LAYER := 2

@export var speed := 110.0
@export var return_speed := 140.0
@export var max_distance := 120.0

var _boss: Node2D
var _direction := Vector2.RIGHT
var _travelled := 0.0
var _returning := false

func _ready() -> void:
	add_to_group("projectile")

## Call after adding to the tree. `direction` doesn't need to be normalized.
func launch(boss: Node2D, direction: Vector2) -> void:
	_boss = boss
	_direction = direction.normalized()
	rotation = _direction.angle()
	reset_physics_interpolation()

func _physics_process(delta: float) -> void:
	if not is_instance_valid(_boss):
		queue_free()
		return
	if _returning:
		var to_boss := _boss.global_position - global_position
		var step := return_speed * delta
		if to_boss.length() <= step:
			queue_free()
			return
		global_position += to_boss.normalized() * step
	else:
		_fly(speed * delta)
	_hit_players()

func _fly(step: float) -> void:
	var query := PhysicsRayQueryParameters2D.create(
		global_position,
		global_position + _direction * step,
		1 << (TERRAIN_COLLISION_LAYER - 1),
	)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		global_position = hit["position"]
		_returning = true
		return
	global_position += _direction * step
	_travelled += step
	if _travelled >= max_distance:
		_returning = true

func _hit_players() -> void:
	for body in get_overlapping_bodies():
		var player := body as PlayerCharacter
		if player != null and not player.replaying:
			player.take_hit(self)
