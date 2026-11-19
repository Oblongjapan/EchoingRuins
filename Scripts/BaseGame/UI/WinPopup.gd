extends CanvasLayer
## The message shown when the final boss is beaten. It keeps working while the game is paused and
## emits `dismissed` when the player presses its button.

signal dismissed

const MESSAGE := "You Win. The End. Thanks for Playing."
const MESSAGE_WIDTH := 112.0

func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.75)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 6)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	margin.add_child(box)

	var label := Label.new()
	label.text = MESSAGE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = MESSAGE_WIDTH
	box.add_child(label)

	var button := Button.new()
	button.text = "OK"
	button.pressed.connect(func() -> void: dismissed.emit())
	box.add_child(button)
	button.grab_focus()
