class_name Currency
extends Area2D
## A single COMPONENT currency pickup (dropped by enemies etc.). Each type has its own scene
## (Scenes/BaseGame/Objects/Currencies) that sets `kind`. Map objects that break down into
## currencies are Collectibles. Adds to the shared Economy totals, so it works in any scene.
## Only the live player can collect it.

signal collected(kind: Kind, amount: int)

enum Kind { ROBOT_FRAMES, FRAME_PARTS, CIRCUITS, ICHOR }
## TOUCH: collected on contact. INSPECT: collected by pressing `interact_action` while overlapping.
enum PickupMode { TOUCH, INSPECT }

const ECONOMY_KEYS := {
	Kind.ROBOT_FRAMES: "frames",
	Kind.FRAME_PARTS: "parts",
	Kind.CIRCUITS: "circuits",
	Kind.ICHOR: "ichor",
}

@export var kind := Kind.FRAME_PARTS
@export var pickup_mode := PickupMode.TOUCH
@export var interact_action: StringName = &"interact"
@export_group("Amount")
@export_range(1, 999, 1) var amount_min := 1
@export_range(1, 999, 1) var amount_max := 1
@export_group("Drops")
## Chance (0-1) that a drop source spawns this. Read it with roll_drop().
@export_range(0.0, 1.0, 0.01) var drop_chance := 1.0
## Relative weight when a drop table picks between several currencies.
@export_range(0.0, 100.0, 0.1, "or_greater") var spawn_weight := 1.0
## Seconds before it disappears. 0 = never.
@export_range(0.0, 600.0, 0.5, "or_greater") var despawn_time := 0.0
@export_group("Audio")
@export var pickup_sound: AudioStream

## Set before adding to the tree to fix the amount; otherwise it is rolled from amount_min/max in _ready.
var amount := 0

var _players: Array[Node2D] = []
var _collected := false

@onready var _prompt: Label = get_node_or_null("InteractPrompt") as Label


func _ready() -> void:
	add_to_group("currency")
	if _prompt != null:
		_prompt.set("action", interact_action)
	if amount <= 0:
		amount = roll_amount()
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	set_process(pickup_mode == PickupMode.INSPECT)
	if despawn_time > 0.0:
		get_tree().create_timer(despawn_time).timeout.connect(queue_free)


func _process(_delta: float) -> void:
	if not _players.is_empty() and Input.is_action_just_pressed(interact_action):
		collect()


func roll_amount() -> int:
	return randi_range(mini(amount_min, amount_max), maxi(amount_min, amount_max))


func roll_drop() -> bool:
	return randf() < drop_chance


func collect() -> void:
	if _collected:
		return
	_collected = true
	Economy.add(ECONOMY_KEYS[kind], amount)
	collected.emit(kind, amount)
	visible = false
	set_deferred("monitoring", false)
	if pickup_sound == null:
		queue_free()
		return
	var audio := AudioStreamPlayer2D.new()
	audio.stream = pickup_sound
	audio.bus = &"SFX"
	add_child(audio)
	audio.play()
	await audio.finished
	queue_free()


func _is_collector(body: Node2D) -> bool:
	return body is PlayerCharacter and not body.replaying


func _on_body_entered(body: Node2D) -> void:
	if not _is_collector(body):
		return
	if pickup_mode == PickupMode.TOUCH:
		collect()
	elif not _players.has(body):
		_players.append(body)
		_update_prompt()


func _on_body_exited(body: Node2D) -> void:
	_players.erase(body)
	_update_prompt()


func _update_prompt() -> void:
	if _prompt != null:
		_prompt.visible = not _players.is_empty()
