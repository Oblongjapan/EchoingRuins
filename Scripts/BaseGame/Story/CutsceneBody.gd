class_name CutsceneBody
extends Node2D
## Only the picture of a Character or an Enemy for cutscenes: its sprite and collision shape lifted out of the real
## scene, without the physics, abilities and input. It has what ShiftStrands needs to play a Shapeshift on it.
## Stand it on the ground with place_feet().

const IDLE_ANIMATIONS: Array[StringName] = [&"idle", &"Idle"]

var animated_sprite: AnimatedSprite2D
var collision_shape: CollisionShape2D


## Takes the `AnimatedSprite2D` and `CollisionShape2D` of a Character or Enemy scene.
static func from_scene(scene: PackedScene) -> CutsceneBody:
	var source := scene.instantiate()
	var sprite := source.get_node("AnimatedSprite2D") as AnimatedSprite2D
	var shape := source.get_node("CollisionShape2D") as CollisionShape2D
	source.remove_child(sprite)
	source.remove_child(shape)
	sprite.owner = null
	shape.owner = null
	source.free()
	var body := CutsceneBody.new()
	shape.visible = false
	body.add_child(sprite)
	body.add_child(shape)
	body.animated_sprite = sprite
	body.collision_shape = shape
	return body


## Where the feet are, relative to this node.
func get_feet_local() -> Vector2:
	return collision_shape.position + Vector2(0.0, collision_shape.shape.get_rect().end.y)


func get_feet() -> Vector2:
	return global_position + get_feet_local()


func place_feet(feet: Vector2) -> void:
	global_position = feet - get_feet_local()


func face(right: bool) -> void:
	animated_sprite.flip_h = not right


func play_idle() -> void:
	for animation in IDLE_ANIMATIONS:
		if animated_sprite.sprite_frames.has_animation(animation):
			animated_sprite.play(animation)
			return


# The part of the current sprite frame that is actually drawn, in this body's coordinates (the same measure the
# Characters give ShiftStrands).
func _get_visible_body_rect() -> Rect2:
	var frames := animated_sprite.sprite_frames
	if frames != null and frames.has_animation(animated_sprite.animation):
		var texture := frames.get_frame_texture(animated_sprite.animation, animated_sprite.frame)
		var image := texture.get_image() if texture != null else null
		if image != null:
			var used := Rect2(image.get_used_rect())
			if used.has_area():
				if animated_sprite.flip_h:
					used.position.x = image.get_width() - used.end.x
				var top_left := animated_sprite.position + animated_sprite.offset - Vector2(image.get_size()) * 0.5
				return Rect2(top_left + used.position, used.size)
	var shape_rect := collision_shape.shape.get_rect()
	return Rect2(collision_shape.position + shape_rect.position, shape_rect.size)
