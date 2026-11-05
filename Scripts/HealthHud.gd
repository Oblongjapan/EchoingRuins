extends CanvasLayer
class_name HealthHud

const HEART_PIXELS: Array[String] = [
	".##.##.",
	"#######",
	"#######",
	".#####.",
	"..###..",
	"...#...",
]
const HEART_SPACING := 10.0

var _health := 2
var _maximum_health := 2
var _draw_control: Control

func _ready() -> void:
	layer = 5
	_draw_control = Control.new()
	_draw_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw_control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_draw_control.draw.connect(_draw_hearts)
	add_child(_draw_control)

func set_health(current_health: int, maximum_health: int) -> void:
	_health = clampi(current_health, 0, maximum_health)
	_maximum_health = maximum_health
	if is_instance_valid(_draw_control):
		_draw_control.queue_redraw()

func _draw_hearts() -> void:
	var y := get_viewport().get_visible_rect().size.y - 11.0
	for heart_index in _maximum_health:
		var origin := Vector2(4.0 + heart_index * HEART_SPACING, y)
		var color := Color(0.85, 0.08, 0.16) if heart_index < _health else Color(0.24, 0.20, 0.25)
		_draw_heart(origin + Vector2(0.0, 1.0), Color(0.12, 0.06, 0.10))
		_draw_heart(origin, color)
		if heart_index < _health:
			_draw_control.draw_rect(Rect2(origin + Vector2(2.0, 1.0), Vector2.ONE), Color(1.0, 0.45, 0.50))
			_draw_control.draw_rect(Rect2(origin + Vector2(4.0, 1.0), Vector2.ONE), Color(1.0, 0.45, 0.50))

func _draw_heart(origin: Vector2, color: Color) -> void:
	for row in HEART_PIXELS.size():
		for column in HEART_PIXELS[row].length():
			if HEART_PIXELS[row][column] == "#":
				_draw_control.draw_rect(
					Rect2(origin + Vector2(column, row), Vector2.ONE),
					color,
				)
