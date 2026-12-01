class_name StoryCutscenePlayer
extends RefCounted
## Puts the actors of a StoryCutscene on screen and moves them between the texts of a StoryTrigger. The actors are
## only pictures of the characters (those with the shader look like Time Shift recordings). Call start(), then
## `await run_moves(text_index)` before each text, and finish() at the end to remove them again.

const ECHO_MATERIAL: Material = preload("res://Assets/Player/Recording Echo.tres")
const FORM_SCENES: Dictionary = {
	StoryCutsceneActor.Form.ALIEN: preload("res://Scenes/BaseGame/Characters/Forms/Alien/Alien.tscn"),
	StoryCutsceneActor.Form.SCOUT: preload("res://Scenes/BaseGame/Characters/Forms/Scout/Scout.tscn"),
	StoryCutsceneActor.Form.WARRIOR: preload("res://Scenes/BaseGame/Characters/Forms/Warrior/Warrior.tscn"),
	StoryCutsceneActor.Form.GUARDIAN: preload("res://Scenes/BaseGame/Characters/Forms/Guardian/Guardian.tscn"),
}
const IDLE_ANIMATIONS: Array[StringName] = [&"idle", &"Idle"]
const ACTOR_Z_INDEX := 5
const RAISE_TO_SHOW_ACTORS_TIME := 0.6

var _host: Node
var _cutscene: StoryCutscene
var _terrain: TileMapLayer
# Actor id -> {"node": Node2D, "sprite": AnimatedSprite2D, "echo": bool, "flip": bool, "position": Vector2}.
var _actors := {}
var _hidden_players: Array[CanvasItem] = []
## The StoryTexts being played, set by StoryPlayer, so a cutscene can react to who is speaking.
var texts: Array = []


## Whether the DialogueBox sits along the bottom of the screen instead of the top.
func uses_bottom_dialogue() -> bool:
	return false


## Whether the text on screen is put away while the actors move, rather than staying up until the next text.
func hides_text_during_moves() -> bool:
	return false


## A cutscene with a lot to set up can await things in here: StoryTrigger waits for it before the first text.
func start(cutscene: StoryCutscene, host: Node) -> void:
	_cutscene = cutscene
	_host = host
	var room := RoomUtil.get_room(host)
	if room != null:
		_terrain = room.get_node_or_null(NodePath(cutscene.terrain_node_name)) as TileMapLayer
	if _terrain == null:
		push_error("%s: the cutscene needs a '%s' TileMapLayer in its Room." % [host.name, cutscene.terrain_node_name])
		return
	if cutscene.hide_player:
		for node in host.get_tree().get_nodes_in_group("player"):
			var player := node as CanvasItem
			if player != null and player.visible:
				player.visible = false
				_hidden_players.append(player)
	for actor in cutscene.actors:
		if actor != null:
			_spawn_actor(actor)
	if cutscene.camera_raise_tiles > 0.0:
		await _raise_camera_for_actors(cutscene.camera_raise_tiles * float(_terrain.tile_set.tile_size.y))


# Glides the camera up by `distance` pixels from where it is now.
func _raise_camera_for_actors(distance: float) -> void:
	var game := _host.get_tree().get_first_node_in_group("game") as Game
	if game == null:
		return
	var camera: BoundedFollowCamera = game.character_manager.camera
	await game.pan_camera_to(camera.get_screen_center_position() + Vector2(0.0, -distance), RAISE_TO_SHOW_ACTORS_TIME)


## Walks the actors of every move that comes before text `text_index`, and returns once they have all arrived.
func run_moves(text_index: int) -> void:
	if _terrain == null or _cutscene == null:
		return
	var tween := _host.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel(true)
	var animated := false
	for move in _cutscene.moves:
		if move == null or move.before_text != text_index or not _actors.has(move.actor):
			continue
		var data: Dictionary = _actors[move.actor]
		var from: Vector2 = data["position"]
		var to := _cell_to_feet(move.to_cell)
		if not is_equal_approx(to.x, from.x):
			data["flip"] = to.x < from.x
		if move.duration <= 0.0:
			_place_actor(data, to)
			continue
		animated = true
		tween.tween_method(_move_actor.bind(data, from, to), 0.0, 1.0, move.duration)
	if animated:
		await tween.finished
	else:
		tween.kill()


## Removes the actors and shows the player again.
func finish() -> void:
	for id: StringName in _actors:
		var node := (_actors[id] as Dictionary)["node"] as Node
		if is_instance_valid(node):
			node.queue_free()
	_actors.clear()
	for player in _hidden_players:
		if is_instance_valid(player):
			player.visible = true
	_hidden_players.clear()


func _spawn_actor(actor: StoryCutsceneActor) -> void:
	# The character scenes only lend their sprite; the rest of the body (physics, abilities) is never used.
	var body := (FORM_SCENES[actor.form] as PackedScene).instantiate()
	var sprite := body.get_node("AnimatedSprite2D") as AnimatedSprite2D
	var shape := body.get_node("CollisionShape2D") as CollisionShape2D
	var feet := shape.position + Vector2(0.0, shape.shape.get_rect().end.y)
	var sprite_offset := sprite.position - feet
	body.remove_child(sprite)
	sprite.owner = null
	body.free()

	var animation := _get_idle_animation(sprite)
	var position := _cell_to_feet(actor.start_cell)
	var data := {"echo": actor.timeshift_shader, "flip": not actor.facing_right, "position": position, "sprite": null}
	if actor.timeshift_shader:
		var echo := RecordingEcho.new()
		_host.add_child(echo)
		echo.setup(sprite, sprite_offset, RecordingEcho.still_trail(position, animation, data["flip"]), ECHO_MATERIAL)
		echo.z_index = ACTOR_Z_INDEX
		data["node"] = echo
	else:
		var root := Node2D.new()
		root.process_mode = Node.PROCESS_MODE_ALWAYS
		root.z_index = ACTOR_Z_INDEX
		_host.add_child(root)
		root.global_position = position
		sprite.position = sprite_offset
		root.add_child(sprite)
		sprite.play(animation)
		data["node"] = root
		data["sprite"] = sprite
	_actors[actor.id] = data
	_place_actor(data, position)


func _get_idle_animation(sprite: AnimatedSprite2D) -> StringName:
	for animation in IDLE_ANIMATIONS:
		if sprite.sprite_frames.has_animation(animation):
			return animation
	return sprite.animation


# The global position of the bottom middle of a Terrain cell: where a character standing in it has its feet.
func _cell_to_feet(cell: Vector2i) -> Vector2:
	var tile_height := float(_terrain.tile_set.tile_size.y)
	return _terrain.to_global(_terrain.map_to_local(cell) + Vector2(0.0, tile_height * 0.5))


func _move_actor(progress: float, data: Dictionary, from: Vector2, to: Vector2) -> void:
	_place_actor(data, from.lerp(to, progress))


func _place_actor(data: Dictionary, position: Vector2) -> void:
	data["position"] = position
	if data["echo"]:
		(data["node"] as RecordingEcho).show_still(position, data["flip"])
		return
	(data["node"] as Node2D).global_position = position
	(data["sprite"] as AnimatedSprite2D).flip_h = data["flip"]
