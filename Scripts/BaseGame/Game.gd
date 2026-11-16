extends Node2D
class_name Game

const MAX_HEALTH := 2
const DAMAGE_COOLDOWN := 2.0
const DEATH_RESPAWN_DELAY := 1.2
const TAKE_DAMAGE_SOUND: AudioStream = preload("res://Audio/SFX/TakeDamage.mp3")
const DYING_SOUND: AudioStream = preload("res://Audio/SFX/Dying.mp3")

signal chapter_changed(chapter: Chapter)
## Emitted whenever the player is put back at the current chapter's spawn point.
signal player_respawned

@onready var character_manager: Node = $CharacterManager
@onready var pause_menu: GamePauseMenu = $PauseLayer/GamePauseMenu
@onready var hud: CanvasLayer = $GameHud

var chapters: Array[Chapter] = []
var current_chapter: Chapter
var health := MAX_HEALTH
var damage_cooldown := 0.0
var is_dying := false
var death_sequence := 0
var damage_audio: AudioStreamPlayer
var dying_audio: AudioStreamPlayer

func _ready() -> void:
	add_to_group("game")
	damage_audio = AudioStreamPlayer.new()
	damage_audio.stream = TAKE_DAMAGE_SOUND
	add_child(damage_audio)
	dying_audio = AudioStreamPlayer.new()
	dying_audio.stream = DYING_SOUND
	add_child(dying_audio)
	hud.set_health(health, MAX_HEALTH)
	character_manager.character_changed.connect(hud.set_characters)
	hud.set_characters(character_manager.loadout, character_manager.loadout[character_manager.current_character_index])
	pause_menu.restart_checkpoint_requested.connect(respawn)
	pause_menu.return_to_surface_requested.connect(return_to_surface)
	for child in get_children():
		if child is Chapter:
			chapters.append(child)
			child.checkpoint_reached.connect(_on_checkpoint_reached)
	if chapters.is_empty():
		push_error("Game needs at least one Chapter node (the first is the start).")
		return
	_set_chapter(chapters[0])
	respawn()

func _physics_process(delta: float) -> void:
	damage_cooldown = maxf(0.0, damage_cooldown - delta)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R:
		respawn()
		get_viewport().set_input_as_handled()

## Puts the player back at the current chapter's spawn point. Call this when the player dies.
func respawn() -> void:
	if current_chapter == null:
		return
	is_dying = false
	death_sequence += 1
	character_manager.respawn_at(current_chapter.get_spawn_position())
	health = MAX_HEALTH
	hud.set_health(health, MAX_HEALTH)
	damage_cooldown = 0.0
	player_respawned.emit()

func return_to_surface() -> void:
	if chapters.is_empty():
		return
	_set_chapter(chapters[0])
	respawn()

func get_active_player() -> PlayerCharacter:
	return character_manager.get("active_player") as PlayerCharacter

func take_player_hit(player: PlayerCharacter, source: Node = null) -> void:
	if is_dying or player != character_manager.active_player or damage_cooldown > 0.0:
		return
	player.apply_damage_feedback(source)
	damage_audio.play()
	health -= 1
	hud.set_health(health, MAX_HEALTH)
	damage_cooldown = DAMAGE_COOLDOWN
	if health <= 0:
		is_dying = true
		player.begin_dying()
		dying_audio.play()
		death_sequence += 1
		_respawn_after_death(death_sequence)

func _respawn_after_death(sequence: int) -> void:
	await get_tree().create_timer(DEATH_RESPAWN_DELAY, false).timeout
	if is_dying and sequence == death_sequence:
		respawn()

func _on_checkpoint_reached(chapter: Chapter) -> void:
	# Checkpoints only move the game forward.
	if chapters.find(chapter) > chapters.find(current_chapter):
		_set_chapter(chapter)

func _set_chapter(chapter: Chapter) -> void:
	current_chapter = chapter
	chapter_changed.emit(chapter)
