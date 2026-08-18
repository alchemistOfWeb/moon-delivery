class_name CargoPopup
extends CanvasLayer
## +/- cargo loader for the selected rover's 5 item types. Only opens while
## the rover is at base; closing it (X) hands control back to map-click
## dispatch.

@onready var title_label: Label = $Panel/VBox/TitleRow/TitleLabel
@onready var rows_container: VBoxContainer = $Panel/VBox/RowsContainer
@onready var weight_label: Label = $Panel/VBox/WeightLabel
@onready var close_button: Button = $Panel/VBox/TitleRow/CloseButton

var rover: Rover
var _qty_labels: Dictionary = {} # ItemDef -> Label

func _ready() -> void:
	visible = false
	close_button.pressed.connect(close)
	EventBus.load_cargo_requested.connect(_on_load_requested)

func _process(_delta: float) -> void:
	if visible and rover:
		_refresh()

func _on_load_requested(r: Rover) -> void:
	if not r.can_edit_cargo():
		return
	open(r)

func open(r: Rover) -> void:
	rover = r
	title_label.text = "Загрузка: %s" % r.data.display_name
	_build_rows()
	_refresh()
	visible = true

func close() -> void:
	visible = false
	rover = null

func _build_rows() -> void:
	for child in rows_container.get_children():
		child.queue_free()
	_qty_labels.clear()
	for item: ItemDef in GameState.item_defs:
		rows_container.add_child(_make_row(item))

func _make_row(item: ItemDef) -> HBoxContainer:
	var row := HBoxContainer.new()

	var swatch := ColorRect.new()
	swatch.color = item.icon_color
	swatch.custom_minimum_size = Vector2(24, 24)
	row.add_child(swatch)

	var label := Label.new()
	label.text = "%s (%.0f кг)" % [item.display_name, item.weight_kg]
	label.custom_minimum_size = Vector2(190, 0)
	row.add_child(label)

	var minus := Button.new()
	minus.text = "-"
	minus.pressed.connect(func(): _change_qty(item, -1))
	row.add_child(minus)

	var qty_label := Label.new()
	qty_label.custom_minimum_size = Vector2(30, 0)
	qty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(qty_label)
	_qty_labels[item] = qty_label

	var plus := Button.new()
	plus.text = "+"
	plus.pressed.connect(func(): _change_qty(item, 1))
	row.add_child(plus)

	return row

func _change_qty(item: ItemDef, delta: int) -> void:
	if rover == null or not rover.can_edit_cargo():
		return
	var current: int = rover.cargo.get(item, 0)
	rover.set_cargo_qty(item, current + delta)
	_refresh()

func _refresh() -> void:
	if rover == null:
		return
	for item: ItemDef in _qty_labels.keys():
		_qty_labels[item].text = str(rover.cargo.get(item, 0))
	weight_label.text = "Вес: %.0f / %.0f кг" % [rover.cargo_weight(), rover.data.cargo_capacity]
