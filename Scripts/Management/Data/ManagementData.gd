extends RefCounted
## Rules and state for Management Mode. Holds no nodes, so it can be used or tested on its own.

const TECH := 0
const SALVAGE := 1
const CONSTRUCT := 2
const NURSERY := 3
const TASKS := [TECH, SALVAGE, CONSTRUCT, NURSERY]

## Full names are used in the header label of each Task, short names in button labels.
const TASK_NAMES := ["TECH LAB", "SALVAGE SITE", "CONSTRUCTION", "WISP NURSERY"]
const TASK_SHORT_NAMES := ["TECH LAB", "SALVAGE", "CONSTRUCT", "NURSERY"]

const FORMS := ["SCOUT", "WARRIOR", "GUARDIAN"]
## Task on which workers of a robot form get the synergy bonus.
const FORM_SYNERGY := {"SCOUT": SALVAGE, "WARRIOR": CONSTRUCT, "GUARDIAN": NURSERY}
const GENERIC_WORKER := "GENERIC"

const MAX_LEVEL := 3
const WORKFORCE_BY_LEVEL := [0, 5, 7, 10]
const SYNERGY_MULTIPLIER := 1.5
const EFFORT_TICK_SECONDS := 5.0
const EFFORT_PER_WORKER_PER_TICK := 1.0
## Each Task gets a random amount in this range, times its effort multiplier, when a Chapter after the first is completed.
const CHAPTER_EFFORT_MIN := 250
const CHAPTER_EFFORT_MAX := 500
## Level 3 Tasks pay this fraction of EFFORT and COMPONENT costs (rounded up).
const LEVEL_3_DISCOUNT := 0.75

const EFFORT_CAP := 9999
const STOCK_CAPS := {"wisps": 99, "frames": 99, "parts": 999, "circuits": 999, "ichor": 999}
const WORKER_CAP := 99
## No more Robots can be Shaped once the total population (including the reserve) reaches this.
const MAX_SHAPED_POPULATION := 40
const FORM_CAP := 9
const DISCOUNTED_KEYS := ["effort", "parts", "circuits", "ichor"]

const OWNED := 0
const AVAILABLE := 1
const NEEDS_TECH_LEVEL := 2
const NEEDS_FORM := 3

const BASE_EFFORT_COST := 99
## EFFORT given to every Task when Chapter 2 begins.
const STARTING_EFFORT := 99
const SPAWN_COST := {"effort": 99}
const DISCOVER_COST := {"effort": 99}
const GATHER_COST := {"effort": 99}
const SHAPE_COSTS := {
	"SCOUT": {"effort": 99, "parts": 9, "circuits": 9, "wisps": 1, "frames": 1},
	"WARRIOR": {"effort": 99, "parts": 9, "ichor": 9, "wisps": 1, "frames": 1},
	"GUARDIAN": {"effort": 99, "circuits": 9, "ichor": 9, "wisps": 1, "frames": 1},
}

## Components used by each robot form's upgrades, at amounts FORM_UPGRADE_AMOUNTS[tier - 1].
const FORM_UPGRADE_COMPONENTS := {
	"SCOUT": ["parts", "circuits"],
	"WARRIOR": ["parts", "ichor"],
	"GUARDIAN": ["circuits", "ichor"],
}
const FORM_UPGRADE_AMOUNTS := [10, 25, 50]
const GENERAL_AMOUNTS := [10, 25, 50, 99]

const DISCOVER_STRINGS := [
	"First lore drop details. 150 characters max with current font and sizing.",
	"Second lore drop details. 150 characters max with current font and sizing.",
	"Third lore drop details. Still 150 max",
	"Fourth placeholder you know what.",
	"5 GOLDEN RINGS!",
	"6th lore dump.",
	"Lucky number 7",
	"She ATE that. As in 8.",
	"Eaten by 7. RIP. The product was still less than 150 characters.",
	"Last part of the story needed to allow the GOOD ending.",
]

## Index 0 is GATHER_RESULT_1.
const GATHER_RESULTS := [
	{"parts": 10, "circuits": 0},
	{"parts": 0, "circuits": 10},
	{"parts": 25, "circuits": 0},
	{"parts": 0, "circuits": 25},
	{"parts": 5, "circuits": 5},
	{"parts": 15, "circuits": 15},
	{"parts": 10, "circuits": 25},
	{"parts": 25, "circuits": 10},
	{"parts": 25, "circuits": 25},
]

const MAJ_REQUIRED_WORKERS := 30

const CHAPTERS := [
	{
		"title": "Chapter 1: First Encounter",
		"strings": [
			"The Alien unlocked Scout Form and 4 Worker Robots, before retreating from the awoken foes.",
			"The Alien gathered 30 FRAME PARTS, and 30 CIRCUITS",
			"The Alien slew no foes, gathering 0 ICHOR.",
		],
		"rewards": {"workers": 4, "form": "SCOUT", "frames": 0, "parts": 30, "circuits": 30, "ichor": 0},
	},
	{
		"title": "Chapter 2: Warrior's Path",
		"strings": [
			"The Alien unlocked Warrior Form, and defeated the first Boss.",
			"The Alien gathered 8 ROBOT FRAMES, 100 FRAME PARTS, and 100 CIRCUITS",
			"The Alien slew 15 foes, gathering 200 ICHOR.",
		],
		"rewards": {"form": "WARRIOR", "frames": 8, "parts": 100, "circuits": 100, "ichor": 200},
	},
	{
		"title": "Chapter 3: Guardian's Voyage",
		"strings": [
			"The Alien unlocked Guardian Form, and defeated the second Boss.",
			"The Alien gathered 8 ROBOT FRAMES, 200 FRAME PARTS, and 200 CIRCUITS",
			"The Alien slew 25 foes, gathering 300 ICHOR.",
		],
		"rewards": {"form": "GUARDIAN", "frames": 8, "parts": 200, "circuits": 200, "ichor": 300},
	},
	{
		"title": "Chapter 4: Warrior's Reflections",
		"strings": [
			"The Alien further explores newly unlocked areas of the Warrior's Path section of the map.",
			"The Alien gathered 12 ROBOT FRAMES, 300 FRAME PARTS, and 300 CIRCUITS",
			"The Alien slew 30 foes, gathering 500 ICHOR.",
		],
		"rewards": {"frames": 12, "parts": 300, "circuits": 300, "ichor": 500},
	},
	{
		"title": "Chapter 5: Guardian's Reparations",
		"strings": [
			"The Alien further explores newly unlocked areas of the Guardian's Voyage section of the map.",
			"The Alien gathered 5 ROBOT FRAMES, 300 FRAME PARTS, and 300 CIRCUITS",
			"The Alien slew 30 foes, gathering 500 ICHOR.",
		],
		"rewards": {"frames": 5, "parts": 300, "circuits": 300, "ichor": 500},
	},
	{
		"title": "Chapter 6: Maj's Judgment",
		"strings": [
			"The Alien explored all corners of the Ruins to find enought Robot Frames. 30 Shaped Workers are required to Progress.",
			"The Alien gathered 5 ROBOT FRAMES, 300 FRAME PARTS, and 300 CIRCUITS",
			"The Alien slew 30 foes, gathering 500 ICHOR.",
		],
		"rewards": {"frames": 5, "parts": 300, "circuits": 300, "ichor": 500},
		"success_strings": [
			"The Alien confronted MAJ and ended the game with 1 of 3 alternate endings.",
			"Thanks For Playing",
			"Restarting at Chapter 1",
		],
	},
]

var stock := {}
## Shared Economy autoload. When linked, frames/parts/circuits/ichor mirror its totals. Clones stay unlinked.
var _economy: Node
var effort: Array = []
var levels: Array = []
var workers: Array = []
## Shaped Robots waiting for a Task with room. They are assigned when a BUILD adds Workforce space.
var reserve: Array = []
var owned := {}
var forms_unlocked := {}
var discovered_count := 0
var chapter_index := 0
var _tick_timer := 0.0


func _init() -> void:
	reset()


func reset() -> void:
	stock = {"wisps": 0, "frames": 0, "parts": 0, "circuits": 0, "ichor": 0}
	effort = [0.0, 0.0, 0.0, 0.0]
	levels = [1, 1, 1, 1]
	workers = [[], [], [], []]
	reserve = []
	owned = {}
	forms_unlocked = {"SCOUT": false, "WARRIOR": false, "GUARDIAN": false}
	discovered_count = 0
	chapter_index = 0
	_tick_timer = 0.0
	_push_all_to_economy()


## Makes frames/parts/circuits/ichor read from and write to the shared Economy totals.
func link_economy(economy: Node) -> void:
	_economy = economy
	for key in economy.KEYS:
		stock[key] = economy.get_amount(key)
	for form in forms_unlocked:
		forms_unlocked[form] = economy.is_form_unlocked(form)
	economy.changed.connect(_on_economy_changed)


func _on_economy_changed(key: String, amount: int) -> void:
	stock[key] = amount


func _push_all_to_economy() -> void:
	if _economy == null:
		return
	for key in _economy.KEYS:
		_economy.set_amount(key, stock[key])
	for form in forms_unlocked:
		_economy.set_form_unlocked(form, forms_unlocked[form])


## Independent copy, used by the Auto Manager to plan purchases without touching the real state.
func clone():
	var copy = get_script().new()
	copy.stock = stock.duplicate()
	copy.effort = effort.duplicate()
	copy.levels = levels.duplicate()
	copy.workers = workers.duplicate(true)
	copy.reserve = reserve.duplicate()
	copy.owned = owned.duplicate()
	copy.forms_unlocked = forms_unlocked.duplicate()
	copy.discovered_count = discovered_count
	copy.chapter_index = chapter_index
	return copy


# --- Workforce and EFFORT ---

func tick(delta: float) -> void:
	_tick_timer += delta
	while _tick_timer >= EFFORT_TICK_SECONDS:
		_tick_timer -= EFFORT_TICK_SECONDS
		for task in TASKS:
			add_effort(task, effort_multiplier(task) * EFFORT_PER_WORKER_PER_TICK)


func add_effort(task: int, amount: float) -> void:
	effort[task] = clampf(effort[task] + amount, 0.0, float(EFFORT_CAP))


func effort_multiplier(task: int) -> float:
	var total := 0.0
	for form in workers[task]:
		total += SYNERGY_MULTIPLIER if FORM_SYNERGY.get(form, -1) == task else 1.0
	return total


func effort_of(task: int) -> int:
	return int(effort[task])


func level_of(task: int) -> int:
	return levels[task]


func max_workforce(task: int) -> int:
	return WORKFORCE_BY_LEVEL[levels[task]]


func worker_count(task: int) -> int:
	return workers[task].size()


func total_workers() -> int:
	var total := 0
	for task in TASKS:
		total += workers[task].size()
	return total + reserve.size()


## Robots that are part of the population but not yet working a Task.
func add_to_reserve(form: String) -> void:
	reserve.append(form)


## Moves reserve Robots into a Task that has gained room, those with synergy for it first.
func fill_from_reserve(task: int) -> void:
	var ordered: Array = []
	for form in reserve:
		if FORM_SYNERGY.get(form, -1) == task:
			ordered.append(form)
	for form in reserve:
		if FORM_SYNERGY.get(form, -1) != task:
			ordered.append(form)
	for form in ordered:
		if not has_free_slot(task):
			break
		workers[task].append(form)
		reserve.erase(form)


func has_free_slot(task: int) -> bool:
	return worker_count(task) < max_workforce(task)


func any_free_slot() -> bool:
	for task in TASKS:
		if has_free_slot(task):
			return true
	return false


func add_worker(task: int, form: String) -> bool:
	if not has_free_slot(task) or total_workers() >= WORKER_CAP:
		return false
	workers[task].append(form)
	return true


func forms_count() -> int:
	var count := 0
	for form in FORMS:
		if forms_unlocked[form]:
			count += 1
	return mini(count, FORM_CAP)


# --- Costs ---

func add_stock(key: String, amount: int) -> void:
	stock[key] = clampi(stock[key] + amount, 0, STOCK_CAPS[key])
	if _economy != null and key in _economy.KEYS:
		_economy.set_amount(key, stock[key])


## Applies the Level 3 discount of the Task that pays the cost.
func cost_for(task: int, base: Dictionary) -> Dictionary:
	var result := {}
	for key in base:
		var amount: int = base[key]
		if levels[task] >= MAX_LEVEL and key in DISCOUNTED_KEYS:
			amount = ceili(amount * LEVEL_3_DISCOUNT)
		result[key] = amount
	return result


func can_afford(task: int, cost: Dictionary) -> bool:
	if effort_of(task) < int(cost.get("effort", 0)):
		return false
	for key in STOCK_CAPS:
		if stock[key] < int(cost.get(key, 0)):
			return false
	return true


func pay(task: int, cost: Dictionary) -> bool:
	if not can_afford(task, cost):
		return false
	effort[task] -= float(cost.get("effort", 0))
	for key in STOCK_CAPS:
		stock[key] -= int(cost.get(key, 0))
	_push_all_to_economy()
	return true


func cost_text(cost: Dictionary) -> String:
	var lines: Array[String] = []
	if cost.has("effort"):
		lines.append("%d EFFORT" % cost["effort"])
	if cost.has("parts"):
		lines.append("%d PARTS" % cost["parts"])
	if cost.has("circuits"):
		lines.append("%d CIRCUITS" % cost["circuits"])
	if cost.has("ichor"):
		lines.append("%d ICHOR" % cost["ichor"])
	if cost.has("wisps"):
		lines.append("%d WISP" % cost["wisps"])
	if cost.has("frames"):
		lines.append("%d FRAME" % cost["frames"])
	return "\n".join(lines)


# --- Upgrades (DEVELOP, UPGRADE, REBUILD) ---

## Describes an upgrade id such as "GENERAL_1", "SCOUT_2" or "RUINS_3".
func upgrade_info(id: String) -> Dictionary:
	var prefix := id.get_slice("_", 0)
	var tier := id.get_slice("_", 1).to_int()
	if prefix == "GENERAL":
		var amount: int = GENERAL_AMOUNTS[tier - 1]
		return {
			"task": TECH,
			"tech_level": 2 if tier >= 3 else 1,
			"cost": {"effort": BASE_EFFORT_COST, "parts": amount, "circuits": amount, "ichor": amount},
		}
	if prefix == "RUINS":
		var ruins_cost := {"effort": BASE_EFFORT_COST}
		if tier >= 3:
			ruins_cost["parts"] = 10
		return {"task": CONSTRUCT, "tech_level": 1, "cost": ruins_cost}
	var form_cost := {"effort": BASE_EFFORT_COST}
	for key in FORM_UPGRADE_COMPONENTS[prefix]:
		form_cost[key] = FORM_UPGRADE_AMOUNTS[tier - 1]
	return {"task": TECH, "tech_level": tier, "form": prefix, "cost": form_cost}


func upgrade_status(id: String) -> int:
	if owned.has(id):
		return OWNED
	var info := upgrade_info(id)
	if info.has("form") and not forms_unlocked[info["form"]]:
		return NEEDS_FORM
	if levels[TECH] < int(info["tech_level"]):
		return NEEDS_TECH_LEVEL
	return AVAILABLE


func upgrade_cost(id: String) -> Dictionary:
	var info := upgrade_info(id)
	return cost_for(int(info["task"]), info["cost"])


func can_buy_upgrade(id: String) -> bool:
	return upgrade_status(id) == AVAILABLE and can_afford(int(upgrade_info(id)["task"]), upgrade_cost(id))


func buy_upgrade(id: String) -> bool:
	if not can_buy_upgrade(id):
		return false
	pay(int(upgrade_info(id)["task"]), upgrade_cost(id))
	owned[id] = true
	return true


# --- BUILD (Task levels) ---

## Next BUILD upgrade for a Task ("BUILD_2_A" style), or "" when fully upgraded.
func build_id(task: int) -> String:
	if levels[task] >= MAX_LEVEL:
		return ""
	return "BUILD_%d_%s" % [task + 1, "A" if levels[task] == 1 else "B"]


func build_cost(task: int) -> Dictionary:
	var base := {"effort": BASE_EFFORT_COST}
	if levels[task] >= 2:
		base["parts"] = 10
	return cost_for(CONSTRUCT, base)


func can_buy_build(task: int) -> bool:
	return levels[task] < MAX_LEVEL and can_afford(CONSTRUCT, build_cost(task))


func buy_build(task: int) -> bool:
	if not can_buy_build(task):
		return false
	pay(CONSTRUCT, build_cost(task))
	levels[task] += 1
	fill_from_reserve(task)
	return true


# --- Salvage and Nursery actions ---

func spawn_cost() -> Dictionary:
	return cost_for(NURSERY, SPAWN_COST)


func can_spawn() -> bool:
	return stock["wisps"] < STOCK_CAPS["wisps"] and can_afford(NURSERY, spawn_cost())


func spawn() -> bool:
	if not can_spawn():
		return false
	pay(NURSERY, spawn_cost())
	add_stock("wisps", 1)
	return true


func shape_cost(form: String) -> Dictionary:
	return cost_for(NURSERY, SHAPE_COSTS[form])


func can_shape(form: String) -> bool:
	return forms_unlocked[form] and total_workers() < MAX_SHAPED_POPULATION and can_afford(NURSERY, shape_cost(form))


func at_shape_limit() -> bool:
	return total_workers() >= MAX_SHAPED_POPULATION


## Pays for a Worker Robot. The robot itself is added later, when the player assigns it to a Task.
func pay_shape(form: String) -> bool:
	if not can_shape(form):
		return false
	pay(NURSERY, shape_cost(form))
	return true


func discover_cost() -> Dictionary:
	return cost_for(SALVAGE, DISCOVER_COST)


func can_discover() -> bool:
	return discovered_count < DISCOVER_STRINGS.size() and can_afford(SALVAGE, discover_cost())


## Returns the next lore string, or "" if DISCOVER could not be purchased.
func discover() -> String:
	if not can_discover():
		return ""
	pay(SALVAGE, discover_cost())
	discovered_count += 1
	return DISCOVER_STRINGS[discovered_count - 1]


func gather_cost() -> Dictionary:
	return cost_for(SALVAGE, GATHER_COST)


func can_gather() -> bool:
	return can_afford(SALVAGE, gather_cost())


## roll is 1-9. Returns the result description, or "" if GATHER could not be purchased.
func gather(roll: int) -> String:
	if not can_gather():
		return ""
	pay(SALVAGE, gather_cost())
	return apply_gather_result(roll)


func apply_gather_result(roll: int) -> String:
	var result: Dictionary = GATHER_RESULTS[roll - 1]
	add_stock("parts", result["parts"])
	add_stock("circuits", result["circuits"])
	return gather_text(roll)


func gather_text(roll: int) -> String:
	var result: Dictionary = GATHER_RESULTS[roll - 1]
	var amounts: Array[String] = []
	if result["parts"] > 0:
		amounts.append("%dx PARTS" % result["parts"])
	if result["circuits"] > 0:
		amounts.append("%dx CIRCUITS" % result["circuits"])
	return "Salvage Workers gathered\n" + ", ".join(amounts)


# --- Chapters ---

func chapter_title() -> String:
	return CHAPTERS[chapter_index]["title"]


func chapter_succeeds() -> bool:
	var chapter: Dictionary = CHAPTERS[chapter_index]
	return chapter.has("success_strings") and total_workers() >= MAJ_REQUIRED_WORKERS


func chapter_strings() -> Array:
	var chapter: Dictionary = CHAPTERS[chapter_index]
	return chapter["success_strings"] if chapter_succeeds() else chapter["strings"]


## Adds the simulated rewards and moves on. Succeeding at the final Chapter restarts the game.
func complete_chapter() -> void:
	if chapter_succeeds():
		reset()
		return
	var rewards: Dictionary = CHAPTERS[chapter_index]["rewards"]
	for key in ["frames", "parts", "circuits", "ichor"]:
		add_stock(key, int(rewards.get(key, 0)))
	if rewards.has("form"):
		forms_unlocked[rewards["form"]] = true
		if _economy != null:
			_economy.set_form_unlocked(rewards["form"], true)
	var new_workers := int(rewards.get("workers", 0))
	var attempts := 0
	while new_workers > 0 and attempts < 100:
		if add_worker(TASKS[attempts % TASKS.size()], GENERIC_WORKER):
			new_workers -= 1
		attempts += 1
	if chapter_index >= 1:
		for task in TASKS:
			add_effort(task, randi_range(CHAPTER_EFFORT_MIN, CHAPTER_EFFORT_MAX) * effort_multiplier(task))
	if chapter_index < CHAPTERS.size() - 1:
		chapter_index += 1
		if chapter_index == 1:
			for task in TASKS:
				effort[task] = maxf(effort[task], float(STARTING_EFFORT))
