extends "res://Scripts/BaseGame/Characters/PlayerCharacter.gd"
class_name WarriorCharacter

@export_group("Warrior")
@export var lunge_speed := 110.0
@export_group("")

@onready var sword_pivot: Node2D = $SwordPivot
@onready var sword: Sprite2D = $SwordPivot/Sword
@onready var sword_hitbox: Area2D = $SwordPivot/SwordHitbox
@onready var animation_player: AnimationPlayer = $AnimationPlayer

var _locked_facing := 1
var _sword_pivot_right_position := Vector2.ZERO
var lunge_moving := false
var _previous_movement_locked := false
var _previous_facing_locked := false
var _hit_targets: Array[Node] = []

func set_facing(direction: int) -> void:
	super.set_facing(direction)
	if is_node_ready():
		_update_sword_facing(direction)

func is_attacking() -> bool:
	return animation_player.is_playing()

func _ready() -> void:
	super._ready()
	_sword_pivot_right_position = sword_pivot.position
	_update_sword_facing(get_facing())
	sword_hitbox.add_to_group("weapon_hitbox")
	sword_hitbox.body_entered.connect(_on_sword_body_entered)
	sword_hitbox.area_entered.connect(_on_sword_area_entered)
	animation_player.animation_finished.connect(_on_animation_finished)
	sword.visible = false
	sword_hitbox.monitoring = false

func _before_move(_delta: float) -> void:
	if not animation_player.is_playing():
		if is_special_just_pressed():
			_start_attack(&"LungeAttack")
		elif is_action_just_pressed():
			_start_attack(&"Attack")

	horizontal_movement_override = lunge_moving
	horizontal_velocity_override = _locked_facing * lunge_speed if lunge_moving else 0.0

func _start_attack(animation_name: StringName) -> void:
	_locked_facing = get_facing()
	_previous_movement_locked = movement_locked
	_previous_facing_locked = facing_locked
	facing_locked = true
	_update_sword_facing(_locked_facing)
	if animation_name == &"LungeAttack":
		movement_locked = true
	else:
		sword_pivot.rotation = 0.0
		sword.visible = true
		sword_hitbox.monitoring = true
		lunge_moving = true
		_hit_targets.clear()
	animation_player.play(animation_name)

func _begin_swing() -> void:
	_hit_targets.clear()

func _on_sword_body_entered(body: Node2D) -> void:
	_hit_enemy(body)

func _on_sword_area_entered(area: Area2D) -> void:
	_hit_enemy(area)

func _hit_enemy(target: Node) -> void:
	var hittable := target.is_in_group("enemy") or target.is_in_group("switch")
	if not hittable or not target.has_method("take_hit") or _hit_targets.has(target):
		return
	_hit_targets.append(target)
	target.take_hit(self)

func _on_animation_finished(_animation_name: StringName) -> void:
	sword.visible = false
	sword_hitbox.set_deferred("monitoring", false)
	lunge_moving = false
	horizontal_movement_override = false
	movement_locked = _previous_movement_locked
	facing_locked = _previous_facing_locked
	sword_pivot.rotation = 0.0
	_update_sword_facing(get_facing())

func _update_sword_facing(direction: int) -> void:
	var sprite_center_x := animated_sprite.position.x
	sword_pivot.position.x = (
		_sword_pivot_right_position.x
		if direction >= 0
		else 2.0 * sprite_center_x - _sword_pivot_right_position.x
	)
	sword_pivot.scale.x = -1.0 if direction < 0 else 1.0
