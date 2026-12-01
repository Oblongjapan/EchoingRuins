@tool
class_name Carryable
extends CharacterBody2D
## An object the Scout can pick up by pressing `interact_action` while overlapping it. A carried object
## orbits the Scout in a slow figure 8 (passing in front of and behind the Scout) until interact is pressed
## again or the Scout shifts to another form. It always drops in front of the Scout, is pushed off any
## colliders in the way, then falls until it rests on the ground. Other characters can't carry it and
## instead show a "hands full" label. Change `item` to change which object this is.

signal picked_up(carrier: PlayerCharacter)
signal dropped

const ORBIT_RADIUS := Vector2(14.0, 2.0)
const ORBIT_CENTER_OFFSET := Vector2(0.0, -6.0)
const ORBIT_PERIOD := 3.5
const PICKUP_BLEND_TIME := 0.25
const BEHIND_MODULATE := Color(0.7, 0.7, 0.7)
const DROP_DISTANCE := 14.0
const HANDS_FULL_HOLD_TIME := 1.0
const HANDS_FULL_FADE_TIME := 0.5
# A dropped object that falls this far below where it started (into a pit) returns there.
const FALL_RESET_DISTANCE := 1000.0
# Seconds the object takes to glide back to where it started.
const RETURN_HOME_TIME := 0.8

@export var item: CarryableItem:
	set(value):
		item = value
		if is_node_ready():
			_apply_item()
@export var interact_action: StringName = &"interact"
## A matching KeyDoor is unlocked when this is dropped beside it or carried up to it.
@export var link_id: StringName = &""
@export var hands_full_text := "My hands are full.."
## When true, a Scout touching the object picks it up without pressing interact. Other forms are ignored
## (and see no "hands full" label) unless they press interact. After it is dropped or returned, the Scout
## has to leave the object before it can auto pick it up again.
@export var auto_interact := false
## While carried, the object glides back to where it started once every switch using its link_id has
## deactivated (for example, when a timed Switch runs out). Needs a link_id.
@export var return_home_on_link_release := false
@export_group("Timed Link")
## While active, this object operates every Door, EnemySpawner and other linked object with its link_id, like a
## pressed Switch. It becomes active when first picked up and ends after link_duration, or as soon as the object is
## dropped anywhere but at a matching KeyDoor. Ending it sends a carried object back to where it started, and so does
## dropping it. Needs a link_id.
@export var carry_activates_link := false
@export_range(0.1, 120.0, 0.1, "suffix:s") var link_duration := 8.0
@export_group("")

var _carrier: PlayerCharacter
var _players: Array[Node2D] = []
var _orbit_time := 0.0
var _blend := 1.0
var _start_offset := Vector2.ZERO
var _last_center := Vector2.ZERO
var _last_facing := 1
var _falling := false
var _home_position := Vector2.ZERO
var _default_mask := 0
var _default_z_index := 0
var _default_z_relative := true
var _hands_full_tween: Tween
var _return_tween: Tween
var _active_switches := 0
var _used := false
var _auto_interact_blocked := false
var _auto_interact_grace_frame := 0
var _link_active := false
var _link_timer: Timer

@onready var _sprite: Sprite2D = $Sprite2D
@onready var _body_shape: CollisionShape2D = $CollisionShape2D
@onready var _interact_area: Area2D = $InteractArea
@onready var _interact_shape: CollisionShape2D = $InteractArea/CollisionShape2D
@onready var _overlay: Node2D = $Overlay
@onready var _prompt: Label = $Overlay/InteractPrompt
@onready var _hands_full_label: Label = $Overlay/HandsFullLabel


func _ready() -> void:
	_apply_item()
	if Engine.is_editor_hint():
		return
	if Story.has_key_object_used(str(get_path())):
		queue_free()
		return
	_home_position = global_position
	add_to_group("carryable")
	_default_mask = collision_mask
	_default_z_index = z_index
	_default_z_relative = z_as_relative
	_prompt.set("action", interact_action)
	_hands_full_label.text = hands_full_text
	if return_home_on_link_release and link_id != &"":
		add_to_group(Door.LINK_GROUP_PREFIX + link_id)
	if carry_activates_link and link_id != &"":
		_link_timer = Timer.new()
		_link_timer.one_shot = true
		_link_timer.timeout.connect(_on_link_timeout)
		add_child(_link_timer)
	_interact_area.body_entered.connect(_on_body_entered)
	_interact_area.body_exited.connect(_on_body_exited)


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or _carrier != null or not _falling:
		return
	_ignore_players()
	velocity += get_gravity() * delta
	move_and_slide()
	if global_position.y > _home_position.y + FALL_RESET_DISTANCE:
		global_position = _home_position
		velocity = Vector2.ZERO
		_falling = false


func _process(delta: float) -> void:
	if not Engine.is_editor_hint():
		if _carrier != null:
			_update_carried(delta)
		if Input.is_action_just_pressed(interact_action):
			_interact()
		if auto_interact:
			_auto_interact()
	# The prompt and label stay upright and unscaled however the object itself is rotated.
	_overlay.global_transform = Transform2D(0.0, global_position)


func is_carried() -> bool:
	return _carrier != null


## Releases the object in front of its carrier (or where the carrier last was if it is gone).
func drop() -> void:
	if _carrier == null:
		return
	var center := _last_center
	var facing := _last_facing
	if is_instance_valid(_carrier):
		center = _carrier.get_center()
		facing = _carrier.get_facing()
	_release()
	_place_in_front(center, facing)
	velocity = Vector2.ZERO
	_falling = true
	dropped.emit()
	if link_id != &"":
		for door: KeyDoor in get_tree().get_nodes_in_group("key_door"):
			if door.try_unlock(self):
				return
	if _link_timer != null:
		_end_link()
		_glide_home()


## Detaches from the carrier and glides back to where it started.
func return_home() -> void:
	if _carrier == null:
		return
	_release()
	dropped.emit()
	_glide_home()


func _glide_home() -> void:
	velocity = Vector2.ZERO
	_falling = false
	# Nothing can collide with or pick up the object until it is back.
	collision_mask = 0
	_interact_area.set_deferred("monitoring", false)
	_players.clear()
	_update_prompt()
	if _return_tween != null:
		_return_tween.kill()
	_return_tween = create_tween()
	_return_tween.tween_property(self, "global_position", _home_position, RETURN_HOME_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await _return_tween.finished
	collision_mask = _default_mask
	_interact_area.monitoring = true


## Called when this object unlocks a KeyDoor: it is removed once its timed link, if any, has ended.
func consume() -> void:
	visible = false
	if _link_active:
		await _link_timer.timeout
	queue_free()


## Called by Switches with this object's link_id. Once every active switch has released, a carried
## object returns home.
func set_switch_pressed(pressed: bool) -> void:
	_active_switches = maxi(_active_switches + (1 if pressed else -1), 0)
	if _active_switches == 0 and not pressed:
		return_home()


## Puts the object back where it started, unless it was already used up on a KeyDoor. Used on respawn.
func reset_to_home() -> void:
	if _used or is_queued_for_deletion():
		return
	if _link_timer != null:
		_end_link()
	if _return_tween != null:
		_return_tween.kill()
	if _carrier != null:
		_release()
	collision_mask = _default_mask
	velocity = Vector2.ZERO
	_falling = false
	global_position = _home_position
	reset_physics_interpolation()
	_players.clear()
	_interact_area.set_deferred("monitoring", true)
	_update_prompt()


## Glides to `target` (global) and stops being a usable object; used when it unlocks a KeyDoor.
func float_to(target: Vector2, duration: float) -> void:
	_used = true
	_falling = false
	velocity = Vector2.ZERO
	collision_mask = 0
	_players.clear()
	_interact_area.set_deferred("monitoring", false)
	_update_prompt()
	var tween := create_tween()
	tween.tween_property(self, "global_position", target, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tween.finished


func _release() -> void:
	if is_instance_valid(_carrier):
		_carrier.carried_object = null
		_carrier.carry_changed_frame = Engine.get_process_frames()
	_carrier = null
	z_as_relative = _default_z_relative
	z_index = _default_z_index
	_sprite.modulate = Color.WHITE
	collision_mask = _default_mask
	_auto_interact_blocked = true
	# Overlaps are only reported again a physics frame or two after monitoring is re-enabled.
	_auto_interact_grace_frame = Engine.get_physics_frames() + 3
	_interact_area.set_deferred("monitoring", true)


func _pick_up(player: PlayerCharacter) -> void:
	_carrier = player
	player.carried_object = self
	player.carry_changed_frame = Engine.get_process_frames()
	_last_center = player.get_center()
	_last_facing = player.get_facing()
	_orbit_time = 0.0
	_blend = 0.0
	_start_offset = global_position - _last_center - ORBIT_CENTER_OFFSET
	velocity = Vector2.ZERO
	# No mask while carried so nothing can push or block the orbiting object.
	collision_mask = 0
	z_as_relative = false
	_players.clear()
	_interact_area.set_deferred("monitoring", false)
	_update_prompt()
	picked_up.emit(player)
	if _link_timer != null and not _link_active:
		_start_link()


func _start_link() -> void:
	_link_active = true
	_link_timer.start(link_duration)
	_signal_link(true)


func _end_link() -> void:
	if not _link_active:
		return
	_link_active = false
	_link_timer.stop()
	_signal_link(false)


# Every linked object counts this object like a pressed Switch; it never signals itself.
func _signal_link(pressed: bool) -> void:
	for target in get_tree().get_nodes_in_group(Door.LINK_GROUP_PREFIX + link_id):
		if target != self:
			target.set_switch_pressed(pressed)


func _on_link_timeout() -> void:
	_end_link()
	if _carrier != null:
		return_home()


# Sweeps from the carrier's center toward the drop spot; the sweep stops at the first collider and
# physics recovery pushes the object out of anything it starts inside.
func _place_in_front(center: Vector2, facing: int) -> void:
	_ignore_players()
	global_position = center
	move_and_collide(Vector2(facing * DROP_DISTANCE, 0.0))


# Characters are on the same physics layer as doors and other solids, so they're excluded by exception.
# Re-run every physics frame because forms spawned by shapeshifting are new bodies.
func _ignore_players() -> void:
	for player in get_tree().get_nodes_in_group("player"):
		add_collision_exception_with(player)


func _update_carried(delta: float) -> void:
	if not is_instance_valid(_carrier):
		drop()
		return
	_last_center = _carrier.get_center()
	_last_facing = _carrier.get_facing()
	_orbit_time += delta
	_blend = minf(_blend + delta / PICKUP_BLEND_TIME, 1.0)
	# Looking at a circle around the Scout from the side: x swings left and right while depth (cos) says
	# whether the object is in front of or behind the Scout. Bobbing at twice the rate makes the figure 8.
	var angle := _orbit_time * TAU / ORBIT_PERIOD
	var orbit := Vector2(sin(angle) * ORBIT_RADIUS.x, sin(2.0 * angle) * ORBIT_RADIUS.y)
	var depth := cos(angle)
	global_position = _last_center + ORBIT_CENTER_OFFSET + _start_offset.lerp(orbit, smoothstep(0.0, 1.0, _blend))
	var carrier_z := _carrier.z_index + _carrier.animated_sprite.z_index
	z_index = carrier_z + (1 if depth >= 0.0 else -1)
	_sprite.modulate = BEHIND_MODULATE.lerp(Color.WHITE, (depth + 1.0) / 2.0)
	_auto_unlock()


# A carried object unlocks a matching KeyDoor its carrier touches, without a drop.
func _auto_unlock() -> void:
	if link_id == &"":
		return
	for door: KeyDoor in get_tree().get_nodes_in_group("key_door"):
		if door.can_unlock(self, _last_center):
			_release()
			velocity = Vector2.ZERO
			dropped.emit()
			door.try_unlock(self, _last_center)
			return


func _interact() -> void:
	var frame := Engine.get_process_frames()
	if _carrier != null:
		if is_instance_valid(_carrier) and _carrier.carry_changed_frame != frame:
			drop()
		return
	for body in _players:
		var player := body as PlayerCharacter
		if not is_instance_valid(player):
			continue
		if not player.can_carry:
			_show_hands_full()
		elif player.carried_object == null and player.carry_changed_frame != frame:
			_pick_up(player)
		return


# Only a form that can carry picks the object up, and never one that just let go of it, so dropping it
# while standing on it doesn't pick it straight back up.
func _auto_interact() -> void:
	if _carrier != null:
		return
	if _players.is_empty() and Engine.get_physics_frames() >= _auto_interact_grace_frame:
		_auto_interact_blocked = false
	if _players.is_empty() or _auto_interact_blocked:
		return
	var frame := Engine.get_process_frames()
	for body in _players:
		var player := body as PlayerCharacter
		if is_instance_valid(player) and player.can_carry and player.carried_object == null and player.carry_changed_frame != frame:
			_pick_up(player)
			return


func _show_hands_full() -> void:
	if _hands_full_tween != null:
		_hands_full_tween.kill()
	_hands_full_label.modulate.a = 1.0
	_hands_full_label.visible = true
	_hands_full_tween = create_tween()
	_hands_full_tween.tween_interval(HANDS_FULL_HOLD_TIME)
	_hands_full_tween.tween_property(_hands_full_label, "modulate:a", 0.0, HANDS_FULL_FADE_TIME)
	_hands_full_tween.tween_callback(_hands_full_label.hide)


func _apply_item() -> void:
	if item == null:
		return
	_sprite.texture = item.texture
	var body_box := RectangleShape2D.new()
	body_box.size = item.hitbox_size
	_body_shape.shape = body_box
	var interact_box := RectangleShape2D.new()
	interact_box.size = item.interact_size
	_interact_shape.shape = interact_box


func _on_body_entered(body: Node2D) -> void:
	if body is PlayerCharacter and not body.replaying and not _players.has(body):
		_players.append(body)
		_update_prompt()


func _on_body_exited(body: Node2D) -> void:
	_players.erase(body)
	_update_prompt()


func _update_prompt() -> void:
	var can_pick_up := false
	for body in _players:
		if is_instance_valid(body) and (body as PlayerCharacter).can_carry:
			can_pick_up = true
	_prompt.visible = _carrier == null and can_pick_up
