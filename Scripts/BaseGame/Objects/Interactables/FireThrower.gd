@tool
class_name FireThrower
extends Node2D

const TILE_SIZE := 8
const TILESET_TEXTURE := preload("res://Assets/Tilemaps/Objects/Firethrower2.png")
# The thrower cycles through these while it charges up (and stays on the last one while firing).
const THROWER_ATLAS_COORDS: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)]
# The flame tip (last tile of the flames) and the body tiles each alternate between two tiles.
const HEAD_ATLAS_COORDS: Array[Vector2i] = [Vector2i(0, 1), Vector2i(1, 1)]
const BODY_ATLAS_COORDS: Array[Vector2i] = [Vector2i(2, 1), Vector2i(3, 1)]
const FIRE_FRAME_TIME := 0.1  # how long each flame tile stays before switching to its alternate
const FLAME_WIDTH := TILE_SIZE - 2.0  # a little narrower than a tile so flames don't snag on side walls
const MUZZLE_DISTANCE := TILE_SIZE / 2.0  # thrower center to its north edge
const OVERHEAT_TINT := Color(1.0, 0.1, 0.05)
const HEAT_COOL_RATE := 0.5  # heat lost per second once the flames are done
const SMOKE_START_HEAT := 0.3
const DEFAULT_STEAM_SOUND := "res://Audio/SFX/Steam.wav"

signal body_burned(body: Node2D)

# IDLE -> WARNING (thrower charges up) -> EXTENDING (flames shoot out)
# -> HOLDING (fully out) -> RETRACTING when max_burn_time runs out. Once triggered the
# whole cycle runs regardless of where the player goes. (With max_burn_time 0 the flames
# instead retract once nobody has been in reach for retract_delay.)
# Overheating ends in COOLDOWN, which resets the heat before it can warn again.
enum State { IDLE, WARNING, EXTENDING, HOLDING, RETRACTING, COOLDOWN }
## What an active linked Switch does to this thrower.
enum SwitchMode {
	ALWAYS_ON_WHILE_ACTIVE,  # the flames stay out at full length, ignoring the player and overheating
	ALWAYS_OFF_WHILE_ACTIVE,  # the flames retract and the thrower ignores the player
}

# The origin is the center of the thrower tile so rotating the node swings the
# flames around it. The flames leave the top (north) of the thrower at rotation 0;
# use the editor rotate tool (or set rotation_degrees) to aim it.
## How many tiles of fire are shot out. This is also how close a player has to be to set it off.
@export_range(1, 32) var flame_length_tiles: int = 4:
	set(value):
		flame_length_tiles = value
		if is_node_ready() and Engine.is_editor_hint():
			_update_hitbox(value * TILE_SIZE)
		queue_redraw()
## How fast the flames shoot out and retract, in tiles per second.
@export_range(0.5, 64.0, 0.5, "suffix:tiles/s") var flame_speed := 16.0
## How long the thrower charges up (cycling through its frames) before the flames shoot out.
@export_range(0.0, 3.0, 0.05, "suffix:s") var warning_time := 0.3
## Only used when max_burn_time is 0: once the flames are fully out, how long no player can be in reach before they retract.
@export_range(0.0, 5.0, 0.05, "suffix:s") var retract_delay := 0.5
## How long the flames burn once triggered. A trigger always runs the whole cycle (warning, burn, retract, cooldown) however far the player gets. 0 means no limit.
@export_range(0.0, 30.0, 0.1, "suffix:s") var max_burn_time := 3.0
## After overheating, how long the thrower cools down (heat resets, it can't trigger) before it can warn again.
@export_range(0.0, 30.0, 0.1, "suffix:s") var cooldown_time := 1.0
## When on, the thrower ignores the player entirely and only fires when a script calls ignite() (boss rooms). The flame length then only comes from ignite().
@export var manual_trigger := false:
	set(value):
		manual_trigger = value
		if is_node_ready():
			_update_physics_processing()
## When on, the flames always reach their full length instead of being stopped by walls and platforms (boss rooms).
@export var pierce_terrain := false
## When on, the flames come out as soon as the level loads and stay out at full length, ignoring the player, overheating and linked switches.
@export var always_on := false:
	set(value):
		always_on = value
		if is_node_ready():
			_update_physics_processing()
## One rendered clip with three sections: the start, a middle that loops while the fire burns, and a release that plays when the flames retract.
@export var fire_sound: AudioStream
## Played when overheating forces the flames to retract. Defaults to res://Audio/SFX/Steam.wav when left empty.
@export var steam_sound: AudioStream
## Where the looping middle of fire_sound begins (end of the start section).
@export_range(0.0, 120.0, 0.01, "suffix:s") var sound_loop_start := 1.0
## Where the looping middle ends and the release begins (when the key is let go). Set to 0 for a clip with no release section.
@export_range(0.0, 120.0, 0.01, "suffix:s") var sound_loop_end := 8.4
@export_group("Switch Link")
## Switches with the same link ID control this thrower. Leave empty and the thrower works as normal.
@export var link_id: StringName = &""
## While a linked Switch is inactive the thrower works as normal.
@export var switch_mode := SwitchMode.ALWAYS_ON_WHILE_ACTIVE
@export_group("")

var _length := 0.0  # pixels of fire currently out, measured from the thrower's north edge
var _drawn_length := -1
var _state := State.IDLE
var _warn_elapsed := 0.0
var _away_elapsed := 0.0  # how long no player has been in reach while the flames are fully out
var _burn_elapsed := 0.0  # how long the flames have been out, for max_burn_time
var _cooldown_elapsed := 0.0
var _forced_retract := false  # retracting because of max_burn_time, so a nearby player doesn't cancel it
var _ignite_pending := false  # a manual_trigger thrower was told to fire
var _switches_pressed := 0
var _checkpoint_completed := false
var _was_forced_on := false
var _anim_time := 0.0
var _fire_step := 0  # increments every FIRE_FRAME_TIME, drives the flame tile modulation
var _thrower_frame := 0
var _heat := 0.0  # 0..1, how overheated the thrower is
var _smoke: CPUParticles2D
var _audio: AudioStreamPlayer2D
var _steam_audio: AudioStreamPlayer2D
var _sound_released := false
var _cast_shape := RectangleShape2D.new()
var _cast := PhysicsShapeQueryParameters2D.new()
var _hitbox_shape := RectangleShape2D.new()  # per instance, so each thrower's hitbox resizes on its own

@onready var _body: StaticBody2D = $Body
@onready var _hitbox: Area2D = $FlameHitbox
@onready var _hitbox_collision: CollisionShape2D = $FlameHitbox/CollisionShape2D

func _ready() -> void:
	_cast_shape.size = Vector2(FLAME_WIDTH, 0.5)
	_cast.shape = _cast_shape
	_cast.collision_mask = 3
	_hitbox_collision.shape = _hitbox_shape
	# In the editor the hitbox previews the full flame length.
	_update_hitbox(0.0 if not Engine.is_editor_hint() else flame_length_tiles * TILE_SIZE)
	if not Engine.is_editor_hint():
		if link_id != &"":
			add_to_group(Door.LINK_GROUP_PREFIX + link_id)
		_setup_smoke()
		_setup_audio()
		_update_physics_processing()

func _setup_audio() -> void:
	var steam := steam_sound
	if steam == null and ResourceLoader.exists(DEFAULT_STEAM_SOUND):
		steam = load(DEFAULT_STEAM_SOUND)
	if steam:
		_steam_audio = AudioStreamPlayer2D.new()
		_steam_audio.stream = steam
		_steam_audio.bus = &"SFX"
		_steam_audio.volume_db = SoundLevels.db(&"steam")
		add_child(_steam_audio)
	if fire_sound == null:
		return
	_audio = AudioStreamPlayer2D.new()
	_audio.stream = fire_sound
	_audio.bus = &"SFX"
	_audio.volume_db = SoundLevels.db(&"fire")
	# Without a release section the clip just restarts for as long as the flames are out.
	_audio.finished.connect(func() -> void:
		if not _has_release_section() and _state in [State.EXTENDING, State.HOLDING, State.RETRACTING]:
			_audio.play())
	add_child(_audio)

func _has_release_section() -> bool:
	return sound_loop_end > sound_loop_start and fire_sound.get_length() > sound_loop_end

# Start section plays once, the middle loops while the fire burns, and the
# release section (everything after sound_loop_end) plays when the flames retract.
func _update_sound_state(previous: State, value: State) -> void:
	match value:
		State.EXTENDING:
			if previous == State.RETRACTING and _sound_released:
				_audio.play(sound_loop_start)  # the player came back mid-retract
			else:
				_audio.play()
			_sound_released = false
		State.RETRACTING:
			if _has_release_section():
				_audio.play(sound_loop_end)
				_sound_released = true
		State.IDLE, State.COOLDOWN:
			if not _has_release_section():
				_audio.stop()

func _loop_sound() -> void:
	if _audio and _audio.playing and not _sound_released and _has_release_section() \
			and _audio.get_playback_position() >= sound_loop_end:
		_audio.play(sound_loop_start)

# Puffs of smoke that drift straight up in the world, whichever way the thrower faces.
func _setup_smoke() -> void:
	_smoke = CPUParticles2D.new()
	_smoke.emitting = false
	_smoke.amount = 12
	_smoke.lifetime = 1.2
	_smoke.local_coords = false
	_smoke.z_index = 1
	_smoke.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	_smoke.emission_sphere_radius = 2.0
	_smoke.direction = Vector2.UP
	_smoke.spread = 25.0
	_smoke.initial_velocity_min = 4.0
	_smoke.initial_velocity_max = 10.0
	_smoke.gravity = Vector2(0, -6)
	_smoke.scale_amount_min = 2.0
	_smoke.scale_amount_max = 3.0
	var fade := Gradient.new()
	fade.set_color(0, Color(0.55, 0.55, 0.55, 0.8))
	fade.set_color(1, Color(0.25, 0.25, 0.25, 0.0))
	_smoke.color_ramp = fade
	add_child(_smoke)

func _current_thrower_frame() -> int:
	match _state:
		State.WARNING:
			var progress := 1.0 if warning_time <= 0.0 else _warn_elapsed / warning_time
			return clampi(int(progress * THROWER_ATLAS_COORDS.size()), 0, THROWER_ATLAS_COORDS.size() - 1)
		State.EXTENDING, State.HOLDING, State.RETRACTING:
			return THROWER_ATLAS_COORDS.size() - 1
	return 0

# Flame tiles alternate over time; neighboring body tiles are offset so they never match.
func _update_animation(delta: float) -> void:
	_anim_time += delta
	var step := int(_anim_time / FIRE_FRAME_TIME)
	var frame := _current_thrower_frame()
	var fire_changed := step != _fire_step and _drawn_length > 0
	_fire_step = step
	if fire_changed or frame != _thrower_frame:
		_thrower_frame = frame
		queue_redraw()

func _draw() -> void:
	var length := flame_length_tiles * TILE_SIZE if Engine.is_editor_hint() else maxi(_drawn_length, 0)
	var tile_count := ceili(length / float(TILE_SIZE))
	var thrower_tint := Color.WHITE.lerp(OVERHEAT_TINT, _heat)
	for i in tile_count:
		# The head is the last tile. It is cropped to the length that is actually burning, keeping the
		# part nearest the thrower, so a blocked flame is cut flush against the blocker.
		var coords: Vector2i
		if i == tile_count - 1:
			coords = HEAD_ATLAS_COORDS[_fire_step % HEAD_ATLAS_COORDS.size()]
		else:
			coords = BODY_ATLAS_COORDS[(_fire_step + i) % BODY_ATLAS_COORDS.size()]
		var shown := minf(TILE_SIZE, length - i * TILE_SIZE)
		var dest := Rect2(-TILE_SIZE / 2.0, -MUZZLE_DISTANCE - i * TILE_SIZE - shown, TILE_SIZE, shown)
		var src := Rect2(Vector2(coords * TILE_SIZE) + Vector2(0, TILE_SIZE - shown), Vector2(TILE_SIZE, shown))
		draw_texture_rect_region(TILESET_TEXTURE, dest, src)
	var thrower_src := Rect2(Vector2(THROWER_ATLAS_COORDS[_thrower_frame] * TILE_SIZE), Vector2(TILE_SIZE, TILE_SIZE))
	draw_texture_rect_region(TILESET_TEXTURE, Rect2(-TILE_SIZE / 2.0, -TILE_SIZE / 2.0, TILE_SIZE, TILE_SIZE), thrower_src, thrower_tint)
	if Engine.is_editor_hint():
		var radius := _trigger_radius()
		var edge := asin(minf(MUZZLE_DISTANCE / radius, 1.0))
		var half_width := sqrt(maxf(radius * radius - MUZZLE_DISTANCE * MUZZLE_DISTANCE, 0.0))
		var guide := Color(1.0, 0.4, 0.1, 0.35)
		draw_arc(Vector2.ZERO, radius, PI - edge, TAU + edge, 48, guide)
		draw_line(Vector2(-half_width, MUZZLE_DISTANCE), Vector2(half_width, MUZZLE_DISTANCE), guide)

# The flames' reach, measured from the center of the thrower.
func _trigger_radius() -> float:
	return (flame_length_tiles + 0.5) * TILE_SIZE

func _is_player_near() -> bool:
	var max_dist := _trigger_radius()
	for player in get_tree().get_nodes_in_group("player"):
		# A player's origin isn't at its body, so measure from its collision shape.
		var player_pos: Vector2 = player.get_center() if player.has_method("get_center") else player.global_position
		# Anything behind the thrower's south edge is out of its sight.
		if player is Node2D and to_local(player_pos).y <= MUZZLE_DISTANCE and player_pos.distance_to(global_position) <= max_dist:
			return true
	return false

func _flame_point(distance: float) -> Vector2:
	return global_position + Vector2.UP.rotated(global_rotation) * (MUZZLE_DISTANCE + distance)

# Characters burn instead of blocking the flame, so keep them out of the sweep, along with the thrower itself.
func _character_exclusions() -> Array[RID]:
	var rids: Array[RID] = [_body.get_rid()]
	for group in [&"player", &"enemy"]:
		for node in get_tree().get_nodes_in_group(group):
			if node is CollisionObject2D:
				rids.append(node.get_rid())
	return rids

# How far (in pixels) the flame can travel before a wall or the Guardian's shield stops it.
func _open_length(space: PhysicsDirectSpaceState2D) -> float:
	var max_length := float(flame_length_tiles * TILE_SIZE)
	# Boss-room flames pass through terrain, but still stop at the Guardian's raised shield (layer 1).
	_cast.collision_mask = 1 if pierce_terrain else 3
	_cast.exclude = _character_exclusions()
	_cast.transform = Transform2D(global_rotation, _flame_point(-_cast_shape.size.y / 2.0))
	_cast.motion = Vector2.UP.rotated(global_rotation) * max_length
	var fractions := space.cast_motion(_cast)
	if fractions.is_empty():
		return max_length
	return fractions[0] * max_length

func _update_hitbox(length: float) -> void:
	if _hitbox == null:
		return
	var active := length >= 1.0
	_hitbox_shape.size = Vector2(FLAME_WIDTH, maxf(length, 1.0))
	_hitbox_collision.position = Vector2(0, -MUZZLE_DISTANCE - maxf(length, 1.0) / 2.0)
	_hitbox_collision.set_deferred("disabled", not active)

# Everything inside the flame hitbox burns; the hitbox grows and shrinks with the visible flames.
func _burn_bodies(length: float) -> void:
	_update_hitbox(length)
	if length < 1.0:
		return
	for body in _hitbox.get_overlapping_bodies():
		if body is CharacterBody2D:
			if body is PlayerCharacter:
				var player := body as PlayerCharacter
				if player.replaying:
					continue
				var game := get_tree().get_first_node_in_group("game") as Game
				if game == null:
					push_error("%s burning a player requires a Game node." % name)
				elif player.try_take_hit(self) and not game.is_dying:
					player.start_burn_cooldown_effect(game.damage_cooldown)
			elif body.has_method("take_hit"):
				body.take_hit(self)
			body_burned.emit(body)

## For manual_trigger throwers: flashes the warning, then shoots flames `length_tiles` long that burn for
## `burn_time` seconds. Igniting a thrower that is already firing restarts its burn at the new length.
func ignite(length_tiles: int, burn_time: float) -> void:
	flame_length_tiles = length_tiles
	max_burn_time = burn_time
	if _state == State.IDLE:
		_ignite_pending = true
		_update_physics_processing()
	elif _state != State.WARNING:
		_burn_elapsed = 0.0
		_forced_retract = false
		_set_state(State.EXTENDING)

func _update_physics_processing() -> void:
	if Engine.is_editor_hint():
		return
	set_physics_process(not manual_trigger or _state != State.IDLE or _ignite_pending or _heat > 0.0 or _is_forced_on())

# Called by switches that share this thrower's link ID; the switch is active while any linked switch is pressed.
func set_switch_pressed(pressed: bool) -> void:
	_switches_pressed = maxi(_switches_pressed + (1 if pressed else -1), 0)
	if _is_forced_on():
		# Forcing the flames on also cuts through an overheat that is in progress.
		_forced_retract = false
		if _state == State.COOLDOWN:
			_set_state(State.IDLE)
	_update_physics_processing()

# Called by a Checkpoint with the same link ID once it is reached: the thrower then behaves as if a switch stays pressed.
func set_checkpoint_completed() -> void:
	if _checkpoint_completed:
		return
	_checkpoint_completed = true
	set_switch_pressed(true)

# Switches also drive manual_trigger throwers, which otherwise only fire when a script calls ignite().
func _is_forced_on() -> bool:
	return always_on or (_switches_pressed > 0 and switch_mode == SwitchMode.ALWAYS_ON_WHILE_ACTIVE)

func _is_forced_off() -> bool:
	return not always_on and _switches_pressed > 0 and switch_mode == SwitchMode.ALWAYS_OFF_WHILE_ACTIVE

func _set_state(value: State) -> void:
	if value != _state:
		var previous := _state
		_state = value
		queue_redraw()
		if _audio:
			_update_sound_state(previous, value)
		_update_physics_processing()

func _update_heat(delta: float) -> void:
	var target := 0.0
	if _state == State.RETRACTING and _forced_retract:
		target = 1.0
	elif max_burn_time > 0.0 and _state in [State.EXTENDING, State.HOLDING]:
		target = clampf(_burn_elapsed / max_burn_time, 0.0, 1.0)
	elif _state == State.RETRACTING:
		target = _heat
	# Heat follows the burn timer upward but cools off gradually once the flames are done.
	var rate := 10.0 if target > _heat else HEAT_COOL_RATE
	if _state == State.COOLDOWN:
		rate = 1.0 / maxf(cooldown_time, 0.01)
	var new_heat := move_toward(_heat, target, rate * delta)
	if roundi(new_heat * 32.0) != roundi(_heat * 32.0):
		queue_redraw()
	_heat = new_heat
	_smoke.emitting = _heat >= SMOKE_START_HEAT
	_smoke.global_rotation = 0.0

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_update_heat(delta)
	if manual_trigger and _state == State.IDLE and not _ignite_pending and _heat <= 0.0 and not _is_forced_on():
		set_physics_process(false)
		return
	_update_animation(delta)
	_loop_sound()
	if _state == State.COOLDOWN:
		_cooldown_elapsed += delta
		if _cooldown_elapsed >= cooldown_time:
			_forced_retract = false
			_set_state(State.IDLE)
		return
	var forced_on := _is_forced_on()
	var forced_off := _is_forced_off()
	var near := not forced_off and (forced_on or (not manual_trigger and _is_player_near()))
	if _was_forced_on and not forced_on and manual_trigger:
		# A boss-style thrower only fires on command, so letting go of the switch ends the flames.
		_forced_retract = false
		if _state == State.WARNING:
			_set_state(State.IDLE)
		elif _state in [State.EXTENDING, State.HOLDING]:
			_set_state(State.RETRACTING)
	_was_forced_on = forced_on
	if _state == State.IDLE:
		if not near and not _ignite_pending:
			return
		_ignite_pending = false
		_warn_elapsed = 0.0
		_set_state(State.WARNING)

	if _state == State.WARNING:
		if forced_off:
			_set_state(State.IDLE)
			return
		_warn_elapsed += delta
		if _warn_elapsed < warning_time:
			return
		_burn_elapsed = 0.0
		_forced_retract = false
		_set_state(State.EXTENDING)

	var space := get_world_2d().direct_space_state
	var open_length := _open_length(space)
	_length = minf(_length, open_length)
	var step := flame_speed * TILE_SIZE * delta
	if _state in [State.EXTENDING, State.HOLDING]:
		if forced_off:
			_set_state(State.RETRACTING)
		else:
			# While a switch holds the flames on, the burn timer never runs out.
			_burn_elapsed = 0.0 if forced_on else _burn_elapsed + delta
			if max_burn_time > 0.0 and _burn_elapsed >= max_burn_time:
				_forced_retract = true
				_set_state(State.RETRACTING)
				if _steam_audio:
					_steam_audio.play()
	match _state:
		State.EXTENDING:
			_length = move_toward(_length, open_length, step)
			if _length >= open_length:
				_away_elapsed = 0.0
				_set_state(State.HOLDING)
		State.HOLDING:
			# Follows the open length so the flames regrow if a shield is lowered.
			_length = move_toward(_length, open_length, step)
			if max_burn_time <= 0.0:
				_away_elapsed = 0.0 if near else _away_elapsed + delta
				if _away_elapsed >= retract_delay:
					_set_state(State.RETRACTING)
		State.RETRACTING:
			_length = move_toward(_length, 0.0, step)
			if near and not _forced_retract:
				_set_state(State.EXTENDING)
			elif _length <= 0.0:
				if _forced_retract and manual_trigger:
					# A boss decides when the next burst comes, so there is no overheat cooldown.
					_forced_retract = false
					flame_length_tiles = 0
					_set_state(State.IDLE)
				elif _forced_retract:
					_cooldown_elapsed = 0.0
					_set_state(State.COOLDOWN)
				else:
					_set_state(State.IDLE)
	_burn_bodies(_length)

	var pixels := roundi(_length)
	if pixels != _drawn_length:
		_drawn_length = pixels
		queue_redraw()
