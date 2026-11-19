extends Node2D
class_name RuinsMap

signal closed

const ROOM_MAP_CELLS := {
	"Chapter1": {
		"Room1": [Vector2i(6, 1), Vector2i(7, 1)],
		"Room2": [Vector2i(7, 2), Vector2i(7, 3)],
		"Room3": [
			Vector2i(6, 4), Vector2i(7, 4), Vector2i(8, 4),
			Vector2i(6, 5), Vector2i(7, 5), Vector2i(8, 5),
			Vector2i(6, 6), Vector2i(7, 6), Vector2i(8, 6),
		],
	},
	"Chapter2": {
		"Room1": [Vector2i(5, 6), Vector2i(4, 6)],
		"Room2": [Vector2i(3, 6), Vector2i(2, 6), Vector2i(3, 5), Vector2i(2, 5)],
		"Room3": [Vector2i(2, 4), Vector2i(2, 3)],
		"Room4": [Vector2i(2, 2), Vector2i(3, 2)],
		"Room5": [Vector2i(2, 1), Vector2i(2, 0)],
		"Room6": [Vector2i(1, 2)],
		"Room7": [Vector2i(4, 2), Vector2i(4, 3)],
	},
	"Chapter3": {
		"Room1": [Vector2i(9, 6)],
		"Room2": [Vector2i(10, 6), Vector2i(11, 6), Vector2i(10, 5), Vector2i(11, 5)],
		"Room3": [Vector2i(11, 7), Vector2i(11, 8)],
		"Room4": [Vector2i(10, 8), Vector2i(10, 9)],
		"Room5": [Vector2i(12, 8), Vector2i(12, 9)],
		"Room6": [Vector2i(10, 10)],
		"Room7": [Vector2i(12, 10)],
		"Room8": [Vector2i(11, 10)],
	},
	"Chapter4": {
		"Room1": [Vector2i(2, 7), Vector2i(1, 7)],
		"Room2": [Vector2i(1, 8), Vector2i(1, 9)],
		"Room3": [Vector2i(1, 10), Vector2i(2, 10)],
		"Room4": [Vector2i(3, 10), Vector2i(4, 10)],
		"Room5": [Vector2i(4, 9), Vector2i(5, 9), Vector2i(4, 8), Vector2i(5, 8)],
	},
	"Chapter5": {
		"Room1": [Vector2i(10, 4), Vector2i(10, 3)],
		"Room2": [Vector2i(10, 2), Vector2i(11, 2)],
		"Room3": [Vector2i(10, 1), Vector2i(10, 0)],
		"Room4": [Vector2i(12, 1), Vector2i(12, 2)],
		"Room5": [Vector2i(11, 0), Vector2i(12, 0)],
	},
	"Chapter6": {
		"Room1": [Vector2i(7, 7), Vector2i(7, 8)],
		"Room2": [
			Vector2i(6, 9), Vector2i(7, 9), Vector2i(8, 9),
			Vector2i(6, 10), Vector2i(7, 10), Vector2i(8, 10),
		],
	},
}

# Decorative tiles along a room's bottom edge that must not count toward where the player is.
const ROOM_BOTTOM_TRIM_TILES := {
	"Chapter1/Room3": 8,
}

# Moves the player's measured position down by this many tiles, so floor-level platforms count as the bottom row.
const ROOM_PLAYER_SHIFT_DOWN_TILES := {
	"Chapter1/Room3": 6,
}
const HIGHLIGHT_FLASH_SPEED := 6.0
const HIGHLIGHT_MIN_ALPHA := 0.15
const HIGHLIGHT_MAX_ALPHA := 0.75

@onready var tile_map_layer: TileMapLayer = $Frame/Background/TileMapLayer
@onready var map_background: ColorRect = $Frame/Background
@onready var highlight: ColorRect = $Frame/Background/Highlight
@onready var location_label: Label = $BottomBar/BottomStrip/Label
@onready var back_button: Button = $BackButton

var _highlight_flash_time := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	highlight.hide()
	back_button.pressed.connect(_on_back_pressed)
	_fit_map_to_view()

func _process(delta: float) -> void:
	if not highlight.visible:
		return
	_highlight_flash_time += delta
	var pulse := (sin(_highlight_flash_time * HIGHLIGHT_FLASH_SPEED) + 1.0) / 2.0
	var color := highlight.color
	color.a = lerpf(HIGHLIGHT_MIN_ALPHA, HIGHLIGHT_MAX_ALPHA, pulse)
	highlight.color = color

func _fit_map_to_view() -> void:
	var used_rect := tile_map_layer.get_used_rect()
	if not used_rect.has_area():
		push_error("RuinsMap TileMapLayer has no map tiles.")
		return

	var tile_size := Vector2(tile_map_layer.tile_set.tile_size)
	var map_min := tile_map_layer.map_to_local(used_rect.position) - tile_size / 2.0
	var map_max := tile_map_layer.map_to_local(used_rect.end - Vector2i.ONE) + tile_size / 2.0
	var map_size := map_max - map_min
	var available_size := map_background.size - Vector2(8.0, 8.0)
	var map_scale := minf(1.0, minf(available_size.x / map_size.x, available_size.y / map_size.y))
	tile_map_layer.scale = Vector2.ONE * map_scale
	tile_map_layer.position = (map_background.size - map_size * map_scale) / 2.0 - map_min * map_scale

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("special") or event.is_action_pressed("ui_cancel"):
		_on_back_pressed()
		get_viewport().set_input_as_handled()

func clear_location() -> void:
	location_label.text = "Current Location\nUnknown"
	highlight.hide()

func set_location(chapters: Array[Chapter], player: PlayerCharacter) -> void:
	var room := _find_current_room(chapters, player.global_position)
	if room == null:
		clear_location()
		return

	var chapter := room.get_parent() as Chapter
	var chapter_title := "Chapter " + String(chapter.name).trim_prefix("Chapter")
	var room_cells: Array = ROOM_MAP_CELLS[chapter.name][room.name]
	var map_cell := _map_cell_for_position(room, player.global_position, room_cells)
	location_label.text = "Current Location\n%s - %s - [%d, %d]" % [
		chapter_title,
		"Room " + String(room.name).trim_prefix("Room"),
		map_cell.x,
		map_cell.y,
	]
	_position_highlight(map_cell)

# The player can stand in a mapped room before reaching that room's chapter checkpoint, so every chapter is searched.
func _find_current_room(chapters: Array[Chapter], player_position: Vector2) -> Node2D:
	var closest_room: Node2D
	var closest_distance := INF
	for chapter in chapters:
		if not ROOM_MAP_CELLS.has(chapter.name):
			continue
		for child in chapter.get_children():
			if not child is Node2D or not ROOM_MAP_CELLS[chapter.name].has(child.name):
				continue
			var room := child as Node2D
			var room_rect := _room_world_rect(room)
			if room_rect.has_point(player_position):
				return room
			var closest_point := player_position.clamp(room_rect.position, room_rect.end)
			var distance := closest_point.distance_squared_to(player_position)
			if distance < closest_distance:
				closest_distance = distance
				closest_room = room
	return closest_room

func _room_world_rect(room: Node2D) -> Rect2:
	var terrain := room.get_node_or_null("Terrain") as TileMapLayer
	if terrain == null or terrain.tile_set == null:
		return Rect2(room.global_position, Vector2.ZERO)

	var used_rect := terrain.get_used_rect()
	if not used_rect.has_area():
		return Rect2(room.global_position, Vector2.ZERO)
	var cell_size := Vector2(terrain.tile_set.tile_size)
	var bottom_trim := ROOM_BOTTOM_TRIM_TILES.get("%s/%s" % [room.get_parent().name, room.name], 0) as int
	var bottom_right_cell := used_rect.end - Vector2i.ONE - Vector2i(0, bottom_trim)
	var top_left := terrain.map_to_local(used_rect.position) - cell_size / 2.0
	var bottom_right := terrain.map_to_local(bottom_right_cell) + cell_size / 2.0
	var world_top_left := terrain.to_global(top_left)
	var world_bottom_right := terrain.to_global(bottom_right)
	return Rect2(world_top_left, world_bottom_right - world_top_left)

func _map_cell_for_position(room: Node2D, player_position: Vector2, room_cells: Array) -> Vector2i:
	var room_rect := _room_world_rect(room)
	var terrain := room.get_node_or_null("Terrain") as TileMapLayer
	var shift_tiles := ROOM_PLAYER_SHIFT_DOWN_TILES.get("%s/%s" % [room.get_parent().name, room.name], 0) as int
	if terrain != null and terrain.tile_set != null:
		player_position.y += shift_tiles * terrain.tile_set.tile_size.y
	var x_cells: Array[int] = []
	var y_cells: Array[int] = []
	for cell: Vector2i in room_cells:
		if not x_cells.has(cell.x):
			x_cells.append(cell.x)
		if not y_cells.has(cell.y):
			y_cells.append(cell.y)
	x_cells.sort()
	y_cells.sort()

	var x_fraction := 0.5
	var y_fraction := 0.5
	if room_rect.size.x > 0.0:
		x_fraction = clampf((player_position.x - room_rect.position.x) / room_rect.size.x, 0.0, 0.999999)
	if room_rect.size.y > 0.0:
		y_fraction = clampf((player_position.y - room_rect.position.y) / room_rect.size.y, 0.0, 0.999999)
	var x_index := mini(floori(x_fraction * x_cells.size()), x_cells.size() - 1)
	var y_index := mini(floori(y_fraction * y_cells.size()), y_cells.size() - 1)
	return Vector2i(x_cells[x_index], y_cells[y_index])

func _position_highlight(map_cell: Vector2i) -> void:
	var scaled_tile_size := Vector2(tile_map_layer.tile_set.tile_size) * tile_map_layer.scale
	var cell_center := tile_map_layer.position + tile_map_layer.map_to_local(map_cell) * tile_map_layer.scale
	highlight.position = cell_center - scaled_tile_size / 2.0
	highlight.size = scaled_tile_size
	highlight.show()

func _on_back_pressed() -> void:
	closed.emit()
