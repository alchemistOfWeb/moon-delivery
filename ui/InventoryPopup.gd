class_name InventoryPopup
extends CanvasLayer
## Unified cargo editor for the selected rover, opened via the always-present
## "Инвентарь" button. Two modes decided by the rover's state *at open time*:
## - at base: full buy/sell, cost = Σ(Δqty × price) for the session only,
##   sign flips to a refund once you've sold back more than you bought
##   (point 8); settled against GameState.money on close.
## - in the field: no cost line, "+" can only restore up to the quantity
##   present when the popup opened, "-" floors at 0 (point 9); applied with
##   no money change on close.
##
## The 5 rows are real scene nodes (ui/InventoryRow.tscn) placed directly in
## this scene - this script only binds data to them.

@onready var title_label: Label = $Panel/VBox/TitleRow/TitleLabel
@onready var close_button: Button = $Panel/VBox/TitleRow/CloseButton
@onready var rows: Array[InventoryRow] = [
	$Panel/VBox/RowsContainer/RowOxygen,
	$Panel/VBox/RowsContainer/RowWater,
	$Panel/VBox/RowsContainer/RowFood,
	$Panel/VBox/RowsContainer/RowParts,
	$Panel/VBox/RowsContainer/RowTools,
]
@onready var weight_label: Label = $Panel/VBox/WeightLabel
@onready var speed_label: Label = $Panel/VBox/SpeedLabel
@onready var energy_label: Label = $Panel/VBox/EnergyLabel
@onready var cost_label: Label = $Panel/VBox/CostLabel
@onready var done_button: Button = $Panel/VBox/DoneButton

var rover: Rover
var _at_base: bool = false
var _session_start_qty: Dictionary = {} # ItemDef -> int
var _session_qty: Dictionary = {} # ItemDef -> int
var _built := false

func _ready() -> void:
	visible = false
	close_button.pressed.connect(_commit_and_close)
	done_button.pressed.connect(_commit_and_close)
	EventBus.inventory_requested.connect(open)
	EventBus.language_changed.connect(_refresh_static_text)

func _process(_delta: float) -> void:
	if visible:
		_refresh()

## Row setup needs GameState.item_defs, which Main only populates in its own
## _ready() - this popup is a sibling, so building on first open() (always
## after the world exists) avoids relying on node-ready ordering.
func open(r: Rover) -> void:
	if not _built:
		_build_rows()
	rover = r
	EventBus.rover_selected.emit(r) ## viewing a rover's inventory selects it too, same as clicking its icon
	_at_base = r.is_at_base()
	_session_start_qty.clear()
	_session_qty.clear()
	for item: ItemDef in GameState.item_defs:
		var qty: int = r.cargo.get(item, 0)
		_session_start_qty[item] = qty
		_session_qty[item] = qty
	_refresh_static_text()
	_refresh()
	visible = true

func _build_rows() -> void:
	for i in rows.size():
		var item: ItemDef = GameState.item_defs[i]
		rows[i].setup(item)
		rows[i].minus_pressed.connect(_change_qty.bind(item, -1))
		rows[i].plus_pressed.connect(_change_qty.bind(item, 1))
	_built = true

func _change_qty(item: ItemDef, delta: int) -> void:
	var qty: int = _session_qty.get(item, 0)
	var new_qty := qty + delta
	if delta > 0:
		if _at_base:
			var next_pending := _pending_cost() + GameState.item_price(item)
			if next_pending > GameState.money:
				return
		else:
			new_qty = mini(new_qty, int(_session_start_qty.get(item, 0)))
	new_qty = maxi(new_qty, 0)
	_session_qty[item] = new_qty
	_refresh()

func _pending_cost() -> float:
	var total := 0.0
	for item: ItemDef in _session_qty.keys():
		var delta: int = int(_session_qty[item]) - int(_session_start_qty.get(item, 0))
		total += delta * GameState.item_price(item)
	return total

func _preview_weight() -> float:
	var w := 0.0
	for item: ItemDef in _session_qty.keys():
		w += item.weight_kg * int(_session_qty[item])
	return w

func close() -> void:
	_commit_and_close()

func _commit_and_close() -> void:
	if rover:
		for item: ItemDef in _session_qty.keys():
			rover.set_cargo_qty(item, int(_session_qty[item]))
		if _at_base:
			var pending := _pending_cost()
			if pending > 0.0:
				GameState.spend(pending)
			elif pending < 0.0:
				GameState.earn(-pending)
	visible = false
	rover = null

func _refresh_static_text() -> void:
	if rover:
		title_label.text = Settings.t("inventory_title", [Settings.t(rover.data.name_key)])
	done_button.text = Settings.t("btn_done")
	close_button.text = "X"
	if _built:
		for row in rows:
			row.refresh_text()

func _refresh() -> void:
	if rover == null or not _built:
		return
	for i in rows.size():
		var item: ItemDef = GameState.item_defs[i]
		var qty: int = _session_qty.get(item, 0)
		rows[i].set_quantity(qty)
		rows[i].set_minus_enabled(qty > 0)
		if _at_base:
			rows[i].set_plus_enabled((_pending_cost() + GameState.item_price(item)) <= GameState.money)
		else:
			rows[i].set_plus_enabled(qty < int(_session_start_qty.get(item, 0)))

	var weight := _preview_weight()
	var speed := Rover.compute_speed(float(rover.data.speed), float(rover.data.cargo_capacity), weight)
	weight_label.text = Settings.t("inventory_weight", [weight, rover.data.cargo_capacity])
	speed_label.text = Settings.t("inventory_speed", [speed])
	speed_label.modulate = Color(1, 0.35, 0.3) if weight > float(rover.data.cargo_capacity) else Color(1, 1, 1)
	energy_label.text = Settings.t("inventory_energy", [rover.energy_percent])

	if _at_base:
		var pending := _pending_cost()
		cost_label.visible = true
		if pending > 0.0:
			cost_label.text = Settings.t("inventory_cost_pay", [str(int(round(pending)))])
		elif pending < 0.0:
			cost_label.text = Settings.t("inventory_cost_refund", [str(int(round(-pending)))])
		else:
			cost_label.text = Settings.t("inventory_cost_none")
	else:
		cost_label.visible = false
