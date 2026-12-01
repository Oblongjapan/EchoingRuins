class_name ConfrontPlayer
extends StoryCutscenePlayer
## Stages the Confront ending's Intro and Outro in the boss room of MAJ (see ConfrontCutscene), like the other cutscenes:
## a picture of the Alien takes the place of the character the player controls, the Warrior, Scout and Guardian stand
## beside it as Time Shift echoes, and before each text everybody else turns to face whoever speaks it.
##
## In the Intro the DialogueBox sits along the bottom of the screen and MAJ fades in near the top before her first text.
## In the Outro they stand on the floor after the fight.

const MAJ_GROUP := &"maj_boss"
const SPEAKER_FORMS: Dictionary = {
	StoryText.Speaker.ALIEN: BetterWayCaptives.Form.ALIEN,
	StoryText.Speaker.SCOUT: BetterWayCaptives.Form.SCOUT,
	StoryText.Speaker.WARRIOR: BetterWayCaptives.Form.WARRIOR,
	StoryText.Speaker.GUARDIAN: BetterWayCaptives.Form.GUARDIAN,
}
## Where the floor sits on the screen, from its top, when the camera looks at the room's floor.
const FLOOR_SCREEN_Y := 80.0
const CAMERA_PAN_TIME := 0.8
## MAJ's center is this far under the top of the screen.
const MAJ_SCREEN_MARGIN := 18.0
const MAJ_FADE_TIME := 1.0
const ECHO_FADE_TIME := 0.4
const ECHO_SPACING := 24.0
## Keeps the echoes this far from the pits at the sides of the floor.
const FLOOR_EDGE_MARGIN := 8.0

var _game: Game
var _camera: BoundedFollowCamera
var _boss: Node
var _room: BossPitRoom
var _captives: BetterWayCaptives
var _is_outro := false
var _maj_shown := false


func uses_bottom_dialogue() -> bool:
	return not _is_outro


func start(cutscene: StoryCutscene, host: Node) -> void:
	_cutscene = cutscene
	_host = host
	_is_outro = (cutscene as ConfrontCutscene).is_outro if cutscene is ConfrontCutscene else false
	_room = RoomUtil.get_room(host) as BossPitRoom
	_game = host.get_tree().get_first_node_in_group("game") as Game
	if _room == null or _game == null:
		push_error("%s: the Confront cutscene needs a BossPitRoom and a Game." % host.name)
		return
	_camera = _game.character_manager.camera
	_boss = host.get_tree().get_first_node_in_group(MAJ_GROUP)
	_captives = BetterWayCaptives.ensure(_room)

	# The Alien's picture takes the place of the character the player controls, standing where it does.
	var alien_x := _captives.get_center_x()
	var facing_right := true
	var player := RoomUtil.get_active_player(host.get_tree())
	if player != null:
		alien_x = player.get_center().x
		facing_right = player.get_facing() > 0
		player.visible = false
		_hidden_players.append(player)
	var floor_y := _captives.get_floor_y()
	_captives.add_alien(Vector2(alien_x, floor_y), facing_right)
	await _game.pan_camera_to(Vector2(_captives.get_center_x(), _get_floor_view_y()), CAMERA_PAN_TIME)

	var echo_forms: Array[BetterWayCaptives.Form] = [
		BetterWayCaptives.Form.WARRIOR,
		BetterWayCaptives.Form.SCOUT,
		BetterWayCaptives.Form.GUARDIAN,
	]
	var direction := _get_echo_direction(alien_x, echo_forms.size())
	for index in echo_forms.size():
		var feet := Vector2(alien_x + direction * ECHO_SPACING * float(index + 1), floor_y)
		await _captives.add_echo(echo_forms[index], feet, direction < 0.0, ECHO_FADE_TIME)


func run_moves(text_index: int) -> void:
	if _captives == null or text_index >= texts.size():
		return
	if text_index == 0 and not _is_outro:
		await _appear_maj()
	var entry := texts[text_index] as StoryText
	if entry == null or entry.frame != StoryText.Frame.DIALOGUE_BOX:
		return
	if SPEAKER_FORMS.has(entry.speaker):
		var form: BetterWayCaptives.Form = SPEAKER_FORMS[entry.speaker]
		_captives.face_toward(form)
		_face_maj_toward(_captives.get_feet(form).x)
	elif is_instance_valid(_boss):
		_captives.face_point((_boss as Node2D).global_position.x)


func finish() -> void:
	if is_instance_valid(_captives):
		_captives.queue_free()
	_captives = null
	super.finish()


func _appear_maj() -> void:
	if _maj_shown or not is_instance_valid(_boss):
		return
	_maj_shown = true
	var maj_y := _get_view_top() + MAJ_SCREEN_MARGIN
	_boss.call("appear_for_intro", Vector2(_captives.get_center_x(), maj_y), MAJ_FADE_TIME)
	await _host.get_tree().create_timer(MAJ_FADE_TIME, true).timeout


# MAJ turns to whoever speaks, while she is on screen for the Intro.
func _face_maj_toward(x: float) -> void:
	if not _maj_shown or not is_instance_valid(_boss):
		return
	var sprite := _boss.get("animated_sprite") as AnimatedSprite2D
	if sprite != null:
		sprite.flip_h = x < (_boss as Node2D).global_position.x


# The side of the Alien the echoes stand on: away from the middle of the room, where MAJ is, unless they wouldn't fit.
func _get_echo_direction(alien_x: float, count: int) -> float:
	var span := _room.get_floor_span()
	var direction := -1.0 if alien_x <= _captives.get_center_x() else 1.0
	var far_x := alien_x + direction * ECHO_SPACING * float(count)
	if far_x < span.x + FLOOR_EDGE_MARGIN or far_x > span.y - FLOOR_EDGE_MARGIN:
		direction = -direction
	return direction


func _half_view_height() -> float:
	return _host.get_viewport().get_visible_rect().size.y * 0.5 / _camera.zoom.y


func _get_view_top() -> float:
	return _camera.get_screen_center_position().y - _half_view_height()


# The camera height that has the floor FLOOR_SCREEN_Y from the top of the screen, leaving room for the text box.
func _get_floor_view_y() -> float:
	return _captives.get_floor_y() - FLOOR_SCREEN_Y + _half_view_height()
