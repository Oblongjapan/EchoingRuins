extends Node
## Persistent progress shared by the story systems and the platforming game.

const SAVE_PATH := "user://progress.cfg"

var continue_requested := false
# While on, nothing is written to the file: the run carries on in memory only (see suspend_writes).
var _writes_suspended := false


func has_save() -> bool:
	var config := ConfigFile.new()
	if not _load_config(config):
		return false
	return bool(config.get_value("game", "available", false))


## Stops updating the saved file for the rest of the session (or until resume_writes), so Continue after closing the
## game goes back to what was saved before. The Final Choice uses it: the ending the player picks isn't kept.
func suspend_writes() -> void:
	_writes_suspended = true


func resume_writes() -> void:
	_writes_suspended = false


func are_writes_suspended() -> bool:
	return _writes_suspended


func get_story_data() -> Dictionary:
	return _get_section("story")


func save_story_data(data: Dictionary) -> void:
	_save_section("story", data)


func get_game_data() -> Dictionary:
	return _get_section("game")


func save_game_data(data: Dictionary) -> void:
	var save_data := data.duplicate(true)
	save_data["available"] = true
	_save_section("game", save_data)


func clear_game_data() -> void:
	_writes_suspended = false
	var config := ConfigFile.new()
	if FileAccess.file_exists(SAVE_PATH) and not _load_config(config):
		return
	config.erase_section("game")
	_save_config(config)
	continue_requested = false


func request_continue() -> void:
	continue_requested = true


func consume_continue_request() -> bool:
	var requested := continue_requested
	continue_requested = false
	return requested


func _get_section(section: String) -> Dictionary:
	var config := ConfigFile.new()
	if not _load_config(config):
		return {}
	var data: Dictionary = {}
	for key in config.get_section_keys(section):
		data[key] = config.get_value(section, key)
	return data


func _save_section(section: String, data: Dictionary) -> void:
	var config := ConfigFile.new()
	if FileAccess.file_exists(SAVE_PATH) and not _load_config(config):
		return
	for key in data:
		config.set_value(section, key, data[key])
	_save_config(config)


func _load_config(config: ConfigFile) -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var error := config.load(SAVE_PATH)
	if error != OK:
		push_warning("ProgressSave: could not load %s (error %d)." % [SAVE_PATH, error])
		return false
	return true


func _save_config(config: ConfigFile) -> void:
	if _writes_suspended:
		return
	var error := config.save(SAVE_PATH)
	if error != OK:
		push_warning("ProgressSave: could not save %s (error %d)." % [SAVE_PATH, error])
