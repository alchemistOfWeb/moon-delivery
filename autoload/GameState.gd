extends Node
## Central run state: economy, survival clock, fleet roster.
## In-memory only - nothing is persisted to disk, a restart just resets these fields
## and reloads the main scene.

const START_MONEY := 300.0
const WIN_TIME_SECONDS := 7200.0 # 2 real hours
const MAX_ROVER_SLOTS := 6

var money: float = START_MONEY
var elapsed_seconds: float = 0.0
var game_active: bool = true

var rovers: Array[Rover] = []

# Populated by Main._ready() once the world is built, so gameplay systems
# (Rover, BuildingSpawner) can reach the shared moon/pathfinding without
# hunting through the scene tree.
var moon: Moon
var nav_graph: NavGraph
var base_direction: Vector3 = Vector3.UP
var item_defs: Array[ItemDef] = []
var rover_types: Array[RoverData] = []

func _process(delta: float) -> void:
	if not game_active:
		return
	elapsed_seconds += delta
	if elapsed_seconds >= WIN_TIME_SECONDS:
		_win()

func spend(amount: float) -> bool:
	_change_money(-amount)
	return true

func earn(amount: float) -> void:
	_change_money(amount)

func _change_money(delta: float) -> void:
	money += delta
	EventBus.money_changed.emit(money, delta)
	if game_active and money < 0.0:
		_lose("bankrupt")

func _win() -> void:
	if not game_active:
		return
	game_active = false
	EventBus.game_won.emit()

func _lose(reason: String) -> void:
	if not game_active:
		return
	game_active = false
	EventBus.game_over.emit(reason)

func reset() -> void:
	money = START_MONEY
	elapsed_seconds = 0.0
	game_active = true
	rovers.clear()
	moon = null
	nav_graph = null
