extends Node
## Custom mouse cursor: a default sci-fi pointer, swapped for a "target"
## cursor while hovering something clickable (a rover, a reachable tile to
## dispatch/reroute/queue to - see Main._update_hover and
## Main._find_visible_rover_on_tile).
##
## Point files aren't bundled yet - drop them at the paths below (any PNG
## works; Kenney's CC0 Cursor Pack - https://kenney.nl/assets/cursor-pack -
## is a good fit for the game's look). Missing files just fall back to the
## OS default cursor, so this is safe to ship before the art shows up.

const DEFAULT_CURSOR := "res://assets/cursors/cursor_default.png"
const TARGET_CURSOR := "res://assets/cursors/cursor_target.png"
const HOTSPOT := Vector2(4.0, 4.0)

var _current_path: String = ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_default()

func set_default() -> void:
	_set_cursor(DEFAULT_CURSOR)

func set_target() -> void:
	_set_cursor(TARGET_CURSOR)

func _set_cursor(path: String) -> void:
	if _current_path == path:
		return
	_current_path = path
	if not ResourceLoader.exists(path):
		Input.set_custom_mouse_cursor(null) # falls back to the OS default
		return
	var texture: Texture2D = load(path)
	Input.set_custom_mouse_cursor(texture, Input.CURSOR_ARROW, HOTSPOT)
