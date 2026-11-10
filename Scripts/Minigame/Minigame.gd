extends Node2D
## Minigame level: spawns the Wisp and reports when it stands on top of the TopFloor.

signal completed

const WISP_SCENE := preload("res://Scenes/Minigame/Characters/MinigameWisp.tscn")

@onready var _player_container: Node2D = $MinigameCharacterManager/MinigamePlayerContainer
@onready var _cinematic: Node2D = $CinematicIntro
@onready var _spawn_point: Marker2D = $SpawnPoint
@onready var _goal_shape: CollisionShape2D = $Collision/TopFloor/CollisionShape2D

var wisp: Node2D
var is_completed := false


func _ready() -> void:
	wisp = WISP_SCENE.instantiate()
	wisp.solids_root = self
	_player_container.add_child(wisp)
	wisp.global_position = _spawn_point.global_position
	wisp.reset_physics_interpolation()
	wisp.landed.connect(_on_wisp_landed)
	# The Wisp stays hidden and inactive until the intro cinematic hands control over.
	wisp.visible = false
	wisp.process_mode = Node.PROCESS_MODE_DISABLED
	_cinematic.bind_wisp(wisp)
	_cinematic.intro_finished.connect(_on_intro_finished)


func _on_intro_finished() -> void:
	wisp.global_position = _spawn_point.global_position
	wisp.reset_physics_interpolation()
	wisp.process_mode = Node.PROCESS_MODE_INHERIT
	wisp.visible = true


func _on_wisp_landed(shape: CollisionShape2D) -> void:
	if shape == _goal_shape and not is_completed:
		is_completed = true
		completed.emit()
