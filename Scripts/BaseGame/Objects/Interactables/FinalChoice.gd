@tool
class_name FinalChoice
extends Area2D
## The invisible spot where the player picks how the final chapter begins. Interacting with it opens a
## TutorialExplainer showing the Workers freed so far, the question and YES / NO buttons.
##
## With fewer than Workers Required freed Workers the question is "Confront MAJ without the support of the Robots?"
## (NO is selected at first). With enough it is "Show MAJ a better way?" (YES is selected at first).
## Confirming YES turns on the Confront or the Better Way Link ID, which decides what the StoryTriggers of the final
## boss room play, and erases the Terrain tiles that open the way down to it.
##
## It only works once its Link ID is on. Place it in a Room, set Terrain to that Room's terrain TileMapLayer and
## list the tiles to erase.

const TUTORIAL_SCENE := preload("res://Scenes/BaseGame/UI/TutorialExplainer.tscn")
const CONFRONT_QUESTION := "Confront MAJ without the support of the Robots?"
const BETTER_WAY_QUESTION := "Show MAJ a better way?"
const INTERACT_ACTION := &"interact"
# Ignores the interact button for a moment after the choice closes so the press can't open it again.
const REOPEN_LOCKOUT_MSEC := 400

## The size of the spot the player has to stand in.
@export var area_size := Vector2(16.0, 24.0):
	set(value):
		area_size = value.max(Vector2.ONE)
		_apply_area_size()
## The Link ID that has to be on for the spot to work. 0 means always.
@export_range(0, 99, 1) var link_id := 79
## Freed Workers it takes to show MAJ a better way.
@export_range(1, 99, 1) var workers_required := 20
## Turned on when the player confirms the Confront question.
@export_range(1, 99, 1) var confront_link_id := 80
## Turned on when the player confirms the Better Way question.
@export_range(1, 99, 1) var better_way_link_id := 81
@export_group("Opened Way")
## The Room's terrain tile layer that changes. Cells are in its own tile coordinates.
@export var terrain: TileMapLayer
## Tiles erased from the terrain once the player confirms.
@export var tiles_removed_on_confirm: Array[Vector2i] = []
@export_group("")

var _players: Array[Node2D] = []
var _running := false
var _done := false
var _reopen_at_msec := 0

@onready var _prompt: Label = get_node_or_null("InteractPrompt") as Label


func _ready() -> void:
	_apply_area_size()
	if Engine.is_editor_hint():
		set_process(false)
		return
	collision_layer = 0
	collision_mask = 1
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	Story.link_changed.connect(_on_link_changed)
	_done = Story.is_link_active(confront_link_id) or Story.is_link_active(better_way_link_id)
	if _done and terrain != null:
		for cell in tiles_removed_on_confirm:
			terrain.erase_cell(cell)


func _process(_delta: float) -> void:
	_update_prompt()
	if _is_ready_to_use() and not _players.is_empty() and Input.is_action_just_pressed(INTERACT_ACTION):
		_ask()


func _is_ready_to_use() -> bool:
	return not _running and not _done and Story.is_link_active(link_id) and Time.get_ticks_msec() >= _reopen_at_msec


func _ask() -> void:
	_running = true
	_update_prompt()
	var better_way := Economy.workers_unlocked >= workers_required
	var explainer := TUTORIAL_SCENE.instantiate()
	explainer.add_to_group(StoryPlayer.TEXT_BOX_GROUP)
	add_child(explainer)
	get_tree().paused = true
	var confirmed: bool = await explainer.ask_choice(
		"Freed Workers: %d/%d" % [Economy.workers_unlocked, workers_required],
		BETTER_WAY_QUESTION if better_way else CONFRONT_QUESTION,
		better_way,
	)
	explainer.queue_free()
	await StoryPlayer.settle_input(self)
	get_tree().paused = false
	_running = false
	_reopen_at_msec = Time.get_ticks_msec() + REOPEN_LOCKOUT_MSEC
	if confirmed:
		_confirm(better_way)


func _confirm(better_way: bool) -> void:
	# The choice isn't saved, so after closing the game the player returns to before it and can pick the other ending.
	ProgressSave.suspend_writes()
	_done = true
	_players.clear()
	_update_prompt()
	if terrain != null:
		for cell in tiles_removed_on_confirm:
			terrain.erase_cell(cell)
	Story.set_link(better_way_link_id if better_way else confront_link_id)


func _on_link_changed(_changed_link_id: int, _active: bool) -> void:
	_update_prompt()


func _on_body_entered(body: Node2D) -> void:
	var player := body as PlayerCharacter
	if player != null and not player.replaying and not _players.has(player):
		_players.append(player)


func _on_body_exited(body: Node2D) -> void:
	_players.erase(body)


func _update_prompt() -> void:
	if _prompt != null:
		_prompt.visible = _is_ready_to_use() and not _players.is_empty()


func _apply_area_size() -> void:
	if not is_node_ready():
		return
	var collision := get_node_or_null("CollisionShape2D") as CollisionShape2D
	var rectangle := collision.shape as RectangleShape2D if collision != null else null
	if rectangle != null:
		rectangle.size = area_size
