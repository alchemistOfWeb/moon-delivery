@tool
class_name Settlement
extends Node3D
## A statically pre-placed delivery-point dome (point 1 under "Поселения").
## Orders are handed out by GameState's single shared spawn timer (see
## GameState._try_spawn_order()), not rolled independently here - this class
## just builds one when asked (spawn_order()) and tracks it: once a deadline
## passes, a same-length red countdown starts - if that also runs out, the
## order is cancelled with an escalating rating penalty (point 3).
##
## @tool + positioning via get_parent() (not GameState.moon) so it sits
## correctly on the sphere both in the editor and during actual play. The
## gameplay side (order roster registration, order rolling) is guarded by
## Engine.is_editor_hint() - GameState only exists meaningfully once Main.gd
## has actually run, never while just editing a scene.

## Direction on the unit sphere - the one thing authored by the "Add
## settlement" editor button; everything else (world position, nearest tile)
## is derived at runtime so this works at any planet size.
@export var direction: Vector3 = Vector3.UP:
	set(value):
		direction = value
		_update_transform()

var tile_index: int = -1
var active_order: Order

var _gameplay_active: bool = false

@onready var model_pivot: Node3D = $ModelPivot
@onready var night_light: OmniLight3D = $NightLight

func _ready() -> void:
	_update_transform()
	if model_pivot.get_child_count() > 0:
		ModelUtil.snap_to_base(model_pivot.get_child(0), model_pivot)
	if Engine.is_editor_hint():
		return
	var moon := get_parent() as Moon
	if moon == null:
		return
	tile_index = moon.find_nearest_tile_index(direction)
	GameState.settlements.append(self)
	_gameplay_active = true

func _process(delta: float) -> void:
	if not _gameplay_active:
		return
	night_light.visible = global_transform.basis.y.dot(GameState.sun_direction) < 0.05
	if active_order == null:
		return

	var order := active_order
	order.age_seconds += delta
	if order.is_overdue():
		order.red_elapsed += delta
		if order.should_expire():
			_expire_order()

## World-space point above the dome for the screen-space order banner to
## project (see ui/OrderBanner.gd).
func banner_anchor() -> Vector3:
	return global_position + global_transform.basis.y * 2.6

## Consumes exactly the cargo an active order needs if the rover carries
## enough of everything; no partial fulfillment (point 13).
func try_fulfill(rover: Rover) -> void:
	if active_order == null or active_order.delivered:
		return
	var order := active_order
	for item: ItemDef in order.items.keys():
		if rover.cargo.get(item, 0) < order.items[item]:
			return

	for item: ItemDef in order.items.keys():
		rover.cargo[item] -= order.items[item]
		if rover.cargo[item] <= 0:
			rover.cargo.erase(item)

	order.delivered = true
	## Delivered on time: full bonus reward and +1 rating. Delivered during the
	## red (overdue) timer: reward paid at face value, but rating is left
	## untouched entirely - no bonus, no penalty. Only a fully expired order
	## (see _expire_order) still costs rating.
	var on_time := not order.is_overdue()
	var reward: float
	if on_time:
		var bonus_frac := randf_range(0.10, 0.30) * float(GameState.difficulty_params()["bonus_mult"])
		reward = order.value * (1.0 + bonus_frac)
		GameState.change_rating(1)
	else:
		reward = order.value
	GameState.earn(reward)
	EventBus.order_delivered.emit(order, rover, reward, on_time)
	_clear_order()

## Builds an order within the current time-tier/rating limits
## (GameState.order_limits()): at least 1 item always, topped up to
## min_items if the tier requires it (cheapest items first, so a tight
## budget still fits), then optionally padded further at random up to
## max_value - which is why order size varies rather than always maxing out.
## Called by GameState._try_spawn_order() when it picks this settlement, not
## on a per-settlement timer - see the class doc above.
func spawn_order() -> void:
	var limits := GameState.order_limits()
	var max_value: float = limits["max_value"]
	var min_items: int = limits["min_items"]
	var max_types: int = limits["max_types"]

	## Candidate types are drawn from only the cheapest cheap_pool_fraction of
	## all items (1.0 later in the run = no restriction at all) - early
	## orders should read as simple asks for cheap goods, not a random mix
	## that happens to include the priciest item in the game turn 1.
	var sorted_by_price: Array[ItemDef] = GameState.item_defs.duplicate()
	if sorted_by_price.is_empty():
		return
	sorted_by_price.sort_custom(func(a, b): return GameState.item_price(a) < GameState.item_price(b))
	var pool_size: int = maxi(1, ceili(sorted_by_price.size() * float(limits["cheap_pool_fraction"])))
	var pool: Array[ItemDef] = sorted_by_price.slice(0, pool_size)
	pool.shuffle()

	var type_count := randi_range(1, mini(max_types, pool.size()))
	var chosen: Array[ItemDef] = pool.slice(0, type_count)
	chosen.sort_custom(func(a, b): return GameState.item_price(a) < GameState.item_price(b))

	var items: Dictionary = {} # ItemDef -> int
	var total_qty := 0
	var total_value := 0.0

	var first: ItemDef = chosen[randi() % chosen.size()]
	items[first] = 1
	total_qty = 1
	total_value = GameState.item_price(first)

	while total_qty < min_items:
		var pick: ItemDef = chosen[0] # cheapest, fallback if nothing fits the remaining budget
		for c: ItemDef in chosen:
			if total_value + GameState.item_price(c) <= max_value:
				pick = c
				break
		items[pick] = items.get(pick, 0) + 1
		total_qty += 1
		total_value += GameState.item_price(pick)

	while total_value < max_value and randf() < 0.5:
		var affordable: Array[ItemDef] = []
		for c: ItemDef in chosen:
			if total_value + GameState.item_price(c) <= max_value:
				affordable.append(c)
		if affordable.is_empty():
			break
		var pick: ItemDef = affordable[randi() % affordable.size()]
		items[pick] = items.get(pick, 0) + 1
		total_qty += 1
		total_value += GameState.item_price(pick)

	var order := Order.new()
	order.settlement = self
	order.items = items
	order.value = total_value
	var distance := NavGraph.arc_distance(GameState.moon, GameState.base_direction, direction)
	var deadline_base: float = GameState.difficulty_params()["deadline_base"]
	var deadline_mult: float = GameState.difficulty_params()["deadline_mult"]
	order.deadline_seconds = (deadline_base + distance * 2.2) * deadline_mult
	active_order = order
	EventBus.order_spawned.emit(order)

func _expire_order() -> void:
	var penalty := GameState.apply_late_penalty()
	EventBus.order_expired.emit(active_order, penalty)
	_clear_order()

func _clear_order() -> void:
	active_order = null

func _update_transform() -> void:
	if not is_inside_tree():
		return
	var moon := get_parent() as Moon
	if moon == null:
		return
	var pos := moon.get_surface_point(direction)
	var normal := direction.normalized()
	var arbitrary := Vector3.RIGHT if absf(normal.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var forward := normal.cross(arbitrary).normalized()
	## Local, not global: this node lives under Moon, which itself now spins
	## (see Main.gd) - a local transform rides along with the parent for free.
	transform = Transform3D(Basis.looking_at(forward, normal), pos)
