class_name Rover
extends Node3D
## A single rover: follows a NavGraph path glued to the moon surface, drains/
## charges battery, and carries cargo that slows it down the heavier it gets.

const ROVER_MODEL_PATH := "res://assets/kenney_space_kit/Models/GLTF format/rover.glb"
const DISTANCE_RATE := 1.5 ## money per arc-distance unit, added on top of order value

enum State { AT_BASE, MOVING_TO_DELIVERY, MOVING_TO_BASE, IDLE_FIELD }

var data: RoverData
var current_battery: float = 100.0
var cargo: Dictionary = {} # ItemDef -> int
var state: State = State.AT_BASE
var direction: Vector3 = Vector3.UP ## current position on the sphere, as a unit direction

var path: PackedVector3Array = []
var path_index: int = 0
var segment_t: float = 0.0
var target_building: OutpostBuilding

@onready var model_pivot: Node3D = $ModelPivot

func setup(rover_data: RoverData) -> void:
	data = rover_data
	current_battery = 100.0
	direction = GameState.base_direction
	_build_model()
	_update_transform()

func _process(delta: float) -> void:
	match state:
		State.AT_BASE:
			current_battery = minf(current_battery + 1.0 * delta, 100.0)
		State.MOVING_TO_DELIVERY, State.MOVING_TO_BASE:
			_advance(delta)
		State.IDLE_FIELD:
			pass

func dispatch_to(building: OutpostBuilding) -> bool:
	if state != State.AT_BASE and state != State.IDLE_FIELD:
		return false
	var route := GameState.nav_graph.find_path(direction, building.direction)
	if route.is_empty():
		EventBus.route_unreachable.emit(self, building)
		return false
	path = route
	path_index = 0
	segment_t = 0.0
	target_building = building
	state = State.MOVING_TO_DELIVERY
	EventBus.rover_state_changed.emit(self)
	return true

func return_to_base() -> bool:
	if state == State.AT_BASE or state == State.MOVING_TO_BASE:
		return false
	var route := GameState.nav_graph.find_path(direction, GameState.base_direction)
	if route.is_empty():
		return false
	path = route
	path_index = 0
	segment_t = 0.0
	target_building = null
	state = State.MOVING_TO_BASE
	EventBus.rover_state_changed.emit(self)
	return true

func can_edit_cargo() -> bool:
	return state == State.AT_BASE

func set_cargo_qty(item: ItemDef, qty: int) -> void:
	if not can_edit_cargo():
		return
	qty = maxi(qty, 0)
	if item.weight_kg > 0.0:
		var current_qty: int = cargo.get(item, 0)
		var other_weight: float = cargo_weight() - (current_qty * item.weight_kg)
		var max_qty := int(floor((data.cargo_capacity - other_weight) / item.weight_kg))
		qty = mini(qty, maxi(max_qty, 0))
	if qty <= 0:
		cargo.erase(item)
	else:
		cargo[item] = qty

func cargo_weight() -> float:
	var w := 0.0
	for item in cargo.keys():
		w += item.weight_kg * cargo[item]
	return w

func status_text() -> String:
	match state:
		State.MOVING_TO_DELIVERY:
			return "Доставляет груз"
		State.MOVING_TO_BASE:
			return "Возвращается на базу"
		State.IDLE_FIELD:
			return "На месте" if current_battery > 0.0 else "Батарея разряжена"
	return ""

func is_stranded() -> bool:
	return current_battery <= 0.0 and state != State.AT_BASE

func _advance(delta: float) -> void:
	if current_battery <= 0.0:
		return
	if path.is_empty() or path_index >= path.size() - 1:
		_arrive()
		return

	var from_dir: Vector3 = path[path_index].normalized()
	var to_dir: Vector3 = path[path_index + 1].normalized()
	var zone := GameState.moon.get_zone_factors(direction)
	var load_factor: float = lerp(1.0, 0.4, clampf(cargo_weight() / data.cargo_capacity, 0.0, 1.0))
	var speed: float = data.base_speed * load_factor * zone.x
	var segment_len := GameState.moon.base_radius * from_dir.angle_to(to_dir)

	var drain := data.battery_drain_rate * delta * (0.7 + 0.6 * zone.y)
	current_battery = maxf(current_battery - drain, 0.0)

	if segment_len < 0.0001:
		path_index += 1
		segment_t = 0.0
		direction = to_dir
	else:
		segment_t += (speed * delta) / segment_len
		if segment_t >= 1.0:
			segment_t = 0.0
			path_index += 1
			direction = to_dir
		else:
			direction = from_dir.slerp(to_dir, segment_t).normalized()

	_update_transform()

	if path_index >= path.size() - 1:
		_arrive()

func _arrive() -> void:
	path = PackedVector3Array()
	path_index = 0
	segment_t = 0.0
	if state == State.MOVING_TO_BASE:
		state = State.AT_BASE
		direction = GameState.base_direction
		_update_transform()
	elif state == State.MOVING_TO_DELIVERY:
		state = State.IDLE_FIELD
		_try_complete_delivery()
	EventBus.rover_state_changed.emit(self)

func _try_complete_delivery() -> void:
	if target_building == null:
		return
	var order := target_building.active_order
	if order == null or order.delivered:
		return
	for item in order.items.keys():
		if cargo.get(item, 0) < order.items[item]:
			return # cargo doesn't satisfy this order - nothing happens automatically
	for item in order.items.keys():
		cargo[item] -= order.items[item]
		if cargo[item] <= 0:
			cargo.erase(item)
	var distance := NavGraph.arc_distance(GameState.moon, GameState.base_direction, target_building.direction)
	var reward := order.value + distance * DISTANCE_RATE
	order.delivered = true
	GameState.earn(reward)
	EventBus.order_delivered.emit(order, self)
	target_building.complete_order()

func _update_transform() -> void:
	var pos := GameState.moon.get_surface_point(direction)
	var normal := direction.normalized()
	var forward := Vector3.ZERO
	if path_index < path.size() - 1:
		var next_dir: Vector3 = path[path_index + 1].normalized()
		forward = next_dir - normal * next_dir.dot(normal)
	if forward.length() < 0.001:
		forward = normal.cross(Vector3.RIGHT)
		if forward.length() < 0.001:
			forward = normal.cross(Vector3.FORWARD)
	forward = forward.normalized()
	global_transform = Transform3D(Basis.looking_at(forward, normal), pos)

func _build_model() -> void:
	var scene: PackedScene = load(ROVER_MODEL_PATH)
	var model := scene.instantiate()
	model.scale = Vector3.ONE * data.model_scale
	ModelUtil.apply_tint(model, data.tint)
	model_pivot.add_child(model)
	ModelUtil.snap_to_base(model, model_pivot)
