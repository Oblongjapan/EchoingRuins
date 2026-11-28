class_name StoryCutsceneActor
extends Resource
## A character shown on screen during a StoryTrigger's cutscene. It is only a picture: it doesn't collide or act.

enum Form { ALIEN, SCOUT, WARRIOR, GUARDIAN }

## Name the cutscene's moves use to refer to this actor.
@export var id: StringName = &""
@export var form := Form.ALIEN
## Draws it with the glitchy shader of Time Shift recordings.
@export var timeshift_shader := false
## Terrain tilemap cell the actor stands in, with its feet on the bottom edge of the cell.
@export var start_cell := Vector2i.ZERO
@export var facing_right := true
