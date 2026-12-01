class_name MultiEndingCutscene
extends StoryCutscene
## The cutscene of Ch1Room3 where the Alien meets the Scout and the Time Shifted Warrior and Guardian before the
## final chapter. Nobody moves; they just stand where they are while the player clicks through the text.

func _init() -> void:
	camera_raise_tiles = 2.0
	actors = [
		_actor(&"alien", StoryCutsceneActor.Form.ALIEN, false, Vector2i(15, 30), true),
		_actor(&"scout", StoryCutsceneActor.Form.SCOUT, false, Vector2i(17, 26), false),
		_actor(&"warrior", StoryCutsceneActor.Form.WARRIOR, true, Vector2i(13, 28), true),
		_actor(&"guardian", StoryCutsceneActor.Form.GUARDIAN, true, Vector2i(19, 28), false),
	]


static func _actor(
	actor_id: StringName,
	form: StoryCutsceneActor.Form,
	shader: bool,
	cell: Vector2i,
	right: bool,
) -> StoryCutsceneActor:
	var actor := StoryCutsceneActor.new()
	actor.id = actor_id
	actor.form = form
	actor.timeshift_shader = shader
	actor.start_cell = cell
	actor.facing_right = right
	return actor
