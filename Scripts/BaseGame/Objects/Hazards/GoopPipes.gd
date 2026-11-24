extends Node2D
## Animated goop pipes, added as a child of a hazards TileMapLayer by LightningTrap.gd and drawn on
## that layer's tiles. Each pipe-end tile (Pipe Goop atlas 0,1) drips forever: a drop forms under
## the pipe, falls to the last cell above the ground, splashes and leaves a 3-tile pool. Drops and
## pools hurt the player. A stasis projectile hitting the pipe end or a drop in the air stops the
## dripping for freeze_duration seconds and the pool dries up from the edges toward the center. A
## drop frozen in the air stops hurting and becomes a one-way platform until the freeze ends, then
## it resumes falling.

const GOOP_SOURCE := 0
const PIPE_END := Vector2i(0, 1)
const DROP_FORMING := Vector2i(0, 2)
const DROP_FALLING := Vector2i(0, 3)
const SPLASH_IMPACT := Vector2i(1, 2)
const SPLASH_SETTLE := Vector2i(1, 3)
const POOL := Vector2i(0, 4)

const PLAYER_COLLISION_MASK := 1
const STASIS_TARGET_LAYER := 2
const STASIS_TARGET_GROUP := &"stasis_target"
const FROZEN_PLATFORM_LAYER := 4
const FROZEN_DROP_COLLISION_DATA := "Frozen Drop Collision Rect"
const DROP_TARGET_RECT := Rect2(-3.0, -4.0, 6.0, 8.0)
const FROZEN_PLATFORM_RECT := Rect2(-3.0, -4.0, 6.0, 4.0)
const MAX_FALL_CELLS := 64
# Alternative tile ids ALTERNATIVE_BASE + n draw a pool tile n pixels lower to sit on a collision that starts below its tile's top.
const ALTERNATIVE_BASE := 100

enum Phase { FORMING, FALLING, SPLASH_IMPACT, SPLASH_SETTLE, SPREADING, IDLE, FROZEN }

@export_range(0.1, 60.0, 0.1) var freeze_duration := 3.0
@export_range(0.05, 5.0, 0.05) var form_time := 0.5
@export_range(0.01, 1.0, 0.01) var fall_step_time := 0.07
@export_range(0.01, 1.0, 0.01) var splash_time := 0.12
@export_range(0.01, 2.0, 0.01) var spread_time := 0.2
@export_range(0.0, 10.0, 0.05) var drip_interval := 0.8
@export_range(0.01, 2.0, 0.01) var dry_step_time := 0.4

var _layer: TileMapLayer
var _pipes: Array[Pipe] = []
var _damage_areas: Dictionary = {}
# Cells holding goop tiles drawn by this script, as opposed to tiles painted in the layer.
var _owned_cells: Dictionary = {}

class Pipe:
	var cell: Vector2i
	var landing_row := 0
	var drop_row := 0
	var phase := Phase.IDLE
	var timer := 0.0
	var spread := false
	var freeze_remaining := 0.0
	var dry_stage := 0
	var drop_frozen := false
	var drop_target: Area2D
	var drop_target_shape: CollisionShape2D
	var platform: StaticBody2D
	var platform_shape: CollisionShape2D
	var pipe_stasis: StasisEffect
	var drop_stasis: StasisEffect

class StasisTarget extends Area2D:
	signal stasis_hit

	func take_hit(_attacker: Node) -> void:
		stasis_hit.emit()

func _ready() -> void:
	_layer = get_parent() as TileMapLayer
	if _layer == null or _layer.tile_set == null:
		push_error("%s must be a child of a TileMapLayer with the goop TileSet." % name)
		return
	var collision_data_layer := _layer.tile_set.get_custom_data_layer_by_name(FROZEN_DROP_COLLISION_DATA)
	if collision_data_layer < 0:
		push_error("%s TileSet needs a '%s' custom data layer." % [name, FROZEN_DROP_COLLISION_DATA])
		return
	if _layer.tile_set.get_custom_data_layer_type(collision_data_layer) != TYPE_RECT2:
		push_error("%s TileSet custom data layer '%s' must have type Rect2." % [name, FROZEN_DROP_COLLISION_DATA])
		return
	for cell in _layer.get_used_cells():
		if _layer.get_cell_source_id(cell) == GOOP_SOURCE and _layer.get_cell_atlas_coords(cell) == PIPE_END:
			_add_pipe(cell)

func _physics_process(delta: float) -> void:
	for pipe in _pipes:
		_advance(pipe, delta)
		_sync_drop(pipe)
	_hurt_overlapping_players()

func _add_pipe(cell: Vector2i) -> void:
	var pipe := Pipe.new()
	pipe.cell = cell
	_pipes.append(pipe)

	var pipe_target := _make_stasis_target("Stasis_%d_%d" % [cell.x, cell.y], pipe)
	pipe_target.position = _layer.map_to_local(cell)
	pipe_target.add_child(_make_shape(DROP_TARGET_RECT))
	add_child(pipe_target)

	# Follows the drop while it is in the air so a projectile can freeze it mid-fall.
	pipe.drop_target = _make_stasis_target("StasisDrop_%d_%d" % [cell.x, cell.y], pipe)
	pipe.drop_target_shape = _make_shape(DROP_TARGET_RECT)
	pipe.drop_target_shape.disabled = true
	pipe.drop_target.add_child(pipe.drop_target_shape)
	add_child(pipe.drop_target)

	pipe.platform = StaticBody2D.new()
	pipe.platform.name = "FrozenDrop_%d_%d" % [cell.x, cell.y]
	pipe.platform.collision_layer = 0
	pipe.platform.collision_mask = 0
	pipe.platform.set_collision_layer_value(FROZEN_PLATFORM_LAYER, true)
	pipe.platform_shape = _make_shape(FROZEN_PLATFORM_RECT)
	pipe.platform_shape.one_way_collision = true
	pipe.platform_shape.disabled = true
	pipe.platform.add_child(pipe.platform_shape)
	add_child(pipe.platform)

	pipe.pipe_stasis = StasisEffect.new()
	pipe.pipe_stasis.position = _layer.map_to_local(cell)
	add_child(pipe.pipe_stasis)
	pipe.drop_stasis = StasisEffect.new()
	add_child(pipe.drop_stasis)

func _make_stasis_target(target_name: String, pipe: Pipe) -> StasisTarget:
	var target := StasisTarget.new()
	target.name = target_name
	target.collision_layer = STASIS_TARGET_LAYER
	target.collision_mask = 0
	target.monitoring = false
	target.add_to_group(STASIS_TARGET_GROUP)
	target.stasis_hit.connect(_freeze.bind(pipe))
	return target

## Moves the drop's stasis target and platform to the drop and enables them only while it is in the air.
func _sync_drop(pipe: Pipe) -> void:
	var in_air := pipe.drop_frozen or pipe.phase == Phase.FORMING or pipe.phase == Phase.FALLING
	var drop_position := _layer.map_to_local(Vector2i(pipe.cell.x, pipe.drop_row))
	pipe.drop_target.position = drop_position
	pipe.drop_target_shape.set_deferred("disabled", not in_air)
	pipe.platform.position = drop_position
	pipe.platform_shape.set_deferred("disabled", not pipe.drop_frozen)

func _advance(pipe: Pipe, delta: float) -> void:
	if pipe.phase == Phase.FROZEN:
		_advance_frozen(pipe, delta)
		return
	pipe.timer -= delta
	if pipe.timer > 0.0:
		return
	match pipe.phase:
		Phase.IDLE:
			_start_drop(pipe)
		Phase.FORMING:
			if pipe.drop_row == pipe.landing_row:
				_begin_splash(pipe)
			else:
				_set_goop(Vector2i(pipe.cell.x, pipe.drop_row), DROP_FALLING)
				pipe.phase = Phase.FALLING
				pipe.timer = fall_step_time
		Phase.FALLING:
			_erase_goop(Vector2i(pipe.cell.x, pipe.drop_row))
			pipe.drop_row += 1
			if pipe.drop_row == pipe.landing_row:
				_begin_splash(pipe)
			else:
				_set_goop(Vector2i(pipe.cell.x, pipe.drop_row), DROP_FALLING)
				pipe.timer = fall_step_time
		Phase.SPLASH_IMPACT:
			_set_goop(_center_cell(pipe), SPLASH_SETTLE)
			pipe.phase = Phase.SPLASH_SETTLE
			pipe.timer = splash_time
		Phase.SPLASH_SETTLE:
			_set_goop(_center_cell(pipe), POOL)
			if pipe.spread:
				pipe.phase = Phase.IDLE
				pipe.timer = drip_interval
			else:
				pipe.phase = Phase.SPREADING
				pipe.timer = spread_time
		Phase.SPREADING:
			for side in _side_cells(pipe):
				_set_goop(side, POOL)
			pipe.spread = true
			pipe.phase = Phase.IDLE
			pipe.timer = drip_interval

func _start_drop(pipe: Pipe) -> void:
	pipe.landing_row = _find_landing_row(pipe.cell)
	if pipe.landing_row < 0:
		pipe.timer = drip_interval
		return
	pipe.drop_row = pipe.cell.y + 1
	_set_goop(Vector2i(pipe.cell.x, pipe.drop_row), DROP_FORMING)
	pipe.phase = Phase.FORMING
	pipe.timer = form_time

func _begin_splash(pipe: Pipe) -> void:
	_set_goop(_center_cell(pipe), SPLASH_IMPACT)
	pipe.phase = Phase.SPLASH_IMPACT
	pipe.timer = splash_time

func _freeze(pipe: Pipe) -> void:
	if pipe.phase != Phase.FROZEN:
		var is_drop := pipe.phase == Phase.FORMING or pipe.phase == Phase.FALLING
		if is_drop:
			# The frozen drop keeps its tile but is harmless; it can be stood on instead.
			var drop_cell := Vector2i(pipe.cell.x, pipe.drop_row)
			var tile_data := _layer.get_cell_tile_data(drop_cell)
			if tile_data == null:
				push_error("%s has no TileData for frozen goop drop at %s." % [name, drop_cell])
				return
			var collision_rect: Rect2 = tile_data.get_custom_data(FROZEN_DROP_COLLISION_DATA)
			var platform_shape := pipe.platform_shape.shape as RectangleShape2D
			platform_shape.size = collision_rect.size
			pipe.platform_shape.position = collision_rect.get_center()
			_remove_damage_area(drop_cell)
			pipe.drop_stasis.position = _layer.map_to_local(drop_cell)
			pipe.drop_stasis.freeze(DROP_TARGET_RECT, collision_rect)
		pipe.pipe_stasis.freeze(DROP_TARGET_RECT)
		pipe.drop_frozen = is_drop
		pipe.phase = Phase.FROZEN
		pipe.dry_stage = 0
		pipe.timer = 0.0
	else:
		pipe.pipe_stasis.pulse()
		if pipe.drop_frozen:
			pipe.drop_stasis.pulse()
	# Hitting a frozen pipe again restarts the freeze.
	pipe.freeze_remaining = freeze_duration

func _advance_frozen(pipe: Pipe, delta: float) -> void:
	pipe.freeze_remaining -= delta
	if pipe.freeze_remaining <= 0.0:
		pipe.pipe_stasis.thaw()
		pipe.drop_stasis.thaw()
		_dry_remaining_pool(pipe)
		pipe.spread = false
		pipe.timer = 0.0
		if pipe.drop_frozen:
			pipe.drop_frozen = false
			_set_goop(Vector2i(pipe.cell.x, pipe.drop_row), DROP_FALLING)
			pipe.phase = Phase.FALLING
			pipe.timer = fall_step_time
		else:
			pipe.phase = Phase.IDLE
		return
	if pipe.dry_stage >= 2:
		return
	pipe.timer -= delta
	if pipe.timer > 0.0:
		return
	if pipe.dry_stage == 0:
		for side in _side_cells(pipe):
			_erase_goop(side)
	else:
		_erase_goop(_center_cell(pipe))
	pipe.dry_stage += 1
	pipe.timer = dry_step_time

func _dry_remaining_pool(pipe: Pipe) -> void:
	for side in _side_cells(pipe):
		_erase_goop(side)
	_erase_goop(_center_cell(pipe))

func _center_cell(pipe: Pipe) -> Vector2i:
	return Vector2i(pipe.cell.x, pipe.landing_row)

func _side_cells(pipe: Pipe) -> Array[Vector2i]:
	var sides: Array[Vector2i] = []
	for offset in [-1, 1]:
		var side := Vector2i(pipe.cell.x + offset, pipe.landing_row)
		if not _is_solid(side):
			sides.append(side)
	return sides

## Returns the last empty row above the ground under the pipe, or -1 when there is no room to drip.
func _find_landing_row(pipe_cell: Vector2i) -> int:
	if _is_solid(Vector2i(pipe_cell.x, pipe_cell.y + 1)):
		return -1
	for row in range(pipe_cell.y + 1, pipe_cell.y + 1 + MAX_FALL_CELLS):
		if _is_solid(Vector2i(pipe_cell.x, row + 1)):
			return row
	return -1

## A cell blocks the goop if it holds a tile painted in the goop layer, a collision tile in any sibling
## tile layer (including one-way platforms), or a static body.
func _is_solid(cell: Vector2i) -> bool:
	if _layer.get_cell_source_id(cell) != -1 and not _owned_cells.has(cell):
		return true
	var world_position := _layer.to_global(_layer.map_to_local(cell))
	for sibling in _layer.get_parent().get_children():
		var other := sibling as TileMapLayer
		if other != null and other != _layer and _has_tile_collision(other, world_position):
			return true
	return _hits_static_body(world_position)

func _has_tile_collision(other: TileMapLayer, world_position: Vector2) -> bool:
	var data := other.get_cell_tile_data(other.local_to_map(other.to_local(world_position)))
	if data == null:
		return false
	for physics_layer in other.tile_set.get_physics_layers_count():
		if data.get_collision_polygons_count(physics_layer) > 0:
			return true
	return false

func _hits_static_body(world_position: Vector2) -> bool:
	var shape := RectangleShape2D.new()
	shape.size = Vector2(_layer.tile_set.tile_size) - Vector2(2.0, 2.0)
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, world_position)
	query.collision_mask = 0xFFFFFFFF
	for hit in get_world_2d().direct_space_state.intersect_shape(query, 8):
		var collider: Object = hit.collider
		if collider is StaticBody2D and not is_ancestor_of(collider as Node):
			return true
	return false

## Pixels between the top of the cell below and the top of its collision (0 for full-height ground).
func _support_gap(cell: Vector2i) -> int:
	var below := Vector2i(cell.x, cell.y + 1)
	var below_top := _layer.to_global(_layer.map_to_local(below)).y - _layer.tile_set.tile_size.y * 0.5
	var world_position := _layer.to_global(_layer.map_to_local(below))
	if _hits_static_body(world_position):
		return 0
	var surface := INF
	var layers: Array[TileMapLayer] = [_layer]
	for sibling in _layer.get_parent().get_children():
		if sibling is TileMapLayer and sibling != _layer:
			layers.append(sibling)
	for other in layers:
		if other == _layer and _owned_cells.has(below):
			continue
		var other_cell := other.local_to_map(other.to_local(world_position))
		var data := other.get_cell_tile_data(other_cell)
		if data == null:
			continue
		var cell_center_y := other.to_global(other.map_to_local(other_cell)).y
		var flags := other.get_cell_alternative_tile(other_cell)
		var transpose := bool(flags & TileSetAtlasSource.TRANSFORM_TRANSPOSE) != data.transpose
		var flip_v := bool(flags & TileSetAtlasSource.TRANSFORM_FLIP_V) != data.flip_v
		for physics_layer in other.tile_set.get_physics_layers_count():
			for polygon in data.get_collision_polygons_count(physics_layer):
				for point in data.get_collision_polygon_points(physics_layer, polygon):
					var y := point.x if transpose else point.y
					surface = minf(surface, cell_center_y + (-y if flip_v else y))
	if surface == INF:
		return 0
	return clampi(roundi(surface - below_top), 0, int(_layer.tile_set.tile_size.y) - 1)

## Returns the alternative of a goop tile that is drawn gap pixels lower, creating it on first use.
func _lowered_alternative(atlas_coords: Vector2i, gap: int) -> int:
	if gap <= 0:
		return 0
	var atlas := _layer.tile_set.get_source(GOOP_SOURCE) as TileSetAtlasSource
	var alternative := ALTERNATIVE_BASE + gap
	if not atlas.has_alternative_tile(atlas_coords, alternative):
		atlas.create_alternative_tile(atlas_coords, alternative)
		atlas.get_tile_data(atlas_coords, alternative).texture_origin = Vector2i(0, -gap)
	return alternative

func _set_goop(cell: Vector2i, atlas_coords: Vector2i) -> void:
	var gap := 0
	if atlas_coords in [SPLASH_IMPACT, SPLASH_SETTLE, POOL]:
		gap = _support_gap(cell)
	_layer.set_cell(cell, GOOP_SOURCE, atlas_coords, _lowered_alternative(atlas_coords, gap))
	_owned_cells[cell] = true
	var area := _damage_areas.get(cell) as Area2D
	if area == null:
		area = Area2D.new()
		area.name = "Damage_%d_%d" % [cell.x, cell.y]
		area.collision_layer = 0
		area.collision_mask = PLAYER_COLLISION_MASK
		area.monitorable = false
		area.position = _layer.map_to_local(cell)
		add_child(area)
		_damage_areas[cell] = area
	else:
		for child in area.get_children():
			child.queue_free()
	var hitbox := _hitbox_for(atlas_coords)
	hitbox.position.y += gap
	area.add_child(_make_shape(hitbox))

func _erase_goop(cell: Vector2i) -> void:
	if _owned_cells.erase(cell):
		_layer.erase_cell(cell)
	_remove_damage_area(cell)

func _remove_damage_area(cell: Vector2i) -> void:
	var area := _damage_areas.get(cell) as Area2D
	if area != null:
		_damage_areas.erase(cell)
		area.queue_free()

## Hitbox in tile-local pixels (origin at the tile center), matching the visible goop in each tile.
func _hitbox_for(atlas_coords: Vector2i) -> Rect2:
	match atlas_coords:
		DROP_FORMING, DROP_FALLING:
			return Rect2(-2.0, -3.0, 4.0, 6.0)
		POOL:
			return Rect2(-4.0, 1.0, 8.0, 3.0)
		_:
			return Rect2(-3.0, 0.0, 7.0, 4.0)

func _make_shape(rect: Rect2) -> CollisionShape2D:
	var collision := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	collision.shape = shape
	collision.position = rect.get_center()
	return collision

func _hurt_overlapping_players() -> void:
	var game: Game = null
	for area: Area2D in _damage_areas.values():
		for body in area.get_overlapping_bodies():
			var player := body as PlayerCharacter
			if player == null or player.replaying:
				continue
			if game == null:
				game = get_tree().get_first_node_in_group("game") as Game
				if game == null:
					push_error("Goop pipes need a Game node to damage the player.")
					return
			game.take_player_hit(player, area)
