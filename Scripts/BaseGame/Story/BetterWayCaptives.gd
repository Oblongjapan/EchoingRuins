class_name BetterWayCaptives
extends Node2D
## The Alien and the three robot forms of the Better Way ending, held in the air by the electricity of MAJ's
## Lightning Traps: the Alien as it looks in the game, the three robots with the shader of Time Shift echoes.
##
## The intro cutscene builds them one at a time (add_alien, add_echo), makes them crackle (electrify) and float up, and
## hands them over to the fight with lock_in_place(): they hang at the middle of the room, 1 tile above the highest
## height MAJ hovers at, until MAJ is beaten and the outro lets them down again (release). They are only pictures:
## nothing collides with them. Add the node to a Room with ensure(); it removes itself when the player is respawned.

## Ordered the way they stand, from left to right.
enum Form { WARRIOR, ALIEN, SCOUT, GUARDIAN }

const NODE_NAME := "BetterWayCaptives"
const TILE_SIZE := 16.0
const FORM_SCENES: Dictionary = {
	Form.WARRIOR: preload("res://Scenes/BaseGame/Characters/Forms/Warrior/Warrior.tscn"),
	Form.ALIEN: preload("res://Scenes/BaseGame/Characters/Forms/Alien/Alien.tscn"),
	Form.SCOUT: preload("res://Scenes/BaseGame/Characters/Forms/Scout/Scout.tscn"),
	Form.GUARDIAN: preload("res://Scenes/BaseGame/Characters/Forms/Guardian/Guardian.tscn"),
}
## Where each form stands when they hang together, as an X offset from the middle of the room.
const SLOT_OFFSETS: Dictionary = {
	Form.WARRIOR: -36.0,
	Form.ALIEN: -12.0,
	Form.SCOUT: 12.0,
	Form.GUARDIAN: 36.0,
}
const ECHO_MATERIAL: Material = preload("res://Assets/Player/Recording Echo.tres")
const SPARKS_SCRIPT := preload("res://Scripts/BaseGame/Characters/ElectricSparks.gd")
const SPARKS_HALF_SIZE := Vector2(7.0, 9.0)
const ACTOR_Z_INDEX := 5

# One of the characters. `feet` is where it stands, in global coordinates.
class Captive:
	var form: int = 0
	var feet := Vector2.ZERO
	var flip := false
	## The Alien is a plain body; the three robots are echoes.
	var body: CutsceneBody
	var echo: RecordingEcho
	var frames: SpriteFrames
	var idle_animation: StringName = &"idle"
	var sparks: Node2D

var _center_x := 0.0
var _floor_y := 0.0
var _hold_feet_y := 0.0
var _captives: Dictionary = {}


## The BetterWayCaptives of a Room, made if it doesn't have any yet.
static func ensure(room: BossPitRoom) -> BetterWayCaptives:
	var existing := room.get_node_or_null(NODE_NAME) as BetterWayCaptives
	if existing != null:
		return existing
	var captives := BetterWayCaptives.new()
	captives.name = NODE_NAME
	room.add_child(captives)
	captives._setup(room)
	return captives


func get_center_x() -> float:
	return _center_x


func get_floor_y() -> float:
	return _floor_y


## The Y of the feet of the characters while they hang there during the fight.
func get_hold_feet_y() -> float:
	return _hold_feet_y


func has_form(form: Form) -> bool:
	return _captives.has(form)


func get_feet(form: Form) -> Vector2:
	var captive := _captives.get(form) as Captive
	return captive.feet if captive != null else Vector2.ZERO


## Where `form` hangs during the fight.
func get_gathered_feet(form: Form) -> Vector2:
	return Vector2(_center_x + float(SLOT_OFFSETS[form]), _hold_feet_y)


## Puts the Alien in the world with its feet at `feet`.
func add_alien(feet: Vector2, facing_right: bool) -> void:
	_create(Form.ALIEN, feet, facing_right)


## Makes a robot appear at `feet`, as an echo that fades in over `fade_time` seconds.
func add_echo(form: Form, feet: Vector2, facing_right: bool, fade_time: float) -> void:
	var captive := _create(form, feet, facing_right)
	if captive.echo == null:
		return
	captive.echo.set_fade(0.0)
	var tween := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_method(captive.echo.set_fade, 0.0, 1.0, fade_time)
	await tween.finished


## Plays one of the animations of an echo's character once, and returns once it is over.
func play_animation(form: Form, animation: StringName) -> void:
	var captive := _captives.get(form) as Captive
	if captive == null or captive.echo == null or captive.frames == null or not captive.frames.has_animation(animation):
		return
	var sample: Dictionary = captive.echo.trail[0]
	var speed := maxf(captive.frames.get_animation_speed(animation), 0.01)
	sample["animation"] = animation
	for index in captive.frames.get_frame_count(animation):
		sample["frame"] = index
		captive.echo.show_still(captive.feet, captive.flip)
		await get_tree().create_timer(captive.frames.get_frame_duration(animation, index) / speed, true).timeout
	sample["animation"] = captive.idle_animation
	sample["frame"] = 0
	captive.echo.show_still(captive.feet, captive.flip)


## Makes the electricity of the Lightning Traps crackle over `form`, until release().
func electrify(form: Form) -> void:
	var captive := _captives.get(form) as Captive
	if captive != null:
		_start_sparks(captive)


func electrify_all() -> void:
	for form: Form in _captives:
		electrify(form)


## Lifts everybody up by `distance` pixels over `duration` seconds.
func rise(distance: float, duration: float) -> void:
	var targets := {}
	for form: Form in _captives:
		var captive := _captives[form] as Captive
		targets[form] = captive.feet + Vector2(0.0, -distance)
	await _move_to(targets, duration)


## Floats everybody to where they hang during the fight, over `duration` seconds.
func gather(duration: float) -> void:
	var targets := {}
	for form: Form in _captives:
		targets[form] = get_gathered_feet(form)
	await _move_to(targets, duration)


## Frees the Alien from the trap (its electricity stops, its picture goes away) and returns where its feet were, so the
## real Alien can drop from there.
func free_alien() -> Vector2:
	var captive := _captives.get(Form.ALIEN) as Captive
	if captive == null:
		return get_gathered_feet(Form.ALIEN)
	_stop_sparks(captive)
	if captive.body != null:
		captive.body.queue_free()
	_captives.erase(Form.ALIEN)
	return captive.feet


## Puts the Alien back in the trap at `feet`, crackling again, and floats it to where it hangs with the others.
func return_alien(feet: Vector2, facing_right: bool, duration: float) -> void:
	var captive := _create(Form.ALIEN, feet, facing_right)
	_start_sparks(captive)
	await gather(duration)


## Has all four hang where they do during the fight, crackling with electricity, whatever they were doing. With
## `reposition_existing` off, the ones that are already in the world stay where they are.
func lock_in_place(reposition_existing := true) -> void:
	for form: Form in Form.values():
		var captive := _captives.get(form) as Captive
		if captive == null:
			captive = _create(form, get_gathered_feet(form), float(SLOT_OFFSETS[form]) < 0.0)
		elif reposition_existing:
			_set_feet(captive, get_gathered_feet(form))
		_start_sparks(captive)


## Frees them from the electricity and lets them down to the floor, where they stay, over `duration` seconds.
func release(duration: float) -> void:
	var targets := {}
	for form: Form in _captives:
		var captive := _captives[form] as Captive
		_stop_sparks(captive)
		targets[form] = Vector2(captive.feet.x, _floor_y)
	await _move_to(targets, duration)


## Turns everybody except `speaker` to face them.
func face_toward(speaker: Form) -> void:
	var target := _captives.get(speaker) as Captive
	if target == null:
		return
	face_point(target.feet.x, speaker)


## Turns everybody (except the one in `skip`, when it is a Form) to face the given X.
func face_point(x: float, skip := -1) -> void:
	for form: Form in _captives:
		if form == skip:
			continue
		var captive := _captives[form] as Captive
		captive.flip = x < captive.feet.x
		_set_feet(captive, captive.feet)


func _setup(room: BossPitRoom) -> void:
	var span := room.get_floor_span()
	_center_x = (span.x + span.y) * 0.5
	_floor_y = room.get_floor_y()
	# 1 tile above the highest height MAJ hovers at (her default height, where the player can strike her).
	_hold_feet_y = room.get_shape_rect("BossSprite").get_center().y - TILE_SIZE
	process_mode = Node.PROCESS_MODE_ALWAYS
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var game := get_tree().get_first_node_in_group("game")
	if game != null and game.has_signal("player_respawned"):
		game.connect("player_respawned", queue_free)


func _create(form: Form, feet: Vector2, facing_right: bool) -> Captive:
	var captive := Captive.new()
	captive.form = form
	captive.flip = not facing_right
	captive.feet = feet
	var body := CutsceneBody.from_scene(FORM_SCENES[form] as PackedScene)
	for animation in CutsceneBody.IDLE_ANIMATIONS:
		if body.animated_sprite.sprite_frames.has_animation(animation):
			captive.idle_animation = animation
			break
	if form == Form.ALIEN:
		body.z_index = ACTOR_Z_INDEX
		add_child(body)
		body.animated_sprite.play(captive.idle_animation)
		captive.body = body
	else:
		# The three robots are only the sprite of the character, drawn by an echo.
		var sprite := body.animated_sprite
		var sprite_offset := sprite.position - body.get_feet_local()
		body.remove_child(sprite)
		sprite.owner = null
		body.free()
		captive.frames = sprite.sprite_frames
		var echo := RecordingEcho.new()
		add_child(echo)
		echo.setup(sprite, sprite_offset, RecordingEcho.still_trail(feet, captive.idle_animation, captive.flip), ECHO_MATERIAL)
		echo.z_index = ACTOR_Z_INDEX
		captive.echo = echo
	_captives[form] = captive
	_set_feet(captive, feet)
	return captive


func _set_feet(captive: Captive, feet: Vector2) -> void:
	captive.feet = feet
	if captive.echo != null:
		captive.echo.show_still(feet, captive.flip)
	elif captive.body != null:
		captive.body.place_feet(feet)
		captive.body.face(not captive.flip)


func _start_sparks(captive: Captive) -> void:
	if captive.sparks != null:
		return
	var sparks: Node2D = SPARKS_SCRIPT.new()
	if captive.echo != null:
		captive.echo.add_child(sparks)
		sparks.position = Vector2(0.0, -SPARKS_HALF_SIZE.y)
	else:
		captive.body.add_child(sparks)
		sparks.position = (captive.body.get_feet_local() + Vector2(0.0, -SPARKS_HALF_SIZE.y)).round()
	sparks.z_index = 3
	sparks.call("start_looping", SPARKS_HALF_SIZE)
	captive.sparks = sparks


func _stop_sparks(captive: Captive) -> void:
	if captive.sparks == null:
		return
	captive.sparks.call("stop")
	captive.sparks.queue_free()
	captive.sparks = null


# Moves characters to new feet positions (form -> Vector2) together, and returns once they have arrived.
func _move_to(targets: Dictionary, duration: float) -> void:
	if targets.is_empty():
		return
	var tween := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel(true)
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for form: Form in targets:
		var captive := _captives[form] as Captive
		tween.tween_method(_move_captive.bind(captive, captive.feet, targets[form]), 0.0, 1.0, duration)
	await tween.finished


func _move_captive(progress: float, captive: Captive, from: Vector2, to: Vector2) -> void:
	_set_feet(captive, from.lerp(to, progress))
