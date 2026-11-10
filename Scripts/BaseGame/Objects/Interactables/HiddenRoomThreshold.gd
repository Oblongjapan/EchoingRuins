extends Area2D

## The TileMapLayer this threshold covers and reveals. Give each threshold its own layer.
@export var hidden_rooms: TileMapLayer

var blackout_screen: Control
var _room_rows: Array[Dictionary] = []
var _blackout_bars: Array[ColorRect] = []
var _inside_room := false

func _ready() -> void:
	if hidden_rooms == null:
		push_error("%s needs its Hidden Rooms TileMapLayer assigned." % name)
		return

	var blackout_layer := CanvasLayer.new()
	blackout_layer.layer = 5
	add_child(blackout_layer)
	blackout_screen = Control.new()
	blackout_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blackout_layer.add_child(blackout_screen)

	var used_rect := hidden_rooms.get_used_rect()
	if used_rect.size == Vector2i.ZERO:
		push_error("Hidden Rooms must contain tiles to define the room bounds.")
		return

	var tile_size := Vector2(hidden_rooms.tile_set.tile_size)
	var used_cells := hidden_rooms.get_used_cells()
	for y in range(used_rect.position.y, used_rect.end.y):
		var row_xs: Array[int] = []
		for cell in used_cells:
			if cell.y == y:
				row_xs.append(cell.x)
		row_xs.sort()

		var runs: Array[Vector2i] = []
		if not row_xs.is_empty():
			var run_start := row_xs[0]
			var previous_x := run_start
			for index in range(1, row_xs.size()):
				var x := row_xs[index]
				if x > previous_x + 1:
					runs.append(Vector2i(run_start, previous_x + 1))
					run_start = x
				previous_x = x
			runs.append(Vector2i(run_start, previous_x + 1))

		_room_rows.append({"y": y, "runs": runs})
		for run in runs:
			var collision_shape := CollisionShape2D.new()
			var rectangle_shape := RectangleShape2D.new()
			rectangle_shape.size = Vector2((run.y - run.x) * tile_size.x, tile_size.y)
			collision_shape.shape = rectangle_shape
			add_child(collision_shape)
			var first_cell_center := hidden_rooms.map_to_local(Vector2i(run.x, y))
			collision_shape.global_position = hidden_rooms.to_global(
				first_cell_center + Vector2((run.y - run.x - 1) * tile_size.x * 0.5, 0.0)
			)

		for _segment in range(runs.size() + 1):
			_add_blackout_bar()

	for _edge in 2:
		_add_blackout_bar()

	hidden_rooms.visible = true
	hidden_rooms.enabled = true
	blackout_screen.visible = false
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

func _add_blackout_bar() -> void:
	var bar := ColorRect.new()
	bar.color = Color.BLACK
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blackout_screen.add_child(bar)
	_blackout_bars.append(bar)

func _process(_delta: float) -> void:
	if _inside_room:
		_update_blackout()

func _on_body_entered(body: Node2D) -> void:
	if _is_active_player(body):
		_set_inside_room(true)

func _on_body_exited(body: Node2D) -> void:
	if _is_active_player(body):
		_set_inside_room(false)

func _is_active_player(body: Node2D) -> bool:
	return body is PlayerCharacter and not body.replaying

func _set_inside_room(inside: bool) -> void:
	if _inside_room == inside:
		return
	_inside_room = inside
	hidden_rooms.visible = not inside
	hidden_rooms.enabled = not inside
	blackout_screen.visible = inside
	if inside:
		_update_blackout()

func _update_blackout() -> void:
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		push_error("Room blackout requires an active Camera2D.")
		set_process(false)
		return

	var used_rect := hidden_rooms.get_used_rect()
	var tile_size := Vector2(hidden_rooms.tile_set.tile_size)
	var half_tile := tile_size * 0.5
	var screen_transform := get_viewport().get_canvas_transform()
	var viewport_size := get_viewport_rect().size
	var first_cell := used_rect.position
	var last_cell := used_rect.end - Vector2i.ONE
	var top_left := hidden_rooms.map_to_local(first_cell) - half_tile
	var bottom_right := hidden_rooms.map_to_local(last_cell) + half_tile
	var projected_top_y := (screen_transform * hidden_rooms.to_global(top_left)).y
	var projected_bottom_y := (screen_transform * hidden_rooms.to_global(bottom_right)).y
	var top_y := clampf(minf(projected_top_y, projected_bottom_y), 0.0, viewport_size.y)
	var bottom_y := clampf(maxf(projected_top_y, projected_bottom_y), 0.0, viewport_size.y)

	var bar_index := 0
	_set_bar(bar_index, Vector2.ZERO, Vector2(viewport_size.x, top_y))
	bar_index += 1
	_set_bar(bar_index, Vector2(0.0, bottom_y), Vector2(viewport_size.x, viewport_size.y - bottom_y))
	bar_index += 1

	for row in _room_rows:
		var y: int = row["y"]
		var runs: Array[Vector2i] = row["runs"]
		var row_center := hidden_rooms.map_to_local(Vector2i(used_rect.position.x, y))
		var row_top_local := row_center - Vector2(0.0, half_tile.y)
		var row_bottom_local := row_center + Vector2(0.0, half_tile.y)
		var projected_row_top := (screen_transform * hidden_rooms.to_global(row_top_local)).y
		var projected_row_bottom := (screen_transform * hidden_rooms.to_global(row_bottom_local)).y
		var row_top := clampf(minf(projected_row_top, projected_row_bottom), 0.0, viewport_size.y)
		var row_bottom := clampf(maxf(projected_row_top, projected_row_bottom), 0.0, viewport_size.y)
		var cursor := 0.0

		for run in runs:
			var run_left_center := hidden_rooms.map_to_local(Vector2i(run.x, y))
			var run_right_center := hidden_rooms.map_to_local(Vector2i(run.y - 1, y))
			var screen_left := screen_transform * hidden_rooms.to_global(
				Vector2(run_left_center.x - half_tile.x, row_top_local.y)
			)
			var screen_right := screen_transform * hidden_rooms.to_global(
				Vector2(run_right_center.x + half_tile.x, row_top_local.y)
			)
			var left := clampf(minf(screen_left.x, screen_right.x), 0.0, viewport_size.x)
			var right := clampf(maxf(screen_left.x, screen_right.x), 0.0, viewport_size.x)
			if left > cursor:
				_set_bar(bar_index, Vector2(cursor, row_top), Vector2(left - cursor, row_bottom - row_top))
			else:
				_set_bar(bar_index, Vector2.ZERO, Vector2.ZERO)
			bar_index += 1
			cursor = maxf(cursor, right)

		if cursor < viewport_size.x:
			_set_bar(bar_index, Vector2(cursor, row_top), Vector2(viewport_size.x - cursor, row_bottom - row_top))
		else:
			_set_bar(bar_index, Vector2.ZERO, Vector2.ZERO)
		bar_index += 1

func _set_bar(index: int, bar_position: Vector2, bar_size: Vector2) -> void:
	var bar := _blackout_bars[index]
	bar.position = bar_position
	bar.size = bar_size
