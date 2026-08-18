extends Node3D
## Wires the whole game together: builds the world (moon, nav graph, base,
## starting rover, building spawner), drives the orbit camera, and turns raw
## mouse input into rover selection/dispatch.

const ROVER_SCENE := preload("res://entities/Rover.tscn")
const BASE_MODEL_PATH := "res://assets/kenney_space_kit/Models/GLTF format/hangar_largeA.glb"
const MOON_PICK_LAYER := 2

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
const BUILDING_PICK_ANGLE := 0.22
const ORBIT_SPEED := 0.01
const ZOOM_STEP_FACTOR := 0.3

@onready var moon: Moon = $Moon
@onready var buildings_container: Node3D = $Moon/BuildingsContainer
@onready var rovers_container: Node3D = $Moon/RoversContainer
@onready var building_spawner: BuildingSpawner = $BuildingSpawner
@onready var camera_rig: Node3D = $CameraRig
@onready var camera: Camera3D = $CameraRig/Camera3D
@onready var pause_menu: PauseMenu = $PauseMenu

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
	GameState.moon = moon
	GameState.item_defs = _load_items(ITEM_RESOURCE_PATHS)
	GameState.rover_types = _load_rover_types(ROVER_TYPE_PATHS)

	var nav := NavGraph.new()
	nav.build(moon)
	GameState.nav_graph = nav

	_build_base()
	building_spawner.initialize(buildings_container)
	_spawn_rover(GameState.rover_types[0])
	_setup_camera()

	EventBus.rover_selected.connect(_on_rover_selected)
	EventBus.rover_deselected.connect(_on_rover_deselected)
	EventBus.return_to_base_requested.connect(_on_return_requested)
	EventBus.rover_type_selected_for_purchase.connect(_on_rover_type_purchase)

func _process(_delta: float) -> void:
	camera_rig.rotation = Vector3(_pitch, _yaw, 0.0)
	camera.position = Vector3(0, 0, _zoom_distance)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		pause_menu.toggle()
		return
	if get_tree().paused:
		return
	if event is InputEventMouseButton:
		_handle_mouse_button(event)
	elif event is InputEventMouseMotion:
		_handle_mouse_motion(event)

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

func _build_base() -> void:
	var pos := moon.get_surface_point(GameState.base_direction)
	var normal := GameState.base_direction.normalized()
	var arbitrary := Vector3.RIGHT if absf(normal.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var forward := normal.cross(arbitrary).normalized()

	var pivot := Node3D.new()
	moon.add_child(pivot)
	pivot.global_transform = Transform3D(Basis.looking_at(forward, normal), pos)

	var scene: PackedScene = load(BASE_MODEL_PATH)
	var model := scene.instantiate()
	pivot.add_child(model)
	ModelUtil.snap_to_base(model, pivot)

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
	_focus_camera_on_direction(rover.direction)

func _on_rover_deselected() -> void:
	selected_rover = null

func _on_return_requested(rover: Rover) -> void:
	rover.return_to_base()

func _on_rover_type_purchase(data: RoverData) -> void:
	if GameState.rovers.size() >= GameState.MAX_ROVER_SLOTS:
		return
	if GameState.money < data.purchase_cost:
		return
	GameState.spend(data.purchase_cost)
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
			_handle_click(event.button_index, event.position)
		_dragging = false
		_drag_button = -1

func _handle_mouse_motion(event: InputEventMouseMotion) -> void:
	if not _dragging:
		return
	var delta: Vector2 = event.position - _last_mouse
	_last_mouse = event.position
	if event.position.distance_to(_drag_start) > DRAG_THRESHOLD:
		_drag_moved = true
	if _drag_moved:
		# Positive drag = grab-and-spin feel: the surface under the cursor follows the drag.
		_yaw += delta.x * ORBIT_SPEED
		_pitch = clampf(_pitch + delta.y * ORBIT_SPEED, -1.4, 1.4)

func _handle_click(button: int, screen_pos: Vector2) -> void:
	if button == MOUSE_BUTTON_RIGHT:
		if selected_rover:
			EventBus.rover_deselected.emit()
		return

	var hit_dir := _raycast_moon_direction(screen_pos)
	if hit_dir == Vector3.ZERO:
		return
	var building := _find_building_near(hit_dir)
	if building == null:
		return
	EventBus.map_point_clicked.emit(building)
	if selected_rover:
		selected_rover.dispatch_to(building)

func _raycast_moon_direction(screen_pos: Vector2) -> Vector3:
	var from := camera.project_ray_origin(screen_pos)
	var to := from + camera.project_ray_normal(screen_pos) * (moon.base_radius * 20.0)
	var space_state := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collision_mask = MOON_PICK_LAYER
	var result := space_state.intersect_ray(query)
	if result.is_empty():
		return Vector3.ZERO
	return (result.position as Vector3).normalized()

func _find_building_near(dir: Vector3) -> OutpostBuilding:
	var closest: OutpostBuilding = null
	var closest_ang := BUILDING_PICK_ANGLE
	for b in building_spawner.buildings:
		var ang := b.direction.angle_to(dir)
		if ang < closest_ang:
			closest_ang = ang
			closest = b
	return closest
