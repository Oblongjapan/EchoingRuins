class_name StoryCutsceneMove
extends Resource
## One actor walking to a new place during a cutscene. Moves with the same Before Text start together, and the next
## text only appears once they have all arrived.

## Index (starting at 0) of the StoryTrigger text that appears after this move.
@export_range(0, 7) var before_text := 0
## The StoryCutsceneActor's id.
@export var actor: StringName = &""
## Terrain tilemap cell the actor ends in (feet on the bottom edge of the cell).
@export var to_cell := Vector2i.ZERO
@export_range(0.0, 10.0, 0.05, "suffix:s") var duration := 1.0
