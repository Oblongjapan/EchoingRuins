extends CharacterBody2D

const SPEED = 100.0
const JUMP_VELOCITY = -200.0

# Get a reference to the AnimatedSprite2D node
@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D

func _ready() -> void:
	set_collision_mask_value(2, true)

func _physics_process(delta: float) -> void:
	# 1. Apply Gravity (makes the character fall back to the ground)
	if not is_on_floor():
		velocity += get_gravity() * delta

	# 2. Handle Jump input using Z
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY

	# 3. Get horizontal movement input (Left / Right)
	var direction := Input.get_axis("ui_left", "ui_right")
	if direction:
		velocity.x = direction * SPEED
		
		# Flip the sprite left or right based on movement direction
		if direction > 0:
			animated_sprite.flip_h = false  # Facing Right
		elif direction < 0:
			animated_sprite.flip_h = true   # Facing Left
	else:
		velocity.x = move_toward(velocity.x, 0, SPEED)

	# 4. Handle Animations based on movement state
	if is_on_floor():
		if velocity.x != 0:
			animated_sprite.play("Walking")
		else:
			animated_sprite.play("idle")
	else:
		# Optional: Put air/jump animations here if you have them later
		pass

	# 5. Move the character and resolve tilemap collisions
	move_and_slide()
