extends Node2D
class_name RecordingEcho
## A glitchy, collision-free replay of a Time Shift recording that loops until the recording is used or replaced.
## It only copies what was on screen: where the character was and which animation frame it showed, plus the
## sprites of everything it was using (sword, held shield, thrown shields, projectiles). The real replay still
## comes from the Scout's Time Shift.

## One entry per physics frame: {position: Vector2, animation: StringName, frame: int, flip_h: bool,
## items: Array[Dictionary]} where items come from snapshot_visuals().
var trail: Array[Dictionary] = []
## Moved along with the level when mechanics shift the world (see CharacterManager.shift_recording_start()).
var world_offset := Vector2.ZERO

var _sprite: AnimatedSprite2D
var _glitch_material: Material
var _item_sprites: Dictionary = {}
var _index := 0


## Copies the sprites of everything the player is using right now: the sword and held shield, a shield being held
## overhead or thrown, and the projectiles it fired.
static func snapshot_visuals(player: PlayerCharacter) -> Array[Dictionary]:
	var sources: Array[Node] = []
	sources.append_array(player.find_children("*", "Sprite2D", true, false))
	for sprite: Node in player.find_children("*", "AnimatedSprite2D", true, false):
		if sprite != player.animated_sprite:
			sources.append(sprite)
	for toss in player.get_tree().get_nodes_in_group("shield_toss"):
		if toss.thrower == player and toss.get_parent() != player:
			sources.append_array(toss.find_children("*", "Sprite2D", true, false))
	for projectile in player.get_tree().get_nodes_in_group("projectile"):
		if projectile.has_method("get_source") and projectile.get_source() == player:
			sources.append_array(projectile.find_children("*", "AnimatedSprite2D", true, false))

	var items: Array[Dictionary] = []
	for source: Node2D in sources:
		if not source.is_visible_in_tree() or source.is_queued_for_deletion():
			continue
		var item := _snapshot_sprite(source)
		if not item.is_empty():
			items.append(item)
	return items


static func _snapshot_sprite(source: Node2D) -> Dictionary:
	var item := {"id": source.get_instance_id(), "transform": source.global_transform}
	if source is AnimatedSprite2D:
		var animated := source as AnimatedSprite2D
		if animated.sprite_frames == null:
			return {}
		item["texture"] = animated.sprite_frames.get_frame_texture(animated.animation, animated.frame)
		item["flip_h"] = animated.flip_h
		item["flip_v"] = animated.flip_v
		item["offset"] = animated.offset
		item["centered"] = animated.centered
	else:
		var plain := source as Sprite2D
		item["texture"] = plain.texture
		item["flip_h"] = plain.flip_h
		item["flip_v"] = plain.flip_v
		item["offset"] = plain.offset
		item["centered"] = plain.centered
		item["region_enabled"] = plain.region_enabled
		item["region_rect"] = plain.region_rect
		item["hframes"] = plain.hframes
		item["vframes"] = plain.vframes
		item["frame"] = plain.frame
	return {} if item["texture"] == null else item


## `sprite` is a copy of the character's sprite as it was when recording began; `sprite_offset` is where it sat
## relative to the character's origin.
func setup(sprite: AnimatedSprite2D, sprite_offset: Vector2, recorded_trail: Array[Dictionary], glitch_material: Material) -> void:
	_sprite = sprite
	_glitch_material = glitch_material
	trail = recorded_trail
	z_index = 1
	_sprite.modulate = Color.WHITE
	_sprite.position = sprite_offset
	_sprite.material = glitch_material.duplicate()
	add_child(_sprite)
	_sprite.stop()
	_show_frame()


func _physics_process(_delta: float) -> void:
	_index = (_index + 1) % trail.size()
	_show_frame()


## Fades the character in or out (1 is fully visible). Cutscenes use it to make an echo appear.
func set_fade(alpha: float) -> void:
	(_sprite.material as ShaderMaterial).set_shader_parameter("fade", alpha)


## A single pose that stays put: where the character stands (its origin) and which way it faces. Used by cutscenes,
## which build the echo with a one entry trail (see still_trail()) and then reposition it with this.
func show_still(at: Vector2, flip_h: bool) -> void:
	trail[0]["position"] = at
	trail[0]["flip_h"] = flip_h
	_index = 0
	_show_frame()


## The trail of an echo that only stands in one place.
static func still_trail(at: Vector2, animation: StringName, flip_h: bool) -> Array[Dictionary]:
	var sample: Dictionary = {"position": at, "animation": animation, "frame": 0, "flip_h": flip_h, "items": []}
	var result: Array[Dictionary] = [sample]
	return result


func _show_frame() -> void:
	if trail.is_empty():
		return
	var sample := trail[_index]
	global_position = (sample["position"] as Vector2) + world_offset
	_sprite.animation = sample["animation"]
	_sprite.frame = sample["frame"]
	_sprite.flip_h = sample["flip_h"]

	var texture := _sprite.sprite_frames.get_frame_texture(_sprite.animation, _sprite.frame)
	if texture == null:
		return
	# All parts are cut along the same horizontal planes, spread over the character's body.
	var body := _body_rect(texture)
	_apply_glitch(_sprite, _texture_region(texture), body, _sprite.flip_h)
	_show_items(sample.get("items", []), body)


func _body_rect(texture: Texture2D) -> Rect2:
	var size := texture.get_size()
	var local := Rect2(_sprite.offset - (size / 2.0 if _sprite.centered else Vector2.ZERO), size)
	return _sprite.global_transform * local


func _show_items(items: Array, body: Rect2) -> void:
	var shown: Dictionary = {}
	for item: Dictionary in items:
		var id: int = item["id"]
		var part := _item_sprite(id)
		part.texture = item["texture"]
		part.offset = item["offset"]
		part.centered = item["centered"]
		part.flip_h = item["flip_h"]
		part.flip_v = item["flip_v"]
		part.region_enabled = item.get("region_enabled", false)
		part.region_rect = item.get("region_rect", Rect2())
		part.hframes = item.get("hframes", 1)
		part.vframes = item.get("vframes", 1)
		part.frame = item.get("frame", 0)
		part.global_transform = Transform2D(0.0, world_offset) * (item["transform"] as Transform2D)
		part.visible = true
		_apply_glitch(part, _part_region(part), body, part.flip_h)
		shown[id] = true
	for id: int in _item_sprites:
		if not shown.has(id):
			(_item_sprites[id] as Sprite2D).visible = false


func _item_sprite(id: int) -> Sprite2D:
	if not _item_sprites.has(id):
		var part := Sprite2D.new()
		part.top_level = true
		part.z_as_relative = false
		part.z_index = 1
		part.material = _glitch_material.duplicate()
		add_child(part)
		_item_sprites[id] = part
	return _item_sprites[id]


# The shader cuts a sprite into slices and must not slide pixels in from neighboring frames of the sheet.
func _texture_region(texture: Texture2D) -> Rect2:
	if texture is AtlasTexture:
		return (texture as AtlasTexture).region
	return Rect2(Vector2.ZERO, texture.get_size())


func _part_region(part: Sprite2D) -> Rect2:
	if part.region_enabled:
		return part.region_rect
	var region := _texture_region(part.texture)
	if part.hframes > 1 or part.vframes > 1:
		var cell := region.size / Vector2(part.hframes, part.vframes)
		return Rect2(region.position + Vector2(part.frame_coords) * cell, cell)
	return region


func _apply_glitch(canvas_item: CanvasItem, region: Rect2, body: Rect2, flipped: bool) -> void:
	var glitch := canvas_item.material as ShaderMaterial
	glitch.set_shader_parameter("region_px", Vector4(region.position.x, region.position.y, region.size.x, region.size.y))
	glitch.set_shader_parameter("plane_top", body.position.y)
	glitch.set_shader_parameter("plane_height", body.size.y)
	glitch.set_shader_parameter("flip", -1.0 if flipped else 1.0)
