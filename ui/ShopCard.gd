class_name ShopCard
extends PanelContainer
## One buy-card in the rover shop: live 3D icon (same rig as RoverCard),
## stats and cost. Clicking anywhere on the card buys instantly.

var data: RoverData

@onready var model_pivot: Node3D = $VBox/IconArea/ViewportContainer/IconViewport/ModelPivot
@onready var click_button: Button = $VBox/IconArea/ClickButton
@onready var name_label: Label = $VBox/NameLabel
@onready var stats_label: Label = $VBox/StatsLabel
@onready var cost_label: Label = $VBox/CostLabel

func setup(rover_data: RoverData) -> void:
	data = rover_data
	var model := data.model_scene.instantiate()
	model.scale = Vector3.ONE * data.model_scale
	model_pivot.add_child(model)
	ModelUtil.apply_tint(model, data.tint)
	click_button.pressed.connect(_on_pressed)
	refresh()

func refresh() -> void:
	if data == null:
		return
	name_label.text = Settings.t(data.name_key)
	stats_label.text = Settings.t("shop_stats", [data.speed, data.discharge_rate, data.cargo_capacity])
	var cost := GameState.rover_purchase_cost(data)
	cost_label.text = Settings.t("shop_cost", [str(int(round(cost)))])
	var full := GameState.rovers.size() >= GameState.MAX_ROVER_SLOTS
	var affordable := GameState.can_afford(cost)
	modulate = Color(1, 1, 1) if (affordable and not full) else Color(0.5, 0.5, 0.5)

func _on_pressed() -> void:
	if GameState.rovers.size() >= GameState.MAX_ROVER_SLOTS:
		return
	if not GameState.can_afford(GameState.rover_purchase_cost(data)):
		return
	EventBus.rover_type_selected_for_purchase.emit(data)
