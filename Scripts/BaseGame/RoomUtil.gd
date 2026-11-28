class_name RoomUtil
extends RefCounted
## Helpers for working with Rooms. A Room is the scene instanced directly under a Chapter; its area
## is the bounding rectangle of the TileMapLayers inside it.

const BOUNDS_META := &"_room_bounds"

## The Room a node is part of, or null when it isn't inside one.
static func get_room(node: Node) -> Node2D:
	var current := node
	while current != null:
		if current.get_parent() is Chapter:
			return current as Node2D
		current = current.get_parent()
	return null

## The first Room whose area contains a global point, or null in between Rooms.
static func find_room_at(chapters: Array[Chapter], point: Vector2) -> Node2D:
	for chapter in chapters:
		for child in chapter.get_children():
			var room := child as Node2D
			if room != null and get_room_bounds(room).has_point(point):
				return room
	return null

## The Room's area in global coordinates. Empty if the Room has no tiles.
static func get_room_bounds(room: Node2D) -> Rect2:
	if room.has_meta(BOUNDS_META):
		return room.get_meta(BOUNDS_META)
	var bounds := Rect2()
	var has_bounds := false
	for node in room.find_children("*", "TileMapLayer", true, false):
		var layer := node as TileMapLayer
		var used := layer.get_used_rect()
		if layer.tile_set == null or used.size == Vector2i.ZERO:
			continue
		var tile_size := Vector2(layer.tile_set.tile_size)
		var layer_bounds := layer.global_transform * Rect2(Vector2(used.position) * tile_size, Vector2(used.size) * tile_size)
		bounds = layer_bounds if not has_bounds else bounds.merge(layer_bounds)
		has_bounds = true
	room.set_meta(BOUNDS_META, bounds)
	return bounds

## The doorways into a Room: global rectangles of the tiles along its outer edge that have no solid tile.
static func get_open_edge_tiles(room: Node2D) -> Array[Rect2]:
	var openings: Array[Rect2] = []
	var bounds := get_room_bounds(room)
	var solid_layers: Array[TileMapLayer] = []
	for node in room.find_children("*", "TileMapLayer", true, false):
		var layer := node as TileMapLayer
		if layer.tile_set != null and layer.tile_set.get_physics_layers_count() > 0:
			solid_layers.append(layer)
	if bounds.size == Vector2.ZERO or solid_layers.is_empty():
		return openings
	var tile_size := Vector2(solid_layers[0].tile_set.tile_size)
	var columns := roundi(bounds.size.x / tile_size.x)
	var rows := roundi(bounds.size.y / tile_size.y)
	for row in rows:
		for column in columns:
			if row > 0 and row < rows - 1 and column > 0 and column < columns - 1:
				continue
			var tile := Rect2(bounds.position + Vector2(column, row) * tile_size, tile_size)
			if not _has_solid_tile(solid_layers, tile.get_center()):
				openings.append(tile)
	return openings

static func _has_solid_tile(layers: Array[TileMapLayer], point: Vector2) -> bool:
	for layer in layers:
		if layer.get_cell_source_id(layer.local_to_map(layer.to_local(point))) != -1:
			return true
	return false

## The character the player is currently controlling (replayed recordings are ignored).
static func get_active_player(tree: SceneTree) -> PlayerCharacter:
	var game := tree.get_first_node_in_group("game")
	if game != null and game.has_method("get_active_player"):
		var active := game.call("get_active_player") as PlayerCharacter
		if active != null:
			return active
	for node in tree.get_nodes_in_group("player"):
		var player := node as PlayerCharacter
		if player != null and not player.replaying:
			return player
	return null
