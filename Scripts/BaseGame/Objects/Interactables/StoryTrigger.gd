@tool
class_name StoryTrigger
extends Area2D
## An invisible area that plays a story or tutorial event when the player is inside it. Place it in a Room and
## resize it with Area Size. Each StoryTrigger plays once.
##
## Link ID: when it isn't 0 the StoryTrigger only activates while that Link ID is on. Link IDs 1-69 are for Level
## Design (a Switch with the same link ID turns it on) and 70-99 are for the story (see Story.gd): a GlobalTrigger
## turns them on as the player unlocks things, and boss fights or other scripts can too.
##
## Text Display: up to 8 texts that play in order, each in a DialogueBox (with a speaker) or a TutorialExplainer. The
## player clicks through them, with a short cooldown between clicks so a double click can't skip anything.
##
## Cutscene: assign a StoryCutscene to show characters on screen that move between the texts.
##
## A StoryTrigger with Manual Start never reacts to the player. Something else calls play() on it, like a
## BossFightTrigger does for its intro and outro.

const MAX_TEXTS := 8
## Every StoryTrigger in the running game is in this group.
const GROUP := &"story_trigger"

## The area the player has to be in. The shape is centered on the StoryTrigger.
@export var area_size := Vector2(48.0, 48.0):
	set(value):
		area_size = value.max(Vector2.ONE)
		_apply_area_size()
## Only activates while this Link ID is on. 0 means always.
@export_range(0, 99, 1) var link_id := 0
## Never reacts to the player; waits for another node to call play().
@export var manual_start := false
## Plays every time it is asked to, even after it was seen (a boss fight's intro, which plays on each try).
@export var always_replay := false
@export_group("Text Display")
@export var show_text := true
## The texts that play in order (at most 8).
@export var texts: Array[StoryText] = []:
	set(value):
		texts = value
		if texts.size() > MAX_TEXTS:
			texts.resize(MAX_TEXTS)
## Seconds after each text appears during which clicks are ignored.
@export_range(0.0, 2.0, 0.05, "suffix:s") var click_cooldown := StoryPlayer.DEFAULT_CLICK_COOLDOWN
@export_group("Cutscene")
@export var use_cutscene := false
@export var cutscene: StoryCutscene
@export_group("When Finished")
## Turns this Link ID on once the StoryTrigger has finished. 0 does nothing.
@export_range(0, 99, 1) var link_id_on_complete := 0
## Unlocks the Quick Travel button of the pause menu, then opens the pause menu by itself and travels to the
## checkpoint in the Room below.
@export var quick_travel_after := false
@export var quick_travel_chapter: StringName = &"Chapter1"
@export var quick_travel_room: StringName = &"Room3"
@export var quick_travel_checkpoint_name: StringName = &""
@export_group("")

# Only one StoryTrigger plays at a time.
static var _busy := false

var _played := false
var _playing := false
# Switches (and anything else that signals through the switch link groups) holding this Link ID on.
var _switch_presses := 0


func _ready() -> void:
	_apply_area_size()
	if Engine.is_editor_hint():
		set_physics_process(false)
		return
	collision_layer = 0
	collision_mask = 1
	add_to_group(GROUP)
	_played = not always_replay and Story.has_trigger_played(_get_key())
	if link_id > 0:
		add_to_group(Door.LINK_GROUP_PREFIX + str(link_id))
	set_physics_process(not manual_start)


func _exit_tree() -> void:
	if _playing:
		_busy = false


## Whether the Link ID is on and the StoryTrigger hasn't played yet.
func is_available() -> bool:
	return not _played and _is_link_active()


## Whether the StoryTrigger is playing right now, or the player is standing in it and it is about to start.
func is_playing_or_about_to_play() -> bool:
	if _playing:
		return true
	if manual_start or not is_available():
		return false
	var player := RoomUtil.get_active_player(get_tree())
	return player != null and overlaps_body(player)


## Plays the text and cutscene, then applies what happens when finished. Returns once everything is over.
func play() -> void:
	if _played or _busy:
		return
	_busy = true
	_playing = true
	_played = true
	if not always_replay:
		Story.mark_trigger_played(_get_key())
	var tree := get_tree()
	var was_paused := tree.paused
	tree.paused = true

	var cutscene_player: StoryCutscenePlayer
	if use_cutscene and cutscene != null:
		cutscene_player = cutscene.create_player()
		await cutscene_player.start(cutscene, self)
	if show_text and not texts.is_empty():
		await StoryPlayer.play(self, texts, click_cooldown, null, cutscene_player)
	elif cutscene_player != null:
		await _run_all_moves(cutscene_player)
		await StoryPlayer.settle_input(self)
	if cutscene_player != null:
		await cutscene_player.finish()

	tree.paused = was_paused
	_playing = false
	_busy = false
	_played = not always_replay
	_finish()


# Switches and checkpoints with the same link ID turn the StoryTrigger on, like they open a Door.
func set_switch_pressed(pressed: bool) -> void:
	_switch_presses = maxi(_switch_presses + (1 if pressed else -1), 0)


func set_checkpoint_completed() -> void:
	set_switch_pressed(true)


func _physics_process(_delta: float) -> void:
	if _played or _busy or manual_start or not _is_link_active() or get_tree().paused:
		return
	var player := RoomUtil.get_active_player(get_tree())
	if player == null or not overlaps_body(player):
		return
	var game := get_tree().get_first_node_in_group("game") as Game
	if game != null and (game.is_dying or game.is_screen_transitioning()):
		return
	play()


func _finish() -> void:
	Story.set_link(link_id_on_complete)
	if not quick_travel_after:
		return
	Story.quick_travel_unlocked = true
	var game := get_tree().get_first_node_in_group("game") as Game
	if game != null:
		await game.start_scripted_quick_travel(
			quick_travel_chapter,
			quick_travel_room,
			quick_travel_checkpoint_name,
		)


func _run_all_moves(cutscene_player: StoryCutscenePlayer) -> void:
	var steps: Array[int] = []
	for move in cutscene.moves:
		if move != null and not steps.has(move.before_text):
			steps.append(move.before_text)
	steps.sort()
	for step in steps:
		await cutscene_player.run_moves(step)


func _is_link_active() -> bool:
	return link_id <= 0 or Story.is_link_active(link_id) or _switch_presses > 0


# Identifies this StoryTrigger in the run, so it doesn't play again after the game scene reloads.
func _get_key() -> String:
	return str(get_path())


func _apply_area_size() -> void:
	if not is_node_ready():
		return
	var collision := get_node_or_null("CollisionShape2D") as CollisionShape2D
	var rectangle := collision.shape as RectangleShape2D if collision != null else null
	if rectangle != null:
		rectangle.size = area_size
