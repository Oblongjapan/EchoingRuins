class_name StoryText
extends Resource
## One text display of a StoryTrigger or a boss fight's intro: which frame it appears in, who speaks (Dialogue Box
## only) and the text. They play in order and the player clicks through them.

const Frames = preload("res://Scripts/Management/UI/ManagementFrames.gd")

enum Frame { DIALOGUE_BOX, TUTORIAL_EXPLAINER }
## BOSS is the boss of the fight the text plays in (it falls back to the Warrior icon outside a boss fight).
enum Speaker { ALIEN, SCOUT, WARRIOR, GUARDIAN, MAJ, BOSS }

## DialogueBox.tscn shows a speaker icon next to the text. TutorialExplainer.tscn is a larger frame with only text.
@export var frame := Frame.DIALOGUE_BOX
## Only used by the Dialogue Box.
@export var speaker := Speaker.ALIEN
@export_multiline var text := ""


## The Management tileset frame of the speaker's icon.
func get_speaker_frame(boss: Node = null) -> int:
	match speaker:
		Speaker.SCOUT:
			return Frames.SPEAKER_SCOUT
		Speaker.WARRIOR:
			return Frames.SPEAKER_WARRIOR
		Speaker.GUARDIAN:
			return Frames.SPEAKER_GUARDIAN
		Speaker.MAJ:
			return Frames.SPEAKER_MAJ
		Speaker.BOSS:
			if boss != null and boss.get("speaker_frame") != null:
				return int(boss.get("speaker_frame"))
			return Frames.SPEAKER_WARRIOR
	return Frames.SPEAKER_ALIEN
