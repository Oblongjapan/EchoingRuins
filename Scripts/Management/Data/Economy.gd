extends Node
## Autoload "Economy": the shared COMPONENT totals used by every scene (Game, Management, ...).
## Keys match ManagementData.stock. Wisps are not tracked here. Totals are saved to disk on change.

signal changed(key: String, amount: int)
## Emitted when Collectibles, Workers or the story's Robot Forms change. GlobalTriggers listen to it.
signal story_changed

const KEYS := ["frames", "parts", "circuits", "ichor"]
const CAPS := {"frames": 99, "parts": 999, "circuits": 999, "ichor": 999}
## Robot Forms the story unlocks. The + forms are the ones that unlock the directional Action and Special.
const STORY_FORMS := ["SCOUT", "WARRIOR", "GUARDIAN", "WARRIOR_PLUS", "GUARDIAN_PLUS"]
const FORM_WARRIOR_PLUS := "WARRIOR_PLUS"
const FORM_GUARDIAN_PLUS := "GUARDIAN_PLUS"
const UPGRADE_MILESTONES := [1, 2, 10, 20, 25]
## What the whole game holds: 30 Collectibles (the last lore milestone) and 6 Generic robots that free 5 Workers each.
const MAX_COLLECTIBLES := 30
const MAX_WORKERS := 30
## The Artifact types the Discoveries menu shows.
const ARTIFACT_TYPES := [1, 2, 3, 4, 5, 6, 7]
const LORE_UNLOCK_MILESTONES := {
	4: &"LoreUnlock1",
	6: &"LoreUnlock2",
	8: &"LoreUnlock3",
	12: &"LoreUnlock4",
	15: &"LoreUnlock5",
	18: &"LoreUnlock6",
	23: &"LoreUnlock7",
	27: &"LoreUnlock8",
	28: &"LoreUnlock9",
	30: &"LoreUnlock10",
}
const SAVE_PATH := "user://economy.cfg"
const SAVE_SECTION := "totals"

var _totals := {}
## Robot forms unlocked in Management Mode ("SCOUT", "WARRIOR", "GUARDIAN"). Kept for this run only, like the Management data.
var _forms_unlocked := {}
## The story's progress for this run: Collectibles gathered, Workers freed (the Generic UnlockWorker stations) and the
## Robot Forms unlocked in the platforming game (see STORY_FORMS).
var collectibles_gathered := 0
var workers_unlocked := 0
var _story_forms := {}
var _lore_unlocks: Dictionary = {}
var _collected_types: Dictionary = {}
## Upgrade switches. Both stay on until the Upgrade System can unlock them (they will default to off then).
## Shift Cancel: actions started before a Shapeshift (Shield Toss, Slash Combo, Hammer Smash, Block Stance) keep playing out.
var shift_cancel_unlocked := true
## Shift Jump: Shapeshifting in the air out of the Scout gives an extra air jump.
var shift_jump_unlocked := false
var scout_drop_through_unlocked := false
var scout_angled_shot_unlocked := false
var warrior_rocket_jump_unlocked := false
var guardian_angled_toss_unlocked := false
var _save_queued := false


func _init() -> void:
	for key in KEYS:
		_totals[key] = 0


func _ready() -> void:
	_load()
	_load_story_progress()


func get_amount(key: String) -> int:
	return _totals[key]


func is_form_unlocked(form: String) -> bool:
	return _forms_unlocked.get(form, false)


func set_form_unlocked(form: String, unlocked: bool) -> void:
	_forms_unlocked[form] = unlocked


func add_collectible(artifact_type := 0) -> void:
	collectibles_gathered += 1
	if artifact_type in ARTIFACT_TYPES:
		_collected_types[artifact_type] = true
	for milestone: int in LORE_UNLOCK_MILESTONES:
		if collectibles_gathered >= milestone:
			_lore_unlocks[LORE_UNLOCK_MILESTONES[milestone]] = true
	_refresh_track_upgrades()
	_save_story_progress()
	story_changed.emit()


## Whether an Artifact of type 1 to 7 (Collectible.ArtifactVersion) was ever gathered.
func has_collected_type(artifact_type: int) -> bool:
	return _collected_types.get(artifact_type, false)


func is_lore_unlocked(lore_unlock: StringName) -> bool:
	return _lore_unlocks.get(lore_unlock, false)


func add_worker(amount: int) -> void:
	workers_unlocked += maxi(amount, 0)
	_save_story_progress()
	story_changed.emit()


func is_story_form_unlocked(form: String) -> bool:
	return _story_forms.get(form, false)


## Debug: every Collectible gathered (and the upgrades and lore they unlock), every Worker freed and every Robot Form
## unlocked, as if the whole game had been played.
func unlock_everything() -> void:
	collectibles_gathered = MAX_COLLECTIBLES
	workers_unlocked = MAX_WORKERS
	for form: String in STORY_FORMS:
		_story_forms[form] = true
	for milestone: int in LORE_UNLOCK_MILESTONES:
		_lore_unlocks[LORE_UNLOCK_MILESTONES[milestone]] = true
	for artifact_type: int in ARTIFACT_TYPES:
		_collected_types[artifact_type] = true
	for form: String in ["SCOUT", "WARRIOR", "GUARDIAN"]:
		set_form_unlocked(form, true)
	_refresh_track_upgrades()
	_save_story_progress()
	story_changed.emit()


func set_story_form_unlocked(form: String, unlocked := true) -> void:
	if is_story_form_unlocked(form) == unlocked:
		return
	_story_forms[form] = unlocked
	_save_story_progress()
	story_changed.emit()


## Starts the story's progress over (a New Game). The currency totals aren't touched.
func reset_story_progress() -> void:
	collectibles_gathered = 0
	workers_unlocked = 0
	_story_forms.clear()
	_lore_unlocks.clear()
	_collected_types.clear()
	_refresh_track_upgrades()
	_save_story_progress()
	story_changed.emit()


## Replaces the story progress with the saved file again, for a Continue after progress that wasn't saved.
func reload_story_progress() -> void:
	_story_forms.clear()
	_lore_unlocks.clear()
	_collected_types.clear()
	_load_story_progress()
	story_changed.emit()


func _refresh_track_upgrades() -> void:
	scout_drop_through_unlocked = collectibles_gathered >= 1
	scout_angled_shot_unlocked = collectibles_gathered >= 2
	shift_jump_unlocked = collectibles_gathered >= 10
	warrior_rocket_jump_unlocked = collectibles_gathered >= 20
	guardian_angled_toss_unlocked = collectibles_gathered >= 25


func _load_story_progress() -> void:
	var data := ProgressSave.get_story_data()
	collectibles_gathered = maxi(0, int(data.get("collectibles", 0)))
	workers_unlocked = maxi(0, int(data.get("workers", 0)))
	for form: String in data.get("robot_forms", []):
		_story_forms[form] = true
	for lore_unlock: String in data.get("lore_unlocks", []):
		_lore_unlocks[StringName(lore_unlock)] = true
	for artifact_type in data.get("artifact_types", []):
		_collected_types[int(artifact_type)] = true
	for milestone: int in LORE_UNLOCK_MILESTONES:
		if collectibles_gathered >= milestone:
			_lore_unlocks[LORE_UNLOCK_MILESTONES[milestone]] = true
	_refresh_track_upgrades()


func _save_story_progress() -> void:
	var robot_forms: Array[String] = []
	for form: String in _story_forms:
		if _story_forms[form]:
			robot_forms.append(form)
	var lore_unlocks: Array[String] = []
	for lore_unlock: StringName in _lore_unlocks:
		lore_unlocks.append(str(lore_unlock))
	var artifact_types: Array[int] = []
	for artifact_type: int in _collected_types:
		artifact_types.append(artifact_type)
	ProgressSave.save_story_data({
		"collectibles": collectibles_gathered,
		"workers": workers_unlocked,
		"robot_forms": robot_forms,
		"lore_unlocks": lore_unlocks,
		"artifact_types": artifact_types,
	})


## Returns how much was actually added (less than amount if the cap was hit).
func add(key: String, amount: int) -> int:
	var before: int = _totals[key]
	set_amount(key, before + amount)
	return _totals[key] - before


func set_amount(key: String, amount: int) -> void:
	var clamped := clampi(amount, 0, CAPS[key])
	if _totals[key] == clamped:
		return
	_totals[key] = clamped
	changed.emit(key, clamped)
	_queue_save()


func can_afford(cost: Dictionary) -> bool:
	for key in KEYS:
		if _totals[key] < int(cost.get(key, 0)):
			return false
	return true


func spend(cost: Dictionary) -> bool:
	if not can_afford(cost):
		return false
	for key in KEYS:
		add(key, -int(cost.get(key, 0)))
	return true


func reset() -> void:
	_forms_unlocked.clear()
	for key in KEYS:
		set_amount(key, 0)


func _queue_save() -> void:
	if _save_queued:
		return
	_save_queued = true
	_save.call_deferred()


func _save() -> void:
	_save_queued = false
	var config := ConfigFile.new()
	for key in KEYS:
		config.set_value(SAVE_SECTION, key, _totals[key])
	var error := config.save(SAVE_PATH)
	if error != OK:
		push_warning("Economy: could not save %s (error %d)." % [SAVE_PATH, error])


func _load() -> void:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return
	for key in KEYS:
		set_amount(key, int(config.get_value(SAVE_SECTION, key, 0)))
	_save_queued = false
