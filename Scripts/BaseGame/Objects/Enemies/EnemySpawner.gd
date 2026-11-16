@tool
class_name EnemySpawner
extends Node2D
## Invisible spawn point for Enemies. Place it inside a Room scene. While the player is in the same Room
## and the spawner is off screen (and far enough from the player), it spawns an Enemy every `spawn_delay`
## seconds until `max_enemies` are alive.

enum SpawnDirection { TOWARD_PLAYER, LEFT, RIGHT }

const TILE_SIZE := 16.0
# Extra space around the camera view so a spawning enemy's sprite is never partly visible.
const OFFSCREEN_MARGIN := 24.0

@export var enemy_scene: PackedScene
## The most enemies that can be alive at once in this spawner's Room, shared by all of its spawners.
## If spawners in a Room disagree, the highest value is used.
@export_range(1, 20, 1) var max_enemies := 3
## Seconds to wait before spawning an enemy. Restarts when the spawner is at its maximum or the player
## leaves the Room. If the player is too close to this spawner, another spawner in the Room spawns instead.
@export_range(0.1, 60.0, 0.1) var spawn_delay := 3.0
## The player must be at least this many tiles from the spawner for enemies to spawn.
@export_range(0.0, 100.0, 0.5) var min_player_distance_tiles := 8.0:
	set(value):
		min_player_distance_tiles = value
		queue_redraw()
@export var spawn_direction := SpawnDirection.TOWARD_PLAYER

# Untyped so enemies freed elsewhere can still be iterated and checked with is_instance_valid().
var _enemies := []
var _delay_remaining := 0.0
var _room: Node2D

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	add_to_group("enemy_spawner")
	_room = RoomUtil.get_room(self)
	_delay_remaining = spawn_delay

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var player := RoomUtil.get_active_player(get_tree())
	if _is_room_full() or player == null or not _is_in_player_room(player):
		_delay_remaining = spawn_delay
		return
	# The delay keeps running while the player is too close to this spawner (or can see it).
	_delay_remaining = maxf(0.0, _delay_remaining - delta)
	if _delay_remaining > 0.0:
		return
	var spawner := self if _can_spawn_at(player) else _find_other_spawner(player)
	if spawner != null:
		spawner._spawn_enemy(player)
		_delay_remaining = spawn_delay

## Enemies from this spawner that are still alive.
func get_enemy_count() -> int:
	var alive := []
	for enemy in _enemies:
		if is_instance_valid(enemy) and enemy.is_alive():
			alive.append(enemy)
	_enemies = alive
	return _enemies.size()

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
	if enemy_scene == null:
		return false
	if global_position.distance_to(player.get_center()) < min_player_distance_tiles * TILE_SIZE:
		return false
	return not _get_visible_rect().has_point(global_position)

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

func _spawn_enemy(player: PlayerCharacter) -> void:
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
	get_parent().add_child(enemy)
	enemy.global_position = global_position
	enemy.reset_physics_interpolation()
	_enemies.append(enemy)

# Editor-only marker so Level Designers can find the spawner; nothing is drawn in game.
func _draw() -> void:
	if not Engine.is_editor_hint():
		return
	var color := Color(1.0, 0.3, 0.3, 0.9)
	draw_circle(Vector2.ZERO, 4.0, color)
	draw_arc(Vector2.ZERO, min_player_distance_tiles * TILE_SIZE, 0.0, TAU, 64, Color(color, 0.35), 1.0)
