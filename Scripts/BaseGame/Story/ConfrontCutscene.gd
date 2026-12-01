class_name ConfrontCutscene
extends StoryCutscene
## The cutscene of the Confront ending's Intro and Outro in Ch6Room2, around the fight against MAJ. It has no actors of
## its own to place on the Terrain: ConfrontPlayer stages everything (see it for the details).

## Plays after the fight instead of before it.
@export var is_outro := false


func create_player() -> StoryCutscenePlayer:
	return ConfrontPlayer.new()
