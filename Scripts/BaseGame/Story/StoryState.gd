extends Node
## Autoload "Story": the Link IDs that are switched on, which StoryTriggers have already played and whether the Quick
## Travel button has been unlocked. Everything lasts for the run; a New Game calls reset().
##
## Link IDs 1-69 are reserved for Level Design triggers. Link IDs 70-99 are for the story. Turning an ID on or off
## also notifies every Door, FireThrower, Updraft, StoryTrigger... in the "switch_link_<id>" group, as a Switch would.

signal link_changed(link_id: int, active: bool)

const LEVEL_LINK_MAX := 69
const STORY_LINK_MIN := 70
const STORY_LINK_MAX := 99

# Story Link IDs.
const LINK_FIRST_COLLECTIBLE := 70
const LINK_SECOND_COLLECTIBLE := 71
const LINK_SCOUT_UNLOCKED := 72
const LINK_WARRIOR_UNLOCKED := 73
const LINK_WARRIOR_PLUS_UNLOCKED := 74
const LINK_GUARDIAN_UNLOCKED := 75
const LINK_GUARDIAN_PLUS_UNLOCKED := 76
const LINK_MULTI_ENDING_CUTSCENE := 77
const LINK_MULTI_ENDING_DETAILS := 78
const LINK_FINAL_CHOICE_READY := 79
const LINK_CONFRONT := 80
const LINK_BETTER_WAY := 81

## The Quick Travel button of the pause menu only shows once this is on.
var quick_travel_unlocked := false:
	set(value):
		if quick_travel_unlocked == value:
			return
		quick_travel_unlocked = value
		_save_progress()

var _active_links := {}
var _played_triggers := {}
var _persistent_switch_links := {}
var _unlocked_stations := {}
var _defeated_bosses := {}
var _collected_artifacts := {}
var _used_key_objects := {}
var _revealed_chapters := {}


func _ready() -> void:
	_load_progress()


## Replaces what the run knows with the saved file again, for a Continue after progress that wasn't saved (see
## ProgressSave.suspend_writes).
func reload_from_save() -> void:
	_active_links.clear()
	_played_triggers.clear()
	_persistent_switch_links.clear()
	_unlocked_stations.clear()
	_defeated_bosses.clear()
	_collected_artifacts.clear()
	_used_key_objects.clear()
	_revealed_chapters.clear()
	_load_progress()


func _load_progress() -> void:
	var data := ProgressSave.get_story_data()
	for link_id: int in data.get("active_links", []):
		_active_links[link_id] = true
	for key: String in data.get("played_triggers", []):
		_played_triggers[key] = true
	for link_id: String in data.get("switch_links", {}).keys():
		_persistent_switch_links[StringName(link_id)] = bool(data["switch_links"][link_id])
	for key: String in data.get("unlocked_stations", []):
		_unlocked_stations[key] = true
	for key: String in data.get("defeated_bosses", []):
		_defeated_bosses[key] = true
	for key: String in data.get("collected_artifacts", []):
		_collected_artifacts[key] = true
	for key: String in data.get("used_key_objects", []):
		_used_key_objects[key] = true
	for key: String in data.get("revealed_chapters", []):
		_revealed_chapters[key] = true
	quick_travel_unlocked = bool(data.get("quick_travel_unlocked", false))


## A Link ID of 0 means "no Link ID" and always counts as active.
func is_link_active(link_id: int) -> bool:
	return link_id <= 0 or _active_links.has(link_id)


func set_link(link_id: int, active := true) -> void:
	if link_id <= 0 or _active_links.has(link_id) == active:
		return
	if active:
		_active_links[link_id] = true
	else:
		_active_links.erase(link_id)
	for target in get_tree().get_nodes_in_group(Door.LINK_GROUP_PREFIX + str(link_id)):
		target.set_switch_pressed(active)
	link_changed.emit(link_id, active)
	_save_progress()


func has_trigger_played(key: String) -> bool:
	return _played_triggers.has(key)


func mark_trigger_played(key: String) -> void:
	if _played_triggers.has(key):
		return
	_played_triggers[key] = true
	_save_progress()


func set_switch_link_state(link_id: StringName, active: bool) -> void:
	if link_id == &"" or _persistent_switch_links.get(link_id) == active:
		return
	_persistent_switch_links[link_id] = active
	_save_progress()


func has_switch_link_state(link_id: StringName) -> bool:
	return _persistent_switch_links.has(link_id)


func is_switch_link_active(link_id: StringName) -> bool:
	return bool(_persistent_switch_links.get(link_id, false))


func has_station_unlocked(key: String) -> bool:
	return _unlocked_stations.has(key)


func mark_station_unlocked(key: String) -> void:
	if _unlocked_stations.has(key):
		return
	_unlocked_stations[key] = true
	_save_progress()


func has_boss_been_defeated(key: String) -> bool:
	return _defeated_bosses.has(key)


func mark_boss_defeated(key: String) -> void:
	if _defeated_bosses.has(key):
		return
	_defeated_bosses[key] = true
	_save_progress()


func has_artifact_collected(key: String) -> bool:
	return _collected_artifacts.has(key)


func mark_artifact_collected(key: String) -> void:
	if _collected_artifacts.has(key):
		return
	_collected_artifacts[key] = true
	_save_progress()


func has_key_object_used(key: String) -> bool:
	return _used_key_objects.has(key)


## Remembers that a KeyDoor was opened, and the Carryable that opened it, so neither comes back after Continue.
func mark_key_object_used(key: String) -> void:
	if _used_key_objects.has(key):
		return
	_used_key_objects[key] = true
	_save_progress()


func has_chapter_revealed(key: String) -> bool:
	return _revealed_chapters.has(key)


func mark_chapter_revealed(key: String) -> void:
	if _revealed_chapters.has(key):
		return
	_revealed_chapters[key] = true
	_save_progress()


func restore_active_links() -> void:
	for link_id: int in _active_links:
		for target in get_tree().get_nodes_in_group(Door.LINK_GROUP_PREFIX + str(link_id)):
			target.set_switch_pressed(true)


func reset() -> void:
	_active_links.clear()
	_played_triggers.clear()
	_persistent_switch_links.clear()
	_unlocked_stations.clear()
	_defeated_bosses.clear()
	_collected_artifacts.clear()
	_used_key_objects.clear()
	_revealed_chapters.clear()
	quick_travel_unlocked = false
	Economy.reset_story_progress()
	_save_progress()


func _save_progress() -> void:
	var active_links: Array[int] = []
	for link_id: int in _active_links:
		active_links.append(link_id)
	var played_triggers: Array[String] = []
	for key: String in _played_triggers:
		played_triggers.append(key)
	var switch_links: Dictionary = {}
	for link_id: StringName in _persistent_switch_links:
		switch_links[str(link_id)] = _persistent_switch_links[link_id]
	var unlocked_stations: Array[String] = []
	for key: String in _unlocked_stations:
		unlocked_stations.append(key)
	var defeated_bosses: Array[String] = []
	for key: String in _defeated_bosses:
		defeated_bosses.append(key)
	var collected_artifacts: Array[String] = []
	for key: String in _collected_artifacts:
		collected_artifacts.append(key)
	var used_key_objects: Array[String] = []
	for key: String in _used_key_objects:
		used_key_objects.append(key)
	var revealed_chapters: Array[String] = []
	for key: String in _revealed_chapters:
		revealed_chapters.append(key)
	ProgressSave.save_story_data({
		"active_links": active_links,
		"played_triggers": played_triggers,
		"switch_links": switch_links,
		"unlocked_stations": unlocked_stations,
		"defeated_bosses": defeated_bosses,
		"collected_artifacts": collected_artifacts,
		"used_key_objects": used_key_objects,
		"revealed_chapters": revealed_chapters,
		"quick_travel_unlocked": quick_travel_unlocked,
	})
