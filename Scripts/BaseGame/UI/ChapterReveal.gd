extends CanvasLayer
class_name ChapterReveal

signal message_finished

## Every ChapterReveal is in this group so a DialogueBox or TutorialExplainer can dismiss the headers that are still up.
const GROUP := &"chapter_reveal"

@export var display_duration := 2.5

@onready var _title: Label = $Panel/Title
@onready var _hide_timer: Timer = $HideTimer

func _ready() -> void:
	add_to_group(GROUP)
	hide()
	_hide_timer.timeout.connect(_on_hide_timer_timeout)

func show_chapter(chapter_title: String) -> void:
	if chapter_title.is_empty():
		push_warning("ChapterReveal cannot display an empty chapter title.")
		return
	_title.text = chapter_title
	show()
	_hide_timer.start(display_duration)


func wait_until_finished() -> void:
	if visible:
		await message_finished


## Hides the header now instead of when its time runs out.
func dismiss() -> void:
	if not visible:
		return
	_hide_timer.stop()
	_on_hide_timer_timeout()


## Dismisses every header that is showing, for a text box that is about to appear.
static func dismiss_all(tree: SceneTree) -> void:
	tree.call_group(GROUP, "dismiss")


func _on_hide_timer_timeout() -> void:
	hide()
	message_finished.emit()
