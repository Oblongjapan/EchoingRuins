extends TileMapLayer

const GoopPipes := preload("res://Scripts/BaseGame/Objects/Hazards/GoopPipes.gd")

const PLAYER_COLLISION_MASK := 1

var _areas: Array[Area2D] = []

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	if tile_set == null:
		push_error("%s needs a TileSet to create lightning trap collision." % name)
		return
	for cell in get_used_cells():
		if get_cell_source_id(cell) != GoopPipes.GOOP_SOURCE:
			_add_collision_area(cell)
	var goop_pipes := GoopPipes.new()
	goop_pipes.name = "GoopPipes"
	add_child(goop_pipes)

# A player standing still in a trap isn't re-entering it, so hit whoever is still inside once the cooldown ends.
func _physics_process(_delta: float) -> void:
	for area in _areas:
		for body in area.get_overlapping_bodies():
			_on_body_entered(body, area)

func _add_collision_area(cell: Vector2i) -> void:
	var area := Area2D.new()
	area.name = "Collision_%d_%d" % [cell.x, cell.y]
	area.collision_layer = 0
	area.collision_mask = PLAYER_COLLISION_MASK
	area.monitorable = false
	area.position = map_to_local(cell)

	var collision := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(tile_set.tile_size)
	collision.shape = shape
	area.add_child(collision)
	area.body_entered.connect(_on_body_entered.bind(area))
	add_child(area)
	_areas.append(area)

func _on_body_entered(body: Node2D, source: Area2D) -> void:
	var player := body as PlayerCharacter
	if player == null or player.replaying:
		return
	var game := get_tree().get_first_node_in_group("game") as Game
	if game == null:
		push_error("Lightning trap needs a Game node to damage the player.")
		return

	var entry_direction := player.velocity
	if not game.take_player_hit(player, source) or game.is_dying:
		return
	if entry_direction.is_zero_approx():
		entry_direction = player.global_position - source.global_position
	player.launch_away_from(entry_direction)
	player.start_electric_cooldown_effect(game.damage_cooldown)
