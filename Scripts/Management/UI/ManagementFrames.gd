extends RefCounted
## Frame numbers of "new management tileset.png" (3 columns x 9 rows) as used by the ManagementTiles.
## See DesignDocs/Management Mode Upates.txt.

## Top corner of Task menus. Activating a tile showing it goes back.
const BACK := 0
## Backdrop for text spanning 2 or 3 tiles of a row, such as a Task header.
const H_EDGE := 1
## Backdrop for text spanning 2 or 3 tiles of a column.
const V_EDGE := 2
## General backdrop for text and buttons.
const BACKGROUND := 3

const STAR_FILL := [4, 5]
## Star Path frames. Each has an occupied twin 3 frames later (STAR_PATH 6 -> occupied 9, 7 -> 10, 8 -> 11).
const STAR_PATH := [6, 7, 8]
const OCCUPIED_OFFSET := 3

## First of the 9 Map tiles, ordered 7 8 9 / 4 5 6 / 1 2 3.
const MAP_FIRST := 12
const EARTH := 21

const SPEAKER_ALIEN := 22
const SPEAKER_SCOUT := 23
const SPEAKER_WARRIOR := 24
const SPEAKER_GUARDIAN := 25
const SPEAKER_MAJ := 26


static func occupied(path_frame: int) -> int:
	return path_frame + OCCUPIED_OFFSET


## Map tile frame for a numpad tile (7 8 9 / 4 5 6 / 1 2 3).
static func map_frame(tile: int) -> int:
	var row := 2 - floori((tile - 1) / 3.0)
	var column := (tile - 1) % 3
	return MAP_FIRST + row * 3 + column
