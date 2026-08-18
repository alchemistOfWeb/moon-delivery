class_name RoverCard
extends PanelContainer
## One rover's slot in the bottom fleet bar: a live-rendered icon of its
## model, battery bar, and status - dimmed with a status label whenever the
## rover isn't at base, per spec.

const ICON_ROVER_MODEL := "res://assets/kenney_space_kit/Models/GLTF format/rover.glb"

var rover: Rover

@onready var click_button: Button = $VBox/IconArea/ClickButton
@onready var model_pivot: Node3D = $VBox/IconArea/ViewportContainer/IconViewport/ModelPivot
@onready var icon_container: SubViewportContainer = $VBox/IconArea/ViewportContainer
@onready var status_label: Label = $VBox/IconArea/StatusLabel
@onready var name_label: Label = $VBox/NameLabel
@onready var battery_bar: ProgressBar = $VBox/BatteryBar
@onready var load_button: Button = $VBox/ButtonsRow/LoadButton
@onready var return_button: Button = $VBox/ButtonsRow/ReturnButton

func setup(r: Rover) -> void:
	rover = r
	name_label.text = r.data.display_name
	_build_icon()
	click_button.pressed.connect(func(): EventBus.rover_selected.emit(rover))
	load_button.pressed.connect(func(): EventBus.load_cargo_requested.emit(rover))
	return_button.pressed.connect(func(): EventBus.return_to_base_requested.emit(rover))
	EventBus.rover_state_changed.connect(_on_state_changed)
	EventBus.rover_selected.connect(_on_selection_changed)
	EventBus.rover_deselected.connect(func(): _on_selection_changed(null))
	_refresh()

func _process(_delta: float) -> void:
	if rover:
		battery_bar.value = rover.current_battery

func _on_state_changed(r: Rover) -> void:
	if r == rover:
		_refresh()

func _on_selection_changed(selected: Rover) -> void:
	self_modulate = Color(0.7, 0.85, 1.0) if selected == rover else Color(1, 1, 1)

func _refresh() -> void:
	var at_base := rover.state == Rover.State.AT_BASE
	status_label.text = rover.status_text()
	status_label.visible = not at_base
	icon_container.modulate = Color(1, 1, 1) if at_base else Color(0.55, 0.55, 0.55)
	load_button.disabled = not rover.can_edit_cargo()
	return_button.visible = not at_base and rover.state != Rover.State.MOVING_TO_BASE

func _build_icon() -> void:
	var scene: PackedScene = load(ICON_ROVER_MODEL)
	var model := scene.instantiate()
	model_pivot.add_child(model)
	ModelUtil.apply_tint(model, rover.data.tint)
