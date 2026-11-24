extends CanvasLayer

const ICON_CENTER := Vector2(12.0, 132.0)
const ICON_RADIUS := 7.0
const TICKS_PER_SECOND := 2
const SAMPLE_RATE := 22050

var _icon: Control
var _tick_player: AudioStreamPlayer
var _tick_streams: Array[AudioStreamWAV] = []
var _color := Color.RED
var _remaining := 1.0
var _last_frame := -1
var _tick_count := 0

func _ready() -> void:
	layer = 10
	visible = false
	_icon = Control.new()
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	_icon.draw.connect(_draw_icon)
	add_child(_icon)

	_tick_streams = [_make_tick(1800.0), _make_tick(1200.0)]
	_tick_player = AudioStreamPlayer.new()
	_tick_player.bus = &"SFX"
	add_child(_tick_player)

func start(color: Color) -> void:
	_color = Color(color, 1.0)
	_remaining = 1.0
	_last_frame = -1
	_tick_count = 0
	visible = true
	_icon.queue_redraw()

func stop() -> void:
	visible = false

# Call every physics frame while recording; ticks fire on the first frame and then every half second.
func update_progress(frame: int, max_frames: int) -> void:
	if frame == _last_frame:
		return
	_last_frame = frame
	_remaining = 1.0 - clampf(float(frame) / float(max_frames), 0.0, 1.0)
	var frames_per_tick := maxi(Engine.physics_ticks_per_second / TICKS_PER_SECOND, 1)
	if frame % frames_per_tick == 0:
		_tick_player.stream = _tick_streams[_tick_count % 2]
		_tick_player.play()
		_tick_count += 1
	_icon.queue_redraw()

func _draw_icon() -> void:
	_icon.draw_circle(ICON_CENTER, ICON_RADIUS + 1.0, Color(0.0, 0.0, 0.0, 0.7))
	_icon.draw_arc(ICON_CENTER, ICON_RADIUS - 1.0, -PI / 2.0, -PI / 2.0 + TAU * _remaining, 32, _color, 2.0)
	# Clock hand sweeping as time runs out.
	var angle := -PI / 2.0 + TAU * (1.0 - _remaining)
	_icon.draw_line(ICON_CENTER, ICON_CENTER + Vector2.from_angle(angle) * (ICON_RADIUS - 3.0), Color.WHITE, 1.0)
	_icon.draw_circle(ICON_CENTER, 1.0, Color.WHITE)

func _make_tick(frequency: float) -> AudioStreamWAV:
	var sample_count := int(SAMPLE_RATE * 0.05)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i in sample_count:
		var t := float(i) / SAMPLE_RATE
		var envelope := exp(-t * 90.0)
		var sample := (sin(TAU * frequency * t) * 0.6 + randf_range(-0.3, 0.3)) * envelope
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = data
	return stream
