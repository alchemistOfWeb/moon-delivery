class_name RoverShopPopup
extends CanvasLayer
## Opened by the "+" fleet slot: pick one of the purchasable rover types.
## Actual spending/instancing happens in Main, this just raises the intent.

@onready var rows_container: VBoxContainer = $Panel/VBox/RowsContainer
@onready var close_button: Button = $Panel/VBox/TitleRow/CloseButton

var _buy_buttons: Dictionary = {} # RoverData -> Button

func _ready() -> void:
	visible = false
	close_button.pressed.connect(func(): visible = false)
	EventBus.buy_rover_requested.connect(open)
	EventBus.money_changed.connect(func(_a, _d): _refresh())
	EventBus.rover_purchased.connect(func(_r): _refresh())
	_build_rows()

func open() -> void:
	_refresh()
	visible = true

func _build_rows() -> void:
	for child in rows_container.get_children():
		child.queue_free()
	_buy_buttons.clear()
	for rover_data: RoverData in GameState.rover_types:
		rows_container.add_child(_make_row(rover_data))
	_refresh()

func _make_row(data: RoverData) -> HBoxContainer:
	var row := HBoxContainer.new()

	var label := Label.new()
	label.custom_minimum_size = Vector2(320, 0)
	label.text = "%s — %d₽\nСкорость %.1f · разряд %.1f%%/с · груз %.0f кг" % [
		data.display_name, int(data.purchase_cost), data.base_speed, data.battery_drain_rate, data.cargo_capacity
	]
	row.add_child(label)

	var buy_button := Button.new()
	buy_button.text = "Купить"
	buy_button.pressed.connect(func(): EventBus.rover_type_selected_for_purchase.emit(data))
	row.add_child(buy_button)
	_buy_buttons[data] = buy_button

	return row

func _refresh() -> void:
	var full := GameState.rovers.size() >= GameState.MAX_ROVER_SLOTS
	for data: RoverData in _buy_buttons.keys():
		_buy_buttons[data].disabled = full or GameState.money < data.purchase_cost
