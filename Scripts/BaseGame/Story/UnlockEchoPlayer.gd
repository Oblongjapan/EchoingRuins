class_name UnlockEchoPlayer
extends StoryCutscenePlayer
## Stages an UnlockEchoCutscene in a Room, on the terrain the room's nearest UnlockRobot stands on. The player's
## character steps aside for a picture of the Alien, who stands to the left of the robot, while the echo of the unlocked
## form (shown with the Time Shift shader) stands to its right. They face each other. An echo fades in before the first
## text its form speaks, and the Alien turns to face whoever speaks. A second echo can stand behind the Alien.

const SPEAKER_FORMS: Dictionary = {
	StoryText.Speaker.ALIEN: StoryCutsceneActor.Form.ALIEN,
	StoryText.Speaker.SCOUT: StoryCutsceneActor.Form.SCOUT,
	StoryText.Speaker.WARRIOR: StoryCutsceneActor.Form.WARRIOR,
	StoryText.Speaker.GUARDIAN: StoryCutsceneActor.Form.GUARDIAN,
}
## Where everybody stands, in tiles to the right of the tile column of the UnlockRobot.
const ALIEN_TILE_OFFSET := -1
const ECHO_TILE_OFFSET := 1
const BEHIND_TILE_OFFSET := -3
const FLOOR_SEARCH_ROWS := 12
## Empty tiles that a character needs above the floor to stand on it.
const HEADROOM_ROWS := 2
const NO_FLOOR := -999999
const ECHO_FADE_TIME := 0.4

var _root: Node2D
var _alien: CutsceneBody
var _alien_feet := Vector2.ZERO
# Form of each echo -> where its feet stand.
var _echo_feet := {}
var _waiting_echoes: Array[int] = []


func start(cutscene: StoryCutscene, host: Node) -> void:
	_cutscene = cutscene
	_host = host
	var unlock_cutscene := cutscene as UnlockEchoCutscene
	var room := RoomUtil.get_room(host)
	var robot := _find_robot(room, host)
	if room != null:
		_terrain = room.get_node_or_null(NodePath(cutscene.terrain_node_name)) as TileMapLayer
	if unlock_cutscene == null or _terrain == null or robot == null:
		push_error("%s: the unlock cutscene needs an UnlockEchoCutscene, a '%s' TileMapLayer and an UnlockRobot in its Room." % [host.name, cutscene.terrain_node_name])
		return

	var bottom := _get_bottom(robot)
	var column := _terrain.local_to_map(_terrain.to_local(robot.global_position)).x
	var from_row := _terrain.local_to_map(_terrain.to_local(bottom - Vector2(0.0, 1.0))).y
	var floor_row := _find_floor_row(column, from_row)
	if unlock_cutscene.stand_cell_row >= 0:
		floor_row = unlock_cutscene.stand_cell_row + 1
	_alien_feet = _get_feet(bottom, column, floor_row, ALIEN_TILE_OFFSET)
	_echo_feet[unlock_cutscene.echo_form] = _get_feet(bottom, column, floor_row, ECHO_TILE_OFFSET)
	_waiting_echoes.append(unlock_cutscene.echo_form)
	if unlock_cutscene.has_behind_echo and unlock_cutscene.behind_echo_form != unlock_cutscene.echo_form:
		_echo_feet[unlock_cutscene.behind_echo_form] = _get_feet(bottom, column, floor_row, BEHIND_TILE_OFFSET)
		_waiting_echoes.append(unlock_cutscene.behind_echo_form)

	_root = Node2D.new()
	_root.name = "UnlockEchoCutscene"
	_root.process_mode = Node.PROCESS_MODE_ALWAYS
	_root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_host.add_child(_root)
	_alien = CutsceneBody.from_scene(FORM_SCENES[StoryCutsceneActor.Form.ALIEN] as PackedScene)
	_alien.z_index = ACTOR_Z_INDEX
	_root.add_child(_alien)
	_alien.place_feet(_alien_feet)
	_alien.play_idle()
	_face_alien_toward(_echo_feet[unlock_cutscene.echo_form] as Vector2)

	# The Alien's picture stands in for the character the player controls.
	for node in host.get_tree().get_nodes_in_group("player"):
		var player := node as CanvasItem
		if player != null and player.visible:
			player.visible = false
			_hidden_players.append(player)


func run_moves(text_index: int) -> void:
	if _root == null or text_index >= texts.size():
		return
	var speaker := _get_speaker_form(texts[text_index] as StoryText)
	if _echo_feet.has(speaker):
		_face_alien_toward(_echo_feet[speaker] as Vector2)
	# An echo that never speaks still shows up before the last text.
	var is_last := text_index == texts.size() - 1
	for form in _waiting_echoes.duplicate():
		if form == speaker or is_last:
			_waiting_echoes.erase(form)
			await _appear_echo(form)


## The echoes fade away as the Alien's picture shifts into the player's form, which takes its place.
func finish() -> void:
	var root := _root
	_root = null
	var shift_target := _find_hidden_active_player()
	super.finish()
	if not is_instance_valid(root):
		return
	var fade_tween := _fade_out_echoes(root)
	_shift_alien_into(shift_target)
	if fade_tween != null:
		await fade_tween.finished
	root.queue_free()


func _find_hidden_active_player() -> PlayerCharacter:
	var game := _host.get_tree().get_first_node_in_group("game") as Game
	if game == null:
		return null
	var player: PlayerCharacter = game.character_manager.active_player
	return player if _hidden_players.has(player) else null


# Dissolves the Alien's picture with the Shift Strands while the player, already in the unlocked form, materializes.
# Called once the player is visible again.
func _shift_alien_into(player: PlayerCharacter) -> void:
	if player == null or not is_instance_valid(player) or not is_instance_valid(_alien):
		return
	var game := _host.get_tree().get_first_node_in_group("game") as Game
	var strands: ShiftStrands = game.character_manager.shift_strands
	var look: Dictionary = strands.capture(_alien)
	_alien.free()
	strands.begin_shift(look, player, false)


func _fade_out_echoes(root: Node) -> Tween:
	var echoes := root.find_children("*", "RecordingEcho", false, false)
	if echoes.is_empty():
		return null
	var tween := _host.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel(true)
	for echo: RecordingEcho in echoes:
		tween.tween_method(echo.set_fade, 1.0, 0.0, ECHO_FADE_TIME)
	return tween


func _find_robot(room: Node2D, host: Node) -> UnlockRobot:
	if room == null:
		return null
	var nearest: UnlockRobot
	var nearest_distance := INF
	for node in room.find_children("*", "UnlockRobot", true, false):
		var distance := (node as UnlockRobot).global_position.distance_squared_to((host as Node2D).global_position)
		if distance < nearest_distance:
			nearest = node as UnlockRobot
			nearest_distance = distance
	return nearest


# The global position of the bottom of the robot's collision shape, where it stands.
func _get_bottom(robot: Node2D) -> Vector2:
	var shape := robot.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape == null or shape.shape == null:
		return robot.global_position
	return shape.global_position + Vector2(0.0, shape.shape.get_rect().end.y)


func _is_solid(column: int, row: int) -> bool:
	return _terrain.get_cell_source_id(Vector2i(column, row)) != -1


# The row of the floor tile under `from_row` in `column`, which is NO_FLOOR when there is none close by.
func _find_floor_row(column: int, from_row: int) -> int:
	var row := from_row
	var climbed := 0
	while _is_solid(column, row) and climbed < FLOOR_SEARCH_ROWS:
		row -= 1
		climbed += 1
	for _step in FLOOR_SEARCH_ROWS:
		if _is_solid(column, row + 1):
			return row + 1
		row += 1
	return NO_FLOOR


func _can_stand(column: int, floor_row: int) -> bool:
	if not _is_solid(column, floor_row):
		return false
	for height in range(1, HEADROOM_ROWS + 1):
		if _is_solid(column, floor_row - height):
			return false
	return true


# Where a character `tile_offset` tiles from the robot's column stands on the top of the robot's floor. When that tile
# can't be stood on, the nearest one toward the robot does.
func _get_feet(robot_bottom: Vector2, column: int, floor_row: int, tile_offset: int) -> Vector2:
	if floor_row == NO_FLOOR:
		return robot_bottom + Vector2(float(tile_offset * _terrain.tile_set.tile_size.x), 0.0)
	var offset := tile_offset
	while offset != 0 and not _can_stand(column + offset, floor_row):
		offset -= signi(offset)
	var cell := Vector2i(column + offset, floor_row)
	return _terrain.to_global(_terrain.map_to_local(cell) - Vector2(0.0, _terrain.tile_set.tile_size.y * 0.5))


func _get_speaker_form(entry: StoryText) -> int:
	if entry == null or entry.frame != StoryText.Frame.DIALOGUE_BOX:
		return -1
	return SPEAKER_FORMS.get(entry.speaker, -1)


func _face_alien_toward(feet: Vector2) -> void:
	if not is_equal_approx(feet.x, _alien_feet.x):
		_alien.face(feet.x > _alien_feet.x)


func _appear_echo(form: int) -> void:
	var feet: Vector2 = _echo_feet[form]
	var body := CutsceneBody.from_scene(FORM_SCENES[form] as PackedScene)
	var sprite := body.animated_sprite
	var sprite_offset := sprite.position - body.get_feet_local()
	var animation := _get_idle_animation(sprite)
	body.remove_child(sprite)
	sprite.owner = null
	body.free()

	var echo := RecordingEcho.new()
	_root.add_child(echo)
	echo.setup(sprite, sprite_offset, RecordingEcho.still_trail(feet, animation, feet.x > _alien_feet.x), ECHO_MATERIAL)
	echo.z_index = ACTOR_Z_INDEX
	echo.set_fade(0.0)
	var tween := _host.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_method(echo.set_fade, 0.0, 1.0, ECHO_FADE_TIME)
	await tween.finished
