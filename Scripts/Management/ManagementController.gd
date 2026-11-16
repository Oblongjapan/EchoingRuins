extends Node2D
## Root script of Management.tscn. Runs Management Mode as soon as the scene starts.
##
## This script owns the generic machinery: the 3x3 tile grid and its staggered Flip animations,
## label visibility, the selection cursor and input. What each screen contains is described by
## "page" Dictionaries built in ManagementFlow.gd:
##   frames   : Array of 10 ints. Index 1-9 uses numpad notation (7 8 9 / 4 5 6 / 1 2 3), -1 keeps the tile's frame.
##   labels   : {label name: String or Callable returning a String}. Only these labels are visible.
##   actions  : {tile number: Callable} run when that tile is clicked, or confirmed with Z.
##   back     : (optional) Callable run by X / Esc, or by activating any tile showing the Back frame.
##   any      : (optional) Callable run when any tile is activated, replaces actions.
##   diagonals: (optional) false stops the cursor from reaching diagonal tiles.

const Data = preload("res://Scripts/Management/Data/ManagementData.gd")
const TileView = preload("res://Scripts/Management/UI/ManagementTileView.gd")
const Flow = preload("res://Scripts/Management/Systems/ManagementFlow.gd")
const Frames = preload("res://Scripts/Management/UI/ManagementFrames.gd")

const BACK_FRAME := Frames.BACK
const STAGGER := 0.1
## Middle tile first, then clockwise starting from the top.
const RING_ORDER := [5, 8, 9, 6, 3, 2, 1, 4, 7]
## Labels that sit only on the top row, which stays put while navigating a Task's submenus.
const TOP_ROW_LABELS := ["Usingle", "ULsingle", "ULwide", "Uhorizontal", "URsingle", "URwide"]
const CURSOR_COLOR := Color(1.0, 0.9, 0.1, 0.5)
const TILE_SIZE := 32.0

var data: Data
var flow: Flow
var page := {}
var busy := false
## The standard Management Mode layout: the 9 Map tiles.
var base_frames: Array = []

var tiles: Array = [null]
var labels := {}
var cursor: ColorRect
var chapter_label: Label
var currency_labels := {}
## Set before the scene enters the tree to use it only as a text screen (see BossDialogue.gd):
## just the tile grid, frame and labels run, not the Management simulation or its cursor.
var dialogue_mode := false


func _ready() -> void:
	if dialogue_mode:
		_setup_tiles()
		_setup_labels()
		_setup_framer()
		if chapter_label:
			chapter_label.text = ""
		var currencies := get_node_or_null("CurrenciesDisplay") as CanvasItem
		if currencies:
			currencies.visible = false
		return
	data = Data.new()
	data.link_economy(Economy)
	_setup_tiles()
	_setup_labels()
	_setup_framer()
	_setup_cursor()
	_setup_currencies()
	flow = Flow.new(self, data)
	flow.start()


func _setup_tiles() -> void:
	base_frames = [-1]
	for n in range(1, 10):
		var row := 3 - floori((n - 1) / 3.0)
		var column := (n - 1) % 3 + 1
		var sprite := get_node("Grid/Y%d/X%d" % [row, column]) as Sprite2D
		sprite.frame = Frames.map_frame(n)
		tiles.append(TileView.new(sprite))
		base_frames.append(sprite.frame)


func _setup_labels() -> void:
	for child in $Labels.get_children():
		if child is Label:
			labels[String(child.name)] = child
			child.visible = false


func _setup_framer() -> void:
	var placeholder := get_node_or_null("MenuFramer/DeleteMeLabel") as Label
	if placeholder:
		placeholder.visible = false
	chapter_label = get_node_or_null("MenuFramer/TopBar/TopStrip/Label") as Label
	if chapter_label:
		chapter_label.visible = true


func _setup_cursor() -> void:
	cursor = ColorRect.new()
	cursor.size = Vector2(TILE_SIZE, TILE_SIZE)
	cursor.color = CURSOR_COLOR
	cursor.z_index = 1
	cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cursor.visible = false
	add_child(cursor)


func _setup_currencies() -> void:
	var display := get_node_or_null("CurrenciesDisplay")
	if display == null:
		return
	for key in ["Population/Wisps", "Population/Workers", "Population/RobotForms",
			"Inventory/RobotFrames", "Inventory/FrameParts", "Inventory/Circuits", "Inventory/Ichor"]:
		currency_labels[key] = display.get_node_or_null("VBoxContainer/%s/Value" % key) as Label


func set_chapter_title(title: String) -> void:
	if chapter_label:
		chapter_label.text = title


## Changes the text of a label on the current page, for pages that need to react to an outcome.
func set_label_text(label_name: String, text: String) -> void:
	var page_labels: Dictionary = page["labels"]
	page_labels[label_name] = text


func set_page_instant(new_page: Dictionary) -> void:
	for n in range(1, 10):
		var frame: int = new_page["frames"][n]
		if frame >= 0:
			tiles[n].set_frame(frame)
	page = new_page
	_hide_all_labels()
	_show_labels()
	busy = false


## Flips tiles to match new_page. flip_top = false leaves the top row (tiles 7-9) alone,
## which is how Task submenus navigate. The staggered Flips all use the same speed.
func go_to(new_page: Dictionary, speed: int = TileView.FlipSpeed.FAST, flip_top: bool = true) -> void:
	busy = true
	_prepare_labels(new_page, flip_top)
	var order: Array[int] = []
	for n in RING_ORDER:
		if flip_top or n <= 6:
			order.append(n)
	var frames: Array = new_page["frames"]
	for i in order.size():
		var n: int = order[i]
		var end_frame: int = frames[n] if frames[n] >= 0 else tiles[n].target_frame
		tiles[n].flip(end_frame, speed, i * STAGGER)
	await get_tree().create_timer((order.size() - 1) * STAGGER + TileView.duration(speed) + 0.05).timeout
	for n in order:
		tiles[n].finish()
	page = new_page
	_show_labels()
	busy = false


## Flips only the given tiles ({tile number: frame}) at once, leaving labels and the rest of the grid alone.
func flip_tiles(changes: Dictionary, speed: int = TileView.FlipSpeed.FAST) -> void:
	busy = true
	for n: int in changes:
		tiles[n].flip(changes[n], speed)
	await get_tree().create_timer(TileView.duration(speed) + 0.05).timeout
	for n: int in changes:
		tiles[n].finish()
	busy = false


func _hide_all_labels() -> void:
	for label: Label in labels.values():
		label.visible = false


func _text_of(value: Variant) -> String:
	if value is Callable:
		return str((value as Callable).call())
	return str(value)


## Hides labels that are about to change. Top row labels survive when the top row does not flip.
func _prepare_labels(new_page: Dictionary, flip_top: bool) -> void:
	var wanted: Dictionary = new_page["labels"]
	for label_name: String in labels:
		var label: Label = labels[label_name]
		if not flip_top and label.visible and wanted.has(label_name) and label_name in TOP_ROW_LABELS:
			label.text = _text_of(wanted[label_name])
		else:
			label.visible = false


func _show_labels() -> void:
	var wanted: Dictionary = page["labels"]
	for label_name: String in wanted:
		var label := labels.get(label_name) as Label
		if label:
			label.text = _text_of(wanted[label_name])
			label.visible = true


func _process(delta: float) -> void:
	if dialogue_mode:
		return
	data.tick(delta)
	_refresh_currencies()
	if busy or page.is_empty():
		cursor.visible = false
		return
	_refresh_labels()
	_update_cursor()


func _refresh_labels() -> void:
	var wanted: Dictionary = page["labels"]
	for label_name: String in wanted:
		var label := labels.get(label_name) as Label
		if label == null:
			continue
		var text := _text_of(wanted[label_name])
		if label.text != text:
			label.text = text


func _refresh_currencies() -> void:
	var values := {
		"Population/Wisps": data.stock["wisps"],
		"Population/Workers": data.total_workers(),
		"Population/RobotForms": data.forms_count(),
		"Inventory/RobotFrames": data.stock["frames"],
		"Inventory/FrameParts": data.stock["parts"],
		"Inventory/Circuits": data.stock["circuits"],
		"Inventory/Ichor": data.stock["ichor"],
	}
	for key: String in values:
		var label := currency_labels.get(key) as Label
		if label and label.text != str(values[key]):
			label.text = str(values[key])


# --- Cursor and input ---

## Tile under the directional input being held. Middle tile when nothing is held.
func held_tile() -> int:
	var x := int(Input.is_action_pressed("ui_right")) - int(Input.is_action_pressed("ui_left"))
	var y := int(Input.is_action_pressed("ui_up")) - int(Input.is_action_pressed("ui_down"))
	if x != 0 and y != 0 and not page.get("diagonals", true):
		return 5
	return 5 + x + 3 * y


func _update_cursor() -> void:
	var actions: Dictionary = page.get("actions", {})
	cursor.visible = not actions.is_empty()
	if cursor.visible:
		cursor.global_position = tiles[held_tile()].sprite.global_position - Vector2(TILE_SIZE, TILE_SIZE) / 2.0
		cursor.modulate.a = 0.4 + 0.6 * absf(sin(Time.get_ticks_msec() / 1000.0 * PI * 2.0))


func tile_at(point: Vector2) -> int:
	var half := TILE_SIZE / 2.0
	for n in range(1, 10):
		var center: Vector2 = tiles[n].sprite.global_position
		if point.x >= center.x - half and point.x < center.x + half and point.y >= center.y - half and point.y < center.y + half:
			return n
	return 0


func activate(n: int) -> void:
	if page.has("any"):
		(page["any"] as Callable).call()
		return
	var actions: Dictionary = page.get("actions", {})
	if actions.has(n):
		(actions[n] as Callable).call()
	elif tiles[n].target_frame == BACK_FRAME:
		go_back()


func go_back() -> void:
	var back: Variant = page.get("back")
	if back is Callable:
		(back as Callable).call()


# _input rather than _unhandled_input: the MenuFramer ColorRects would otherwise swallow mouse clicks.
func _input(event: InputEvent) -> void:
	if busy or page.is_empty():
		return
	if event.is_action_pressed("action"):
		activate(held_tile())
	elif event.is_action_pressed("special") or event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		go_back()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var n := tile_at(get_global_mouse_position())
		if n > 0:
			activate(n)
