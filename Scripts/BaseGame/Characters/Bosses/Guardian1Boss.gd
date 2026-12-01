extends "res://Scripts/BaseGame/Characters/Bosses/BossEnemy.gd"
## Guardian 1: a kite-shield Guardian that controls the FireThrowers of its room (see BossFireRoom.gd) and
## rides air currents from the Fan anchor points up to the top platforms.
##
## Behaviors: Fire Attack Pattern (ground, roof, left and right burners), Fan Movement Pattern,
## Refuel, Relocate and Block, and Shield Toss. Fuel Stacks (0 to max_fuel) turn the next Fire Attack or
## Fan Movement into its enhanced version. When the Boss is out of Fuel it refuels, which leaves it
## without a shield for a few seconds while workers try to add more stacks. A hit that interrupts it (below the
## top row) makes it escape up an air current without taking damage until it tops out.
##
## Behaviors are coroutines that wait on `_ticked`, which fires once per physics frame with the boss's
## slow-scaled delta. Every wait returns false once the boss has been defeated, which ends the behavior.

signal _ticked(dt: float)

enum Action { FIRE, FAN_MOVEMENT, RELOCATE_BLOCK, SHIELD_TOSS, REFUEL }
enum Motion { STAND, WALK_TO, WALK_DIR, SCRIPTED }
enum Shield { FRONT, UP, NONE }
## Heights of the platform rows, from the top of the room down.
enum Tier { TOP, MIDDLE, LOW, FLOOR }
enum Burner { GROUND, ROOF, LEFT, RIGHT }
## Which part of the Shield Toss the Toss animation is showing.
enum TossPose { NONE, WINDUP, RELEASE }

const WORKER_SCENE := preload("res://Scenes/BaseGame/Characters/Bosses/RefuelWorker.tscn")
const TOSS_SCENE := preload("res://Scenes/BaseGame/Objects/Bosses/BossShieldToss.tscn")
const UPDRAFT_SCENE := preload("res://Scenes/BaseGame/Objects/Interactables/Updraft.tscn")
const ANCHOR_NAMES: Array[String] = [
	"Fan1", "Fan2", "Updraft1", "Updraft2",
	"DLplatform", "DRplatform", "Cplatform", "ULplatform", "URplatform",
]
## Uses the Guardian form's sprite frames and plays the same animations at the same speed as the player form.
const KITE_SHIELD_FRAMES := preload("res://Assets/Player/Guardian/GuardianKiteShield.tres")
## The sheet drawn while the shield is not in the boss's hands.
const NO_SHIELD_FRAMES := preload("res://Assets/Player/Guardian/GuardianNoShield.tres")
const IDLE_ANIMATION := &"Idle"
const WALK_ANIMATION := &"Walking"
const WALK_NO_SHIELD_ANIMATION := &"Walking No Shield"
const BLOCK_ANIMATION := &"Block"
const OVERHEAD_ANIMATION := &"Overhead"
const OVERHEAD_WALK_ANIMATION := &"Overhead Walk"
const TOSS_ANIMATION := &"Toss"
const HURT_ANIMATION := &"Hurt"
# The Toss animation holds in frame 3 while the shield is wound up and releases in frames 4 and 5.
const TOSS_HOLD_FRAME := 3
const TOSS_RELEASE_START_FRAME := 4
const TOSS_RELEASE_FRAME_COUNT := 2
const SHIELD_FRONT_OFFSET := Vector2(9.0, -2.0)
const BLOCK_OFFSET := Vector2(10.0, -2.0)
const SHIELD_FLASH := Color(2.0, 2.0, 2.0)
const SHIELD_FLASH_TIME := 0.15
const ARRIVE_DISTANCE := 2.0
const NO_ACTION := -1
## Margin between the boss's center and the side walls of its room.
const WALL_MARGIN := 4.0
const WALK_TIMEOUT := 10.0
const EDGE_PROBE_X := 5.0
const EDGE_PROBE_DEPTH := 14.0
const AIR_CURRENT_PADDING := 10.0
const WORKER_SPAWN_MARGIN := 24.0
const WORKER_FEET_OFFSET := 5.0
const REFUEL_MAX_TIME := 10.0
## Time the flames of a burst need to finish after the last thrower is lit (warning, burn and retract).
const FIRE_TAIL := 0.6

@export_group("Movement")
@export var walk_speed := 45.0
## Speed of the glide from the top of an air current down to a top platform.
@export var glide_speed := 26.0
## Seconds after arriving on a platform before the boss turns toward the player.
@export var face_player_delay := 0.4
## Seconds an air current takes to carry the boss up to the Updraft marker.
@export var lift_time := 1.0
@export_group("Fire")
## Flame lengths are in FireThrower tiles (8 px).
@export var ground_burner_tiles := 3
@export var ground_burner_enhanced_tiles := 6
@export var roof_burner_tiles := 8
@export var side_burner_tiles := 10
## Reaches far enough to hit the entire Cplatform.
@export var side_burner_enhanced_tiles := 14
## The Top Middle burner that blocks off the Cplatform.
@export var top_middle_tiles := 12
@export var fire_interval := 0.07
## Seconds the boss announces a Fire Attack Pattern (summoning the flames, or guarding itself for a roof burner) before the flames start.
@export var fire_windup := 0.8
## Extra pause after a Fire Attack before the boss picks its next action.
@export var fire_recovery_time := 2.0
## Number of actions after a Fire Attack that can't be another one (movement and Shield Tosses instead).
@export_range(0, 5, 1) var quiet_actions_after_fire := 2
@export var fire_burn_time := 1.1
@export_group("Fuel")
@export_range(1, 10, 1) var max_fuel := 3
@export_range(0, 10, 1) var starting_fuel := 0
## Fire and Fan patterns the boss does before it first refuels, even with no Fuel.
@export_range(0, 10, 1) var opening_patterns := 2
@export var worker_spawn_delay := 1.0
## Seconds the boss stays defenseless while refueling. It lasts longer while a worker is still working.
@export var refuel_vulnerable_time := 3.0
@export_group("Fan")
@export var fan_windup := 0.8
@export var air_current_duration := 3.0
## When the boss is within this many pixels of a Fan anchor it usually picks that Fan instead of the far one.
@export var near_fan_distance := 56.0
@export_range(0.0, 1.0, 0.05) var near_fan_chance := 0.85
@export_group("Block and Toss")
@export var block_hold_time := 2.5
@export var toss_windup := 0.7
## How far the shield flies, straight ahead, before it turns around (the same as the player's Shield Toss).
@export var toss_distance := 88.0
@export_group("Knockback")
## A hit barely moves the boss so it can't be pushed out of the room.
@export var knockback_tiles := 0.25
@export var knockback_speed := 90.0
## Seconds the boss shows its hurt pose after a hit.
@export var hurt_pose_time := 0.4
## Seconds the boss faces the player with its shield up after being hit.
@export var hit_guard_time := 1.0
@export_group("")

@onready var block_shape: CollisionShape2D = $BlockBody/CollisionShape2D
## Stops the flames of the roof burner above the boss's head while it holds its shield overhead.
@onready var roof_shape: CollisionShape2D = $RoofShield/CollisionShape2D

var facing := 1.0
var fuel := 0
var _room: BossFireRoom
var _anchors := {}
var _center_x := 0.0
var _motion := Motion.STAND
var _walk_x := 0.0
var _walk_dir := 1.0
var _shield := Shield.FRONT
## Bumped when a hit interrupts the boss; waits and walks that started earlier stop (return false).
var _serial := 0
var _hit_pending := false
var _quiet_actions := 0
var _action := NO_ACTION
var _min_x := -INF
var _max_x := INF
## Number of TopWall sweeps burning right now; the boss holds its shield overhead for all of them.
var _roof_fire := 0
var _shove_time := 0.0
var _shove_dir := 1.0
var _pattern_count := 0
var _pending_block := false
var _force_ground := false
var _settled := false
var _zone: Updraft
var _toss: Node
var _workers: Array[RefuelWorker] = []
var _shield_tween: Tween
var _toss_pose := TossPose.NONE
var _toss_pose_time := 0.0
## Seconds since the last hit, or -1 once the hurt pose is over.
var _hurt_elapsed := -1.0
## While true the boss takes no damage: from a hit that makes it escape on an air current until it tops out.
var _invincible := false
var _escaping := false
var _ascending := false
## Seconds each Toss animation takes while the boss summons (Fire Attack windup, Refuel), or 0 when it isn't.
var _summon_toss_time := 0.0
var _summon_time := 0.0

func _ready() -> void:
	super._ready()
	fuel = starting_fuel
	_set_facing(1.0)
	_set_shield(Shield.FRONT)

func _exit_tree() -> void:
	_clear_transients()

## Called by the BossFightTrigger before the intro dialogue: the boss turns its shield toward the player.
func prepare_intro(player: PlayerCharacter) -> void:
	if player != null:
		_set_facing(signf(player.get_center().x - global_position.x))
	_set_shield(Shield.FRONT)
	_update_animation(false)

func _on_combat_started() -> void:
	var room := RoomUtil.get_room(self) as BossFireRoom
	if room == null:
		push_error("%s needs to be placed in a Room whose root uses BossFireRoom.gd." % name)
		return
	_room = room
	for anchor_name in ANCHOR_NAMES:
		_anchors[anchor_name] = room.get_anchor(anchor_name)
	_center_x = (_anchor("Fan1").x + _anchor("Fan2").x) * 0.5
	var bounds := RoomUtil.get_room_bounds(room)
	if bounds.size.x > 0.0:
		_min_x = bounds.position.x + TILE_SIZE + WALL_MARGIN
		_max_x = bounds.end.x - TILE_SIZE - WALL_MARGIN
	_fight_loop()

func _behave(dt: float) -> void:
	# The side walls have doorways the boss could otherwise be pushed through.
	global_position.x = clampf(global_position.x, _min_x, _max_x)
	_tick_toss_pose(dt)
	_update_motion(dt)
	if is_defeated and not _settled and is_on_floor():
		_settled = true
		animated_sprite.pause()
		_enable_hack_interaction()
	_ticked.emit(dt)

# --- Hits ---

# Fire never hurts the boss, and the shield stops attacks from the side it covers.
func take_hit(source: Node = null) -> void:
	if source is FireThrower:
		return
	if _blocks(source):
		_flash_shield()
		return
	super.take_hit(source)

# A blocked projectile doesn't slow the boss either.
func take_damage(amount: int, source: Node = null) -> void:
	if _blocks(source):
		_flash_shield()
		return
	super.take_damage(amount, source)

# The boss can't be hurt while it escapes on an air current.
func _receive_damage(amount: int, source: Node) -> void:
	if _invincible:
		_flash_shield()
		return
	super._receive_damage(amount, source)

func _blocks(source: Node) -> bool:
	var attacker := source as Node2D
	if attacker == null:
		return false
	var point := attacker.global_position
	if attacker.has_method("get_center"):
		point = attacker.call("get_center")
	match _pose_shield():
		Shield.FRONT:
			return (point.x - global_position.x) * facing >= 0.0
		Shield.UP:
			return point.y < global_position.y - 4.0
	return false

func _flash_shield() -> void:
	if _shield_tween != null:
		_shield_tween.kill()
	animated_sprite.modulate = SHIELD_FLASH
	_shield_tween = create_tween()
	_shield_tween.tween_callback(_end_shield_flash).set_delay(SHIELD_FLASH_TIME)

func _end_shield_flash() -> void:
	animated_sprite.modulate = SLOWED_MODULATE if is_slowed() else Color.WHITE

# A hit shows the hurt pose and, unless the boss is already on the top row, interrupts what it is doing: it then
# escapes on an air current, invincible, instead of guarding (see _react_to_hit). A grounded boss also gets shoved
# back by the hit, unlike the airborne moves.
func _on_hurt(source: Node) -> void:
	_hurt_elapsed = 0.0
	if _action == Action.FIRE and _motion != Motion.SCRIPTED:
		# The Fire Pattern carries on uninterrupted; the retreat starts once it has finished (see _react_to_hit).
		_hit_pending = true
		_pending_block = false
		_escaping = _tier() != Tier.TOP
	elif _can_interrupt():
		_serial += 1
		_hit_pending = true
		_pending_block = false
		_escaping = _tier() != Tier.TOP
		_invincible = _escaping
		_refresh_contact()
	if _motion == Motion.SCRIPTED or not is_on_floor():
		return
	_shove_dir = _get_knockback_direction(source, -facing)
	_shove_time = knockback_tiles * TILE_SIZE / knockback_speed

# Refueling and the shield toss are the moments the boss is meant to be open, and the air current ride
# can't be stopped midway.
func _can_interrupt() -> bool:
	return _motion != Motion.SCRIPTED and _action != Action.REFUEL and _action != Action.SHIELD_TOSS

# The boss stops where it is (falling first if it is airborne) and can no longer be fought.
func _on_defeated() -> void:
	_end_scripted()
	_motion = Motion.STAND
	_shove_time = 0.0
	_hit_pending = false
	_escaping = false
	_invincible = false
	_ascending = false
	_refresh_contact()
	_end_summon()
	_hurt_elapsed = -1.0
	_set_block(false)
	_set_shield(Shield.NONE)
	_clear_transients()
	_toss_pose = TossPose.NONE
	_use_frames(NO_SHIELD_FRAMES)
	_pose(HURT_ANIMATION, 0)

# --- Fight loop and decisions ---

func _fight_loop() -> void:
	await _wait(0.6)
	while not is_defeated:
		if _hit_pending:
			await _react_to_hit()
			continue
		_action = _choose_action()
		match _action:
			Action.REFUEL:
				await _refuel()
			Action.FIRE:
				await _fire_attack()
			Action.RELOCATE_BLOCK:
				await _relocate_and_block()
			Action.SHIELD_TOSS:
				await _shield_toss()
			_:
				await _fan_movement()
		# After a burner the block comes first; the long pause follows the end of the whole combination.
		var recovering := (_action == Action.FIRE and not _pending_block) or _action == Action.RELOCATE_BLOCK
		var gap := fire_recovery_time if recovering else 0.4
		_action = NO_ACTION
		if not _hit_pending:
			await _wait(gap)

# After a hit the boss drops whatever it was doing. Unless it is on the top row it plays the hurt pose and then
# escapes up an air current, taking no damage until it has topped out. Otherwise it keeps facing the player
# with its shield up, so the player can't chain hits; hits during the guard restart it.
func _react_to_hit() -> void:
	_hit_pending = false
	_pending_block = false
	_motion = Motion.STAND
	_set_block(false)
	_end_summon()
	_set_shield(Shield.FRONT)
	if _escaping:
		_invincible = true
		_refresh_contact()
		_escaping = false
		if await _wait(hurt_pose_time):
			await _fan_movement()
		if not _hit_pending:
			_invincible = false
			_refresh_contact()
		return
	var guarded := 0.0
	while guarded < hit_guard_time:
		var player := RoomUtil.get_active_player(get_tree())
		if player != null:
			_set_facing(signf(player.get_center().x - global_position.x))
		var dt: float = await _ticked
		if is_defeated:
			return
		guarded = 0.0 if _hit_pending else guarded + dt
		_hit_pending = false

func _choose_action() -> int:
	var tier := _tier()
	if _pending_block:
		_pending_block = false
		if tier != Tier.FLOOR:
			return Action.RELOCATE_BLOCK
	if _refuel_due() and tier != Tier.TOP:
		return Action.REFUEL
	var action := _pick_action(tier, _quiet_actions <= 0)
	if action != Action.FIRE:
		_quiet_actions = maxi(_quiet_actions - 1, 0)
	return action

# `fire_allowed` is false for a few actions after a Fire Attack, which makes the boss move around or toss
# its shield in between.
func _pick_action(tier: int, fire_allowed: bool) -> int:
	match tier:
		Tier.TOP:
			return Action.FIRE if fire_allowed else Action.FAN_MOVEMENT
		Tier.MIDDLE, Tier.LOW:
			var player := RoomUtil.get_active_player(get_tree())
			var toss_chance := 0.5 if fire_allowed else 0.65
			if player != null and player.get_center().y > global_position.y + 12.0 and randf() < toss_chance:
				return Action.SHIELD_TOSS
			if not fire_allowed:
				return Action.FAN_MOVEMENT
			return Action.FAN_MOVEMENT if randf() < 0.65 else Action.FIRE
	return Action.FAN_MOVEMENT

func _refuel_due() -> bool:
	return fuel <= 0 and _pattern_count >= opening_patterns

# Spends a Fuel Stack if there is one. True means the pattern being started is the enhanced one.
func _use_fuel() -> bool:
	_pattern_count += 1
	if fuel > 0:
		fuel -= 1
		return true
	return false

# --- Fire Attack Pattern ---

func _fire_attack() -> void:
	var player := RoomUtil.get_active_player(get_tree())
	var tier := _tier()
	var burner := _choose_burner(player, tier)
	var serial := _serial
	_quiet_actions = quiet_actions_after_fire
	if burner == Burner.ROOF:
		# The boss guards itself with the shield overhead from the start, since the flames come down on its head.
		_set_shield(Shield.UP)
		if not await _wait(fire_windup):
			return
	else:
		# The startup leaves the boss open, with no shield up in any direction, while it summons the flames.
		_set_shield(Shield.NONE)
		_begin_summon(fire_windup * 0.5)
		var summoned := await _wait(fire_windup)
		_end_summon()
		if not summoned:
			return
	var enhanced := _use_fuel()
	player = RoomUtil.get_active_player(get_tree())
	var start_left := _far_side_is_left(player)
	if burner == Burner.ROOF:
		# Held overhead for as long as the flames burn.
		await _roof_burner(start_left, enhanced)
		if serial != _serial:
			return
		_force_ground = tier == Tier.TOP
		_set_shield(Shield.FRONT)
		return
	# The flames keep burning while the boss walks over to block the player's way (Relocate and Block).
	match burner:
		Burner.LEFT:
			_side_burner(true, enhanced)
		Burner.RIGHT:
			_side_burner(false, enhanced)
		_:
			_ground_burner(start_left, enhanced)
	_force_ground = false
	_pending_block = true

# A burner is picked to push the player off where they stand: up from the floor, down from the top
# platforms, away from the side they are on. After a top-platform roof burner the next one is the ground
# burner, so the boss doesn't stay up top using only the roof.
func _choose_burner(player: PlayerCharacter, tier: int) -> int:
	if player == null or (tier == Tier.TOP and _force_ground):
		return Burner.GROUND
	var player_tier := _tier_of_y(player.get_center().y)
	var weights := {Burner.GROUND: 2.0}
	if player_tier <= Tier.MIDDLE:
		weights[Burner.ROOF] = 1.5
	if player_tier <= Tier.LOW:
		weights[Burner.LEFT if player.get_center().x < _center_x else Burner.RIGHT] = 1.5
	return _pick_weighted(weights)

func _ground_burner(start_left: bool, enhanced: bool) -> void:
	_face_side(start_left)
	_set_shield(Shield.FRONT)
	await _ground_flames(start_left, enhanced)

func _ground_flames(start_left: bool, enhanced: bool) -> bool:
	var tiles := ground_burner_enhanced_tiles if enhanced else ground_burner_tiles
	return await _sweep(_room.get_throwers("BottomWall"), tiles, start_left)

# The roof burner is held with the shield overhead. Enhanced sweeps back the other way as well.
func _roof_burner(start_left: bool, enhanced: bool) -> void:
	_set_shield(Shield.UP)
	var throwers := _room.get_throwers("TopWall")
	if not await _sweep_roof(throwers, roof_burner_tiles, start_left):
		return
	if enhanced:
		await _sweep_roof(throwers, roof_burner_tiles, not start_left)

func _side_burner(left: bool, enhanced: bool) -> void:
	_face_side(left)
	_set_shield(Shield.FRONT)
	await _side_flames(left, enhanced)

# The side walls don't reach the floor, so the bottom row on that side burns too.
func _side_flames(left: bool, enhanced: bool) -> bool:
	var floor_row := _room.get_throwers("BottomWall/LeftSection" if left else "BottomWall/RightSection")
	var floor_tiles := ground_burner_enhanced_tiles if enhanced else ground_burner_tiles
	_sweep(floor_row, floor_tiles, left)
	var tiles := side_burner_enhanced_tiles if enhanced else side_burner_tiles
	return await _sweep(_room.get_throwers("LeftWall" if left else "RightWall"), tiles, true)

# Lights the throwers one after another, left to right or the reverse (top to bottom for the walls),
# then waits for the last flames to burn out. False if the boss was defeated meanwhile.
func _sweep(throwers: Array[FireThrower], tiles: int, from_start: bool) -> bool:
	var ordered := throwers.duplicate()
	if not from_start:
		ordered.reverse()
	for thrower: FireThrower in ordered:
		thrower.ignite(tiles, fire_burn_time)
		if not await _wait(fire_interval):
			return false
	return await _wait(fire_burn_time + FIRE_TAIL)

func _sweep_roof(throwers: Array[FireThrower], tiles: int, from_start: bool) -> bool:
	_roof_fire += 1
	_place_shield()
	var finished := await _sweep(throwers, tiles, from_start)
	_roof_fire -= 1
	_place_shield()
	return finished

# --- Fan Movement Pattern ---

func _fan_movement() -> void:
	var player := RoomUtil.get_active_player(get_tree())
	var enhanced := _use_fuel()
	var fan_left := _fan_is_left(player)
	var fan := _anchor("Fan1" if fan_left else "Fan2")
	var updraft := _anchor("Updraft1" if fan_left else "Updraft2")
	if not await _travel_to_fan(fan.x):
		return
	_face_side(not fan_left)
	_set_shield(Shield.UP)
	if not await _wait(fan_windup):
		return

	_spawn_air_current(fan, updraft)
	_begin_scripted()
	_ascending = true
	_refresh_contact()
	var lift_speed := absf(updraft.y - global_position.y) / maxf(lift_time, 0.01)
	var topped_out := await _move_scripted_to(Vector2(fan.x, updraft.y), lift_speed)
	# Both the escape's invincibility and the boss's hitbox end once it reaches the top of the air current.
	_ascending = false
	_invincible = false
	_refresh_contact()
	if not topped_out:
		return

	var land_left := _landing_is_left(RoomUtil.get_active_player(get_tree()), fan_left)
	_fan_fire(fan_left, land_left, enhanced)
	if not await _move_scripted_to(_anchor("ULplatform" if land_left else "URplatform"), glide_speed):
		return
	_end_scripted()
	_set_shield(Shield.FRONT)
	if await _wait_for_floor():
		await _face_player_soon()

# The ground burner starts on the side of the air current. With Fuel there is a second pattern: the Top
# Middle burner when the boss lands on the same side, otherwise the burner of the side it is leaving.
func _fan_fire(fan_left: bool, land_left: bool, enhanced: bool) -> void:
	if not await _ground_flames(fan_left, enhanced) or not enhanced:
		return
	if land_left == fan_left:
		await _sweep_roof(_room.get_throwers("TopWall/MiddleSection"), top_middle_tiles, true)
	else:
		await _side_flames(fan_left, true)

func _spawn_air_current(fan: Vector2, updraft: Vector2) -> void:
	var top := updraft.y - AIR_CURRENT_PADDING
	var bottom := fan.y + AIR_CURRENT_PADDING
	# Only the gust of a Chapter 5 Updraft: no vent, and it doesn't act on the player.
	var gust := UPDRAFT_SCENE.instantiate() as Updraft
	gust.gust_only = true
	gust.gust_length = bottom - top
	gust.z_index = 1
	_room.add_child(gust)
	gust.global_position = Vector2(fan.x, bottom + Updraft.TILE_SIZE / 2.0)
	_zone = gust
	_expire_air_current(gust)

func _expire_air_current(zone: Updraft) -> void:
	# Not tied to the interrupt counter: the current ends on time even if a hit interrupts the boss.
	var remaining := air_current_duration
	while remaining > 0.0 and not is_defeated:
		remaining -= await _ticked
	if is_instance_valid(zone):
		zone.queue_free()

# Walks and drops down the platforms toward the fan. Moving toward the fan's side always leads down:
# each platform's far edge drops onto the next one below, or onto the floor.
func _travel_to_fan(fan_x: float) -> bool:
	for _step in 6:
		if _tier() == Tier.FLOOR:
			return await _walk_to_x(fan_x)
		var direction := signf(fan_x - global_position.x)
		if not await _walk_off_edge(direction if direction != 0.0 else -facing):
			return false
	return not is_defeated

# A boss that has just arrived somewhere (not for a block) turns to the player after a moment, so the
# player has to jump over it to attack from behind.
func _face_player_soon() -> bool:
	if not await _wait(face_player_delay):
		return false
	var player := RoomUtil.get_active_player(get_tree())
	if player != null and _motion == Motion.STAND:
		_set_facing(signf(player.get_center().x - global_position.x))
	return true

func _fan_is_left(player: PlayerCharacter) -> bool:
	var near_fan_left := global_position.x < _center_x
	var nearest := absf(global_position.x - _anchor("Fan1" if near_fan_left else "Fan2").x)
	if nearest <= near_fan_distance and randf() < near_fan_chance:
		return near_fan_left
	if player == null:
		return randf() < 0.5
	var away_from_player := player.get_center().x >= _center_x
	return away_from_player if randf() < 0.8 else not away_from_player

func _landing_is_left(player: PlayerCharacter, fan_left: bool) -> bool:
	if randf() < 0.35:
		return fan_left
	return _far_side_is_left(player)

# --- Relocate and Block, Shield Toss ---

# Right after a ground, left or right burner starts: from a top platform the boss drops to the platform
# below; from any other platform it stays put. Then it walks to the edge facing the player and holds the
# shield there as a wall the player can't pass.
func _relocate_and_block() -> void:
	var tier := _tier()
	if tier == Tier.FLOOR:
		return
	var player := RoomUtil.get_active_player(get_tree())
	var inward := signf(_center_x - global_position.x)
	_set_shield(Shield.FRONT)
	if tier == Tier.TOP:
		if not await _walk_off_edge(inward if inward != 0.0 else -facing):
			return
		if _tier() != Tier.MIDDLE:
			return
	var toward := inward
	player = RoomUtil.get_active_player(get_tree())
	if player != null:
		toward = signf(player.get_center().x - global_position.x)
	if toward == 0.0:
		toward = inward
	if not await _walk_to_edge(toward):
		return
	_set_block(true)
	var held := await _wait(block_hold_time)
	_set_block(false)
	if not held:
		return

# Throws the shield toward where the player stands, with the shield kept flat like the player's Shield Toss,
# leaving the boss without a shield until it comes back.
func _shield_toss() -> void:
	var player := RoomUtil.get_active_player(get_tree())
	var direction := signf(player.get_center().x - global_position.x) if player != null else facing
	if direction == 0.0:
		direction = facing
	_set_facing(direction)
	_set_shield(Shield.FRONT)
	_toss_pose = TossPose.WINDUP
	_toss_pose_time = 0.0
	if not await _wait(toss_windup):
		_toss_pose = TossPose.NONE
		return
	var toss := TOSS_SCENE.instantiate() as Node2D
	_room.add_child(toss)
	toss.global_position = global_position + Vector2(SHIELD_FRONT_OFFSET.x * facing, SHIELD_FRONT_OFFSET.y)
	var aim := Vector2(facing, 0.0)
	player = RoomUtil.get_active_player(get_tree())
	if player != null:
		var to_player := player.get_center() - toss.global_position
		# Only aims forward, so the shield never flies back through the boss.
		if not to_player.is_zero_approx() and to_player.x * facing >= 0.0:
			aim = to_player.normalized()
	toss.call("launch", self, aim * toss_distance)
	_toss = toss
	_toss_pose = TossPose.RELEASE
	_toss_pose_time = 0.0
	_set_shield(Shield.NONE)
	await Signal(toss, "tree_exited")
	_toss = null
	if not is_defeated:
		_set_shield(Shield.FRONT)

# The boss drops its shield for a long animation: it summons at double the speed of a Fire Attack's windup, in a loop,
# and is open the whole time. Workers arrive from off screen after a moment and each adds a Fuel Stack if it lives
# to the end of its work. The boss always gets one stack.
func _refuel() -> void:
	_set_shield(Shield.NONE)
	_begin_summon(fire_windup * 0.25)
	if not await _wait(worker_spawn_delay):
		_end_summon()
		return
	_spawn_workers()
	var elapsed := worker_spawn_delay
	while elapsed < REFUEL_MAX_TIME:
		var dt: float = await _ticked
		if is_defeated:
			return
		elapsed += dt
		if elapsed >= refuel_vulnerable_time and _workers.is_empty():
			break
	for worker in _workers:
		if is_instance_valid(worker):
			worker.queue_free()
	_workers.clear()
	fuel = mini(fuel + 1, max_fuel)
	_end_summon()
	_set_shield(Shield.FRONT)

# One worker per side, walking into the doorway tile that is sealed for the fight.
func _spawn_workers() -> void:
	var bounds := RoomUtil.get_room_bounds(_room)
	var openings := RoomUtil.get_open_edge_tiles(_room)
	for side in [-1.0, 1.0]:
		var entrance := Rect2()
		for tile in openings:
			var on_side := tile.position.x <= bounds.position.x + 1.0 if side < 0.0 else tile.end.x >= bounds.end.x - 1.0
			if on_side and (entrance.size == Vector2.ZERO or tile.position.y > entrance.position.y):
				entrance = tile
		if entrance.size == Vector2.ZERO:
			continue
		var worker := WORKER_SCENE.instantiate() as RefuelWorker
		_room.add_child(worker)
		var spawn_x := bounds.position.x - WORKER_SPAWN_MARGIN if side < 0.0 else bounds.end.x + WORKER_SPAWN_MARGIN
		worker.global_position = Vector2(spawn_x, entrance.end.y - WORKER_FEET_OFFSET)
		worker.setup(entrance.get_center().x)
		worker.finished.connect(_on_worker_finished)
		_workers.append(worker)

func _on_worker_finished(worker: RefuelWorker, refueled: bool) -> void:
	_workers.erase(worker)
	if refueled:
		fuel = mini(fuel + 1, max_fuel)

# --- Movement primitives ---

func _wait(seconds: float) -> bool:
	var serial := _serial
	var remaining := seconds
	while remaining > 0.0:
		var dt: float = await _ticked
		if is_defeated or serial != _serial:
			return false
		remaining -= dt
	return not is_defeated

func _wait_for_floor() -> bool:
	var serial := _serial
	for _frame in 600:
		if is_on_floor():
			return true
		await _ticked
		if is_defeated or serial != _serial:
			return false
	return true

func _update_motion(dt: float) -> void:
	var velocity_x := 0.0
	match _motion:
		Motion.WALK_TO:
			var offset := _walk_x - global_position.x
			if absf(offset) > ARRIVE_DISTANCE:
				_set_facing(signf(offset))
				velocity_x = facing * walk_speed
		Motion.WALK_DIR:
			velocity_x = _walk_dir * walk_speed
		Motion.SCRIPTED:
			logical_velocity = Vector2.ZERO
			_update_animation(false)
			return
	if _shove_time > 0.0:
		velocity_x = _shove_dir * knockback_speed
		_shove_time -= dt
	logical_velocity.x = velocity_x
	_update_animation(velocity_x != 0.0)

func _walk_to_x(target_x: float) -> bool:
	var serial := _serial
	_walk_x = target_x
	_motion = Motion.WALK_TO
	var elapsed := 0.0
	while elapsed < WALK_TIMEOUT:
		var dt: float = await _ticked
		if is_defeated or serial != _serial:
			return false
		elapsed += dt
		if absf(target_x - global_position.x) <= ARRIVE_DISTANCE:
			break
	_motion = Motion.STAND
	return true

# Walks until the boss has stepped off a platform and landed again.
func _walk_off_edge(direction: float) -> bool:
	var serial := _serial
	_set_facing(direction)
	_walk_dir = direction
	_motion = Motion.WALK_DIR
	var grounded := false
	var fell := false
	var elapsed := 0.0
	while elapsed < WALK_TIMEOUT:
		var dt: float = await _ticked
		if is_defeated or serial != _serial:
			return false
		elapsed += dt
		if is_on_floor():
			if fell:
				break
			grounded = true
		elif grounded:
			fell = true
	_motion = Motion.STAND
	return true

func _walk_to_edge(direction: float) -> bool:
	var serial := _serial
	_set_facing(direction)
	_walk_dir = direction
	_motion = Motion.WALK_DIR
	var elapsed := 0.0
	while elapsed < WALK_TIMEOUT and not _edge_ahead(direction) and not is_on_wall():
		var dt: float = await _ticked
		if is_defeated or serial != _serial:
			return false
		elapsed += dt
	_motion = Motion.STAND
	return true

func _edge_ahead(direction: float) -> bool:
	var from := global_position + Vector2(direction * EDGE_PROBE_X, 0.0)
	var query := PhysicsRayQueryParameters2D.create(
		from,
		from + Vector2(0.0, EDGE_PROBE_DEPTH),
		1 << (TERRAIN_COLLISION_LAYER - 1),
	)
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()

# Scripted motion (air currents) ignores terrain and gravity and moves the boss directly.
func _begin_scripted() -> void:
	_motion = Motion.SCRIPTED
	gravity_multiplier = 0.0
	collision_mask = 0
	logical_velocity = Vector2.ZERO

func _end_scripted() -> void:
	if _motion != Motion.SCRIPTED:
		return
	_motion = Motion.STAND
	gravity_multiplier = 1.0
	set_collision_mask_value(TERRAIN_COLLISION_LAYER, true)
	set_collision_mask_value(ONE_WAY_PLATFORM_COLLISION_LAYER, true)

func _move_scripted_to(target: Vector2, speed: float) -> bool:
	while true:
		var dt: float = await _ticked
		if is_defeated:
			return false
		var to_target := target - global_position
		var step := speed * dt
		if to_target.length() <= step:
			global_position = target
			return true
		global_position += to_target.normalized() * step
	return true

# --- Geometry ---

func _anchor(anchor_name: String) -> Vector2:
	return _anchors[anchor_name]

func _tier() -> Tier:
	return _tier_of_y(global_position.y)

func _tier_of_y(y: float) -> Tier:
	if y < _anchor("ULplatform").y + TILE_SIZE:
		return Tier.TOP
	if y < _anchor("Cplatform").y + TILE_SIZE:
		return Tier.MIDDLE
	if y < _anchor("DLplatform").y + TILE_SIZE:
		return Tier.LOW
	return Tier.FLOOR

# Fire starts on the side farther from the player.
func _far_side_is_left(player: PlayerCharacter) -> bool:
	if player == null:
		return randf() < 0.5
	return player.get_center().x >= _center_x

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

# --- Pose ---

func _face_side(left: bool) -> void:
	_set_facing(-1.0 if left else 1.0)

func _set_facing(direction: float) -> void:
	if direction == 0.0:
		return
	facing = direction
	animated_sprite.flip_h = facing < 0.0
	_place_shield()

func _set_shield(mode: Shield) -> void:
	_shield = mode
	_place_shield()

# The shield that is actually shown: overhead while TopWall flames burn, unless the shield is gone.
func _pose_shield() -> Shield:
	if _roof_fire > 0 and _shield != Shield.NONE:
		return Shield.UP
	return _shield

func _place_shield() -> void:
	$BlockBody.position = Vector2(BLOCK_OFFSET.x * facing, BLOCK_OFFSET.y)
	# The overhead shield only stops flames while the roof burner burns (and the shield isn't gone).
	roof_shape.set_deferred("disabled", _roof_fire <= 0 or _shield == Shield.NONE)

# The raised shield becomes a wall the player can't walk through.
func _set_block(active: bool) -> void:
	block_shape.set_deferred("disabled", not active)
	if active:
		_set_shield(Shield.FRONT)

# The boss only hurts the player on contact while it is rising on an air current, escaping or not.
func _refresh_contact() -> void:
	var active := (_invincible or _ascending) and not is_defeated
	contact_damage = active
	contact_hitbox.set_deferred("monitoring", active)

# Summoning plays the Shield Toss animation without the shield, once in each direction, then again for as long as
# it lasts. Each play takes `toss_seconds`.
func _begin_summon(toss_seconds: float) -> void:
	_summon_toss_time = maxf(toss_seconds, 0.01)
	_summon_time = 0.0

func _end_summon() -> void:
	if _summon_toss_time <= 0.0:
		return
	_summon_toss_time = 0.0
	animated_sprite.flip_h = facing < 0.0

func _pose_summon() -> void:
	_use_frames(NO_SHIELD_FRAMES)
	var cycle_time := fmod(_summon_time, _summon_toss_time * 2.0)
	var turned := cycle_time >= _summon_toss_time
	animated_sprite.flip_h = (facing < 0.0) != turned
	var play_time := cycle_time - (_summon_toss_time if turned else 0.0)
	var toss_length := _get_animation_length(NO_SHIELD_FRAMES, TOSS_ANIMATION)
	var last_frame := NO_SHIELD_FRAMES.get_frame_count(TOSS_ANIMATION) - 1
	_pose_timed(TOSS_ANIMATION, 0, last_frame, play_time * toss_length / _summon_toss_time)

func _get_animation_length(frames: SpriteFrames, animation: StringName) -> float:
	var duration := 0.0
	for index in frames.get_frame_count(animation):
		duration += frames.get_frame_duration(animation, index)
	return duration / frames.get_animation_speed(animation)

# Plays the Guardian form's animation for what the boss is doing. The shield is drawn by the sprite sheet, so the
# sheet without a shield is used whenever the shield is gone or thrown.
func _update_animation(moving: bool) -> void:
	if is_defeated:
		return
	var pose := _pose_shield()
	_use_frames(NO_SHIELD_FRAMES if pose == Shield.NONE else KITE_SHIELD_FRAMES)
	if _hurt_elapsed >= 0.0:
		animated_sprite.flip_h = facing < 0.0
		_pose(HURT_ANIMATION, 0)
		return
	if _summon_toss_time > 0.0:
		_pose_summon()
		return
	if _toss_pose == TossPose.WINDUP:
		_pose_timed(TOSS_ANIMATION, 0, TOSS_HOLD_FRAME, _toss_pose_time)
		return
	if _toss_pose == TossPose.RELEASE:
		var last_frame := TOSS_RELEASE_START_FRAME + TOSS_RELEASE_FRAME_COUNT - 1
		_pose_timed(TOSS_ANIMATION, TOSS_RELEASE_START_FRAME, last_frame, _toss_pose_time)
		return
	var wanted := IDLE_ANIMATION
	match pose:
		Shield.UP:
			wanted = OVERHEAD_WALK_ANIMATION if moving else OVERHEAD_ANIMATION
		Shield.FRONT:
			wanted = WALK_ANIMATION if moving else BLOCK_ANIMATION
		Shield.NONE:
			wanted = WALK_NO_SHIELD_ANIMATION if moving else IDLE_ANIMATION
	_loop_animation(wanted)

# Swaps the sprite sheet but keeps the current animation going: all the Guardian sheets share their animations.
func _use_frames(frames: SpriteFrames) -> void:
	if animated_sprite.sprite_frames == frames:
		return
	var animation := animated_sprite.animation
	var frame := animated_sprite.frame
	var progress := animated_sprite.frame_progress
	var playing := animated_sprite.is_playing()
	animated_sprite.sprite_frames = frames
	animated_sprite.animation = animation
	animated_sprite.set_frame_and_progress(frame, progress)
	if playing:
		animated_sprite.play(animation)

# The release is over once its frames have played; the toss itself keeps flying.
func _tick_toss_pose(dt: float) -> void:
	_toss_pose_time += dt
	_summon_time += dt
	if _hurt_elapsed >= 0.0:
		_hurt_elapsed += dt
		if _hurt_elapsed >= hurt_pose_time:
			_hurt_elapsed = -1.0
	if _toss_pose == TossPose.RELEASE:
		var release_time := TOSS_RELEASE_FRAME_COUNT / NO_SHIELD_FRAMES.get_animation_speed(TOSS_ANIMATION)
		if _toss_pose_time >= release_time:
			_toss_pose = TossPose.NONE

func _clear_transients() -> void:
	if is_instance_valid(_zone):
		_zone.queue_free()
	if is_instance_valid(_toss):
		_toss.queue_free()
	for worker in _workers:
		if is_instance_valid(worker):
			worker.queue_free()
	_workers.clear()
