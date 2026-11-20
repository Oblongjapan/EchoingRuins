extends CanvasLayer
class_name ChapterReveal

@export var display_duration := 2.5

@onready var _title: Label = $Panel/Title
@onready var _hide_timer: Timer = $HideTimer

func _ready() -> void:
	hide()
	_hide_timer.timeout.connect(hide)

func show_chapter(chapter_title: String) -> void:
	if chapter_title.is_empty():
		push_warning("ChapterReveal cannot display an empty chapter title.")
		return
	_title.text = chapter_title
	show()
	_hide_timer.start(display_duration)
