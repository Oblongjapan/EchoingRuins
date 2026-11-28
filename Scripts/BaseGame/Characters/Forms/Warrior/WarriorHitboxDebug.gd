extends Node2D

@export var hitbox_area_paths: Array[NodePath] = []

const CIRCLE_SEGMENTS := 32
const FILL_COLOR := Color(1.0, 0.12, 0.05, 0.28)
const OUTLINE_COLOR := Color(1.0, 0.2, 0.05, 0.95)

var _hitbox_areas: Array[Area2D] = []
var _was_active := false

func _ready() -> void:
	for path in hitbox_area_paths:
		var area := get_node_or_null(path) as Area2D
		if area == null:
			push_error("WarriorHitboxDebug could not find Area2D at '%s'." % path)
			continue
		_hitbox_areas.append(area)

func _process(_delta: float) -> void:
	var is_active := false
	for area in _hitbox_areas:
		if is_instance_valid(area) and area.monitoring:
			is_active = true
			break
	if is_active or _was_active:
		queue_redraw()
	_was_active = is_active

func _draw() -> void:
	for area in _hitbox_areas:
		if not is_instance_valid(area) or not area.monitoring:
			continue
		for child in area.get_children():
			if child is CollisionShape2D:
				_draw_shape(child as CollisionShape2D)

func _draw_shape(collision_shape: CollisionShape2D) -> void:
	var shape := collision_shape.shape
	if shape == null or collision_shape.disabled:
		return

	var points := _get_outline_points(shape)
	if points.size() < 3:
		return

	draw_set_transform_matrix(global_transform.affine_inverse() * collision_shape.global_transform)
	draw_colored_polygon(points, FILL_COLOR)
	points.append(points[0])
	draw_polyline(points, OUTLINE_COLOR, 1.5, true)
	draw_set_transform_matrix(Transform2D.IDENTITY)

func _get_outline_points(shape: Shape2D) -> PackedVector2Array:
	var points := PackedVector2Array()
	if shape is RectangleShape2D:
		var half_size := (shape as RectangleShape2D).size * 0.5
		points.append_array(PackedVector2Array([
			Vector2(-half_size.x, -half_size.y),
			Vector2(half_size.x, -half_size.y),
			Vector2(half_size.x, half_size.y),
			Vector2(-half_size.x, half_size.y),
		]))
	elif shape is CircleShape2D:
		var radius := (shape as CircleShape2D).radius
		for index in range(CIRCLE_SEGMENTS):
			var angle := TAU * float(index) / CIRCLE_SEGMENTS
			points.append(Vector2(cos(angle), sin(angle)) * radius)
	else:
		var bounds := shape.get_rect()
		points.append_array(PackedVector2Array([
			bounds.position,
			Vector2(bounds.end.x, bounds.position.y),
			bounds.end,
			Vector2(bounds.position.x, bounds.end.y),
		]))
	return points
