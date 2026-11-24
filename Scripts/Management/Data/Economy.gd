extends Node
## Autoload "Economy": the shared COMPONENT totals used by every scene (Game, Management, ...).
## Keys match ManagementData.stock. Wisps are not tracked here. Totals are saved to disk on change.

signal changed(key: String, amount: int)

const KEYS := ["frames", "parts", "circuits", "ichor"]
const CAPS := {"frames": 99, "parts": 999, "circuits": 999, "ichor": 999}
const SAVE_PATH := "user://economy.cfg"
const SAVE_SECTION := "totals"

var _totals := {}
## Robot forms unlocked in Management Mode ("SCOUT", "WARRIOR", "GUARDIAN"). Kept for this run only, like the Management data.
var _forms_unlocked := {}
## Upgrade switches. Both stay on until the Upgrade System can unlock them (they will default to off then).
## Shift Cancel: actions started before a Shapeshift (Shield Toss, Slash Combo, Hammer Smash, Block Stance) keep playing out.
var shift_cancel_unlocked := true
## Shift Jump: Shapeshifting in the air out of the Scout gives an extra air jump.
var shift_jump_unlocked := true
var _save_queued := false


func _init() -> void:
	for key in KEYS:
		_totals[key] = 0


func _ready() -> void:
	_load()


func get_amount(key: String) -> int:
	return _totals[key]


func is_form_unlocked(form: String) -> bool:
	return _forms_unlocked.get(form, false)


func set_form_unlocked(form: String, unlocked: bool) -> void:
	_forms_unlocked[form] = unlocked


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
