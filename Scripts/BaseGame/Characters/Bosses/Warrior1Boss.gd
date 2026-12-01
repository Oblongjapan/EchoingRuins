extends "res://Scripts/BaseGame/Characters/Bosses/BossEnemy.gd"
## Warrior 1: a hammer Warrior that rocket jumps at the player, lunges, and walks up with a charged Hammer Smash.
## Once the fight starts it is always doing one of those three patterns.
## It uses the Warrior's sprite frames and plays the same animations at the same speed as the player form.

enum State {
	WAITING,
	ROCKET_WINDUP, ROCKET_AIR, ROCKET_RECOVER,
	CHARGE_WALK, SMASH_WINDUP, SMASH_STRIKE, SMASH_RECOVER,
	LUNGE_WINDUP, LUNGE_STRIKE, LUNGE_RECOVER,
	KNOCKBACK,
	DEFEATED,
}
enum Pattern { ROCKET_JUMP, HAMMER_CHARGE, LUNGE }
enum RocketJump { HIGH, MID, FAR }

const WALL_RAY_LENGTH := 512.0
const WALK_ANIMATION := &"Walking"
const IDLE_ANIMATION := &"idle"
const HURT_ANIMATION := &"Hurt"
const LUNGE_ANIMATION := &"Lunge"
const HAMMER_BLAST_ANIMATION := &"HammerBlast"
const HAMMER_SMASH_ANIMATION := &"HammerSmash"
# Frame ranges of the Warrior's animations: the Lunge winds up in frames 0-2 and strikes in 3-5; the Hammer Blast
# raises the hammer in frames 0-3, is held at 4 in the air and lands in 5-6; the Hammer Smash raises the hammer in
# frames 0-2 and strikes in frame 3.
const LUNGE_WINDUP_FRAMES := Vector2i(0, 2)
const LUNGE_STRIKE_FRAMES := Vector2i(3, 5)
const BLAST_WINDUP_FRAMES := Vector2i(0, 3)
const BLAST_AIR_FRAME := 4
const BLAST_LAND_FRAMES := Vector2i(5, 6)
const SMASH_WINDUP_FRAMES := Vector2i(0, 2)
const SMASH_STRIKE_FRAME := 3

@export_group("Rocket Jump")
## The Warrior's Rocket Jump animation raises the hammer for just under a second before it launches.
@export var rocket_windup := 1.0
@export var rocket_recovery := 0.5
## How many times longer a rocket jump stays in the air than a normal fall would. Height and
## distance don't change; the jump just floats.
@export_range(1.0, 5.0, 0.1) var rocket_hang_time_multiplier := 1.5
## The Boss counts as close to a wall when it is within this many tiles of it.
@export var wall_close_tiles := 4.0
## Fraction of the room's half width around its center that counts as "near the middle of the room".
@export_range(0.0, 1.0, 0.05) var room_middle_fraction := 0.33
@export_group("Player Jump Reference")
## These match the Scout (Scout.tscn). Rocket jumps are sized relative to its jump.
@export var player_jump_velocity := 230.0
@export var player_gravity_scale := 0.9
@export var player_walk_speed := 80.0
@export_group("Hammer Charge")
## Walk speed while charging a Hammer Smash (a bit faster than a plain walk).
@export var charge_speed := 45.0
## The boss releases the Hammer Smash after charging this long if the player never got close.
@export var charge_max_time := 3.0
## The boss releases the Hammer Smash as soon as the player is within this many tiles of it.
@export var charge_release_tiles := 2.5
## Seconds the hammer takes to rise before it comes down, and to recover after the strike.
@export var smash_windup := 0.5
@export var smash_strike_time := 0.3
@export var smash_recovery := 0.6
@export_group("Lunge")
@export var lunge_windup := 1.6
@export var lunge_speed := 250.0
## How far forward the lunge travels, unless a wall stops it first.
@export var lunge_tiles := 8.0
@export var lunge_recovery := 0.6
## The lunge is favored when the player is within this many tiles.
@export var lunge_favored_tiles := 5.0
@export_group("Knockback")
@export var knockback_tiles := 2.0
@export var knockback_speed := 160.0
@export_group("")

@onready var smash_hitbox: Area2D = $SmashHitbox

var state := State.WAITING
var facing := 1.0
var _state_time := 0.0
var _rocket_version: int = RocketJump.MID
var _lunge_start_x := 0.0
var _knockback_direction := 1.0
var _last_pattern := -1

func _ready() -> void:
	super._ready()
	_set_facing(1.0)
	_enter(State.WAITING)

func _on_combat_started() -> void:
	_start_next_pattern()

func _behave(dt: float) -> void:
	_state_time += dt
	match state:
		State.ROCKET_WINDUP:
			logical_velocity.x = 0.0
			if _state_time >= rocket_windup:
				_launch_rocket_jump()
		State.ROCKET_AIR:
			if _state_time > 0.05 and is_on_floor():
				logical_velocity.x = 0.0
				if is_defeated:
					_enter(State.DEFEATED)
				else:
					_enter(State.ROCKET_RECOVER)
		State.ROCKET_RECOVER:
			logical_velocity.x = 0.0
			if _state_time >= rocket_recovery:
				_start_next_pattern()
		State.CHARGE_WALK:
			_charge_walk()
		State.SMASH_WINDUP:
			logical_velocity.x = 0.0
			if _state_time >= smash_windup:
				_enter(State.SMASH_STRIKE)
		State.SMASH_STRIKE:
			logical_velocity.x = 0.0
			_hurt_players_in(smash_hitbox)
			if _state_time >= smash_strike_time:
				_enter(State.DEFEATED if is_defeated else State.SMASH_RECOVER)
		State.SMASH_RECOVER:
			logical_velocity.x = 0.0
			if _state_time >= smash_recovery:
				_start_next_pattern()
		State.LUNGE_WINDUP:
			logical_velocity.x = 0.0
			if _state_time >= lunge_windup:
				_enter(State.LUNGE_STRIKE)
		State.LUNGE_STRIKE:
			logical_velocity.x = facing * lunge_speed
			var blocked := _state_time > 0.05 and is_on_wall()
			if blocked or absf(global_position.x - _lunge_start_x) >= lunge_tiles * TILE_SIZE:
				logical_velocity.x = 0.0
				_enter(State.DEFEATED if is_defeated else State.LUNGE_RECOVER)
		State.LUNGE_RECOVER:
			logical_velocity.x = 0.0
			if _state_time >= lunge_recovery:
				_start_next_pattern()
		State.KNOCKBACK:
			logical_velocity.x = _knockback_direction * knockback_speed
			if _state_time >= knockback_tiles * TILE_SIZE / knockback_speed:
				_start_next_pattern()
		State.DEFEATED:
			logical_velocity.x = 0.0
	_update_pose()

func _on_hurt(source: Node) -> void:
	# A rocket jump in progress is never interrupted, but everything else can be knocked back.
	if state == State.ROCKET_WINDUP or state == State.ROCKET_AIR:
		return
	_knockback_direction = _get_knockback_direction(source, -facing)
	_enter(State.KNOCKBACK)

# A defeated boss finishes a jump or lunge that is already moving, then stops for good.
func _on_defeated() -> void:
	if state != State.ROCKET_AIR and state != State.LUNGE_STRIKE:
		logical_velocity.x = 0.0
		_enter(State.DEFEATED)

# --- Pattern selection ---

func _start_next_pattern() -> void:
	var player := RoomUtil.get_active_player(get_tree())
	if player == null:
		_enter(State.ROCKET_RECOVER)
		return
	_face_toward(player)
	var distance_tiles := absf(player.get_center().x - global_position.x) / TILE_SIZE
	var weights := {
		Pattern.ROCKET_JUMP: 2.0,
		Pattern.HAMMER_CHARGE: 1.0 if distance_tiles > 3.0 else 0.4,
		Pattern.LUNGE: 3.0 if distance_tiles <= lunge_favored_tiles else 0.7,
	}
	if weights.has(_last_pattern):
		weights[_last_pattern] *= 0.3
	var pattern := _pick_weighted(weights)
	_last_pattern = pattern
	match pattern:
		Pattern.ROCKET_JUMP:
			_rocket_version = _choose_rocket_jump(player)
			_enter(State.ROCKET_WINDUP)
		Pattern.HAMMER_CHARGE:
			_enter(State.CHARGE_WALK)
		_:
			_enter(State.LUNGE_WINDUP)

func _pick_weighted(weights: Dictionary) -> int:
	var total := 0.0
	for weight: float in weights.values():
		total += weight
	var roll := randf() * total
	for key: int in weights:
		roll -= weights[key]
		if roll <= 0.0:
			return key
	return weights.keys()[0]

# Rules for which rocket jump version is used:
# - Near a wall with the player even closer to it: only the high jump.
# - Boss and player on opposite sides of the room: far or mid.
# - Otherwise (including near the middle of the room): any of the three.
func _choose_rocket_jump(player: PlayerCharacter) -> int:
	if _is_pinning_player_to_wall(player):
		return RocketJump.HIGH
	var room := RoomUtil.get_room(self)
	if room != null:
		var bounds := RoomUtil.get_room_bounds(room)
		if bounds.size.x > 0.0:
			var half_width := bounds.size.x * 0.5
			var boss_offset := (global_position.x - bounds.get_center().x) / half_width
			var player_offset := (player.get_center().x - bounds.get_center().x) / half_width
			var near_middle := absf(boss_offset) <= room_middle_fraction
			if not near_middle and boss_offset * player_offset < 0.0:
				return [RocketJump.FAR, RocketJump.MID].pick_random()
	return RocketJump.values().pick_random()

func _is_pinning_player_to_wall(player: PlayerCharacter) -> bool:
	for side in [-1.0, 1.0]:
		if signf(player.get_center().x - global_position.x) != side:
			continue
		var boss_wall_distance := _wall_distance(global_position, side)
		if boss_wall_distance > wall_close_tiles * TILE_SIZE:
			continue
		if _wall_distance(player.get_center(), side) < boss_wall_distance:
			return true
	return false

func _wall_distance(from: Vector2, side: float) -> float:
	var query := PhysicsRayQueryParameters2D.create(
		from,
		from + Vector2(side * WALL_RAY_LENGTH, 0.0),
		1 << (TERRAIN_COLLISION_LAYER - 1),
	)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return INF
	return absf(hit["position"].x - from.x)

# --- Rocket jump ---

func _player_gravity() -> float:
	return get_gravity().y * player_gravity_scale

func _player_jump_height() -> float:
	return player_jump_velocity * player_jump_velocity / (2.0 * _player_gravity())

func _player_jump_distance() -> float:
	return player_walk_speed * 2.0 * player_jump_velocity / _player_gravity()

# x is the peak height above the launch point, y the horizontal distance the jump can cover.
func _rocket_profile(version: int) -> Vector2:
	var height := _player_jump_height()
	var distance := _player_jump_distance()
	match version:
		RocketJump.HIGH:
			return Vector2(height * 2.0, distance)
		RocketJump.FAR:
			return Vector2(height, distance * 2.0)
		_:
			return Vector2(height * 1.5, distance * 1.5)

func _launch_rocket_jump() -> void:
	var player := RoomUtil.get_active_player(get_tree())
	var offset_x := player.get_center().x - global_position.x if player != null else facing
	var side := signf(offset_x)
	if side != 0.0:
		_set_facing(side)
	var profile := _rocket_profile(_rocket_version)
	# Lower gravity for the jump stretches its flight time by rocket_hang_time_multiplier
	# (flight time scales with 1/sqrt(gravity)) while keeping the same peak height.
	gravity_multiplier = 1.0 / (rocket_hang_time_multiplier * rocket_hang_time_multiplier)
	var gravity := get_gravity().y * gravity_scale * gravity_multiplier
	var launch_speed := sqrt(2.0 * gravity * profile.x)
	var flight_time := 2.0 * launch_speed / gravity
	# Aims at the player, but never travels farther than this version can.
	var travel := minf(absf(offset_x), profile.y)
	logical_velocity = Vector2(side * travel / flight_time, -launch_speed)
	_enter(State.ROCKET_AIR)

# --- Hammer charge and lunge ---

# Walks at the player with the hammer charging. The Hammer Smash is released once the player is close or after
# charge_max_time.
func _charge_walk() -> void:
	var player := RoomUtil.get_active_player(get_tree())
	if player == null:
		logical_velocity.x = 0.0
		_enter(State.SMASH_WINDUP)
		return
	_face_toward(player)
	var close := absf(player.get_center().x - global_position.x) <= charge_release_tiles * TILE_SIZE \
			and absf(player.get_center().y - global_position.y) <= charge_release_tiles * TILE_SIZE
	if close or _state_time >= charge_max_time:
		logical_velocity.x = 0.0
		_enter(State.SMASH_WINDUP)
		return
	logical_velocity.x = facing * charge_speed

# --- State and visuals ---

func _enter(new_state: State) -> void:
	state = new_state
	_state_time = 0.0
	if new_state != State.ROCKET_AIR:
		gravity_multiplier = 1.0
	smash_hitbox.set_deferred("monitoring", new_state == State.SMASH_STRIKE)
	if new_state == State.LUNGE_STRIKE:
		_lunge_start_x = global_position.x
	if new_state == State.DEFEATED:
		_enable_hack_interaction()
	_update_pose()

# Plays the Warrior form's animation for the current state, at the form's own speed.
func _update_pose() -> void:
	match state:
		State.ROCKET_WINDUP:
			_pose_timed(HAMMER_BLAST_ANIMATION, BLAST_WINDUP_FRAMES.x, BLAST_WINDUP_FRAMES.y, _state_time)
		State.ROCKET_AIR:
			_pose(HAMMER_BLAST_ANIMATION, BLAST_AIR_FRAME)
		State.ROCKET_RECOVER:
			_pose_timed(HAMMER_BLAST_ANIMATION, BLAST_LAND_FRAMES.x, BLAST_LAND_FRAMES.y, _state_time)
		State.SMASH_WINDUP:
			_pose_timed(HAMMER_SMASH_ANIMATION, SMASH_WINDUP_FRAMES.x, SMASH_WINDUP_FRAMES.y, _state_time)
		State.SMASH_STRIKE, State.SMASH_RECOVER:
			_pose(HAMMER_SMASH_ANIMATION, SMASH_STRIKE_FRAME)
		State.LUNGE_WINDUP:
			_pose_timed(LUNGE_ANIMATION, LUNGE_WINDUP_FRAMES.x, LUNGE_WINDUP_FRAMES.y, _state_time)
		State.LUNGE_STRIKE:
			_pose_timed(LUNGE_ANIMATION, LUNGE_STRIKE_FRAMES.x, LUNGE_STRIKE_FRAMES.y, _state_time)
		State.LUNGE_RECOVER:
			_pose(LUNGE_ANIMATION, LUNGE_STRIKE_FRAMES.y)
		State.KNOCKBACK, State.DEFEATED:
			_pose(HURT_ANIMATION, 0)
		State.CHARGE_WALK:
			_loop_animation(WALK_ANIMATION)
		_:
			_loop_animation(IDLE_ANIMATION)

func _face_toward(player: PlayerCharacter) -> void:
	var offset_x := player.get_center().x - global_position.x
	if offset_x != 0.0:
		_set_facing(signf(offset_x))

func _set_facing(direction: float) -> void:
	facing = direction
	animated_sprite.flip_h = facing < 0.0
	smash_hitbox.scale.x = facing
