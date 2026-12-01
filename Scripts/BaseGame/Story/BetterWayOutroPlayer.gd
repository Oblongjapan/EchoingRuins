class_name BetterWayOutroPlayer
extends StoryCutscenePlayer
## Stages the Better Way ending's Outro in the boss room of MAJ (see BetterWayOutroCutscene), once she has been beaten:
## the Alien and the three robot forms are freed from the Lightning Traps and slowly float down to the floor. Once they
## stand there the texts play, and before each one everybody else turns to face whoever speaks it.

const CAMERA_PAN_TIME := 1.0
const DESCEND_TIME := 3.0
## Where the floor sits on the screen, from its top, when the camera looks at the characters.
const FLOOR_SCREEN_Y := 80.0

var _game: Game
var _captives: BetterWayCaptives


func start(cutscene: StoryCutscene, host: Node) -> void:
	_cutscene = cutscene
	_host = host
	var room := RoomUtil.get_room(host) as BossPitRoom
	_game = host.get_tree().get_first_node_in_group("game") as Game
	if room == null or _game == null:
		push_error("%s: the Better Way outro needs a BossPitRoom and a Game." % host.name)
		return
	# The Alien that just hacked MAJ is already standing here: its picture takes its place where it is, instead of
	# jumping back to where it hung.
	_captives = BetterWayCaptives.ensure(room)
	var alien := RoomUtil.get_active_player(host.get_tree())
	if alien != null and not _captives.has_form(BetterWayCaptives.Form.ALIEN):
		var shape := alien.collision_shape
		_captives.add_alien(shape.global_position + Vector2(0.0, shape.shape.get_rect().end.y), alien.get_facing() > 0)
	# The robot the player controlled is among the four, so it steps out of the picture.
	for node in host.get_tree().get_nodes_in_group("player"):
		var player := node as CanvasItem
		if player != null and player.visible:
			player.visible = false
			_hidden_players.append(player)
	_captives.lock_in_place(false)
	var camera: BoundedFollowCamera = _game.character_manager.camera
	var half_view_height: float = host.get_viewport().get_visible_rect().size.y * 0.5 / camera.zoom.y
	# The camera follows them down (not awaited: it goes on while they descend).
	_game.pan_camera_to(Vector2(_captives.get_center_x(), _captives.get_floor_y() - FLOOR_SCREEN_Y + half_view_height), CAMERA_PAN_TIME)
	await _captives.release(DESCEND_TIME)


func run_moves(text_index: int) -> void:
	if _captives == null or text_index >= texts.size():
		return
	var entry := texts[text_index] as StoryText
	if entry == null:
		return
	match entry.speaker:
		StoryText.Speaker.ALIEN:
			_captives.face_toward(BetterWayCaptives.Form.ALIEN)
		StoryText.Speaker.SCOUT:
			_captives.face_toward(BetterWayCaptives.Form.SCOUT)
		StoryText.Speaker.WARRIOR:
			_captives.face_toward(BetterWayCaptives.Form.WARRIOR)
		StoryText.Speaker.GUARDIAN:
			_captives.face_toward(BetterWayCaptives.Form.GUARDIAN)
