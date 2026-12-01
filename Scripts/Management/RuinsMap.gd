extends Node2D
class_name RuinsMap

signal closed
## Quick Travel: the player confirmed travelling to this checkpoint.
signal travel_requested(checkpoint: Checkpoint)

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
		"Room5": [Vector2i(2, 8), Vector2i(2, 9), Vector2i(3, 8), Vector2i(3, 9)],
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

# Replaces these tiles until the Chapter 3 boss is defeated, so the entrances to the extra sections stay hidden.
const HIDDEN_ENTRANCE_TILES := {
	Vector2i(2, 6): {
		"atlas": Vector2i(0, 2),
		"alternative": TileSetAtlasSource.TRANSFORM_TRANSPOSE | TileSetAtlasSource.TRANSFORM_FLIP_V,
	},
	Vector2i(10, 5): {"atlas": Vector2i(0, 2), "alternative": 0},
}
const TILE_SOURCE_ID := 0
const DIRECTION_ACTIONS := {
	&"ui_left": Vector2i.LEFT,
	&"ui_right": Vector2i.RIGHT,
	&"ui_up": Vector2i.UP,
	&"ui_down": Vector2i.DOWN,
}
# How far outside a room a checkpoint's respawn point can be and still count as being in it.
const CHECKPOINT_ROOM_MARGIN := 16.0
# How far outside a room the player can be and still be located in it, for example while falling into a pit.
const CURRENT_ROOM_MARGIN := 64.0
const CHECKPOINT_COLOR := Color(0.2, 0.5, 1.0, 0.6)
const HIGHLIGHT_FLASH_SPEED := 6.0
const HIGHLIGHT_MIN_ALPHA := 0.15
const HIGHLIGHT_MAX_ALPHA := 0.75
# Upper limit of selection steps a scripted Quick Travel takes before it jumps straight to the checkpoint.
const MAX_SCRIPTED_STEPS := 24

@onready var tile_map_layer: TileMapLayer = $Frame/Background/TileMapLayer
@onready var map_background: ColorRect = $Frame/Background
@onready var highlight: ColorRect = $Frame/Background/Highlight
@onready var title_label: Label = $TopBar/TopStrip/Label
@onready var location_label: Label = $BottomBar/BottomStrip/Label
@onready var back_button: Button = $BackButton
@onready var confirm_prompt: Node2D = $ConfirmPrompt
@onready var confirm_label: Label = $ConfirmPrompt/Panel/Label
@onready var _cursor: MenuCursorSizer = $CursorSizer
@onready var _callouts: ButtonCallouts = $ButtonCallouts

var _highlight_flash_time := 0.0
var _game: Game
var _quick_travel := false
var _full_tiles := {}
var _checkpoints_by_cell := {}
var _selected_cell := Vector2i(-1, -1)
var _current_room_key := ""
var _checkpoint_rects: Array[ColorRect] = []
var _pending_checkpoint: Checkpoint
var _held_direction_actions: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	highlight.hide()
	confirm_prompt.hide()
	_cursor.follow(highlight)
	_callouts.set_texts("", "Back")
	back_button.pressed.connect(_on_back_pressed)
	for cell in tile_map_layer.get_used_cells():
		_full_tiles[cell] = {
			"atlas": tile_map_layer.get_cell_atlas_coords(cell),
			"alternative": tile_map_layer.get_cell_alternative_tile(cell),
		}
	_fit_map_to_view()

func _process(delta: float) -> void:
	_highlight_flash_time += delta
	var pulse := (sin(_highlight_flash_time * HIGHLIGHT_FLASH_SPEED) + 1.0) / 2.0
	var alpha := lerpf(HIGHLIGHT_MIN_ALPHA, HIGHLIGHT_MAX_ALPHA, pulse)
	if highlight.visible:
		highlight.color.a = alpha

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
	var direction_action := _get_new_direction_action(event)
	var direction_pressed := false
	for action: StringName in DIRECTION_ACTIONS:
		if event.is_action_pressed(action):
			direction_pressed = true
			break
	var cancel := event.is_action_pressed("pause") or event.is_action_pressed("special") or event.is_action_pressed("ui_cancel")
	if _pending_checkpoint != null:
		if event.is_action_pressed("action") and not event.is_echo():
			_confirm_travel()
		elif cancel:
			_hide_confirm_prompt()
		elif direction_pressed:
			get_viewport().set_input_as_handled()
		else:
			return
		get_viewport().set_input_as_handled()
		return
	if cancel:
		_on_back_pressed()
		get_viewport().set_input_as_handled()
		return
	if not _quick_travel:
		return
	if event.is_action_pressed("action") and not event.is_echo():
		if _checkpoints_by_cell.has(_selected_cell):
			_show_confirm_prompt(_checkpoints_by_cell[_selected_cell][0])
			get_viewport().set_input_as_handled()
		return
	if direction_pressed:
		if direction_action != &"":
			_move_selection(DIRECTION_ACTIONS[direction_action])
		get_viewport().set_input_as_handled()

func _get_new_direction_action(event: InputEvent) -> StringName:
	for action: StringName in DIRECTION_ACTIONS:
		if event.is_action_released(action):
			_held_direction_actions.erase(action)
		elif event.is_action_pressed(action) and not _held_direction_actions.has(action):
			_held_direction_actions[action] = true
			return action
	return &""

## Shows only the rooms the player has explored. With quick_travel the map becomes a checkpoint picker.
func setup(game: Game, quick_travel := false) -> void:
	_game = game
	_quick_travel = quick_travel
	_callouts.set_texts("Travel" if quick_travel else "", "Back")
	var player := game.get_active_player()
	_current_room_key = ""
	if player != null:
		var current_room := find_room_at(game.chapters, player.global_position, CURRENT_ROOM_MARGIN)
		if current_room != null:
			_current_room_key = room_key(current_room)
			game.visited_rooms[_current_room_key] = true
	game.update_visited_rooms()
	if quick_travel:
		_collect_checkpoints_by_cell()
	_refresh_tiles()
	if quick_travel:
		_begin_quick_travel()
	elif player == null:
		clear_location()
	else:
		set_location(game.chapters, player)

func _shown_room_keys() -> Array:
	var keys := {}
	if _game.all_checkpoints_unlocked:
		for chapter_name: String in ROOM_MAP_CELLS:
			for room_name: String in ROOM_MAP_CELLS[chapter_name]:
				keys["%s/%s" % [chapter_name, room_name]] = true
		return keys.keys()
	for key in _game.visited_rooms:
		keys[key] = true
	for cell: Vector2i in _checkpoints_by_cell:
		var room_key_for_cell := _room_key_for_cell(cell)
		if room_key_for_cell != "":
			keys[room_key_for_cell] = true
	return keys.keys()

func _shown_map_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for key in _shown_room_keys():
		cells.append_array(_shown_cells(key))
	return cells

func _refresh_tiles() -> void:
	tile_map_layer.clear()
	for key in _shown_room_keys():
		for cell: Vector2i in get_room_cells(key):
			if _full_tiles.has(cell):
				var tile: Dictionary = _full_tiles[cell]
				tile_map_layer.set_cell(cell, TILE_SOURCE_ID, tile["atlas"], tile["alternative"])
	if _game.chapter3_boss_defeated:
		return
	for cell: Vector2i in HIDDEN_ENTRANCE_TILES:
		if tile_map_layer.get_cell_source_id(cell) != -1:
			var replacement: Dictionary = HIDDEN_ENTRANCE_TILES[cell]
			tile_map_layer.set_cell(cell, TILE_SOURCE_ID, replacement["atlas"], replacement["alternative"])

# The cells of a room that are drawn on the map.
func _shown_cells(room_key_name: String) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for cell: Vector2i in get_room_cells(room_key_name):
		if tile_map_layer.get_cell_source_id(cell) != -1:
			cells.append(cell)
	return cells

func _collect_checkpoints_by_cell() -> void:
	_checkpoints_by_cell.clear()
	for checkpoint in _game.checkpoints:
		if _is_tutorial_checkpoint(checkpoint) or not _game.is_checkpoint_available(checkpoint):
			continue
		# Map the trigger's location. Its respawn offset can deliberately place the respawn elsewhere.
		var room := get_checkpoint_room(_game.chapters, checkpoint)
		if room == null:
			continue
		var cells: Array = ROOM_MAP_CELLS[room.get_parent().name][room.name]
		var cell := _map_cell_for_position(room, checkpoint.global_position, cells)
		if not _checkpoints_by_cell.has(cell):
			_checkpoints_by_cell[cell] = []
		_checkpoints_by_cell[cell].append(checkpoint)

func _is_tutorial_checkpoint(checkpoint: Checkpoint) -> bool:
	var ancestor: Node = checkpoint
	while ancestor != null:
		if ancestor is Chapter:
			return ancestor.name == "Tutorial"
		ancestor = ancestor.get_parent()
	return false

func _begin_quick_travel() -> void:
	title_label.text = "QUICK TRAVEL"
	highlight.hide()
	highlight.z_index = 3
	for cell: Vector2i in _checkpoints_by_cell:
		if tile_map_layer.get_cell_source_id(cell) != -1:
			_add_rect(cell, CHECKPOINT_COLOR, _checkpoint_rects)

	var start := Vector2i(-1, -1)
	var player := _game.get_active_player()
	if player != null and _current_room_key != "":
		var room := find_room_at(_game.chapters, player.global_position, CURRENT_ROOM_MARGIN)
		if room != null:
			var room_cells: Array = ROOM_MAP_CELLS[room.get_parent().name][room.name]
			start = _map_cell_for_position(room, player.global_position, room_cells)
	if not _shown_map_cells().has(start):
		var visible_checkpoints: Array[Vector2i] = []
		for cell: Vector2i in _checkpoints_by_cell:
			if tile_map_layer.get_cell_source_id(cell) != -1:
				visible_checkpoints.append(cell)
		if not visible_checkpoints.is_empty():
			start = visible_checkpoints[0]
		else:
			var visible_cells := _shown_map_cells()
			start = visible_cells[0] if not visible_cells.is_empty() else Vector2i(-1, -1)
	_select_cell(start)

func _select_cell(cell: Vector2i) -> void:
	_selected_cell = cell
	if tile_map_layer.get_cell_source_id(cell) == -1:
		location_label.text = "No explored rooms"
		return
	_position_highlight(cell)
	var key := _room_key_for_cell(cell)
	var chapter_name := "Unknown"
	var room_name := "Unknown"
	if key != "":
		var parts: PackedStringArray = key.split("/")
		chapter_name = parts[0]
		room_name = parts[1]
	location_label.text = "Chapter %s - Room %s\n%s" % [
		chapter_name.trim_prefix("Chapter"),
		room_name.trim_prefix("Room"),
		Controls.format_text("Press [Action] to travel") if _checkpoints_by_cell.has(cell) else "No checkpoint here",
	]

# Moves to the next visible checkpoint in the pressed direction.
func _move_selection(direction: Vector2i) -> void:
	if tile_map_layer.get_cell_source_id(_selected_cell) == -1:
		return
	var best := Vector2i(-1, -1)
	var best_score := INF
	for cell: Vector2i in _checkpoints_by_cell:
		if tile_map_layer.get_cell_source_id(cell) == -1:
			continue
		if cell == _selected_cell:
			continue
		var offset := cell - _selected_cell
		var along := offset.x * direction.x + offset.y * direction.y
		if along <= 0:
			continue
		var across := absi(offset.x * direction.y - offset.y * direction.x)
		var score := float(along + 2 * across)
		if score < best_score:
			best_score = score
			best = cell
	if best != Vector2i(-1, -1):
		_select_cell(best)

func _room_key_for_cell(cell: Vector2i) -> String:
	for chapter_name: String in ROOM_MAP_CELLS:
		for room_name: String in ROOM_MAP_CELLS[chapter_name]:
			if ROOM_MAP_CELLS[chapter_name][room_name].has(cell):
				return "%s/%s" % [chapter_name, room_name]
	return ""

func _add_rect(map_cell: Vector2i, color: Color, rects: Array[ColorRect]) -> void:
	var cell_rect := _cell_rect(map_cell)
	var rect := ColorRect.new()
	rect.position = cell_rect.position
	rect.size = cell_rect.size
	rect.color = color
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.z_index = 2
	map_background.add_child(rect)
	rects.append(rect)

func _show_confirm_prompt(checkpoint: Checkpoint) -> void:
	_pending_checkpoint = checkpoint
	confirm_label.text = Controls.format_text("Travel to this\ncheckpoint?\n[Action]: Yes    [Special]: No")
	highlight.hide()
	confirm_prompt.show()

func _hide_confirm_prompt() -> void:
	_pending_checkpoint = null
	confirm_prompt.hide()
	if _quick_travel and tile_map_layer.get_cell_source_id(_selected_cell) != -1:
		_position_highlight(_selected_cell)

func _confirm_travel() -> void:
	var checkpoint := _pending_checkpoint
	_hide_confirm_prompt()
	travel_requested.emit(checkpoint)

## Quick Travel for the story: moves the selection over to the checkpoint's tile one step at a time, shows the
## confirmation and confirms it, as if the player had. Returns false (doing nothing) if the checkpoint isn't on the map.
func play_scripted_travel(checkpoint: Checkpoint, step_time: float) -> bool:
	var target := Vector2i(-1, -1)
	for cell: Vector2i in _checkpoints_by_cell:
		if (_checkpoints_by_cell[cell] as Array).has(checkpoint):
			target = cell
	if not _quick_travel or target == Vector2i(-1, -1):
		return false
	var steps := 0
	while _selected_cell != target and steps < MAX_SCRIPTED_STEPS:
		steps += 1
		await get_tree().create_timer(step_time).timeout
		var offset := target - _selected_cell
		var direction := Vector2i(signi(offset.x), 0) if absi(offset.x) >= absi(offset.y) else Vector2i(0, signi(offset.y))
		var previous := _selected_cell
		_move_selection(direction)
		if _selected_cell == previous:
			_select_cell(target)
	_select_cell(target)
	await get_tree().create_timer(step_time).timeout
	_show_confirm_prompt(checkpoint)
	await get_tree().create_timer(step_time).timeout
	_confirm_travel()
	return true

static func room_key(room: Node2D) -> String:
	return "%s/%s" % [room.get_parent().name, room.name]

static func get_checkpoint_room(chapters: Array[Chapter], checkpoint: Checkpoint) -> Node2D:
	if checkpoint.map_room_name == &"":
		return find_room_at(chapters, checkpoint.global_position, CHECKPOINT_ROOM_MARGIN)

	var chapter := checkpoint.get_parent() as Chapter
	var room_name := String(checkpoint.map_room_name)
	if chapter == null or not ROOM_MAP_CELLS.has(chapter.name) or not ROOM_MAP_CELLS[chapter.name].has(room_name):
		push_error("Checkpoint %s references unmapped Ruins Map room %s." % [checkpoint.get_path(), room_name])
		return null
	var room := chapter.get_node_or_null(NodePath(room_name)) as Node2D
	if room == null:
		push_error("Checkpoint %s references missing Ruins Map room %s." % [checkpoint.get_path(), room_name])
	return room

static func get_room_cells(key: String) -> Array:
	var parts := key.split("/")
	return ROOM_MAP_CELLS[parts[0]][parts[1]]

func is_quick_travel() -> bool:
	return _quick_travel

func clear_location() -> void:
	location_label.text = "Current Location\nUnknown"
	highlight.hide()

func set_location(chapters: Array[Chapter], player: PlayerCharacter) -> void:
	var room := find_room_at(chapters, player.global_position, CURRENT_ROOM_MARGIN)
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

## The mapped room containing a global position, or failing that the closest one within max_distance.
## The player can stand in a mapped room before reaching that room's chapter checkpoint, so every chapter is searched.
static func find_room_at(chapters: Array[Chapter], point: Vector2, max_distance := INF) -> Node2D:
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
			if room_rect.has_point(point):
				return room
			var closest_point := point.clamp(room_rect.position, room_rect.end)
			var distance := closest_point.distance_to(point)
			if distance < closest_distance and distance <= max_distance:
				closest_distance = distance
				closest_room = room
	return closest_room

static func _room_world_rect(room: Node2D) -> Rect2:
	var terrain := room.get_node_or_null("Terrain") as TileMapLayer
	if terrain == null or terrain.tile_set == null:
		return Rect2(room.global_position, Vector2.ZERO)

	var used_rect := terrain.get_used_rect()
	if not used_rect.has_area():
		return Rect2(room.global_position, Vector2.ZERO)
	var cell_size := Vector2(terrain.tile_set.tile_size)
	var bottom_right_cell := used_rect.end - Vector2i.ONE
	var top_left := terrain.map_to_local(used_rect.position) - cell_size / 2.0
	var bottom_right := terrain.map_to_local(bottom_right_cell) + cell_size / 2.0
	var world_top_left := terrain.to_global(top_left)
	var world_bottom_right := terrain.to_global(bottom_right)
	return Rect2(world_top_left, world_bottom_right - world_top_left)

static func _map_cell_for_position(room: Node2D, player_position: Vector2, room_cells: Array) -> Vector2i:
	var room_rect := _room_world_rect(room)
	var terrain := room.get_node_or_null("Terrain") as TileMapLayer
	var x_cells: Array[int] = []
	var y_cells: Array[int] = []
	for cell: Vector2i in room_cells:
		if not x_cells.has(cell.x):
			x_cells.append(cell.x)
		if not y_cells.has(cell.y):
			y_cells.append(cell.y)
	x_cells.sort()
	y_cells.sort()

	if room_key(room) == "Chapter1/Room3" and terrain != null:
		var terrain_cell := terrain.local_to_map(terrain.to_local(player_position))
		var custom_x_fraction := clampf(float(terrain_cell.x) / 34.0, 0.0, 0.999999)
		var custom_x_index := mini(floori(custom_x_fraction * x_cells.size()), x_cells.size() - 1)
		var custom_y_index := 0 if terrain_cell.y <= 9 else (1 if terrain_cell.y <= 20 else 2)
		return Vector2i(x_cells[custom_x_index], y_cells[custom_y_index])

	var x_fraction := 0.5
	var y_fraction := 0.5
	if room_rect.size.x > 0.0:
		x_fraction = clampf((player_position.x - room_rect.position.x) / room_rect.size.x, 0.0, 0.999999)
	if room_rect.size.y > 0.0:
		y_fraction = clampf((player_position.y - room_rect.position.y) / room_rect.size.y, 0.0, 0.999999)
	var x_index := mini(floori(x_fraction * x_cells.size()), x_cells.size() - 1)
	var y_index := mini(floori(y_fraction * y_cells.size()), y_cells.size() - 1)
	return Vector2i(x_cells[x_index], y_cells[y_index])

func _cell_rect(map_cell: Vector2i) -> Rect2:
	var scaled_tile_size := Vector2(tile_map_layer.tile_set.tile_size) * tile_map_layer.scale
	var cell_center := tile_map_layer.position + tile_map_layer.map_to_local(map_cell) * tile_map_layer.scale
	return Rect2(cell_center - scaled_tile_size / 2.0, scaled_tile_size)

func _position_highlight(map_cell: Vector2i) -> void:
	var cell_rect := _cell_rect(map_cell)
	highlight.position = cell_rect.position
	highlight.size = cell_rect.size
	highlight.show()

func _on_back_pressed() -> void:
	closed.emit()
