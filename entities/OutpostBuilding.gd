class_name OutpostBuilding
extends Node3D
## A delivery-point building. Occasionally rolls a new Order while it has
## none active; shows a floating countdown that turns into a red overdue
## timer once the deadline passes.

const MIN_FIRST_ORDER_DELAY := 3.0
const MAX_FIRST_ORDER_DELAY := 12.0
const MIN_NEXT_ORDER_DELAY := 15.0
const MAX_NEXT_ORDER_DELAY := 40.0

var direction: Vector3 = Vector3.UP
var active_order: Order

var _order_cooldown: float = 0.0
var _penalty_accum: float = 0.0

@onready var model_pivot: Node3D = $ModelPivot
@onready var order_label: Label3D = $OrderLabel

func setup(dir: Vector3, model_path: String) -> void:
	direction = dir.normalized()
	var scene: PackedScene = load(model_path)
	var model := scene.instantiate()
	model_pivot.add_child(model)
	_place_on_surface()
	ModelUtil.snap_to_base(model, model_pivot)
	_order_cooldown = randf_range(MIN_FIRST_ORDER_DELAY, MAX_FIRST_ORDER_DELAY)
	order_label.text = ""

func complete_order() -> void:
	active_order = null
	_penalty_accum = 0.0
	order_label.text = ""
	_order_cooldown = randf_range(MIN_NEXT_ORDER_DELAY, MAX_NEXT_ORDER_DELAY)

func _process(delta: float) -> void:
	if active_order == null:
		_order_cooldown -= delta
		if _order_cooldown <= 0.0:
			_spawn_order()
		return

	var order := active_order
	order.age_seconds += delta
	_update_label(order)

	if order.is_overdue():
		_penalty_accum += delta
		while _penalty_accum >= 1.0:
			_penalty_accum -= 1.0
			order.overdue_seconds += 1.0
			var penalty := ceilf(order.value * 0.01)
			GameState.spend(penalty)
			EventBus.order_overdue_tick.emit(order, penalty)
			if order.should_expire():
				_expire_order()
				return

func _update_label(order: Order) -> void:
	if order.is_overdue():
		order_label.modulate = Color(1.0, 0.25, 0.2)
		order_label.text = "Просрочено: %ds" % int(ceil(order.overdue_seconds))
	else:
		order_label.modulate = Color(1, 1, 1)
		order_label.text = "%s\n%ds" % [order.requirement_text(), int(ceil(order.time_left()))]

func _spawn_order() -> void:
	var pool: Array[ItemDef] = GameState.item_defs.duplicate()
	if pool.is_empty():
		return
	pool.shuffle()
	var order := Order.new()
	order.building = self
	var count := randi_range(1, mini(3, pool.size()))
	for i in count:
		order.items[pool[i]] = randi_range(1, 4)
	var value := 0.0
	for item: ItemDef in order.items.keys():
		value += item.price * order.items[item]
	order.value = value
	var distance := NavGraph.arc_distance(GameState.moon, GameState.base_direction, direction)
	order.deadline_seconds = 50.0 + distance * 2.2
	active_order = order
	_penalty_accum = 0.0
	EventBus.order_spawned.emit(order)

func _expire_order() -> void:
	EventBus.order_expired.emit(active_order)
	active_order = null
	_penalty_accum = 0.0
	order_label.text = ""
	_order_cooldown = randf_range(MIN_NEXT_ORDER_DELAY, MAX_NEXT_ORDER_DELAY)

func _place_on_surface() -> void:
	var pos := GameState.moon.get_surface_point(direction)
	var normal := direction.normalized()
	var arbitrary := Vector3.RIGHT if absf(normal.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var forward := normal.cross(arbitrary).normalized()
	global_transform = Transform3D(Basis.looking_at(forward, normal), pos)
