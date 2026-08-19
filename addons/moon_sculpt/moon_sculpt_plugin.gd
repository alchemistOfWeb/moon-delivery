@tool
extends EditorPlugin
## Tile-edit tool for the Moon's hex grid, in the 3D viewport. Works no
## matter which node under a planet scene is selected (Moon itself, or any
## of its children like MeshVisual) - selecting a child is a very natural
## thing to do by accident, so _handles()/_edit() walk up to the nearest
## Moon ancestor instead of requiring the exact root node.
##
## With "Гексы" active, clicking a hex opens a small popup with that tile's
## passability/risk sliders (edits go through the undo/redo history) plus an
## "Add settlement" button for the same tile. "Риск" toggles the same
## risk-bucket tile coloring the game uses when a rover is selected, so
## danger zones are visible while editing, not just at runtime.
##
## Deliberately does NOT use EditorInterface.edit_resource() to show the
## tile - that hands the editor's "currently edited object" to the HexTile
## resource, which knocks the Moon node out of this plugin's _handles()/
## _edit() binding and silently breaks every click after the first. A
## self-contained popup keeps Moon as the edited object the whole time, so
## clicking never stops working.

const SETTLEMENT_SCENE_PATH := "res://entities/Settlement.tscn"
const HOVER_COLOR := Color(0.65, 0.65, 0.65, 0.45)

var _toolbar: HBoxContainer
var _edit_toggle: Button
var _risk_toggle: Button
var _settings_button: Button
var _settings_popup: PopupPanel

var _tile_label: Label
var _passability_slider: HSlider
var _passability_value_label: Label
var _risk_slider: HSlider
var _risk_value_label: Label
var _add_settlement_button: Button

var _current_moon: Moon
var _selected_tile_index: int = -1
var _updating_sliders: bool = false

func _enter_tree() -> void:
	_settings_popup = _build_settings_popup()
	EditorInterface.get_base_control().add_child(_settings_popup)
	_toolbar = _build_toolbar()
	add_control_to_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_MENU, _toolbar)

func _exit_tree() -> void:
	remove_control_from_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_MENU, _toolbar)
	_toolbar.queue_free()
	_settings_popup.queue_free()

func _handles(object: Object) -> bool:
	return _find_moon(object) != null

func _edit(object: Object) -> void:
	var new_moon := _find_moon(object)
	if new_moon != _current_moon and is_instance_valid(_current_moon):
		_current_moon.set_risk_highlight(false)
		_current_moon.clear_hover_tile()
	_current_moon = new_moon
	_selected_tile_index = -1
	_settings_popup.hide()
	_risk_toggle.button_pressed = false

static func _find_moon(object: Object) -> Moon:
	if object is Moon:
		return object
	if object is Node:
		var parent: Node = (object as Node).get_parent()
		while parent:
			if parent is Moon:
				return parent
			parent = parent.get_parent()
	return null

func _forward_3d_gui_input(viewport_camera: Camera3D, event: InputEvent) -> int:
	if _current_moon == null or not _edit_toggle.button_pressed:
		if is_instance_valid(_current_moon):
			_current_moon.clear_hover_tile()
		return EditorPlugin.AFTER_GUI_INPUT_PASS

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_try_select(viewport_camera, event.position)
		return EditorPlugin.AFTER_GUI_INPUT_STOP

	if event is InputEventMouseMotion:
		_update_hover_preview(viewport_camera, event.position)
		return EditorPlugin.AFTER_GUI_INPUT_PASS

	return EditorPlugin.AFTER_GUI_INPUT_PASS

func _try_select(viewport_camera: Camera3D, screen_pos: Vector2) -> void:
	var dir := Moon.raycast_sphere(viewport_camera, screen_pos, _current_moon.global_position, _current_moon.base_radius)
	if dir == Vector3.ZERO:
		return
	var idx := _current_moon.find_nearest_tile_index(dir)
	if idx < 0:
		return
	_selected_tile_index = idx
	_sync_sliders_from_tile()
	_refresh_add_settlement_button()
	_show_settings_popup()

## A tile already carrying a Settlement (or the Base) can't get a second one.
func _tile_is_occupied(tile_idx: int) -> bool:
	for child in _current_moon.get_children():
		if child is Settlement or child is Base:
			var occupant_dir: Vector3 = child.direction
			if _current_moon.find_nearest_tile_index(occupant_dir) == tile_idx:
				return true
	return false

func _refresh_add_settlement_button() -> void:
	if _selected_tile_index < 0:
		_add_settlement_button.disabled = true
		_add_settlement_button.text = "Добавить поселение"
		return
	if _tile_is_occupied(_selected_tile_index):
		_add_settlement_button.disabled = true
		_add_settlement_button.text = "На гексе уже есть постройка"
	else:
		_add_settlement_button.disabled = false
		_add_settlement_button.text = "Добавить поселение"

func _sync_sliders_from_tile() -> void:
	if _selected_tile_index < 0:
		return
	var tile: HexTile = _current_moon.tiles[_selected_tile_index]
	_updating_sliders = true
	_tile_label.text = "Гекс #%d" % _selected_tile_index
	_passability_slider.value = tile.passability
	_passability_value_label.text = "%.0f%%" % tile.passability
	_risk_slider.value = tile.risk
	_risk_value_label.text = "%.0f%%" % tile.risk
	_updating_sliders = false

func _show_settings_popup() -> void:
	var btn_rect := _settings_button.get_global_rect()
	var popup_pos := Vector2i(btn_rect.position.x, btn_rect.end.y)
	_settings_popup.popup(Rect2i(popup_pos, Vector2i.ZERO))

func _on_passability_changed(value: float) -> void:
	_passability_value_label.text = "%.0f%%" % value
	if _updating_sliders or _selected_tile_index < 0:
		return
	_set_tile_property("passability", value)

func _on_risk_changed(value: float) -> void:
	_risk_value_label.text = "%.0f%%" % value
	if _updating_sliders or _selected_tile_index < 0:
		return
	_set_tile_property("risk", value)

## Consecutive edits to the same property while dragging a slider merge into
## one undo step (UndoRedo.MERGE_ENDS), matching how Godot's own inspector
## sliders behave.
func _set_tile_property(property: StringName, value: float) -> void:
	var tile: HexTile = _current_moon.tiles[_selected_tile_index]
	var old_value: float = tile.get(property)
	var undo_redo := get_undo_redo()
	undo_redo.create_action("Edit tile %s" % property, UndoRedo.MERGE_ENDS)
	undo_redo.add_do_property(tile, property, value)
	undo_redo.add_undo_property(tile, property, old_value)
	undo_redo.add_do_method(_current_moon, "rebuild")
	undo_redo.add_undo_method(_current_moon, "rebuild")
	undo_redo.commit_action()

func _on_add_settlement_pressed() -> void:
	if _current_moon == null or _selected_tile_index < 0:
		return
	if _tile_is_occupied(_selected_tile_index): # defensive re-check, not just the button's disabled state
		_refresh_add_settlement_button()
		return
	var tile: HexTile = _current_moon.tiles[_selected_tile_index]
	var settlement_scene: PackedScene = load(SETTLEMENT_SCENE_PATH)
	var settlement: Settlement = settlement_scene.instantiate()
	settlement.direction = tile.direction
	settlement.name = "Settlement%d" % _selected_tile_index

	var scene_root := EditorInterface.get_edited_scene_root()
	var undo_redo := get_undo_redo()
	undo_redo.create_action("Add settlement")
	undo_redo.add_do_method(_current_moon, "add_child", settlement)
	undo_redo.add_do_method(settlement, "set_owner", scene_root)
	undo_redo.add_do_reference(settlement)
	undo_redo.add_undo_method(_current_moon, "remove_child", settlement)
	undo_redo.commit_action()
	_refresh_add_settlement_button()

func _on_risk_toggle(pressed: bool) -> void:
	if is_instance_valid(_current_moon):
		_current_moon.set_risk_highlight(pressed)

func _update_hover_preview(viewport_camera: Camera3D, screen_pos: Vector2) -> void:
	var dir := Moon.raycast_sphere(viewport_camera, screen_pos, _current_moon.global_position, _current_moon.base_radius)
	if dir == Vector3.ZERO:
		_current_moon.clear_hover_tile()
		return
	var idx := _current_moon.find_nearest_tile_index(dir)
	if idx < 0:
		_current_moon.clear_hover_tile()
		return
	_current_moon.set_hover_tile(idx, HOVER_COLOR)

func _build_toolbar() -> HBoxContainer:
	var box := HBoxContainer.new()
	box.name = "MoonSculptToolbar"
	box.add_child(VSeparator.new())

	_edit_toggle = Button.new()
	_edit_toggle.text = "Гексы"
	_edit_toggle.tooltip_text = "Пока включено: ЛКМ по гексу открывает панель с его passability/risk. Для орбиты камеры используйте среднюю кнопку мыши."
	_edit_toggle.toggle_mode = true
	_edit_toggle.toggled.connect(func(pressed): if not pressed and is_instance_valid(_current_moon): _current_moon.clear_hover_tile())
	box.add_child(_edit_toggle)

	_settings_button = Button.new()
	_settings_button.text = "⚙"
	_settings_button.tooltip_text = "Показать панель выбранного гекса"
	_settings_button.pressed.connect(func(): if _selected_tile_index >= 0: _show_settings_popup())
	box.add_child(_settings_button)

	_risk_toggle = Button.new()
	_risk_toggle.text = "Риск"
	_risk_toggle.tooltip_text = "Показать карту риска (та же раскраска, что в игре при выбранном ровере)."
	_risk_toggle.toggle_mode = true
	_risk_toggle.toggled.connect(_on_risk_toggle)
	box.add_child(_risk_toggle)

	return box

func _build_settings_popup() -> PopupPanel:
	var popup := PopupPanel.new()
	popup.name = "MoonSculptTileSettings"

	var vbox := VBoxContainer.new()
	popup.add_child(vbox)

	_tile_label = Label.new()
	_tile_label.text = "Гекс не выбран"
	vbox.add_child(_tile_label)
	vbox.add_child(HSeparator.new())

	_passability_slider = _make_slider()
	_passability_value_label = _add_slider_row(vbox, "Проходимость", _passability_slider)
	_passability_slider.value_changed.connect(_on_passability_changed)

	_risk_slider = _make_slider()
	_risk_value_label = _add_slider_row(vbox, "Риск", _risk_slider)
	_risk_slider.value_changed.connect(_on_risk_changed)
	_risk_slider.tooltip_text = "Шанс безвозвратно потерять ровер за один заезд на этот гекс."

	vbox.add_child(HSeparator.new())

	_add_settlement_button = Button.new()
	_add_settlement_button.text = "Добавить поселение"
	_add_settlement_button.tooltip_text = "Добавляет поселение на этот гекс."
	_add_settlement_button.disabled = true
	_add_settlement_button.pressed.connect(_on_add_settlement_pressed)
	vbox.add_child(_add_settlement_button)

	return popup

func _add_slider_row(parent: VBoxContainer, label_text: String, slider: HSlider) -> Label:
	var row := HBoxContainer.new()
	parent.add_child(row)

	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size = Vector2(100, 0)
	row.add_child(label)

	row.add_child(slider)

	var value_label := Label.new()
	value_label.custom_minimum_size = Vector2(45, 0)
	value_label.text = "0%"
	row.add_child(value_label)

	return value_label

func _make_slider() -> HSlider:
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 100.0
	s.step = 1.0
	s.custom_minimum_size = Vector2(160, 0)
	return s
