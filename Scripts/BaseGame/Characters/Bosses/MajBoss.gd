extends "res://Scripts/BaseGame/Characters/Bosses/BossEnemy.gd"
## MAJ, the final boss. She hovers above a BossPitRoom (Ch6Room2) while her Obstacle Course (MajObstacleCourse.gd)
## slides across the floor to push the player into a Kill Pit. The player has to climb the course (a Guardian's
## shield is the first step) and strike her from the TopWall.
##
## The fight has three sections. In each MAJ has `max_health` (2) health:
## - first hit: the course disappears, MAJ is flung to the middle of the room, halfway to the floor, and then
##   restarts the course;
## - second hit: she is flung to the floor in the middle of the room and the player can start a Hack Moment.
## The first two Hack Moments are a fakeout: MAJ gets back up and a faster section begins. The third one ends the game.
##
## Only standard attacks hurt her. The player's projectile does nothing (no slow, no damage bonus).
##
## In the Better Way ending (Story Link ID Better Way is on) the fight follows other rules for the player: no Hearts but
## a number of single-hit robots, no Time Shift, and tagging out instead of Shapeshifting (see Game.begin_better_way_rules).
## The Alien and the three robot forms hang trapped in electricity at the top of the room for the whole fight.

signal intro_movement_finished

enum State { WAITING, COURSE, KNOCKED_BACK, DEFEATING, DEFEATED }

const PROJECTILE_SCENE := preload("res://Scenes/BaseGame/Objects/Bosses/MajProjectile.tscn")
const WIN_POPUP_SCRIPT := preload("res://Scripts/BaseGame/UI/WinPopup.gd")
const MAIN_MENU_PATH := "res://Scenes/BaseGame/UI/MainMenu.tscn"
const IDLE_ANIMATION := &"idle"
const SUMMON_ANIMATION := &"summon"
const FALL_ANIMATION := &"fall"
const PILE_ANIMATION := &"pile"
## MAJ is in this group while she is in the tree, so a cutscene can find her.
const GROUP := &"maj_boss"
const STARTUP_COLOR := Color(1.0, 0.2, 0.7, 0.8)
const STARTUP_TINT := Color(1.0, 0.45, 0.85)
const BODY_HALF_SIZE := 8.0
const FADE_IN_TIME := 0.5
const INTRO_ARRIVE_DISTANCE := 1.5
const INTRO_TIMEOUT := 6.0
const INTRO_PAUSE := 0.4
## How far above the floor the center of a robot's body is when it is put down on the floor.
const ROBOT_CENTER_HEIGHT := 9.0
const ENEMY_SCENE: PackedScene = preload("res://Scenes/BaseGame/Characters/Enemy.tscn")
const DANCE_ANIMATION := &"Dance"
## Seconds MAJ takes to float back to her spot after a failed Hack Moment, and the Alien to float back into the trap.
const RETURN_FLIGHT_TIME := 1.5

@export_group("Course")
## Base speed of the Obstacle Course in pixels per second. MAJ herself is a bit faster (see MAJ Speed Bonus).
@export var course_speed := 7.0
## MAJ drifts this much faster than the course's base speed (0.25 is 25% faster) while she and her walls both
## advance, so she slowly closes in on her own walls.
@export_range(0.0, 1.0, 0.05) var maj_speed_bonus := 0.25
## Speed multiplier for each section of the fight. The last one is used if there are more sections than entries.
@export var section_speed_scales: Array[float] = [1.0, 1.3, 1.6]
## Frames per second of the bubbling muck the FirstWall leaves behind.
@export var muck_fps := 5.0
@export_group("Hover")
## How fast MAJ moves up to stay at the top of the screen.
@export var rise_speed := 60.0
## How slowly MAJ sinks toward the player once she gets close to them.
@export var descend_speed := 18.0
## MAJ starts sinking when her X is this many tiles from the player's, to end up only 1 tile above them.
@export var descend_range_tiles := 4.0
## MAJ's center sits this far under the top of the screen (so she is only barely visible).
@export var top_margin := 14.0
## Seconds MAJ stays at her default height after the player leaves the TopWall, so they can jump and strike.
@export var top_wall_latch_time := 2.0
@export_group("Projectile")
## Seconds between volleys.
@export var projectile_interval := 5.0
## Seconds into each run of the course before the first volley starts to wind up. The later volleys follow
## Projectile Interval, so the first one comes early in the course's flow.
@export var first_volley_delay := 1.5
## Projectiles in a volley. They fly at different heights, the Floor one included.
@export_range(1, 8, 1) var projectiles_per_volley := 2
@export var projectile_windup := 1.0
@export var projectile_speed := 70.0
@export_group("Knockback")
@export var hit_knockback_time := 0.8
@export var defeat_knockback_time := 1.1
## Pause after the first knockback before the course restarts.
@export var restart_delay := 0.8
@export_group("Intro")
## The player is walked to this many pixels left of the middle of the room, so the first course comes from the left.
@export var intro_offset := 40.0
@export_group("Better Way")
## Robots the player can send in after the first one, in the Better Way ending, when no Workers are freed (a debug
## start). Normally the number of Workers freed (20, 25 or 30) decides.
@export_range(1, 99, 1) var better_way_lives := 25
@export_group("")

var _state := State.WAITING
var _state_time := 0.0
var _section := 0
var _room: BossPitRoom
var _course: MajObstacleCourse
var _default_y := 0.0
var _floor_y := 0.0
var _center_x := 0.0
var _top_wall_latch := 0.0
var _projectile_clock := 0.0
var _winding_up := false
var _windup_time := 0.0
var _startup_fill: ColorRect
var _flight_from := Vector2.ZERO
var _flight_to := Vector2.ZERO
var _flight_time := 1.0
var _better_way_prepared := false
## Where the player's body last was while standing on something.
var _player_ground_y := NAN
# While MAJ is down for a Hack Moment in the Better Way fight: the robot that was in play dances as a Generic robot,
# and the player controls the Alien.
var _alien_hack_active := false
var _dancer: CutsceneBody

func _ready() -> void:
	super._ready()
	collision_mask = 0
	collision_layer = 0
	visible = false
	_room = RoomUtil.get_room(self) as BossPitRoom
	if _room == null:
		push_error("%s must be placed in a Room that uses BossPitRoom.gd." % name)
		return
	var span := _room.get_floor_span()
	_center_x = (span.x + span.y) * 0.5
	_floor_y = _room.get_floor_y()
	_default_y = _room.get_shape_rect("BossSprite").get_center().y

	_startup_fill = ColorRect.new()
	_startup_fill.color = STARTUP_COLOR
	_startup_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_startup_fill.z_index = 4
	_startup_fill.visible = false
	add_child(_startup_fill)

	_course = MajObstacleCourse.new()
	_course.muck_fps = muck_fps
	_room.add_child(_course)
	_course.setup(_room)
	add_to_group(GROUP)

# Projectiles don't affect MAJ: no slow and no bigger damage.
func take_damage(amount: int, source: Node = null) -> void:
	if source != null and source.is_in_group("projectile"):
		return
	_receive_damage(amount, source)

func _physics_process(delta: float) -> void:
	_ignore_players()
	if in_combat:
		_behave(delta)

func _on_combat_started() -> void:
	if _course == null:
		return
	if is_better_way():
		prepare_better_way_fight()
	collision_layer = 1
	# A cutscene may have made her appear already.
	if not visible:
		visible = true
		animated_sprite.modulate.a = 0.0
		create_tween().tween_property(animated_sprite, "modulate:a", 1.0, FADE_IN_TIME)
	global_position = Vector2(global_position.x, _get_target_y())
	health = max_health
	_start_course()

# --- Intro ---

## Whether the fight is the Better Way ending's.
func is_better_way() -> bool:
	return Story.is_link_active(Story.LINK_BETTER_WAY)

## Makes MAJ appear at `at` (global), fading in over `duration` seconds, before the fight starts. A cutscene uses it.
func appear_for_intro(at: Vector2, duration: float) -> void:
	global_position = at
	reset_physics_interpolation()
	# Turned toward the characters in the cutscene.
	animated_sprite.flip_h = true
	animated_sprite.modulate.a = 0.0
	visible = true
	var tween := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(animated_sprite, "modulate:a", 1.0, duration)

## Walks the player to the left, then to the right, as if looking for MAJ, and leaves them a bit left of the
## middle of the room. Emits intro_movement_finished when they are in place.
func play_intro_movement(player: PlayerCharacter) -> void:
	_run_intro_movement(player)

func _run_intro_movement(player: PlayerCharacter) -> void:
	await get_tree().physics_frame
	# In the Better Way ending the cutscene begins as the Alien.
	if is_better_way() and _room != null:
		var game := get_tree().get_first_node_in_group("game") as Game
		if game != null:
			game.character_manager.call("hold_form", "alien", true)
			await get_tree().physics_frame
			player = RoomUtil.get_active_player(get_tree())
	if player != null and is_instance_valid(player) and _room != null:
		var settle_x := _center_x - intro_offset
		var waypoints: Array[float] = [settle_x - 36.0, settle_x + 20.0, settle_x]
		for x in waypoints:
			await _walk_player_to(player, x)
		if is_instance_valid(player):
			player.scripted_axis = NAN
		await get_tree().create_timer(INTRO_PAUSE).timeout
	intro_movement_finished.emit()

func _walk_player_to(player: PlayerCharacter, x: float) -> void:
	var elapsed := 0.0
	while is_instance_valid(player) and elapsed < INTRO_TIMEOUT:
		var offset := x - player.get_center().x
		if absf(offset) <= INTRO_ARRIVE_DISTANCE:
			break
		player.scripted_axis = clampf(offset / 6.0, -1.0, 1.0)
		await get_tree().physics_frame
		elapsed += get_physics_process_delta_time()
	if is_instance_valid(player):
		player.scripted_axis = 0.0

# --- Behavior ---

func _behave(dt: float) -> void:
	_state_time += dt
	match _state:
		State.COURSE:
			_course.step(dt)
			global_position.x = _course.maj_x
			# She faces the way her course advances, toward the player.
			animated_sprite.flip_h = _course.direction < 0
			_hover(dt)
			_update_projectile(dt)
		State.KNOCKED_BACK:
			_fly(dt)
			if _state_time >= _flight_time + restart_delay:
				_start_course()
		State.DEFEATING:
			_fly(dt)
			if _state_time >= _flight_time:
				_enter(State.DEFEATED)
				_enable_hack_interaction()
				if _better_way_prepared:
					_begin_alien_hack()

# Standard attacks land here. Each section takes max_health hits.
func _receive_damage(_amount: int, _source: Node) -> void:
	if not in_combat or _state != State.COURSE:
		return
	health -= 1
	_cancel_windup()
	_course.clear()
	if health > 0:
		_fly_to(Vector2(_center_x, lerpf(global_position.y, _floor_y - BODY_HALF_SIZE, 0.5)), hit_knockback_time)
		_enter(State.KNOCKED_BACK)
	else:
		remove_from_group("enemy")
		_fly_to(Vector2(_center_x, _floor_y - BODY_HALF_SIZE), defeat_knockback_time)
		_enter(State.DEFEATING)

# Every Hack Moment but the last is a fakeout.
func _on_hack_moment_finished() -> void:
	if _section >= section_speed_scales.size() - 1:
		_win()
		return
	_section += 1
	add_to_group("enemy")
	_reset_hack_interaction()
	health = max_health
	if _alien_hack_active:
		# The Alien goes back into the trap while MAJ floats back to her spot; the course starts from there.
		_return_alien_to_trap()
		_fly_to(Vector2(_center_x, _get_hover_y(null)), RETURN_FLIGHT_TIME)
		_enter(State.KNOCKED_BACK)
		return
	_start_course()

func _win() -> void:
	is_defeated = true
	defeated.emit(self)
	_clear_projectiles()
	_free_dancer()
	var game := get_tree().get_first_node_in_group("game") as Game
	if game != null:
		game.end_better_way_rules()
	# The story's ending plays out (if the fight has one) before the win message.
	if defeat_outro.is_valid():
		await defeat_outro.call()
	var popup := WIN_POPUP_SCRIPT.new()
	get_tree().current_scene.add_child(popup)
	get_tree().paused = true
	await popup.dismissed
	get_tree().paused = false
	get_tree().change_scene_to_file(MAIN_MENU_PATH)

func _enter(new_state: State) -> void:
	_state = new_state
	_state_time = 0.0
	match _state:
		State.COURSE:
			animated_sprite.position = Vector2.ZERO
			_loop_animation(IDLE_ANIMATION)
		State.KNOCKED_BACK, State.DEFEATING:
			animated_sprite.position = Vector2.ZERO
			_pose(FALL_ANIMATION, 0)
		State.DEFEATED:
			animated_sprite.position = Vector2(0.0, -8.0)
			_pose(PILE_ANIMATION, 0)

# (Re)starts the Obstacle Course from where MAJ is, advancing toward the player.
func _start_course() -> void:
	_resume_from_hack()
	# The first volley comes first_volley_delay seconds into the course, the ones after it every projectile_interval.
	_projectile_clock = maxf(projectile_interval - first_volley_delay, 0.0)
	_top_wall_latch = 0.0
	_player_ground_y = NAN
	_cancel_windup()
	var player := RoomUtil.get_active_player(get_tree())
	var side := 1 if player != null and player.get_center().x > global_position.x else -1
	_course.speed = course_speed
	_course.speed_scale = _get_speed_scale()
	_course.maj_speed_bonus = maj_speed_bonus
	_course.start(side, global_position.x)
	_enter(State.COURSE)

func _get_speed_scale() -> float:
	if section_speed_scales.is_empty():
		return 1.0
	return section_speed_scales[mini(_section, section_speed_scales.size() - 1)]

# --- Movement ---

func _fly_to(target: Vector2, duration: float) -> void:
	_flight_from = global_position
	_flight_to = target
	_flight_time = maxf(duration, 0.01)

func _fly(_dt: float) -> void:
	var progress := smoothstep(0.0, 1.0, _state_time / _flight_time)
	global_position = _flight_from.lerp(_flight_to, progress)

# She rises quickly to keep up with the top of the screen, but sinks toward the player slowly.
func _hover(dt: float) -> void:
	var target_y := _get_target_y()
	var hover_speed := descend_speed if target_y > global_position.y else rise_speed
	global_position.y = move_toward(global_position.y, target_y, hover_speed * dt)

# The height MAJ hovers at. She stays barely visible along the top of the screen, which moves up as the player
# climbs. Once the player reaches the TopWall her default height takes over, so they can reach her. And the closer
# her X gets to the player's, the further she sinks, down to only 1 tile above the player.
func _get_target_y() -> float:
	var player := RoomUtil.get_active_player(get_tree())
	var hover_y := _get_hover_y(player)
	if player == null:
		return hover_y
	# Where the player stands, not where they are mid-jump, so jumping doesn't make her float away.
	if player.is_on_floor() or is_nan(_player_ground_y):
		_player_ground_y = player.get_center().y
	var range_px := maxf(descend_range_tiles * TILE_SIZE, 1.0)
	var closeness := 1.0 - clampf(absf(player.get_center().x - global_position.x) / range_px, 0.0, 1.0)
	var near_y := maxf(_player_ground_y - TILE_SIZE, hover_y)
	return lerpf(hover_y, near_y, smoothstep(0.0, 1.0, closeness))

func _get_hover_y(player: PlayerCharacter) -> float:
	if player != null and _course != null and _course.is_standing_on_top_wall(player):
		_top_wall_latch = top_wall_latch_time
	elif _top_wall_latch > 0.0:
		_top_wall_latch -= get_physics_process_delta_time()
	if _top_wall_latch > 0.0:
		return _default_y
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		return _default_y
	var view_top := camera.get_screen_center_position().y - get_viewport_rect().size.y * 0.5 / camera.zoom.y
	return view_top + top_margin

# --- Projectile ---

# Every projectile_interval seconds of the course MAJ winds up and fires a volley.
func _update_projectile(dt: float) -> void:
	if _course.state != MajObstacleCourse.State.ADVANCING:
		_cancel_windup()
		return
	if _winding_up:
		_windup_time += dt
		var progress := clampf(_windup_time / projectile_windup, 0.0, 1.0)
		_startup_fill.size = Vector2(BODY_HALF_SIZE * 2.0, BODY_HALF_SIZE * 2.0 * progress)
		_startup_fill.position = Vector2(-BODY_HALF_SIZE, BODY_HALF_SIZE - _startup_fill.size.y)
		animated_sprite.modulate = Color.WHITE.lerp(STARTUP_TINT, progress)
		if _windup_time >= projectile_windup:
			_cancel_windup()
			_fire_volley()
		return
	_projectile_clock += dt
	if _projectile_clock < projectile_interval:
		return
	_projectile_clock = 0.0
	_winding_up = true
	_windup_time = 0.0
	_startup_fill.visible = true
	_loop_animation(SUMMON_ANIMATION)

func _cancel_windup() -> void:
	if not _winding_up:
		return
	_winding_up = false
	_startup_fill.visible = false
	animated_sprite.modulate = Color.WHITE
	if _state == State.COURSE:
		_loop_animation(IDLE_ANIMATION)

# Fires projectiles_per_volley projectiles from one random side of the screen, each at a different one of the
# preset heights (the Floor one too): the height closest to the player first, then random ones. A Guardian's raised
# shield stops them.
func _fire_volley() -> void:
	var player := RoomUtil.get_active_player(get_tree())
	var camera := get_viewport().get_camera_2d()
	var heights := _room.get_projectile_heights()
	if player == null or camera == null or heights.is_empty():
		return
	var player_y := player.get_center().y
	heights.sort_custom(func(a: float, b: float) -> bool: return absf(a - player_y) < absf(b - player_y))
	var picked: Array[float] = []
	picked.append(float(heights.pop_front()))
	heights.shuffle()
	while picked.size() < projectiles_per_volley and not heights.is_empty():
		picked.append(float(heights.pop_back()))
	var side: float = [-1.0, 1.0].pick_random()
	var half_width := get_viewport_rect().size.x * 0.5 / camera.zoom.x
	for y in picked:
		var projectile := PROJECTILE_SCENE.instantiate() as Area2D
		projectile.top_level = true
		add_child(projectile)
		projectile.global_position = Vector2(camera.get_screen_center_position().x + side * (half_width + 8.0), y)
		projectile.call("launch", -side, projectile_speed * _get_speed_scale())

func _clear_projectiles() -> void:
	for node in get_tree().get_nodes_in_group("boss_projectile"):
		node.queue_free()

# --- Better Way ---

## Puts everything in place for the Better Way fight, once: the Alien and the three robot forms trapped at the top of
## the room, the player as a Scout in the middle of the level, and the rules of the fight. The intro cutscene calls it
## while the screen is black; the fight calls it itself when the cutscene didn't play (the player died and tries again).
func prepare_better_way_fight() -> void:
	if _better_way_prepared or _room == null:
		return
	_better_way_prepared = true
	var game := get_tree().get_first_node_in_group("game") as Game
	if game == null:
		return
	BetterWayCaptives.ensure(_room).lock_in_place()
	game.character_manager.call("put_form_first", "scout")
	game.character_manager.call("release_form_hold", Vector2(_center_x - intro_offset, _floor_y - ROBOT_CENTER_HEIGHT))
	# The player starts facing MAJ, whose course comes in from the right.
	var scout: PlayerCharacter = game.character_manager.active_player
	scout.set_facing(1)
	game.begin_better_way_rules(_get_better_way_lives(), Vector2(_center_x, _floor_y - ROBOT_CENTER_HEIGHT))
	if not game.robot_replaced.is_connected(_on_robot_replaced):
		game.robot_replaced.connect(_on_robot_replaced)

# The next robot stands in the middle of the level while MAJ starts her Obstacle Course over.
func _on_robot_replaced() -> void:
	if not in_combat or _state != State.COURSE:
		return
	_clear_projectiles()
	_course.clear()
	_start_course()

func _exit_tree() -> void:
	_free_dancer()

# MAJ is down: the robot in play turns into a dancing Generic robot, and the Alien, freed from the trap as its
# electricity goes away, drops from the sky for the player to control.
func _begin_alien_hack() -> void:
	var game := get_tree().get_first_node_in_group("game") as Game
	var player := RoomUtil.get_active_player(get_tree())
	if game == null or player == null or _alien_hack_active:
		return
	_alien_hack_active = true
	_clear_projectiles()
	_free_dancer()
	_dancer = CutsceneBody.from_scene(ENEMY_SCENE)
	_dancer.z_index = 4
	_dancer.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_room.add_child(_dancer)
	_dancer.place_feet(_get_feet(player))
	_dancer.face(player.get_facing() > 0)
	_dancer.animated_sprite.play(DANCE_ANIMATION)
	var drop_feet := BetterWayCaptives.ensure(_room).free_alien()
	game.character_manager.call("drop_in_form", "alien", drop_feet - Vector2(0.0, ROBOT_CENTER_HEIGHT))

# After a failed Hack Moment: the Alien is hidden and held still (it will be replaced when the course starts) and
# its picture goes back into the trap, floating up to where the others hang.
func _return_alien_to_trap() -> void:
	var player := RoomUtil.get_active_player(get_tree())
	if player == null:
		return
	var feet := _get_feet(player)
	player.visible = false
	player.set_physics_process(false)
	BetterWayCaptives.ensure(_room).return_alien(feet, player.get_facing() > 0, RETURN_FLIGHT_TIME)

# As the course starts again, the dancing robot turns back into the Scout, which the player controls from there.
func _resume_from_hack() -> void:
	if not _alien_hack_active:
		return
	_alien_hack_active = false
	var game := get_tree().get_first_node_in_group("game") as Game
	if game == null or not is_instance_valid(_dancer):
		_free_dancer()
		return
	var feet := _dancer.get_feet()
	var strands: ShiftStrands = game.character_manager.shift_strands
	var look := strands.capture(_dancer)
	_free_dancer()
	game.character_manager.call("put_form_first", "scout")
	game.character_manager.call("release_form_hold", feet - Vector2(0.0, ROBOT_CENTER_HEIGHT))
	var scout: PlayerCharacter = game.character_manager.active_player
	strands.begin_shift(look, scout, false)

# The player starts with as many spare robots as the Workers they freed (20, 25 or 30).
func _get_better_way_lives() -> int:
	return Economy.workers_unlocked if Economy.workers_unlocked > 0 else better_way_lives

func _free_dancer() -> void:
	if is_instance_valid(_dancer):
		_dancer.queue_free()
	_dancer = null

func _get_feet(player: PlayerCharacter) -> Vector2:
	var shape := player.collision_shape
	return shape.global_position + Vector2(0.0, shape.shape.get_rect().end.y)
