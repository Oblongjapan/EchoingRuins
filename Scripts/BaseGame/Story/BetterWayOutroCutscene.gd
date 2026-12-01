class_name BetterWayOutroCutscene
extends StoryCutscene
## The cutscene of the Better Way ending's Outro in Ch6Room2, after MAJ is beaten. BetterWayOutroPlayer stages it.


func create_player() -> StoryCutscenePlayer:
	return BetterWayOutroPlayer.new()
