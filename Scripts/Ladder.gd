@tool
extends Area2D
class_name Ladder

@export_range(1, 64, 1) var sections := 1:
	set(value):
		sections = maxi(value, 1)
		_rebuild()

var overlapping_players: Array[Node2D] = []
var top_input_players: Array[Node2D] = []

func _ready() -> void:
	add_to_group("ladders")
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	var top_input_area := get_node_or_null("TopInputArea") as Area2D
	if top_input_area == null:
		push_error("%s needs a TopInputArea child." % name)
		return
	top_input_area.body_entered.connect(_on_top_input_body_entered)
	top_input_area.body_exited.connect(_on_top_input_body_exited)
	_rebuild()

func can_player_climb(player: Node2D, climb_input: float) -> bool:
	return overlapping_players.has(player) or (climb_input < 0.0 and top_input_players.has(player))

func is_player_in_top_input_area(player: Node2D) -> bool:
	return top_input_players.has(player)

func _rebuild() -> void:
	if not is_inside_tree():
		return
	var tile_layer := get_node_or_null("Tiles") as TileMapLayer
	var collision_shape := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if tile_layer == null or collision_shape == null:
		push_error("%s needs Tiles and a CollisionShape2D child." % name)
		return

	tile_layer.clear()
	for section in sections:
		var y := section * 2
		tile_layer.set_cell(Vector2i(0, y), 0, Vector2i(2, 5))
		tile_layer.set_cell(Vector2i(1, y), 0, Vector2i(3, 5))
		tile_layer.set_cell(Vector2i(0, y + 1), 0, Vector2i(2, 6))
		tile_layer.set_cell(Vector2i(1, y + 1), 0, Vector2i(3, 6))

	var shape := RectangleShape2D.new()
	var ladder_height := float(sections * 16)
	shape.size = Vector2(16, ladder_height)
	collision_shape.shape = shape
	collision_shape.position = Vector2(8, ladder_height / 2.0)

func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player") and not overlapping_players.has(body):
		overlapping_players.append(body)

func _on_body_exited(body: Node2D) -> void:
	if body.is_in_group("player"):
		overlapping_players.erase(body)

func _on_top_input_body_entered(body: Node2D) -> void:
	if body.is_in_group("player") and not top_input_players.has(body):
		top_input_players.append(body)

func _on_top_input_body_exited(body: Node2D) -> void:
	if body.is_in_group("player"):
		top_input_players.erase(body)
