class_name BetterWayIntroPlayer
extends StoryCutscenePlayer
## Stages the Better Way ending's Intro in the boss room of MAJ (see BetterWayIntroCutscene). The player has been turned
## into the Alien and has just run back and forth looking for MAJ (MajBoss.play_intro_movement). The DialogueBox sits
## along the bottom of the screen so MAJ, at the top, isn't covered, and between the texts:
## - Before text 1: MAJ appears, floating near the top of the screen, fading in.
## - Before text 2: echoes of the Warrior appear to the left of the Alien, then of the Scout and the Guardian to its right.
## - Before text 4: the Warrior's echo slashes.
## - Before text 5: electricity crackles over the Alien; a second later over the other three too, and all four float up.
## - Before text 6: 8 workers drop from the top of the screen and run around the floor; 5 seconds later the text plays.
## - Before text 7: the camera moves up to where the four hang, at the height MAJ floats at.
## After the last text the four float up to where they stay for the fight, while three of the workers turn into the
## Scout, the Warrior and the Guardian with the Shapeshift effect. The screen fades to black, the fight is put in place
## (MajBoss.prepare_better_way_fight: the player is a Scout, under the rules of the fight) and fades back in.

const MAJ_GROUP := &"maj_boss"
const ENEMY_SCENE: PackedScene = preload("res://Scenes/BaseGame/Characters/Enemy.tscn")
## Where the floor sits on the screen, from its top, when the camera looks at the room's floor.
const FLOOR_SCREEN_Y := 80.0
const CAMERA_PAN_TIME := 0.8
const CAMERA_RAISE_TIME := 1.0
## MAJ's center is this far under the top of the screen.
const MAJ_SCREEN_MARGIN := 18.0
const MAJ_FADE_TIME := 1.0
const ECHO_FADE_TIME := 0.4
const ECHO_SPACING := 24.0
const SLASH_REPEATS := 2
const SLASH_GAP := 0.25
## Seconds the Alien crackles alone before the others do too.
const ELECTRIC_LEAD_TIME := 1.0
const RISE_DISTANCE := 36.0
const RISE_TIME := 2.5
const WORKER_COUNT := 8
const WORKER_SPACING := 18.0
const WORKER_DROP_INTERVAL := 0.35
const WORKER_DROP_TIME := 0.5
const WORKER_RUN_SECONDS := 5.0
const WORKER_RUN_RANGE := 72.0
const WORKER_Z_INDEX := 4
const WORKER_ABOVE_VIEW := 24.0
const GATHER_TIME := 3.0
const TRANSFORM_START := 0.4
const TRANSFORM_STAGGER := 0.5
const FADE_TIME := 0.4

var _room: BossPitRoom
var _game: Game
var _camera: BoundedFollowCamera
var _boss: Node
var _captives: BetterWayCaptives
# Holds everything the cutscene adds to the room besides the captives.
var _root: Node2D
var _workers: Array[CutsceneBody] = []
var _patrols := {}


func uses_bottom_dialogue() -> bool:
	return true


func hides_text_during_moves() -> bool:
	return true


func start(cutscene: StoryCutscene, host: Node) -> void:
	_cutscene = cutscene
	_host = host
	_room = RoomUtil.get_room(host) as BossPitRoom
	_game = host.get_tree().get_first_node_in_group("game") as Game
	if _room == null or _game == null:
		push_error("%s: the Better Way intro needs a BossPitRoom and a Game." % host.name)
		return
	_camera = _game.character_manager.camera
	_boss = host.get_tree().get_first_node_in_group(MAJ_GROUP)
	_root = Node2D.new()
	_root.name = "BetterWayIntro"
	_root.process_mode = Node.PROCESS_MODE_ALWAYS
	_root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_room.add_child(_root)

	_captives = BetterWayCaptives.ensure(_room)
	# The player is the Alien: a picture of it takes its place, so it can float away from the player's body.
	var feet := Vector2(_captives.get_center_x(), _captives.get_floor_y())
	var facing_right := true
	var player := RoomUtil.get_active_player(host.get_tree())
	if player != null:
		var shape := player.collision_shape
		feet = shape.global_position + Vector2(0.0, shape.shape.get_rect().end.y)
		facing_right = true
		player.visible = false
		_hidden_players.append(player)
	_captives.add_alien(feet, facing_right)
	await _game.pan_camera_to(Vector2(_captives.get_center_x(), _get_floor_view_y()), CAMERA_PAN_TIME)


func run_moves(text_index: int) -> void:
	if _captives == null or _root == null:
		return
	match text_index:
		1:
			await _appear_maj()
		2:
			await _appear_echoes()
		4:
			await _slash()
		5:
			await _electrify()
		6:
			await _drop_workers()
		7:
			await _raise_camera()


func finish() -> void:
	if _captives == null or _game == null or _root == null:
		return
	# The four float up to where they hang for the fight (not awaited: it goes on while the workers change).
	_captives.gather(GATHER_TIME)
	await _transform_workers()
	await _game.fade_to_black(FADE_TIME)
	_root.queue_free()
	_root = null
	_workers.clear()
	_patrols.clear()
	if is_instance_valid(_boss):
		_boss.call("prepare_better_way_fight")
	await _game.fade_from_black(FADE_TIME)


func _appear_maj() -> void:
	if not is_instance_valid(_boss):
		return
	var maj_y := _get_view_top() + MAJ_SCREEN_MARGIN
	_boss.call("appear_for_intro", Vector2(_captives.get_center_x(), maj_y), MAJ_FADE_TIME)
	await _wait(MAJ_FADE_TIME)


func _appear_echoes() -> void:
	var alien_feet := _captives.get_feet(BetterWayCaptives.Form.ALIEN)
	var maj_x := _captives.get_center_x()
	var warrior_feet := alien_feet + Vector2(-ECHO_SPACING, 0.0)
	var scout_feet := alien_feet + Vector2(ECHO_SPACING, 0.0)
	var guardian_feet := alien_feet + Vector2(ECHO_SPACING * 2.0, 0.0)
	# Everybody looks toward MAJ.
	await _captives.add_echo(BetterWayCaptives.Form.WARRIOR, warrior_feet, warrior_feet.x < maj_x, ECHO_FADE_TIME)
	await _captives.add_echo(BetterWayCaptives.Form.SCOUT, scout_feet, scout_feet.x < maj_x, ECHO_FADE_TIME)
	await _captives.add_echo(BetterWayCaptives.Form.GUARDIAN, guardian_feet, guardian_feet.x < maj_x, ECHO_FADE_TIME)


func _slash() -> void:
	for _repeat in SLASH_REPEATS:
		await _captives.play_animation(BetterWayCaptives.Form.WARRIOR, &"Attack")
		await _wait(SLASH_GAP)


func _electrify() -> void:
	_captives.electrify(BetterWayCaptives.Form.ALIEN)
	await _wait(ELECTRIC_LEAD_TIME)
	_captives.electrify_all()
	await _captives.rise(RISE_DISTANCE, RISE_TIME)


# The workers drop in one after the other, from different places, and each runs back and forth over a stretch of floor.
func _drop_workers() -> void:
	var floor_y := _captives.get_floor_y()
	var center_x := _captives.get_center_x()
	var drop_from_y := _get_view_top() - WORKER_ABOVE_VIEW
	for index in WORKER_COUNT:
		var worker := CutsceneBody.from_scene(ENEMY_SCENE)
		worker.z_index = WORKER_Z_INDEX
		worker.visible = false
		_root.add_child(worker)
		_workers.append(worker)
		var spread := (float(index) - float(WORKER_COUNT - 1) * 0.5) * WORKER_SPACING
		var start_x := center_x + spread + randf_range(-4.0, 4.0)
		var end_x := _pick_run_end(start_x, center_x)
		var tween := _root.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tween.tween_interval(float(index) * WORKER_DROP_INTERVAL)
		tween.tween_callback(_start_fall.bind(worker, start_x, drop_from_y))
		tween.tween_method(_fall.bind(worker, start_x), drop_from_y, floor_y, WORKER_DROP_TIME) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_callback(_start_patrol.bind(worker, start_x, end_x, randf_range(28.0, 46.0)))
	await _wait(float(WORKER_COUNT - 1) * WORKER_DROP_INTERVAL + WORKER_DROP_TIME + WORKER_RUN_SECONDS)


# Where a worker running back and forth from `start_x` turns around, somewhere near and still on the screen.
func _pick_run_end(start_x: float, center_x: float) -> float:
	var distance := randf_range(30.0, 70.0) * (1.0 if randf() < 0.5 else -1.0)
	var end_x := clampf(start_x + distance, center_x - WORKER_RUN_RANGE, center_x + WORKER_RUN_RANGE)
	if absf(end_x - start_x) < 16.0:
		end_x = clampf(start_x - distance, center_x - WORKER_RUN_RANGE, center_x + WORKER_RUN_RANGE)
	return end_x


func _start_fall(worker: CutsceneBody, x: float, y: float) -> void:
	worker.place_feet(Vector2(x, y))
	worker.visible = true
	if worker.animated_sprite.sprite_frames.has_animation(&"fall"):
		worker.animated_sprite.play(&"fall")


func _fall(y: float, worker: CutsceneBody, x: float) -> void:
	worker.place_feet(Vector2(x, y))


func _start_patrol(worker: CutsceneBody, from_x: float, to_x: float, speed: float) -> void:
	var floor_y := _captives.get_floor_y()
	var duration := maxf(absf(to_x - from_x) / speed, 0.1)
	worker.animated_sprite.play(&"Walking")
	var tween := _root.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_loops()
	tween.tween_callback(worker.face.bind(to_x > from_x))
	tween.tween_method(_run.bind(worker, floor_y), from_x, to_x, duration)
	tween.tween_callback(worker.face.bind(from_x > to_x))
	tween.tween_method(_run.bind(worker, floor_y), to_x, from_x, duration)
	_patrols[worker] = tween


func _run(x: float, worker: CutsceneBody, floor_y: float) -> void:
	worker.place_feet(Vector2(x, floor_y))


func _raise_camera() -> void:
	var feet_y := _captives.get_feet(BetterWayCaptives.Form.ALIEN).y
	await _game.pan_camera_to(Vector2(_captives.get_center_x(), feet_y - 8.0), CAMERA_RAISE_TIME)


# Three of the workers, the ones nearest the middle, turn into the Scout, the Warrior and the Guardian.
func _transform_workers() -> void:
	var center_x := _captives.get_center_x()
	var nearest := _workers.duplicate()
	nearest.sort_custom(func(a: CutsceneBody, b: CutsceneBody) -> bool:
		return absf(a.get_feet().x - center_x) < absf(b.get_feet().x - center_x)
	)
	var robots: Array[int] = [
		BetterWayCaptives.Form.SCOUT,
		BetterWayCaptives.Form.WARRIOR,
		BetterWayCaptives.Form.GUARDIAN,
	]
	var elapsed := TRANSFORM_START
	await _wait(TRANSFORM_START)
	for index in mini(robots.size(), nearest.size()):
		_transform(nearest[index] as CutsceneBody, robots[index])
		await _wait(TRANSFORM_STAGGER)
		elapsed += TRANSFORM_STAGGER
	await _wait(maxf(GATHER_TIME - elapsed, 0.0))


func _transform(worker: CutsceneBody, form: int) -> void:
	var patrol := _patrols.get(worker) as Tween
	if patrol != null:
		patrol.kill()
	_patrols.erase(worker)
	_workers.erase(worker)
	var robot := CutsceneBody.from_scene(BetterWayCaptives.FORM_SCENES[form] as PackedScene)
	robot.z_index = WORKER_Z_INDEX
	_root.add_child(robot)
	robot.place_feet(worker.get_feet())
	robot.face(not worker.animated_sprite.flip_h)
	robot.play_idle()
	var strands := ShiftStrands.new()
	strands.process_mode = Node.PROCESS_MODE_ALWAYS
	_root.add_child(strands)
	var look := strands.capture(worker)
	worker.queue_free()
	strands.begin_shift(look, robot, false)


func _half_view_height() -> float:
	return _host.get_viewport().get_visible_rect().size.y * 0.5 / _camera.zoom.y


func _get_view_top() -> float:
	return _camera.get_screen_center_position().y - _half_view_height()


# The camera height that has the floor FLOOR_SCREEN_Y from the top of the screen, leaving room for the text box under it.
func _get_floor_view_y() -> float:
	return _captives.get_floor_y() - FLOOR_SCREEN_Y + _half_view_height()


func _wait(seconds: float) -> void:
	await _host.get_tree().create_timer(seconds, true).timeout
