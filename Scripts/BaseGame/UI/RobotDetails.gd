extends "res://Scripts/BaseGame/UI/TutorialExplainer.gd"
class_name RobotDetails

const STATIC_SHADER: Shader = preload("res://Assets/Tilemaps/UI/Recording Static.gdshader")
const FORM_NAMES := {
	"ALIEN": "Alien",
	"SCOUT": "Scout",
	"WARRIOR": "Warrior",
	"GUARDIAN": "Guardian",
}
const FORM_DESCRIPTIONS := {
	"ALIEN": "Visitor from beyond the stars. Adept at interacting with technology. Can't jump very well under GAIA's gravity. New form needed.",
	"SCOUT": "SC0-7 model robot. Excels at traversing difficult terrain quickly. Has a powerful jump and a stasis ball for freezing threats.",
	"WARRIOR": "WR-10R model robot. Excels at combat, clearing obstacles, or hitting switches from a distance.",
	"GUARDIAN": "GR-DN model robot. Excels at combat, hazard mitigation, and teammate transport.",
}
const FORM_DETAILS := {
	"ALIEN": [
		"Jump into the air. GAIA's gravity makes reaching a useful height difficult.",
		"Statis Ball allows hazards or enemies to be frozen in place and used as a platform.",
		"Drop Through platforms can be done by holding Down while pressing Jump. Only available on thin platforms.",
		"Angled Shot allows Stasis Ball to fire at an angle if Down is held when shooting.",
	],
	"SCOUT": [
		"Jump with the Scout's powerful legs that can reach heights that The Visitor's jump could not.",
		"Stasis Ball allows hazards or enemies to be frozen in place and used as a platform.",
		"Drop Through platforms can be done by holding Down while pressing Jump. Only available on thin platforms.",
		"Angled Shot allows Stasis Ball to fire at an angle if Down is held when shooting.",
	],
	"WARRIOR": [
		"Slash can quickly hit switches or enemies in front of the Warrior.",
		"Slash Combo performs 3 high damage attacks with lunging movement. Slow to start, but deadly.",
		"Blast Hammer allows the Warrior do destroy barriers by holding Down when pressing the Action input.",
		"Rocket Jump launches the Warrior high. into the air. Hold down while pressing Special to use.",
	],
	"GUARDIAN": [
		"Block Stance guards against hazards and enemies to the front. Can move slightly while in Block Stance.",
		"Shield Toss can hit switches or enemies, but it can also be used to provide a moving platform for allies.",
		"Kite Stance holds the shield above the Guardian's head for riding Updrafts. Hold Up when pressing Block Stance.",
		"Angled Toss the Shield higher or lower by holding Up or Down when pressing Special.",
	],
}
const DETAIL_PAGE_PATHS := {
	"ALIEN": "Box/PageDisplay/DetailsPageVisitor",
	"SCOUT": "Box/PageDisplay/DetailsPageScout",
	"WARRIOR": "Box/PageDisplay/DetailsPageWarrior",
	"GUARDIAN": "Box/PageDisplay/DetailsPageGuardian",
}
const DETAIL_SPRITE_PATHS := [
	"SpriteDemo/Variations/Sprite2D",
	"SpriteDemo/Variations2/Sprite2D",
	"SpriteDemo/Variations/Sprite2D2",
	"SpriteDemo/Variations2/Sprite2D2",
]

@onready var _main_page: Control = $Box/PageDisplay/MainPage
@onready var _main_name: Label = $Box/PageDisplay/MainPage/Name
@onready var _main_details: Label = $Box/PageDisplay/MainPage/Details
@onready var _scout_icon: Sprite2D = $Box/PageDisplay/MainPage/HBoxContainer/Scout
@onready var _warrior_icon: Sprite2D = $Box/PageDisplay/MainPage/HBoxContainer/Warrior
@onready var _guardian_icon: Sprite2D = $Box/PageDisplay/MainPage/HBoxContainer/Guardian
@onready var _cursor: MenuCursorSizer = $CursorSizer
@onready var _callouts: ButtonCallouts = $ButtonCallouts

var _selected_form := "SCOUT"
var _selected_detail := 0
var _showing_details := false
var _showing_visitor := false
var _held_axis_actions: Dictionary = {}
var _static_material := ShaderMaterial.new()


func _ready() -> void:
	super._ready()
	close_on_back_action = true
	_static_material.shader = STATIC_SHADER
	_update_robot_icons()
	_showing_visitor = not Economy.is_story_form_unlocked("SCOUT")
	for page_path: String in DETAIL_PAGE_PATHS.values():
		(get_node(page_path) as Control).hide()
	_format_input_callouts()
	Controls.input_method_changed.connect(_format_input_callouts)
	Controls.bindings_changed.connect(_format_input_callouts)
	if _showing_visitor:
		_show_details("ALIEN", true)
	else:
		_main_page.show()
		_update_main_page()


func _input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if _showing_details or _showing_visitor:
		if _is_new_direction_press(event, &"ui_left"):
			_move_detail_selection(-1, 0)
		elif _is_new_direction_press(event, &"ui_right"):
			_move_detail_selection(1, 0)
		elif _is_new_direction_press(event, &"ui_up"):
			_move_detail_selection(0, -1)
		elif _is_new_direction_press(event, &"ui_down"):
			_move_detail_selection(0, 1)
		elif not _showing_visitor and (event.is_action_pressed("special") or event.is_action_pressed("ui_cancel")):
			_show_main_page()
		elif event.is_action_pressed("action") or event.is_action_pressed("ui_accept"):
			get_viewport().set_input_as_handled()
		else:
			super._input(event)
			return
		get_viewport().set_input_as_handled()
		return

	if _is_new_direction_press(event, &"ui_left"):
		if _selected_form == "GUARDIAN":
			_selected_form = "SCOUT"
			_update_main_page()
		elif _selected_form == "SCOUT" and Economy.is_story_form_unlocked("WARRIOR"):
			_selected_form = "WARRIOR"
			_update_main_page()
	elif _is_new_direction_press(event, &"ui_right"):
		if _selected_form == "WARRIOR":
			_selected_form = "SCOUT"
			_update_main_page()
		elif _selected_form == "SCOUT" and Economy.is_story_form_unlocked("GUARDIAN"):
			_selected_form = "GUARDIAN"
			_update_main_page()
	elif event.is_action_pressed("action") or event.is_action_pressed("ui_accept"):
		_show_details(_selected_form)
	else:
		super._input(event)
		return
	get_viewport().set_input_as_handled()


func _is_new_direction_press(event: InputEvent, action: StringName) -> bool:
	if not event is InputEventJoypadMotion:
		return event.is_action_pressed(action)
	if event.is_action_released(action):
		_held_axis_actions.erase(action)
	if not event.is_action_pressed(action) or _held_axis_actions.has(action):
		return false
	_held_axis_actions[action] = true
	return true


func _update_robot_icons() -> void:
	_set_robot_icon(_scout_icon, "SCOUT", 0)
	_set_robot_icon(_warrior_icon, "WARRIOR", 1)
	_set_robot_icon(_guardian_icon, "GUARDIAN", 2)


func _set_robot_icon(icon: Sprite2D, form: String, frame: int) -> void:
	var unlocked := form == "SCOUT" or Economy.is_story_form_unlocked(form)
	icon.material = null if unlocked else _static_material
	icon.frame = frame
	icon.scale = Vector2.ONE * (1.2 if form == _selected_form else 1.0)
	icon.modulate = Color(1.0, 1.0, 0.65) if form == _selected_form else Color.WHITE


func _update_main_page() -> void:
	_main_name.text = FORM_NAMES[_selected_form]
	_main_details.text = FORM_DESCRIPTIONS[_selected_form]
	_set_robot_icon(_scout_icon, "SCOUT", 0)
	_set_robot_icon(_warrior_icon, "WARRIOR", 1)
	_set_robot_icon(_guardian_icon, "GUARDIAN", 2)
	var selected_icon := _scout_icon
	if _selected_form == "WARRIOR":
		selected_icon = _warrior_icon
	elif _selected_form == "GUARDIAN":
		selected_icon = _guardian_icon
	_cursor.follow_sprite(selected_icon)
	_callouts.set_texts("Details", "Back")


# The input labels of the details pages ("Action [Action]") show the key or button of the input method used last.
func _format_input_callouts() -> void:
	for page_path: String in DETAIL_PAGE_PATHS.values():
		for label_name in ["Name", "Name2"]:
			var label := get_node("%s/ButtonCallout/%s" % [page_path, label_name]) as Label
			if not label.has_meta("template"):
				label.set_meta("template", label.text)
			label.text = Controls.format_text(str(label.get_meta("template")))


func _show_details(form: String, visitor := false) -> void:
	_main_page.hide()
	_showing_details = not visitor
	_showing_visitor = visitor
	_selected_detail = 0
	var page := get_node(DETAIL_PAGE_PATHS[form]) as Control
	page.show()
	(page.get_node("Name") as Label).text = FORM_NAMES[form]
	_update_detail_page(form, page)
	_callouts.set_texts("", "Back")


func _show_main_page() -> void:
	_showing_details = false
	_showing_visitor = false
	for page_path: String in DETAIL_PAGE_PATHS.values():
		(get_node(page_path) as Control).hide()
	_main_page.show()
	_update_main_page()


func _update_detail_page(form: String, page: Control) -> void:
	(page.get_node("Details") as Label).text = FORM_DETAILS[form][_selected_detail]
	var index := 0
	for sprite_path: String in DETAIL_SPRITE_PATHS:
		var sprite := page.get_node(sprite_path) as Sprite2D
		sprite.scale = Vector2.ONE * (1.2 if index == _selected_detail else 1.0)
		sprite.modulate = Color(1.0, 1.0, 0.65) if index == _selected_detail else Color.WHITE
		index += 1
	_cursor.follow_sprite(page.get_node(DETAIL_SPRITE_PATHS[_selected_detail]) as Sprite2D)


func _move_detail_selection(horizontal: int, vertical: int) -> void:
	var next_detail := _selected_detail
	if horizontal != 0 and _selected_detail % 2 != (1 if horizontal > 0 else 0):
		next_detail += horizontal
	elif vertical != 0 and (_selected_detail < 2 if vertical > 0 else _selected_detail >= 2):
		next_detail += vertical * 2
	if next_detail == _selected_detail:
		return
	_selected_detail = next_detail
	var form := "ALIEN" if _showing_visitor else _selected_form
	_update_detail_page(form, get_node(DETAIL_PAGE_PATHS[form]) as Control)
