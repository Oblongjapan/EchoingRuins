@tool
extends Area2D
## Place this in a Room to start a boss fight. When the player walks into the trigger area it spawns
## the chosen boss at BossSpawnPoint, plays a short dialogue (the player and boss can't act during it),
## then starts the combat. Resize the CollisionShape2D so the player has to pass through it on the way
## into the boss room, and move BossSpawnPoint to where the boss's body center should start.
##
## The fight can be started again after the player respawns, until the boss is defeated.

signal boss_defeated

const DIALOGUE_SCRIPT := preload("res://Scripts/BaseGame/UI/BossDialogue.gd")

## Which boss appears. Any scene whose script extends BossEnemy.gd works.
@export var boss_scene: PackedScene
@export_group("Intro Dialogue")
@export_multiline var alien_text := "Boss Intro Text 1"
@export_multiline var boss_text := "Boss Intro Text 2"
@export_group("")

var _fight_started := false
var _is_boss_defeated := false
var _boss: Node

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	set_process(false)
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node2D) -> void:
	if _fight_started or _is_boss_defeated or body != RoomUtil.get_active_player(get_tree()):
		return
	_fight_started = true
	_start_fight.call_deferred()

func _start_fight() -> void:
	var boss: Node = null
	if boss_scene != null:
		boss = boss_scene.instantiate()
	if boss == null or not boss is Node2D or not boss.has_method("begin_combat"):
		push_error("%s: boss_scene must be a boss scene." % name)
		if boss != null:
			boss.queue_free()
		_fight_started = false
		return
	_boss = boss
	boss.connect("defeated", _on_boss_defeated)
	get_parent().add_child(boss)
	(boss as Node2D).global_position = ($BossSpawnPoint as Node2D).global_position
	boss.reset_physics_interpolation()

	var game := get_tree().get_first_node_in_group("game")
	if game != null and game.has_signal("player_respawned") and not game.is_connected("player_respawned", _on_player_respawned):
		game.connect("player_respawned", _on_player_respawned)

	var dialogue := DIALOGUE_SCRIPT.new()
	add_child(dialogue)
	get_tree().paused = true
	await dialogue.play([alien_text, boss_text])
	dialogue.queue_free()
	get_tree().paused = false
	if is_instance_valid(boss):
		boss.call("begin_combat")

func _on_boss_defeated(_defeated_boss: Node) -> void:
	_is_boss_defeated = true
	boss_defeated.emit()

# If the player dies mid-fight the boss is removed and the trigger is armed again.
func _on_player_respawned() -> void:
	if _is_boss_defeated or not _fight_started:
		return
	if is_instance_valid(_boss):
		_boss.queue_free()
	_boss = null
	_fight_started = false

# Editor-only marker for the boss spawn point.
func _draw() -> void:
	if not Engine.is_editor_hint():
		return
	var spawn := get_node_or_null("BossSpawnPoint") as Node2D
	if spawn != null:
		draw_circle(spawn.position, 4.0, Color(1.0, 0.3, 0.3, 0.9))
		draw_line(Vector2.ZERO, spawn.position, Color(1.0, 0.3, 0.3, 0.4), 1.0)

func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		queue_redraw()
