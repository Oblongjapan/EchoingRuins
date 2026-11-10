extends Control
## One pixel-art heart. GameHud toggles `filled` and visibility.

const PIXELS: Array[String] = [
	".##.##.",
	"#######",
	"#######",
	".#####.",
	"..###..",
	"...#...",
]
const FILLED_COLOR := Color(0.85, 0.08, 0.16)
const EMPTY_COLOR := Color(0.24, 0.20, 0.25)
const SHADOW_COLOR := Color(0.12, 0.06, 0.10)
const SHINE_COLOR := Color(1.0, 0.45, 0.50)

@export var filled := true:
	set(value):
		filled = value
		queue_redraw()


func _draw() -> void:
	_draw_pixels(Vector2(0.0, 1.0), SHADOW_COLOR)
	_draw_pixels(Vector2.ZERO, FILLED_COLOR if filled else EMPTY_COLOR)
	if filled:
		draw_rect(Rect2(2.0, 1.0, 1.0, 1.0), SHINE_COLOR)
		draw_rect(Rect2(4.0, 1.0, 1.0, 1.0), SHINE_COLOR)


func _draw_pixels(origin: Vector2, color: Color) -> void:
	for row in PIXELS.size():
		for column in PIXELS[row].length():
			if PIXELS[row][column] == "#":
				draw_rect(Rect2(origin + Vector2(column, row), Vector2.ONE), color)
