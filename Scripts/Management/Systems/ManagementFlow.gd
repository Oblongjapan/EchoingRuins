extends RefCounted
## Screens ("pages") and events of Management Mode. ManagementController.gd documents the page format.
##
## Tiles use numpad notation: 7 8 9 / 4 5 6 / 1 2 3.

signal advanced

const Data = preload("res://Scripts/Management/Data/ManagementData.gd")
const TileView = preload("res://Scripts/Management/UI/ManagementTileView.gd")
const AutoManager = preload("res://Scripts/Management/Systems/ManagementAutoManager.gd")
const Frames = preload("res://Scripts/Management/UI/ManagementFrames.gd")

const FAST := TileView.FlipSpeed.FAST
const MID := TileView.FlipSpeed.MID
const FASTEST := TileView.FlipSpeed.FASTEST
const KEEP := -1

const EVENT_SECONDS := 2.0
const GATHER_PAUSE_SECONDS := 1.0
const IGNORE_WARNING_SECONDS := 2.0
const INTRO_TEXT_SECONDS := 5.0
## Clicks are ignored this long after intro text appears, so dialogue is not skipped by accident.
const INTRO_SKIP_LOCKOUT_SECONDS := 1.0
const WORKER_ANIM_FRAMES := ["[ WORKER\nANIM 1 ]", "[ WORKER\nANIM 2 ]"]

const INTRO_FIRST_TEXT := "Intro Placeholder 1"
## Spoken by the Alien between the Space Travel moments.
const INTRO_ALIEN_TEXTS := [
	"Second Intro Placeholder",
	"Third Placeholder",
	"I must locate and investigate the detected technology.",
]
## Frames for tiles 4, 5 and 6 of each Space Travel moment. Earth has no occupied version.
const SPACE_TRAVEL_PATHS := [[7, 6, 6], [6, 8, 6], [6, 6, Frames.EARTH]]
## Scatter fill for tiles 7, 8, 9, 1, 2, 3 of each Space Travel moment, with a Star Path sprinkled in.
const SPACE_TRAVEL_SCATTER := [
	{7: 4, 8: 5, 9: 4, 1: 5, 2: 6, 3: 4},
	{7: 5, 8: 4, 9: 7, 1: 4, 2: 5, 3: 5},
	{7: 4, 8: 8, 9: 5, 1: 5, 2: 4, 3: 4},
]

## Tile that opens each Task from the base layout.
const BASE_TASK_TILES := {8: Data.TECH, 4: Data.SALVAGE, 6: Data.CONSTRUCT, 2: Data.NURSERY}
## Tech and Construct keep BACK on tile 9 and options on the right, Salvage and Nursery mirror that.
const RIGHT_SIDE_TASKS := [Data.TECH, Data.CONSTRUCT]
const TASK_OPTIONS := [["DEVELOP", "UPGRADE"], ["DISCOVER", "GATHER"], ["BUILD", "REBUILD"], ["SPAWN", "SHAPE"]]

## Label sitting on each tile of a four option submenu (tiles 4, 1, 2 and 5).
const OPTION_LABELS := {4: "Lsingle", 1: "DLsingle", 2: "Dsingle", 5: "Csingle"}
## Which GENERAL_n upgrade, RUINS_n route or Task each option tile stands for.
const GENERAL_TILES := {4: 1, 1: 2, 2: 3, 5: 4}
const RUINS_TILES := {4: 1, 1: 2, 2: 3, 5: 4}
const BUILD_TILES := {4: Data.SALVAGE, 1: Data.NURSERY, 2: Data.CONSTRUCT, 5: Data.TECH}
## Robot form chosen from the bottom row of tiles, and the label sitting on that tile.
const FORM_TILES := {1: "SCOUT", 2: "WARRIOR", 3: "GUARDIAN"}
const FORM_LABELS := {1: "DLsingle", 2: "Dsingle", 3: "DRsingle"}
const PURCHASE_TILES := [1, 2, 4, 5]
const SHAPE_PURCHASE_TILES := [2, 3, 5, 6]

var controller
var data: Data
var auto_manager := AutoManager.new()
var _skip_ready_at := 0


func _init(controller_node, game_data: Data) -> void:
	controller = controller_node
	data = game_data


func start() -> void:
	controller.set_chapter_title(data.chapter_title())
	await _run_intro()


# --- Intro ---

## Text, then three Space Travel moments each followed by the Alien speaking, then the base layout.
func _run_intro() -> void:
	controller.set_page_instant(_page(_frames(Frames.BACKGROUND), {"Cfull": INTRO_FIRST_TEXT}, {}, Callable(), _skip_intro))
	await _wait_or_skip(INTRO_TEXT_SECONDS)
	for i in SPACE_TRAVEL_PATHS.size():
		await _space_travel(i)
		await controller.go_to(_alien_page(INTRO_ALIEN_TEXTS[i]), FASTEST if i == 2 else FAST)
		await _wait_or_skip(INTRO_TEXT_SECONDS)
	await open_base(MID)


func _alien_page(text: String) -> Dictionary:
	var frames := _frames(Frames.BACKGROUND)
	frames[7] = Frames.SPEAKER_ALIEN
	frames[8] = Frames.H_EDGE
	frames[9] = Frames.H_EDGE
	return _page(frames, {"CDhorizontal": text}, {}, Callable(), _skip_intro)


func _skip_intro() -> void:
	if Time.get_ticks_msec() >= _skip_ready_at:
		advanced.emit()


## Waits for the timer, or for a skip click once the lockout has passed.
func _wait_or_skip(seconds: float) -> void:
	_skip_ready_at = Time.get_ticks_msec() + int(INTRO_SKIP_LOCKOUT_SECONDS * 1000.0)
	var timer: SceneTreeTimer = controller.get_tree().create_timer(seconds)
	timer.timeout.connect(_on_advance)
	await advanced
	timer.timeout.disconnect(_on_advance)


## Flips to Space Travel `index`, then moves the occupant along the middle row. The next page flips in after it.
## The last moment ends on Earth in tile 6, which stays where it is.
func _space_travel(index: int) -> void:
	var path: Array = SPACE_TRAVEL_PATHS[index]
	var frames := _frames()
	var scatter: Dictionary = SPACE_TRAVEL_SCATTER[index]
	for tile: int in scatter:
		frames[tile] = scatter[tile]
	for i in 3:
		frames[4 + i] = path[i]
	await controller.go_to(_page(frames, {}), FAST)
	await controller.flip_tiles({4: Frames.occupied(path[0])}, FAST)
	await controller.flip_tiles({4: path[0], 5: Frames.occupied(path[1])}, FAST)
	if path[2] == Frames.EARTH:
		await controller.flip_tiles({5: path[1]}, FAST)
	else:
		await controller.flip_tiles({5: path[1], 6: Frames.occupied(path[2])}, FAST)
		await controller.flip_tiles({6: path[2]}, FAST)


# --- Page helpers ---

func _page(frames: Array, labels: Dictionary, actions: Dictionary = {}, back: Callable = Callable(),
		any: Callable = Callable(), diagonals: bool = true) -> Dictionary:
	var page := {"frames": frames, "labels": labels, "actions": actions, "diagonals": diagonals}
	if back.is_valid():
		page["back"] = back
	if any.is_valid():
		page["any"] = any
	return page


func _frames(fill: int = KEEP) -> Array:
	var frames: Array = []
	frames.resize(10)
	frames.fill(fill)
	return frames


## Full screen of Background with a Horizontal Edge across the middle row, for one line of text.
func _text_row_frames() -> Array:
	return _layout([], [4, 5, 6], [], [7, 8, 9, 1, 2, 3])


## Frames for tiles grouped by kind. Tiles in no group keep their frame.
func _layout(back: Array, h_edge: Array, v_edge: Array, background: Array) -> Array:
	var frames := _frames()
	for tile: int in back:
		frames[tile] = Frames.BACK
	for tile: int in h_edge:
		frames[tile] = Frames.H_EDGE
	for tile: int in v_edge:
		frames[tile] = Frames.V_EDGE
	for tile: int in background:
		frames[tile] = Frames.BACKGROUND
	return frames


func _wait(seconds: float) -> void:
	await controller.get_tree().create_timer(seconds).timeout


func _worker_anim() -> String:
	return WORKER_ANIM_FRAMES[floori(Time.get_ticks_msec() / 500.0) % 2]


func _header(task: int) -> String:
	return "%s LV%d\nPOP %d/%d - %d EFF" % [
		Data.TASK_NAMES[task], data.level_of(task), data.worker_count(task),
		data.max_workforce(task), data.effort_of(task)]


func _confirm_text(affordable: bool) -> String:
	return "CONFIRM" if affordable else "CANNOT\nAFFORD"


## Page inside a Task. The top row (back button and header) is kept. The rest follows the Task's layout, with
## `overrides` ({tile: frame}) changing individual tiles.
func _sub_page(task: int, overrides: Dictionary, labels: Dictionary, actions: Dictionary, back: Callable) -> Dictionary:
	var frames := _task_body_frames(task)
	for tile: int in overrides:
		frames[tile] = overrides[tile]
	var all_labels := {}
	if task in RIGHT_SIDE_TASKS:
		all_labels["URsingle"] = "BACK"
		all_labels["ULwide"] = _header.bind(task)
	else:
		all_labels["ULsingle"] = "BACK"
		all_labels["URwide"] = _header.bind(task)
	all_labels.merge(labels)
	return _page(frames, all_labels, actions, back)


## Tiles under the top row of a Task: a Vertical Edge on the option side with a 2x2 Background next to it.
func _task_body_frames(task: int) -> Array:
	if task in RIGHT_SIDE_TASKS:
		return _layout([], [], [6, 3], [4, 5, 1, 2])
	return _layout([], [], [4, 1], [5, 6, 2, 3])


## Tiles of a Task submenu that asks to pick something: a Horizontal Edge prompt over a row of buttons.
const PICK_FORM_FRAMES := {
	4: Frames.H_EDGE, 5: Frames.H_EDGE, 6: Frames.H_EDGE,
	1: Frames.BACKGROUND, 2: Frames.BACKGROUND, 3: Frames.BACKGROUND,
}


func _go_sub(page: Dictionary) -> void:
	await controller.go_to(page, FAST, false)


func _purchase_page(task: int, cost_text: Callable, button_text: Callable, buy: Callable, back: Callable) -> Dictionary:
	var actions := {}
	for tile: int in PURCHASE_TILES:
		actions[tile] = buy
	return _sub_page(task, {}, {"DRtall": cost_text, "DLsquare": button_text}, actions, back)


func _upgrade_label(id: String, level_hint: String) -> String:
	var status := data.upgrade_status(id)
	if status == Data.OWNED:
		return "UNLOCKED"
	if status == Data.NEEDS_TECH_LEVEL:
		return level_hint
	if status == Data.NEEDS_FORM:
		return "LOCKED"
	return id


# --- Base layout and Tasks ---

func base_page() -> Dictionary:
	var frames: Array = controller.base_frames.duplicate()
	if data.chapter_index == 0:
		for tile in range(1, 10):
			if tile != 5:
				frames[tile] = Frames.BACKGROUND
		return _page(frames, {"Csingle": "EXPLORE\nRUINS"}, {5: open_explore.bind(MID)}, Callable(), Callable(), false)
	var labels := {
		"Usingle": Data.TASK_SHORT_NAMES[Data.TECH],
		"Lsingle": Data.TASK_SHORT_NAMES[Data.SALVAGE],
		"Rsingle": Data.TASK_SHORT_NAMES[Data.CONSTRUCT],
		"Dsingle": Data.TASK_SHORT_NAMES[Data.NURSERY],
		"Csingle": "EXPLORE\nRUINS",
	}
	var actions := {5: open_explore.bind(MID)}
	for tile: int in BASE_TASK_TILES:
		actions[tile] = open_task.bind(BASE_TASK_TILES[tile], MID, true)
	return _page(frames, labels, actions, Callable(), Callable(), false)


func open_base(speed: int = FAST) -> void:
	await controller.go_to(base_page(), speed)


func task_page(task: int) -> Dictionary:
	var option_a := _task_option(task, 0)
	var option_b := _task_option(task, 1)
	var names: Array = TASK_OPTIONS[task]
	var back := open_base.bind(FAST)
	if task in RIGHT_SIDE_TASKS:
		var labels := {
			"URsingle": "BACK", "ULwide": _header.bind(task),
			"Rsingle": names[0], "DRsingle": names[1], "DLsquare": _worker_anim,
		}
		return _page(_layout([9], [7, 8], [6, 3], [4, 5, 1, 2]), labels, {6: option_a, 3: option_b}, back)
	var left_labels := {
		"ULsingle": "BACK", "URwide": _header.bind(task),
		"Lsingle": names[0], "DLsingle": names[1], "DRsquare": _worker_anim,
	}
	return _page(_layout([7], [8, 9], [4, 1], [5, 6, 2, 3]), left_labels, {4: option_a, 1: option_b}, back)


func _task_option(task: int, index: int) -> Callable:
	if task == Data.TECH:
		return open_develop if index == 0 else open_upgrade_forms
	if task == Data.SALVAGE:
		return open_discover if index == 0 else open_gather
	if task == Data.CONSTRUCT:
		return open_build if index == 0 else open_rebuild
	return open_spawn if index == 0 else open_shape_forms


## Leaving a submenu keeps the top row in place. Coming from the base layout or an event flips everything.
func open_task(task: int, speed: int = FAST, flip_top: bool = true) -> void:
	await controller.go_to(task_page(task), speed, flip_top)


# --- Tech ---

func open_develop() -> void:
	var labels := {"DRtall": "NEW\nCOMBAT\nACTIONS"}
	var actions := {}
	for tile: int in GENERAL_TILES:
		var id := "GENERAL_%d" % GENERAL_TILES[tile]
		labels[OPTION_LABELS[tile]] = _upgrade_label(id, "BUILD\nTECH LAB2") if data.upgrade_status(id) != Data.AVAILABLE else id
		if data.upgrade_status(id) == Data.AVAILABLE:
			actions[tile] = open_develop_cost.bind(id)
	await _go_sub(_sub_page(Data.TECH, {}, labels, actions, open_task.bind(Data.TECH, FAST, false)))


func open_develop_cost(id: String) -> void:
	await _go_sub(_upgrade_purchase_page(id, open_develop))


func open_upgrade_forms() -> void:
	var labels := {"Chorizontal": "PICK A ROBOT FORM\nTO UPGRADE"}
	var actions := {}
	for tile: int in FORM_TILES:
		var form: String = FORM_TILES[tile]
		var unlocked: bool = data.forms_unlocked[form]
		labels[FORM_LABELS[tile]] = form if unlocked else "LOCKED"
		if unlocked:
			actions[tile] = open_upgrade_tiers.bind(form)
	await _go_sub(_sub_page(Data.TECH, PICK_FORM_FRAMES, labels, actions, open_task.bind(Data.TECH, FAST, false)))


func open_upgrade_tiers(form: String) -> void:
	var labels := {"Chorizontal": "PICK AN UPGRADE\nTO UNLOCK"}
	var actions := {}
	for tile: int in FORM_TILES:
		var id := "%s_%d" % [form, tile]
		labels[FORM_LABELS[tile]] = _upgrade_label(id, "UPGRADE\nTECH LAB") if data.upgrade_status(id) != Data.AVAILABLE else id
		if data.upgrade_status(id) == Data.AVAILABLE:
			actions[tile] = open_upgrade_cost.bind(id)
	await _go_sub(_sub_page(Data.TECH, PICK_FORM_FRAMES, labels, actions, open_upgrade_forms))


func open_upgrade_cost(id: String) -> void:
	var form: String = data.upgrade_info(id)["form"]
	await _go_sub(_upgrade_purchase_page(id, open_upgrade_tiers.bind(form)))


## Shared by DEVELOP, UPGRADE and REBUILD, which all buy an upgrade id.
func _upgrade_purchase_page(id: String, back: Callable) -> Dictionary:
	var task := int(data.upgrade_info(id)["task"])
	var cost_text := func() -> String: return data.cost_text(data.upgrade_cost(id))
	var button_text := func() -> String:
		return "PURCHASE UPGRADE" if data.can_buy_upgrade(id) else "CANNOT AFFORD"
	return _purchase_page(task, cost_text, button_text, _buy_upgrade.bind(id), back)


func _buy_upgrade(id: String) -> void:
	var task := int(data.upgrade_info(id)["task"])
	if data.buy_upgrade(id):
		await open_task(task, FAST, false)


# --- Salvage ---

func _discover_button() -> String:
	if data.discovered_count >= Data.DISCOVER_STRINGS.size():
		return "ALL\nFOUND"
	return _confirm_text(data.can_discover())


func _discover_cost() -> String:
	return "COST\n" + data.cost_text(data.discover_cost())


func _discover_info() -> String:
	return "DISCOVER\nlost lore\n%d/%d found" % [data.discovered_count, Data.DISCOVER_STRINGS.size()]


func open_discover() -> void:
	var labels := {"Lsingle": _discover_button, "DLsingle": _discover_cost, "DRsquare": _discover_info}
	await _go_sub(_sub_page(Data.SALVAGE, {}, labels, {4: _confirm_discover}, open_task.bind(Data.SALVAGE, FAST, false)))


func _confirm_discover() -> void:
	var lore := data.discover()
	if lore.is_empty():
		return
	var page := _text_event_page("CLUES FROM THE PAST", lore, open_task.bind(Data.SALVAGE, FAST, true))
	await controller.go_to(page, FAST)


func _gather_button() -> String:
	return _confirm_text(data.can_gather())


func _gather_cost() -> String:
	return "COST\n" + data.cost_text(data.gather_cost())


func open_gather() -> void:
	var labels := {"Lsingle": _gather_button, "DLsingle": _gather_cost, "DRsquare": "GATHER\ncomponents\nfrom the ruins"}
	await _go_sub(_sub_page(Data.SALVAGE, {}, labels, {4: _confirm_gather}, open_task.bind(Data.SALVAGE, FAST, false)))


## A random tile shows frame 9 first. The tile it lands on decides the result, then the result shows for a moment.
func _confirm_gather() -> void:
	if not data.can_gather():
		return
	var roll := randi_range(1, Data.GATHER_RESULTS.size())
	var result_text := data.gather(roll)
	var random_frames := _frames(Frames.BACKGROUND)
	random_frames[roll] = Frames.BACK
	await controller.go_to(_page(random_frames, {}), FAST)
	await _wait(GATHER_PAUSE_SECONDS)
	await controller.go_to(_text_event_page("TREASURES FROM THE PAST", result_text, Callable()), FAST)
	await _wait(EVENT_SECONDS)
	await open_task(Data.SALVAGE, FAST, true)


## Large text screen used by DISCOVER and GATHER. `any` is what happens when a tile is activated.
func _text_event_page(title: String, text: String, any: Callable) -> Dictionary:
	return _page(_layout([], [7, 8, 9], [], [1, 2, 3, 4, 5, 6]), {"Uhorizontal": title, "CDhorizontal": text}, {}, Callable(), any)


# --- Construct ---

func open_build() -> void:
	var labels := {"DRtall": "UPGRADE\nWHICH\nBUILDING?"}
	var actions := {}
	for tile: int in BUILD_TILES:
		var target: int = BUILD_TILES[tile]
		if data.build_id(target).is_empty():
			labels[OPTION_LABELS[tile]] = "FULLY\nUPGRADED"
		else:
			labels[OPTION_LABELS[tile]] = "UPGRADE\n" + Data.TASK_SHORT_NAMES[target]
			actions[tile] = open_build_cost.bind(target)
	await _go_sub(_sub_page(Data.CONSTRUCT, {}, labels, actions, open_task.bind(Data.CONSTRUCT, FAST, false)))


func open_build_cost(target: int) -> void:
	var cost_text := func() -> String: return data.cost_text(data.build_cost(target))
	var button_text := func() -> String: return "BUILD EXPANSION" if data.can_buy_build(target) else "CANNOT AFFORD"
	await _go_sub(_purchase_page(Data.CONSTRUCT, cost_text, button_text, _buy_build.bind(target), open_build))


func _buy_build(target: int) -> void:
	if data.buy_build(target):
		await open_task(Data.CONSTRUCT, FAST, false)


func open_rebuild() -> void:
	var labels := {"DRtall": "REBUILD\nWHICH\nRUINS\nROUTE?"}
	var actions := {}
	for tile: int in RUINS_TILES:
		var id := "RUINS_%d" % RUINS_TILES[tile]
		if data.upgrade_status(id) == Data.OWNED:
			labels[OPTION_LABELS[tile]] = "REBUILT"
		else:
			labels[OPTION_LABELS[tile]] = id
			actions[tile] = open_rebuild_cost.bind(id)
	await _go_sub(_sub_page(Data.CONSTRUCT, {}, labels, actions, open_task.bind(Data.CONSTRUCT, FAST, false)))


func open_rebuild_cost(id: String) -> void:
	var cost_text := func() -> String: return data.cost_text(data.upgrade_cost(id))
	var button_text := func() -> String: return "REBUILD RUINS" if data.can_buy_upgrade(id) else "CANNOT AFFORD"
	await _go_sub(_purchase_page(Data.CONSTRUCT, cost_text, button_text, _buy_upgrade.bind(id), open_rebuild))


# --- Nursery ---

func _spawn_button() -> String:
	return _confirm_text(data.can_spawn())


func _spawn_cost() -> String:
	return "COST\n" + data.cost_text(data.spawn_cost())


func open_spawn() -> void:
	var labels := {"Lsingle": _spawn_button, "DLsingle": _spawn_cost, "DRsquare": _worker_anim}
	await _go_sub(_sub_page(Data.NURSERY, {}, labels, {4: _confirm_spawn}, open_task.bind(Data.NURSERY, FAST, false)))


func _confirm_spawn() -> void:
	if not data.spawn():
		return
	await controller.go_to(_page(_text_row_frames(), {"Chorizontal": "2s animation plays for WISP being SPAWNed."}), FAST)
	await _wait(EVENT_SECONDS)
	await open_task(Data.NURSERY, FAST, true)


func open_shape_forms() -> void:
	var labels := {"Chorizontal": "PICK A ROBOT FORM\nTO SHAPE"}
	var actions := {}
	for tile: int in FORM_TILES:
		var form: String = FORM_TILES[tile]
		var unlocked: bool = data.forms_unlocked[form]
		labels[FORM_LABELS[tile]] = form if unlocked else "LOCKED"
		if unlocked:
			actions[tile] = open_shape_cost.bind(form)
	await _go_sub(_sub_page(Data.NURSERY, PICK_FORM_FRAMES, labels, actions, open_task.bind(Data.NURSERY, FAST, false)))


func open_shape_cost(form: String) -> void:
	var cost_text := func() -> String: return data.cost_text(data.shape_cost(form))
	var button_text := func() -> String:
		if data.at_shape_limit():
			return "ROBOT LIMIT\nREACHED"
		return "SHAPE this\nWorker Type" if data.can_shape(form) else "CANNOT AFFORD"
	var actions := {}
	for tile: int in SHAPE_PURCHASE_TILES:
		actions[tile] = _confirm_shape.bind(form)
	var labels := {"DLtall": cost_text, "DRsquare": button_text}
	await _go_sub(_sub_page(Data.NURSERY, {}, labels, actions, open_shape_forms))


## Shows the robot being shaped, then lets the player pick the Task the new worker joins.
## With every Task full, the robot goes to the reserve instead.
func _confirm_shape(form: String) -> void:
	if not data.pay_shape(form):
		return
	await controller.go_to(_page(_text_row_frames(), {"Chorizontal": "2s animation plays for a Robot being Shaped."}), FAST)
	await _wait(EVENT_SECONDS)
	if not data.any_free_slot():
		data.add_to_reserve(form)
		controller.set_label_text("Chorizontal", "All Tasks are full.\nRobot sent to RESERVE.")
		await _wait(EVENT_SECONDS)
		await open_task(Data.NURSERY, FAST, true)
		return
	var actions := {}
	for tile: int in BASE_TASK_TILES:
		var task: int = BASE_TASK_TILES[tile]
		if data.has_free_slot(task):
			actions[tile] = _assign_worker.bind(task, form)
	var frames: Array = controller.base_frames.duplicate()
	for tile in [7, 9, 1, 3]:
		frames[tile] = Frames.BACKGROUND
	frames[5] = Frames.BACKGROUND
	await controller.go_to(_page(frames, {
		"Lsingle": "SALVAGE",
		"Usingle": "TECH LAB",
		"Dsingle": "NURSERY",
		"Rsingle": "CONSTRUCT",
		"Csingle": "PICK\nTASK",
	}, actions, Callable(), Callable(), false), FAST)


func _assign_worker(task: int, form: String) -> void:
	data.add_worker(task, form)
	await open_task(Data.NURSERY, FAST, true)


# --- Explore Ruins ---

func open_explore(speed: int = MID) -> void:
	var labels := {
		"ULsingle": "BACK", "URsingle": "BACK", "DLsingle": "BACK", "DRsingle": "BACK",
		"Csingle": "ENTER\nRUINS",
	}
	var page := _page(_layout([7, 9, 1, 3], [], [], [8, 4, 6, 2, 5]), labels, {5: _confirm_explore}, open_base.bind(FAST), Callable(), false)
	await controller.go_to(page, speed)


func _confirm_explore() -> void:
	var proposals := auto_manager.plan(data)
	if proposals.is_empty():
		await _run_chapter_simulation()
	else:
		await _open_auto_manage(proposals)


func _open_auto_manage(proposals: Array) -> void:
	var lines: Array[String] = ["Auto Manager proposes..."]
	for proposal: Dictionary in proposals:
		lines.append(proposal["text"])
	var labels := {
		"UChorizontal": "\n".join(lines),
		"DLsingle": "APPROVE", "Dsingle": "RETURN", "DRsingle": "IGNORE",
	}
	var actions := {
		1: _approve_auto_manage.bind(proposals),
		2: open_base.bind(FAST),
		3: _ignore_auto_manage,
	}
	await controller.go_to(_page(_layout([], [], [], [1, 2, 3, 4, 5, 6, 7, 8, 9]), labels, actions, open_base.bind(FAST)), FAST)


func _approve_auto_manage(proposals: Array) -> void:
	auto_manager.apply(data, proposals)
	await _run_chapter_simulation()


func _ignore_auto_manage() -> void:
	controller.page["actions"] = {}
	controller.page.erase("back")
	controller.set_label_text("UChorizontal", "Not managing the colony may block progression.")
	await _wait(IGNORE_WARNING_SECONDS)
	await _run_chapter_simulation()


func _on_advance() -> void:
	advanced.emit()


## Shows the Chapter's three text pages, one per click, then applies the rewards and starts the next Chapter.
func _run_chapter_simulation() -> void:
	var strings := data.chapter_strings()
	for text: String in strings:
		await controller.go_to(_page(_frames(Frames.BACKGROUND), {"Cfull": text}, {}, Callable(), _on_advance), FAST)
		await advanced
	data.complete_chapter()
	controller.set_chapter_title(data.chapter_title())
	await open_base(FAST)
