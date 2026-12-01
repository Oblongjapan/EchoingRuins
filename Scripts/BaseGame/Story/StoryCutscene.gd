class_name StoryCutscene
extends Resource
## The staging of a StoryTrigger's cutscene: which characters are on screen and how they move between the texts.
## Extend this script (see MultiEndingCutscene.gd) to keep a cutscene's details in their own file, then assign it to
## the StoryTrigger's Cutscene export. Cells are tile coordinates of the Terrain tilemap of the StoryTrigger's Room.

@export var actors: Array[StoryCutsceneActor] = []
@export var moves: Array[StoryCutsceneMove] = []
## Name of the Room's TileMapLayer that the cells refer to.
@export var terrain_node_name: StringName = &"Terrain"
## Hides the real player while the cutscene plays, since the actors stand in for them.
@export var hide_player := true


## Makes the object that stages this cutscene. A StoryCutscene with its own staging overrides this.
func create_player() -> StoryCutscenePlayer:
	return StoryCutscenePlayer.new()
