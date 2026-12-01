class_name SparkshiftCinematic
extends Node2D
## The cinematic an UnlockRobot plays: the screen fades to black, the AnimatedSprite2D plays the animation named after
## the unlocked robot ("Scout", "Warrior", "Guardian") and holds its last frame, then the cinematic fades away into the
## game scene underneath. The caller runs the three steps in order and unpauses the game afterwards.

const FADE_TO_BLACK_SECONDS := 1.0
const FADE_INTO_GAME_SECONDS := 1

@onready var _sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var _backdrop: ColorRect = $Backdrop
@onready var _fade: ColorRect = $Fade


func has_animation(animation: StringName) -> bool:
	return ($AnimatedSprite2D as AnimatedSprite2D).sprite_frames.has_animation(animation)


## Fades the game to black over FADE_TO_BLACK_SECONDS.
func fade_to_black() -> void:
	var tween := create_tween()
	tween.tween_property(_fade, "color:a", 1.0, FADE_TO_BLACK_SECONDS)
	await tween.finished


## Plays the animation from the black screen and returns once its last frame is showing, which then stays on screen.
func play_unlock(animation: StringName) -> void:
	_backdrop.show()
	_sprite.show()
	_fade.color.a = 0.0
	_sprite.play(animation)
	await _sprite.animation_finished


## Fades the held last frame away over FADE_INTO_GAME_SECONDS, revealing the game scene.
func fade_into_game() -> void:
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, FADE_INTO_GAME_SECONDS)
	await tween.finished
