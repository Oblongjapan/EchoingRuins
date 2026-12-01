extends Node2D
class_name Game

const MAX_HEALTH := 4
const DAMAGE_COOLDOWN := 1.0
const DEATH_RESPAWN_DELAY := 1.2
const TAKE_DAMAGE_SOUND: AudioStream = preload("res://Audio/SFX/TakeDamage.mp3")
const DYING_SOUND: AudioStream = preload("res://Audio/SFX/Dying.mp3")
## How far outside a Chapter's Rooms the player can die and still count as dying in that Chapter.
const CHAPTER_LOOKUP_MARGIN := 128.0
const ROOM_VISIT_INTERVAL := 0.2
## How far outside a room the player can stand and still count as having entered it.
const ROOM_VISIT_MARGIN := 8.0
## Defeating the boss in this Chapter reveals the extra sections on the Ruins Map.
const MAP_PROGRESS_CHAPTER := &"Chapter3"
## Seconds to fade to black before, and back in after, the player is put at a checkpoint.
const RESPAWN_FADE_OUT_TIME := 0.25
const RESPAWN_FADE_IN_TIME := 0.3
## Groups of StoryPlayer's text boxes and of the StoryTriggers; they are strings here to avoid a script dependency cycle.
const TEXT_BOX_GROUP := &"text_box"
const STORY_TRIGGER_GROUP := &"story_trigger"
## Frames nothing story-related has to be going on before an unlock message appears, so a cutscene that
## starts right after another one still holds the message back.
const STORY_CALM_FRAMES := 45
## Marks a tagged-out form that was lost in the Better Way fight, so that more hits on it don't cost more lives.
const LOST_FORM_META := &"better_way_lost"

signal chapter_changed(chapter: Chapter)
## Emitted whenever the player is put back at a checkpoint or spawn point.
signal player_respawned
## Emitted in a Better Way fight once a defeated robot has been replaced by the next form, in the middle of the level.
signal robot_replaced

@onready var character_manager: Node = $CharacterManager
@onready var pause_menu: GamePauseMenu = $PauseLayer/GamePauseMenu
@onready var hud: GameHud = $GameHud
@onready var chapter_reveal: ChapterReveal = $ChapterReveal
@onready var debug_menu: DebugMenu = $DebugMenu

var chapters: Array[Chapter] = []
var checkpoints: Array[Checkpoint] = []
var current_chapter: Chapter
## Ruins Map rooms the player has entered, keyed like "Chapter1/Room2".
var visited_rooms := {}
var chapter3_boss_defeated := false
var all_checkpoints_unlocked := false
var health := MAX_HEALTH
var damage_cooldown := 0.0
var is_dying := false
## True while a boss fight is going on (its intro included). Quick Travel is unavailable meanwhile.
var boss_fight_active := false
var death_sequence := 0
## True during the Better Way fight against MAJ: there are no Hearts; every hit takes out the robot in play, and the
## player has `lives` more robots to send in, one form after the other.
var better_way_rules_active := false
## Robots still waiting to be sent in. Zero means the robot in play is the last one.
var lives := 0
var _better_way_spawn_center := Vector2.ZERO
var damage_audio: AudioStreamPlayer
var dying_audio: AudioStreamPlayer
var _latest_checkpoint: Checkpoint
var _current_room: Node2D
## The Room (and Chapter) of the latest Chapter name shown; the name doesn't show again until another Room is entered.
var _latest_checkpoint_by_chapter := {}
var _death_chapter: Chapter
var _visit_timer := 0.0
var _camera_lock_polygon: Polygon2D
var _chapter_camera_bounds: Node2D
## Camera bounds polygons (global coordinates) of the chapters that have their own music, keyed by chapter name.
var _music_areas := {}
var _fade_rect: ColorRect
var _fade_tween: Tween
var _respawning := false
var _fading := false
var _first_spawn_done := false
var _restoring_progress := false
var _progress_messages: Array[String] = []
var _playing_progress_messages := false

func _ready() -> void:
	add_to_group("game")
	_create_fade_layer()
	_collect_music_areas()
	Music.set_area(&"")
	Music.play_regular_music()
	damage_audio = AudioStreamPlayer.new()
	damage_audio.stream = TAKE_DAMAGE_SOUND
	damage_audio.bus = &"SFX"
	damage_audio.volume_db = SoundLevels.db(&"take_damage")
	add_child(damage_audio)
	dying_audio = AudioStreamPlayer.new()
	dying_audio.stream = DYING_SOUND
	dying_audio.bus = &"SFX"
	dying_audio.volume_db = SoundLevels.db(&"dying")
	add_child(dying_audio)
	hud.set_health(health, MAX_HEALTH)
	character_manager.character_changed.connect(hud.set_characters)
	character_manager.recordings_changed.connect(hud.set_recorded)
	character_manager.shift_hold_progress.connect(hud.set_hold_progress)
	character_manager.shift_tapped.connect(hud.flash_active_card)
	hud.reorder_finished.connect(character_manager.set_shift_order)
	hud.set_characters(character_manager.loadout, character_manager.loadout[character_manager.current_character_index])
	pause_menu.restart_checkpoint_requested.connect(respawn)
	pause_menu.quick_travel_requested.connect(travel_to_checkpoint)
	debug_menu.all_checkpoints_toggled.connect(func(enabled: bool) -> void: all_checkpoints_unlocked = enabled)
	for child in get_children():
		if child is Chapter:
			chapters.append(child)
			checkpoints.append_array(child.get_checkpoints())
			child.checkpoint_reached.connect(_on_checkpoint_reached)
	if chapters.is_empty():
		push_error("Game needs at least one Chapter node (the first is the start).")
		return
	_watch_progress_boss()
	var saved_game := ProgressSave.get_game_data() if ProgressSave.consume_continue_request() else {}
	if bool(saved_game.get("available", false)):
		_restore_progress(saved_game)
	else:
		_set_chapter(chapters[0])
		respawn()

func _create_fade_layer() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_fade_rect)

func _physics_process(delta: float) -> void:
	damage_cooldown = maxf(0.0, damage_cooldown - delta)
	_update_current_chapter()
	_update_current_room()
	_update_area_music()
	_visit_timer -= delta
	if _visit_timer <= 0.0:
		_visit_timer = ROOM_VISIT_INTERVAL
		update_visited_rooms()

func _collect_music_areas() -> void:
	for area_name: StringName in Music.AREA_NAMES:
		var polygon := get_node_or_null(NodePath("CameraBounds/%s" % area_name)) as Polygon2D
		if polygon != null:
			_music_areas[area_name] = polygon.global_transform * polygon.polygon

## Plays the music of the camera bounds polygon the player is inside, and the default BGM outside all of them.
func _update_area_music() -> void:
	var player := get_active_player()
	if player == null:
		return
	var current := &""
	if current_chapter != null and Music.AREA_NAMES.has(current_chapter.name):
		current = current_chapter.name
	else:
		var point := player.get_center()
		for area_name: StringName in _music_areas:
			if Geometry2D.is_point_in_polygon(point, _music_areas[area_name]):
				current = area_name
				break
	Music.set_area(current)

func _unhandled_input(event: InputEvent) -> void:
	if OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R:
		respawn()
		get_viewport().set_input_as_handled()

## Puts the player back at the latest checkpoint they reached in the Chapter they are in (or died in),
## or at the latest checkpoint overall if that Chapter has none. Call this when the player dies.
func respawn() -> void:
	if current_chapter == null:
		return
	var chapter := _death_chapter
	if chapter == null:
		var player := get_active_player()
		if player != null:
			chapter = get_chapter_at(player.global_position)
	_respawn_at(_get_respawn_position(chapter))

## Quick Travel: puts the player at a checkpoint and makes it their latest one.
func travel_to_checkpoint(checkpoint: Checkpoint) -> void:
	checkpoint.reach()
	_respawn_at(checkpoint.get_respawn_position())

func is_checkpoint_available(checkpoint: Checkpoint) -> bool:
	return checkpoint.reached or all_checkpoints_unlocked

## The Chapter whose Rooms contain a global position (or are closest to it, within CHAPTER_LOOKUP_MARGIN).
func get_chapter_at(point: Vector2) -> Chapter:
	var result: Chapter
	var closest := INF
	for chapter in chapters:
		var distance := chapter.get_distance_to_rooms(point)
		if distance < closest:
			closest = distance
			result = chapter
	return result if closest <= CHAPTER_LOOKUP_MARGIN else null

func _update_current_chapter() -> void:
	var player := get_active_player()
	if player == null:
		return
	var chapter := get_chapter_at(player.get_center())
	if chapter != null and chapter != current_chapter:
		_set_chapter(chapter)

## Time Shift recordings only last for the Room they were made in.
func _update_current_room() -> void:
	var player := get_active_player()
	if player == null:
		return
	var point := player.get_center()
	if is_instance_valid(_current_room) and RoomUtil.get_room_bounds(_current_room).has_point(point):
		return
	var room := RoomUtil.find_room_at(chapters, point)
	if room == null or room == _current_room:
		return
	var left_a_room := _current_room != null
	_current_room = room
	if left_a_room:
		character_manager.clear_recordings()

## Records the Ruins Map room the player is standing in.
func update_visited_rooms() -> void:
	var player := get_active_player()
	if player == null:
		return
	var room := RuinsMap.find_room_at(chapters, player.global_position, ROOM_VISIT_MARGIN)
	if room != null:
		visited_rooms[RuinsMap.room_key(room)] = true

func show_progress_message(message: String) -> void:
	_progress_messages.append(message)
	_drain_progress_messages()

## Shows `message` once every dialogue, cutscene and scripted travel that follows an unlock has finished and the
## player has their controls back.
func show_progress_message_when_story_is_over(message: String) -> void:
	var calm_frames := 0
	while calm_frames < STORY_CALM_FRAMES:
		await get_tree().process_frame
		calm_frames = 0 if _is_story_sequence_active() else calm_frames + 1
	show_progress_message(message)

func show_artifact_and_upgrade_unlocked() -> void:
	show_progress_message("Artifact Found")
	match Economy.collectibles_gathered:
		10:
			show_progress_message("Shift Jump Unlocked")
		20:
			show_progress_message("Rocket Jump Unlocked")
		25:
			show_progress_message("Angled Toss Unlocked")
		_:
			show_progress_message("Upgrade   Unlocked")

func _drain_progress_messages() -> void:
	if _playing_progress_messages:
		return
	_playing_progress_messages = true
	while not _progress_messages.is_empty():
		while _is_text_box_up_or_coming():
			await get_tree().process_frame
		chapter_reveal.show_chapter(_progress_messages.pop_front())
		await chapter_reveal.wait_until_finished()
	_playing_progress_messages = false

# A DialogueBox or TutorialExplainer is on screen, or a StoryTrigger is about to open one.
func _is_text_box_up_or_coming() -> bool:
	if get_tree().get_first_node_in_group(TEXT_BOX_GROUP) != null:
		return true
	for node in get_tree().get_nodes_in_group(STORY_TRIGGER_GROUP):
		if node.call("is_playing_or_about_to_play"):
			return true
	return false

# Text boxes, StoryTriggers, pauses (menus, cutscenes), scripted input locks or screen fades are in the way.
func _is_story_sequence_active() -> bool:
	return (
		_is_text_box_up_or_coming()
		or get_tree().paused
		or get_viewport().is_input_disabled()
		or is_screen_transitioning()
		or is_dying
	)

func _restore_progress(data: Dictionary) -> void:
	_restoring_progress = true
	Story.restore_active_links()
	chapter3_boss_defeated = bool(data.get("chapter3_boss_defeated", false))
	for room_key: String in data.get("visited_rooms", {}):
		visited_rooms[room_key] = true
	var reached_checkpoints: Array = data.get("reached_checkpoints", [])
	for reached_checkpoint in checkpoints:
		if reached_checkpoints.has(str(get_path_to(reached_checkpoint))):
			reached_checkpoint.reach()
	var saved_chapter_checkpoints: Dictionary = data.get("latest_checkpoint_by_chapter", {})
	for chapter in chapters:
		var saved_checkpoint_path := str(saved_chapter_checkpoints.get(str(get_path_to(chapter)), ""))
		for candidate_checkpoint in checkpoints:
			if candidate_checkpoint.reached and str(get_path_to(candidate_checkpoint)) == saved_checkpoint_path:
				_latest_checkpoint_by_chapter[chapter] = candidate_checkpoint
				break
	var latest_path := str(data.get("latest_checkpoint", ""))
	var latest_checkpoint: Checkpoint
	for candidate_checkpoint in checkpoints:
		if str(get_path_to(candidate_checkpoint)) == latest_path:
			latest_checkpoint = candidate_checkpoint
			break
	_restoring_progress = false
	if latest_checkpoint == null:
		_set_chapter(chapters[0])
		respawn()
		return
	_latest_checkpoint = latest_checkpoint
	var checkpoint_chapter: Chapter
	for chapter in chapters:
		if chapter.is_ancestor_of(latest_checkpoint):
			checkpoint_chapter = chapter
			break
	if checkpoint_chapter != null:
		_latest_checkpoint_by_chapter[checkpoint_chapter] = latest_checkpoint
		_set_chapter(checkpoint_chapter)
	_respawn_at(latest_checkpoint.get_respawn_position())

func _respawn_at(spawn_position: Vector2) -> void:
	if _respawning:
		return
	_respawning = true
	if _first_spawn_done:
		await _fade_screen(1.0, RESPAWN_FADE_OUT_TIME)
	_first_spawn_done = true
	_death_chapter = null
	is_dying = false
	death_sequence += 1
	character_manager.respawn_at(spawn_position)
	_reset_level_state()
	end_better_way_rules()
	health = MAX_HEALTH
	hud.set_health(health, MAX_HEALTH)
	damage_cooldown = 0.0
	player_respawned.emit()
	_respawning = false
	_fade_screen(0.0, RESPAWN_FADE_IN_TIME)

# Brings the world back to its starting state while the screen is black: spawned enemies and their
# projectiles disappear, and keys that haven't been used up return to where they started.
func _reset_level_state() -> void:
	for spawner in get_tree().get_nodes_in_group("enemy_spawner"):
		spawner.clear_enemies()
	for projectile in get_tree().get_nodes_in_group("enemy_projectile"):
		projectile.queue_free()
	for carryable in get_tree().get_nodes_in_group("carryable"):
		carryable.reset_to_home()
	for trigger in get_tree().get_nodes_in_group("ambush_trigger"):
		trigger.reset()

func _fade_screen(alpha: float, duration: float) -> void:
	if _fade_tween != null:
		_fade_tween.kill()
	_fading = true
	_fade_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_fade_tween.tween_property(_fade_rect, "color:a", alpha, duration)
	await _fade_tween.finished
	_fading = false

## Fades the screen to black (and back in) for scripted moments, even while the game is paused. Returns once done.
func fade_to_black(duration: float) -> void:
	await _fade_screen(1.0, duration)

func fade_from_black(duration: float) -> void:
	await _fade_screen(0.0, duration)

## True while the player is being put at a checkpoint and the screen is still fading out or back in.
func is_screen_transitioning() -> bool:
	return _respawning or _fading

## The checkpoint standing in a Room of the Ruins Map (like "Chapter1" / "Room3"), or null if it has none.
func get_checkpoint_in_room(
	chapter_name: StringName,
	room_name: StringName,
	checkpoint_name: StringName = &"",
) -> Checkpoint:
	var room := get_node_or_null(NodePath("%s/%s" % [chapter_name, room_name])) as Node2D
	if room == null:
		return null
	for checkpoint in checkpoints:
		if checkpoint_name != &"" and checkpoint.name != checkpoint_name:
			continue
		if RuinsMap.get_checkpoint_room(chapters, checkpoint) == room:
			return checkpoint
	return null

## Quick Travel without the player's hands on it: the pause menu opens by itself, goes to Quick Travel, picks the
## checkpoint of the Room and travels there. The inputs are locked meanwhile. Returns once the travel has been requested.
func start_scripted_quick_travel(
	chapter_name: StringName,
	room_name: StringName,
	checkpoint_name: StringName = &"",
) -> void:
	var checkpoint := get_checkpoint_in_room(chapter_name, room_name, checkpoint_name)
	if checkpoint == null:
		var requested_checkpoint := "checkpoint" if checkpoint_name == &"" else "checkpoint '%s'" % checkpoint_name
		push_error("No %s found in %s/%s for the Quick Travel." % [requested_checkpoint, chapter_name, room_name])
		return
	# The checkpoint has to be reached to show up in the Quick Travel map.
	checkpoint.reach()
	await pause_menu.play_scripted_quick_travel(checkpoint)

func _get_respawn_position(chapter: Chapter) -> Vector2:
	var checkpoint := _latest_checkpoint_by_chapter.get(chapter) as Checkpoint
	if checkpoint == null:
		checkpoint = _latest_checkpoint
	if checkpoint != null:
		return checkpoint.get_respawn_position()
	return chapters[0].get_spawn_position()

func _watch_progress_boss() -> void:
	var chapter := get_node_or_null(NodePath(MAP_PROGRESS_CHAPTER)) as Chapter
	if chapter == null:
		return
	for area in chapter.find_children("*", "Area2D", true, false):
		if area.has_signal("boss_defeated"):
			area.connect("boss_defeated", func() -> void:
				chapter3_boss_defeated = true
				if _latest_checkpoint != null:
					_save_checkpoint_progress()
			)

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
	# A Shift Cancelled form takes no damage, but any hit interrupts the rest of its action.
	if is_instance_valid(player) and player.lingering:
		lingering_form_hit(player)
		return false
	if is_dying or _respawning or player != character_manager.active_player or damage_cooldown > 0.0:
		return false
	if better_way_rules_active:
		# The Alien, freed for a Hack Moment, can't be hit: no robot to lose.
		if bool(character_manager.call("is_form_held")):
			return false
		damage_audio.play()
		if lives > 0:
			_lose_robot(player)
		else:
			health = 0
			_start_dying(player)
		return true
	player.apply_damage_feedback(source)
	damage_audio.play()
	health -= 1
	hud.set_health(health, MAX_HEALTH)
	damage_cooldown = DAMAGE_COOLDOWN
	if health <= 0:
		_start_dying(player)
	return true

## Called when a form that has been tagged out, and is still on screen (lingering), is hit. In the Better Way fight
## that form is lost along with one of the robots waiting to be sent in; otherwise it just stops what it was doing.
func lingering_form_hit(player: PlayerCharacter) -> void:
	if not is_instance_valid(player) or not player.lingering:
		return
	if not better_way_rules_active:
		player.end_lingering()
		return
	if player.has_meta(LOST_FORM_META):
		return
	player.set_meta(LOST_FORM_META, true)
	damage_audio.play()
	_spend_life()
	player.collision_layer = 0
	player.begin_dying()
	get_tree().create_timer(PlayerCharacter.DEATH_ANIMATION_DURATION, false).timeout.connect(func() -> void:
		if is_instance_valid(player):
			player.end_lingering()
	)

## Kills the active player outright, whatever their health (bottomless pits, instant-kill traps). In the Better Way
## fight the pit only takes the robot in play, unless there are none left to send in.
func kill_player(player: PlayerCharacter) -> void:
	if is_dying or _respawning or player != character_manager.active_player:
		return
	# The Alien, freed for a Hack Moment, that walks into a pit is put back in the middle of the level.
	if better_way_rules_active and bool(character_manager.call("is_form_held")):
		character_manager.call("drop_in_form", "alien", _better_way_spawn_center)
		return
	if better_way_rules_active and lives > 0:
		damage_audio.play()
		_lose_robot(player)
		return
	health = 0
	hud.set_health(health, MAX_HEALTH)
	_start_dying(player)

## Starts the Better Way fight rules (see better_way_rules_active) with `starting_lives` robots in reserve. Robots
## that are lost are replaced by the next form standing at `spawn_center`. The rules end when the player is put back
## at a checkpoint, or with end_better_way_rules().
func begin_better_way_rules(starting_lives: int, spawn_center: Vector2) -> void:
	better_way_rules_active = true
	lives = maxi(starting_lives, 0)
	_better_way_spawn_center = spawn_center
	damage_cooldown = 0.0
	character_manager.call("set_better_way_rules", true, lives > 0)
	hud.set_lives(lives, true)

func end_better_way_rules() -> void:
	if not better_way_rules_active:
		return
	better_way_rules_active = false
	lives = 0
	character_manager.call("set_better_way_rules", false, true)
	hud.set_lives(0, false)
	hud.set_health(health, MAX_HEALTH)

func _spend_life() -> void:
	lives = maxi(lives - 1, 0)
	character_manager.call("set_better_way_rules", true, lives > 0)
	hud.set_lives(lives, true)

# The robot in play goes down; the next form takes its place in the middle of the level.
func _lose_robot(player: PlayerCharacter) -> void:
	_spend_life()
	is_dying = true
	player.begin_dying()
	dying_audio.play()
	death_sequence += 1
	var sequence := death_sequence
	await get_tree().create_timer(PlayerCharacter.DEATH_ANIMATION_DURATION, false).timeout
	if sequence != death_sequence or not better_way_rules_active:
		return
	character_manager.call("spawn_next_robot_at", _better_way_spawn_center)
	is_dying = false
	damage_cooldown = DAMAGE_COOLDOWN
	robot_replaced.emit()

func _start_dying(player: PlayerCharacter) -> void:
	is_dying = true
	_death_chapter = get_chapter_at(player.global_position)
	player.begin_dying()
	dying_audio.play()
	death_sequence += 1
	_respawn_after_death(death_sequence)

func _respawn_after_death(sequence: int) -> void:
	await get_tree().create_timer(DEATH_RESPAWN_DELAY, false).timeout
	if is_dying and sequence == death_sequence:
		respawn()

func _on_checkpoint_reached(chapter: Chapter, checkpoint: Checkpoint) -> void:
	_latest_checkpoint = checkpoint
	_latest_checkpoint_by_chapter[chapter] = checkpoint
	if not _restoring_progress:
		_save_checkpoint_progress()
	# Checkpoints only move the game's current chapter forward.
	if chapters.find(chapter) > chapters.find(current_chapter):
		_set_chapter(chapter)

func _save_checkpoint_progress() -> void:
	var reached_checkpoints: Array[String] = []
	for checkpoint in checkpoints:
		if checkpoint.reached:
			reached_checkpoints.append(str(get_path_to(checkpoint)))
	var latest_by_chapter: Dictionary = {}
	for chapter: Chapter in _latest_checkpoint_by_chapter:
		var checkpoint := _latest_checkpoint_by_chapter[chapter] as Checkpoint
		if checkpoint != null:
			latest_by_chapter[str(get_path_to(chapter))] = str(get_path_to(checkpoint))
	ProgressSave.save_game_data({
		"latest_checkpoint": str(get_path_to(_latest_checkpoint)),
		"reached_checkpoints": reached_checkpoints,
		"latest_checkpoint_by_chapter": latest_by_chapter,
		"visited_rooms": visited_rooms.duplicate(true),
		"chapter3_boss_defeated": chapter3_boss_defeated,
	})

## A Chapter's name shows only the first time the player enters it in the whole playthrough.
func _set_chapter(chapter: Chapter) -> void:
	if chapter == current_chapter:
		return
	current_chapter = chapter
	chapter_changed.emit(chapter)
	if not chapter.show_chapter_reveal:
		return
	var key := str(get_path_to(chapter))
	if Story.has_chapter_revealed(key):
		return
	Story.mark_chapter_revealed(key)
	show_progress_message(chapter.chapter_title)
