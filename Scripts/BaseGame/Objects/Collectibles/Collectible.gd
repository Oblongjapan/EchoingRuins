@tool
class_name Collectible
extends Area2D
## A map object. Inspecting it (pressing `interact_action` while overlapping) or auto-collecting it
## breaks it down into the currencies set below and adds them to the shared Economy totals. Set the
## exports per instance to make each of the different collectibles. Only the live player can collect it.

## Emitted with the Economy key -> amount of every currency gained.
signal collected(amounts: Dictionary)
signal respawned

@export var sprite_texture: Texture2D:
	set(value):
		sprite_texture = value
		if is_node_ready():
			_apply_texture()
enum ArtifactVersion { CUSTOM, TYPE_1, TYPE_2, TYPE_3, TYPE_4, TYPE_5, TYPE_6, TYPE_7 }
@export_enum("Custom", "Type1", "Type2", "Type3", "Type4", "Type5", "Type6", "Type7")
var artifact_version: int = ArtifactVersion.CUSTOM:
	set(value):
		artifact_version = value
		_apply_artifact_preset()
@export_group("Sprite Sheet")
@export_range(1, 16, 1) var sprite_hframes := 1
@export_range(1, 16, 1) var sprite_vframes := 1
@export var sprite_animated := false
@export_range(0.01, 10.0, 0.01, "suffix:s") var sprite_default_frame_duration := 0.166667
## Per-frame durations in seconds; unspecified frames use the default duration.
@export var sprite_frame_durations: Array[float] = []
@export var interact_action: StringName = &"interact"
@export var auto_collect := false
@export var pickup_sound: AudioStream
## Counts toward the Collectibles gathered that GlobalTriggers watch. Collectibles that respawn never count.
@export var counts_toward_story := true
@export_group("Currencies")
@export_range(0, 999, 1) var robot_frames := 0
@export_range(0, 999, 1) var frame_parts := 0
@export_range(0, 999, 1) var circuits := 0
@export_range(0, 999, 1) var ichor := 0
@export_group("Respawn")
## Seconds until it reappears after being inspected. 0 = never respawns.
@export_range(0.0, 3600.0, 0.5, "or_greater") var respawn_time := 0.0

var _players: Array[Node2D] = []
var _collected := false
var _animation_elapsed := 0.0
var _sprite_animation_timing_valid := true

@onready var _sprite: Sprite2D = $Sprite2D
@onready var _prompt: Label = get_node_or_null("InteractPrompt") as Label


func _ready() -> void:
	_apply_artifact_preset()
	_apply_texture()
	if sprite_animated:
		_sprite_animation_timing_valid = _validate_sprite_animation_timing()
	if Engine.is_editor_hint():
		return
	if _prompt != null:
		_prompt.set("action", interact_action)
	add_to_group("collectible")
	if respawn_time <= 0.0 and Story.has_artifact_collected(str(get_path())):
		_collected = true
		visible = false
		monitoring = false
		_update_prompt()
		return
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if sprite_animated and sprite_hframes * sprite_vframes > 1 and _sprite_animation_timing_valid:
		_animation_elapsed += delta
		while true:
			var frame_duration := _get_frame_duration(_sprite.frame)
			if _animation_elapsed < frame_duration:
				break
			_animation_elapsed -= frame_duration
			_sprite.frame = (_sprite.frame + 1) % (sprite_hframes * sprite_vframes)
	if not _players.is_empty() and Input.is_action_just_pressed(interact_action):
		collect()


## Currency amounts keyed like Economy.KEYS.
func get_amounts() -> Dictionary:
	return {"frames": robot_frames, "parts": frame_parts, "circuits": circuits, "ichor": ichor}


func collect() -> void:
	if _collected:
		return
	_collected = true
	if respawn_time <= 0.0:
		Story.mark_artifact_collected(str(get_path()))
	var amounts := get_amounts()
	for key: String in amounts:
		Economy.add(key, amounts[key])
	var upgrade_unlocked := false
	if counts_toward_story and respawn_time <= 0.0:
		Economy.add_collectible(artifact_version)
		upgrade_unlocked = Economy.UPGRADE_MILESTONES.has(Economy.collectibles_gathered)
	collected.emit(amounts)
	_players.clear()
	_update_prompt()
	visible = false
	set_deferred("monitoring", false)
	if counts_toward_story and respawn_time <= 0.0:
		var game := get_tree().get_first_node_in_group("game") as Game
		if game != null:
			if upgrade_unlocked:
				game.show_artifact_and_upgrade_unlocked()
			else:
				game.show_progress_message("Artifact Found")
	var audio := _play_sound()
	if respawn_time > 0.0:
		await get_tree().create_timer(respawn_time, false).timeout
		_collected = false
		visible = true
		monitoring = true
		respawned.emit()
		return
	if audio != null:
		await audio.finished
	queue_free()


func _play_sound() -> AudioStreamPlayer2D:
	if pickup_sound == null:
		return null
	var audio := AudioStreamPlayer2D.new()
	audio.stream = pickup_sound
	# A story or tutorial triggered by this pickup pauses the tree; the chime must still play right away.
	audio.process_mode = Node.PROCESS_MODE_ALWAYS
	audio.bus = &"SFX"
	audio.volume_db = SoundLevels.db(&"collectible_pickup")
	add_child(audio)
	audio.finished.connect(audio.queue_free)
	audio.play()
	return audio


func _apply_texture() -> void:
	if sprite_texture != null and is_instance_valid(_sprite):
		_sprite.texture = sprite_texture
		_sprite.hframes = sprite_hframes
		_sprite.vframes = sprite_vframes
		_sprite.frame = 0
		_animation_elapsed = 0.0


func _apply_artifact_preset() -> void:
	match artifact_version:
		ArtifactVersion.TYPE_1:
			sprite_texture = preload("res://Assets/Tilemaps/Objects/Collectibles/Lore Collectible7.png")
			sprite_hframes = 1
			sprite_vframes = 9
			sprite_animated = true
			sprite_default_frame_duration = 0.166667
			sprite_frame_durations.assign([0.3, 0.3, 0.05, 0.3, 0.1, 0.1, 0.1, 0.1, 0.4])
		ArtifactVersion.TYPE_2:
			sprite_texture = preload("res://Assets/Tilemaps/Objects/Collectibles/Lore Collectible2.png")
			sprite_hframes = 1
			sprite_vframes = 3
			sprite_animated = true
			sprite_default_frame_duration = 0.11236
			sprite_frame_durations.assign([0.11236, 0.11236, 0.11236])
		ArtifactVersion.TYPE_3:
			sprite_texture = preload("res://Assets/Tilemaps/Objects/Collectibles/Lore Collectible.png")
			sprite_hframes = 1
			sprite_vframes = 4
			sprite_animated = true
			sprite_default_frame_duration = 0.166667
			sprite_frame_durations.assign([1.0, 0.166667, 0.16, 0.16])
		ArtifactVersion.TYPE_4:
			sprite_texture = preload("res://Assets/Tilemaps/Objects/Collectibles/Lore Collectible3.png")
			sprite_hframes = 1
			sprite_vframes = 9
			sprite_animated = true
			sprite_default_frame_duration = 0.166667
			sprite_frame_durations.assign([1.0, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1])
		ArtifactVersion.TYPE_5:
			sprite_texture = preload("res://Assets/Tilemaps/Objects/Collectibles/Lore Collectible4.png")
			sprite_hframes = 1
			sprite_vframes = 9
			sprite_animated = true
			sprite_default_frame_duration = 0.166667
			sprite_frame_durations.assign([1.0, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1])
		ArtifactVersion.TYPE_6:
			sprite_texture = preload("res://Assets/Tilemaps/Objects/Collectibles/Lore Collectible6.png")
			sprite_hframes = 1
			sprite_vframes = 6
			sprite_animated = true
			sprite_default_frame_duration = 0.166667
			sprite_frame_durations.assign([0.2, 0.2, 0.2, 0.2, 0.2, 0.2])
		ArtifactVersion.TYPE_7:
			sprite_texture = preload("res://Assets/Tilemaps/Objects/Collectibles/Lore Collectible5.png")
			sprite_hframes = 1
			sprite_vframes = 13
			sprite_animated = true
			sprite_default_frame_duration = 0.166667
			sprite_frame_durations.assign([0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1])
	if is_node_ready():
		_apply_texture()


func _get_frame_duration(frame: int) -> float:
	if frame < sprite_frame_durations.size():
		return sprite_frame_durations[frame]
	return sprite_default_frame_duration


func _validate_sprite_animation_timing() -> bool:
	if sprite_default_frame_duration <= 0.0:
		push_error("%s: Default sprite frame duration must be greater than zero." % get_path())
		return false
	for frame_index in range(sprite_frame_durations.size()):
		if sprite_frame_durations[frame_index] <= 0.0:
			push_error(
				"%s: Duration for sprite frame %d must be greater than zero."
				% [get_path(), frame_index + 1]
			)
			return false
	return true


func _is_collector(body: Node2D) -> bool:
	return body is PlayerCharacter and not body.replaying


func _on_body_entered(body: Node2D) -> void:
	if _is_collector(body) and not _players.has(body):
		if auto_collect:
			collect()
			return
		_players.append(body)
		_update_prompt()


func _on_body_exited(body: Node2D) -> void:
	_players.erase(body)
	_update_prompt()


func _update_prompt() -> void:
	if _prompt != null:
		_prompt.visible = not _collected and not _players.is_empty()
