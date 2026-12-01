extends Node2D
class_name ShiftStrands
## The visual of a Shapeshift. The Character being left dematerializes pixel by pixel from its feet up, its pixels
## gathering on strands that twist around where it stood and lose their color as they climb. The new Character then
## materializes from the top as the strands come down. It is only drawn: the new Character is already playable
## (and the old one already gone), so nothing here blocks input or movement.
## While more Shapeshifts are still coming (is_shift_ongoing) the strands stay and the new form waits.

const STRANDS_SHADER: Shader = preload("res://Assets/Player/Shift Strands.gdshader")
const DISSOLVE_SECONDS := 0.1
const FORM_SECONDS := 0.1
## The new form fades in over this share of FORM_SECONDS, so it does not pop in on top of the strands.
const FORM_FADE_IN := 0.25
## The strands are this much taller than the Character, as far as the sprites have room for it.
const STRAND_HEIGHT_FACTOR := 1.3

## Returns true while Shapeshifts are still being performed one after another.
var is_shift_ongoing: Callable

var _target: Node2D
var _target_body := Rect2()
var _form := 0.0
var _form_started := false
var _target_parts: Dictionary = {}
var _ghosts: Array[Dictionary] = []
# Dissolving copies that stay where they are instead of following the active Character.
var _standing: Array[Dictionary] = []
var _strand_height := 24.0


func _ready() -> void:
	top_level = true
	global_position = Vector2.ZERO
	set_process(false)


## Copies how `player` looks right now so it can dissolve after it is gone. Call before the player is replaced and
## give the result to begin_shift(). Empty when there is nothing to dissolve. Besides Characters, anything with an
## `animated_sprite`, a `collision_shape` and a `_get_visible_body_rect()` works (see CutsceneBody).
func capture(player: Node2D) -> Dictionary:
	# Dissolving parts ride along on the active Character, so they have to leave it before it is replaced.
	for entry in _ghosts:
		var held: Node2D = entry["root"]
		entry["origin"] = held.global_position
		held.get_parent().remove_child(held)
	var progress := 0.0
	if player == _target:
		if not _form_started:
			return {}
		progress = 1.0 - _form
	return _make_ghost(player, progress)


## Dissolves `player` where it stands, for a Character that disappears without a Shapeshift (a Shift Cancelled form
## whose action is done). Call before it is freed.
func dissolve_in_place(player: PlayerCharacter) -> void:
	var ghost := _make_ghost(player, 0.0)
	if ghost.is_empty() or player.get_parent() == null:
		if not ghost.is_empty():
			(ghost["root"] as Node).free()
		return
	var root: Node2D = ghost["root"]
	player.get_parent().add_child(root)
	root.global_position = ghost["origin"]
	root.reset_physics_interpolation()
	_standing.append(ghost)
	_update_ghost(ghost)
	set_process(true)


func _make_ghost(player: Node2D, progress: float) -> Dictionary:
	var origin := player.global_position
	var root := Node2D.new()
	root.z_index = _get_animated_sprite(player).z_index + 1
	var parts: Array[Sprite2D] = []
	for source in _get_sprites(player):
		if not source.is_visible_in_tree():
			continue
		var part := _copy_sprite(source, origin)
		if part != null:
			root.add_child(part)
			parts.append(part)
	if parts.is_empty():
		root.free()
		return {}
	var body := _get_body(player)
	return {
		"root": root,
		"origin": origin,
		"parts": parts,
		"anchor": Vector2(body.get_center().x, body.end.y),
		"half_width": body.size.x * 0.5,
		"body_height": body.size.y,
		"strand_height": _get_strand_height(player, body),
		"progress": progress,
		"alpha": 1.0,
	}


## Starts the animation for a Shapeshift into `player`. `ghost` is what capture() returned for the Character that was
## left, unless that Character stays behind (Shift Cancelled), which needs no dissolving.
func begin_shift(ghost: Dictionary, player: Node2D, old_stays: bool) -> void:
	_release_target()
	_target = player
	_target_body = _get_body(player)
	_strand_height = _get_strand_height(player, _target_body)
	_form = 0.0
	_form_started = false
	if not ghost.is_empty():
		if old_stays:
			(ghost["root"] as Node).free()
		else:
			_strand_height = minf(_strand_height, ghost["strand_height"])
			_ghosts.append(ghost)
	# Every ghost rides along on the new Character from now on, since the old one is gone. As its child it is moved
	# and interpolated exactly like the Character, so it never shows up anywhere else.
	for entry in _ghosts:
		var root: Node2D = entry["root"]
		player.add_child(root)
		root.position = (entry["origin"] as Vector2) - player.global_position
		root.reset_physics_interpolation()
		_update_ghost(entry)
	set_process(true)
	_update_target()


func _process(delta: float) -> void:
	_update_standing(delta)
	if _target == null:
		set_process(not _standing.is_empty())
		return
	if not is_instance_valid(_target) or not _target.is_inside_tree():
		_clear()
		set_process(not _standing.is_empty())
		return
	var dissolving := false
	for entry in _ghosts:
		if entry["progress"] < 1.0:
			entry["progress"] = minf(1.0, entry["progress"] + delta / DISSOLVE_SECONDS)
			dissolving = true
	var ongoing: bool = is_shift_ongoing.is_valid() and is_shift_ongoing.call()
	if not ongoing and not dissolving:
		_form_started = true
	if _form_started:
		_form = minf(1.0, _form + delta / FORM_SECONDS)

	for i in range(_ghosts.size() - 1, -1, -1):
		var entry := _ghosts[i]
		if _form_started:
			entry["alpha"] = maxf(0.0, entry["alpha"] - delta / FORM_SECONDS * 1.5)
		if entry["alpha"] <= 0.0:
			(entry["root"] as Node).queue_free()
			_ghosts.remove_at(i)
			continue
		_update_ghost(entry)
	_update_target()
	if _form >= 1.0 and _ghosts.is_empty():
		_release_target()
		_target = null
		set_process(not _standing.is_empty())


func _update_standing(delta: float) -> void:
	for i in range(_standing.size() - 1, -1, -1):
		var entry := _standing[i]
		if not is_instance_valid(entry["root"]):
			_standing.remove_at(i)
			continue
		entry["progress"] = minf(1.0, entry["progress"] + delta / DISSOLVE_SECONDS)
		if entry["progress"] >= 1.0:
			entry["alpha"] = maxf(0.0, entry["alpha"] - delta / FORM_SECONDS * 1.5)
		if entry["alpha"] <= 0.0:
			(entry["root"] as Node).queue_free()
			_standing.remove_at(i)
			continue
		_update_ghost(entry)


func _update_ghost(entry: Dictionary) -> void:
	for part: Sprite2D in entry["parts"]:
		var anchor := part.transform.affine_inverse() * (entry["anchor"] as Vector2)
		_apply(part, entry["progress"], entry["alpha"], anchor, entry["half_width"], entry["body_height"], entry["strand_height"], 1.0)


func _update_target() -> void:
	var feet := _target.global_transform * Vector2(_target_body.get_center().x, _target_body.end.y)
	var alpha := smoothstep(0.0, FORM_FADE_IN, _form) if _form_started else 0.0
	for sprite in _get_sprites(_target):
		if not sprite.is_visible_in_tree():
			continue
		if not _target_parts.has(sprite):
			if sprite.material != null:
				continue
			var material := ShaderMaterial.new()
			material.shader = STRANDS_SHADER
			sprite.material = material
			_target_parts[sprite] = material
		var anchor := (sprite as Node2D).global_transform.affine_inverse() * feet
		_apply(sprite, 1.0 - _form, alpha, anchor, _target_body.size.x * 0.5, _target_body.size.y, _strand_height, -1.0)


# `anchor` is the middle of the feet in the sprite's own coordinates, so the shader finds it wherever the sprite is drawn.
# `spin_direction` is 1 for strands that climb (a Character leaving) and -1 for strands that come down (one arriving).
func _apply(sprite: CanvasItem, progress: float, alpha: float, anchor: Vector2, half_width: float, body_height: float, strand_height: float, spin_direction: float) -> void:
	var material := sprite.material as ShaderMaterial
	var rect := _get_local_rect(sprite)
	material.set_shader_parameter("progress", progress)
	material.set_shader_parameter("alpha", alpha)
	material.set_shader_parameter("anchor", anchor)
	material.set_shader_parameter("half_width", maxf(half_width, 1.0))
	material.set_shader_parameter("body_height", maxf(body_height, 1.0))
	material.set_shader_parameter("strand_height", strand_height)
	material.set_shader_parameter("spin_direction", spin_direction)
	material.set_shader_parameter("rect", Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y))
	material.set_shader_parameter("flip", -1.0 if sprite.get("flip_h") else 1.0)


func _release_target() -> void:
	for sprite in _target_parts:
		if is_instance_valid(sprite) and sprite.material == _target_parts[sprite]:
			sprite.material = null
	_target_parts.clear()


func _clear() -> void:
	_release_target()
	_target = null
	for entry in _ghosts:
		if is_instance_valid(entry["root"]):
			(entry["root"] as Node).queue_free()
	_ghosts.clear()
	set_process(false)


func _get_sprites(player: Node2D) -> Array[CanvasItem]:
	var sprites: Array[CanvasItem] = []
	for node in player.find_children("*", "", true, false):
		if node is AnimatedSprite2D or node is Sprite2D:
			sprites.append(node)
	return sprites


# A sprite of the left Character that keeps its look but belongs to the effect, so it outlives the Character.
func _copy_sprite(source: CanvasItem, origin: Vector2) -> Sprite2D:
	var part := Sprite2D.new()
	if source is AnimatedSprite2D:
		var animated := source as AnimatedSprite2D
		if animated.sprite_frames == null or not animated.sprite_frames.has_animation(animated.animation):
			return null
		part.texture = animated.sprite_frames.get_frame_texture(animated.animation, animated.frame)
		part.flip_h = animated.flip_h
		part.flip_v = animated.flip_v
		part.offset = animated.offset
		part.centered = animated.centered
	else:
		var plain := source as Sprite2D
		part.texture = plain.texture
		part.flip_h = plain.flip_h
		part.flip_v = plain.flip_v
		part.offset = plain.offset
		part.centered = plain.centered
		part.region_enabled = plain.region_enabled
		part.region_rect = plain.region_rect
		part.hframes = plain.hframes
		part.vframes = plain.vframes
		part.frame = plain.frame
	if part.texture == null:
		part.free()
		return null
	var transform := (source as Node2D).global_transform
	transform.origin -= origin
	part.transform = transform
	part.modulate = source.modulate * source.self_modulate
	part.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	part.material = ShaderMaterial.new()
	(part.material as ShaderMaterial).shader = STRANDS_SHADER
	return part


# The sprite's drawn quad in its own coordinates.
func _get_local_rect(sprite: CanvasItem) -> Rect2:
	var size := Vector2.ONE
	var offset := Vector2.ZERO
	var centered := true
	if sprite is AnimatedSprite2D:
		var animated := sprite as AnimatedSprite2D
		var frames := animated.sprite_frames
		if frames != null and frames.has_animation(animated.animation):
			var texture := frames.get_frame_texture(animated.animation, animated.frame)
			if texture != null:
				size = texture.get_size()
		offset = animated.offset
		centered = animated.centered
	elif sprite is Sprite2D:
		var plain := sprite as Sprite2D
		if plain.texture != null:
			size = plain.region_rect.size if plain.region_enabled else plain.texture.get_size()
		size /= Vector2(maxi(plain.hframes, 1), maxi(plain.vframes, 1))
		offset = plain.offset
		centered = plain.centered
	return Rect2(offset - (size * 0.5 if centered else Vector2.ZERO), size)


# The strands cannot rise above the top of the character's sprite, which is as far as the shader can draw.
func _get_strand_height(player: Node2D, body: Rect2) -> float:
	var animated_sprite := _get_animated_sprite(player)
	var sprite_top := animated_sprite.position.y + _get_local_rect(animated_sprite).position.y
	var headroom := body.end.y - sprite_top
	return clampf(body.size.y * STRAND_HEIGHT_FACTOR, maxf(body.size.y, 1.0), maxf(headroom, body.size.y))


# The character's visible body, but ending at the bottom of its collision shape, where its feet touch the ground.
func _get_body(player: Node2D) -> Rect2:
	var body: Rect2 = player.call(&"_get_visible_body_rect")
	var shape := player.get(&"collision_shape") as CollisionShape2D
	var bottom := shape.position.y + shape.shape.get_rect().end.y
	return Rect2(body.position, Vector2(body.size.x, maxf(bottom - body.position.y, 1.0)))


func _get_animated_sprite(player: Node2D) -> AnimatedSprite2D:
	return player.get(&"animated_sprite") as AnimatedSprite2D
