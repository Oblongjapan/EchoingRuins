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
	_apply_texture()
	if sprite_animated:
		_sprite_animation_timing_valid = _validate_sprite_animation_timing()
	if Engine.is_editor_hint():
		return
	if _prompt != null:
		_prompt.set("action", interact_action)
	add_to_group("collectible")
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
	var amounts := get_amounts()
	for key: String in amounts:
		Economy.add(key, amounts[key])
	if counts_toward_story and respawn_time <= 0.0:
		Economy.add_collectible()
	collected.emit(amounts)
	_players.clear()
	_update_prompt()
	visible = false
	set_deferred("monitoring", false)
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
	audio.bus = &"SFX"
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
