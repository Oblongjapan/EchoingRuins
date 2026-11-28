@tool
class_name EnemySpawner
extends Node2D
## Invisible spawn point for Enemies. Place it inside a Room scene. While the player is in the same Room
## and the spawner is off screen (and the player is outside its Block Area), it spawns an Enemy every
## `spawn_delay` seconds until `max_enemies` are alive. A Force Area can make it spawn even while on screen.

enum SpawnDirection { TOWARD_PLAYER, LEFT, RIGHT }

# Extra space around the camera view so a spawning enemy's sprite is never partly visible.
const OFFSCREEN_MARGIN := 24.0
const BLOCK_AREA_COLOR := Color(1.0, 0.3, 0.3)
const FORCE_AREA_COLOR := Color(0.3, 1.0, 0.4)
# Enemies spawn at least this many pixels apart (about the width of one), trying this many offsets on each side.
const SPAWN_SPACING := 2.0
const SPAWN_OFFSET_STEPS := 6
const SPAWN_WALL_MARGIN := 4.0
const TERRAIN_COLLISION_MASK := 2  # layer 2 (bit value 2)

@export var enemy_scene: PackedScene
## The most enemies that can be alive at once in this spawner's Room, shared by all of its spawners.
## If spawners in a Room disagree, the highest value is used.
@export_range(1, 20, 1) var max_enemies := 3
## Seconds to wait before spawning an enemy. Restarts when the spawner is at its maximum or the player
## leaves the Room. If the player is in this spawner's Block Area, another spawner in the Room spawns instead.
@export_range(0.1, 60.0, 0.1) var spawn_delay := 3.0
@export var spawn_direction := SpawnDirection.TOWARD_PLAYER

@export_group("Block Area")
## Width and height in pixels of the area where the player stops this spawner from spawning. Zero turns it off.
@export var block_area_size := Vector2(256.0, 256.0):
	set(value):
		block_area_size = value.max(Vector2.ZERO)
		queue_redraw()
## Center of the Block Area, relative to the spawner.
@export var block_area_offset := Vector2.ZERO:
	set(value):
		block_area_offset = value
		queue_redraw()

@export_group("Force Area")
## While the player is inside the Force Area, enemies spawn at this spawner even if it is on screen
## or the player is in its Block Area.
@export var use_force_area := false:
	set(value):
		use_force_area = value
		queue_redraw()
## Width and height in pixels of the Force Area.
@export var force_area_size := Vector2(128.0, 128.0):
	set(value):
		force_area_size = value.max(Vector2.ZERO)
		queue_redraw()
## Center of the Force Area, relative to the spawner.
@export var force_area_offset := Vector2.ZERO:
	set(value):
		force_area_offset = value
		queue_redraw()

@export_group("Link Spawn")
## When set, this spawner only spawns when a Switch with this link ID becomes active (after being inactive),
## or when an AmbushTrigger with this link ID sends a wave, using the settings below. It no longer spawns
## on its own or at the request of other spawners.
@export var spawn_link_id: StringName = &""
## How many enemies one activation produces. The first appears right away and the rest follow after the
## delays below. Link spawns ignore the Room's enemy limit.
@export_range(1, 3, 1) var forced_spawn_count := 1
## Seconds between the 1st and 2nd enemy (when the count is 2 or more).
@export_range(0.0, 30.0, 0.05, "or_greater") var forced_spawn_delay_1 := 0.5
## Seconds between the 2nd and 3rd enemy (when the count is 3).
@export_range(0.0, 30.0, 0.05, "or_greater") var forced_spawn_delay_2 := 0.5
@export_group("")

# Untyped so enemies freed elsewhere can still be iterated and checked with is_instance_valid().
var _enemies := []
var _delay_remaining := 0.0
var _room: Node2D
# Enemies of a link spawn that have not appeared yet, and the seconds until the next one.
var _burst_remaining := 0
var _burst_timer := 0.0
var _queued_waves := 0
var _active_switches := 0

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	add_to_group("enemy_spawner")
	if spawn_link_id != &"":
		add_to_group(Door.LINK_GROUP_PREFIX + spawn_link_id)
	_room = RoomUtil.get_room(self)
	_delay_remaining = spawn_delay

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var player := RoomUtil.get_active_player(get_tree())
	if player != null:
		_cull_stray_enemies(player)
	_update_burst(delta, player)
	if _is_link_spawner() or _is_room_full() or player == null or not _is_in_player_room(player):
		_delay_remaining = spawn_delay
		return
	# The delay keeps running while the player is in this spawner's Block Area (or can see it).
	_delay_remaining = maxf(0.0, _delay_remaining - delta)
	if _delay_remaining > 0.0:
		return
	var spawner := _find_forced_spawner(player)
	if spawner == null:
		spawner = self if _can_spawn_at(player) else _find_other_spawner(player)
	if spawner != null:
		spawner._spawn_enemy(player)
		spawner._delay_remaining = spawn_delay
		_delay_remaining = spawn_delay

## Called by Switches with this spawner's spawn_link_id. Only an activation from fully inactive spawns.
func set_switch_pressed(pressed: bool) -> void:
	var was_active := _active_switches > 0
	_active_switches = maxi(_active_switches + (1 if pressed else -1), 0)
	if was_active or _active_switches == 0:
		return
	spawn_wave()

## Spawns one wave: forced_spawn_count enemies, spaced by the Link Spawn delays. A wave requested while
## another is still spawning starts right after it. Used by Switches and AmbushTriggers.
func spawn_wave() -> void:
	if enemy_scene == null:
		return
	if _burst_remaining > 0:
		_queued_waves += 1
		return
	var player := RoomUtil.get_active_player(get_tree())
	if player == null or not _is_in_player_room(player):
		return
	_start_wave(player)

## True while a wave is still spawning or queued.
func is_spawning() -> bool:
	return _burst_remaining > 0 or _queued_waves > 0

func _start_wave(player: PlayerCharacter) -> void:
	_spawn_enemy(player, true)
	_burst_remaining = forced_spawn_count - 1
	_burst_timer = forced_spawn_delay_1

func _is_link_spawner() -> bool:
	return spawn_link_id != &""

# Spawns the rest of a link spawn, then any waves queued behind it. All of it is dropped if the player
# leaves the Room.
func _update_burst(delta: float, player: PlayerCharacter) -> void:
	if _burst_remaining <= 0:
		return
	if player == null or not _is_in_player_room(player):
		_burst_remaining = 0
		_queued_waves = 0
		return
	_burst_timer -= delta
	if _burst_timer > 0.0:
		return
	_spawn_enemy(player, true)
	_burst_remaining -= 1
	# The second gap is the one between the 2nd and 3rd enemy.
	_burst_timer = forced_spawn_delay_2
	if _burst_remaining == 0 and _queued_waves > 0:
		_queued_waves -= 1
		_start_wave(player)

## Removes every enemy this spawner made (no loot) and cancels enemies it still had queued.
func clear_enemies() -> void:
	for enemy in _enemies:
		if is_instance_valid(enemy) and not enemy.is_queued_for_deletion():
			enemy.cull()
	_enemies = []
	_burst_remaining = 0
	_queued_waves = 0
	_delay_remaining = spawn_delay

## Enemies from this spawner that are still alive.
func get_enemy_count() -> int:
	var alive := []
	for enemy in _enemies:
		if is_instance_valid(enemy) and not enemy.is_queued_for_deletion() and enemy.is_alive():
			alive.append(enemy)
	_enemies = alive
	return _enemies.size()

# Enemies that fell out of the Room, or are left behind when the player leaves it, must not keep using up
# the Room's enemy limit. They are removed (without loot) once the player can't see it happen.
func _cull_stray_enemies(player: PlayerCharacter) -> void:
	var player_here := _is_in_player_room(player)
	var room_bounds := RoomUtil.get_room_bounds(_room).grow(OFFSCREEN_MARGIN) if _room != null else Rect2()
	var view := _get_visible_rect()
	for enemy in _enemies:
		if not is_instance_valid(enemy) or enemy.is_queued_for_deletion():
			continue
		var enemy_position := (enemy as Node2D).global_position
		var left_room := false
		if _room != null and room_bounds.has_area():
			if room_bounds.has_point(enemy_position):
				# Spawners may sit outside the Room's tiles, so only an enemy that was inside can leave.
				enemy.set_meta(&"_was_in_room", true)
			else:
				left_room = enemy.has_meta(&"_was_in_room") or enemy_position.y > room_bounds.end.y
		if (left_room or not player_here) and not view.has_point(enemy_position):
			enemy.cull()
	get_enemy_count()

# The enemy limit is shared by every spawner in the Room. If their maximums differ, the highest wins.
func _is_room_full() -> bool:
	var room_max := 0
	var room_count := 0
	for node in get_tree().get_nodes_in_group("enemy_spawner"):
		var spawner := node as EnemySpawner
		if spawner == null or spawner._room != _room:
			continue
		room_max = maxi(room_max, spawner.max_enemies)
		room_count += spawner.get_enemy_count()
	return room_count >= room_max

func _is_in_player_room(player: PlayerCharacter) -> bool:
	return _room == null or RoomUtil.get_room_bounds(_room).has_point(player.get_center())

func _can_spawn_at(player: PlayerCharacter) -> bool:
	if enemy_scene == null or _is_link_spawner():
		return false
	if _is_player_forcing(player):
		return true
	if _is_player_blocking(player):
		return false
	return not _get_visible_rect().has_point(global_position)

func _is_player_blocking(player: PlayerCharacter) -> bool:
	return _area_has_point(block_area_size, block_area_offset, player.get_center())

func _is_player_forcing(player: PlayerCharacter) -> bool:
	return use_force_area and not _is_link_spawner() and _area_has_point(force_area_size, force_area_offset, player.get_center())

func _area_has_point(size: Vector2, offset: Vector2, point: Vector2) -> bool:
	return size.x > 0.0 and size.y > 0.0 and Rect2(offset - size * 0.5, size).has_point(to_local(point))

# A spawner whose Force Area holds the player takes the spawn, wherever the spawn started.
func _find_forced_spawner(player: PlayerCharacter) -> EnemySpawner:
	for node in get_tree().get_nodes_in_group("enemy_spawner"):
		var other := node as EnemySpawner
		if other != null and other._room == _room and other.enemy_scene != null and other._is_player_forcing(player):
			return other
	return null

# When this spawner can't spawn right now, another spawner in the same Room (the one farthest from
# the player) takes the spawn instead.
func _find_other_spawner(player: PlayerCharacter) -> EnemySpawner:
	var best: EnemySpawner
	var best_distance := -1.0
	for node in get_tree().get_nodes_in_group("enemy_spawner"):
		var other := node as EnemySpawner
		if other == null or other == self or other._room != _room or not other._can_spawn_at(player):
			continue
		var distance := other.global_position.distance_to(player.get_center())
		if distance > best_distance:
			best = other
			best_distance = distance
	return best

# The area the camera currently shows, in world coordinates.
func _get_visible_rect() -> Rect2:
	var viewport := get_viewport()
	var view := viewport.get_canvas_transform().affine_inverse() * viewport.get_visible_rect()
	return view.grow(OFFSCREEN_MARGIN)

## Enemies that spawn at the same point would overlap and block each other, so each one appears at the closest
## horizontal offset (0, then alternating right and left) that no other enemy is standing near and no wall is in the way.
func _get_free_spawn_offset() -> float:
	var enemies := get_tree().get_nodes_in_group("enemy")
	var space := get_world_2d().direct_space_state
	for step in SPAWN_OFFSET_STEPS + 1:
		var side_count := ceili(step / 2.0)
		var offset := 0.0 if step == 0 else side_count * SPAWN_SPACING * (1.0 if step % 2 == 1 else -1.0)
		if _is_spawn_offset_blocked(enemies, space, offset):
			continue
		return offset
	return 0.0

func _is_spawn_offset_blocked(enemies: Array[Node], space: PhysicsDirectSpaceState2D, offset: float) -> bool:
	var point := global_position + Vector2(offset, 0.0)
	for node in enemies:
		var other := node as Node2D
		if other != null and absf(other.global_position.x - point.x) < SPAWN_SPACING and absf(other.global_position.y - point.y) < SPAWN_SPACING:
			return true
	if offset == 0.0:
		return false
	var wall_check := PhysicsRayQueryParameters2D.create(global_position, point + Vector2(signf(offset) * SPAWN_WALL_MARGIN, 0.0), TERRAIN_COLLISION_MASK)
	return not space.intersect_ray(wall_check).is_empty()

func _spawn_enemy(player: PlayerCharacter, from_link := false) -> void:
	var enemy := enemy_scene.instantiate() as CharacterBody2D
	if enemy == null or not enemy.has_method("is_alive"):
		push_error("%s: enemy_scene must be an Enemy scene." % name)
		if enemy != null:
			enemy.queue_free()
		enemy_scene = null
		return
	# Matches Enemy.Direction: -1 is left, 1 is right.
	var direction := 1
	match spawn_direction:
		SpawnDirection.LEFT:
			direction = -1
		SpawnDirection.TOWARD_PLAYER:
			direction = -1 if player.get_center().x < global_position.x else 1
	enemy.set("initial_direction", direction)
	if from_link:
		enemy.set("start_chasing", true)
		enemy.set("can_shoot", false)
	var spawn_offset := _get_free_spawn_offset()
	get_parent().add_child(enemy)
	enemy.global_position = global_position + Vector2(spawn_offset, 0.0)
	enemy.reset_physics_interpolation()
	_enemies.append(enemy)

# Editor-only marker so Level Designers can find the spawner; nothing is drawn in game.
func _draw() -> void:
	if not Engine.is_editor_hint():
		return
	var color := Color(1.0, 0.3, 0.3, 0.9)
	draw_circle(Vector2.ZERO, 4.0, color)
	_draw_area(block_area_size, block_area_offset, BLOCK_AREA_COLOR)
	if use_force_area:
		_draw_area(force_area_size, force_area_offset, FORCE_AREA_COLOR)

func _draw_area(size: Vector2, offset: Vector2, area_color: Color) -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var rect := Rect2(offset - size * 0.5, size)
	draw_rect(rect, Color(area_color, 0.08))
	draw_rect(rect, Color(area_color, 0.6), false, 1.0)
