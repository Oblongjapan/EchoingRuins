@tool
extends Area2D
class_name Ladder

const SECTION_SIZE := 16
const DEFAULT_LADDER_SPRITE := preload("res://Assets/Tilemaps/Objects/Ladders/Metal Ladder.png")

@export_range(1, 64, 1) var sections := 1:
	set(value):
		sections = maxi(value, 1)
		_rebuild()
@export var ladder_sprite: Texture2D = DEFAULT_LADDER_SPRITE:
	set(value):
		ladder_sprite = value
		if is_node_ready():
			_sprite.texture = value
			_rebuild()

var overlapping_players: Array[Node2D] = []
var top_input_players: Array[Node2D] = []

@onready var _sprite: Sprite2D = $Sprite2D

func _ready() -> void:
	_sprite.texture = ladder_sprite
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

func is_player_in_climbable_area(player: Node2D) -> bool:
	return overlapping_players.has(player) or top_input_players.has(player)

func is_point_in_bottom_half(point: Vector2) -> bool:
	var collision_shape := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if collision_shape == null or collision_shape.shape == null:
		return false
	var shape_rect := collision_shape.shape.get_rect()
	var section_height := shape_rect.size.y / float(sections)
	return collision_shape.to_local(point).y >= shape_rect.end.y - section_height / 2.0

func is_player_in_top_input_area(player: Node2D) -> bool:
	return top_input_players.has(player)

func _rebuild() -> void:
	if not is_inside_tree() or not is_instance_valid(_sprite):
		return
	var collision_shape := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if collision_shape == null:
		push_error("%s needs a CollisionShape2D child." % name)
		return

	var shape := RectangleShape2D.new()
	var ladder_height := float(sections * SECTION_SIZE)
	shape.size = Vector2(SECTION_SIZE, ladder_height)
	collision_shape.shape = shape
	collision_shape.position = Vector2(SECTION_SIZE / 2.0, ladder_height / 2.0)

	var section_sprites: Array[Sprite2D] = []
	for child in _sprite.get_children():
		if child is Sprite2D:
			section_sprites.append(child)
	while section_sprites.size() > sections - 1:
		var extra: Sprite2D = section_sprites.pop_back()
		_sprite.remove_child(extra)
		extra.queue_free()
	while section_sprites.size() < sections - 1:
		var extra := Sprite2D.new()
		extra.centered = false
		_sprite.add_child(extra)
		section_sprites.append(extra)
	for index in section_sprites.size():
		section_sprites[index].texture = ladder_sprite
		section_sprites[index].position = Vector2(0, (index + 1) * SECTION_SIZE)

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
