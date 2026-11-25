extends "res://Scripts/BaseGame/Characters/PlayerCharacter.gd"

const SHIELD_TOSS_SCENE := preload("res://Scenes/BaseGame/Objects/Projectiles/ShieldToss.tscn")
const BLOCK_OFFSET := Vector2(11.0, -5.0)
const BLOCK_OVERHEAD_OFFSET := Vector2(0.0, -14.0)
## Fall speed multiplier while holding the shield overhead in a downward Updraft.
const KITE_DOWNDRAFT_FALL_MULTIPLIER := 1.5
## How long a Shift Cancelled Guardian keeps blocking after the player shapeshifts away.
const SHIFT_CANCEL_BLOCK_SECONDS := 3.0

@export_group("Abilities")
@export var can_block := true
@export var can_shield_toss := true
## Special [X] + up or down: throw the shield at an angle instead of straight ahead.
@export var can_angled_toss := true
@export_range(0.0, 90.0, 1.0) var angled_toss_degrees := 30.0
## Action [Z] + up: hold the shield above your head to block attacks from above (Block Stance, Kite).
@export var can_kite := true
## Allows holding the shield overhead to slow the Guardian's fall.
@export var can_shield_float := true
## Multiplier applied to downward speed and gravity while shield floating.
@export_range(0.0, 1.0, 0.05) var slow_fall_multiplier := 0.5
## Upward speed (pixels per second) an Updraft carries the Guardian at while the shield is held overhead.
@export_range(0.0, 200.0, 1.0) var updraft_float_speed := 40.0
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
# The overhead shield is a one-way platform so the Scout can jump up through it, like a tossed shield.
@onready var overhead_shape: CollisionShape2D = $BlockBody/OverheadShape
@onready var block_area: Area2D = $BlockArea

var blocking := false
var block_facing := 1
var raise_tween: Tween
var overhead_shield: Node

func set_facing(direction: int) -> void:
	super.set_facing(direction)
	if is_node_ready():
		held_shield.flip_h = direction < 0

# The raised shield stops enemy attacks coming from the side it faces. An overhead shield doesn't.
func take_hit(source: Node = null) -> void:
	try_take_hit(source)

func try_take_hit(source: Node = null) -> bool:
	if _is_blocking_enemy_attack(source):
		return false
	return super.try_take_hit(source)

func _is_blocking_enemy_attack(source: Node) -> bool:
	var attacker := source as Node2D
	if not blocking or attacker == null or not (attacker.is_in_group("enemy") or attacker.is_in_group("enemy_projectile")) or _is_shield_overhead():
		return false
	return (attacker.global_position.x - get_center().x) * block_facing >= 0.0

func _is_shield_overhead() -> bool:
	return can_kite and get_climb_input() > DIRECTION_INPUT_THRESHOLD

# Blocking can keep going after a Shapeshift, holding the same stance and walking the way it was.
func is_shift_cancellable() -> bool:
	return blocking

func _get_lingering_input_state() -> Dictionary:
	return {
		"axis": get_input_axis(),
		"climb": get_climb_input(),
		"action": true,
	}

func _get_lingering_duration() -> float:
	return SHIFT_CANCEL_BLOCK_SECONDS

func _ready() -> void:
	super._ready()
	add_collision_exception_with(block_body)
	block_area.body_entered.connect(_on_block_contact)
	block_area.area_entered.connect(_on_block_contact)
	_set_blocking(false)

func _before_move(_delta: float) -> void:
	var want_overhead_shield := can_shield_float and can_shield_toss and not is_on_floor() and is_action_held()
	if want_overhead_shield:
		if blocking:
			_set_blocking(false)
		_show_overhead_shield()
	else:
		_hide_overhead_shield()

	var toss_active := not _get_own_tosses().is_empty()
	var want_block := can_block and is_action_held() and not want_overhead_shield and not toss_active
	if want_block != blocking:
		_set_blocking(want_block)
	if blocking:
		_update_block_position()
	if is_special_just_pressed() and not want_overhead_shield:
		if toss_active:
			_recall_shield()
		elif can_shield_toss and not blocking:
			_shield_toss()

func _get_gravity_scale() -> float:
	return super() * _get_shield_float_fall_multiplier()

func _get_max_fall_speed() -> float:
	return super() * _get_shield_float_fall_multiplier()

# The shield held overhead slows a fall, but in a downward Updraft it catches the draft and speeds the fall instead.
func _get_shield_float_fall_multiplier() -> float:
	if not can_shield_float or velocity.y <= 0.0 or not is_action_held():
		return 1.0
	return KITE_DOWNDRAFT_FALL_MULTIPLIER if is_in_downdraft() else slow_fall_multiplier

func _is_side_draft_slowdown_negated() -> bool:
	return blocking

# The Kite Block Stance's overhead shield blocks a downward Updraft above it.
func get_downdraft_blocker() -> CollisionObject2D:
	if blocking and _is_shield_overhead():
		return block_body
	return null

# Holding the shield overhead (Kite Block Stance, or the shield raised while airborne) lets an Updraft carry the Guardian up.
func _get_updraft_float_speed() -> float:
	var overhead_shield_raised := is_instance_valid(overhead_shield) and not overhead_shield.is_queued_for_deletion()
	if overhead_shield_raised or (blocking and _is_shield_overhead()):
		return updraft_float_speed
	return 0.0

# A replayed Guardian only manages the shields it threw. The live Guardian manages every shield that
# isn't a replay's (including ones left behind by an earlier form), and recalls replays' shields too.
func _get_own_tosses() -> Array[Node]:
	var tosses: Array[Node] = []
	for toss in get_tree().get_nodes_in_group("shield_toss"):
		var thrower_node = toss.thrower
		var thrown_by_replay: bool = is_instance_valid(thrower_node) and thrower_node.replaying
		var owned: bool = (toss.thrower == self) if replaying else not thrown_by_replay
		if owned and not toss.is_queued_for_deletion():
			tosses.append(toss)
	return tosses

func _show_overhead_shield() -> void:
	if is_instance_valid(overhead_shield):
		return
	overhead_shield = SHIELD_TOSS_SCENE.instantiate()
	overhead_shield.position = collision_shape.position + overhead_shield.OVERHEAD_OFFSET
	add_child(overhead_shield)
	add_collision_exception_with(overhead_shield)
	overhead_shield.add_collision_exception_with(self)
	overhead_shield.setup_held_overhead(get_center(), self)

func _hide_overhead_shield() -> void:
	if is_instance_valid(overhead_shield):
		overhead_shield.queue_free()
	overhead_shield = null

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
	overhead_shape.disabled = true
	block_area.monitoring = active
	if raise_tween:
		raise_tween.kill()

	if not active:
		held_shield.rotation = 0.0
		block_body.rotation = 0.0
		block_area.rotation = 0.0
		return

	block_facing = get_facing()
	_update_block_position()
	held_shield.reset_physics_interpolation()
	block_body.reset_physics_interpolation()
	animated_sprite.play("Block")
	held_shield.scale = Vector2(1.0, 0.3)
	raise_tween = create_tween()
	raise_tween.tween_property(held_shield, "scale", Vector2.ONE, block_raise_time)

func _update_block_position() -> void:
	var overhead := _is_shield_overhead()
	if overhead:
		var block_position := collision_shape.position + BLOCK_OVERHEAD_OFFSET
		held_shield.position = block_position
		block_body.position = block_position
		block_area.position = block_position
		held_shield.rotation_degrees = 90.0
		block_body.rotation = 0.0
		block_area.rotation_degrees = 90.0
		block_shape.disabled = true
		overhead_shape.disabled = false
	else:
		var block_position := collision_shape.position + Vector2(BLOCK_OFFSET.x * block_facing, BLOCK_OFFSET.y)
		held_shield.position = block_position
		block_body.position = block_position
		block_area.position = block_position
		held_shield.rotation = 0.0
		block_body.rotation = 0.0
		block_area.rotation = 0.0
		block_shape.disabled = false
		overhead_shape.disabled = true

func _on_block_contact(target: Node2D) -> void:
	if target.is_in_group("projectile"):
		target.queue_free()
	elif target.is_in_group("enemy") and target.has_method("repel"):
		var away := signf(target.global_position.x - block_body.global_position.x)
		target.repel(away if away != 0.0 else float(block_facing))

func _shield_toss() -> void:
	var angle := 0.0
	if can_angled_toss:
		var vertical := get_climb_input()
		if vertical > DIRECTION_INPUT_THRESHOLD:
			angle = angled_toss_degrees
		elif vertical < -DIRECTION_INPUT_THRESHOLD:
			angle = -angled_toss_degrees
	var toss := SHIELD_TOSS_SCENE.instantiate()
	toss.position = toss.get_start_position(get_center(), get_facing())
	get_tree().current_scene.add_child(toss)
	toss.setup(get_center(), get_facing(), self, angle)
