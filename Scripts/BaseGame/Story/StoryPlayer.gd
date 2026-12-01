class_name StoryPlayer
extends RefCounted
## Plays a list of StoryTexts: each one in the frame (Dialogue Box or Tutorial Explainer) it asks for, one after the
## other as the player clicks through them. The caller pauses the game around it.

const DIALOGUE_SCENE := preload("res://Scenes/BaseGame/UI/DialogueBox.tscn")
const TUTORIAL_SCENE := preload("res://Scenes/BaseGame/UI/TutorialExplainer.tscn")
## Seconds after a text appears during which clicks are ignored, so a double click can't skip it.
const DEFAULT_CLICK_COOLDOWN := 0.3
## The overlays of a playing StoryPlayer are in this group, so other UI can wait for the text to finish.
const TEXT_BOX_GROUP := &"text_box"


## Shows `texts` (Array of StoryText) and returns once the last one is dismissed. `host` gives the overlays a place
## in the tree. `boss` is the speaker of StoryText.Speaker.BOSS. A cutscene player moves its actors before each text.
static func play(
	host: Node,
	texts: Array,
	click_cooldown := DEFAULT_CLICK_COOLDOWN,
	boss: Node = null,
	cutscene: StoryCutscenePlayer = null,
) -> void:
	var cooldown_msec := roundi(click_cooldown * 1000.0)
	var dialogue = null
	var tutorial = null
	if cutscene != null:
		cutscene.texts = texts
	for index in texts.size():
		if cutscene != null:
			if cutscene.hides_text_during_moves():
				for overlay in [dialogue, tutorial]:
					if overlay != null:
						overlay.hide_box()
			await cutscene.run_moves(index)
		var entry := texts[index] as StoryText
		if entry == null:
			continue
		if entry.frame == StoryText.Frame.TUTORIAL_EXPLAINER:
			if dialogue != null:
				dialogue.hide_box()
			if tutorial == null:
				tutorial = TUTORIAL_SCENE.instantiate()
				tutorial.add_to_group(TEXT_BOX_GROUP)
				host.add_child(tutorial)
			await tutorial.show_line({"text": entry.text}, cooldown_msec)
		else:
			if tutorial != null:
				tutorial.hide_box()
			if dialogue == null:
				dialogue = DIALOGUE_SCENE.instantiate()
				dialogue.add_to_group(TEXT_BOX_GROUP)
				host.add_child(dialogue)
				if cutscene != null and cutscene.uses_bottom_dialogue():
					dialogue.set_bottom_aligned(true)
			await dialogue.show_line({"text": entry.text, "speaker": entry.get_speaker_frame(boss)}, cooldown_msec)
	for overlay in [dialogue, tutorial]:
		if overlay != null:
			overlay.queue_free()
	await settle_input(host)


## Waits until the press that dismissed a text has passed for the game's own input polling, so it doesn't also
## make the character attack or an object react when the game resumes.
static func settle_input(host: Node) -> void:
	var tree := host.get_tree()
	await tree.physics_frame
	await tree.physics_frame
