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
## Raises the camera this many tiles above where it follows the player before the first text, so the characters
## aren't hidden behind the DialogueBox. The camera still stays inside the level's bounds.
@export_range(0.0, 10.0, 0.5, "suffix:tiles") var camera_raise_tiles := 0.0


## Makes the object that stages this cutscene. A StoryCutscene with its own staging overrides this.
func create_player() -> StoryCutscenePlayer:
	return StoryCutscenePlayer.new()
