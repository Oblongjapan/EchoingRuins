class_name BoundedFollowCamera
extends Camera2D
## Smoothly follows `target` while keeping everything the camera shows inside `boundary_polygon`.
##
## `boundary_polygon` is either a single Polygon2D / CollisionPolygon2D, or a container Node2D whose
## Polygon2D / CollisionPolygon2D descendants are all used. Polygons describe the area the player may
## see. Descendants whose name starts with "Hole" are excluded areas inside the bounds (e.g. a solid
## pillar). The camera is clamped so the whole view rectangle stays inside, not just its center.
## Bounds must be at least as large as the view (viewport size / zoom) everywhere.

const HOLE_PREFIX := "Hole"
# A clamped view center that moves farther than JUMP_MIN_DISTANCE (but not past JUMP_MAX_DISTANCE, which is a
# teleport) in one physics frame is a jump; it glides at JUMP_GLIDE_SPEED pixels per second instead.
const JUMP_MIN_DISTANCE := 24.0
const JUMP_MAX_DISTANCE := 300.0
const JUMP_GLIDE_SPEED := 480.0

@export var target: Node2D
@export var boundary_polygon: Node2D
@export var follow_speed: float = 10.0

# Area the view center may occupy, in boundary_polygon's local space.
var _regions: Array[PackedVector2Array] = []
var _holes: Array[PackedVector2Array] = []
var _built_for_half_view := Vector2.ZERO
var _built_for_boundary: Node2D
var _eased_center := Vector2.ZERO
var _has_eased_center := false


func _ready() -> void:
	# Makes global_position independent of the parent's transform.
	top_level = true
	if is_instance_valid(boundary_polygon):
		boundary_polygon.hide()


func _physics_process(delta: float) -> void:
	_follow(delta, false)


## Jumps straight to the target instead of gliding. Call after teleporting the target.
func snap_to_target() -> void:
	_follow(0.0, true)


## Glides the view center to `view_center` (kept inside the bounds) and returns once it arrives. The pan
## keeps running while the tree is paused, and following resumes from wherever it ends.
func pan_to(view_center: Vector2, duration: float) -> void:
	_ensure_regions()
	var desired_global: Vector2 = _clamp_to_bounds(view_center) - offset
	# Physics interpolation only advances on physics ticks, which would hide the pan while the game is paused.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var tween := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(self, "global_position", desired_global, duration)
	await tween.finished
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	reset_physics_interpolation()
	_has_eased_center = false


## Rebuilds the cached camera area. Call after editing the boundary polygons at runtime.
func refresh_bounds() -> void:
	_built_for_boundary = null
	_has_eased_center = false


func _follow(delta: float, snap: bool) -> void:
	if not is_instance_valid(target):
		return
	_ensure_regions()
	# The view is centered on global_position + offset, so that is the point that gets clamped.
	var view_center: Vector2 = _ease_jumps(_clamp_to_bounds(target.global_position + offset), delta, snap)
	var desired_global: Vector2 = view_center - offset
	if snap:
		global_position = desired_global
		reset_smoothing()
		return
	# Exponential weight keeps the follow speed independent of the physics rate.
	var weight: float = 1.0 - exp(-follow_speed * delta)
	global_position = global_position.lerp(desired_global, weight)


# Clamping to the bounds flips between two far apart spots when the target is about equally far from both, like
# in the corner of a hole. The view center then glides across at a fixed speed instead of popping across.
func _ease_jumps(view_center: Vector2, delta: float, reset: bool) -> Vector2:
	if reset or not _has_eased_center:
		_eased_center = view_center
		_has_eased_center = true
		return view_center
	var gap: float = _eased_center.distance_to(view_center)
	if gap > JUMP_MIN_DISTANCE and gap <= JUMP_MAX_DISTANCE:
		_eased_center = _eased_center.move_toward(view_center, JUMP_GLIDE_SPEED * delta)
	else:
		_eased_center = view_center
	return _eased_center


func _clamp_to_bounds(global_point: Vector2) -> Vector2:
	if _regions.is_empty():
		return global_point
	# Region points live in the boundary's local space, so move the point into that space first.
	var local_point: Vector2 = boundary_polygon.to_local(global_point)
	if _is_valid_center(local_point):
		return global_point

	var closest: Vector2 = local_point
	var closest_dist_sq: float = INF
	var outlines: Array[PackedVector2Array] = _regions.duplicate()
	outlines.append_array(_holes)
	for polygon: PackedVector2Array in outlines:
		for i: int in polygon.size():
			var candidate: Vector2 = Geometry2D.get_closest_point_to_segment(
				local_point, polygon[i], polygon[(i + 1) % polygon.size()]
			)
			var dist_sq: float = local_point.distance_squared_to(candidate)
			if dist_sq < closest_dist_sq:
				closest_dist_sq = dist_sq
				closest = candidate
	# Back to world space, which is what global_position uses.
	return boundary_polygon.to_global(closest)


func _is_valid_center(local_point: Vector2) -> bool:
	for hole: PackedVector2Array in _holes:
		if Geometry2D.is_point_in_polygon(local_point, hole):
			return false
	for region: PackedVector2Array in _regions:
		if Geometry2D.is_point_in_polygon(local_point, region):
			return true
	return false


func _ensure_regions() -> void:
	var half_view: Vector2 = get_viewport_rect().size / zoom * 0.5
	if boundary_polygon == _built_for_boundary and half_view.is_equal_approx(_built_for_half_view):
		return
	_built_for_boundary = boundary_polygon
	_built_for_half_view = half_view
	_rebuild_regions(half_view)


func _rebuild_regions(half_view: Vector2) -> void:
	_regions.clear()
	_holes.clear()
	if not is_instance_valid(boundary_polygon) or half_view.x <= 0.0 or half_view.y <= 0.0:
		return

	# Squash Y so the rectangular view becomes a square; polygons can then be inset by one uniform
	# distance. Exact for axis-aligned edges, which is what tile-based rooms have.
	var squash := Transform2D(Vector2.RIGHT, Vector2(0.0, half_view.x / half_view.y), Vector2.ZERO)
	var pieces: Array[PackedVector2Array] = []
	var holes: Array[PackedVector2Array] = []
	for node: Node2D in _get_polygon_nodes():
		var points: PackedVector2Array = squash * node.global_transform * _get_points(node)
		if points.size() < 3:
			continue
		if String(node.name).begins_with(HOLE_PREFIX):
			# A hole grows by the view's half size, so the view never overlaps it.
			holes.append_array(Geometry2D.offset_polygon(points, half_view.x, Geometry2D.JOIN_MITER))
			continue
		var inset: Array[PackedVector2Array] = Geometry2D.offset_polygon(points, -half_view.x, Geometry2D.JOIN_MITER)
		if inset.is_empty():
			# Smaller than the view, so it can't be inset; keep it as-is so the camera still works there.
			pieces.append(points)
		else:
			pieces.append_array(inset)

	var kept_holes: Array[PackedVector2Array] = []
	for hole: PackedVector2Array in holes:
		var remaining: Array[PackedVector2Array] = []
		for piece: PackedVector2Array in pieces:
			for result: PackedVector2Array in Geometry2D.clip_polygons(piece, hole):
				# Clockwise results are holes fully enclosed by the piece.
				if Geometry2D.is_polygon_clockwise(result):
					kept_holes.append(result)
				else:
					remaining.append(result)
		pieces = remaining

	# From the squashed world space back into boundary_polygon's local space.
	var to_local: Transform2D = boundary_polygon.global_transform.affine_inverse() * squash.affine_inverse()
	for piece: PackedVector2Array in pieces:
		_regions.append(to_local * piece)
	for hole: PackedVector2Array in kept_holes:
		_holes.append(to_local * hole)


func _get_polygon_nodes() -> Array[Node2D]:
	var nodes: Array[Node2D] = []
	if _is_polygon_node(boundary_polygon):
		nodes.append(boundary_polygon)
	for child: Node in boundary_polygon.find_children("*", "Node2D", true, false):
		if _is_polygon_node(child):
			nodes.append(child as Node2D)
	return nodes


func _is_polygon_node(node: Node) -> bool:
	return node is Polygon2D or node is CollisionPolygon2D


func _get_points(node: Node2D) -> PackedVector2Array:
	var points: Variant = node.get("polygon")
	return points if points is PackedVector2Array else PackedVector2Array()
