extends AnimatableBody2D

const WINDUP_END := 0.3
const HOLD_END := 1.5
const THROW_END := 3.0
const RETURN_END := 3.5
const START_OFFSET := Vector2(11.0, -5.0)
const HOLD_OFFSET := Vector2 (-6.0, -14.0)
const OVERHEAD_OFFSET := Vector2(0.0, -14.0)
const THROW_DISTANCE := 88.0
const JUMP_BOOST := 60.0

@onready var sprite: Sprite2D = $Sprite2D
@onready var platform_shape: CollisionShape2D = $CollisionShape2D
@onready var hitbox: Area2D = $Hitbox
@onready var obstacle_cast: ShapeCast2D = $ObstacleCast

var elapsed := 0.0
var start_pos := Vector2.ZERO
var logical_pos := Vector2.ZERO
var hold_pos := Vector2.ZERO
var far_pos := Vector2.ZERO
var last_anchor := Vector2.ZERO
var thrower_center := Vector2.ZERO
var travel_dir := 0.0
var stuck := false
var stuck_to_course := false
var strike_pass := 0
var struck: Array[Node] = []
var ignored_players: Array[PhysicsBody2D] = []
var thrower: Node
var held_overhead := false
# How far Updrafts have carried the thrown shield off its straight path.
var draft_offset := Vector2.ZERO
var return_anchored := false

func _ready() -> void:
	add_to_group("shield_platform")
	add_to_group("shield_toss")
	set_collision_mask_value(2, true)
	set_collision_mask_value(5, true)
	set_collision_mask_value(4, true)
	obstacle_cast.collision_mask = collision_mask
	platform_shape.disabled = true
	hitbox.monitoring = false

# Call after adding to the tree. origin is the thrower's center. angle_degrees tilts the throw up (positive) or down.
func setup(
	origin: Vector2,
	facing: int,
	owner_player: Node = null,
	angle_degrees := 0.0,
	shield_texture: Texture2D = null,
) -> void:
	thrower = owner_player
	if shield_texture != null:
		sprite.texture = shield_texture
	last_anchor = origin
	thrower_center = origin
	start_pos = get_start_position(origin, facing)
	hold_pos = _push_out_of_walls(origin + Vector2(HOLD_OFFSET.x * facing, HOLD_OFFSET.y), facing, origin)
	var angle := deg_to_rad(angle_degrees)
	far_pos = hold_pos + Vector2(cos(angle) * facing, -sin(angle)) * THROW_DISTANCE
	global_position = start_pos
	logical_pos = start_pos
	reset_physics_interpolation()

# Set this as the position before add_child: an AnimatableBody2D follows its physics body, which is
# created where the node enters the tree, so moving it afterwards renders at the origin for a frame or two.
func get_start_position(origin: Vector2, facing: int) -> Vector2:
	return origin + Vector2(START_OFFSET.x * facing, START_OFFSET.y)

func setup_held_overhead(origin: Vector2, owner_player: Node) -> void:
	thrower = owner_player
	# Carried by the thrower, so its collider has to follow the parent's movement; a body synced to physics only
	# follows its own local transform and would stay where it was raised.
	sync_to_physics = false
	last_anchor = origin
	hold_pos = origin + OVERHEAD_OFFSET
	logical_pos = hold_pos
	global_position = hold_pos
	# The Guardian's sprite sheet already draws the shield held overhead.
	sprite.visible = false
	platform_shape.disabled = false
	held_overhead = true
	reset_physics_interpolation()

# If the platform would sit inside a wall, slide it back toward the Guardian until it is clear.
func _push_out_of_walls(pos: Vector2, facing: int, origin: Vector2) -> Vector2:
	var max_back := absf(pos.x - origin.x) + (platform_shape.shape as RectangleShape2D).size.x
	var back := 0.0
	while back <= max_back:
		var candidate := pos - Vector2(back * facing, 0.0)
		if not _overlaps_solid(candidate):
			return candidate
		back += 0.5
	return pos

func _overlaps_solid(pos: Vector2) -> bool:
	var params := PhysicsShapeQueryParameters2D.new()
	params.shape = platform_shape.shape
	params.transform = Transform2D(0.0, pos)
	params.collision_mask = collision_mask
	var excluded: Array[RID] = [get_rid()]
	for node in get_tree().get_nodes_in_group("player"):
		excluded.append(node.get_rid())
	params.exclude = excluded
	for result in get_world_2d().direct_space_state.intersect_shape(params, 8):
		var collider = result["collider"]
		if not (collider is Node and collider.is_in_group("enemy")):
			return true
	return false

# Horizontal velocity added to a jumping Scout; sign follows the shield's travel.
func get_jump_boost() -> float:
	return JUMP_BOOST * travel_dir

func _physics_process(delta: float) -> void:
	if held_overhead:
		if not is_instance_valid(thrower):
			queue_free()
			return
		if get_parent() != thrower:
			logical_pos = thrower.get_center() + OVERHEAD_OFFSET
			global_position = logical_pos
		return
	if stuck:
		return
	elapsed += delta
	if elapsed >= RETURN_END:
		queue_free()
		return

	var previous_x := logical_pos.x
	if elapsed < HOLD_END:
		_follow_thrower()
	var pass_index := 0
	if elapsed < WINDUP_END:
		var w := elapsed / WINDUP_END
		logical_pos = start_pos.lerp(hold_pos, w)
		sprite.rotation_degrees = 90.0 * w
	elif elapsed < HOLD_END:
		sprite.rotation_degrees = 90.0
		logical_pos = hold_pos
		platform_shape.disabled = false
	elif elapsed < THROW_END:
		var p := (elapsed - HOLD_END) / (THROW_END - HOLD_END)
		draft_offset += _get_draft_drift() * delta
		var target := hold_pos.lerp(far_pos, 1.0 - pow(1.0 - p, 2.0)) + draft_offset
		var obstacle := _find_obstacle(target)
		if not obstacle.is_empty():
			target = logical_pos + obstacle["travel"]
			if obstacle["hit_enemy"] and not obstacle["course_wall"]:
				_begin_return()
			else:
				stuck = true
				stuck_to_course = obstacle["course_wall"]
		logical_pos = target
		pass_index = 1
	else:
		if not return_anchored:
			return_anchored = true
			far_pos += draft_offset
			draft_offset = Vector2.ZERO
		var p := (elapsed - THROW_END) / (RETURN_END - THROW_END)
		logical_pos = far_pos.lerp(_get_anchor(), smoothstep(0.0, 1.0, p))
		pass_index = 2
	global_position = logical_pos

	var dx := logical_pos.x - previous_x
	travel_dir = signf(dx) if absf(dx) > 0.05 and not stuck else 0.0

	if stuck:
		hitbox.monitoring = false
		return

	hitbox.monitoring = pass_index > 0
	if pass_index != strike_pass:
		strike_pass = pass_index
		struck.clear()
	if pass_index > 0:
		_strike_overlaps()

func is_stuck() -> bool:
	return stuck

# While the shield is being raised, keep its wind-up positions with the thrower.
func _follow_thrower() -> void:
	if not is_instance_valid(thrower):
		return
	var center: Vector2 = thrower.get_center()
	var shift := center - thrower_center
	if not shift.is_zero_approx():
		start_pos += shift
		hold_pos += shift
		far_pos += shift
	thrower_center = center

# Calls a wall-stuck shield back to the Guardian.
func recall() -> void:
	if not stuck:
		return
	stuck = false
	stuck_to_course = false
	_start_return_from_here()

func shift_with_course(delta: Vector2) -> void:
	if not stuck_to_course:
		return
	logical_pos += delta
	global_position = logical_pos

# The return starts from wherever the shield currently is, draft drift included.
func _start_return_from_here() -> void:
	far_pos = logical_pos
	draft_offset = Vector2.ZERO
	return_anchored = true
	elapsed = THROW_END

# How fast the Updrafts the shield is flying through carry it (only upward and downward ones do).
# This reads the Updrafts as they are right now, so a replayed toss only drifts if the Updraft is still on.
func _get_draft_drift() -> Vector2:
	var drift := Vector2.ZERO
	for node in get_tree().get_nodes_in_group(Updraft.GROUP):
		drift += (node as Updraft).get_shield_drift(logical_pos)
	return drift

# Sweeps with a ShapeCast2D: the platform's own shape is one-way, which would ignore side hits.
func _find_obstacle(target: Vector2) -> Dictionary:
	var motion := target - logical_pos
	obstacle_cast.add_exception(self)
	for node in get_tree().get_nodes_in_group("player"):
		obstacle_cast.add_exception(node)
	obstacle_cast.target_position = motion
	obstacle_cast.force_shapecast_update()
	if not obstacle_cast.is_colliding():
		return {}
	var hit_enemy := false
	var blocked := false
	var course_wall := false
	for i in obstacle_cast.get_collision_count():
		# Only surfaces facing the throw block it, so a wall behind the Guardian can't catch the shield.
		if obstacle_cast.get_collision_normal(i).dot(motion) >= 0.0:
			continue
		blocked = true
		var collider := obstacle_cast.get_collider(i)
		if collider is Node and collider.is_in_group("maj_obstacle_course_wall"):
			course_wall = true
		if collider is Node and collider.is_in_group("enemy"):
			hit_enemy = true
	if not blocked:
		return {}
	return {
		"travel": motion * obstacle_cast.get_closest_collision_safe_fraction(),
		"hit_enemy": hit_enemy,
		"course_wall": course_wall,
	}
# Cuts the throw short: the return starts from wherever the shield currently is.
func _begin_return() -> void:
	if elapsed >= THROW_END:
		return
	_start_return_from_here()

func _get_anchor() -> Vector2:
	for node in get_tree().get_nodes_in_group("player"):
		_ignore_player(node)
		if not is_instance_valid(thrower) and not node.replaying and not node.lingering:
			last_anchor = node.get_center()
	if is_instance_valid(thrower):
		last_anchor = thrower.get_center()
	return last_anchor

# The returning shield passes through the player (whichever form is active) instead of bumping into it.
func _ignore_player(player: PhysicsBody2D) -> void:
	if ignored_players.has(player):
		return
	ignored_players.append(player)
	add_collision_exception_with(player)
	player.add_collision_exception_with(self)

func _strike_overlaps() -> void:
	var targets: Array[Node] = []
	targets.append_array(hitbox.get_overlapping_bodies())
	targets.append_array(hitbox.get_overlapping_areas())
	for target in targets:
		if struck.has(target):
			continue
		if target.is_in_group("enemy") and target.has_method("take_hit"):
			target.take_hit(self)
		elif target.is_in_group("switch") and target.has_method("activate"):
			target.activate()
		else:
			continue
		struck.append(target)
		_begin_return()
