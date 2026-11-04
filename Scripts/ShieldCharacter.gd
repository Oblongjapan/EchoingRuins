extends "res://Scripts/PlayerCharacter.gd"

const SHIELD_TOSS_SCENE := preload("res://Scenes/Objects/ShieldToss.tscn")
const BLOCK_OFFSET := Vector2(5.5, -2.5)

@export_group("Abilities")
@export var can_block := true
@export var can_shield_toss := true
## Seconds for the held shield to raise into the blocking stance.
@export var block_raise_time := 0.08
## Walk speed multiplier while blocking (0 = stand still, 1 = full speed). You can't jump or turn while blocking.
@export_range(0.0, 1.0, 0.05) var block_move_speed_multiplier := 0.4
## Walk animation speed multiplier while blocking (1 = normal walk animation speed).
@export_range(0.1, 1.0, 0.05) var block_walk_animation_speed := 0.5
@export_group("")

@onready var held_shield: Sprite2D = $HeldShield
@onready var block_body: AnimatableBody2D = $BlockBody
@onready var block_shape: CollisionShape2D = $BlockBody/CollisionShape2D
@onready var block_area: Area2D = $BlockArea

var blocking := false
var block_facing := 1
var raise_tween: Tween

func set_facing(direction: int) -> void:
	super.set_facing(direction)
	if is_node_ready():
		held_shield.flip_h = direction < 0

func _ready() -> void:
	super._ready()
	var frames := animated_sprite.sprite_frames
	frames.add_animation("Block")
	frames.set_animation_speed("Block", 5.0)
	frames.set_animation_loop("Block", false)
	# Static shield-up pose; walking while blocking uses the Walking animation instead.
	frames.add_frame("Block", _get_frame(idle_texture, 16))

	add_collision_exception_with(block_body)
	block_area.body_entered.connect(_on_block_contact)
	block_area.area_entered.connect(_on_block_contact)
	_set_blocking(false)

func _before_move(_delta: float) -> void:
	var toss_active := not _get_own_tosses().is_empty()
	var want_block := can_block and is_action_held() and not toss_active
	if want_block != blocking:
		_set_blocking(want_block)
	if is_special_just_pressed():
		if toss_active:
			_recall_shield()
		elif can_shield_toss and not blocking:
			_shield_toss()

# A replayed Guardian only manages the shields it threw. The live Guardian manages every shield that
# isn't a replay's (including ones left behind by an earlier form), and recalls replays' shields too.
func _get_own_tosses() -> Array[Node]:
	var tosses: Array[Node] = []
	for toss in get_tree().get_nodes_in_group("shield_toss"):
		var thrower_node = toss.thrower
		var thrown_by_replay: bool = is_instance_valid(thrower_node) and thrower_node.replaying
		var owned: bool = (toss.thrower == self) if replaying else not thrown_by_replay
		if owned:
			tosses.append(toss)
	return tosses

func _recall_shield() -> void:
	var tosses := _get_own_tosses()
	if not replaying:
		tosses = get_tree().get_nodes_in_group("shield_toss")
	for toss in tosses:
		toss.recall()

func _set_blocking(active: bool) -> void:
	blocking = active
	jump_locked = active
	facing_locked = active
	idle_animation = &"Block" if active else &"idle"
	speed_multiplier = block_move_speed_multiplier if active else 1.0
	walk_animation_scale = block_walk_animation_speed if active else 1.0
	held_shield.visible = active
	block_shape.disabled = not active
	block_area.monitoring = active
	if raise_tween:
		raise_tween.kill()

	if not active:
		return

	block_facing = get_facing()
	var block_position := collision_shape.position + Vector2(BLOCK_OFFSET.x * block_facing, BLOCK_OFFSET.y)
	held_shield.position = block_position
	block_body.position = block_position
	block_area.position = block_position
	animated_sprite.play("Block")

	held_shield.scale = Vector2(1.0, 0.3)
	raise_tween = create_tween()
	raise_tween.tween_property(held_shield, "scale", Vector2.ONE, block_raise_time)

func _on_block_contact(target: Node2D) -> void:
	if target.is_in_group("projectile"):
		target.queue_free()
	elif target.is_in_group("enemy") and target.has_method("repel"):
		var away := signf(target.global_position.x - block_body.global_position.x)
		target.repel(away if away != 0.0 else float(block_facing))

func _shield_toss() -> void:
	var toss := SHIELD_TOSS_SCENE.instantiate()
	get_tree().current_scene.add_child(toss)
	toss.setup(get_center(), get_facing(), self)
