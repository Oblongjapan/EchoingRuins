class_name BossDefeatChanges
extends Node
## Permanent changes to a Room once its boss fight has been won. Add it to the Room and point it at the
## Room's BossFightTrigger. At load the tiles in tiles_restored_on_defeat are taken out of the terrain; when the
## boss is defeated they are put back, the tiles in tiles_removed_on_defeat are erased, and the ladder grows
## one section at a time.

## The BossFightTrigger whose boss decides when the changes happen.
@export var boss_trigger: Area2D
## The terrain tile layer that changes. Cells are in its own tile coordinates.
@export var terrain: TileMapLayer
## Tiles painted in the terrain but hidden until the boss is defeated.
@export var tiles_restored_on_defeat: Array[Vector2i] = []
## Tiles that are erased from the terrain once the boss is defeated.
@export var tiles_removed_on_defeat: Array[Vector2i] = []
## Optional: a Ladder that grows to ladder_final_sections once the boss is defeated.
@export var ladder: Ladder
@export_range(1, 64) var ladder_final_sections := 8
## Seconds between each section the ladder gains.
@export_range(0.05, 5.0, 0.05, "suffix:s") var ladder_growth_interval := 0.4

var _hidden_tiles: Array[Dictionary] = []

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	if boss_trigger == null or not boss_trigger.has_signal("boss_defeated"):
		push_error("%s needs a BossFightTrigger." % name)
		return
	if terrain != null:
		for cell in tiles_restored_on_defeat:
			if terrain.get_cell_source_id(cell) == -1:
				push_error("%s: there is no terrain tile at %s to hide." % [name, cell])
				continue
			_hidden_tiles.append({
				"cell": cell,
				"source": terrain.get_cell_source_id(cell),
				"atlas": terrain.get_cell_atlas_coords(cell),
				"alternative": terrain.get_cell_alternative_tile(cell),
			})
			terrain.erase_cell(cell)
	boss_trigger.connect("boss_defeated", _on_boss_defeated, CONNECT_ONE_SHOT)

func _on_boss_defeated() -> void:
	if terrain != null:
		for tile in _hidden_tiles:
			terrain.set_cell(tile["cell"], tile["source"], tile["atlas"], tile["alternative"])
		for cell in tiles_removed_on_defeat:
			terrain.erase_cell(cell)
	_hidden_tiles.clear()
	_grow_ladder()

func _grow_ladder() -> void:
	if ladder == null:
		return
	var tween := create_tween()
	for sections in range(ladder.sections + 1, ladder_final_sections + 1):
		tween.tween_interval(ladder_growth_interval)
		tween.tween_callback(func() -> void: ladder.sections = sections)
