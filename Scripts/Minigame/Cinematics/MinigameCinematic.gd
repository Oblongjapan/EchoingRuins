extends Node2D
## Minigame intro cinematic. Plays when the PLAY button is pressed, then stays in the scene so the
## LeftHand/RightHand nodes can react to the Wisp's Color Shift and Gear Shift during gameplay.

signal intro_finished
signal play_requested(puzzle_name: String)
signal hack_moment_finished

const MinigameColor = preload("res://Scripts/Minigame/MinigameColor.gd")

enum Hand { LEFT, RIGHT }

## VFX sprite-sheet frames for each Color Mode (indexed by MinigameColor.Mode).
const VFX_SEQUENCES := [[0, 3, 6], [1, 4, 7], [2, 5, 8]]
const VFX_FRAME_TIME := 0.1
const GEAR_RANGE := 5.0
const GEAR_SPEED := 40.0

var _wisp: Node
var _active := false
var _base_positions: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _hands: Array[Node2D] = []
var _vfx: Array[Sprite2D] = []
var _gear_offset := Vector2.ZERO
var _gear_loop_time := 0.0
var _shot_time: Array[float] = [-1.0, -1.0]
var _shot_mode: Array[int] = [0, 0]

@onready var _player: AnimationPlayer = $AnimationPlayer
@onready var _button: Button = $DebugStarter/Button
@onready var _puzzle_selector: OptionButton = $DebugStarter/OptionButton
@onready var _maj_hack: AnimatedSprite2D = $MajHack


func _ready() -> void:
	_hands = [$LeftHand, $RightHand]
	_vfx = [$LeftHand/VFX, $RightHand/VFX]
	_button.pressed.connect(_on_button_pressed)
	_player.animation_finished.connect(_on_animation_finished)
	_maj_hack.animation_finished.connect(_on_maj_hack_animation_finished)


func configure_puzzles(puzzle_names: Array[String]) -> void:
	_puzzle_selector.clear()
	for puzzle_name in puzzle_names:
		_puzzle_selector.add_item(puzzle_name)
	if not puzzle_names.is_empty():
		_puzzle_selector.select(0)


func select_puzzle(puzzle_name: String) -> void:
	for index in _puzzle_selector.item_count:
		if _puzzle_selector.get_item_text(index) == puzzle_name:
			_puzzle_selector.select(index)
			return


## Starts the intro as if the PLAY button had been pressed.
func start_play() -> void:
	_on_button_pressed()


func get_selected_puzzle() -> String:
	var selected := _puzzle_selector.selected
	if selected < 0:
		return ""
	return _puzzle_selector.get_item_text(selected)


func bind_wisp(wisp: Node) -> void:
	_wisp = wisp
	_wisp.color_changed.connect(_on_color_changed)


func _on_button_pressed() -> void:
	_button.disabled = true
	_puzzle_selector.visible = false
	play_requested.emit(get_selected_puzzle())
	_player.play(&"Play")


## Plays the Hack Moment without the Minigame being playable afterwards.
func play_hack_moment(animation: StringName = &"") -> void:
	$DebugStarter.visible = false
	if not animation.is_empty():
		if not _maj_hack.sprite_frames.has_animation(animation):
			push_error("Minigame cinematic has no hack animation named '%s'." % animation)
			_player.play(&"Play_2")
			return
		_maj_hack.show()
		_maj_hack.play(animation)
		return
	_player.play(&"Play_2")


func set_handoff_position(global_position: Vector2) -> void:
	var animation := _player.get_animation(&"Play")
	if animation == null:
		push_error("Minigame cinematic has no 'Play' animation.")
		return

	var position_track := animation.find_track(NodePath("IntroWisp:position"), Animation.TYPE_VALUE)
	if position_track < 0:
		push_error("Minigame cinematic 'Play' animation has no IntroWisp position track.")
		return

	var local_position := to_local(global_position)
	for key_data in [[5.466667, local_position - Vector2(0, 24)], [6.0, local_position]]:
		var key_index := animation.track_find_key(position_track, key_data[0])
		if key_index < 0:
			push_error("Minigame cinematic 'Play' animation is missing a handoff position key.")
			return
		animation.track_set_key_value(position_track, key_index, key_data[1])


func _on_animation_finished(animation_name: StringName) -> void:
	if animation_name == &"Play_2":
		hack_moment_finished.emit()
		return
	if animation_name != &"Play":
		return
	# The hands stay where the animation left them; that is their standard gameplay position.
	for hand in Hand.values():
		_base_positions[hand] = _hands[hand].position
	_active = true
	intro_finished.emit()


func _on_maj_hack_animation_finished() -> void:
	if _maj_hack.visible:
		hack_moment_finished.emit()


func _process(delta: float) -> void:
	if not _active:
		return
	var direction := _read_gear_direction()
	var gear_active := direction != Vector2.ZERO
	_gear_offset = _gear_offset.move_toward(direction.normalized() * GEAR_RANGE, GEAR_SPEED * delta)
	_gear_loop_time = _gear_loop_time + delta if gear_active else 0.0
	for hand in Hand.values():
		_hands[hand].position = _base_positions[hand] + _gear_offset.round()
		_update_vfx(hand, delta, gear_active)


func _update_vfx(hand: int, delta: float, gear_active: bool) -> void:
	var sprite := _vfx[hand]
	if _shot_time[hand] >= 0.0:
		_shot_time[hand] += delta
		var index := int(_shot_time[hand] / VFX_FRAME_TIME)
		if index < VFX_SEQUENCES[_shot_mode[hand]].size():
			sprite.visible = true
			sprite.frame = VFX_SEQUENCES[_shot_mode[hand]][index]
			return
		_shot_time[hand] = -1.0
	if gear_active:
		var sequence: Array = VFX_SEQUENCES[_wisp.color_mode]
		sprite.visible = true
		sprite.frame = sequence[int(_gear_loop_time / VFX_FRAME_TIME) % sequence.size()]
	else:
		sprite.visible = false


func _on_color_changed(_old_mode: int, new_mode: int) -> void:
	if not _active:
		return
	var hand: int = Hand.RIGHT if _wisp.last_shift_forward else Hand.LEFT
	_shot_time[hand] = 0.0
	_shot_mode[hand] = new_mode


func _read_gear_direction() -> Vector2:
	if not Input.is_action_pressed("special"):
		return Vector2.ZERO
	return Vector2(
		float(Input.is_action_pressed("ui_right")) - float(Input.is_action_pressed("ui_left")),
		float(Input.is_action_pressed("ui_down")) - float(Input.is_action_pressed("ui_up")))
