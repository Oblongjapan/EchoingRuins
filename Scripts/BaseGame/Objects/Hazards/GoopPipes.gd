extends Node2D
## Animated goop pipes, added as a child of a hazards TileMapLayer by LightningTrap.gd and drawn on
## that layer's tiles. Each pipe-end tile (Pipe Goop atlas 0,1) drips forever: a drop forms under
## the pipe, falls to the last cell above the ground, splashes and leaves a 3-tile pool. Drops and
## pools hurt the player. A stasis projectile hitting the pipe end stops the dripping for
## freeze_duration seconds and the pool dries up from the edges toward the center.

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
const MAX_FALL_CELLS := 64

enum Phase { FORMING, FALLING, SPLASH_IMPACT, SPLASH_SETTLE, SPREADING, IDLE, FROZEN }

## Path to the terrain layer, relative to the hazards layer.
@export var terrain_path: NodePath = ^"../Terrain"
@export_range(0.1, 60.0, 0.1) var freeze_duration := 3.0
@export_range(0.05, 5.0, 0.05) var form_time := 0.5
@export_range(0.01, 1.0, 0.01) var fall_step_time := 0.07
@export_range(0.01, 1.0, 0.01) var splash_time := 0.12
@export_range(0.01, 2.0, 0.01) var spread_time := 0.2
@export_range(0.0, 10.0, 0.05) var drip_interval := 0.8
@export_range(0.01, 2.0, 0.01) var dry_step_time := 0.4

var _layer: TileMapLayer
var _terrain: TileMapLayer
var _pipes: Array[Pipe] = []
var _damage_areas: Dictionary = {}

class Pipe:
	var cell: Vector2i
	var landing_row := 0
	var drop_row := 0
	var phase := Phase.IDLE
	var timer := 0.0
	var spread := false
	var freeze_remaining := 0.0
	var dry_stage := 0

class StasisTarget extends Area2D:
	signal stasis_hit

	func take_hit(_attacker: Node) -> void:
		stasis_hit.emit()

func _ready() -> void:
	_layer = get_parent() as TileMapLayer
	if _layer == null or _layer.tile_set == null:
		push_error("%s must be a child of a TileMapLayer with the goop TileSet." % name)
		return
	_terrain = _layer.get_node_or_null(terrain_path) as TileMapLayer
	if _terrain == null:
		push_error("%s needs a Terrain layer to find the ground." % name)
		return
	for cell in _layer.get_used_cells():
		if _layer.get_cell_source_id(cell) == GOOP_SOURCE and _layer.get_cell_atlas_coords(cell) == PIPE_END:
			_add_pipe(cell)

func _physics_process(delta: float) -> void:
	if _terrain == null:
		return
	for pipe in _pipes:
		_advance(pipe, delta)
	_hurt_overlapping_players()

func _add_pipe(cell: Vector2i) -> void:
	var pipe := Pipe.new()
	pipe.cell = cell
	_pipes.append(pipe)

	var target := StasisTarget.new()
	target.name = "Stasis_%d_%d" % [cell.x, cell.y]
	target.collision_layer = STASIS_TARGET_LAYER
	target.collision_mask = 0
	target.monitoring = false
	target.add_to_group(STASIS_TARGET_GROUP)
	target.position = _layer.map_to_local(cell)
	target.add_child(_make_shape(Rect2(-3.0, -4.0, 6.0, 8.0)))
	target.stasis_hit.connect(_freeze.bind(pipe))
	add_child(target)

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
		var falling := pipe.phase == Phase.FORMING or pipe.phase == Phase.FALLING
		if falling and pipe.drop_row != pipe.landing_row:
			_erase_goop(Vector2i(pipe.cell.x, pipe.drop_row))
		pipe.phase = Phase.FROZEN
		pipe.dry_stage = 0
		pipe.timer = 0.0
	# Hitting a frozen pipe again restarts the freeze.
	pipe.freeze_remaining = freeze_duration

func _advance_frozen(pipe: Pipe, delta: float) -> void:
	pipe.freeze_remaining -= delta
	if pipe.freeze_remaining <= 0.0:
		_dry_remaining_pool(pipe)
		pipe.spread = false
		pipe.phase = Phase.IDLE
		pipe.timer = 0.0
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

func _is_solid(cell: Vector2i) -> bool:
	var terrain_cell := _terrain.local_to_map(_terrain.to_local(_layer.to_global(_layer.map_to_local(cell))))
	var data := _terrain.get_cell_tile_data(terrain_cell)
	if data == null or _terrain.tile_set.get_physics_layers_count() == 0:
		return false
	return data.get_collision_polygons_count(0) > 0

func _set_goop(cell: Vector2i, atlas_coords: Vector2i) -> void:
	_layer.set_cell(cell, GOOP_SOURCE, atlas_coords)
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
	area.add_child(_make_shape(_hitbox_for(atlas_coords)))

func _erase_goop(cell: Vector2i) -> void:
	if _layer.get_cell_source_id(cell) == GOOP_SOURCE:
		_layer.erase_cell(cell)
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
