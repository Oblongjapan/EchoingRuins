class_name Enemy
extends CharacterBody2D
## Basic enemy: patrols slowly, alerts when the player gets close, then chases in a locked-in direction.
## While chasing, its contact hitbox hurts the player; after a strike it alerts again before running at the
## player once more. Sometimes an alert at the player's height ends with a red projectile shot instead.
## Hit by a projectile it freezes; hit by a melee attack it takes damage and is knocked back.

signal defeated(enemy: Enemy)

enum State { PATROL, ALERT, CHASE, ATTACK, FROZEN, KNOCKBACK, DYING, SHOOT }
enum Direction { LEFT = -1, RIGHT = 1 }

const TILE_SIZE := 16.0
const ENEMY_COLLISION_LAYER := 1
const TERRAIN_COLLISION_LAYER := 2
const ONE_WAY_PLATFORM_COLLISION_LAYER := 5
const SAME_HEIGHT_TOLERANCE := 16.0
const PLATFORM_STAND_TOLERANCE := 4.0
const ALERT_FLASHES := 4
const HURT_FLASH_DURATION := 0.25
const DEATH_DURATION := 1.0
const TAKE_DAMAGE_SOUND: AudioStream = preload("res://Audio/SFX/TakeDamage.mp3")
const INDICATOR_YELLOW := Color(1.0, 0.9, 0.1, 0.7)
const INDICATOR_ORANGE := Color(1.0, 0.5, 0.0, 0.7)
const INDICATOR_RED := Color(1.0, 0.0, 0.0, 0.7)
# How far the sprite is tinted toward ice blue while frozen.
const FROZEN_SPRITE_TINT := Color(0.55, 0.8, 1.0)
const FROZEN_SPRITE_TINT_AMOUNT := 0.75
const WALK_ANIMATION := &"Walking"
const IDLE_ANIMATION := &"idle"
const ATTACK_ANIMATION := &"Shoot"
# The Shoot frame where a projectile leaves the enemy.
const SHOOT_FIRE_FRAME := 2
# Where a projectile appears relative to the enemy, mirrored when facing left.
const PROJECTILE_SPAWN_OFFSET := Vector2(10.0, -7.0)

@export_group("Movement")
@export var initial_direction := Direction.LEFT
@export var patrol_speed := 20.0
@export var chase_speed := 50.0
@export var gravity_scale := 0.9
@export_range(0.1, 3.0, 0.05) var patrol_animation_speed := 0.5
@export_range(0.1, 3.0, 0.05) var chase_animation_speed := 1.0

@export_group("Awareness")
## The enemy alerts when the player is within this many tiles.
@export var alert_range_tiles := 4.0
@export var alert_duration := 1.0

@export_group("Projectile")
## Chance that an alert at the player's height ends with a shot instead of a plain chase.
@export_range(0.0, 1.0, 0.05) var shoot_chance := 0.5
@export var projectile_scene: PackedScene

@export_group("Damage")
@export_range(1, 100, 1) var max_health := 2
@export var freeze_duration := 3.0
## Melee damage is multiplied by this while the enemy is frozen.
@export_range(1, 10, 1) var frozen_damage_multiplier := 2
@export var knockback_tiles := 4.0
@export var knockback_speed := 200.0
@export_group("")

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var indicator: ColorRect = $StateIndicator
@onready var platform_shape: CollisionShape2D = $FreezePlatform/CollisionShape2D
@onready var contact_hitbox: Area2D = $ContactHitbox

var _damage_audio: AudioStreamPlayer2D
var health := 0
## Set by spawners before the enemy enters the tree: skip patrolling and start chasing the player.
var start_chasing := false
## Set by spawners before the enemy enters the tree: false stops it from ever shooting.
var can_shoot := true
var direction := 1.0
var state := State.PATROL
var _state_time := 0.0
var _chase_locked := false
var _will_shoot := false
var _knockback_direction := 1.0
var _knockback_scale := 1.0
var _knockback_origin_x := 0.0
var _indicator_tween: Tween
var _ignored_players: Array[Node] = []
var _ignored_frozen_enemies: Array[Enemy] = []
var _stasis_effect: StasisEffect
var _sprite_base_modulate := Color.WHITE

func _ready() -> void:
	add_to_group("enemy")
	set_collision_mask_value(ENEMY_COLLISION_LAYER, true)
	set_collision_mask_value(TERRAIN_COLLISION_LAYER, true)
	set_collision_mask_value(ONE_WAY_PLATFORM_COLLISION_LAYER, true)
	set_collision_mask_value(PlayerCharacter.PEEPHOLE_COLLISION_LAYER, true)
	health = max_health
	animated_sprite.animation_finished.connect(_on_animation_finished)
	animated_sprite.frame_changed.connect(_on_frame_changed)
	_stasis_effect = StasisEffect.new()
	add_child(_stasis_effect)
	_damage_audio = AudioStreamPlayer2D.new()
	_damage_audio.stream = TAKE_DAMAGE_SOUND
	_damage_audio.bus = &"SFX"
	add_child(_damage_audio)
	_set_direction(float(initial_direction))
	if start_chasing:
		_enter_chase(true)
	else:
		_enter_patrol()

func _physics_process(delta: float) -> void:
	_ignore_players()
	_ignore_frozen_enemies()
	_state_time += delta
	if not is_on_floor():
		velocity += get_gravity() * gravity_scale * delta
	velocity.x = 0.0

	match state:
		State.PATROL:
			velocity.x = direction * patrol_speed
			if _is_player_within(alert_range_tiles):
				_enter_alert()
		State.ALERT:
			if _state_time >= alert_duration:
				if _will_shoot and projectile_scene != null:
					_enter_shoot()
				else:
					_enter_chase(true)
		State.CHASE:
			velocity.x = direction * chase_speed
			var struck := _get_player_in_contact()
			if struck != null:
				_strike(struck)
		State.FROZEN:
			if _state_time >= freeze_duration:
				_end_freeze()
		State.KNOCKBACK:
			velocity.x = _knockback_direction * knockback_speed
		State.DYING:
			if _state_time >= DEATH_DURATION:
				queue_free()
				return
	move_and_slide()

	match state:
		State.PATROL, State.CHASE:
			# Walls are the only thing that turns a walking enemy around.
			if is_on_wall():
				var normal_x := get_wall_normal().x
				if normal_x != 0.0:
					_set_direction(signf(normal_x))
		State.KNOCKBACK:
			var traveled := absf(global_position.x - _knockback_origin_x)
			if traveled >= knockback_tiles * _knockback_scale * TILE_SIZE or is_on_wall():
				_enter_chase(true)

func is_alive() -> bool:
	return state != State.DYING

## Called by the Guardian's shield: a walking enemy turns away from it, as if it had hit a wall.
func repel(direction_x: float) -> void:
	if (state == State.PATROL or state == State.CHASE) and direction_x != 0.0:
		_set_direction(signf(direction_x))

## Melee and other direct hits (Warrior attack, shield toss, fire): damage plus knockback.
func take_hit(source: Node = null) -> void:
	_take_melee_damage(1, source)

## Projectile hits freeze the enemy instead of damaging it. Anything else is treated as a melee hit.
func take_damage(amount: int, source: Node = null) -> void:
	if source != null and source.is_in_group("projectile"):
		_take_projectile_hit()
	else:
		_take_melee_damage(amount, source)

## Removes the enemy without a loot drop (used when it is far from the player's room).
func cull() -> void:
	queue_free()

# Placeholder for the loot drop. Only a defeat calls this; cull() never does.
func _drop_loot() -> void:
	pass

func _take_projectile_hit() -> void:
	if state == State.DYING:
		return
	_play_damage_sound()
	if state == State.FROZEN:
		# Projectiles never hurt; hitting a frozen enemy again just restarts the freeze.
		_state_time = 0.0
		_stasis_effect.pulse()
		return
	_enter_state(State.FROZEN)
	animated_sprite.pause()

func _take_melee_damage(amount: int, source: Node) -> void:
	# Hits during knockback or the death sequence are ignored so one swing can't chain.
	if state == State.DYING or state == State.KNOCKBACK:
		return
	_play_damage_sound()
	var multiplier := frozen_damage_multiplier if state == State.FROZEN else 1
	health -= maxi(amount, 0) * multiplier
	if health <= 0:
		_die()
		return
	_knockback_direction = _get_knockback_direction(source)
	_knockback_origin_x = global_position.x
	_knockback_scale = _get_knockback_scale(source)
	_enter_state(State.KNOCKBACK)
	animated_sprite.play()
	_pulse_indicator(INDICATOR_ORANGE, HURT_FLASH_DURATION)

func _play_damage_sound() -> void:
	_damage_audio.play()

func _get_knockback_scale(source: Node) -> float:
	# Sources with heavier hits (the Warrior's hammer) expose a knockback_multiplier.
	if source != null and "knockback_multiplier" in source:
		return maxf(source.knockback_multiplier, 0.0)
	return 1.0

func _get_knockback_direction(source: Node) -> float:
	# A Shield Toss hits on the way back too, so its own position says nothing about which way is away
	# from the player: always push enemies away from whoever threw it.
	if source != null and source.is_in_group("shield_toss") and is_instance_valid(source.get("thrower")):
		source = source.get("thrower")
	var source_2d := source as Node2D
	if source_2d != null:
		# Characters' origin isn't their body center, so prefer get_center() when available.
		var source_x := source_2d.global_position.x
		if source_2d.has_method("get_center"):
			source_x = source_2d.call("get_center").x
		var away := signf(global_position.x - source_x)
		if away != 0.0:
			return away
	return -direction

func _die() -> void:
	_enter_state(State.DYING)
	remove_from_group("enemy")
	set_deferred("collision_layer", 0)
	animated_sprite.pause()
	_show_indicator(INDICATOR_RED)
	_drop_loot()
	defeated.emit(self)

func _enter_state(new_state: State) -> void:
	var was_frozen := state == State.FROZEN
	state = new_state
	_state_time = 0.0
	# Only a chasing enemy hurts the player by touching it.
	contact_hitbox.set_deferred("monitoring", new_state == State.CHASE)
	# A frozen enemy is a one-way platform the player can stand on.
	platform_shape.set_deferred("disabled", new_state != State.FROZEN)
	if new_state == State.FROZEN:
		_show_stasis()
	elif was_frozen:
		_hide_stasis()

# Tints the enemy blue and overlays ice on its body and on the platform collision box it becomes.
func _show_stasis() -> void:
	_sprite_base_modulate = animated_sprite.modulate
	animated_sprite.modulate = _sprite_base_modulate.lerp(FROZEN_SPRITE_TINT, FROZEN_SPRITE_TINT_AMOUNT)
	var platform_size := (platform_shape.shape as RectangleShape2D).size
	var platform_rect := Rect2(to_local(platform_shape.global_position) - platform_size * 0.5, platform_size)
	_stasis_effect.freeze(Rect2(indicator.position, indicator.size), platform_rect)

func _hide_stasis() -> void:
	animated_sprite.modulate = _sprite_base_modulate
	_stasis_effect.thaw()

func _enter_patrol() -> void:
	_enter_state(State.PATROL)
	_play(WALK_ANIMATION, patrol_animation_speed)

func _enter_alert() -> void:
	_enter_state(State.ALERT)
	var target := RoomUtil.get_active_player(get_tree())
	_will_shoot = false
	if target != null:
		_face_toward(target)
		_will_shoot = can_shoot and absf(target.get_center().y - global_position.y) <= SAME_HEIGHT_TOLERANCE and randf() < shoot_chance
	_play(IDLE_ANIMATION, 1.0)
	_flash_indicator(INDICATOR_YELLOW, ALERT_FLASHES, alert_duration)

# The chase direction is picked when the chase starts, then only changes when hitting a wall.
func _enter_chase(relock_direction: bool) -> void:
	_enter_state(State.CHASE)
	if relock_direction or not _chase_locked:
		var target := RoomUtil.get_active_player(get_tree())
		if target != null:
			_face_toward(target)
		_chase_locked = true
	_play(WALK_ANIMATION, chase_animation_speed)

# Touching the player hurts them, plays the attack animation, then the enemy alerts again.
func _strike(target: PlayerCharacter) -> void:
	velocity.x = 0.0
	target.take_hit(self)
	_enter_state(State.ATTACK)
	_play_attack_animation()

# Fires at the player, then carries on chasing in the direction it shot.
func _enter_shoot() -> void:
	var target := RoomUtil.get_active_player(get_tree())
	if target != null:
		_face_toward(target)
	_chase_locked = true
	_enter_state(State.SHOOT)
	_play_attack_animation()

func _play_attack_animation() -> void:
	animated_sprite.speed_scale = 1.0
	animated_sprite.play(ATTACK_ANIMATION)
	animated_sprite.set_frame_and_progress(0, 0.0)

func _fire_projectile() -> void:
	var projectile := projectile_scene.instantiate() as Node2D
	if projectile == null or not projectile.has_method("setup"):
		push_error("%s: projectile_scene must be an EnemyProjectile scene." % name)
		if projectile != null:
			projectile.queue_free()
		projectile_scene = null
		return
	projectile.call("setup", self, direction)
	get_parent().add_child(projectile)
	projectile.global_position = global_position + Vector2(PROJECTILE_SPAWN_OFFSET.x * direction, PROJECTILE_SPAWN_OFFSET.y)
	projectile.reset_physics_interpolation()
func _end_freeze() -> void:
	var target := RoomUtil.get_active_player(get_tree())
	if target != null and _is_standing_on_platform(target):
		target.take_hit(self)
	_stop_indicator()
	animated_sprite.play()
	if _chase_locked:
		_enter_chase(false)
	else:
		_enter_patrol()

func _is_standing_on_platform(target: PlayerCharacter) -> bool:
	var rect := (platform_shape.shape as RectangleShape2D).size
	var platform_top := platform_shape.global_position.y - rect.y * 0.5
	var feet_y := target.collision_shape.global_position.y + target.collision_shape.shape.get_rect().end.y
	var half_width := rect.x * 0.5 + target.collision_shape.shape.get_rect().size.x * 0.5
	return absf(feet_y - platform_top) <= PLATFORM_STAND_TOLERANCE and absf(target.get_center().x - platform_shape.global_position.x) <= half_width

func _get_player_in_contact() -> PlayerCharacter:
	var active := RoomUtil.get_active_player(get_tree())
	var lingering_contact: PlayerCharacter
	for body in contact_hitbox.get_overlapping_bodies():
		if body == active and not active.replaying:
			return active
		var player := body as PlayerCharacter
		if player != null and player.lingering and lingering_contact == null:
			lingering_contact = player
	return lingering_contact

func _is_player_within(tiles: float) -> bool:
	var target := RoomUtil.get_active_player(get_tree())
	return target != null and global_position.distance_to(target.get_center()) <= tiles * TILE_SIZE

func _face_toward(target: PlayerCharacter) -> void:
	var offset_x := target.get_center().x - global_position.x
	if offset_x != 0.0:
		_set_direction(signf(offset_x))

func _set_direction(new_direction: float) -> void:
	direction = new_direction
	animated_sprite.flip_h = direction < 0.0

func _play(animation: StringName, speed_scale: float) -> void:
	animated_sprite.speed_scale = speed_scale
	if animated_sprite.animation != animation or not animated_sprite.is_playing():
		animated_sprite.play(animation)

func _on_frame_changed() -> void:
	if state == State.SHOOT and animated_sprite.animation == ATTACK_ANIMATION and animated_sprite.frame == SHOOT_FIRE_FRAME:
		_fire_projectile()

func _on_animation_finished() -> void:
	if animated_sprite.animation != ATTACK_ANIMATION:
		return
	if state == State.ATTACK:
		_enter_alert()
	elif state == State.SHOOT:
		_enter_chase(false)

# Enemies walk through players (and replayed recordings) instead of being blocked by them,
# while their body still counts as a hit target for weapons.
func _ignore_players() -> void:
	for node in get_tree().get_nodes_in_group("player"):
		var player := node as PhysicsBody2D
		if player == null or _ignored_players.has(player):
			continue
		_ignored_players.append(player)
		add_collision_exception_with(player)
		player.add_collision_exception_with(self)

# Frozen enemies stay hittable (projectiles extend the freeze) but other enemies walk through them.
func _ignore_frozen_enemies() -> void:
	for i in range(_ignored_frozen_enemies.size() - 1, -1, -1):
		var other := _ignored_frozen_enemies[i]
		if is_instance_valid(other) and other.state == State.FROZEN and state != State.FROZEN:
			continue
		_ignored_frozen_enemies.remove_at(i)
		if is_instance_valid(other):
			remove_collision_exception_with(other)
			other.remove_collision_exception_with(self)
	if state == State.FROZEN:
		return
	for node in get_tree().get_nodes_in_group("enemy"):
		var other := node as Enemy
		if other == null or other == self or other.state != State.FROZEN or _ignored_frozen_enemies.has(other):
			continue
		_ignored_frozen_enemies.append(other)
		add_collision_exception_with(other)
		other.add_collision_exception_with(self)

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

func _flash_indicator(color: Color, flashes: int, duration: float) -> void:
	_stop_indicator()
	indicator.color = color
	_indicator_tween = create_tween()
	var half_period := duration / (flashes * 2.0)
	for _i in flashes:
		_indicator_tween.tween_callback(indicator.show)
		_indicator_tween.tween_interval(half_period)
		_indicator_tween.tween_callback(indicator.hide)
		_indicator_tween.tween_interval(half_period)
