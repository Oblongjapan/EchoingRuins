@tool
extends Area2D
class_name Ladder

const SECTION_SIZE := 16
## Seconds per section while a linked Ladder extends or collapses.
const SECTION_TIME := 0.08
const DEFAULT_LADDER_SPRITE := preload("res://Assets/Tilemaps/Objects/Ladders/Metal Ladder.png")

## The Ladder's full length. A Ladder with a link_id only reaches it while extended.
@export_range(1, 64, 1) var sections := 1:
	set(value):
		sections = maxi(value, 1)
		if is_node_ready() and (Engine.is_editor_hint() or not _is_linked()):
			_current_sections = sections
		_rebuild()
@export var ladder_sprite: Texture2D = DEFAULT_LADDER_SPRITE:
	set(value):
		ladder_sprite = value
		if is_node_ready():
			_sprite.texture = value
			_rebuild()
## When set, the Ladder stays one section long and extends to its full length while switches with this
## link ID are active, then collapses again when they release. Shown at full length in the editor.
@export var link_id: StringName = &""
## The Ladder starts at its full length and collapses to one section while the link ID is active.
@export var start_open := false

var overlapping_players: Array[Node2D] = []
var top_input_players: Array[Node2D] = []

var _current_sections := 1
var _active_switches := 0
var _step_time := 0.0
var _checkpoint_completed := false

@onready var _sprite: Sprite2D = $Sprite2D

func _ready() -> void:
	_sprite.texture = ladder_sprite
	_current_sections = _get_target_sections() if not Engine.is_editor_hint() else sections
	if not Engine.is_editor_hint():
		add_to_group("ladders")
		if _is_linked():
			add_to_group(Door.LINK_GROUP_PREFIX + link_id)
		body_entered.connect(_on_body_entered)
		body_exited.connect(_on_body_exited)
	var top_input_area := get_node_or_null("TopInputArea") as Area2D
	if top_input_area == null:
		push_error("%s needs a TopInputArea child." % name)
		return
	if not Engine.is_editor_hint():
		top_input_area.body_entered.connect(_on_top_input_body_entered)
		top_input_area.body_exited.connect(_on_top_input_body_exited)
	_rebuild()
	set_process(not Engine.is_editor_hint() and _is_linked())

func _process(delta: float) -> void:
	var target := _get_target_sections()
	if _current_sections == target:
		_step_time = 0.0
		return
	_step_time += delta
	while _step_time >= SECTION_TIME and _current_sections != target:
		_step_time -= SECTION_TIME
		_current_sections += signi(target - _current_sections)
	_rebuild()

## Called by switches with the same link ID; the Ladder is extended while any of them is pressed.
func set_switch_pressed(pressed: bool) -> void:
	_active_switches = maxi(_active_switches + (1 if pressed else -1), 0)

## Called by a Checkpoint with the same link ID once it is reached: the Ladder then behaves as if a
## switch stays pressed.
func set_checkpoint_completed() -> void:
	if _checkpoint_completed:
		return
	_checkpoint_completed = true
	set_switch_pressed(true)

func _is_linked() -> bool:
	return link_id != &""

func _get_target_sections() -> int:
	if not _is_linked():
		return sections
	return sections if (_active_switches > 0) != start_open else 1

func can_player_climb(player: Node2D, climb_input: float) -> bool:
	return overlapping_players.has(player) or (climb_input < 0.0 and top_input_players.has(player))

func is_player_in_climbable_area(player: Node2D) -> bool:
	return overlapping_players.has(player) or top_input_players.has(player)

## Whether a global point is inside the Ladder's current length.
func contains_point(point: Vector2) -> bool:
	var collision_shape := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if collision_shape == null or collision_shape.shape == null:
		return false
	return collision_shape.shape.get_rect().has_point(collision_shape.to_local(point))

func is_point_in_bottom_half(point: Vector2) -> bool:
	var collision_shape := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if collision_shape == null or collision_shape.shape == null:
		return false
	var shape_rect := collision_shape.shape.get_rect()
	var section_height := shape_rect.size.y / float(_current_sections)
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
	var ladder_height := float(_current_sections * SECTION_SIZE)
	shape.size = Vector2(SECTION_SIZE, ladder_height)
	collision_shape.shape = shape
	collision_shape.position = Vector2(SECTION_SIZE / 2.0, ladder_height / 2.0)

	var section_sprites: Array[Sprite2D] = []
	for child in _sprite.get_children():
		if child is Sprite2D:
			section_sprites.append(child)
	while section_sprites.size() > _current_sections - 1:
		var extra: Sprite2D = section_sprites.pop_back()
		_sprite.remove_child(extra)
		extra.queue_free()
	while section_sprites.size() < _current_sections - 1:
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
