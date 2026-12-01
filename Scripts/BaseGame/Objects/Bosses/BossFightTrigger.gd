@tool
extends Area2D
## Place this in a Room to start a boss fight. When the player walks into the trigger area it spawns
## the chosen boss at BossSpawnPoint, plays a short dialogue (the player and boss can't act during it),
## then starts the combat. Resize the CollisionShape2D so the player has to pass through it on the way
## into the boss room, and move BossSpawnPoint to where the boss's body center should start.
##
## The fight can be started again after the player respawns, until the boss is defeated.
##
## A boss can also have a play_intro_movement(player) method, which walks the player into position before the
## dialogue (it must emit intro_movement_finished when it is done). MAJ uses it.
##
## The intro is a list of texts like a StoryTrigger's, each with its own speaker, followed by any StoryTriggers
## (with Manual Start) whose Link ID is on, so the story can give a fight a different intro per ending.

signal boss_defeated

const INPUT_BLOCKER_SCRIPT := preload("res://Scripts/BaseGame/UI/InputBlocker.gd")
const UNLOCK_ROBOT_SCENE := preload("res://Scenes/BaseGame/Objects/Interactables/UnlockRobot.tscn")
## Physics layer 4: the player collides with it, enemies don't.
const PLAYER_BLOCK_LAYER := 8
## Seconds the camera takes to pan to the middle of the room before the intro dialogue.
const CAMERA_PAN_TIME := 1.0
const TILE_HEIGHT := 16.0

## Which boss appears. Any scene whose script extends BossEnemy.gd works.
@export var boss_scene: PackedScene
## Seals every doorway of the Room with invisible collision while the fight lasts, and keeps the camera
## inside the Room so it doesn't pan over the rooms beside it. Both end when the boss is defeated or the player respawns.
@export var seal_room := false
## Starts the fight once the player is standing on the ground inside the area, rather than the moment they touch it.
## Use it with an area that covers the whole room for a boss the player drops in on.
@export var require_landing := false
## Fade the regular track when the player enters the trigger, before the intro starts.
@export var fade_music_before_intro := true
@export_group("Intro Dialogue")
## The texts that play before the fight, in order. Each has a speaker (BOSS is this fight's boss) and can use the
## DialogueBox or the TutorialExplainer. Leave it empty for no dialogue.
@export var intro_dialogue: Array[StoryText] = []
## Seconds after each text appears during which clicks are ignored.
@export_range(0.0, 2.0, 0.05, "suffix:s") var click_cooldown := StoryPlayer.DEFAULT_CLICK_COOLDOWN
## Raises the camera this many tiles above the middle of the room during the intro, so the DialogueBox doesn't
## cover the characters.
@export_range(0.0, 10.0, 0.5, "suffix:tiles") var intro_camera_raise_tiles := 0.0
## StoryTriggers in the Room (with Manual Start) played after the intro texts. The first one whose Link ID is on
## plays, so list one per version of the intro.
@export var intro_story_triggers: Array[NodePath] = []
@export_group("Defeat")
## Replaces the defeated boss with an UnlockRobot station once it has finished landing. The station plays the
## unlocking Hack Moment and unlocks the form below.
@export var spawn_unlock_station := false
@export var unlock_station_form := UnlockRobot.Form.WARRIOR_PLUS
## StoryTriggers in the Room (with Manual Start) played after the final blow, for a boss with a story ending (MAJ).
## The first one whose Link ID is on plays.
@export var outro_story_triggers: Array[NodePath] = []
@export_group("")

var _fight_started := false
var _is_boss_defeated := false
var _boss: Node
var _seal: StaticBody2D

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	set_process(false)
	set_physics_process(require_landing)
	body_entered.connect(_on_body_entered)
	if Story.has_boss_been_defeated(_get_boss_key()):
		_is_boss_defeated = true
		if spawn_unlock_station:
			call_deferred("_restore_unlock_station")

func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint() or _fight_started or _is_boss_defeated:
		return
	var player := RoomUtil.get_active_player(get_tree())
	if player != null and player.is_on_floor() and overlaps_body(player):
		_trigger_fight()

func _on_body_entered(body: Node2D) -> void:
	if require_landing or _fight_started or _is_boss_defeated or body != RoomUtil.get_active_player(get_tree()):
		return
	_trigger_fight()

func _start_fight() -> void:
	var boss: Node = null
	if boss_scene != null:
		boss = boss_scene.instantiate()
	if boss == null or not boss is Node2D or not boss.has_method("begin_combat"):
		push_error("%s: boss_scene must be a boss scene." % name)
		if boss != null:
			boss.queue_free()
		Music.play_regular_music()
		_fight_started = false
		_set_fight_active(false)
		return
	_boss = boss
	boss.connect("defeated", _on_boss_defeated)
	if boss.has_signal("came_to_rest"):
		boss.connect("came_to_rest", _on_boss_came_to_rest)
	if spawn_unlock_station:
		boss.set("hack_moment_replaced", true)
	if not outro_story_triggers.is_empty():
		boss.set("defeat_outro", _play_outro)
	get_parent().add_child(boss)
	(boss as Node2D).global_position = ($BossSpawnPoint as Node2D).global_position
	boss.reset_physics_interpolation()

	var game := get_tree().get_first_node_in_group("game")
	if game != null and game.has_signal("player_respawned") and not game.is_connected("player_respawned", _on_player_respawned):
		game.connect("player_respawned", _on_player_respawned)

	if seal_room:
		_seal_room()

	if boss.has_method("play_intro_movement"):
		var blocker := INPUT_BLOCKER_SCRIPT.new()
		add_child(blocker)
		boss.tree_exited.connect(blocker.queue_free)
		boss.call("play_intro_movement", RoomUtil.get_active_player(get_tree()))
		await Signal(boss, "intro_movement_finished")
		blocker.queue_free()

	if boss.has_method("prepare_intro"):
		boss.call("prepare_intro", RoomUtil.get_active_player(get_tree()))

	get_tree().paused = true
	if game is Game:
		var room := RoomUtil.get_room(self)
		var focus := RoomUtil.get_room_bounds(room).get_center() if room != null else (boss as Node2D).global_position
		focus.y -= intro_camera_raise_tiles * TILE_HEIGHT
		await (game as Game).pan_camera_to(focus, CAMERA_PAN_TIME)

	await StoryPlayer.play(self, intro_dialogue, click_cooldown, boss)
	await _play_story_trigger(intro_story_triggers)
	get_tree().paused = false
	if is_instance_valid(boss):
		Music.play_boss_music()
		boss.call("begin_combat")

func _on_boss_defeated(_defeated_boss: Node) -> void:
	_set_fight_active(false)
	Music.play_regular_music()
	_is_boss_defeated = true
	Story.mark_boss_defeated(_get_boss_key())
	_release_room()
	boss_defeated.emit()

func _restore_unlock_station() -> void:
	for child in get_parent().get_children():
		if child is UnlockRobot:
			return
	var station := UNLOCK_ROBOT_SCENE.instantiate() as UnlockRobot
	station.form = unlock_station_form
	get_parent().add_child(station)
	station.global_position = ($BossSpawnPoint as Node2D).global_position

func _get_boss_key() -> String:
	return str(get_path())

# Plays the first available StoryTrigger of a list, and returns once it has finished.
func _play_story_trigger(paths: Array[NodePath]) -> void:
	for path in paths:
		var story_trigger := get_node_or_null(path) as StoryTrigger
		if story_trigger != null and story_trigger.is_available():
			await story_trigger.play()
			return

# A boss with a story ending waits for this after its final blow.
func _play_outro() -> void:
	await _play_story_trigger(outro_story_triggers)

# The defeated boss turns into an UnlockRobot station once it has landed.
func _on_boss_came_to_rest(resting_boss: Node) -> void:
	if spawn_unlock_station:
		_replace_boss_with_station.call_deferred(resting_boss)

func _replace_boss_with_station(resting_boss: Node) -> void:
	if not is_instance_valid(resting_boss):
		return
	var station := UNLOCK_ROBOT_SCENE.instantiate() as UnlockRobot
	station.form = unlock_station_form
	resting_boss.get_parent().add_child(station)
	station.global_position = (resting_boss as Node2D).global_position
	station.use_sprite_of(resting_boss.get("animated_sprite") as AnimatedSprite2D)
	resting_boss.queue_free()
	_boss = null

func _trigger_fight() -> void:
	_fight_started = true
	_set_fight_active(true)
	if fade_music_before_intro:
		Music.fade_out(3.0)
	_start_fight.call_deferred()

# Quick Travel is blocked while a fight is on.
func _set_fight_active(active: bool) -> void:
	var game := get_tree().get_first_node_in_group("game") as Game
	if game != null:
		game.boss_fight_active = active

# If the player dies mid-fight the boss is removed and the trigger is armed again.
func _on_player_respawned() -> void:
	if _is_boss_defeated or not _fight_started:
		return
	_set_fight_active(false)
	Music.play_regular_music()
	if is_instance_valid(_boss):
		_boss.queue_free()
	_boss = null
	_release_room()
	_fight_started = false

func _seal_room() -> void:
	var room := RoomUtil.get_room(self)
	if room == null or _seal != null:
		return
	_seal = StaticBody2D.new()
	_seal.name = "BossRoomSeal"
	_seal.collision_layer = PLAYER_BLOCK_LAYER
	_seal.collision_mask = 0
	room.add_child(_seal)
	for doorway in RoomUtil.get_open_edge_tiles(room):
		var shape := CollisionShape2D.new()
		var rectangle := RectangleShape2D.new()
		rectangle.size = doorway.size
		shape.shape = rectangle
		_seal.add_child(shape)
		shape.global_position = doorway.get_center()
	var game := get_tree().get_first_node_in_group("game")
	if game != null and game.has_method("lock_camera_to"):
		game.call("lock_camera_to", RoomUtil.get_room_bounds(room))

func _release_room() -> void:
	if _seal != null:
		_seal.queue_free()
		_seal = null
	if not seal_room:
		return
	var game := get_tree().get_first_node_in_group("game")
	if game != null and game.has_method("unlock_camera"):
		game.call("unlock_camera")

# Editor-only marker for the boss spawn point.
func _draw() -> void:
	if not Engine.is_editor_hint():
		return
	var spawn := get_node_or_null("BossSpawnPoint") as Node2D
	if spawn != null:
		draw_circle(spawn.position, 4.0, Color(1.0, 0.3, 0.3, 0.9))
		draw_line(Vector2.ZERO, spawn.position, Color(1.0, 0.3, 0.3, 0.4), 1.0)

func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		queue_redraw()
