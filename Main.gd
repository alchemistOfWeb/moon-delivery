extends Node3D
## Wires the whole game together: applies the chosen planet size, builds the
## world (nav graph, base, starting rover, pre-placed settlements), drives
## the orbit camera, and turns raw mouse input into rover selection/dispatch
## with risk-bucket tile coloring and hover path preview.

const ROVER_SCENE := preload("res://entities/Rover.tscn")

const ITEM_RESOURCE_PATHS := [
	"res://resources/items/oxygen.tres",
	"res://resources/items/water.tres",
	"res://resources/items/food.tres",
	"res://resources/items/parts.tres",
	"res://resources/items/tools.tres",
]
const ROVER_TYPE_PATHS := [
	"res://resources/rovers/scout.tres",
	"res://resources/rovers/hauler.tres",
	"res://resources/rovers/heavy_hauler.tres",
]

const DRAG_THRESHOLD := 6.0
const ORBIT_SPEED := 0.01
const ZOOM_STEP_FACTOR := 0.3
const PLANET_ROTATION_PERIOD_SEC := 360.0 ## 1 revolution per 6 minutes

var moon: Moon
var rovers_container: Node3D
var _sun: DirectionalLight3D
var _sun_global_transform: Transform3D

@onready var camera_rig: Node3D = $CameraRig
@onready var camera: Camera3D = $CameraRig/Camera3D
@onready var pause_menu: PauseMenu = $PauseMenu
@onready var end_screen: EndScreen = $EndScreen
@onready var inventory_popup: InventoryPopup = $InventoryPopup
@onready var rover_shop_popup: RoverShopPopup = $RoverShopPopup
@onready var investment_popup: InvestmentPopup = $InvestmentPopup
@onready var rules_popup: RulesPopup = $RulesPopup
@onready var order_banner: OrderBanner = $OrderBanner
@onready var risk_label: Label3D = $RiskLabel

var selected_rover: Rover

var _yaw: float = 0.0
var _pitch: float = -0.5
var _zoom_distance: float = 0.0
var _min_zoom: float = 0.0
var _max_zoom: float = 0.0

var _dragging: bool = false
var _drag_button: int = -1
var _drag_start: Vector2 = Vector2.ZERO
var _drag_moved: bool = false
var _last_mouse: Vector2 = Vector2.ZERO

func _ready() -> void:
	## Each planet size is its own hand-editable scene (world/Planet*.tscn) -
	## picking one at runtime, not scaling a single shared world.
	var planet_scene: PackedScene = load(GameState.planet_scene_path())
	moon = planet_scene.instantiate()
	add_child(moon)
	rovers_container = moon.get_node("RoversContainer")
	_sun = moon.get_node("Sun")
	_sun_global_transform = _sun.global_transform

	GameState.moon = moon
	GameState.base_direction = moon.tiles[moon.find_nearest_tile_index(Vector3.UP)].direction
	GameState.base_tile_index = moon.find_nearest_tile_index(GameState.base_direction)
	GameState.item_defs = _load_items(ITEM_RESOURCE_PATHS)
	GameState.rover_types = _load_rover_types(ROVER_TYPE_PATHS)

	var nav := NavGraph.new()
	nav.build(moon)
	GameState.nav_graph = nav

	_spawn_rover(GameState.rover_types[0])
	_setup_camera()
	order_banner.setup(camera)
	risk_label.visible = false
	MusicPlayer.play_gameplay()
	rules_popup.open()

	EventBus.rover_selected.connect(_on_rover_selected)
	EventBus.rover_deselected.connect(_on_rover_deselected)
	EventBus.rover_type_selected_for_purchase.connect(_on_rover_type_purchase)
	EventBus.rover_lost.connect(_on_rover_lost)

func _process(delta: float) -> void:
	camera_rig.rotation = Vector3(_pitch, _yaw, 0.0)
	camera.position = Vector3(0, 0, _zoom_distance)

	## The whole planet (mesh, base, settlements, rovers - everything parented
	## under `moon`) spins together; the sun is also a child of `moon` (see
	## world/Planet*.tscn) so it gets reset to its original world transform
	## every frame to stay fixed in space instead of spinning along with it.
	moon.rotate_y(TAU / PLANET_ROTATION_PERIOD_SEC * delta)
	_sun.global_transform = _sun_global_transform
	GameState.sun_direction = _sun.global_transform.basis.z.normalized()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_handle_cancel()
		return
	if get_tree().paused:
		return
	if event is InputEventMouseButton:
		_handle_mouse_button(event)
	elif event is InputEventMouseMotion:
		_handle_mouse_motion(event)

## Esc priority: close whichever popup is currently on top first, one layer
## at a time, so repeated Esc presses always step back toward gameplay
## instead of skipping straight past an open submenu into a broken state -
## and a second Esc from the bare pause menu lands on pause_menu.toggle(),
## which closes it exactly like pressing "Продолжить". Settings can be
## dismissed even from the end screen; everything else is frozen once the
## run has actually ended.
func _handle_cancel() -> void:
	if rules_popup.visible:
		rules_popup.close()
		return
	if end_screen.settings_menu.visible:
		end_screen.settings_menu.close()
		return
	if end_screen.visible:
		return
	if pause_menu.settings_menu.visible:
		pause_menu.settings_menu.close()
		return
	if investment_popup.visible:
		investment_popup.close()
		return
	if rover_shop_popup.visible:
		rover_shop_popup.close()
		return
	if inventory_popup.visible:
		inventory_popup.close()
		return
	pause_menu.toggle()

func _load_items(paths: Array) -> Array[ItemDef]:
	var out: Array[ItemDef] = []
	for p in paths:
		out.append(load(p))
	return out

func _load_rover_types(paths: Array) -> Array[RoverData]:
	var out: Array[RoverData] = []
	for p in paths:
		out.append(load(p))
	return out

func _spawn_rover(data: RoverData) -> void:
	var rover: Rover = ROVER_SCENE.instantiate()
	rovers_container.add_child(rover)
	rover.setup(data)
	GameState.rovers.append(rover)
	EventBus.rover_purchased.emit(rover)

func _setup_camera() -> void:
	_zoom_distance = moon.base_radius * 3.2
	_min_zoom = moon.base_radius * 1.7
	_max_zoom = moon.base_radius * 6.0

func _on_rover_selected(rover: Rover) -> void:
	selected_rover = rover
	moon.set_risk_highlight(true)
	moon.clear_path_overlay()
	risk_label.visible = false
	_focus_camera_on_direction((rover.global_position - moon.global_position).normalized())

func _on_rover_deselected() -> void:
	selected_rover = null
	moon.set_risk_highlight(false)
	moon.clear_path_overlay()
	risk_label.visible = false

func _on_rover_lost(rover: Rover, _reason: String) -> void:
	GameState.rovers.erase(rover)
	if selected_rover == rover:
		EventBus.rover_deselected.emit()

func _on_rover_type_purchase(data: RoverData) -> void:
	if GameState.rovers.size() >= GameState.MAX_ROVER_SLOTS:
		return
	var cost := GameState.rover_purchase_cost(data)
	if not GameState.can_afford(cost):
		return
	GameState.spend(cost)
	_spawn_rover(data)

func _focus_camera_on_direction(dir: Vector3) -> void:
	var d := dir.normalized()
	var target_pitch := -asin(clampf(d.y, -1.0, 1.0))
	var target_yaw := atan2(d.x, d.z)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "_yaw", target_yaw, 0.5)
	tween.tween_property(self, "_pitch", target_pitch, 0.5)

func _handle_mouse_button(event: InputEventMouseButton) -> void:
	if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
		_zoom_distance = clampf(_zoom_distance - moon.base_radius * ZOOM_STEP_FACTOR, _min_zoom, _max_zoom)
		return
	if event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
		_zoom_distance = clampf(_zoom_distance + moon.base_radius * ZOOM_STEP_FACTOR, _min_zoom, _max_zoom)
		return
	if event.button_index != MOUSE_BUTTON_LEFT and event.button_index != MOUSE_BUTTON_RIGHT:
		return

	if event.pressed:
		_dragging = true
		_drag_button = event.button_index
		_drag_start = event.position
		_drag_moved = false
		_last_mouse = event.position
	elif _drag_button == event.button_index:
		if not _drag_moved:
			_handle_click(event.button_index, event.position, event.shift_pressed)
		_dragging = false
		_drag_button = -1

func _handle_mouse_motion(event: InputEventMouseMotion) -> void:
	if _dragging:
		var delta: Vector2 = event.position - _last_mouse
		_last_mouse = event.position
		if event.position.distance_to(_drag_start) > DRAG_THRESHOLD:
			_drag_moved = true
		if _drag_moved:
			_yaw -= delta.x * ORBIT_SPEED
			_pitch = clampf(_pitch - delta.y * ORBIT_SPEED, -1.4, 1.4)
	else:
		_update_hover(event.position, event.shift_pressed)

func _handle_click(button: int, screen_pos: Vector2, shift_held: bool) -> void:
	if button == MOUSE_BUTTON_RIGHT:
		if selected_rover:
			EventBus.rover_deselected.emit()
		return

	var hit_dir := Moon.raycast_sphere(camera, screen_pos, moon.global_position, moon.base_radius)
	if hit_dir == Vector3.ZERO:
		return
	var tile_idx := moon.find_nearest_tile_index(_to_moon_local(hit_dir))
	if tile_idx < 0:
		return

	var clicked_rover := _find_visible_rover_on_tile(tile_idx)
	if clicked_rover:
		EventBus.rover_selected.emit(clicked_rover)
		return

	if selected_rover == null:
		return
	var target_dir: Vector3 = moon.tiles[tile_idx].direction
	## Moving already: shift queues an extra leg after whatever's planned,
	## plain click reroutes (finishes the current hop, then bends onto the
	## new path - see Rover.redirect_to). Otherwise it's a fresh dispatch.
	if selected_rover.state == Rover.State.MOVING:
		if shift_held:
			selected_rover.queue_to(target_dir)
		else:
			selected_rover.redirect_to(target_dir)
		risk_label.visible = false
		return
	if selected_rover.dispatch_to(target_dir):
		risk_label.visible = false

## World-space raycast hits vs. moon-local tile directions: converts one to
## the other so picking still lands on the right tile as the planet spins.
func _to_moon_local(world_dir: Vector3) -> Vector3:
	return moon.global_transform.basis.inverse() * world_dir

## Target cursor over anything clickable-with-intent: a selectable rover, or
## (with one already selected) a tile you could dispatch/reroute/queue to.
func _update_hover_cursor(tile_idx: int) -> void:
	if _find_visible_rover_on_tile(tile_idx):
		CursorManager.set_target()
		return
	if selected_rover != null and not moon.tiles[tile_idx].is_impassable():
		CursorManager.set_target()
		return
	CursorManager.set_default()

func _find_visible_rover_on_tile(tile_idx: int) -> Rover:
	for r: Rover in GameState.rovers:
		if r.state != Rover.State.MOVING and r.state != Rover.State.STOPPED:
			continue
		if moon.find_nearest_tile_index(r.direction) == tile_idx:
			return r
	return null

## Live path preview: while a rover is selected, hovering a reachable tile
## shows the route (white border, point 3) and the aggregate loss chance for
## it. Two modes once the rover is already MOVING:
## - plain hover: previews a reroute (Rover.redirect_to) from the rover's
##   current live position straight to the hovered tile.
## - Shift held: previews a queued leg (Rover.queue_to) instead - the overlay
##   shows the current committed path *plus* a new segment from wherever
##   it/the queue currently ends to the hovered tile, so you can see both the
##   trip already underway and the one you're about to add.
func _update_hover(screen_pos: Vector2, shift_held: bool) -> void:
	var hit_dir := Moon.raycast_sphere(camera, screen_pos, moon.global_position, moon.base_radius)
	if hit_dir == Vector3.ZERO:
		risk_label.visible = false
		moon.clear_path_overlay()
		CursorManager.set_default()
		return
	var tile_idx := moon.find_nearest_tile_index(_to_moon_local(hit_dir))
	if tile_idx < 0:
		risk_label.visible = false
		moon.clear_path_overlay()
		CursorManager.set_default()
		return
	_update_hover_cursor(tile_idx)

	## No rover selected (or the tile's unreachable/impassable): just show
	## what's on the tile - terrain type and its own risk - with no route
	## implied. A selected, movable rover upgrades this to the full
	## reroute/queue path preview below.
	if selected_rover == null or moon.tiles[tile_idx].is_impassable():
		moon.clear_path_overlay()
		_show_tile_info(tile_idx)
		return

	if shift_held and selected_rover.state == Rover.State.MOVING:
		_update_queue_hover(tile_idx)
	else:
		_update_redirect_hover(tile_idx)

func _update_redirect_hover(tile_idx: int) -> void:
	var tile_path := GameState.nav_graph.find_tile_path(selected_rover.direction, moon.tiles[tile_idx].direction)
	if tile_path.is_empty():
		risk_label.visible = false
		moon.clear_path_overlay()
		return
	moon.set_path_overlay(tile_path)
	var risk := NavGraph.aggregate_risk(moon, tile_path)
	_show_risk_label(tile_idx, risk)

func _update_queue_hover(tile_idx: int) -> void:
	var anchor_dir := selected_rover.queue_anchor_direction()
	var extra_path := GameState.nav_graph.find_tile_path(anchor_dir, moon.tiles[tile_idx].direction)
	if extra_path.is_empty():
		risk_label.visible = false
		moon.clear_path_overlay()
		return

	var combined := PackedInt32Array(selected_rover.path)
	## extra_path starts at the anchor tile - when nothing's queued yet that's
	## the same tile the current path already ends on, so drop the duplicate.
	var start := 1 if (selected_rover.queued_directions.is_empty() and not combined.is_empty()) else 0
	for i in range(start, extra_path.size()):
		combined.append(extra_path[i])

	moon.set_path_overlay(combined)
	var risk := NavGraph.aggregate_risk(moon, extra_path)
	_show_risk_label(tile_idx, risk)

func _show_risk_label(tile_idx: int, risk: float) -> void:
	_position_tile_label(tile_idx)
	var lines: Array[String] = [Settings.t("risk_total", [int(round(risk * 100.0))])]
	var terrain := _terrain_label(moon.tiles[tile_idx].visual_variant)
	if terrain != "":
		lines.append(terrain)
	risk_label.text = "\n".join(lines)
	risk_label.visible = true

## Plain hover info with no rover selected (or no route implied) - the
## tile's own terrain type and, if any, its own risk percent. Point 4.
func _show_tile_info(tile_idx: int) -> void:
	var tile := moon.tiles[tile_idx]
	var lines: Array[String] = []
	var terrain := _terrain_label(tile.visual_variant)
	if terrain != "":
		lines.append(terrain)
	if tile.risk > 0.0:
		lines.append(Settings.t("risk_total", [int(round(tile.risk))]))
	if lines.is_empty():
		risk_label.visible = false
		return
	_position_tile_label(tile_idx)
	risk_label.text = "\n".join(lines)
	risk_label.visible = true

func _position_tile_label(tile_idx: int) -> void:
	var dir: Vector3 = moon.tiles[tile_idx].direction.normalized()
	risk_label.global_position = moon.to_global(dir * (moon.base_radius * 1.05))

func _terrain_label(variant: HexTile.VisualVariant) -> String:
	match variant:
		HexTile.VisualVariant.MOUNTAIN:
			return Settings.t("terrain_mountain")
		HexTile.VisualVariant.TALL_MOUNTAINS:
			return Settings.t("terrain_tall_mountains")
		HexTile.VisualVariant.CRATERS:
			return Settings.t("terrain_craters")
		HexTile.VisualVariant.BIG_CRATER:
			return Settings.t("terrain_big_crater")
		HexTile.VisualVariant.BUGS_RED:
			return Settings.t("terrain_bugs_red")
		HexTile.VisualVariant.BUGS_YELLOW:
			return Settings.t("terrain_bugs_yellow")
		HexTile.VisualVariant.BUGS_PURPLE:
			return Settings.t("terrain_bugs_purple")
	return ""
