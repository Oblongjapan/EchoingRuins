extends Area2D
## A red shot fired by an Enemy. It flies straight, hurts the player on contact and stops at terrain.
## The player's own projectiles destroy it, a Guardian's raised shield stops it, and a Warrior attack
## reflects it back at the enemies (see reflect()).

@export_range(0.0, 1000.0, 1.0) var speed := 110.0
@export_range(0.1, 30.0, 0.1) var lifetime := 4.0

@onready var _animated_sprite: AnimatedSprite2D = $AnimatedSprite2D

var _source: Node
var _direction := 1.0
var _reflected := false

## Call before adding to the tree. direction is the horizontal way the shot flies (negative is left).
func setup(source: Node, direction: float) -> void:
	_source = source
	_direction = -1.0 if direction < 0.0 else 1.0

func _ready() -> void:
	add_to_group("projectile")
	add_to_group("enemy_projectile")
	body_entered.connect(_on_body_entered)
	_animated_sprite.flip_h = _direction < 0.0

func get_source() -> Node:
	return _source

## Sends the shot back the way it came. It then hurts enemies instead of the player.
func reflect(by: Node) -> void:
	if _reflected:
		return
	_reflected = true
	_source = by
	_direction = -_direction
	_animated_sprite.flip_h = _direction < 0.0

func _physics_process(delta: float) -> void:
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()
		return
	global_position.x += _direction * speed * delta

func _on_body_entered(body: Node2D) -> void:
	if is_queued_for_deletion():
		return
	if body is PlayerCharacter:
		var player := body as PlayerCharacter
		if not _reflected and not player.replaying:
			player.take_hit(self)
			queue_free()
	elif body.is_in_group("enemy"):
		if _reflected and body.has_method("take_hit"):
			body.call("take_hit", self)
			queue_free()
	elif body is StaticBody2D or body is TileMapLayer:
		queue_free()
