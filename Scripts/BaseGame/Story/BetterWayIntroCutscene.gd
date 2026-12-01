class_name BetterWayIntroCutscene
extends StoryCutscene
## The cutscene of the Better Way ending's Intro in Ch6Room2, before the fight against MAJ. It has no actors of its own to
## place on the Terrain: BetterWayIntroPlayer stages everything (see it for the order of events).


func create_player() -> StoryCutscenePlayer:
	return BetterWayIntroPlayer.new()
