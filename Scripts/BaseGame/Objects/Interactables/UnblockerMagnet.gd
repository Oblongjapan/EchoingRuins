@tool
class_name UnblockerMagnet
extends Node2D
## A rescue point for a player wedged inside solid collision (for example, a Door closing and pushing them
## into a wall). Place it in open space near spots where that can happen. A player who is stuck in a free fall
## without moving, within range_tiles of the magnet, is pulled toward it until they are out of the collision.

const GROUP := &"unblocker_magnet"
const TILE_SIZE := 16.0
## How fast (pixels per second) a stuck player is pulled toward the magnet.
const PULL_SPEED := 60.0
const MARKER_COLOR := Color(0.4, 0.8, 1.0, 0.9)

## How far from the magnet (in tiles) a stuck player is still pulled to it.
@export_range(1, 8, 1) var range_tiles := 3:
	set(value):
		range_tiles = value
		queue_redraw()

func _ready() -> void:
	if not Engine.is_editor_hint():
		add_to_group(GROUP)

## The closest magnet within reach of `point` (global), or null.
static func find_near(tree: SceneTree, point: Vector2) -> UnblockerMagnet:
	var best: UnblockerMagnet
	var best_distance := INF
	for node in tree.get_nodes_in_group(GROUP):
		var magnet := node as UnblockerMagnet
		if magnet == null:
			continue
		var distance := magnet.global_position.distance_to(point)
		if distance <= magnet.range_tiles * TILE_SIZE and distance < best_distance:
			best = magnet
			best_distance = distance
	return best

# Editor-only marker so Level Designers can see the magnet and its reach; nothing is drawn in game.
func _draw() -> void:
	if not Engine.is_editor_hint():
		return
	draw_circle(Vector2.ZERO, 3.0, MARKER_COLOR)
	draw_arc(Vector2.ZERO, 6.0, 0.0, TAU, 24, MARKER_COLOR, 1.0)
	draw_arc(Vector2.ZERO, range_tiles * TILE_SIZE, 0.0, TAU, 64, Color(MARKER_COLOR, 0.35), 1.0)
