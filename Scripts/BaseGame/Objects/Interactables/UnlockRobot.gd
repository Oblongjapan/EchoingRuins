class_name UnlockRobot
extends Area2D
## A deactivated robot the player can interact with to unlock a Robot Form, like a defeated boss's Hack Moment.
## Place it in a level and pick the type it unlocks. Using it turns the player into the Alien for a second, then plays
## the SparkshiftCinematic animation picked in Cinematic Animation (one per Chapter). A Puzzle Number above 0
## first plays that Minigame puzzle ("Puzzle1", "Puzzle2", ...), and the unlock only happens once the player has
## solved it.
##
## Scout, Warrior and Guardian make that Robot Form playable (the Scout upgrades the Alien). Warrior+ and Guardian+
## unlock the directional variants of that form's Action and Special. Generic doesn't add a form: it frees a Worker,
## which counts as its own currency for GlobalTriggers.

signal unlocked(form: String)

enum Form { SCOUT, WARRIOR, GUARDIAN, WARRIOR_PLUS, GUARDIAN_PLUS, GENERIC }

const MINIGAME_SCENE_PATH := "res://Scenes/Minigame/Minigame.tscn"
const CINEMATIC_SCENE_PATH := "res://Scenes/BaseGame/UI/SparkshiftCinematic.tscn"
const ENEMY_SCENE_PATH := "res://Scenes/BaseGame/Characters/Enemy.tscn"
const DANCE_ANIMATION := &"Dance"
const ENEMY_SPRITESHEET := preload("res://Assets/Player/Enemy/Enemy spritesheet.png")
const ROBOT_PILE_REGION := Rect2(0, 192, 32, 32)
const ROBOT_PILE_OFFSET := Vector2(0, -2)
const INTERACT_ACTION := &"interact"
const OVERLAY_LAYER := 25
const ALIEN_FORM_SECONDS := 1.0
const INACTIVE_MODULATE := Color(0.5, 0.5, 0.5)

## What this robot unlocks.
@export var form := Form.SCOUT
## 0 skips the Minigame; N plays the Minigame's 'Puzzle[N]' and has to be solved first.
@export_range(0, 99, 1) var puzzle_number := 0
## The SparkshiftCinematic animation to play, one per Chapter the station can be in.
@export_enum("Ch1Play", "Ch2Play", "Ch3Play", "Ch4Play", "Ch5Play") var cinematic_animation := "Ch1Play"
## Generic robots only: once unlocked, the robot pile turns into the dancing Enemy sprite.
@export var robot_dance := false
## Optional replacement texture; empty keeps the texture set on the scene's Sprite2D.
@export var sprite_texture: Texture2D
## Optional Enemy scene animation to play after this robot is unlocked.
@export var activated_animation: StringName = &""

var _players: Array[Node2D] = []
var _running := false
var _unlocked := false

@onready var _prompt: Label = $InteractPrompt
@onready var _sprite: Sprite2D = $Sprite2D


func _ready() -> void:
	if sprite_texture != null:
		_sprite.texture = sprite_texture
	elif form == Form.GENERIC and _sprite.texture == null:
		_use_robot_pile()
	_sprite.modulate = INACTIVE_MODULATE
	_unlocked = Story.has_station_unlocked(_get_station_key())
	if _unlocked:
		_show_activated_animation()
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func get_form_name() -> String:
	return Form.keys()[form]


func _process(_delta: float) -> void:
	if not _running and not _unlocked and not _players.is_empty() and Input.is_action_just_pressed(INTERACT_ACTION):
		_play_unlock()


func _on_body_entered(body: Node2D) -> void:
	var player := body as PlayerCharacter
	if player != null and not player.replaying and not _players.has(player):
		_players.append(player)
		_update_prompt()


func _on_body_exited(body: Node2D) -> void:
	_players.erase(body)
	_update_prompt()


func _update_prompt() -> void:
	_prompt.visible = not _running and not _unlocked and not _players.is_empty()


func _play_unlock() -> void:
	_running = true
	_update_prompt()
	if puzzle_number > 0:
		await _play_puzzle()
	await _play_cinematic()
	_running = false
	_unlocked = true
	_players.clear()
	_update_prompt()
	_show_activated_animation()
	_apply_unlock()
	Story.mark_station_unlocked(_get_station_key())
	unlocked.emit(get_form_name())


# Instantiates the Minigame scene on top of the paused game to play the puzzle. It dismisses itself and reports
# back through hack_moment_finished once the puzzle is solved.
func _play_puzzle() -> void:
	var layer := _make_overlay_layer()
	var minigame := (load(MINIGAME_SCENE_PATH) as PackedScene).instantiate()
	minigame.set("embedded_puzzle", "Puzzle%d" % puzzle_number)
	layer.add_child(minigame)
	get_tree().current_scene.add_child(layer)
	get_tree().paused = true
	await Signal(minigame, "hack_moment_finished")
	layer.queue_free()
	get_tree().paused = false


# The player turns into the Alien for a second, then the chosen SparkshiftCinematic animation plays on top of the
# paused game.
func _play_cinematic() -> void:
	var game := get_tree().get_first_node_in_group("game") as Game
	if game != null:
		await game.character_manager.play_alien_form(ALIEN_FORM_SECONDS)

	var cinematic := (load(CINEMATIC_SCENE_PATH) as PackedScene).instantiate()
	var animation_player := cinematic.get_node("AnimationPlayer") as AnimationPlayer
	if not animation_player.has_animation(cinematic_animation):
		push_error("%s: SparkshiftCinematic has no animation named '%s'." % [get_path(), cinematic_animation])
		cinematic.free()
		return
	var layer := _make_overlay_layer()
	layer.add_child(cinematic)
	get_tree().current_scene.add_child(layer)
	get_tree().paused = true
	animation_player.play(cinematic_animation)
	await animation_player.animation_finished
	layer.queue_free()
	get_tree().paused = false


func _make_overlay_layer() -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = OVERLAY_LAYER
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	return layer


func _show_activated_animation() -> void:
	var animation := activated_animation
	if robot_dance and form == Form.GENERIC:
		animation = DANCE_ANIMATION
	if animation.is_empty():
		_sprite.queue_free()
		return
	_replace_sprite_with_enemy_animation(animation)


# The generic robot's pile: the Enemy spritesheet's pile frame, shown until the robot is unlocked.
func _use_robot_pile() -> void:
	var pile := AtlasTexture.new()
	pile.atlas = ENEMY_SPRITESHEET
	pile.region = ROBOT_PILE_REGION
	_sprite.texture = pile
	_sprite.position = ROBOT_PILE_OFFSET


# Swaps the Sprite2D for an AnimatedSprite2D playing one of the Enemy scene's animations in the same place.
# Returns null, keeping the Sprite2D, if the Enemy scene has no such animation.
func _replace_sprite_with_enemy_animation(animation: StringName) -> AnimatedSprite2D:
	var enemy_scene := (load(ENEMY_SCENE_PATH) as PackedScene).instantiate()
	var enemy_sprite := enemy_scene.get_node("AnimatedSprite2D") as AnimatedSprite2D
	var frames := enemy_sprite.sprite_frames
	if frames == null or not frames.has_animation(animation):
		push_error("%s: Enemy scene has no animation named '%s'." % [get_path(), animation])
		enemy_scene.free()
		return null

	var activated_sprite := AnimatedSprite2D.new()
	activated_sprite.name = "ActivatedSprite"
	activated_sprite.sprite_frames = frames
	activated_sprite.position = _sprite.position
	activated_sprite.rotation = _sprite.rotation
	activated_sprite.scale = _sprite.scale
	activated_sprite.offset = _sprite.offset
	activated_sprite.centered = _sprite.centered
	activated_sprite.flip_h = _sprite.flip_h
	activated_sprite.flip_v = _sprite.flip_v
	activated_sprite.texture_filter = _sprite.texture_filter
	activated_sprite.z_index = _sprite.z_index
	add_child(activated_sprite)
	_sprite.hide()
	activated_sprite.play(animation)
	enemy_scene.free()
	return activated_sprite


## Makes this robot look like a character: its current sprite frame, facing and placement. A defeated boss's
## UnlockRobot station uses it to take over the boss's pose.
func use_sprite_of(source: AnimatedSprite2D) -> void:
	_sprite.texture = source.sprite_frames.get_frame_texture(source.animation, source.frame)
	_sprite.texture_filter = source.texture_filter
	_sprite.flip_h = source.flip_h
	_sprite.offset = source.offset
	_sprite.centered = source.centered
	_sprite.global_transform = source.global_transform


# Playable Forms join the loadout (the Scout upgrades the Alien), like the debug menu does. Every unlock is also
# recorded in the Economy for the GlobalTriggers.
func _apply_unlock() -> void:
	match form:
		Form.GENERIC:
			Economy.add_worker(5)
			_show_message_after_story("5 Workers Freed")
		Form.WARRIOR_PLUS, Form.GUARDIAN_PLUS:
			Economy.set_story_form_unlocked(get_form_name())
			_show_message_after_story("Blast Hammer Unlocked" if form == Form.WARRIOR_PLUS else "Kite Shield Unlocked")
		_:
			var game := get_tree().get_first_node_in_group("game") as Game
			if game != null:
				game.character_manager.unlock_character(get_form_name().to_lower())
			Economy.set_story_form_unlocked(get_form_name())


# The header waits until the dialogue and cutscenes the unlock sets off are over.
func _show_message_after_story(message: String) -> void:
	var game := get_tree().get_first_node_in_group("game") as Game
	if game != null:
		game.show_progress_message_when_story_is_over(message)


func _get_station_key() -> String:
	return str(get_path())
