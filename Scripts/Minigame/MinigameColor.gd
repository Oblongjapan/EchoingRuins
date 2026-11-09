extends RefCounted
## Shared Color Shift definitions for the Minigame mode. Preload this script; it has no class_name on purpose.

enum Mode { GREEN, RED, BLUE }

const NAMES := ["Green", "Red", "Blue"]
const DISPLAY_COLORS := ["00ff0060", "ff030060", "0003ff60"]


static func next(mode: int) -> int:
	return (mode + 1) % 3


static func previous(mode: int) -> int:
	return (mode + 2) % 3


static func mode_name(mode: int) -> String:
	return NAMES[mode]


static func display_color(mode: int) -> Color:
	return Color.html(DISPLAY_COLORS[mode])
