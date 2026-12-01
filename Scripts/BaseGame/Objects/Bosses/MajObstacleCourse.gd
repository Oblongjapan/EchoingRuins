class_name MajObstacleCourse
extends Node2D
## MAJ's Obstacle Course for the final boss fight: three advancing walls and a Flame Carpet that slide along the
## floor of a BossPitRoom toward the player, pushing them into the Kill Pit behind them.
##
## The boss calls start() and then step() every physics frame. MAJ hovers at `maj_x` (the course sets it) and the
## walls trail her toward the player, `base_distance` pixels away each (taken from the authored layout):
## - FirstWall can be pushed against, or jumped on. MidWall and TopWall float higher, like stairs.
## - FlameCarpet is a trail of bubbling muck the FirstWall leaves behind it, from the tile under MAJ.
## - A Guardian blocking the FirstWall slows the course down, so MAJ gets closer to the walls.
## - MAJ herself drifts a bit faster than the base speed of the course (maj_speed_bonus), so she also slowly closes in
##   on her walls, up to max_catch_up_tiles.
## - When the player passes MAJ (or drops into the carpet) the walls close up under MAJ and open out again on
##   the player's new side, so the course always pushes toward the player.
##
## Everything the walls touch is moved by script, not physics: characters in the way are pushed, characters
## on top are carried, and so are the starting points of Time Shift recordings.

signal expanded

enum State { IDLE, EXPANDING, ADVANCING, CONVERGING }

const WALL_PATHS: Array[String] = [
	"SlidingPattern/FirstWall", "SlidingPattern/MidWall", "SlidingPattern/TopWall",
]
const CARPET_PATH := "SlidingPattern/FlameCarpet"
const BOSS_PATH := "BossSprite"
const TILE_SIZE := 16.0
## Physics layer 4: the player collides with it, enemies and projectiles don't.
const WALL_COLLISION_LAYER := 8
const COURSE_WALL_GROUP := "maj_obstacle_course_wall"
const PLAYER_FALLBACK_SIZE := Vector2(6.0, 10.0)
## How close a character's feet must be to the top of a wall (or shield) to count as standing on it.
const STAND_TOLERANCE := 2.0
const MIN_PUSH_OVERLAP := 1.0
const BLOCK_CONTACT_TOLERANCE := 2.5
## The player has passed MAJ once they stand this far beyond her.
const PASS_DISTANCE := 8.0
## The Bubbling Muck Carpet sheet: frames side by side, the last of which is the puddle fading out. The sheet is
## drawn for a course advancing toward the left, so the nearest frame to the FirstWall is on the sheet's left.
const MUCK_SHEET: Texture2D = preload("res://Assets/Tilemaps/Terrain/Background Objects/BUbbling Muck Caarpet.png")
const MUCK_FRAME_WIDTH := 32
const MUCK_BUBBLE := &"bubble"
const MUCK_FADE := &"fade"
## The obstacle sheet: the three walls side by side, each drawn at the bottom of its own 16 px column.
const WALL_SHEET: Texture2D = preload("res://Assets/Tilemaps/Terrain/Background Objects/MAJ obstacles.png")
const WALL_FRAMES: Array[Rect2] = [Rect2(0, 0, 16, 48), Rect2(16, 16, 16, 32), Rect2(32, 16, 16, 32)]
## The walls are fully faded in this far into expanding, so they are solid by the time they push the player.
const WALL_FADE_IN_SHARE := 0.4
## The walls start fading out this far into converging, so the player is not carried on invisible walls.
const WALL_FADE_OUT_START := 0.5

## Base speed of MAJ and the course in pixels per second.
var speed := 7.0
## Multiplies `speed`; later sections of the fight are faster.
var speed_scale := 1.0
## Fraction of the speed the course keeps while the FirstWall is being blocked.
var blocked_speed_fraction := 0.5
## The most the course can fall behind MAJ because of blocking.
var max_lag_tiles := 2.0
## MAJ moves this much faster than the course's base speed (0.25 is 25% faster), so she closes in on her own walls...
var maj_speed_bonus := 0.0
## ...until she has gained this many tiles on them. From then on they all move at her speed.
var max_catch_up_tiles := 1.0
var expand_time := 1.2
var converge_time := 0.9
## The closest to a Kill Pit that the player is ever pushed by a side switch.
var pit_margin := 24.0
## Frames per second of the muck's bubbling animation. Set before setup().
var muck_fps := 5.0

var state := State.IDLE
## Direction the course advances: toward the player, -1 left and 1 right.
var direction := -1
var maj_x := 0.0
## True while a Guardian's shield is holding back the FirstWall.
var blocked := false

var _room: BossPitRoom
var _manager: Node
var _walls: Array[Wall] = []
var _carpet_sprites: Array[AnimatedSprite2D] = []
var _carpet_marker: Node2D
var _carpet_rect := Rect2()
var _carpet_y := 0.0
var _carpet_height := TILE_SIZE
var _carpet_max_length := 0.0
## Where the carpet starts, as a distance along `direction`. It grows from here as the FirstWall advances.
var _carpet_origin := 0.0
var _phase_time := 0.0
var _expand_from := 0.0
var _expand_to := 0.0
var _converge_from: Array[float] = []
var _lag := 0.0
## How far MAJ has gained on the walls by moving faster than the course's base speed.
var _lead := 0.0

class Wall:
	var body: StaticBody2D
	var shape: CollisionShape2D
	var size: Vector2
	var center_y := 0.0
	## Distance from MAJ along the course direction once fully expanded.
	var base_distance := 0.0
	var distance := 0.0
	var x := 0.0

	func rect() -> Rect2:
		return Rect2(Vector2(x - size.x * 0.5, center_y - size.y * 0.5), size)

# Something the walls can push or carry: a character, or the start point of a Time Shift recording.
class Mover:
	var player: PlayerCharacter
	var shield_toss: AnimatableBody2D
	var start: Dictionary
	var rect: Rect2
	var old_rect: Rect2
	var velocity_y := 0.0
	## Rectangles other characters can stand on (a raised Guardian shield).
	var supports: Array[Rect2] = []
	var riding := -1
	var moved := 0.0

func setup(room: BossPitRoom) -> void:
	top_level = true
	global_position = Vector2.ZERO
	z_index = 1
	_room = room
	var game := get_tree().get_first_node_in_group("game")
	if game != null:
		_manager = game.get("character_manager")
		if game.has_signal("player_respawned") and not game.is_connected("player_respawned", _on_player_respawned):
			game.connect("player_respawned", _on_player_respawned)
	var boss_x := room.get_shape_rect(BOSS_PATH).get_center().x
	for path in WALL_PATHS:
		var rect := room.get_shape_rect(path)
		var wall := Wall.new()
		wall.size = rect.size
		wall.center_y = rect.get_center().y
		wall.base_distance = absf(boss_x - rect.get_center().x)
		_build_wall_body(wall, rect, _walls.size())
		_walls.append(wall)
	_build_carpet(room.get_shape_rect(CARPET_PATH))
	clear()

## Begins the course at `from_x`, advancing toward `new_direction`. It opens out of MAJ, pushing the player the first distance away.
func start(new_direction: int, from_x: float) -> void:
	_recall_course_shields()
	direction = new_direction
	maj_x = from_x
	for wall in _walls:
		wall.distance = 0.0
		wall.x = maj_x
		wall.body.global_position = Vector2(maj_x, wall.center_y)
		wall.shape.set_deferred("disabled", false)
		wall.body.visible = true
	_begin_expanding()
	_update_wall_fade()

## Takes the course away (MAJ was hit, or the fight is over).
func clear() -> void:
	_recall_course_shields()
	state = State.IDLE
	blocked = false
	for wall in _walls:
		wall.body.visible = false
		wall.shape.set_deferred("disabled", true)
	_carpet_marker.visible = false

func _on_player_respawned() -> void:
	clear()
	queue_free()

func is_active() -> bool:
	return state != State.IDLE

## True while the player stands on top of the TopWall, close enough to reach MAJ.
func is_standing_on_top_wall(player: PlayerCharacter) -> bool:
	if state == State.IDLE or state == State.CONVERGING:
		return false
	var mover := Mover.new()
	mover.rect = _player_rect(player, mover.supports)
	mover.velocity_y = player.velocity.y
	return _is_standing_on(mover.rect, mover.velocity_y, _walls[_walls.size() - 1].rect())

func step(delta: float) -> void:
	if state == State.IDLE:
		return
	match state:
		State.EXPANDING:
			_step_expanding(delta)
		State.ADVANCING:
			_step_advancing(delta)
		State.CONVERGING:
			_step_converging(delta)
	_apply_walls()
	_update_carpet()
	_update_wall_fade()
	match state:
		State.ADVANCING:
			_check_player()
		State.EXPANDING:
			if _phase_time >= expand_time:
				state = State.ADVANCING
				_lag = 0.0
				_lead = 0.0
				expanded.emit()
		State.CONVERGING:
			if _phase_time >= converge_time:
				_finish_converging()

# --- Course movement ---

func _step_expanding(delta: float) -> void:
	_phase_time += delta
	var progress := smoothstep(0.0, 1.0, _phase_time / expand_time)
	maj_x = lerpf(_expand_from, _expand_to, progress)
	for wall in _walls:
		wall.distance = wall.base_distance * progress

func _step_advancing(delta: float) -> void:
	var course_speed := speed * speed_scale
	var maj_speed := course_speed * (1.0 + maj_speed_bonus)
	var max_lag := max_lag_tiles * TILE_SIZE
	var max_lead := max_catch_up_tiles * TILE_SIZE
	blocked = _is_first_wall_blocked()
	var wall_speed := course_speed
	if blocked and _lag < max_lag:
		wall_speed *= blocked_speed_fraction
	if _is_at_pit():
		course_speed = 0.0
		maj_speed = 0.0
		wall_speed = 0.0
	_lag = minf(_lag + (course_speed - wall_speed) * delta, max_lag)
	_lead = minf(_lead + (maj_speed - course_speed) * delta, max_lead)
	maj_x += direction * maj_speed * delta
	for wall in _walls:
		wall.distance = maxf(wall.base_distance - _lag - _lead, 0.0)

func _step_converging(delta: float) -> void:
	_phase_time += delta
	var progress := smoothstep(0.0, 1.0, _phase_time / converge_time)
	for i in _walls.size():
		_walls[i].distance = _converge_from[i] * (1.0 - progress)

func _begin_expanding() -> void:
	state = State.EXPANDING
	_phase_time = 0.0
	_lag = 0.0
	_lead = 0.0
	_expand_from = maj_x
	_expand_to = _clamp_maj_x(maj_x)
	_carpet_origin = direction * _expand_to - TILE_SIZE * 0.5

# The course stops once its FirstWall reaches the Kill Pit it is advancing toward.
func _is_at_pit() -> bool:
	var span := _room.get_outer_span()
	var first_x := _walls[0].x
	return (direction < 0 and first_x <= span.x + TILE_SIZE) or (direction > 0 and first_x >= span.y - TILE_SIZE)

# Keeps MAJ far enough from the pit she is about to push toward, so the opened course never starts on top of it.
func _clamp_maj_x(x: float) -> float:
	var span := _room.get_floor_span()
	var first := _walls[0]
	var reach := first.base_distance + first.size.x * 0.5 + _player_size().x * 0.5
	if direction < 0:
		return maxf(x, span.x + pit_margin + reach)
	return minf(x, span.y - pit_margin - reach)

func _begin_converging() -> void:
	state = State.CONVERGING
	_phase_time = 0.0
	_converge_from.clear()
	for wall in _walls:
		_converge_from.append(wall.distance)
	_carpet_marker.visible = false

func _finish_converging() -> void:
	_recall_course_shields()
	direction = -direction
	var movers := _collect_movers()
	for wall in _walls:
		for mover in movers:
			_push_out(mover, wall.rect(), float(direction))
	_begin_expanding()

# While the course advances: the player passing MAJ, or dropping into the carpet, closes the walls under her.
func _check_player() -> void:
	var player := RoomUtil.get_active_player(get_tree())
	if player == null:
		return
	var unused_supports: Array[Rect2] = []
	var rect := _player_rect(player, unused_supports)
	var burned := _carpet_rect.size.x > 0.0 and rect.intersects(_carpet_rect)
	if burned:
		player.take_hit(_carpet_marker)
	var passed := (player.get_center().x - maj_x) * direction < -PASS_DISTANCE and player.is_on_floor()
	if burned or passed:
		_begin_converging()

# --- Muck Carpet ---

func _build_carpet(rect: Rect2) -> void:
	_carpet_y = rect.position.y
	_carpet_height = rect.size.y
	_carpet_max_length = rect.size.x
	_carpet_marker = Node2D.new()
	add_child(_carpet_marker)
	var frame_count := MUCK_SHEET.get_width() / MUCK_FRAME_WIDTH
	var frames := SpriteFrames.new()
	frames.remove_animation(&"default")
	frames.add_animation(MUCK_BUBBLE)
	frames.set_animation_speed(MUCK_BUBBLE, muck_fps)
	frames.add_animation(MUCK_FADE)
	for i in frame_count:
		var frame := AtlasTexture.new()
		frame.atlas = MUCK_SHEET
		frame.region = Rect2(i * MUCK_FRAME_WIDTH, 0, MUCK_FRAME_WIDTH, MUCK_SHEET.get_height())
		# The last frame is the fading puddle, which only the far end of the trail shows.
		frames.add_frame(MUCK_FADE if i == frame_count - 1 else MUCK_BUBBLE, frame)
	for i in ceili(_carpet_max_length / MUCK_FRAME_WIDTH):
		var sprite := AnimatedSprite2D.new()
		sprite.sprite_frames = frames
		sprite.centered = false
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_play_muck(sprite, MUCK_BUBBLE)
		_carpet_marker.add_child(sprite)
		_carpet_sprites.append(sprite)

# Every section starts at its own point in the animation, so they don't all bubble in step.
func _play_muck(sprite: AnimatedSprite2D, animation: StringName) -> void:
	sprite.play(animation)
	if animation == MUCK_BUBBLE:
		sprite.set_frame_and_progress(randi() % sprite.sprite_frames.get_frame_count(MUCK_BUBBLE), randf())

# The trail runs from the back of the FirstWall toward MAJ, and ends where the course began.
func _update_carpet() -> void:
	var first := _walls[0]
	var rear_x := first.x - direction * first.size.x * 0.5
	var length := clampf(direction * rear_x - _carpet_origin, 0.0, _carpet_max_length)
	var tail_x := rear_x - direction * length
	_carpet_rect = Rect2(Vector2(minf(rear_x, tail_x), _carpet_y), Vector2(length, _carpet_height))
	_carpet_marker.global_position = _carpet_rect.get_center()
	_carpet_marker.visible = state == State.ADVANCING or state == State.EXPANDING
	var last_section := ceili(length / MUCK_FRAME_WIDTH) - 1
	for i in _carpet_sprites.size():
		var sprite := _carpet_sprites[i]
		var covered := clampf(length - i * MUCK_FRAME_WIDTH, 0.0, MUCK_FRAME_WIDTH)
		sprite.visible = covered > 0.0
		if covered <= 0.0:
			continue
		var animation := MUCK_FADE if i == last_section else MUCK_BUBBLE
		if sprite.animation != animation:
			_play_muck(sprite, animation)
		# The sheet is drawn for a course moving left, so it is mirrored when the course moves right.
		sprite.flip_h = direction > 0
		var left := rear_x - direction * i * MUCK_FRAME_WIDTH
		if direction > 0:
			left -= covered
		var frame_height := float(MUCK_SHEET.get_height())
		sprite.global_position = Vector2(left, _carpet_y + _carpet_height - frame_height)
		sprite.scale.x = covered / MUCK_FRAME_WIDTH

# --- Walls ---

func _build_wall_body(wall: Wall, rect: Rect2, index: int) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = WALL_COLLISION_LAYER
	body.collision_mask = 0
	body.add_to_group(COURSE_WALL_GROUP)
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = rect.size
	shape.shape = rectangle
	body.add_child(shape)
	var art := Sprite2D.new()
	var frame := AtlasTexture.new()
	frame.atlas = WALL_SHEET
	frame.region = WALL_FRAMES[mini(index, WALL_FRAMES.size() - 1)]
	art.texture = frame
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	body.add_child(art)
	add_child(body)
	body.global_position = rect.get_center()
	wall.body = body
	wall.shape = shape

# The walls phase out as they close up under MAJ, and phase back in once they open out on the player's new side.
func _update_wall_fade() -> void:
	var alpha := 1.0
	match state:
		State.EXPANDING:
			alpha = smoothstep(0.0, WALL_FADE_IN_SHARE, _phase_time / expand_time)
		State.CONVERGING:
			alpha = 1.0 - smoothstep(WALL_FADE_OUT_START, 1.0, _phase_time / converge_time)
	for wall in _walls:
		wall.body.modulate.a = alpha

# Moves the walls to where the course puts them, carrying whatever stands on them and pushing whatever
# they run into.
func _apply_walls() -> void:
	var movers := _collect_movers()
	for mover in movers:
		for i in _walls.size():
			if _is_standing_on(mover.rect, mover.velocity_y, _walls[i].rect()):
				mover.riding = i
				break
	var deltas: Array[float] = []
	for wall in _walls:
		var new_x := maj_x + direction * wall.distance
		deltas.append(new_x - wall.x)
		wall.x = new_x
		wall.body.global_position.x = new_x
	for mover in movers:
		if mover.riding >= 0:
			_shift(mover, deltas[mover.riding])
	for i in _walls.size():
		for mover in movers:
			if mover.riding != i:
				_push_out(mover, _walls[i].rect(), deltas[i])
	_carry_stacked(movers)

# Whoever stands on a character that was moved (on a Guardian's shield) moves with them.
func _carry_stacked(movers: Array[Mover]) -> void:
	for base in movers:
		if is_zero_approx(base.moved):
			continue
		for rider in movers:
			if rider == base or rider.riding >= 0:
				continue
			for support in base.supports:
				if _is_standing_on(rider.old_rect, rider.velocity_y, support):
					_shift(rider, base.moved)
					break

func _push_out(mover: Mover, wall_rect: Rect2, wall_dx: float) -> void:
	var overlap := mover.rect.intersection(wall_rect)
	if overlap.size.x <= 0.01 or overlap.size.y <= MIN_PUSH_OVERLAP:
		return
	# Whoever is overlapped ends up on the side of the wall their center is on.
	var push := signf(mover.rect.get_center().x - wall_rect.get_center().x)
	if push == 0.0:
		push = signf(wall_dx)
	if push > 0.0:
		_shift(mover, wall_rect.end.x - mover.rect.position.x)
	else:
		_shift(mover, wall_rect.position.x - mover.rect.end.x)

func _shift(mover: Mover, dx: float) -> void:
	var outer := _room.get_outer_span()
	var center_x := mover.rect.get_center().x
	dx = clampf(center_x + dx, outer.x + 4.0, outer.y - 4.0) - center_x
	if is_zero_approx(dx):
		return
	mover.moved += dx
	mover.rect.position.x += dx
	if mover.player != null:
		mover.player.global_position.x += dx
	elif mover.shield_toss != null:
		mover.shield_toss.call("shift_with_course", Vector2(dx, 0.0))
	elif _manager != null:
		_manager.call("shift_recording_start", mover.start, Vector2(dx, 0.0))

func _is_standing_on(rect: Rect2, velocity_y: float, surface: Rect2) -> bool:
	return (
		absf(rect.end.y - surface.position.y) <= STAND_TOLERANCE
		and rect.end.x > surface.position.x + 0.5
		and rect.position.x < surface.end.x - 0.5
		and velocity_y >= -10.0
	)

# --- Characters ---

func _collect_movers() -> Array[Mover]:
	var movers: Array[Mover] = []
	for node in get_tree().get_nodes_in_group("player"):
		var player := node as PlayerCharacter
		if player == null or player.is_queued_for_deletion():
			continue
		var mover := Mover.new()
		mover.player = player
		mover.velocity_y = player.velocity.y
		mover.rect = _player_rect(player, mover.supports)
		mover.old_rect = mover.rect
		movers.append(mover)
	for node in get_tree().get_nodes_in_group("shield_toss"):
		var shield := node as AnimatableBody2D
		if shield == null or shield.is_queued_for_deletion() or shield.get("stuck_to_course") != true:
			continue
		var shape_node := shield.get_node_or_null("CollisionShape2D") as CollisionShape2D
		var rectangle := shape_node.shape as RectangleShape2D if shape_node != null else null
		if rectangle == null or shape_node.disabled:
			continue
		var mover := Mover.new()
		mover.shield_toss = shield
		mover.rect = Rect2(shape_node.global_position - rectangle.size * 0.5, rectangle.size)
		mover.old_rect = mover.rect
		movers.append(mover)
	if _manager != null:
		var size := _player_size()
		var starts: Array = _manager.call("get_recording_starts")
		for start: Dictionary in starts:
			var mover := Mover.new()
			mover.start = start
			mover.velocity_y = (start["velocity"] as Vector2).y
			mover.rect = Rect2((start["center"] as Vector2) - size * 0.5, size)
			mover.old_rect = mover.rect
			movers.append(mover)
	return movers

func _recall_course_shields() -> void:
	for node in get_tree().get_nodes_in_group("shield_toss"):
		if node.get("stuck_to_course") == true:
			node.call("recall")

func _player_size() -> Vector2:
	var player := RoomUtil.get_active_player(get_tree())
	if player == null or player.collision_shape == null:
		return PLAYER_FALLBACK_SIZE
	var capsule := player.collision_shape.shape as CapsuleShape2D
	if capsule != null:
		return Vector2(capsule.radius * 2.0, capsule.height)
	var rectangle := player.collision_shape.shape as RectangleShape2D
	if rectangle != null:
		return rectangle.size
	return PLAYER_FALLBACK_SIZE

# The area a character takes up: their body, plus a raised Guardian shield (which then also counts in `supports`).
func _player_rect(player: PlayerCharacter, supports: Array[Rect2]) -> Rect2:
	var size := _player_size()
	var rect := Rect2(player.get_center() - size * 0.5, size)
	var shield := _shield_rect(player)
	if shield.size != Vector2.ZERO:
		rect = rect.merge(shield)
		supports.append(shield)
	return rect

func _shield_rect(player: PlayerCharacter) -> Rect2:
	if player.get("blocking") != true:
		return Rect2()
	var shape_node := player.get("block_shape") as CollisionShape2D
	if shape_node == null or shape_node.disabled:
		return Rect2()
	var size := (shape_node.shape as RectangleShape2D).size
	if absf(sin(shape_node.global_rotation)) > 0.7:
		size = Vector2(size.y, size.x)
	return Rect2(shape_node.global_position - size * 0.5, size)

# A Guardian holding up the shield against the front of the FirstWall slows the course.
func _is_first_wall_blocked() -> bool:
	var wall_rect := _walls[0].rect()
	for node in get_tree().get_nodes_in_group("player"):
		var player := node as PlayerCharacter
		if player == null or player.is_queued_for_deletion() or player.get("blocking") != true:
			continue
		if int(player.get("block_facing")) != -direction:
			continue
		var shield := _shield_rect(player)
		if shield.size == Vector2.ZERO:
			continue
		var vertical := minf(shield.end.y, wall_rect.end.y) - maxf(shield.position.y, wall_rect.position.y)
		var gap := wall_rect.position.x - shield.end.x if direction < 0 else shield.position.x - wall_rect.end.x
		if vertical > MIN_PUSH_OVERLAP and gap <= BLOCK_CONTACT_TOLERANCE and gap >= -wall_rect.size.x:
			return true
	return false
