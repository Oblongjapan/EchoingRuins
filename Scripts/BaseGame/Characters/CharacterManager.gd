extends Node2D

## Emitted when the active character or the loadout changes (shapeshifting, debug loadout edits).
signal character_changed(loadout: Array[String], active_id: String)
## Emitted when a Time Shift recording is saved or replaced, with the ids of the Characters that have one saved.
signal recordings_changed(recorded_ids: Array[String])
## Emitted every frame the right shift button is held, from 0 to 1 as the Shift Order menu gets close. 0 means cleared.
signal shift_hold_progress(progress: float)
## Emitted when the shift button is tapped, just before the characters switch.
signal shift_tapped

const MAX_LOADOUT_SIZE := 3
const CAMERA_OFFSET := Vector2(52, 79)
const ALIEN_ID := "alien"
const SCOUT_ID := "scout"
const WARRIOR_ID := "warrior"
const GUARDIAN_ID := "guardian"
const TIME_SHIFT_SECONDS := 5.0
## How long a form that was tagged out stays on screen, vulnerable, in the Better Way fight.
const TAG_OUT_SECONDS := 3.0
## How long the right shift button is held to open the Shift Order menu instead of shifting.
const SHIFT_ORDER_HOLD_SECONDS := .5
## How long the active card flashes after a tap before the characters switch.
const SHIFT_FLASH_SECONDS := 0.08
## Upward speed of the Shift Jump (about 14 pixels of height, just under a tile).
const SHIFT_JUMP_VELOCITY := -170.0
const TIME_SHIFT_COLORS: Dictionary = {
	"warrior": Color(1.0, 0.0, 0.0, 0.5),
	"guardian": Color(0.0, 0.3, 1.0, 0.5),
}
const RECORDING_HUD_SCRIPT := preload("res://Scripts/BaseGame/UI/RecordingHud.gd")
const RECORDING_ECHO_SCRIPT := preload("res://Scripts/BaseGame/Characters/RecordingEcho.gd")
const RECORDING_ECHO_MATERIAL: Material = preload("res://Assets/Player/Recording Echo.tres")
const CHARACTER_SCENES: Dictionary = {
	"alien": preload("res://Scenes/BaseGame/Characters/Forms/Alien/Alien.tscn"),
	"scout": preload("res://Scenes/BaseGame/Characters/Forms/Scout/Scout.tscn"),
	"warrior": preload("res://Scenes/BaseGame/Characters/Forms/Warrior/Warrior.tscn"),
	"guardian": preload("res://Scenes/BaseGame/Characters/Forms/Guardian/Guardian.tscn"),
}

@onready var player_container: Node2D = $PlayerContainer
@onready var debug_menu = $"../DebugMenu"
@onready var camera: BoundedFollowCamera = $Camera2D
# Where the camera wants to look; the camera follows it and keeps the view inside the camera bounds.
@onready var camera_target: Node2D = $CameraTarget

@export var camera_follow_horizontal := true
@export var camera_follow_player_center := false
@export var camera_follow_offset := CAMERA_OFFSET
# While airborne, the camera only moves vertically once the player is this many pixels above or below its center.
@export var camera_dead_zone_above := 80.0
@export var camera_dead_zone_below := 1.0

## The Alien is the base form until the Scout is unlocked, after which it never appears again.
var loadout: Array[String] = [SCOUT_ID if Economy.is_form_unlocked("SCOUT") else ALIEN_ID]
var current_character_index := 0
var active_player: PlayerCharacter

# Saved Time Shift recordings by character id: {frames, position, velocity, facing, center, echo}.
var recordings: Dictionary = {}
var recording_id := ""
var recording_frames: Array[Dictionary] = []
var recording_start: Dictionary = {}
# What the recorded character looked like and where it was each physics frame, for the looping RecordingEcho.
var recording_trail: Array[Dictionary] = []
var recording_sprite: AnimatedSprite2D
var recording_sprite_offset := Vector2.ZERO
var recording_hud: CanvasLayer
# The twisting strands drawn over every Shapeshift; purely visual.
var shift_strands: ShiftStrands
var _shift_held := false
var _shift_pending := false
# Taps made while an earlier one is still flashing, shifted one after another so rapid taps each count.
var _queued_shifts := 0
var _shift_jump_used := false
# A [Z] press made during a Shift Jump's Shapeshifts, performed by the character the last Shapeshift ends on.
var _action_queued := false
var _shift_hold_time := 0.0
var _debug_upgrades_enabled := false
# While true the player is held in the Alien form by hold_alien_form, so shifting is disabled.
var _form_locked := false
## True during the Better Way fight (see Game.better_way_rules_active): Time Shift is off, and tagging out leaves the
## old form on screen for TAG_OUT_SECONDS, vulnerable. Tagging out of the Scout in the air still gives the Shift Jump.
var better_way_rules := false
var _better_way_can_switch := true
func _ready() -> void:
	shift_strands = ShiftStrands.new()
	shift_strands.is_shift_ongoing = func() -> bool: return _shift_pending
	add_child(shift_strands)
	recording_hud = CanvasLayer.new()
	recording_hud.set_script(RECORDING_HUD_SCRIPT)
	add_child(recording_hud)
	debug_menu.loadout_changed.connect(_on_loadout_changed)
	Controls.shift_order_changed.connect(_notify_character_ui)
	debug_menu.all_unlocks_requested.connect(_enable_all_debug_content)
	_replace_player(loadout[current_character_index], Vector2.ZERO, Vector2.ZERO)
	camera.make_current()
	_update_camera_position(true)
	camera.snap_to_target()
	debug_menu.set_loadout(loadout)
	debug_menu.set_active_character(loadout[current_character_index])
	for form: String in ["SCOUT", "WARRIOR", "GUARDIAN"]:
		if Economy.is_story_form_unlocked(form):
			unlock_character(form.to_lower())

func _physics_process(_delta: float) -> void:
	if is_instance_valid(active_player) and not active_player.is_airborne():
		_shift_jump_used = false
	if recording_id != "":
		_sample_recording_trail()
		var max_frames := roundi(TIME_SHIFT_SECONDS * Engine.physics_ticks_per_second)
		if recording_frames.size() >= max_frames:
			_end_recording()
		else:
			recording_hud.update_progress(recording_frames.size(), max_frames)
	_update_echo_visibility()
	_update_camera_position()

func _process(delta: float) -> void:
	if not _shift_held:
		return
	_shift_hold_time += delta
	if _shift_hold_time >= SHIFT_ORDER_HOLD_SECONDS:
		_shift_held = false
		shift_hold_progress.emit(0.0)
		_open_shift_order()
	else:
		shift_hold_progress.emit(_shift_hold_time / SHIFT_ORDER_HOLD_SECONDS)

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("action") and not event.is_echo():
		_try_queue_action()
	var shapeshift_pressed := event.is_action_pressed("shift_right") or _is_key_press(event, "shapeshift")
	var timeshift_pressed := event.is_action_pressed("shift_left") or _is_key_press(event, "timeshift")
	if shapeshift_pressed or timeshift_pressed:
		if not debug_menu.panel.visible:
			if timeshift_pressed:
				_time_shift()
			else:
				_begin_shift_hold()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_released("shift_right") or _is_key_release(event, "shapeshift"):
		_end_shift_hold()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return

	var key_event := event as InputEventKey
	if key_event.keycode == KEY_TAB:
		_toggle_debug_menu()
		get_viewport().set_input_as_handled()
	elif key_event.keycode == KEY_3:
		_enable_all_debug_content()
		get_viewport().set_input_as_handled()
	elif key_event.keycode == KEY_ESCAPE and debug_menu.panel.visible:
		_set_debug_menu_open(false)
		get_viewport().set_input_as_handled()

# The keyboard keys of Shapeshift and Timeshift are the player's bindings (Left and Right Shift by default).
func _is_key_press(event: InputEvent, input_id: String) -> bool:
	var key := event as InputEventKey
	return key != null and key.pressed and not key.echo and Controls.matches_key(key, input_id)

func _is_key_release(event: InputEvent, input_id: String) -> bool:
	var key := event as InputEventKey
	return key != null and not key.pressed and Controls.matches_key(key, input_id)

# Tapping the right shift button shifts to the next character on release; holding it opens the Shift Order menu instead.
func _begin_shift_hold() -> void:
	if _is_dying():
		return
	_shift_held = true
	_shift_hold_time = 0.0

# The active card flashes first, then the characters switch.
func _end_shift_hold() -> void:
	if not _shift_held:
		return
	_shift_held = false
	shift_hold_progress.emit(0.0)
	if _is_dying():
		return
	if _shift_pending:
		_queued_shifts = mini(_queued_shifts + 1, MAX_LOADOUT_SIZE - 1)
		return
	_shift_pending = true
	while true:
		shift_tapped.emit()
		await get_tree().create_timer(SHIFT_FLASH_SECONDS).timeout
		_shift_character()
		if _queued_shifts == 0:
			break
		_queued_shifts -= 1
	_flush_queued_action()
	_shift_pending = false

# Pressing [Z] while a Shift Jump's Shapeshifts are still going holds the action until they are done.
func _try_queue_action() -> void:
	if _action_queued or not (_shift_pending or _shift_held) or not is_instance_valid(active_player):
		return
	if not (_shift_jump_used or _can_shift_jump()):
		return
	_action_queued = true
	active_player.action_input_blocked = true

func _flush_queued_action() -> void:
	if not _action_queued:
		return
	_action_queued = false
	if is_instance_valid(active_player):
		active_player.action_input_blocked = false
		active_player.buffer_action()

func _open_shift_order() -> void:
	_flush_queued_action()
	var game := get_tree().get_first_node_in_group("game") as Game
	if _form_locked or game == null or game.is_dying or game.pause_menu.is_open():
		return
	game.pause_menu.open_shift_order()

func _toggle_debug_menu() -> void:
	if not OS.is_debug_build():
		return
	_set_debug_menu_open(not debug_menu.panel.visible)

func _set_debug_menu_open(open: bool) -> void:
	debug_menu.panel.visible = open
	for player in _get_players():
		player.set_physics_process(not open)

func _enable_all_debug_content() -> void:
	if not OS.is_debug_build():
		return
	_debug_upgrades_enabled = true
	Economy.unlock_everything()
	# Quick Travel to Ch1Room3 and the Final Choice there, which starts the Confront or Better Way ending (it
	# normally opens after the Room's story scenes).
	Story.quick_travel_unlocked = true
	Story.set_link(Story.LINK_FINAL_CHOICE_READY)
	Economy.shift_cancel_unlocked = true
	Economy.shift_jump_unlocked = true
	var all_characters: Array[String] = [SCOUT_ID, WARRIOR_ID, GUARDIAN_ID]
	_on_loadout_changed(all_characters)
	if is_instance_valid(active_player):
		active_player.enable_debug_upgrades()
	debug_menu.set_loadout(loadout)
	debug_menu.set_all_checkpoints_enabled(true)

func _get_players() -> Array[PlayerCharacter]:
	var players: Array[PlayerCharacter] = []
	for child in player_container.get_children():
		if child is PlayerCharacter and not child.is_queued_for_deletion():
			players.append(child)
	return players

func _is_dying() -> bool:
	var game := get_tree().get_first_node_in_group("game") as Game
	return game != null and game.is_dying

func _time_shift() -> void:
	if better_way_rules or _form_locked or _is_dying() or not is_instance_valid(active_player) or active_player.is_shoot_animation_active():
		return
	var character_id := loadout[current_character_index]
	if character_id == SCOUT_ID:
		_play_recordings()
	elif TIME_SHIFT_COLORS.has(character_id):
		if recording_id != "":
			_end_recording()
		else:
			_begin_recording(character_id)

func _begin_recording(character_id: String) -> void:
	_clear_recording(character_id)
	recording_id = character_id
	recording_frames = []
	recording_start = {
		"position": active_player.global_position,
		"velocity": active_player.velocity,
		"facing": active_player.get_facing(),
		"center": active_player.get_center(),
	}
	active_player.recording_buffer = recording_frames
	active_player.is_recording = true
	recording_trail = []
	recording_sprite = active_player.animated_sprite.duplicate(0) as AnimatedSprite2D
	recording_sprite_offset = active_player.animated_sprite.global_position - active_player.global_position
	recording_hud.start(TIME_SHIFT_COLORS[character_id])
	recording_hud.update_progress(0, roundi(TIME_SHIFT_SECONDS * Engine.physics_ticks_per_second))

func _sample_recording_trail() -> void:
	if not is_instance_valid(active_player):
		return
	var sprite := active_player.animated_sprite
	recording_trail.append({
		"position": active_player.global_position,
		"animation": sprite.animation,
		"frame": sprite.frame,
		"flip_h": sprite.flip_h,
		"items": RecordingEcho.snapshot_visuals(active_player),
	})

# Locks in the current recording (possibly shorter than the full length). Empty ones are discarded.
func _end_recording() -> void:
	if recording_id == "":
		return
	recording_hud.stop()
	if is_instance_valid(active_player):
		active_player.is_recording = false
	if not recording_frames.is_empty() and not recording_trail.is_empty():
		recordings[recording_id] = {
			"frames": recording_frames,
			"position": recording_start["position"],
			"velocity": recording_start["velocity"],
			"facing": recording_start["facing"],
			"center": recording_start["center"],
			"echo": _make_echo(),
		}
		_notify_recordings()
	else:
		recording_sprite.free()
	recording_id = ""
	recording_frames = []
	recording_start = {}
	recording_trail = []
	recording_sprite = null

## Deletes every Time Shift recording, including one still being recorded, and resets the HUD that shows them.
## Replays that are already playing finish on their own.
func clear_recordings() -> void:
	if recording_id != "":
		recording_hud.stop()
		if is_instance_valid(active_player):
			active_player.is_recording = false
		recording_sprite.free()
		recording_id = ""
		recording_frames = []
		recording_start = {}
		recording_trail = []
		recording_sprite = null
	for character_id: String in recordings.keys():
		var echo: Variant = recordings[character_id]["echo"]
		if is_instance_valid(echo):
			(echo as RecordingEcho).queue_free()
	recordings.clear()
	_notify_recordings()

# The collision-free, glitched loop that previews a saved recording; the real replay only happens on the Scout's Time Shift.
func _make_echo() -> RecordingEcho:
	var echo := Node2D.new()
	echo.set_script(RECORDING_ECHO_SCRIPT)
	echo.visible = not _is_playback_active()
	add_child(echo)
	(echo as RecordingEcho).setup(recording_sprite, recording_sprite_offset, recording_trail, RECORDING_ECHO_MATERIAL)
	return echo as RecordingEcho

func _is_playback_active() -> bool:
	for player in _get_players():
		if player.replaying:
			return true
	return false

# The previews sit right on top of the replay they preview, so they stay hidden until it ends.
func _update_echo_visibility() -> void:
	var visible_echoes := not _is_playback_active()
	for recording: Dictionary in recordings.values():
		var echo: Variant = recording["echo"]
		if is_instance_valid(echo):
			(echo as RecordingEcho).visible = visible_echoes

## Where each Time Shift recording will replay from: the one being recorded right now, if any, and every
## saved one. Each is a Dictionary with at least "position" (the character's origin), "center" and "velocity".
## Level mechanics that move the world (the final boss's Obstacle Course) move these with shift_recording_start().
func get_recording_starts() -> Array[Dictionary]:
	var starts: Array[Dictionary] = []
	if recording_id != "" and not recording_start.is_empty():
		starts.append(recording_start)
	for recording: Dictionary in recordings.values():
		starts.append(recording)
	return starts

## Moves a start returned by get_recording_starts(), along with its echo in the world.
func shift_recording_start(start: Dictionary, delta: Vector2) -> void:
	start["position"] = (start["position"] as Vector2) + delta
	start["center"] = (start["center"] as Vector2) + delta
	var echo: Variant = start.get("echo")
	if is_instance_valid(echo):
		(echo as RecordingEcho).world_offset += delta

func _clear_recording(character_id: String) -> void:
	var recording: Dictionary = recordings.get(character_id, {})
	if recording.is_empty():
		return
	if is_instance_valid(recording["echo"]):
		recording["echo"].queue_free()
	recordings.erase(character_id)
	_notify_recordings()

func _notify_recordings() -> void:
	var recorded_ids: Array[String] = []
	for character_id: String in recordings.keys():
		recorded_ids.append(character_id)
	recordings_changed.emit(recorded_ids)

# The Scout's Time Shift: spawns a replaying Warrior and/or Guardian for each saved recording. Recordings stay saved,
# so a replay that is still running is replaced by a fresh one.
func _play_recordings() -> void:
	for character_id in recordings.keys():
		_remove_ghosts_of(character_id)
		_spawn_ghost(character_id, recordings[character_id])
	_ignore_ghost_collisions()
	_update_echo_visibility()

func _remove_ghosts_of(character_id: String) -> void:
	var scene_path := (CHARACTER_SCENES[character_id] as PackedScene).resource_path
	for player in _get_players():
		if player.replaying and player.scene_file_path == scene_path:
			_remove_shield_tosses_of(player)
			player.queue_free()

func _spawn_ghost(character_id: String, recording: Dictionary) -> void:
	var ghost := (CHARACTER_SCENES[character_id] as PackedScene).instantiate() as PlayerCharacter
	if ghost == null:
		return
	# Only the active player gets a camera.
	_remove_cameras(ghost)
	ghost.replaying = true
	ghost.replay_frames = recording["frames"]
	player_container.add_child(ghost)
	ghost.set_facing(recording["facing"])
	ghost.global_position = recording["position"]
	ghost.velocity = recording["velocity"]
	ghost.reset_physics_interpolation()
	ghost.set_physics_process(not debug_menu.panel.visible)

# Replaying characters pass through the other characters; they still collide with the world and each other's shields.
func _ignore_ghost_collisions() -> void:
	var players := _get_players()
	for a in players:
		for b in players:
			if a != b and (a.replaying or b.replaying or a.lingering or b.lingering):
				a.add_collision_exception_with(b)

# A shot in progress holds the form in place, unless Shift Cancel lets it finish beside the next form.
func _is_shoot_blocking_shift() -> bool:
	return active_player.is_shoot_animation_active() and not (
		Economy.shift_cancel_unlocked and active_player.is_shift_cancellable()
	)

func _shift_character() -> void:
	# Swapping the character away would cut the death animation short.
	if _form_locked or _is_dying() or not is_instance_valid(active_player) or _is_shoot_blocking_shift() or loadout.size() < 2:
		return
	# Without robots left to send in, the one in play can't be tagged out.
	if better_way_rules and not _better_way_can_switch:
		return

	var inherited_velocity := active_player.velocity
	if _can_shift_jump():
		inherited_velocity.y = SHIFT_JUMP_VELOCITY
		_shift_jump_used = true
	current_character_index = _next_character_index()
	var previous_player := active_player
	var previous_look := shift_strands.capture(previous_player)
	_replace_player(
		loadout[current_character_index],
		active_player.global_position,
		inherited_velocity,
	)
	shift_strands.begin_shift(previous_look, active_player, previous_player.lingering)
	debug_menu.set_active_character(loadout[current_character_index])
	_notify_character_ui()

# Shapeshifting out of the Scout in the air gives one extra air jump per airtime.
func _can_shift_jump() -> bool:
	return (
		Economy.shift_jump_unlocked
		and not _shift_jump_used
		and loadout[current_character_index] == SCOUT_ID
		and active_player.is_airborne()
	)

func _on_loadout_changed(characters: Array[String]) -> void:
	if characters.is_empty() or characters.size() > MAX_LOADOUT_SIZE:
		return
	for character_id in characters:
		if not CHARACTER_SCENES.has(character_id):
			push_error("Unknown character in loadout: %s" % character_id)
			return

	var active_character := loadout[current_character_index]
	loadout = characters.duplicate()
	var active_index := loadout.find(active_character)
	if active_index == -1:
		current_character_index = mini(current_character_index, loadout.size() - 1)
		_replace_player(
			loadout[current_character_index],
			active_player.global_position,
			active_player.velocity,
		)
	else:
		current_character_index = active_index
	debug_menu.set_active_character(loadout[current_character_index])
	_notify_character_ui()

func _notify_character_ui() -> void:
	character_changed.emit(_get_shift_order(), loadout[current_character_index])

# The loadout lists the forms in the order Shapeshift walks through them, unless the shift order is inverted: then it
# walks the loadout backwards, so the player-facing order (the HUD, the Shift Order menu) is the loadout reversed
# after its first form.
func _get_shift_order() -> Array[String]:
	if not Controls.shift_order_inverted or loadout.size() < 3:
		return loadout
	return _reversed_after_first(loadout)

func _reversed_after_first(forms: Array[String]) -> Array[String]:
	var reversed: Array[String] = [forms[0]]
	for index in range(forms.size() - 1, 0, -1):
		reversed.append(forms[index])
	return reversed

func _next_character_index() -> int:
	var step := loadout.size() - 1 if Controls.shift_order_inverted else 1
	return (current_character_index + step) % loadout.size()

## Makes a Character playable for the rest of the run (an UnlockRobot was used). Unlocking the Scout upgrades the
## Alien, taking over its place in the shift order. Any other Character joins the end of the loadout.
func unlock_character(character_id: String) -> void:
	if not CHARACTER_SCENES.has(character_id) or loadout.has(character_id):
		return
	var new_loadout: Array[String] = loadout.duplicate()
	var alien_index := new_loadout.find(ALIEN_ID)
	if character_id == SCOUT_ID and alien_index != -1:
		new_loadout[alien_index] = SCOUT_ID
	elif new_loadout.size() < MAX_LOADOUT_SIZE:
		new_loadout.append(character_id)
	else:
		return
	_on_loadout_changed(new_loadout)
	debug_menu.set_loadout(loadout)

## Turns the player into the Alien, frozen in place, and holds it there (shifting is disabled) until
## release_alien_form is called. The loadout is left untouched. UnlockRobots use it for their cinematic.
func hold_alien_form() -> void:
	if _form_locked or not is_instance_valid(active_player):
		return
	_form_locked = true
	if loadout[current_character_index] != ALIEN_ID:
		_change_form_in_place(ALIEN_ID)
	active_player.set_physics_process(false)

## Ends hold_alien_form. The player becomes `preferred_id` if it is in the loadout, otherwise the loadout's active
## Character.
func release_alien_form(preferred_id := "") -> void:
	if not _form_locked:
		return
	_form_locked = false
	if not is_instance_valid(active_player):
		return
	var preferred_index := loadout.find(preferred_id)
	if preferred_index != -1:
		current_character_index = preferred_index
	_change_form_in_place(loadout[current_character_index])
	debug_menu.set_active_character(loadout[current_character_index])
	_notify_character_ui()

## Holds the player in the form of `character_id` (a cutscene's Alien) until release_form_hold(), with shifting
## disabled. The loadout is left untouched.
func hold_form(character_id: String, shapeshift_effect := false) -> void:
	if not is_instance_valid(active_player) or not CHARACTER_SCENES.has(character_id):
		return
	_form_locked = true
	if loadout[current_character_index] != character_id:
		var look := {}
		if shapeshift_effect:
			look = shift_strands.capture(active_player)
		_change_form_in_place(character_id)
		if shapeshift_effect:
			shift_strands.begin_shift(look, active_player, false)

## Puts the player in `character_id`'s form with its body centered on `center`, held in it (no shifting) until
## release_form_hold(). It falls from there. Tagged-out forms still on screen go away.
func drop_in_form(character_id: String, center: Vector2) -> void:
	if not CHARACTER_SCENES.has(character_id):
		return
	for player in _get_players():
		if player.lingering or player.replaying:
			player.queue_free()
	_form_locked = true
	_replace_player(character_id, center, Vector2.ZERO, false)
	active_player.global_position += center - active_player.get_center()
	active_player.reset_physics_interpolation()

## Whether the player is held in a form by hold_form() or drop_in_form().
func is_form_held() -> bool:
	return _form_locked

## Ends hold_form() and puts the loadout's active form at `spawn_center` (where its body will be centered).
func release_form_hold(spawn_center: Vector2) -> void:
	_form_locked = false
	respawn_at(spawn_center)

## Makes `character_id` the first in the shift order, the one the player controls once the active form is replaced.
func put_form_first(character_id: String) -> void:
	var index := loadout.find(character_id)
	if index == -1:
		return
	var order: Array[String] = []
	for offset in loadout.size():
		order.append(loadout[(index + offset) % loadout.size()])
	loadout = order
	current_character_index = 0
	debug_menu.set_loadout(loadout)
	debug_menu.set_active_character(loadout[0])
	_notify_character_ui()

## Turns the Better Way fight rules on or off (see `better_way_rules`). `can_switch` is whether there are robots left
## to tag in. Turning them on also clears the Time Shift recordings, which can't be used.
func set_better_way_rules(active: bool, can_switch: bool) -> void:
	var newly_active := active and not better_way_rules
	better_way_rules = active
	_better_way_can_switch = can_switch
	if newly_active:
		clear_recordings()

## The robot in play was lost: the next form of the shift order stands up with its body centered on `spawn_center`.
func spawn_next_robot_at(spawn_center: Vector2) -> void:
	if loadout.is_empty():
		return
	current_character_index = _next_character_index()
	_replace_player(loadout[current_character_index], spawn_center, Vector2.ZERO, false)
	active_player.global_position += spawn_center - active_player.get_center()
	active_player.reset_physics_interpolation()
	debug_menu.set_active_character(loadout[current_character_index])
	_notify_character_ui()
	_update_camera_position(true)
	camera.snap_to_target()

# Swaps the active player's form without a Shapeshift: same spot and facing, no leftover from Shift Cancel.
func _change_form_in_place(character_id: String) -> void:
	var previous_center_x := active_player.get_center().x
	_replace_player(character_id, active_player.global_position, Vector2.ZERO, false)
	active_player.global_position.x += previous_center_x - active_player.get_center().x
	active_player.reset_physics_interpolation()

## Sets the shift order. `order` holds the same Characters as the loadout, the one to be active first, then each in
## the order the shift button reaches them. If a different Character leads, the player changes into it.
func set_shift_order(order: Array[String]) -> void:
	if order.is_empty() or order.size() != loadout.size():
		return
	for character_id in order:
		if not loadout.has(character_id):
			return
	var change_active := order[0] != loadout[current_character_index]
	if change_active and (not is_instance_valid(active_player) or _is_shoot_blocking_shift()):
		_notify_character_ui()
		return
	loadout = _reversed_after_first(order) if Controls.shift_order_inverted and order.size() >= 3 else order.duplicate()
	current_character_index = 0
	if change_active:
		_replace_player(loadout[0], active_player.global_position, active_player.velocity)
		debug_menu.set_active_character(loadout[0])
	debug_menu.set_loadout(loadout)
	_notify_character_ui()

func _remove_shield_tosses_of(player: PlayerCharacter) -> void:
	for toss in get_tree().get_nodes_in_group("shield_toss"):
		if toss.thrower == player:
			toss.queue_free()

func _remove_cameras(player: PlayerCharacter) -> void:
	for player_camera in player.find_children("*", "Camera2D", true, false):
		player.remove_child(player_camera)
		player_camera.free()

# Restarts the active character with its body centered on a spawn point and clears any Time Shift ghosts.
func respawn_at(spawn_center: Vector2) -> void:
	_form_locked = false
	for player in _get_players():
		if player.replaying or player.lingering:
			player.queue_free()
	_replace_player(loadout[current_character_index], spawn_center, Vector2.ZERO, false)
	# The character's origin is offset from its body, so align the body itself.
	active_player.global_position += spawn_center - active_player.get_center()
	active_player.reset_physics_interpolation()
	_update_camera_position(true)
	camera.snap_to_target()

func _update_camera_position(snap_vertical := false) -> void:
	if not is_instance_valid(active_player):
		return
	var target_position := active_player.global_position + camera_follow_offset
	if camera_follow_player_center:
		target_position.y = active_player.get_center().y + camera_follow_offset.y
	if not camera_follow_horizontal:
		target_position.x = camera_target.global_position.x
	# Standing on the ground the camera follows Y, so it settles on new platforms.
	# In the air it only follows once the player leaves the dead zone, so jumps don't move it but falls do.
	# Riding an upward or downward Updraft counts as well, so the camera moves on to the next level.
	if not snap_vertical and not active_player.is_on_floor() and not active_player.is_in_vertical_draft():
		var delta_y := target_position.y - camera_target.global_position.y
		target_position.y = camera_target.global_position.y + delta_y - clampf(delta_y, -camera_dead_zone_above, camera_dead_zone_below)
	camera_target.global_position = target_position

func _replace_player(
	character_id: String,
	spawn_global_position: Vector2,
	inherited_velocity: Vector2,
	shapeshifting := true,
) -> void:
	var character_scene: PackedScene = CHARACTER_SCENES[character_id]
	var new_player := character_scene.instantiate() as PlayerCharacter
	if new_player == null:
		push_error("Character scene did not instantiate a PlayerCharacter: %s" % character_id)
		return
	if _debug_upgrades_enabled:
		new_player.enable_debug_upgrades()
	new_player.lingering_ended.connect(shift_strands.dissolve_in_place)

	_end_recording()
	# Shapeshifting back into a form that is still finishing a Shift Cancelled action replaces that leftover.
	for player in _get_players():
		if player.lingering and player.scene_file_path == character_scene.resource_path:
			player.end_lingering()
	var facing := 1
	var previous_player: PlayerCharacter = active_player if is_instance_valid(active_player) else null
	var previous_center_x := 0.0
	if previous_player != null:
		previous_center_x = previous_player.get_center().x
		facing = previous_player.get_facing()
		active_player.drop_carried()
		if shapeshifting and better_way_rules:
			_remove_cameras(active_player)
			active_player.begin_lingering(TAG_OUT_SECONDS)
		elif shapeshifting and Economy.shift_cancel_unlocked and active_player.is_shift_cancellable():
			_remove_cameras(active_player)
			active_player.begin_lingering()
		else:
			if not Economy.shift_cancel_unlocked:
				_remove_shield_tosses_of(active_player)
			player_container.remove_child(active_player)
			active_player.queue_free()
	active_player = new_player
	player_container.add_child(active_player)
	active_player.set_facing(facing)
	active_player.global_position = spawn_global_position
	if shapeshifting and previous_player != null:
		# Preserve horizontal body alignment if a form has a different local collider offset.
		active_player.global_position.x += previous_center_x - active_player.get_center().x
		active_player.inherit_draft_state(previous_player)
	active_player.velocity = inherited_velocity
	active_player.action_input_blocked = _action_queued
	active_player.set_physics_process(not debug_menu.panel.visible)
	# Teleporting a new node would otherwise interpolate it in from the origin.
	active_player.reset_physics_interpolation()
	_ignore_ghost_collisions()
