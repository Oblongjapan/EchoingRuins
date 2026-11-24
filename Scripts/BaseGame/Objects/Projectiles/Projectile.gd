extends Area2D

@export_range(0.0, 1000.0, 1.0) var speed := 220.0
@export_range(1, 100, 1) var damage := 1
@export_range(0.1, 30.0, 0.1) var lifetime := 3.0
@export var hits_enemies := true
@export var hits_switches := true
@export var animation_name: StringName = &"fly"

@onready var _animated_sprite: AnimatedSprite2D = $AnimatedSprite2D

var _source: Node
var _direction := 1.0
var _aim := Vector2.RIGHT
var _remaining_lifetime := 0.0

## aim is the direction of travel; Vector2.ZERO flies horizontally the way facing points.
func setup(
	source: Node,
	facing: int,
	launch_speed: float,
	hit_damage: int,
	max_lifetime: float,
	target_mask: int,
	target_enemies: bool,
	target_switches: bool,
	animation: StringName,
	aim := Vector2.ZERO,
) -> void:
	_source = source
	_direction = -1.0 if facing < 0 else 1.0
	_aim = aim.normalized() if aim != Vector2.ZERO else Vector2(_direction, 0.0)
	speed = launch_speed
	damage = hit_damage
	lifetime = max_lifetime
	collision_mask = target_mask
	hits_enemies = target_enemies
	hits_switches = target_switches
	animation_name = animation

func _ready() -> void:
	# A Projectile placed inside a character scene is only an editor preview of the spawn point.
	# Left live it flies off and triggers any force switch the character spawns next to.
	if get_parent() is PlayerCharacter:
		set_deferred("monitoring", false)
		queue_free()
		return
	add_to_group("projectile")
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)
	_remaining_lifetime = lifetime
	# The sprite faces right (or left when flipped), so tilt it by the angle above or below horizontal.
	rotation = _direction * atan2(_aim.y, absf(_aim.x))
	if (
		_animated_sprite.sprite_frames != null
		and _animated_sprite.sprite_frames.has_animation(animation_name)
		and _animated_sprite.sprite_frames.get_frame_count(animation_name) > 0
	):
		_animated_sprite.flip_h = _direction < 0.0
		_animated_sprite.play(animation_name)

func get_source() -> Node:
	return _source

func _physics_process(delta: float) -> void:
	_remaining_lifetime -= delta
	if _remaining_lifetime <= 0.0:
		queue_free()
		return
	global_position += _aim * speed * delta

func _on_body_entered(body: Node2D) -> void:
	_hit_target(body)

func _on_area_entered(area: Area2D) -> void:
	# Checkpoints are only triggers; they must never stop a projectile.
	if area is Checkpoint or _is_ladder_area(area):
		return
	_hit_target(area)

func _is_ladder_area(area: Area2D) -> bool:
	if area.is_in_group("ladders"):
		return true
	var parent := area.get_parent()
	return parent != null and parent.is_in_group("ladders")

func _hit_target(target: Node) -> void:
	if is_queued_for_deletion() or target == _source:
		return
	if target.is_in_group("enemy_projectile"):
		target.queue_free()
		queue_free()
		return
	if target.is_in_group("player") or target.is_in_group("projectile"):
		return

	if target.is_in_group("enemy") and hits_enemies:
		if target.has_method("take_damage"):
			target.call("take_damage", damage, self)
		elif target.has_method("take_hit"):
			target.call("take_hit", self)
	elif target.is_in_group("switch") and hits_switches and target.has_method("take_hit"):
		target.call("take_hit", self)
	elif target.is_in_group("stasis_target") and target.has_method("take_hit"):
		target.call("take_hit", self)
	queue_free()
