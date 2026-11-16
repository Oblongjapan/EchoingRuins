extends Sprite2D
## Player-controlled Wisp for the Minigame mode (Walk, Hop/Launch, Color Shift, Gear Shift).
## Collision is resolved against every CollisionShape2D under `solids_root` (Rectangle and Segment shapes)
## so that moving/rotating objects and per-color collisions work without touching shared physics settings.

signal color_changed(old_mode: int, new_mode: int)
## Emitted every physics frame while [X] and a direction key are held.
signal gear_held(direction: Vector2, delta: float)
## Emitted when a direction key is pressed while [X] is held.
signal gear_pressed(direction: Vector2i)
signal landed(shape: CollisionShape2D)

const MinigameColor = preload("res://Scripts/Minigame/MinigameColor.gd")

const TAP_CHARGE_TIME := 0.3
const FULL_CHARGE_TIME := 2.0
const LAUNCH_ANIMATION_CHARGE_TIME := 1.0

const MAX_STEP := 0.5
const OVERLAP_EPSILON := 0.001
const FLOOR_MIN_NORMAL_Y := 0.7071
const STEEP_SLOPE_MIN_NORMAL_Y := 0.05
const FLOOR_SNAP_DISTANCE := 1.5
const TIP_SLIDE_SPEED := 24.0

@export_group("Movement")
@export var walk_speed := 20.0
## Pixels per second squared. Low on purpose so jumps feel floaty.
@export var gravity := 60.0
@export var max_fall_speed := 120.0

@export_group("Hop and Launch")
## Peak height in pixels of a Hop (a Hop must stay between 8 and 16).
@export var hop_height := 12.0
## Peak height in pixels of a full Launch (must stay between 24 and 32).
@export var launch_height := 28.0
## Horizontal speed in pixels per second of a Hop.
@export var hop_speed_x := 22.0
## Horizontal speed in pixels per second of a full Launch.
@export var launch_speed_x := 8.0
@export_group("")

## Root whose Area2D collision shapes act as solid. Defaults to the current scene.
var solids_root: Node
var color_mode: int = MinigameColor.Mode.GREEN
## True when the last Color Shift came from [Right Shift] (forward), false for [Left Shift].
var last_shift_forward := true
var velocity := Vector2.ZERO
var grounded := false
var facing := 1
var charging := false
var charge_time := 0.0
var floor_shape: CollisionShape2D

var _solids: Array[CollisionShape2D] = []
var _body_shape: CollisionShape2D
var _half_extents := Vector2(4, 4)
var _body_offset := Vector2.ZERO
var _animation_player: AnimationPlayer
var _color_display: ColorRect
var _trajectory_marker: TextureRect
var _display_edges := Vector2.ZERO
var _marker_edges := Vector2.ZERO
var _animation_name := &""
var _launch_animation := &""
var _launched_this_frame := false
var _unresolved := false
var _steep_sides := 0
var _steep_shape: CollisionShape2D
var _z_pressed_pending := false
var _frame_floor: CollisionShape2D
var _platform: Node
var _last_landed_shape: CollisionShape2D


func _ready() -> void:
	add_to_group("minigame_wisp")
	process_physics_priority = 10
	_animation_player = $AnimationPlayer
	_color_display = $ColorModeDisplay
	_trajectory_marker = $TrajectoryMarker
	_body_shape = $Area2D/CollisionShape2D
	var rectangle := _body_shape.shape as RectangleShape2D
	if rectangle != null:
		_half_extents = rectangle.size * 0.5
	_body_offset = _body_shape.global_position - global_position
	_display_edges = Vector2(_color_display.offset_left, _color_display.offset_right)
	_marker_edges = Vector2(_trajectory_marker.offset_left, _trajectory_marker.offset_right)
	_trajectory_marker.visible = false
	_set_facing(1)
	_update_color_display()
	refresh_solids()
	for object in get_tree().get_nodes_in_group("minigame_objects"):
		if object.has_method("bind_wisp"):
			object.bind_wisp(self)


func refresh_solids() -> void:
	_solids.clear()
	var root := solids_root if solids_root != null else get_tree().current_scene
	if root != null:
		_collect_solids(root)


func _collect_solids(node: Node) -> void:
	if node == self:
		return
	if node is Area2D:
		for child in node.get_children():
			if child is CollisionShape2D:
				_solids.append(child)
	for child in node.get_children():
		_collect_solids(child)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("action") and not event.is_echo() and not event is InputEventKey:
		_z_pressed_pending = true
		return
	if event.is_action_pressed("shift_left") or event.is_action_pressed("shift_right"):
		shift_color(event.is_action_pressed("shift_right"))
		return
	if event is InputEventJoypadButton and event.pressed and Input.is_action_pressed("special"):
		var dpad_direction := _joy_button_to_direction(event.button_index)
		if dpad_direction != Vector2i.ZERO:
			gear_pressed.emit(dpad_direction)
		return
	var key := event as InputEventKey
	if key == null or key.echo:
		return
	var code: int = key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	if not key.pressed:
		return
	match code:
		KEY_Z:
			_z_pressed_pending = true
		KEY_SHIFT:
			if key.location == KEY_LOCATION_RIGHT:
				shift_color(true)
			elif key.location == KEY_LOCATION_LEFT:
				shift_color(false)
		KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN:
			if Input.is_action_pressed("special"):
				gear_pressed.emit(_key_to_direction(code))


func shift_color(forward: bool) -> void:
	last_shift_forward = forward
	var old_mode := color_mode
	color_mode = MinigameColor.next(old_mode) if forward else MinigameColor.previous(old_mode)
	_update_color_display()
	color_changed.emit(old_mode, color_mode)


## Initial velocity of a Hop/Launch charged for `time` seconds (before the facing direction is applied).
func get_launch_velocity(time: float) -> Vector2:
	var ratio := 0.0
	if time >= TAP_CHARGE_TIME:
		ratio = clampf((time - TAP_CHARGE_TIME) / (FULL_CHARGE_TIME - TAP_CHARGE_TIME), 0.0, 1.0)
	var height := lerpf(hop_height, launch_height, ratio)
	return Vector2(lerpf(hop_speed_x, launch_speed_x, ratio), -sqrt(2.0 * gravity * height))


func _physics_process(delta: float) -> void:
	var was_grounded := grounded
	var direction := _read_direction()
	var gear_mode := Input.is_action_pressed("special")
	_launched_this_frame = false

	if gear_mode and direction != Vector2.ZERO:
		gear_held.emit(direction, delta)
	if was_grounded:
		_carry_with_platform()

	_update_charge(delta, direction)

	if grounded:
		velocity.y = 0.0
		if charging or gear_mode:
			velocity.x = 0.0
		else:
			velocity.x = direction.x * walk_speed
			if direction.x != 0.0:
				_set_facing(int(signf(direction.x)))

	velocity.y = minf(velocity.y + gravity * delta, max_fall_speed)
	grounded = false
	_frame_floor = null
	_steep_sides = 0
	_integrate(delta)

	# Wedged between two steep slopes (a V) there is nowhere to slide, so treat it as standing and let the player Hop out.
	if _steep_sides == 3 and not grounded:
		grounded = true
		_frame_floor = _steep_shape
		velocity = Vector2.ZERO

	if not grounded and was_grounded and not _launched_this_frame and velocity.y >= 0.0:
		_snap_to_floor()

	if grounded and not was_grounded:
		velocity.x = 0.0

	_finish_frame()
	_update_animation(gear_mode)


func _update_charge(delta: float, direction: Vector2) -> void:
	if _z_pressed_pending:
		_z_pressed_pending = false
		if grounded and not charging:
			charging = true
			charge_time = 0.0
	if not charging:
		return
	if not grounded:
		_cancel_charge()
		return
	if not Input.is_action_pressed("action"):
		_launch()
		return
	charge_time = minf(charge_time + delta, FULL_CHARGE_TIME)
	if charge_time >= FULL_CHARGE_TIME:
		_launch()
		return
	if direction.x != 0.0 and not Input.is_action_pressed("special"):
		_set_facing(int(signf(direction.x)))
	_update_trajectory_marker()


func _launch() -> void:
	var launch := get_launch_velocity(charge_time)
	velocity = Vector2(launch.x * facing, launch.y)
	_launch_animation = &"Launch" if charge_time >= LAUNCH_ANIMATION_CHARGE_TIME else &"Hop"
	_cancel_charge()
	grounded = false
	_launched_this_frame = true


func _cancel_charge() -> void:
	charging = false
	charge_time = 0.0
	_trajectory_marker.visible = false


func _update_trajectory_marker() -> void:
	var launch := get_launch_velocity(charge_time)
	var angle := atan2(-launch.y, launch.x)
	_trajectory_marker.visible = true
	_trajectory_marker.rotation = -angle * facing


func _integrate(delta: float) -> void:
	var steps := clampi(ceili(velocity.length() * delta / MAX_STEP), 1, 16)
	var step_time := delta / steps
	for i in steps:
		global_position += velocity * step_time
		for contact in _resolve():
			_apply_contact(contact)


func _shift(motion: Vector2) -> bool:
	var squeezed := false
	var steps := clampi(ceili(motion.length() / MAX_STEP), 1, 16)
	for i in steps:
		global_position += motion / steps
		_resolve()
		squeezed = squeezed or _unresolved
	return squeezed


func _apply_contact(contact: Dictionary) -> void:
	var normal: Vector2 = contact["normal"]
	var slide_direction: float = contact["slide_direction"]
	var into := velocity.dot(normal)
	if slide_direction != 0.0:
		_steep_sides |= 2 if slide_direction > 0.0 else 1
		_steep_shape = contact["shape"]
		velocity.x = slide_direction * TIP_SLIDE_SPEED
		velocity.y = maxf(velocity.y, 0.0)
	elif normal.y <= -FLOOR_MIN_NORMAL_Y:
		grounded = true
		if _frame_floor == null:
			_frame_floor = contact["shape"]
		if velocity.y > 0.0:
			velocity.y = 0.0
	elif normal.y < -STEEP_SLOPE_MIN_NORMAL_Y:
		# Too steep to stand on: slide off the side.
		_steep_sides |= 1 if normal.x < 0.0 else 2
		_steep_shape = contact["shape"]
		if into < 0.0:
			velocity = velocity.slide(normal)
			velocity.y = maxf(velocity.y, 0.0)
	elif into < 0.0:
		# Walls and undersides block the jump's horizontal movement, so the Wisp drops.
		velocity.x = 0.0
		if normal.y > STEEP_SLOPE_MIN_NORMAL_Y:
			velocity.y = maxf(velocity.y, 0.0)


func _snap_to_floor() -> void:
	var start := global_position
	global_position.y += FLOOR_SNAP_DISTANCE
	var found := false
	for contact in _resolve():
		var normal: Vector2 = contact["normal"]
		if normal.y <= -FLOOR_MIN_NORMAL_Y:
			found = true
			if _frame_floor == null:
				_frame_floor = contact["shape"]
	if found:
		grounded = true
		velocity.y = 0.0
	else:
		global_position = start


func _finish_frame() -> void:
	if grounded:
		floor_shape = _frame_floor
		_launch_animation = &""
		_platform = _find_platform(floor_shape)
		if floor_shape != _last_landed_shape:
			_last_landed_shape = floor_shape
			landed.emit(floor_shape)
	else:
		floor_shape = null
		_platform = null
		_last_landed_shape = null


func _carry_with_platform() -> void:
	if _platform == null or not is_instance_valid(_platform):
		return
	var motion: Vector2 = _platform.get_platform_motion()
	if motion == Vector2.ZERO:
		return
	var start := global_position
	# Riding the platform into a ceiling or wall would crush the Wisp, so the platform stops instead.
	if _shift(motion):
		global_position = start
		_platform.revert_platform_motion()


func _find_platform(shape: CollisionShape2D) -> Node:
	var node: Node = shape
	while node != null and node != solids_root:
		if node.has_method("get_platform_motion"):
			return node
		node = node.get_parent()
	return null


# Pushes the Wisp out of any overlapping solid. Returns [{normal, shape, slide_direction}] for every push applied.
# `_unresolved` is set when the Wisp is still overlapping after the final pass (e.g. squeezed between two solids).
func _resolve() -> Array:
	var contacts := []
	_unresolved = false
	for pass_index in 4:
		var moved := false
		for solid in _solids:
			if not is_instance_valid(solid) or solid.disabled or not solid.is_inside_tree():
				continue
			var push := _overlap(solid, global_position + _body_offset)
			if push.z <= 0.0:
				continue
			var normal := Vector2(push.x, push.y)
			global_position += normal * push.z
			contacts.append({"normal": normal, "shape": solid, "slide_direction": push.w})
			moved = true
		_unresolved = moved
		if not moved:
			break
	return contacts


# Separating-axis test of the Wisp's box against a solid. Returns Vector4(normal.x, normal.y, depth, slide_direction),
# or Vector4.ZERO when the shapes don't overlap. The normal points from the solid toward the Wisp.
# slide_direction (-1/1) is only set when the Wisp rests on the tip of a line too steep to stand on.
func _overlap(solid: CollisionShape2D, center: Vector2) -> Vector4:
	var shape := solid.shape
	if shape == null:
		return Vector4.ZERO
	var xform := solid.global_transform
	var box_min := center - _half_extents
	var box_max := center + _half_extents
	var lower: Vector2
	var upper: Vector2
	var segment_normal := Vector2.ZERO
	var segment_depth := 0.0
	var steep_tip_slide := 0.0

	var segment := shape as SegmentShape2D
	if segment != null:
		var a := xform * segment.a
		var b := xform * segment.b
		var direction := b - a
		if direction.length_squared() < 0.000001:
			return Vector4.ZERO
		lower = Vector2(minf(a.x, b.x), minf(a.y, b.y))
		upper = Vector2(maxf(a.x, b.x), maxf(a.y, b.y))
		var axis := direction.normalized().orthogonal()
		var radius := _half_extents.x * absf(axis.x) + _half_extents.y * absf(axis.y)
		var offset := (center - a).dot(axis)
		segment_depth = radius - absf(offset)
		if segment_depth <= OVERLAP_EPSILON:
			return Vector4.ZERO
		segment_normal = axis if offset >= 0.0 else -axis
		if absf(axis.y) > STEEP_SLOPE_MIN_NORMAL_Y and absf(axis.y) < FLOOR_MIN_NORMAL_Y:
			# Resting a flat box on the tip of a steep line would balance forever, so remember which way to slide off.
			var tip := a if a.y < b.y else b
			var base := b if a.y < b.y else a
			steep_tip_slide = signf(center.x - tip.x)
			if steep_tip_slide == 0.0:
				steep_tip_slide = signf(tip.x - base.x)
	else:
		var bounds := xform * shape.get_rect()
		lower = bounds.position
		upper = bounds.end

	var push_up := box_max.y - lower.y
	var push_down := upper.y - box_min.y
	var push_left := box_max.x - lower.x
	var push_right := upper.x - box_min.x
	if minf(minf(push_up, push_down), minf(push_left, push_right)) <= OVERLAP_EPSILON:
		return Vector4.ZERO

	var best_depth := push_up
	var best_normal := Vector2.UP
	var slide_direction := steep_tip_slide
	if push_down < best_depth:
		best_depth = push_down
		best_normal = Vector2.DOWN
		slide_direction = 0.0
	if push_left < best_depth:
		best_depth = push_left
		best_normal = Vector2.LEFT
		slide_direction = 0.0
	if push_right < best_depth:
		best_depth = push_right
		best_normal = Vector2.RIGHT
		slide_direction = 0.0
	if segment != null and segment_depth < best_depth:
		best_depth = segment_depth
		best_normal = segment_normal
		slide_direction = 0.0
	return Vector4(best_normal.x, best_normal.y, best_depth, slide_direction)


func _read_direction() -> Vector2:
	return Vector2(
		float(Input.is_action_pressed("ui_right")) - float(Input.is_action_pressed("ui_left")),
		float(Input.is_action_pressed("ui_down")) - float(Input.is_action_pressed("ui_up")))


func _joy_button_to_direction(button: int) -> Vector2i:
	match button:
		JOY_BUTTON_DPAD_LEFT:
			return Vector2i.LEFT
		JOY_BUTTON_DPAD_RIGHT:
			return Vector2i.RIGHT
		JOY_BUTTON_DPAD_UP:
			return Vector2i.UP
		JOY_BUTTON_DPAD_DOWN:
			return Vector2i.DOWN
	return Vector2i.ZERO


func _key_to_direction(code: int) -> Vector2i:
	match code:
		KEY_LEFT:
			return Vector2i.LEFT
		KEY_RIGHT:
			return Vector2i.RIGHT
		KEY_UP:
			return Vector2i.UP
	return Vector2i.DOWN


func _set_facing(new_facing: int) -> void:
	facing = new_facing
	flip_h = facing < 0
	_place_control(_color_display, _display_edges)
	_place_control(_trajectory_marker, _marker_edges)
	_trajectory_marker.flip_h = facing < 0


# Mirrors a child Control across the Wisp's center; `edges` holds its right-facing (left, right) offsets.
func _place_control(control: Control, edges: Vector2) -> void:
	control.position.x = edges.x if facing > 0 else -edges.y


func _update_color_display() -> void:
	_color_display.color = MinigameColor.display_color(color_mode)


func _update_animation(gear_mode: bool) -> void:
	var wanted := &"RESET"
	if charging:
		if charge_time >= TAP_CHARGE_TIME:
			wanted = &"Charge"
	elif grounded:
		if absf(velocity.x) > 0.1 and not gear_mode:
			wanted = &"Walk"
	elif not _launch_animation.is_empty():
		wanted = _launch_animation
	if wanted != _animation_name:
		_animation_name = wanted
		_animation_player.play(wanted)
