class_name InventoryRow
extends HBoxContainer
## One good's row in the inventory popup: icon, name/weight, -/qty/+. Pure
## data-binding - no nodes are created here, they're all in InventoryRow.tscn.

signal minus_pressed
signal plus_pressed

@onready var icon: ItemIcon = $ItemIcon
@onready var name_label: Label = $NameLabel
@onready var minus_button: Button = $MinusButton
@onready var qty_label: Label = $QtyLabel
@onready var plus_button: Button = $PlusButton

var item: ItemDef

func setup(item_def: ItemDef) -> void:
	item = item_def
	icon.setup(item)
	refresh_text()
	minus_button.pressed.connect(func(): minus_pressed.emit())
	plus_button.pressed.connect(func(): plus_pressed.emit())

func refresh_text() -> void:
	if item:
		name_label.text = "%s (%.0f %s)" % [Settings.t(item.name_key), item.weight_kg, Settings.t("unit_kg")]

func set_quantity(qty: int) -> void:
	qty_label.text = str(qty)

func set_minus_enabled(enabled: bool) -> void:
	minus_button.disabled = not enabled

func set_plus_enabled(enabled: bool) -> void:
	plus_button.disabled = not enabled
