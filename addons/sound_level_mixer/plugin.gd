@tool
extends EditorPlugin

const MixerPanel := preload("res://addons/sound_level_mixer/mixer_panel.gd")

var _panel: Control

func _enter_tree() -> void:
	_panel = MixerPanel.new()
	_panel.name = "SoundLevels"
	add_control_to_bottom_panel(_panel, "Sound Levels")

func _exit_tree() -> void:
	remove_control_from_bottom_panel(_panel)
	_panel.queue_free()
