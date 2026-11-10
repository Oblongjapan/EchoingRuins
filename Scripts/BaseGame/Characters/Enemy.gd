extends CharacterBody2D

const WALK_SPEED := 20.0
const REPEL_SPEED := 90.0

@export_range(1, 100, 1) var health := 1

var walk_direction := -1.0
var repelled := false
var repel_direction := 0.0

func _ready() -> void:
	add_to_group("enemy")
	set_collision_mask_value(2, true)
	var notifier := VisibleOnScreenNotifier2D.new()
	add_child(notifier)
	notifier.screen_exited.connect(_on_screen_exited)

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta
	velocity.x = repel_direction * REPEL_SPEED if repelled else walk_direction * WALK_SPEED
	move_and_slide()

# Called by the Guardian's shield: run away from the shield until off screen.
func repel(direction_x: float) -> void:
	repelled = true
	repel_direction = direction_x

func take_hit(_source: Node = null) -> void:
	take_damage(1, _source)

func take_damage(amount: int, _source: Node = null) -> void:
	health -= maxi(amount, 0)
	if health <= 0:
		queue_free()

func _on_screen_exited() -> void:
	if repelled:
		queue_free()
