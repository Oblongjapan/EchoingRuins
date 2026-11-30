class_name StoryText
extends Resource
## One text display of a StoryTrigger or a boss fight's intro: which frame it appears in, who speaks (Dialogue Box
## only) and the text. They play in order and the player clicks through them.

const Frames = preload("res://Scripts/Management/UI/ManagementFrames.gd")

enum Frame { DIALOGUE_BOX, TUTORIAL_EXPLAINER }
## BOSS is the boss of the fight the text plays in (it falls back to the Warrior icon outside a boss fight).
enum Speaker { ALIEN, SCOUT, WARRIOR, GUARDIAN, MAJ, BOSS }
## Frame indices in row-major order from the Dialogue Box's 3-by-2 icon sheet.
enum DialogueIcon { SCOUT, WARRIOR, GUARDIAN, ALIEN, MAJ }

## DialogueBox.tscn shows a speaker icon next to the text. TutorialExplainer.tscn is a larger frame with only text.
@export var frame := Frame.DIALOGUE_BOX
## Only used by the Dialogue Box.
@export var speaker := Speaker.ALIEN
@export_multiline var text := ""


## The Dialogue Box sprite-sheet frame for the speaker's icon.
func get_speaker_frame(boss: Node = null) -> int:
	match speaker:
		Speaker.SCOUT:
			return DialogueIcon.SCOUT
		Speaker.WARRIOR:
			return DialogueIcon.WARRIOR
		Speaker.GUARDIAN:
			return DialogueIcon.GUARDIAN
		Speaker.MAJ:
			return DialogueIcon.MAJ
		Speaker.BOSS:
			if boss != null and boss.get("speaker_frame") != null:
				match int(boss.get("speaker_frame")):
					Frames.SPEAKER_SCOUT:
						return DialogueIcon.SCOUT
					Frames.SPEAKER_WARRIOR:
						return DialogueIcon.WARRIOR
					Frames.SPEAKER_GUARDIAN:
						return DialogueIcon.GUARDIAN
					Frames.SPEAKER_MAJ:
						return DialogueIcon.MAJ
					Frames.SPEAKER_ALIEN:
						return DialogueIcon.ALIEN
			return DialogueIcon.WARRIOR
	return DialogueIcon.ALIEN
