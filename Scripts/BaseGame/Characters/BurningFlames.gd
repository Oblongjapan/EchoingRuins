extends Node2D
## Flickering flame tongues that cling to and rise off a character while they recover from a burn.

const TILE_SIZE := FireThrower.TILE_SIZE
const TILESET_TEXTURE := FireThrower.TILESET_TEXTURE
const HEAD_ATLAS_COORDS := FireThrower.HEAD_ATLAS_COORDS
const BODY_ATLAS_COORDS := FireThrower.BODY_ATLAS_COORDS
const FRAME_TIME := FireThrower.FIRE_FRAME_TIME
const FLAME_WIDTH := 5.0
const FLAME_HEIGHT := 6.0
const MAX_TONGUES := 4
const SPAWN_INTERVAL := 0.1

class Tongue:
	var base: Vector2
	var drift: Vector2
	var age := 0.0
	var life := 0.0
	var tile_count := 1
	var frame_offset := 0

var _half_size := Vector2(6.0, 8.0)
var _remaining := 0.0
var _spawn_elapsed := 0.0
var _animation_elapsed := 0.0
var _flame_step := 0
var _tongues: Array[Tongue] = []
var _smoke: CPUParticles2D

func _ready() -> void:
	_setup_smoke()
	set_process(_remaining > 0.0)

## Burns around a body that reaches `half_size` pixels from this node's origin.
func start(duration: float, half_size: Vector2) -> void:
	if duration <= 0.0:
		return
	_half_size = half_size
	_remaining = duration
	_spawn_elapsed = 0.0
	_animation_elapsed = 0.0
	_flame_step = 0
	_tongues.clear()
	for _index in 3:
		_spawn_tongue()
	_smoke.emitting = true
	set_process(true)
	queue_redraw()

func stop() -> void:
	_remaining = 0.0
	_tongues.clear()
	_smoke.emitting = false
	set_process(false)
	queue_redraw()

func _process(delta: float) -> void:
	_remaining -= delta
	if _remaining <= 0.0:
		stop()
		return
	for index in range(_tongues.size() - 1, -1, -1):
		var tongue := _tongues[index]
		tongue.age += delta
		if tongue.age >= tongue.life:
			_tongues.remove_at(index)
			continue
		tongue.base += tongue.drift * delta
	_animation_elapsed += delta
	while _animation_elapsed >= FRAME_TIME:
		_animation_elapsed -= FRAME_TIME
		_flame_step += 1
	if _tongues.size() < MAX_TONGUES:
		_spawn_elapsed += delta
		if _spawn_elapsed >= SPAWN_INTERVAL:
			_spawn_elapsed = 0.0
			_spawn_tongue()
	else:
		_spawn_elapsed = 0.0
	queue_redraw()

func _draw() -> void:
	for tongue in _tongues:
		var fade := tongue.age / tongue.life
		var tiles := maxi(1, ceili(tongue.tile_count * (1.0 - fade * 0.7)))
		var sway := sin(tongue.age * 20.0 + float(tongue.frame_offset)) * 1.5
		for tile in tiles:
			var frame := (_flame_step + tongue.frame_offset + tile) % 2
			var atlas := HEAD_ATLAS_COORDS[frame] if tile == tiles - 1 else BODY_ATLAS_COORDS[frame]
			var destination := Rect2(
				Vector2(tongue.base.x + sway - FLAME_WIDTH * 0.5, tongue.base.y - (tile + 1) * FLAME_HEIGHT).round(),
				Vector2(FLAME_WIDTH, FLAME_HEIGHT),
			)
			var source := Rect2(Vector2(atlas * TILE_SIZE), Vector2(TILE_SIZE, TILE_SIZE))
			draw_texture_rect_region(TILESET_TEXTURE, destination, source, Color(1.0, 1.0, 1.0, 1.0 - fade))

func _spawn_tongue() -> void:
	var tongue := Tongue.new()
	match randi_range(0, 3):
		0:
			tongue.base = Vector2(randf_range(-_half_size.x, _half_size.x), -_half_size.y)
		1:
			tongue.base = Vector2(_half_size.x, randf_range(-_half_size.y, _half_size.y))
		2:
			tongue.base = Vector2(randf_range(-_half_size.x, _half_size.x), _half_size.y)
		_:
			tongue.base = Vector2(-_half_size.x, randf_range(-_half_size.y, _half_size.y))
	tongue.drift = Vector2(randf_range(-4.0, 4.0), randf_range(-5.0, -1.0))
	tongue.life = randf_range(0.28, 0.48)
	tongue.tile_count = 1 if randf() < 0.8 else 2
	tongue.frame_offset = randi_range(0, 1)
	_tongues.append(tongue)

func _setup_smoke() -> void:
	_smoke = CPUParticles2D.new()
	_smoke.emitting = false
	_smoke.amount = 8
	_smoke.lifetime = 1.2
	_smoke.local_coords = false
	_smoke.z_index = 1
	_smoke.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	_smoke.emission_sphere_radius = 1.5
	_smoke.direction = Vector2.UP
	_smoke.spread = 25.0
	_smoke.initial_velocity_min = 4.0
	_smoke.initial_velocity_max = 10.0
	_smoke.gravity = Vector2(0.0, -6.0)
	_smoke.scale_amount_min = 1.5
	_smoke.scale_amount_max = 2.5
	var fade := Gradient.new()
	fade.set_color(0, Color(0.55, 0.55, 0.55, 0.8))
	fade.set_color(1, Color(0.25, 0.25, 0.25, 0.0))
	_smoke.color_ramp = fade
	add_child(_smoke)
