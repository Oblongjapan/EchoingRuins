extends Area2D
## The shield the Guardian boss throws: it slowly flies in a straight line to the point it was aimed at (it
## passes through platforms), then slowly returns to the boss. The shield sprite stays flat (horizontal) however
## steep the throw is. Players it touches are hit, so a player can
## jump over it. A Guardian's raised shield stops it, because it is in the 'projectile' group.
## The boss waits for this node to leave the tree before it picks up the shield again.

@export var speed := 67.5
@export var return_speed := 82.5

var _boss: Node2D
var _direction := Vector2.RIGHT
var _distance := 0.0
var _travelled := 0.0
var _returning := false

func _ready() -> void:
	add_to_group("projectile")

## Call after adding to the tree. `to_target` is the vector from the shield to where it turns around.
func launch(boss: Node2D, to_target: Vector2) -> void:
	_boss = boss
	_distance = to_target.length()
	_direction = to_target.normalized()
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
		var step := minf(speed * delta, _distance - _travelled)
		global_position += _direction * step
		_travelled += step
		_returning = _travelled >= _distance
	_hit_players()

func _hit_players() -> void:
	for body in get_overlapping_bodies():
		var player := body as PlayerCharacter
		if player != null and not player.replaying:
			player.take_hit(self)
