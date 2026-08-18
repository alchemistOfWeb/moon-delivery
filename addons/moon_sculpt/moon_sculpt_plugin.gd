@tool
extends EditorPlugin
## Brush for painting the Moon's discrete hex tile grid directly in the 3D
## viewport. Paints real HexTile data (kind/height/impassable/speed/risk) on
## the tile under the cursor, plus its neighbors out to "Brush size" hex-hops
## - Moon.gd's `tiles` setter rebuilds the actual mesh, so the bump is
## visible immediately as you drag.
##
## The 3D viewport toolbar row only ever holds two small buttons; all the
## sliders live in a PopupPanel instead (see moon_sculpt_plugin.gd history -
## an inline toolbar wide enough to hold them forced the Inspector dock off
## to the side).

const STRENGTH_MIN := 0.05
const STRENGTH_MAX := 3.0
const SLIDER_MIN := 0.1
const SLIDER_MAX := 3.0
const STAMP_INTERVAL_MSEC := 90
const BRUSH_SIZE_MAX := 4

const KIND_PRESETS := {
	HexTile.Kind.MOUNTAIN: {"raise": true, "impassable": false, "strength": 1.0, "speed": 0.7, "risk": 1.5},
	HexTile.Kind.CRATER: {"raise": false, "impassable": true, "strength": 1.2, "speed": 1.0, "risk": 1.0},
	HexTile.Kind.PLATEAU: {"raise": true, "impassable": false, "strength": 0.35, "speed": 1.25, "risk": 0.65},
	HexTile.Kind.PLAIN: {"raise": true, "impassable": false, "strength": 0.0, "speed": 1.0, "risk": 1.0},
}

var _toolbar: HBoxContainer
var _active_toggle: Button
var _settings_button: Button
var _settings_popup: PopupPanel

var _kind_option: OptionButton
var _raise_button: Button
var _lower_button: Button
var _mode_group: ButtonGroup
var _impassable_toggle: Button
var _brush_size_slider: HSlider
var _brush_size_value_label: Label
var _strength_slider: HSlider
var _strength_value_label: Label
var _speed_slider: HSlider
var _speed_value_label: Label
var _risk_slider: HSlider
var _risk_value_label: Label

var _current_moon: Moon
var _sculpting: bool = false
var _last_stamp_time: int = 0
var _preview_root: Node3D

func _enter_tree() -> void:
	_settings_popup = _build_settings_popup()
	EditorInterface.get_base_control().add_child(_settings_popup)
	_toolbar = _build_toolbar()
	add_control_to_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_MENU, _toolbar)
	_preview_root = Node3D.new()
	_preview_root.name = "_MoonSculptBrushPreview"

func _exit_tree() -> void:
	remove_control_from_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_MENU, _toolbar)
	_toolbar.queue_free()
	_settings_popup.queue_free()
	_preview_root.queue_free()

func _handles(object: Object) -> bool:
	return object is Moon

func _edit(object: Object) -> void:
	_current_moon = object as Moon
	if _current_moon:
		if _preview_root.get_parent() != _current_moon:
			if _preview_root.get_parent():
				_preview_root.get_parent().remove_child(_preview_root)
			_current_moon.add_child(_preview_root)
	else:
		_clear_preview()

func _forward_3d_gui_input(viewport_camera: Camera3D, event: InputEvent) -> int:
	if _current_moon == null or not _active_toggle.button_pressed:
		_clear_preview()
		return EditorPlugin.AFTER_GUI_INPUT_PASS

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_sculpting = true
			_last_stamp_time = 0
			_try_paint(viewport_camera, event.position)
		else:
			_sculpting = false
		return EditorPlugin.AFTER_GUI_INPUT_STOP

	if event is InputEventMouseMotion:
		_update_preview(viewport_camera, event.position)
		if _sculpting:
			var now := Time.get_ticks_msec()
			if now - _last_stamp_time >= STAMP_INTERVAL_MSEC:
				_try_paint(viewport_camera, event.position)
			return EditorPlugin.AFTER_GUI_INPUT_STOP

	return EditorPlugin.AFTER_GUI_INPUT_PASS

func _affected_tiles(center_idx: int) -> Array[int]:
	var brush_size := int(_brush_size_slider.value)
	var dist := _current_moon.hex_distances_from(center_idx)
	var affected: Array[int] = []
	for i in _current_moon.tiles.size():
		if dist[i] >= 0 and dist[i] <= brush_size:
			affected.append(i)
	return affected

func _try_paint(viewport_camera: Camera3D, screen_pos: Vector2) -> void:
	var dir := Moon.raycast_sphere(viewport_camera, screen_pos, _current_moon.global_position, _current_moon.base_radius)
	if dir == Vector3.ZERO:
		return
	var center_idx := _current_moon.find_nearest_tile_index(dir)
	if center_idx < 0:
		return
	_last_stamp_time = Time.get_ticks_msec()

	var kind: HexTile.Kind = _kind_option.get_selected_id() as HexTile.Kind
	var sign := 1.0 if _raise_button.button_pressed else -1.0
	var height := sign * _strength_slider.value
	var impassable: bool = _impassable_toggle.button_pressed
	var speed: float = _speed_slider.value
	var risk: float = _risk_slider.value

	var old_tiles: Array[HexTile] = _current_moon.tiles
	var new_tiles: Array[HexTile] = old_tiles.duplicate()
	for idx in _affected_tiles(center_idx):
		var src: HexTile = old_tiles[idx]
		var copy := HexTile.new()
		copy.direction = src.direction
		copy.neighbor_indices = src.neighbor_indices
		copy.corner_face_indices = src.corner_face_indices
		copy.kind = kind
		copy.height = height
		copy.impassable = impassable
		copy.speed_multiplier = speed
		copy.risk_multiplier = risk
		new_tiles[idx] = copy

	var undo_redo := get_undo_redo()
	undo_redo.create_action("Sculpt moon terrain", UndoRedo.MERGE_DISABLE, _current_moon)
	undo_redo.add_do_property(_current_moon, "tiles", new_tiles)
	undo_redo.add_undo_property(_current_moon, "tiles", old_tiles)
	undo_redo.commit_action()

func _on_kind_selected(_index: int) -> void:
	var kind: HexTile.Kind = _kind_option.get_selected_id() as HexTile.Kind
	var preset: Dictionary = KIND_PRESETS.get(kind, {})
	if preset.is_empty():
		return
	_raise_button.button_pressed = preset["raise"]
	_lower_button.button_pressed = not preset["raise"]
	_impassable_toggle.button_pressed = preset["impassable"]
	_strength_slider.value = preset["strength"]
	_speed_slider.value = preset["speed"]
	_risk_slider.value = preset["risk"]

func _clear_preview() -> void:
	for child in _preview_root.get_children():
		child.queue_free()

func _update_preview(viewport_camera: Camera3D, screen_pos: Vector2) -> void:
	var dir := Moon.raycast_sphere(viewport_camera, screen_pos, _current_moon.global_position, _current_moon.base_radius)
	if dir == Vector3.ZERO:
		_clear_preview()
		return
	var center_idx := _current_moon.find_nearest_tile_index(dir)
	if center_idx < 0:
		_clear_preview()
		return

	var affected := _affected_tiles(center_idx)
	_clear_preview()
	for idx in affected:
		_preview_root.add_child(_make_marker(_current_moon.tiles[idx].direction))

func _make_marker(dir: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	var r: float = _current_moon.base_radius * 0.09
	mesh.radius = r
	mesh.height = r * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.95, 0.2, 0.55)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.mesh = mesh
	mi.global_transform = Transform3D(Basis.IDENTITY, dir.normalized() * (_current_moon.base_radius * 1.06))
	return mi

func _build_toolbar() -> HBoxContainer:
	var box := HBoxContainer.new()
	box.name = "MoonSculptToolbar"
	box.add_child(VSeparator.new())

	_active_toggle = Button.new()
	_active_toggle.text = "Скульптинг"
	_active_toggle.tooltip_text = "Пока включено: ЛКМ + перетаскивание в 3D-виде красит тайлы Moon. Для орбиты камеры используйте среднюю кнопку мыши."
	_active_toggle.toggle_mode = true
	_active_toggle.toggled.connect(func(pressed): if not pressed: _clear_preview())
	box.add_child(_active_toggle)

	_settings_button = Button.new()
	_settings_button.text = "⚙"
	_settings_button.tooltip_text = "Настройки кисти (тип, размер, сила, скорость, риск)"
	_settings_button.pressed.connect(_toggle_settings_popup)
	box.add_child(_settings_button)

	return box

func _toggle_settings_popup() -> void:
	if _settings_popup.visible:
		_settings_popup.hide()
		return
	var btn_rect := _settings_button.get_global_rect()
	var popup_pos := Vector2i(btn_rect.position.x, btn_rect.end.y)
	_settings_popup.popup(Rect2i(popup_pos, Vector2i.ZERO))

func _build_settings_popup() -> PopupPanel:
	var popup := PopupPanel.new()
	popup.name = "MoonSculptSettings"

	var vbox := VBoxContainer.new()
	popup.add_child(vbox)

	var kind_row := HBoxContainer.new()
	vbox.add_child(kind_row)
	_kind_option = OptionButton.new()
	_kind_option.add_item("Гора", HexTile.Kind.MOUNTAIN)
	_kind_option.add_item("Кратер", HexTile.Kind.CRATER)
	_kind_option.add_item("Плато", HexTile.Kind.PLATEAU)
	_kind_option.add_item("Равнина", HexTile.Kind.PLAIN)
	_kind_option.item_selected.connect(_on_kind_selected)
	kind_row.add_child(_kind_option)

	var mode_row := HBoxContainer.new()
	vbox.add_child(mode_row)
	_mode_group = ButtonGroup.new()
	_raise_button = Button.new()
	_raise_button.text = "Поднять"
	_raise_button.toggle_mode = true
	_raise_button.button_pressed = true
	_raise_button.button_group = _mode_group
	mode_row.add_child(_raise_button)
	_lower_button = Button.new()
	_lower_button.text = "Опустить"
	_lower_button.toggle_mode = true
	_lower_button.button_group = _mode_group
	mode_row.add_child(_lower_button)

	_impassable_toggle = Button.new()
	_impassable_toggle.text = "Непроходимо"
	_impassable_toggle.toggle_mode = true
	vbox.add_child(_impassable_toggle)

	vbox.add_child(HSeparator.new())

	_brush_size_slider = _make_slider(0, BRUSH_SIZE_MAX, 1, 0)
	_brush_size_value_label = _add_slider_row(vbox, "Размер (тайлов)", _brush_size_slider)

	_strength_slider = _make_slider(STRENGTH_MIN, STRENGTH_MAX, 0.05, 1.0)
	_strength_value_label = _add_slider_row(vbox, "Сила", _strength_slider)

	_speed_slider = _make_slider(SLIDER_MIN, SLIDER_MAX, 0.05, 0.7)
	_speed_value_label = _add_slider_row(vbox, "Скорость", _speed_slider)

	_risk_slider = _make_slider(SLIDER_MIN, SLIDER_MAX, 0.05, 1.5)
	_risk_value_label = _add_slider_row(vbox, "Риск", _risk_slider)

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
	value_label.custom_minimum_size = Vector2(40, 0)
	value_label.text = "%.2f" % slider.value
	row.add_child(value_label)
	slider.value_changed.connect(func(v): value_label.text = "%.2f" % v)

	return value_label

func _make_slider(min_v: float, max_v: float, step: float, default_v: float) -> HSlider:
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.value = default_v
	s.custom_minimum_size = Vector2(140, 0)
	return s
