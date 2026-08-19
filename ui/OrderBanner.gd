class_name OrderBanner
extends CanvasLayer
## Screen-space overlay: for every settlement with an active order, projects
## its world position to screen space and positions an OrderPanel there
## (point 2 under "Поселения"). One instance per active order - count is
## dynamic (however many settlements exist), but the panel itself is a real
## scene (ui/OrderPanel.tscn), not code-built UI.

const ORDER_PANEL_SCENE := preload("res://ui/OrderPanel.tscn")

@onready var container: Control = $Container

var _camera: Camera3D
var _panels: Dictionary = {} # Settlement -> OrderPanel

func setup(camera: Camera3D) -> void:
	_camera = camera

func _process(_delta: float) -> void:
	if _camera == null:
		return
	for settlement: Settlement in GameState.settlements:
		if settlement.active_order:
			_ensure_panel(settlement)
		else:
			_remove_panel(settlement)
	_update_positions()

func _ensure_panel(settlement: Settlement) -> void:
	if _panels.has(settlement):
		return
	var panel: OrderPanel = ORDER_PANEL_SCENE.instantiate()
	container.add_child(panel)
	panel.setup(settlement.active_order)
	_panels[settlement] = panel

func _remove_panel(settlement: Settlement) -> void:
	if not _panels.has(settlement):
		return
	(_panels[settlement] as OrderPanel).queue_free()
	_panels.erase(settlement)

func _update_positions() -> void:
	var moon: Moon = GameState.moon
	for settlement: Settlement in _panels.keys():
		var panel: OrderPanel = _panels[settlement]
		var order: Order = settlement.active_order
		if order == null:
			continue
		panel.update_timer(order)

		var anchor := settlement.banner_anchor()
		## unproject_position() is pure perspective math - it happily
		## projects a point on the far hemisphere to a valid screen
		## position even though the sphere itself blocks the view to it, so
		## is_position_behind() (camera-frustum only) isn't enough on its
		## own; also check the settlement's own outward normal against the
		## camera to catch "occluded by the planet" specifically.
		var occluded := _camera.is_position_behind(anchor) or _is_behind_planet(settlement, moon)
		panel.visible = not occluded
		if occluded:
			continue
		var screen_pos := _camera.unproject_position(anchor)
		panel.position = screen_pos - panel.size * 0.5

func _is_behind_planet(settlement: Settlement, moon: Moon) -> bool:
	if moon == null:
		return false
	var to_camera := (_camera.global_position - moon.global_position).normalized()
	return settlement.global_transform.basis.y.dot(to_camera) <= 0.05
