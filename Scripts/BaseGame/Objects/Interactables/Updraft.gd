@tool
class_name Updraft
extends Node2D
## An air current. The origin is the center of the vent tile; the air blows from the vent's front edge (up, for an
## unrotated vent) for up to length_tiles, but is cut short by any collision (terrain, doors, barriers) in the way.
## Rotate the node to change where it blows:
## - 0 degrees: players inside fall twice as slowly, jump 1.5x as high, and a Guardian holding their shield
##   overhead floats upward.
## - 180 degrees: the inverse. Players fall faster and jump lower, and a Guardian's Kite makes it fall even faster.
##   A Guardian in Kite Block Stance blocks the columns of current beneath their overhead shield, and so does
##   a Shield Toss flying through it: anything directly beneath such a shield is not affected by the current.
## - 90 / -90 / 270 degrees: a sideways wind. Walking with it is 1.5x faster, against it half as fast, and
##   it pushes players along (see PlayerCharacter.apply_updraft()).
##
## With no link_id the current is always on. Otherwise switches with the same link_id turn it on or off.

const GROUP := &"updraft"
const TILE_SIZE := 16
## Within this many tiles of the far end of a sideways current the pushback is weak enough to walk against.
const WEAK_PUSH_TILES := 3
## How fast (pixels per second) a Shield Toss drifts while inside an upward or downward current.
const SHIELD_DRIFT_SPEED := 20.0
## A column a flying Shield Toss has passed stays blocked this many seconds, so jumping in behind the shield is forgiving.
const SHIELD_SHADE_LINGER := 0.4
const EDGE_INSET := 2.0  # the current is a little narrower than its tiles so it doesn't snag on side walls
const GROWTH_SPEED := 320.0  # how fast the current extends, in pixels per second
const PLAYER_COLLISION_MASK := 1
const BLOCKING_COLLISION_MASK := 3
const STREAK_SPEED := 56.0
const STREAK_LENGTH := 7.0
const STREAK_SPACING := 19.0
const VENT_COLOR := Color(0.32, 0.38, 0.45)
const SLAT_COLOR := Color(0.16, 0.2, 0.25)
const AIR_COLOR := Color(0.75, 0.92, 1.0, 0.16)
const STREAK_COLOR := Color(0.92, 0.98, 1.0, 0.6)
const PREVIEW_OUTLINE_COLOR := Color(0.75, 0.92, 1.0, 0.5)

## What an active linked Switch does to this updraft.
enum SwitchMode {
	ON_WHILE_ACTIVE,  # off until a linked switch is active
	OFF_WHILE_ACTIVE,  # on until a linked switch is active
}

## How many tiles tall the current is when nothing blocks it.
@export_range(1, 32) var length_tiles: int = 6:
	set(value):
		length_tiles = value
		queue_redraw()
## How many tiles wide the vent and the current are.
@export_range(1, 8) var width_tiles: int = 1:
	set(value):
		width_tiles = value
		queue_redraw()
## Doubles the current's effect: players fall (or rise, in a downward current) twice as strongly, jump higher,
## float up twice as fast, and walk faster with a sideways current. A sideways current pushes players backward
## even while they walk against it.
@export var high_power := false:
	set(value):
		high_power = value
		queue_redraw()
## A purely visual current for effects such as a boss's air current: only the gust is drawn (no vent), it passes
## through everything, and it doesn't act on players or shields. Its length is gust_length.
@export var gust_only := false:
	set(value):
		gust_only = value
		queue_redraw()
## The length in pixels of a gust_only current.
@export var gust_length := 96.0
@export_group("Switch Link")
## Switches with the same link ID turn this updraft on or off. Leave empty for an updraft that is always on.
@export var link_id: StringName = &""
@export var switch_mode := SwitchMode.ON_WHILE_ACTIVE
@export_group("")

var _length := 0.0  # pixels of current out, measured from the top of the vent
# Parts of a downward current held back by shields: Vector3(across_min, across_max, along_start), in the
# current's own coordinates (see _current_coordinates()). The air is blocked from along_start onward.
var _shades: Array[Vector3] = []
# Columns a Shield Toss recently covered: column index -> Vector2(along_start, seconds left).
var _lingering := {}
var _switches_pressed := 0
var _checkpoint_completed := false
var _anim_time := 0.0
var _was_drawing := false
var _cast_shape := RectangleShape2D.new()
var _cast := PhysicsShapeQueryParameters2D.new()
var _overlap_shape := RectangleShape2D.new()
var _overlap := PhysicsShapeQueryParameters2D.new()

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	if gust_only:
		return
	add_to_group(GROUP)
	# Runs before the players so they see this frame's current.
	process_priority = -100
	_cast.shape = _cast_shape
	_cast.collision_mask = BLOCKING_COLLISION_MASK
	_overlap.shape = _overlap_shape
	_overlap.collision_mask = PLAYER_COLLISION_MASK
	if link_id != &"":
		add_to_group(Door.LINK_GROUP_PREFIX + link_id)

## Called by switches that share this updraft's link ID; the switch is active while any linked switch is pressed.
func set_switch_pressed(pressed: bool) -> void:
	_switches_pressed = maxi(_switches_pressed + (1 if pressed else -1), 0)

## Called by a Checkpoint with the same link ID once it is reached: the updraft then behaves as if a switch stays pressed.
func set_checkpoint_completed() -> void:
	if _checkpoint_completed:
		return
	_checkpoint_completed = true
	set_switch_pressed(true)

func is_on() -> bool:
	if link_id == &"":
		return true
	return (_switches_pressed > 0) == (switch_mode == SwitchMode.ON_WHILE_ACTIVE)

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if gust_only:
		_length = move_toward(_length, gust_length, GROWTH_SPEED * delta)
		_anim_time += delta
		queue_redraw()
		return
	var target := 0.0
	if is_on():
		target = _open_length(get_world_2d().direct_space_state)
	_length = minf(_length, target)
	_length = move_toward(_length, target, GROWTH_SPEED * delta)
	_shades = _find_shades(delta)
	if _length >= 1.0:
		_lift_players(get_world_2d().direct_space_state)
	var drawing := _length > 0.0
	if drawing:
		_anim_time += delta
	if drawing or _was_drawing:
		queue_redraw()
	_was_drawing = drawing

func _width() -> float:
	return float(width_tiles * TILE_SIZE)

## The way the current blows, snapped to up, down, left or right.
func get_direction() -> Vector2:
	var direction := Vector2.UP.rotated(global_rotation)
	if absf(direction.x) > absf(direction.y):
		return Vector2(signf(direction.x), 0.0)
	return Vector2(0.0, signf(direction.y))

func _top_of_vent() -> Vector2:
	return global_position + get_direction() * (TILE_SIZE / 2.0)

# Where a point sits in the current, as pixels along it from the vent and pixels across it from the middle.
func _current_coordinates(point: Vector2) -> Vector2:
	var offset := point - _top_of_vent()
	var direction := get_direction()
	return Vector2(offset.dot(direction), offset.dot(Vector2(-direction.y, direction.x)))

## How far a Shield Toss at `point` is carried per second: up or down inside an upward or downward current
## that is on. Sideways currents don't affect shields.
func get_shield_drift(point: Vector2) -> Vector2:
	var direction := get_direction()
	if direction.x != 0.0 or _length < 1.0:
		return Vector2.ZERO
	var coordinates := _current_coordinates(point)
	if coordinates.x < 0.0 or coordinates.x > _length or absf(coordinates.y) > (_width() - EDGE_INSET) / 2.0:
		return Vector2.ZERO
	return direction * SHIELD_DRIFT_SPEED * (PlayerCharacter.HIGH_POWER_FACTOR if high_power else 1.0)

# How far (in pixels) the current can blow before something blocks it.
func _open_length(space: PhysicsDirectSpaceState2D) -> float:
	var max_length := float(length_tiles * TILE_SIZE)
	var direction := get_direction()
	_cast_shape.size = Vector2(_width() - EDGE_INSET, 0.5)
	_cast.exclude = _character_exclusions()
	_cast.transform = Transform2D(global_rotation, _top_of_vent() - direction * (_cast_shape.size.y / 2.0))
	_cast.motion = direction * max_length
	var fractions := space.cast_motion(_cast)
	if fractions.is_empty():
		return max_length
	return fractions[0] * max_length

# Characters (and the shields they hold) ride the current instead of blocking it. Shields held back a downward
# current only in the columns beneath them (see _find_shades()), not along its whole width.
func _character_exclusions() -> Array[RID]:
	var rids: Array[RID] = []
	for group in [&"player", &"enemy", &"shield_toss"]:
		for node in get_tree().get_nodes_in_group(group):
			if node is CollisionObject2D:
				rids.append(node.get_rid())
			for child in node.find_children("*", "CollisionObject2D", true, false):
				rids.append((child as CollisionObject2D).get_rid())
	return rids

# The columns of a downward current that shields block: a Guardian's overhead Kite shield and any Shield Toss
# that is in the air or stuck in a wall. Everything beneath such a shield is shielded from the air.
func _find_shades(delta: float) -> Array[Vector3]:
	var found: Array[Vector3] = []
	if get_direction().y <= 0.0 or _length < 1.0:
		_lingering.clear()
		return found
	var blockers: Array[Node] = []
	for node in get_tree().get_nodes_in_group(&"player"):
		var blocker := (node as PlayerCharacter).get_downdraft_blocker()
		if blocker != null:
			blockers.append(blocker)
	for toss in get_tree().get_nodes_in_group(&"shield_toss"):
		if not toss.held_overhead:
			blockers.append(toss)
	var half_width := (_width() - EDGE_INSET) / 2.0
	var full_half_width := _width() / 2.0
	var covered := {}
	for body in blockers:
		for child in body.get_children():
			var shape_node := child as CollisionShape2D
			if shape_node == null or shape_node.disabled or shape_node.shape == null:
				continue
			var rect: Rect2 = shape_node.global_transform * shape_node.shape.get_rect()
			var low := Vector2(INF, INF)
			var high := Vector2(-INF, -INF)
			for corner in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
				var coordinates := _current_coordinates(corner)
				low = low.min(coordinates)
				high = high.max(coordinates)
			if high.x < 0.0 or low.x > _length or high.y < -half_width or low.y > half_width:
				continue
			# A shield blocks every whole tile-wide column it overlaps, even by a sliver.
			var first_column := clampi(floori((low.y + full_half_width) / TILE_SIZE), 0, width_tiles - 1)
			var last_column := clampi(ceili((high.y + full_half_width) / TILE_SIZE) - 1, 0, width_tiles - 1)
			var along := maxf(low.x, 0.0)
			found.append(Vector3(
				-full_half_width + first_column * TILE_SIZE,
				-full_half_width + (last_column + 1) * TILE_SIZE,
				along,
			))
			if body.is_in_group(&"shield_toss"):
				for column in range(first_column, last_column + 1):
					covered[column] = true
					_lingering[column] = Vector2(along, SHIELD_SHADE_LINGER)
	# Columns a Shield Toss has just left stay blocked for a moment.
	for column: int in _lingering.keys():
		if covered.has(column):
			continue
		var held: Vector2 = _lingering[column]
		held.y -= delta
		if held.y <= 0.0:
			_lingering.erase(column)
			continue
		_lingering[column] = held
		found.append(Vector3(
			-full_half_width + column * TILE_SIZE,
			-full_half_width + (column + 1) * TILE_SIZE,
			held.x,
		))
	return found

# Whether a point given in current coordinates sits beneath a shield.
func _is_shaded(coordinates: Vector2) -> bool:
	for shade in _shades:
		if coordinates.y >= shade.x and coordinates.y <= shade.y and coordinates.x >= shade.z:
			return true
	return false

# How far the current reaches at a position across it, once shields have cut it short.
func _length_at(across: float, full_length: float) -> float:
	var result := full_length
	for shade in _shades:
		if across >= shade.x and across <= shade.y:
			result = minf(result, shade.z)
	return result

func _lift_players(space: PhysicsDirectSpaceState2D) -> void:
	var direction := get_direction()
	# The vent tile counts as part of the current. Otherwise a character floating from one Updraft into
	# another that starts right where it ends passes through the vent with no current at all and sinks back.
	_overlap_shape.size = Vector2(_width() - EDGE_INSET, _length + TILE_SIZE)
	_overlap.transform = Transform2D(global_rotation, global_position + direction * (_length / 2.0))
	var strong_zone_end := _length - WEAK_PUSH_TILES * TILE_SIZE
	for hit in space.intersect_shape(_overlap, 32):
		var player := hit["collider"] as PlayerCharacter
		if player != null:
			var coordinates := _current_coordinates(player.get_center())
			if _is_shaded(coordinates):
				continue
			var strong_push := coordinates.x <= strong_zone_end
			player.apply_updraft(direction, strong_push, high_power)

func _draw() -> void:
	var width := _width()
	if not gust_only:
		draw_rect(Rect2(-width / 2.0, -TILE_SIZE / 2.0, width, TILE_SIZE), VENT_COLOR)
		for slat in range(1, width_tiles * 4):
			var x := -width / 2.0 + slat * TILE_SIZE / 4.0
			draw_line(Vector2(x, -TILE_SIZE / 2.0 + 3.0), Vector2(x, TILE_SIZE / 2.0 - 3.0), SLAT_COLOR)
	var length := float(length_tiles * TILE_SIZE) if Engine.is_editor_hint() else _length
	if length < 1.0:
		return
	var top := -TILE_SIZE / 2.0 - length
	var column := Rect2(-width / 2.0 + EDGE_INSET / 2.0, top, width - EDGE_INSET, length)
	if Engine.is_editor_hint():
		draw_rect(column, AIR_COLOR)
		draw_rect(column, PREVIEW_OUTLINE_COLOR, false)
		return
	# Shields cut the current short in the columns beneath them, so it is drawn in pieces.
	var cuts: Array[float] = [column.position.x, column.end.x]
	for shade in _shades:
		for edge in [shade.x, shade.y]:
			if edge > column.position.x and edge < column.end.x:
				cuts.append(edge)
	cuts.sort()
	for i in cuts.size() - 1:
		var piece_length := _length_at((cuts[i] + cuts[i + 1]) / 2.0, length)
		if piece_length >= 1.0 and cuts[i + 1] > cuts[i]:
			draw_rect(Rect2(cuts[i], -TILE_SIZE / 2.0 - piece_length, cuts[i + 1] - cuts[i], piece_length), AIR_COLOR)
	# Streaks drift up the column and fade out as they near the top.
	var streak_count := width_tiles * 3
	for i in streak_count:
		var x := column.position.x + (i + 0.5) * column.size.x / streak_count
		var streak_length := _length_at(x, length)
		if streak_length < 1.0:
			continue
		var streak_top := -TILE_SIZE / 2.0 - streak_length
		var travel := fposmod(_anim_time * STREAK_SPEED * (2.0 if high_power else 1.0) + i * STREAK_SPACING, streak_length + STREAK_LENGTH)
		var bottom := -TILE_SIZE / 2.0 - travel
		var from_y := clampf(bottom, streak_top, -TILE_SIZE / 2.0)
		var to_y := clampf(bottom - STREAK_LENGTH, streak_top, -TILE_SIZE / 2.0)
		var color := STREAK_COLOR
		color.a *= 1.0 - travel / (streak_length + STREAK_LENGTH)
		draw_line(Vector2(x, from_y), Vector2(x, to_y), color)
