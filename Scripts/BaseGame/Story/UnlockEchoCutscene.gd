class_name UnlockEchoCutscene
extends StoryCutscene
## The cutscene of a StoryTrigger that plays right after an UnlockRobot was used: the Alien talks to the echo of the
## form that was just unlocked, standing on the terrain next to the UnlockRobot. UnlockEchoPlayer stages it, so the
## Actors, Moves and Terrain Node Name of the base cutscene aren't used.
##
## Each echo fades in before the first text its form speaks (see StoryText.speaker), and the Alien turns to face
## whoever speaks.

## The form of the echo the Alien faces from the start.
@export var echo_form := StoryCutsceneActor.Form.WARRIOR
## Adds a second echo standing behind the Alien, which the Alien turns around to face when it speaks.
@export var has_behind_echo := false
@export var behind_echo_form := StoryCutsceneActor.Form.SCOUT
## Terrain row of the cells everybody stands in, with their feet on the bottom edge of the cell (the floor is the tile
## below). Use it when the floor under the UnlockRobot isn't the one they should stand on. -1 finds the floor by itself.
@export var stand_cell_row := -1


func create_player() -> StoryCutscenePlayer:
	return UnlockEchoPlayer.new()
