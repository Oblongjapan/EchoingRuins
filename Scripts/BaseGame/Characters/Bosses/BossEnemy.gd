extends CharacterBody2D
## Shared behavior for boss enemies: health, hit reactions, the projectile slow, an always-on contact
## hitbox, and the defeat flow. A boss script extends this and implements _behave() and the hooks.
##
## Bosses move with `logical_velocity`. While slowed, everything the boss does (timers and movement,
## including jump arcs) runs at `time_scale`, so a slowed boss plays out the same moves in slow motion.

signal defeated(boss: CharacterBody2D)

const TILE_SIZE := 16.0
const TERRAIN_COLLISION_LAYER := 2
const HURT_FLASH_DURATION := 0.25
const INDICATOR_ORANGE := Color(1.0, 0.5, 0.0, 0.7)
const INDICATOR_RED := Color(1.0, 0.0, 0.0, 0.7)
const SLOWED_MODULATE := Color(0.6, 0.8, 1.0)

@export_group("Boss")
@export_range(1, 100, 1) var max_health := 7
@export var gravity_scale := 0.9
## Seconds a projectile hit slows the boss and doubles the damage of standard attacks.
@export var slow_duration := 3.0
## Speed multiplier while slowed.
@export_range(0.1, 1.0, 0.05) var slow_time_scale := 0.5
@export_range(1, 10, 1) var slowed_damage_multiplier := 2
@export_group("")

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var indicator: ColorRect = $StateIndicator
@onready var contact_hitbox: Area2D = $ContactHitbox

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

func _ready() -> void:
	add_to_group("enemy")
	set_collision_mask_value(TERRAIN_COLLISION_LAYER, true)
	health = max_health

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
	if in_combat and not is_defeated:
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
	health -= amount * (slowed_damage_multiplier if is_slowed() else 1)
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
# then the player's attack lands first.
func _apply_contact_damage() -> void:
	for body in contact_hitbox.get_overlapping_bodies():
		var player := body as PlayerCharacter
		if player == null or player.replaying or player.is_attacking():
			continue
		player.take_hit(self)

func _get_knockback_direction(source: Node, fallback: float) -> float:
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
	indicator.color = color
	indicator.visible = true

func _stop_indicator() -> void:
	if _indicator_tween != null:
		_indicator_tween.kill()
		_indicator_tween = null
	indicator.visible = false

func _pulse_indicator(color: Color, duration: float) -> void:
	_show_indicator(color)
	_indicator_tween = create_tween()
	_indicator_tween.tween_interval(duration)
	_indicator_tween.tween_callback(indicator.hide)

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
