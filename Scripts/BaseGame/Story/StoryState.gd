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
var quick_travel_unlocked := false

var _active_links := {}
var _played_triggers := {}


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


func has_trigger_played(key: String) -> bool:
	return _played_triggers.has(key)


func mark_trigger_played(key: String) -> void:
	_played_triggers[key] = true


func reset() -> void:
	_active_links.clear()
	_played_triggers.clear()
	quick_travel_unlocked = false
	Economy.reset_story_progress()
