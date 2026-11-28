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

signal intro_movement_finished

enum State { WAITING, COURSE, KNOCKED_BACK, DEFEATING, DEFEATED }

const PROJECTILE_SCENE := preload("res://Scenes/BaseGame/Objects/Bosses/MajProjectile.tscn")
const WIN_POPUP_SCRIPT := preload("res://Scripts/BaseGame/UI/WinPopup.gd")
const MAIN_MENU_PATH := "res://Scenes/BaseGame/UI/MainMenu.tscn"
const IDLE_ANIMATION := &"idle"
const STARTUP_COLOR := Color(1.0, 0.2, 0.7, 0.8)
const STARTUP_TINT := Color(1.0, 0.45, 0.85)
const BODY_HALF_SIZE := 8.0
const FADE_IN_TIME := 0.5
const INTRO_ARRIVE_DISTANCE := 1.5
const INTRO_TIMEOUT := 6.0
const INTRO_PAUSE := 0.4
const GROUND_MARGIN := 10.0

@export_group("Course")
## Base speed of MAJ and her Obstacle Course in pixels per second.
@export var course_speed := 7.0
## Speed multiplier for each section of the fight. The last one is used if there are more sections than entries.
@export var section_speed_scales: Array[float] = [1.0, 1.3, 1.6]
@export_group("Hover")
## How fast MAJ moves up and down to stay at the top of the screen.
@export var rise_speed := 60.0
## MAJ's center sits this far under the top of the screen (so she is only barely visible).
@export var top_margin := 14.0
## Seconds MAJ stays at her default height after the player leaves the TopWall, so they can jump and strike.
@export var top_wall_latch_time := 2.0
@export_group("Projectile")
@export var projectile_interval := 5.0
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
	_room.add_child(_course)
	_course.setup(_room)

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
	collision_layer = 1
	visible = true
	animated_sprite.modulate.a = 0.0
	create_tween().tween_property(animated_sprite, "modulate:a", 1.0, FADE_IN_TIME)
	global_position = Vector2(global_position.x, _get_target_y())
	health = max_health
	_start_course()

# --- Intro ---

## Walks the player to the left, then to the right, as if looking for MAJ, and leaves them a bit left of the
## middle of the room. Emits intro_movement_finished when they are in place.
func play_intro_movement(player: PlayerCharacter) -> void:
	_run_intro_movement(player)

func _run_intro_movement(player: PlayerCharacter) -> void:
	await get_tree().physics_frame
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

# Standard attacks land here. Each section takes max_health hits.
func _receive_damage(_amount: int, _source: Node) -> void:
	if not in_combat or _state != State.COURSE:
		return
	health -= 1
	_cancel_windup()
	_course.clear()
	if health > 0:
		_pulse_indicator(INDICATOR_ORANGE, HURT_FLASH_DURATION)
		_fly_to(Vector2(_center_x, lerpf(global_position.y, _floor_y - BODY_HALF_SIZE, 0.5)), hit_knockback_time)
		_enter(State.KNOCKED_BACK)
	else:
		remove_from_group("enemy")
		_show_indicator(INDICATOR_RED)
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
	_start_course()

func _win() -> void:
	is_defeated = true
	defeated.emit(self)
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

# (Re)starts the Obstacle Course from where MAJ is, advancing toward the player.
func _start_course() -> void:
	_stop_indicator()
	_projectile_clock = 0.0
	_top_wall_latch = 0.0
	_cancel_windup()
	var player := RoomUtil.get_active_player(get_tree())
	var side := 1 if player != null and player.get_center().x > global_position.x else -1
	_course.speed = course_speed
	_course.speed_scale = _get_speed_scale()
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

func _hover(dt: float) -> void:
	global_position.y = move_toward(global_position.y, _get_target_y(), rise_speed * dt)

# MAJ stays barely visible along the top of the screen, which moves up as the player climbs. Once the player
# reaches the TopWall her default height takes over, so they can reach her.
func _get_target_y() -> float:
	var player := RoomUtil.get_active_player(get_tree())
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

# Every projectile_interval seconds of the course, if the player is off the ground, MAJ winds up and fires.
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
			_fire_projectile()
		return
	_projectile_clock += dt
	if _projectile_clock < projectile_interval:
		return
	_projectile_clock = 0.0
	var player := RoomUtil.get_active_player(get_tree())
	if player != null and player.get_center().y < _floor_y - GROUND_MARGIN:
		_winding_up = true
		_windup_time = 0.0
		_startup_fill.visible = true

func _cancel_windup() -> void:
	if not _winding_up:
		return
	_winding_up = false
	_startup_fill.visible = false
	animated_sprite.modulate = Color.WHITE

# Fires from a random side of the screen at whichever preset height is closest to the player.
func _fire_projectile() -> void:
	var player := RoomUtil.get_active_player(get_tree())
	var camera := get_viewport().get_camera_2d()
	var heights := _room.get_marker_positions("ProjectileHeights")
	if player == null or camera == null or heights.is_empty():
		return
	var y := heights[0].y
	for height in heights:
		if absf(height.y - player.get_center().y) < absf(y - player.get_center().y):
			y = height.y
	var side: float = [-1.0, 1.0].pick_random()
	var half_width := get_viewport_rect().size.x * 0.5 / camera.zoom.x
	var projectile := PROJECTILE_SCENE.instantiate() as Area2D
	projectile.top_level = true
	add_child(projectile)
	projectile.global_position = Vector2(camera.get_screen_center_position().x + side * (half_width + 8.0), y)
	projectile.call("launch", -side, projectile_speed * _get_speed_scale())
