@tool
class_name SoundLevels
extends Resource
## The volume of every sound in the game, in dB, kept in res://Audio/SoundLevels.tres. Edit them in the Inspector or with
## the Sound Levels panel at the bottom of the editor (addons/sound_level_mixer), which can play the sounds to compare them.
## To add a sound: add an export named "<key>_db" and an entry in SOUNDS, then play it with SoundLevels.db(&"<key>").

const PATH := "res://Audio/SoundLevels.tres"
const MIN_DB := -40.0
const MAX_DB := 24.0
## "path" is the audio file the sound plays; sounds that are generated in code leave it empty and set "generator".
const SOUNDS := [
	{"key": &"shifting_bgm", "group": "Music", "label": "Shifting BGM (default level music)", "path": "res://Audio/Music/ShiftingBGM.wav"},
	{"key": &"boss_bgm", "group": "Music", "label": "Boss battle", "path": "res://Audio/Music/Boss battle music.wav"},
	{"key": &"menu_bgm", "group": "Music", "label": "Main menu", "path": "res://Audio/Music/Intro Loop + 8 bars intro.mp3"},
	{"key": &"furnace_bgm", "group": "Music", "label": "Furnace Room", "path": "res://Audio/Music/Furnace Room.mp3"},
	{"key": &"mining_bgm", "group": "Music", "label": "Mining Sector", "path": "res://Audio/Music/Mining Sector.mp3"},
	{"key": &"maj_stronghold_bgm", "group": "Music", "label": "MAJ Stronghold", "path": "res://Audio/Music/MAJ STRONGHOLD.mp3"},
	{"key": &"unlock_robot", "group": "Cinematics", "label": "Unlock robot", "path": "res://Audio/Music/Unlock RObot.wav"},
	{"key": &"ui_click", "group": "UI", "label": "UI click", "path": "res://Audio/SFX/Switch trigger.wav"},
	{"key": &"recording_tick", "group": "UI", "label": "Recording tick", "generator": &"recording_tick"},
	{"key": &"take_damage", "group": "Gameplay", "label": "Take damage (player, enemies, bosses)", "path": "res://Audio/SFX/TakeDamage.mp3"},
	{"key": &"scout_jump", "group": "Gameplay", "label": "Scout jump", "path": "res://Audio/SFX/Jump.wav"},
	{"key": &"shield_block", "group": "Gameplay", "label": "Shield block", "path": "res://Audio/SFX/Shield Block.wav"},
	{"key": &"sword_strike", "group": "Gameplay", "label": "Sword strike", "path": "res://Audio/SFX/Sword Strike.wav"},
	{"key": &"lunge_strike_1", "group": "Gameplay", "label": "Lunge strike 1", "path": "res://Audio/SFX/Lunge strike 1.wav"},
	{"key": &"lunge_strike_2", "group": "Gameplay", "label": "Lunge strike 2", "path": "res://Audio/SFX/Lunge strike 2.wav"},
	{"key": &"lunge_strike_3", "group": "Gameplay", "label": "Lunge strike 3", "path": "res://Audio/SFX/Lunge strike 3.wav"},
	{"key": &"dying", "group": "Gameplay", "label": "Dying", "path": "res://Audio/SFX/Dying.mp3"},
	{"key": &"collectible_pickup", "group": "Gameplay", "label": "Collectible pickup", "path": "res://Audio/Music/Collectiblepickup.wav"},
	{"key": &"door_open", "group": "Objects", "label": "Door opening", "path": "res://Audio/SFX/Door opening.wav"},
	{"key": &"switch_trigger", "group": "Objects", "label": "Switch trigger", "path": "res://Audio/SFX/Switch trigger.wav"},
	{"key": &"fire", "group": "Objects", "label": "Fire thrower", "path": "res://Audio/SFX/Fire.wav"},
	{"key": &"steam", "group": "Objects", "label": "Fire thrower steam", "path": "res://Audio/SFX/Steam.wav"},
]

static var _shared: SoundLevels

@export_group("Music")
@export_range(-40.0, 24.0, 0.1, "suffix:dB") var shifting_bgm_db := -8.0
@export_range(-40.0, 24.0, 0.1, "suffix:dB") var boss_bgm_db := 0.0
@export_range(-40.0, 24.0, 0.1, "suffix:dB") var menu_bgm_db := 0.0
@export_range(-40.0, 24.0, 0.1, "suffix:dB") var furnace_bgm_db := 0.0
@export_range(-40.0, 24.0, 0.1, "suffix:dB") var mining_bgm_db := 8.0
@export_range(-40.0, 24.0, 0.1, "suffix:dB") var maj_stronghold_bgm_db := 0.0
@export_group("Cinematics")
@export_range(-40.0, 24.0, 0.1, "suffix:dB") var unlock_robot_db := 0.0
@export_group("UI")
@export_range(-40.0, 24.0, 0.1, "suffix:dB") var ui_click_db := 0.0
@export_range(-40.0, 24.0, 0.1, "suffix:dB") var recording_tick_db := 0.0
@export_group("Gameplay")
@export_range(-40.0, 24.0, 0.1, "suffix:dB") var take_damage_db := 0.0
@export_range(-40.0, 24.0, 0.1, "suffix:dB") var scout_jump_db := 0.0
@export_range(-40.0, 24.0, 0.1, "suffix:dB") var shield_block_db := 0.0
@export_range(-40.0, 24.0, 0.1, "suffix:dB") var sword_strike_db := 0.0
@export_range(-40.0, 24.0, 0.1, "suffix:dB") var lunge_strike_1_db := 0.0
@export_range(-40.0, 24.0, 0.1, "suffix:dB") var lunge_strike_2_db := 0.0
@export_range(-40.0, 24.0, 0.1, "suffix:dB") var lunge_strike_3_db := 0.0
@export_range(-40.0, 24.0, 0.1, "suffix:dB") var dying_db := 0.0
@export_range(-40.0, 24.0, 0.1, "suffix:dB") var collectible_pickup_db := 0.0
@export_group("Objects")
@export_range(-40.0, 24.0, 0.1, "suffix:dB") var door_open_db := 0.0
@export_range(-40.0, 24.0, 0.1, "suffix:dB") var switch_trigger_db := 0.0
@export_range(-40.0, 24.0, 0.1, "suffix:dB") var fire_db := 0.0
@export_range(-40.0, 24.0, 0.1, "suffix:dB") var steam_db := 0.0

## The level in dB of the sound with this key (an entry of SOUNDS), as saved in PATH.
static func db(key: StringName) -> float:
	if _shared == null:
		_shared = load(PATH) as SoundLevels
		if _shared == null:
			_shared = SoundLevels.new()
	return float(_shared.get(String(key) + "_db"))
