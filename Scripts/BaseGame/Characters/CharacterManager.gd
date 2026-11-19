extends Node2D

## Emitted when the active character or the loadout changes (shapeshifting, debug loadout edits).
signal character_changed(loadout: Array[String], active_id: String)

const MAX_LOADOUT_SIZE := 3
const CAMERA_OFFSET := Vector2(52, 79)
const SCOUT_ID := "default"
const TIME_SHIFT_SECONDS := 5.0
const TIME_SHIFT_COLORS: Dictionary = {
	"warrior": Color(1.0, 0.0, 0.0, 0.5),
	"guardian": Color(0.0, 0.3, 1.0, 0.5),
}
const RECORDING_HUD_SCRIPT := preload("res://Scripts/BaseGame/UI/RecordingHud.gd")
const CHARACTER_SCENES: Dictionary = {
	"default": preload("res://Scenes/BaseGame/Characters/Default.tscn"),
	"warrior": preload("res://Scenes/BaseGame/Characters/Warrior.tscn"),
	"guardian": preload("res://Scenes/BaseGame/Characters/Guardian.tscn"),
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

var loadout: Array[String] = ["default"]
var current_character_index := 0
var active_player: PlayerCharacter

# Saved Time Shift recordings by character id: {frames, position, velocity, facing, indicator}.
var recordings: Dictionary = {}
var recording_id := ""
var recording_frames: Array[Dictionary] = []
var recording_start: Dictionary = {}
var recording_hud: CanvasLayer

func _ready() -> void:
	recording_hud = CanvasLayer.new()
	recording_hud.set_script(RECORDING_HUD_SCRIPT)
	add_child(recording_hud)
	debug_menu.loadout_changed.connect(_on_loadout_changed)
	_replace_player(loadout[current_character_index], Vector2.ZERO, Vector2.ZERO)
	camera.make_current()
	_update_camera_position(true)
	camera.snap_to_target()
	debug_menu.set_loadout(loadout)
	debug_menu.set_active_character(loadout[current_character_index])

func _physics_process(_delta: float) -> void:
	if recording_id != "":
		var max_frames := roundi(TIME_SHIFT_SECONDS * Engine.physics_ticks_per_second)
		if recording_frames.size() >= max_frames:
			_end_recording()
		else:
			recording_hud.update_progress(recording_frames.size(), max_frames)
	_update_camera_position()

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("shift_left") or event.is_action_pressed("shift_right"):
		if not debug_menu.panel.visible:
			if event.is_action_pressed("shift_left"):
				_time_shift()
			else:
				_shift_character()
			get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return

	var key_event := event as InputEventKey
	if key_event.keycode == KEY_TAB:
		_toggle_debug_menu()
		get_viewport().set_input_as_handled()
	elif key_event.keycode == KEY_ESCAPE and debug_menu.panel.visible:
		_set_debug_menu_open(false)
		get_viewport().set_input_as_handled()
	elif key_event.keycode == KEY_SHIFT and not debug_menu.panel.visible:
		if key_event.location == KEY_LOCATION_LEFT:
			_time_shift()
		else:
			_shift_character()
		get_viewport().set_input_as_handled()

func _toggle_debug_menu() -> void:
	_set_debug_menu_open(not debug_menu.panel.visible)

func _set_debug_menu_open(open: bool) -> void:
	debug_menu.panel.visible = open
	for player in _get_players():
		player.set_physics_process(not open)

func _get_players() -> Array[PlayerCharacter]:
	var players: Array[PlayerCharacter] = []
	for child in player_container.get_children():
		if child is PlayerCharacter and not child.is_queued_for_deletion():
			players.append(child)
	return players

func _time_shift() -> void:
	if not is_instance_valid(active_player) or active_player.is_shoot_animation_active():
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
	recording_hud.start(TIME_SHIFT_COLORS[character_id])
	recording_hud.update_progress(0, roundi(TIME_SHIFT_SECONDS * Engine.physics_ticks_per_second))

# Locks in the current recording (possibly shorter than the full length). Empty ones are discarded.
func _end_recording() -> void:
	if recording_id == "":
		return
	recording_hud.stop()
	if is_instance_valid(active_player):
		active_player.is_recording = false
	if not recording_frames.is_empty():
		recordings[recording_id] = {
			"frames": recording_frames,
			"position": recording_start["position"],
			"velocity": recording_start["velocity"],
			"facing": recording_start["facing"],
			"center": recording_start["center"],
			"indicator": _make_indicator(recording_id, recording_start["center"]),
		}
	recording_id = ""
	recording_frames = []
	recording_start = {}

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

## Moves a start returned by get_recording_starts(), along with its marker in the world.
func shift_recording_start(start: Dictionary, delta: Vector2) -> void:
	start["position"] = (start["position"] as Vector2) + delta
	start["center"] = (start["center"] as Vector2) + delta
	var indicator: Variant = start.get("indicator")
	if is_instance_valid(indicator):
		(indicator as ColorRect).global_position += delta

func _clear_recording(character_id: String) -> void:
	var recording: Dictionary = recordings.get(character_id, {})
	if recording.is_empty():
		return
	if is_instance_valid(recording["indicator"]):
		recording["indicator"].queue_free()
	recordings.erase(character_id)

func _make_indicator(character_id: String, center: Vector2) -> ColorRect:
	var player_size := Vector2(14.0, 7.0)
	var shape := active_player.collision_shape.shape as RectangleShape2D
	if shape:
		player_size = shape.size
	var indicator := ColorRect.new()
	indicator.color = TIME_SHIFT_COLORS[character_id]
	indicator.size = player_size / 2.0
	indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	indicator.z_index = 1
	add_child(indicator)
	indicator.global_position = center - indicator.size / 2.0
	return indicator

# The Scout's Time Shift: spawns a replaying Warrior and/or Guardian for each saved recording, consuming them.
func _play_recordings() -> void:
	for character_id in recordings.keys():
		_spawn_ghost(character_id, recordings[character_id])
	for character_id in recordings.keys():
		_clear_recording(character_id)
	_ignore_ghost_collisions()

func _spawn_ghost(character_id: String, recording: Dictionary) -> void:
	var ghost := (CHARACTER_SCENES[character_id] as PackedScene).instantiate() as PlayerCharacter
	if ghost == null:
		return
	# Only the active player gets a camera.
	for ghost_camera in ghost.find_children("*", "Camera2D", true, false):
		ghost.remove_child(ghost_camera)
		ghost_camera.free()
	ghost.replaying = true
	ghost.replay_frames = recording["frames"]
	player_container.add_child(ghost)
	ghost.set_facing(recording["facing"])
	ghost.global_position = recording["position"]
	ghost.velocity = recording["velocity"]
	ghost.set_physics_process(not debug_menu.panel.visible)

# Replaying characters pass through the other characters; they still collide with the world and each other's shields.
func _ignore_ghost_collisions() -> void:
	var players := _get_players()
	for a in players:
		for b in players:
			if a != b and (a.replaying or b.replaying):
				a.add_collision_exception_with(b)

func _shift_character() -> void:
	if not is_instance_valid(active_player) or active_player.is_shoot_animation_active() or loadout.size() < 2:
		return

	current_character_index = (current_character_index + 1) % loadout.size()
	_replace_player(
		loadout[current_character_index],
		active_player.global_position,
		active_player.velocity,
	)
	debug_menu.set_active_character(loadout[current_character_index])
	_notify_character_ui()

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
	character_changed.emit(loadout, loadout[current_character_index])

# Restarts the active character with its body centered on a spawn point and clears any Time Shift ghosts.
func respawn_at(spawn_center: Vector2) -> void:
	for player in _get_players():
		if player.replaying:
			player.queue_free()
	_replace_player(loadout[current_character_index], spawn_center, Vector2.ZERO)
	# The character's origin is offset from its body, so align the body itself.
	active_player.global_position += spawn_center - active_player.get_center()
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
	if not snap_vertical and not active_player.is_on_floor():
		var delta_y := target_position.y - camera_target.global_position.y
		target_position.y = camera_target.global_position.y + delta_y - clampf(delta_y, -camera_dead_zone_above, camera_dead_zone_below)
	camera_target.global_position = target_position

func _replace_player(
	character_id: String,
	spawn_global_position: Vector2,
	inherited_velocity: Vector2,
) -> void:
	var character_scene: PackedScene = CHARACTER_SCENES[character_id]
	var new_player := character_scene.instantiate() as PlayerCharacter
	if new_player == null:
		push_error("Character scene did not instantiate a PlayerCharacter: %s" % character_id)
		return

	_end_recording()
	var facing := 1
	if is_instance_valid(active_player):
		facing = active_player.get_facing()
		active_player.drop_carried()
		player_container.remove_child(active_player)
		active_player.queue_free()
	active_player = new_player
	player_container.add_child(active_player)
	active_player.set_facing(facing)
	active_player.global_position = spawn_global_position
	active_player.velocity = inherited_velocity
	active_player.set_physics_process(not debug_menu.panel.visible)
	_ignore_ghost_collisions()
