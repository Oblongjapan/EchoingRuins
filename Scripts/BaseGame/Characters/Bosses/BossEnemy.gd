extends CharacterBody2D
## Shared behavior for boss enemies: health, hit reactions, the projectile slow, an always-on contact
## hitbox, and the defeat flow. A boss script extends this and implements _behave() and the hooks.
##
## Bosses move with `logical_velocity`. While slowed, everything the boss does (timers and movement,
## including jump arcs) runs at `time_scale`, so a slowed boss plays out the same moves in slow motion.
##
## A defeated boss is no longer an enemy. Once its script calls _enable_hack_interaction() (when the boss
## has come to rest) the player can interact with it to play the Hack Moment.

signal defeated(boss: CharacterBody2D)
## Emitted when a defeated boss has come to rest (it has finished landing), at the moment its Hack Moment would start.
signal came_to_rest(boss: CharacterBody2D)

const Frames = preload("res://Scripts/Management/UI/ManagementFrames.gd")
const MINIGAME_SCENE_PATH := "res://Scenes/Minigame/Minigame.tscn"
const INTERACT_PROMPT_SCENE := preload("res://Scenes/BaseGame/UI/InteractPrompt.tscn")
const HACK_INTERACT_ACTION := &"interact"
const HACK_LAYER := 25
const HACK_AREA_SIZE := Vector2(32.0, 28.0)
const TILE_SIZE := 16.0
const TERRAIN_COLLISION_LAYER := 2
const ONE_WAY_PLATFORM_COLLISION_LAYER := 5
const HURT_FLASH_DURATION := 0.25
const TAKE_DAMAGE_SOUND: AudioStream = preload("res://Audio/SFX/TakeDamage.mp3")
const INDICATOR_ORANGE := Color(1.0, 0.5, 0.0, 0.7)
const INDICATOR_RED := Color(1.0, 0.0, 0.0, 0.7)
const SLOWED_MODULATE := Color(0.6, 0.8, 1.0)

@export_group("Boss")
@export_range(1, 100, 1) var max_health := 7
@export var gravity_scale := 0.9
## Seconds a projectile hit slows the boss.
@export var slow_duration := 3.0
## Speed multiplier while slowed.
@export_range(0.1, 1.0, 0.05) var slow_time_scale := 0.75
## Management tileset Speaker tile shown while this boss talks in the intro dialogue.
@export_range(22, 26, 1) var speaker_frame: int = Frames.SPEAKER_WARRIOR
## Whether touching the boss hurts the player.
@export var contact_damage := true
## Optional animation in the Minigame cinematic to use for this boss's Hack Moment.
@export var hack_moment_cinematic: StringName = &""
@export_group("")

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
## Optional placeholder rectangle for boss states; a boss scene without a StateIndicator node shows none.
@onready var indicator: ColorRect = get_node_or_null("StateIndicator")
@onready var contact_hitbox: Area2D = $ContactHitbox

var _damage_audio: AudioStreamPlayer2D
var health := 0
var in_combat := false
var is_defeated := false
var time_scale := 1.0
var logical_velocity := Vector2.ZERO
## Scales gravity for the boss's own moves (a rocket jump floats by lowering it).
var gravity_multiplier := 1.0
var _slow_remaining := 0.0
var _indicator_tween: Tween
var _ignored_players: Array[Node] = []
var _hack_area: Area2D
var _hack_enabled := false
var _hack_prompt: Label
var _hack_players: Array[Node2D] = []
var _hack_running := false
var _hack_done := false
## Set by a BossFightTrigger that replaces the defeated boss with an UnlockRobot station: the boss then skips its own
## Hack Moment.
var hack_moment_replaced := false
## Optional coroutine a boss with a story ending waits for after its defeat (set by the BossFightTrigger).
var defeat_outro := Callable()

func _ready() -> void:
	add_to_group("enemy")
	set_collision_mask_value(TERRAIN_COLLISION_LAYER, true)
	set_collision_mask_value(ONE_WAY_PLATFORM_COLLISION_LAYER, true)
	health = max_health
	_damage_audio = AudioStreamPlayer2D.new()
	_damage_audio.stream = TAKE_DAMAGE_SOUND
	_damage_audio.bus = &"SFX"
	_damage_audio.volume_db = SoundLevels.db(&"take_damage")
	add_child(_damage_audio)

## Starts the fight: from now on the boss is always performing one of its behavior patterns.
func begin_combat() -> void:
	if in_combat:
		return
	in_combat = true
	_on_combat_started()

func is_slowed() -> bool:
	return _slow_remaining > 0.0

## Standard attacks (Warrior attack, lunge, shield toss) land here.
func take_hit(source: Node = null) -> void:
	_receive_damage(1, source)

## The Scout's projectile slows the boss instead of damaging it; anything else is a standard attack.
func take_damage(amount: int, source: Node = null) -> void:
	if source != null and source.is_in_group("projectile"):
		if not is_defeated:
			_damage_audio.play()
			_slow_remaining = slow_duration
			time_scale = slow_time_scale
			animated_sprite.modulate = SLOWED_MODULATE
	else:
		_receive_damage(amount, source)

func _physics_process(delta: float) -> void:
	_ignore_players()
	_tick_slow(delta)
	var dt := delta * time_scale
	if in_combat:
		_behave(dt)
	if not is_on_floor():
		logical_velocity.y += get_gravity().y * gravity_scale * gravity_multiplier * dt
	velocity = logical_velocity * time_scale
	move_and_slide()
	logical_velocity = velocity / time_scale
	animated_sprite.speed_scale = time_scale
	if in_combat and not is_defeated and contact_damage:
		_apply_contact_damage()

func _tick_slow(delta: float) -> void:
	if _slow_remaining <= 0.0:
		return
	_slow_remaining -= delta
	if _slow_remaining <= 0.0:
		time_scale = 1.0
		animated_sprite.modulate = Color.WHITE

func _receive_damage(amount: int, source: Node) -> void:
	if not in_combat or is_defeated:
		return
	_damage_audio.play()
	health -= amount
	if health <= 0:
		health = 0
		is_defeated = true
		remove_from_group("enemy")
		contact_hitbox.set_deferred("monitoring", false)
		_on_defeated()
		_show_indicator(INDICATOR_RED)
		defeated.emit(self)
	else:
		_on_hurt(source)
		_pulse_indicator(INDICATOR_ORANGE, HURT_FLASH_DURATION)

# The boss damages the player on contact, except while the player's own Warrior attack is active:
# then the player's attack lands first. A Shift Cancelled form has no such priority: touching the boss ends its action.
func _apply_contact_damage() -> void:
	_hurt_players_in(contact_hitbox)

# Hits every player overlapping `area`, with the same priority rule as the contact hitbox.
func _hurt_players_in(area: Area2D) -> void:
	for body in area.get_overlapping_bodies():
		var player := body as PlayerCharacter
		if player == null or player.replaying or (player.is_attacking() and not player.lingering):
			continue
		player.take_hit(self)

func _get_knockback_direction(source: Node, fallback: float) -> float:
	# A returning Shield Toss is on the player's side of the boss; push away from whoever threw it.
	if source != null and source.is_in_group("shield_toss") and is_instance_valid(source.get("thrower")):
		source = source.get("thrower")
	var source_2d := source as Node2D
	if source_2d != null:
		var source_x := source_2d.global_position.x
		if source_2d.has_method("get_center"):
			source_x = source_2d.call("get_center").x
		var away := signf(global_position.x - source_x)
		if away != 0.0:
			return away
	return fallback

# Bosses walk through players; the contact hitbox is what hurts them.
func _ignore_players() -> void:
	for node in get_tree().get_nodes_in_group("player"):
		var player := node as PhysicsBody2D
		if player == null or _ignored_players.has(player):
			continue
		_ignored_players.append(player)
		add_collision_exception_with(player)
		player.add_collision_exception_with(self)

func _show_indicator(color: Color) -> void:
	_stop_indicator()
	if indicator == null:
		return
	indicator.color = color
	indicator.visible = true

## Loops an animation of the player form's sprite frames at its normal speed.
func _loop_animation(animation: StringName) -> void:
	if animated_sprite.animation != animation or not animated_sprite.is_playing():
		animated_sprite.play(animation)

## Holds one frame of an animation.
func _pose(animation: StringName, frame: int) -> void:
	if animated_sprite.is_playing():
		animated_sprite.stop()
	if animated_sprite.animation != animation:
		animated_sprite.animation = animation
	animated_sprite.set_frame_and_progress(frame, 0.0)

## Shows the frame of an animation's first..last range that is playing `elapsed` seconds in, at the animation's own
## speed and frame durations (as the player form plays it), and holds the last frame after that.
func _pose_timed(animation: StringName, first: int, last: int, elapsed: float) -> void:
	var frames := animated_sprite.sprite_frames
	var remaining := elapsed * frames.get_animation_speed(animation)
	var frame := last
	for index in range(first, last + 1):
		var duration := frames.get_frame_duration(animation, index)
		if remaining < duration:
			frame = index
			break
		remaining -= duration
	_pose(animation, frame)

func _stop_indicator() -> void:
	if _indicator_tween != null:
		_indicator_tween.kill()
		_indicator_tween = null
	if indicator != null:
		indicator.visible = false

func _pulse_indicator(color: Color, duration: float) -> void:
	if indicator == null:
		return
	_show_indicator(color)
	_indicator_tween = create_tween()
	_indicator_tween.tween_interval(duration)
	_indicator_tween.tween_callback(indicator.hide)

# --- Hack Moment ---

## Call once a defeated boss has come to rest. The player can then interact with it to play the Hack Moment.
func _enable_hack_interaction() -> void:
	if _hack_enabled or _hack_done:
		return
	_hack_enabled = true
	came_to_rest.emit(self)
	if hack_moment_replaced:
		return
	# Defeat can happen inside a physics callback, where new collision objects can't be added yet.
	_create_hack_area.call_deferred()

func _create_hack_area() -> void:
	_hack_area = Area2D.new()
	_hack_area.collision_layer = 0
	_hack_area.collision_mask = 1
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = HACK_AREA_SIZE
	shape.shape = rectangle
	_hack_area.add_child(shape)
	_hack_prompt = INTERACT_PROMPT_SCENE.instantiate() as Label
	_hack_area.add_child(_hack_prompt)
	add_child(_hack_area)
	_hack_area.body_entered.connect(_on_hack_body_entered)
	_hack_area.body_exited.connect(_on_hack_body_exited)

func _process(_delta: float) -> void:
	if _hack_area != null and not _hack_running and not _hack_players.is_empty() \
			and Input.is_action_just_pressed(HACK_INTERACT_ACTION):
		_start_hack_moment()

func _on_hack_body_entered(body: Node2D) -> void:
	var player := body as PlayerCharacter
	if player != null and not player.replaying and not _hack_players.has(player):
		_hack_players.append(player)
		_update_hack_prompt()

func _on_hack_body_exited(body: Node2D) -> void:
	_hack_players.erase(body)
	_update_hack_prompt()

func _update_hack_prompt() -> void:
	if _hack_prompt != null:
		_hack_prompt.visible = not _hack_running and not _hack_players.is_empty()

# Instantiates the Minigame scene only to play its Hack Moment cinematic; it never becomes playable.
func _start_hack_moment() -> void:
	_hack_running = true
	_update_hack_prompt()
	var layer := CanvasLayer.new()
	layer.layer = HACK_LAYER
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	var minigame := (load(MINIGAME_SCENE_PATH) as PackedScene).instantiate()
	minigame.set("hack_moment", true)
	minigame.set("hack_moment_cinematic", hack_moment_cinematic)
	layer.add_child(minigame)
	get_tree().current_scene.add_child(layer)
	get_tree().paused = true
	await Signal(minigame, "hack_moment_finished")
	layer.queue_free()
	get_tree().paused = false
	_hack_done = true
	_hack_running = false
	_hack_players.clear()
	_hack_area.queue_free()
	_hack_area = null
	_hack_prompt = null
	_on_hack_moment_finished()

## Lets a boss that survives its Hack Moment (a fakeout) offer another one later.
func _reset_hack_interaction() -> void:
	_hack_enabled = false
	_hack_done = false

# --- Hooks for the boss script ---

## Runs every physics frame during combat. `dt` is already scaled by the slow effect.
func _behave(_dt: float) -> void:
	pass

func _on_combat_started() -> void:
	pass

## Called after a hit that didn't defeat the boss.
func _on_hurt(_source: Node) -> void:
	pass

## Called when health runs out, before the defeated signal.
func _on_defeated() -> void:
	pass

## Called once the player has finished the Hack Moment (the boss is not freed or changed by it).
func _on_hack_moment_finished() -> void:
	pass
