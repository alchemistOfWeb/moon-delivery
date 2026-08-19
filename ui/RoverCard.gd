class_name RoverCard
extends PanelContainer
## One rover's slot in the bottom fleet bar: a live-rendered icon of its
## model, blue energy bar, "cur/cap" weight, one of the 4 status strings,
## and an always-available "Инвентарь" button (point 14).

var rover: Rover

@onready var click_button: Button = $VBox/IconArea/ClickButton
@onready var model_pivot: Node3D = $VBox/IconArea/ViewportContainer/IconViewport/ModelPivot
@onready var weight_label: Label = $VBox/WeightLabel
@onready var energy_bar: ProgressBar = $VBox/EnergyMargin/EnergyBar
@onready var status_label: Label = $VBox/StatusLabel
@onready var inventory_button: Button = $VBox/InventoryButton
@onready var selection_outline: Panel = $SelectionOutline

func setup(r: Rover) -> void:
	rover = r
	_build_icon()
	click_button.pressed.connect(func(): EventBus.rover_selected.emit(rover))
	inventory_button.pressed.connect(func(): EventBus.inventory_requested.emit(rover))
	EventBus.rover_state_changed.connect(_on_state_changed)
	EventBus.rover_selected.connect(_on_selection_changed)
	EventBus.rover_deselected.connect(func(): _on_selection_changed(null))
	EventBus.language_changed.connect(_refresh)
	_refresh()

func _process(_delta: float) -> void:
	if rover == null:
		return
	energy_bar.value = rover.energy_percent
	weight_label.text = "%d/%d" % [int(round(rover.cargo_weight())), rover.data.cargo_capacity]

func _on_state_changed(r: Rover) -> void:
	if r == rover:
		_refresh()

func _on_selection_changed(selected: Rover) -> void:
	var is_selected := selected == rover
	self_modulate = Color(0.7, 0.85, 1.0) if is_selected else Color(1, 1, 1)
	selection_outline.visible = is_selected

func _refresh() -> void:
	status_label.text = rover.status_text()
	inventory_button.text = Settings.t("btn_inventory")

func _build_icon() -> void:
	var model := rover.data.model_scene.instantiate()
	model.scale = Vector3.ONE * rover.data.model_scale
	model_pivot.add_child(model)
	ModelUtil.apply_tint(model, rover.data.tint)
