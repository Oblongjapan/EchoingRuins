class_name BossPitRoom
extends Node2D
## Script for the root of a Room where the final boss (MAJ, Ch6Room2) runs her Obstacle Course. The Room is
## an open space with a bottomless Kill Pit on either side.
##
## It needs an 'AnchorPoints' Node2D holding:
## - KillPits/LeftPit and KillPits/RightPit: Marker2Ds at the middle of each 2x2 tile pit.
## - SlidingPattern/FirstWall, MidWall, TopWall and FlameCarpet: Area2Ds that lay out the Obstacle Course
##   (each holds a RectangleShape2D). They only mark where things go: the course draws its own art, and the
##   Background tiles under them are left as painted.
## - ProjectileHeights: Marker2Ds (any names) whose height MAJ's projectiles fly at. The one named Floor flies along
##   the ground; without it MAJ still gets a Floor height of her own.
## - BossSprite: an Area2D whose CollisionShape2D marks where MAJ's hurtbox sits at her default height.

const FLOOR_HEIGHT_NAME := "Floor"
## How far above the floor's surface the projectiles of the default Floor height fly.
const FLOOR_PROJECTILE_RISE := 12.0

@export var kill_pit_size := Vector2(32.0, 32.0)

func _ready() -> void:
	for marker in _get_markers("KillPits"):
		_add_kill_zone(marker.global_position)

## The Marker2D or Area2D at 'AnchorPoints/<path>'.
func get_anchor(path: String) -> Node2D:
	var node := get_node_or_null("AnchorPoints/" + path) as Node2D
	if node == null:
		push_error("%s has no AnchorPoints/%s node." % [name, path])
	return node

## Global rectangle of the RectangleShape2D inside the Area2D at 'AnchorPoints/<path>'.
func get_shape_rect(path: String) -> Rect2:
	var area := get_anchor(path)
	var shape_node := area.get_node("CollisionShape2D") as CollisionShape2D
	var size := (shape_node.shape as RectangleShape2D).size
	return Rect2(shape_node.global_position - size * 0.5, size)

## Global positions of the Marker2Ds directly under 'AnchorPoints/<path>', ordered from top to bottom.
func get_marker_positions(path: String) -> Array[Vector2]:
	var positions: Array[Vector2] = []
	for marker in _get_markers(path):
		positions.append(marker.global_position)
	positions.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y < b.y)
	return positions

## The heights MAJ's projectiles can fly at, from top to bottom: the ProjectileHeights markers, plus a 'Floor' height
## at the player's chest level when the Room doesn't have a marker named Floor.
func get_projectile_heights() -> Array[float]:
	var heights: Array[float] = []
	for marker_position in get_marker_positions("ProjectileHeights"):
		heights.append(marker_position.y)
	if get_node_or_null("AnchorPoints/ProjectileHeights/" + FLOOR_HEIGHT_NAME) == null:
		heights.append(get_floor_y() - FLOOR_PROJECTILE_RISE)
	heights.sort()
	return heights

## The x range between the two pits (the side walls of the floor), in global coordinates.
func get_floor_span() -> Vector2:
	var left := get_anchor("KillPits/LeftPit").global_position.x + kill_pit_size.x * 0.5
	var right := get_anchor("KillPits/RightPit").global_position.x - kill_pit_size.x * 0.5
	return Vector2(left, right)

## The x range that includes both pits, in global coordinates. Nothing is pushed beyond it.
func get_outer_span() -> Vector2:
	var left := get_anchor("KillPits/LeftPit").global_position.x - kill_pit_size.x * 0.5
	var right := get_anchor("KillPits/RightPit").global_position.x + kill_pit_size.x * 0.5
	return Vector2(left, right)

## Y of the floor's surface.
func get_floor_y() -> float:
	return get_anchor("KillPits/LeftPit").global_position.y - kill_pit_size.y * 0.5

func _get_markers(path: String) -> Array[Node2D]:
	var markers: Array[Node2D] = []
	var parent := get_node_or_null("AnchorPoints/" + path)
	if parent != null:
		for child in parent.get_children():
			if child is Node2D:
				markers.append(child as Node2D)
	return markers

func _add_kill_zone(center: Vector2) -> void:
	var zone := Area2D.new()
	zone.name = "KillZone"
	zone.collision_layer = 0
	zone.collision_mask = 1
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = kill_pit_size
	shape.shape = rectangle
	zone.add_child(shape)
	add_child(zone)
	zone.global_position = center
	zone.body_entered.connect(_on_kill_zone_entered)

func _on_kill_zone_entered(body: Node2D) -> void:
	var player := body as PlayerCharacter
	if player == null:
		return
	if player.replaying:
		player.queue_free()
		return
	var game := get_tree().get_first_node_in_group("game")
	if game != null and game.has_method("kill_player"):
		game.call("kill_player", player)
