extends RefCounted
## Auto Manager for Management Mode. Finds Missed Opportunities and can carry them out.
##
## plan() runs every candidate on a clone of the state to find out what is worth proposing.
## apply() repeats the chosen operations on the real state in the same order.

const Data = preload("res://Scripts/Management/Data/ManagementData.gd")

const MAX_PROPOSALS := 5
const MAX_NURSERY_BATCH := 8
## Tie-break order when Tasks are equal in value: Nursery first.
const AUTO_TASK_ORDER := [Data.NURSERY, Data.SALVAGE, Data.CONSTRUCT, Data.TECH]
const BIG_EFFORT_SURPLUS := 500
const GATHER_EFFORT_THRESHOLD := 1000
const GATHER_COMPONENT_THRESHOLD := 300
const BIG_WORKFORCE_FOR_TECH := 15
const BIG_WORKFORCE_FOR_RUINS := 20

const TIER_ONE_UPGRADES := ["GENERAL_1", "GENERAL_2", "SCOUT_1", "WARRIOR_1", "GUARDIAN_1"]
const UPGRADES_BY_RATING := [
	"GENERAL_1", "GENERAL_2", "SCOUT_1", "WARRIOR_1", "GUARDIAN_1",
	"GENERAL_3", "SCOUT_2", "WARRIOR_2", "GUARDIAN_2",
	"GENERAL_4", "SCOUT_3", "WARRIOR_3", "GUARDIAN_3",
]


## Returns an Array of {"text": String, "count": int, "op": Callable}, High Priority proposals first.
func plan(data) -> Array:
	var sim = data.clone()
	var proposals: Array = []
	var capacity_blocked: bool = not sim.any_free_slot() and (not sim.reserve.is_empty() or _has_shape_opportunity_without_wisp(sim))
	if capacity_blocked:
		var build_result: Dictionary = _op_build(sim, 2, false, true)
		if build_result["count"] > 0:
			proposals.append({"text": build_result["text"], "count": build_result["count"], "op": _op_build, "force": true})

	var nursery_result := _plan_nursery(sim)
	if nursery_result["spawn_count"] > 0 or nursery_result["shape_count"] > 0:
		var details: Array[String] = []
		var nursery_ops: Array[Dictionary] = []
		if nursery_result["spawn_count"] > 0:
			details.append("SPAWN %d WISPS" % nursery_result["spawn_count"])
		if nursery_result["shape_count"] > 0:
			details.append("SHAPE %d WORKERS" % nursery_result["shape_count"])
		for step: String in nursery_result["steps"]:
			if step == "spawn":
				nursery_ops.append({"op": _op_spawn_exact, "count": 1})
			else:
				nursery_ops.append({"op": _op_shape, "count": 1})
		proposals.append({
			"text": "NURSERY - " + "; ".join(details) + ".",
			"ops": nursery_ops,
		})

	var remaining: Array[Callable] = [_op_tech_early, _op_rebuild, _op_gather, _op_tech_surplus, _op_build, _op_visit_salvage]
	for op: Callable in remaining:
		if proposals.size() >= MAX_PROPOSALS:
			return proposals
		if capacity_blocked and op == _op_build:
			continue
		var result: Dictionary
		if op == _op_build:
			result = op.call(sim, 1, false, false)
		else:
			result = op.call(sim, 1, false)
		if int(result["count"]) > 0:
			proposals.append({"text": result["text"], "count": result["count"], "op": op})
	return proposals


func apply(data, proposals: Array) -> void:
	for proposal in proposals:
		if proposal.has("ops"):
			for operation in proposal["ops"]:
				var op: Callable = operation["op"]
				op.call(data, int(operation["count"]), true)
		else:
			var op: Callable = proposal["op"]
			if op == _op_build:
				op.call(data, int(proposal["count"]), true, proposal.get("force", false))
			else:
				op.call(data, int(proposal["count"]), true)


func _result(count: int, text: String) -> Dictionary:
	return {"count": count, "text": text}


func _op_shape(data, limit: int, _real: bool) -> Dictionary:
	var count := 0
	while count < limit:
		var choice := _pick_shape(data)
		if choice.is_empty():
			break
		data.pay_shape(choice["form"])
		if choice["task"] < 0:
			data.add_to_reserve(choice["form"])
		else:
			data.add_worker(choice["task"], choice["form"])
		count += 1
	return _result(count, "NURSERY - SHAPE %d Workers." % count)


## Orders Tasks by ascending value. Ties go in AUTO_TASK_ORDER, which starts with the Nursery.
func _tasks_by_value(_data, tasks: Array, value: Callable) -> Array:
	var ordered: Array = tasks.duplicate()
	ordered.sort_custom(func(a: int, b: int) -> bool:
		var value_a: int = value.call(a)
		var value_b: int = value.call(b)
		if value_a != value_b:
			return value_a < value_b
		return AUTO_TASK_ORDER.find(a) < AUTO_TASK_ORDER.find(b))
	return ordered


## Prefers a robot form with synergy for the Task, otherwise the first affordable one.
func _pick_form(data, task: int) -> String:
	var fallback := ""
	for form: String in Data.FORMS:
		if not data.can_shape(form):
			continue
		if Data.FORM_SYNERGY[form] == task:
			return form
		if fallback.is_empty():
			fallback = form
	return fallback


## Staffs the least staffed Task with room. With every Task full the Robot goes to the reserve (task -1).
func _pick_shape(data) -> Dictionary:
	if not data.any_free_slot():
		var reserve_form := _pick_form(data, -1)
		return {} if reserve_form.is_empty() else {"form": reserve_form, "task": -1}
	for task: int in _tasks_by_value(data, Data.TASKS, data.worker_count):
		if data.has_free_slot(task):
			var form := _pick_form(data, task)
			return {} if form.is_empty() else {"form": form, "task": task}
	return {}


## Uses Nursery EFFORT in whole actions to get the most Robots shaped in this management visit.
## A Wisp is spawned just in time for each Shape, so existing Wisps leave more EFFORT for Robots.
func _plan_nursery(data) -> Dictionary:
	var spawned := 0
	var shaped := 0
	var steps: Array[String] = []
	while shaped < MAX_NURSERY_BATCH and data.total_workers() < Data.MAX_SHAPED_POPULATION:
		if data.stock["wisps"] == 0:
			if spawned >= MAX_NURSERY_BATCH or not _has_shape_opportunity_without_wisp(data):
				break
			if data.effort_of(Data.NURSERY) < int(data.spawn_cost().get("effort", 0)):
				break
			if not data.spawn():
				break
			spawned += 1
			steps.append("spawn")
		var choice := _pick_shape(data)
		if choice.is_empty():
			break
		if not data.pay_shape(choice["form"]):
			break
		if choice["task"] < 0:
			data.add_to_reserve(choice["form"])
		else:
			data.add_worker(choice["task"], choice["form"])
		shaped += 1
		steps.append("shape")

	while spawned < MAX_NURSERY_BATCH and data.stock["frames"] > data.stock["wisps"] and data.spawn():
		spawned += 1
		steps.append("spawn")
	return {"spawn_count": spawned, "shape_count": shaped, "steps": steps}


func _has_shape_opportunity_without_wisp(data) -> bool:
	if data.total_workers() >= Data.MAX_SHAPED_POPULATION or data.stock["frames"] == 0:
		return false
	for form: String in Data.FORMS:
		if not data.forms_unlocked[form]:
			continue
		var cost: Dictionary = data.shape_cost(form).duplicate()
		cost["wisps"] = 0
		cost["effort"] = int(cost.get("effort", 0)) + int(data.spawn_cost().get("effort", 0))
		if data.can_afford(Data.NURSERY, cost):
			return true
	return false


func _op_spawn_exact(data, count: int, _real: bool) -> Dictionary:
	var spawned := 0
	while spawned < count and data.spawn():
		spawned += 1
	return _result(spawned, "")


func _buy_first(data, candidates: Array) -> String:
	for id: String in candidates:
		if data.can_buy_upgrade(id):
			data.buy_upgrade(id)
			return id
	return ""


func _upgrade_text(id: String) -> String:
	var verb := "DEVELOP" if id.begins_with("GENERAL") else "UPGRADE"
	return "TECH LAB - %s %s." % [verb, id]


func _op_tech_early(data, _limit: int, _real: bool) -> Dictionary:
	if data.total_workers() <= BIG_WORKFORCE_FOR_TECH:
		return _result(0, "")
	var id := _buy_first(data, TIER_ONE_UPGRADES)
	return _result(0 if id.is_empty() else 1, _upgrade_text(id))


func _op_tech_surplus(data, _limit: int, _real: bool) -> Dictionary:
	if data.effort_of(Data.TECH) <= BIG_EFFORT_SURPLUS:
		return _result(0, "")
	var id := _buy_first(data, UPGRADES_BY_RATING)
	return _result(0 if id.is_empty() else 1, _upgrade_text(id))


func _op_rebuild(data, _limit: int, _real: bool) -> Dictionary:
	if data.total_workers() <= BIG_WORKFORCE_FOR_RUINS:
		return _result(0, "")
	var id := _buy_first(data, ["RUINS_1", "RUINS_2"])
	return _result(0 if id.is_empty() else 1, "CONSTRUCTION - REBUILD Ruins.")


## Builds the least upgraded Task other than Construction itself.
func _op_build(data, limit: int, _real: bool, force: bool = false) -> Dictionary:
	if not force and data.effort_of(Data.CONSTRUCT) <= BIG_EFFORT_SURPLUS:
		return _result(0, "")
	var built: Array[String] = []
	while built.size() < limit:
		var did_build := false
		var tasks := _tasks_by_value(data, [Data.TECH, Data.SALVAGE, Data.NURSERY], data.level_of)
		for task: int in tasks:
			if data.buy_build(task):
				built.append("%s %d" % [Data.TASK_SHORT_NAMES[task], data.level_of(task)])
				did_build = true
				break
		if not did_build:
			break
	return _result(built.size(), "CONSTRUCTION - BUILD %s." % ", ".join(built))


func _op_gather(data, _limit: int, real: bool) -> Dictionary:
	if data.effort_of(Data.SALVAGE) <= GATHER_EFFORT_THRESHOLD:
		return _result(0, "")
	if data.stock["parts"] >= GATHER_COMPONENT_THRESHOLD or data.stock["circuits"] >= GATHER_COMPONENT_THRESHOLD:
		return _result(0, "")
	if not data.pay(Data.SALVAGE, data.gather_cost()):
		return _result(0, "")
	if real:
		data.apply_gather_result(randi_range(1, Data.GATHER_RESULTS.size()))
	return _result(1, "SALVAGE - GATHER COMPONENTS.")


## Text only: nothing is purchased for this proposal.
func _op_visit_salvage(data, _limit: int, _real: bool) -> Dictionary:
	var rich_in_components: bool = data.stock["parts"] >= GATHER_COMPONENT_THRESHOLD and data.stock["circuits"] >= GATHER_COMPONENT_THRESHOLD
	if data.effort_of(Data.SALVAGE) <= GATHER_EFFORT_THRESHOLD or not rich_in_components:
		return _result(0, "")
	if data.discovered_count >= Data.DISCOVER_STRINGS.size():
		return _result(0, "")
	return _result(1, "Visit SALVAGE. DISCOVER the lore.")
