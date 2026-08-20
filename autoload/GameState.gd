extends Node
## Central run state: economy (money/rating), fleet roster, the chosen planet size
## and difficulty, and references to the world Main builds. In-memory only -
## "start over" resets these fields and returns to the main menu flow.

const START_RATING := 0
const LOSE_RATING := -50
const WIN_RATING := 100
const MAX_ROVER_SLOTS := 6

enum PlanetSize { SMALL, MEDIUM, LARGE }
enum Difficulty { LOW, MEDIUM, HIGH }

## Starting capital depends on difficulty - easy gives more of a cushion,
## hard starts you lean.
const START_MONEY_BY_DIFFICULTY := {
	Difficulty.LOW: 300.0,
	Difficulty.MEDIUM: 180.0,
	Difficulty.HIGH: 80.0,
}

## Three independent, hand-editable scenes (world/Planet*.tscn) - not one
## world scaled at runtime, so each size can have its own hand-placed
## terrain/settlements in the Godot editor.
const PLANET_SCENES := {
	PlanetSize.SMALL: "res://world/PlanetSmall.tscn",
	PlanetSize.MEDIUM: "res://world/PlanetMedium.tscn",
	PlanetSize.LARGE: "res://world/PlanetLarge.tscn",
}

## penalty_mult scales the escalating late-delivery/expiry rating penalty.
## goods_price_mult scales cargo item purchase price. bonus_mult scales the random
## 10-30% on-time delivery bonus. rover_price_mult scales rover purchase cost.
## order_cooldown_mult scales the shared order-spawn timer (see
## order_limits()/_try_spawn_order()). deadline_base is the distance-independent
## part of an order's deadline; deadline_mult scales the whole deadline
## (base + distance) on top of that (see Settlement.spawn_order) - Low uses
## this to give noticeably more breathing room than the base numbers alone
## would, rather than just nudging deadline_base up.
const DIFFICULTY_PARAMS := {
	Difficulty.LOW: {"penalty_mult": 0.5, "goods_price_mult": 0.9, "bonus_mult": 1.1, "rover_price_mult": 1.0, "order_cooldown_mult": 1.5, "deadline_base": 65.0, "deadline_mult": 1.5},
	Difficulty.MEDIUM: {"penalty_mult": 1.0, "goods_price_mult": 1.0, "bonus_mult": 1.0, "rover_price_mult": 1.0, "order_cooldown_mult": 1.0, "deadline_base": 50.0, "deadline_mult": 1.0},
	Difficulty.HIGH: {"penalty_mult": 2.0, "goods_price_mult": 1.15, "bonus_mult": 0.91, "rover_price_mult": 1.1, "order_cooldown_mult": 0.7, "deadline_base": 40.0, "deadline_mult": 1.0},
}

## Order pacing/size/composition ramps up in three phases over the run's
## first 10 minutes, then holds steady. "until" is how long each phase lasts
## (in elapsed_seconds). "cooldown" is the delay of the single, *map-wide*
## shared spawn timer before the difficulty multiplier applies (see
## order_limits() and GameState._try_spawn_order() - one shared timer picks a
## random settlement that doesn't already have an order, rather than every
## settlement rolling independently, so total order pressure no longer scales
## with how many bases a planet happens to have). "max_value"/"min_items"
## bound how big an order can be (min_items is a total item count across all
## types, 0 = no floor beyond the natural 1+ every order already has).
## "max_types" caps how many distinct item types one order mixes together.
## "cheap_pool_fraction" is how much of the price-sorted item list (cheapest
## first) an order is even allowed to draw its types from - both start low so
## early orders read as simple, cheap asks and widen out as the run goes on.
const ORDER_TIME_TIERS := [
	{"until": 300.0, "cooldown": 25.0, "max_value": 100.0, "min_items": 0, "max_types": 1, "cheap_pool_fraction": 0.5},
	{"until": 600.0, "cooldown": 18.0, "max_value": 150.0, "min_items": 0, "max_types": 2, "cheap_pool_fraction": 0.75},
	{"until": INF, "cooldown": 12.0, "max_value": 200.0, "min_items": 2, "max_types": 3, "cheap_pool_fraction": 1.0},
]

## Rating bonuses stack on top of the current time tier, but only the
## highest threshold cleared applies (not cumulative across thresholds).
const ORDER_RATING_BONUSES := [
	{"above": 75, "value": 150.0, "items": 3},
	{"above": 50, "value": 100.0, "items": 2},
	{"above": 25, "value": 50.0, "items": 1},
]

var money: float = START_MONEY_BY_DIFFICULTY[Difficulty.MEDIUM]
var rating: int = START_RATING
var game_active: bool = true
var elapsed_seconds: float = 0.0

var planet_size: PlanetSize = PlanetSize.MEDIUM
var difficulty: Difficulty = Difficulty.MEDIUM

var rovers: Array[Rover] = []
var late_penalty_count: int = 0

## Populated by Main._ready() once the world is built, so gameplay systems
## (Rover, Settlement) can reach the shared moon/pathfinding without hunting
## through the scene tree.
var moon: Moon
var nav_graph: NavGraph
var base_direction: Vector3 = Vector3.UP
var base_tile_index: int = -1

## World-space direction from a surface point toward the sun, refreshed every
## frame by Main.gd (which owns the DirectionalLight3D) - lets any entity
## (Base/Settlement/Rover) cheaply tell if it's currently on the dark side.
var sun_direction: Vector3 = Vector3.UP
var item_defs: Array[ItemDef] = []
var rover_types: Array[RoverData] = []
var settlements: Array[Settlement] = []

## Random investor windfall: every INVESTMENT_INTERVAL_SEC, a roll at a
## chance of rating/2% (clamped to [1%, 25%]) either does nothing or grants a
## lump sum, bigger once rating clears 50.
const INVESTMENT_INTERVAL_SEC := 30.0
const INVESTMENT_CHANCE_MIN := 0.01
const INVESTMENT_CHANCE_MAX := 0.25
var _investment_cooldown: float = INVESTMENT_INTERVAL_SEC

## Grace period before the very first order of a run appears, and the
## starting value of the shared order-spawn timer - see _try_spawn_order().
const INITIAL_ORDER_DELAY_SEC := 5.0
var _order_spawn_cooldown: float = INITIAL_ORDER_DELAY_SEC

func _process(delta: float) -> void:
	if game_active:
		elapsed_seconds += delta
		_investment_cooldown -= delta
		if _investment_cooldown <= 0.0:
			_investment_cooldown += INVESTMENT_INTERVAL_SEC
			_roll_investment()
		_order_spawn_cooldown -= delta
		if _order_spawn_cooldown <= 0.0:
			_order_spawn_cooldown += order_limits()["cooldown"]
			_try_spawn_order()

## One order spawns at a time, map-wide, on the single shared cooldown above
## (see order_limits()) rather than every settlement independently rolling
## its own - the old per-settlement timers made total order pressure scale
## with how many bases a planet happens to have, flooding a multi-settlement
## map even on Low. Picks uniformly among settlements with no active order;
## if every settlement is currently occupied, this cooldown period just
## produces nothing and tries again next time.
func _try_spawn_order() -> void:
	var eligible: Array[Settlement] = []
	for s in settlements:
		if s.active_order == null:
			eligible.append(s)
	if eligible.is_empty():
		return
	eligible[randi() % eligible.size()].spawn_order()

func _roll_investment() -> void:
	var chance := clampf(float(rating) * 0.5 / 100.0, INVESTMENT_CHANCE_MIN, INVESTMENT_CHANCE_MAX)
	if randf() >= chance:
		return
	var amount := roundf(randf_range(50.0, 200.0) if rating < 50 else randf_range(100.0, 500.0))
	earn(amount)
	EventBus.investment_received.emit(amount)

func find_settlement_at_tile(tile_idx: int) -> Settlement:
	for s in settlements:
		if s.tile_index == tile_idx:
			return s
	return null

## Current order pacing/size limits: the active time tier's cooldown/max
## value/min item count, plus whichever single rating bonus tier (if any)
## currently applies added on top.
func order_limits() -> Dictionary:
	var tier: Dictionary = ORDER_TIME_TIERS[ORDER_TIME_TIERS.size() - 1]
	for t in ORDER_TIME_TIERS:
		if elapsed_seconds < t["until"]:
			tier = t
			break
	var bonus_value := 0.0
	var bonus_items := 0
	for b in ORDER_RATING_BONUSES:
		if rating > b["above"]:
			bonus_value = b["value"]
			bonus_items = b["items"]
			break
	var cooldown: float = float(tier["cooldown"]) * float(difficulty_params()["order_cooldown_mult"])
	return {
		"cooldown": cooldown,
		"max_value": float(tier["max_value"]) + bonus_value,
		"min_items": int(tier["min_items"]) + bonus_items,
		"max_types": int(tier["max_types"]),
		"cheap_pool_fraction": float(tier["cheap_pool_fraction"]),
	}

func difficulty_params() -> Dictionary:
	return DIFFICULTY_PARAMS[difficulty]

func start_money() -> float:
	return START_MONEY_BY_DIFFICULTY[difficulty]

func planet_scene_path() -> String:
	return PLANET_SCENES[planet_size]

func rover_purchase_cost(data: RoverData) -> float:
	return data.purchase_cost * difficulty_params()["rover_price_mult"]

func item_price(item: ItemDef) -> float:
	return item.price * difficulty_params()["goods_price_mult"]

func can_afford(amount: float) -> bool:
	return money >= amount

func spend(amount: float) -> void:
	_change_money(-amount)

func earn(amount: float) -> void:
	_change_money(amount)

func _change_money(delta: float) -> void:
	money = maxf(money + delta, 0.0)
	EventBus.money_changed.emit(money, delta)

## One escalating late-delivery/expiry penalty (1st = -1, 2nd = -2, ... scaled by
## difficulty), used both when a settlement's red timer runs out and when a rover
## delivers mid-red-timer. Returns the applied penalty for callers that want to
## show it (e.g. the order-expired toast).
func apply_late_penalty() -> int:
	late_penalty_count += 1
	var penalty := int(round(late_penalty_count * float(difficulty_params()["penalty_mult"])))
	change_rating(-penalty)
	return penalty

func change_rating(delta: int) -> void:
	if not game_active or delta == 0:
		return
	rating += delta
	EventBus.rating_changed.emit(rating, delta)
	if rating <= LOSE_RATING:
		_lose()
	elif rating >= WIN_RATING:
		_win()

func _win() -> void:
	if not game_active:
		return
	game_active = false
	EventBus.game_won.emit()

func _lose() -> void:
	if not game_active:
		return
	game_active = false
	EventBus.game_over.emit()

func reset() -> void:
	money = start_money()
	rating = START_RATING
	game_active = true
	elapsed_seconds = 0.0
	late_penalty_count = 0
	_investment_cooldown = INVESTMENT_INTERVAL_SEC
	_order_spawn_cooldown = INITIAL_ORDER_DELAY_SEC
	rovers.clear()
	settlements.clear()
	moon = null
	nav_graph = null
	base_tile_index = -1
