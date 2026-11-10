extends Node2D
## Floppy Tree: one retractable platform per Color Shift mode. Only the platform matching the Wisp's color is extended.

const MinigameColor = preload("res://Scripts/Minigame/MinigameColor.gd")

const FRAMES_PER_COLOR := 4

var _wisp: Node
var _active_mode: int = MinigameColor.Mode.GREEN
var _sprites: Array[Sprite2D] = []
var _open_player: AnimationPlayer
var _close_player: AnimationPlayer


func _ready() -> void:
	add_to_group("minigame_objects")
	_sprites = [$Green, $Red, $Blue]
	_open_player = $AnimationPlayer
	# One AnimationPlayer can't run the Open and Close animations at the same time, so Close gets its own.
	_close_player = AnimationPlayer.new()
	_close_player.name = "CloseAnimationPlayer"
	add_child(_close_player)
	for library_name in _open_player.get_animation_library_list():
		_close_player.add_animation_library(library_name, _open_player.get_animation_library(library_name))
	for mode in _sprites.size():
		_sprites[mode].frame_changed.connect(_update_collision.bind(mode))
	_apply_final_state()
	for wisp in get_tree().get_nodes_in_group("minigame_wisp"):
		bind_wisp(wisp)


func bind_wisp(wisp: Node) -> void:
	if wisp == _wisp:
		return
	_wisp = wisp
	_wisp.color_changed.connect(_on_color_changed)
	_active_mode = _wisp.color_mode
	_apply_final_state()


func _on_color_changed(old_mode: int, new_mode: int) -> void:
	# A shift during the previous shift's animations skips them to their end state.
	if _open_player.is_playing() or _close_player.is_playing():
		_open_player.stop()
		_close_player.stop()
		_apply_final_state()
	_active_mode = new_mode
	_open_player.play(MinigameColor.mode_name(new_mode) + "Open")
	_close_player.play(MinigameColor.mode_name(old_mode) + "Close")


func _apply_final_state() -> void:
	for mode in _sprites.size():
		var base := mode * FRAMES_PER_COLOR
		_sprites[mode].frame = base + (FRAMES_PER_COLOR - 1 if mode == _active_mode else 0)
		_update_collision(mode)


# Collision[N] matches the frame the color's Sprite2D is currently displaying (frame 0 -> Collision1 ... frame 3 -> Collision4).
func _update_collision(mode: int) -> void:
	var sprite := _sprites[mode]
	var active_index := sprite.frame % FRAMES_PER_COLOR + 1
	for index in range(1, FRAMES_PER_COLOR + 1):
		var shape := sprite.get_node("Area2D/Collision%d" % index) as CollisionShape2D
		shape.disabled = index != active_index
