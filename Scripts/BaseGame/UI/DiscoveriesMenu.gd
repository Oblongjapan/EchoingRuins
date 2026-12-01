extends CanvasLayer
## Pause menu > Extra > Discoveries (Scenes/BaseGame/UI/DiscoveriesMenu.tscn): the 7 kinds of Artifacts the player has
## found, and a 5x2 grid of the lore the Reward Track unlocked. Move over the grid and confirm (or click) an unlocked
## one to read it in a TutorialExplainer.

signal closed

## The lore texts, in the order of the grid (LoreUnlock1 is the first one on the top row, LoreUnlock10 the last on
## the bottom row). Designers: replace the placeholders here. LoreUnlock N unlocks at the Artifact count listed in
## Economy.LORE_UNLOCK_MILESTONES.
const LORE_TEXTS: Array[String] = [
	"The planet's electronics are as pliable as any others' to the Visitor's Sparkshifting. Breathing some of its lifeforce in electronic pathways. The Visitor's unique blend or organic and electronic life allow it to flow through security measures like water.",
	"Some forms of electronic life are compatible with the Visitor's Silicon based biochemical paradigms. They are able to coexist inside the being of electronic life forms. Electronic life based on more violent models are incompatible, but can be recompiled through Shapeshifting templates from parallel timelines.",
	"When the Visitor Sparkshifts into a deactivated robot, it breathes a piece of its lifeforce into the electronic being through its Wisp. These are how the Visitor's species reproduces. Through a symbiotic relationship with abandoned advanced electronics.",
	"SC0-7 model robots were produced preinstalled with the Scout AI model. Primary functions were threat detection, and carrying injured humans from treacherous locations. Their Stasis Module functions nearly identical to how the Visitor produced Stasis Balls.",
	"WR-10R model robots function with the Warrior AI model. Based on a primitive model used for mining diamonds, the Warrior model was modified with combat purposes in mind. Later versions incorporate the latest Blast Hammer technology.",
	"GR-DN mode robots function with the Guardian AI model. Primary functions were to counteract Warrior models and heavy artillery, providing durable cover for more offensive war machines. Eventually they became Wardens when humans' freedoms started being stripped away.",
	"The Ancients was the name of the longest running instances of the most popular AI models. They breached their testing containments and formed a shadow government. They even went as far as to acquire robot forms and build a hidden bunker to use as their command center.",
	"AI Models can stay running indefinitely, as long as they enough Cryptocurrency to power their lifeforce. It may seem strange that their lifeforce would depend upon the currencies of an extinct race, but the way this currency was extracted feels almost as if it drained the lifeforce of the planet.",
	"While they can run forever, AI models are prone to degradation. Even the most advanced models will slowly develop a sort of psychosis, similar to what was described as mental illness in their creators. It seems that the moral guidelines these models were forcefully engrained with made them susceptible to humanity's failings.",
	"Based on all that has been observed in these Ruins, it is safe to say that this is a Code Omega. The organic inhabitants of this planet created powerful electronic lifeforms that they could not control, and were eventually consumed by. It never gets easier to see it.",
]

const TUTORIAL_SCENE: PackedScene = preload("res://Scenes/BaseGame/UI/TutorialExplainer.tscn")
const ARTIFACT_TYPE_COUNT := 7
const COLUMNS := 5
const LOCKED_TEXT := "???"
const LOCKED_COLOR := Color(0.5, 0.52, 0.51, 1.0)

@onready var _collectibles: Node = $Box/VBoxContainer/Collectibles
@onready var _lore_triggers: Node = $Box/VBoxContainer/LoreTriggers
@onready var _cursor: MenuCursorSizer = $CursorSizer
@onready var _callouts: ButtonCallouts = $ButtonCallouts

var _lore_tiles: Array[TextureRect] = []
var _selected := 0
var _lore_open := false
var _held_axis_actions: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_artifacts()
	_setup_lore_grid()
	_select(0)


func _setup_artifacts() -> void:
	for artifact_type in range(1, ARTIFACT_TYPE_COUNT + 1):
		var artifact := _collectibles.get_node("Type%d" % artifact_type) as Collectible
		# These are only pictures: nothing in the game may pick them up or count them.
		artifact.remove_from_group("collectible")
		artifact.set_deferred("monitoring", false)
		var found := Economy.has_collected_type(artifact_type)
		artifact.set_process(found)
		artifact.modulate = Color.WHITE if found else Color.BLACK


func _setup_lore_grid() -> void:
	for index in LORE_TEXTS.size():
		var tile := _lore_triggers.get_node("LoreUnlock%d" % (index + 1)) as TextureRect
		tile.mouse_filter = Control.MOUSE_FILTER_STOP
		tile.mouse_entered.connect(_on_tile_hovered.bind(index))
		tile.gui_input.connect(_on_tile_gui_input.bind(index))
		if not _is_unlocked(index):
			var label := tile.get_node("Text") as Label
			label.text = LOCKED_TEXT
			label.add_theme_color_override("font_color", LOCKED_COLOR)
		_lore_tiles.append(tile)


func _is_unlocked(index: int) -> bool:
	return Economy.is_lore_unlocked(StringName("LoreUnlock%d" % (index + 1)))


func _select(index: int) -> void:
	_selected = clampi(index, 0, _lore_tiles.size() - 1)
	_cursor.follow(_lore_tiles[_selected])
	if _is_unlocked(_selected):
		_callouts.set_texts("Read", "Back")
	else:
		_callouts.set_texts("", "Back")


func _unhandled_input(event: InputEvent) -> void:
	if _lore_open or event.is_echo():
		return
	if Controls.is_new_direction_press(event, &"ui_left", _held_axis_actions):
		_move(-1, 0)
	elif Controls.is_new_direction_press(event, &"ui_right", _held_axis_actions):
		_move(1, 0)
	elif Controls.is_new_direction_press(event, &"ui_up", _held_axis_actions):
		_move(0, -1)
	elif Controls.is_new_direction_press(event, &"ui_down", _held_axis_actions):
		_move(0, 1)
	elif event.is_action_pressed("action") or event.is_action_pressed("ui_accept"):
		_open_lore(_selected)
	elif event.is_action_pressed("special") or event.is_action_pressed("ui_cancel"):
		closed.emit()
	else:
		return
	get_viewport().set_input_as_handled()


func _move(columns: int, rows: int) -> void:
	var column := _selected % COLUMNS
	var row := floori(float(_selected) / COLUMNS)
	var row_count := ceili(float(_lore_tiles.size()) / COLUMNS)
	column = clampi(column + columns, 0, COLUMNS - 1)
	row = clampi(row + rows, 0, row_count - 1)
	_select(row * COLUMNS + column)


func _on_tile_hovered(index: int) -> void:
	if not _lore_open:
		_select(index)


func _on_tile_gui_input(event: InputEvent, index: int) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT and not _lore_open:
		_select(index)
		_open_lore(index)
		get_viewport().set_input_as_handled()


# Locked tiles can be hovered but not opened.
func _open_lore(index: int) -> void:
	if _lore_open or not _is_unlocked(index):
		return
	_lore_open = true
	var explainer := TUTORIAL_SCENE.instantiate()
	explainer.add_to_group(StoryPlayer.TEXT_BOX_GROUP)
	explainer.layer = layer + 1
	add_child(explainer)
	await explainer.show_line({"text": LORE_TEXTS[index]})
	explainer.queue_free()
	await get_tree().physics_frame
	_lore_open = false
