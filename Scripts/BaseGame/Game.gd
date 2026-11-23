extends Node2D
class_name Game

const MAX_HEALTH := 4
const DAMAGE_COOLDOWN := 2.0
const DEATH_RESPAWN_DELAY := 1.2
const TAKE_DAMAGE_SOUND: AudioStream = preload("res://Audio/SFX/TakeDamage.mp3")
const DYING_SOUND: AudioStream = preload("res://Audio/SFX/Dying.mp3")

signal chapter_changed(chapter: Chapter)
## Emitted whenever the player is put back at the current chapter's spawn point.
signal player_respawned

@onready var character_manager: Node = $CharacterManager
@onready var pause_menu: GamePauseMenu = $PauseLayer/GamePauseMenu
@onready var hud: GameHud = $GameHud
@onready var chapter_reveal: ChapterReveal = $ChapterReveal

var chapters: Array[Chapter] = []
var current_chapter: Chapter
var health := MAX_HEALTH
var damage_cooldown := 0.0
var is_dying := false
var death_sequence := 0
var damage_audio: AudioStreamPlayer
var dying_audio: AudioStreamPlayer
var _camera_lock_polygon: Polygon2D
var _chapter_camera_bounds: Node2D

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
	character_manager.recordings_changed.connect(hud.set_recorded)
	character_manager.shift_hold_progress.connect(hud.set_hold_progress)
	character_manager.shift_tapped.connect(hud.flash_active_card)
	hud.reorder_finished.connect(character_manager.set_shift_order)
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

## Keeps the camera inside `bounds` (global coordinates) instead of the chapter's camera bounds,
## for example so a boss room doesn't show the rooms beside it. Undo with unlock_camera().
func lock_camera_to(bounds: Rect2) -> void:
	var camera: BoundedFollowCamera = character_manager.camera
	if _camera_lock_polygon == null:
		_camera_lock_polygon = Polygon2D.new()
		_camera_lock_polygon.visible = false
		add_child(_camera_lock_polygon)
		_chapter_camera_bounds = camera.boundary_polygon
	_camera_lock_polygon.global_transform = Transform2D.IDENTITY
	_camera_lock_polygon.polygon = PackedVector2Array([
		bounds.position,
		Vector2(bounds.end.x, bounds.position.y),
		bounds.end,
		Vector2(bounds.position.x, bounds.end.y),
	])
	camera.boundary_polygon = _camera_lock_polygon
	camera.refresh_bounds()

## Glides the camera until `point` (global) is centered in the view, then returns. Following the player resumes afterwards.
func pan_camera_to(point: Vector2, duration: float) -> void:
	await character_manager.camera.pan_to(point, duration)

func unlock_camera() -> void:
	if _camera_lock_polygon == null:
		return
	var camera: BoundedFollowCamera = character_manager.camera
	camera.boundary_polygon = _chapter_camera_bounds
	camera.refresh_bounds()
	_camera_lock_polygon.queue_free()
	_camera_lock_polygon = null
	_chapter_camera_bounds = null

## Permanently adds an area (global coordinates) the camera may show, for example a shortcut that opens up
## between two chapters. Draw it so it overlaps the areas it connects, like the polygons under CameraBounds.
func add_camera_bounds(polygon: PackedVector2Array, bounds_name: StringName = &"Unlocked") -> void:
	var bounds := Polygon2D.new()
	bounds.name = bounds_name
	bounds.visible = false
	bounds.polygon = polygon
	$CameraBounds.add_child(bounds)
	bounds.global_transform = Transform2D.IDENTITY
	var camera: BoundedFollowCamera = character_manager.camera
	camera.refresh_bounds()

func take_player_hit(player: PlayerCharacter, source: Node = null) -> bool:
	if is_dying or player != character_manager.active_player or damage_cooldown > 0.0:
		return false
	player.apply_damage_feedback(source)
	damage_audio.play()
	health -= 1
	hud.set_health(health, MAX_HEALTH)
	damage_cooldown = DAMAGE_COOLDOWN
	if health <= 0:
		_start_dying(player)
	return true

## Kills the active player outright, whatever their health (bottomless pits, instant-kill traps).
func kill_player(player: PlayerCharacter) -> void:
	if is_dying or player != character_manager.active_player:
		return
	health = 0
	hud.set_health(health, MAX_HEALTH)
	_start_dying(player)

func _start_dying(player: PlayerCharacter) -> void:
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
		if chapter.show_chapter_reveal:
			chapter_reveal.show_chapter(chapter.chapter_title)

func _set_chapter(chapter: Chapter) -> void:
	current_chapter = chapter
	chapter_changed.emit(chapter)
