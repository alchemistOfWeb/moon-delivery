@tool
extends EditorPlugin
## Circular brush for sculpting Moon terrain relief directly in the 3D
## viewport. Appends TerrainFeature entries (real vertex displacement, not a
## decal) to Moon.terrain_features via Moon's own analytic raycast_sphere()
## for hit-testing; Moon.gd's `terrain_features` setter rebuilds the actual
## mesh, so the bump is visible immediately as you drag.
##
## The 3D viewport toolbar row only ever holds two small buttons. All the
## sliders live in a PopupPanel instead of the toolbar itself - an earlier
## version put everything inline in the toolbar, which was wide enough to
## force the viewport's minimum width up and squeeze the Inspector dock off
## to the side. A popup doesn't participate in the docked layout at all, so
## it can't do that regardless of how many controls are in it.

const BRUSH_MIN_RADIUS := 0.03
const BRUSH_MAX_RADIUS := 0.8
const STRENGTH_MIN := 0.05
const STRENGTH_MAX := 3.0
const SLIDER_MIN := 0.1
const SLIDER_MAX := 3.0
const STAMP_INTERVAL_MSEC := 60

const KIND_PRESETS := {
	TerrainFeature.Kind.MOUNTAIN: {"raise": true, "impassable": false, "strength": 1.0, "speed": 0.7, "risk": 1.5},
	TerrainFeature.Kind.CRATER: {"raise": false, "impassable": true, "strength": 1.2, "speed": 1.0, "risk": 1.0},
	TerrainFeature.Kind.PLATEAU: {"raise": true, "impassable": false, "strength": 0.35, "speed": 1.25, "risk": 0.65},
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
var _radius_slider: HSlider
var _radius_value_label: Label
var _strength_slider: HSlider
var _strength_value_label: Label
var _speed_slider: HSlider
var _speed_value_label: Label
var _risk_slider: HSlider
var _risk_value_label: Label

var _current_moon: Moon
var _sculpting: bool = false
var _last_stamp_time: int = 0
var _brush_preview: MeshInstance3D

func _enter_tree() -> void:
	_settings_popup = _build_settings_popup()
	EditorInterface.get_base_control().add_child(_settings_popup)
	_toolbar = _build_toolbar()
	add_control_to_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_MENU, _toolbar)
	_brush_preview = _build_brush_preview()

func _exit_tree() -> void:
	remove_control_from_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_MENU, _toolbar)
	_toolbar.queue_free()
	_settings_popup.queue_free()
	_brush_preview.queue_free()

func _handles(object: Object) -> bool:
	return object is Moon

func _edit(object: Object) -> void:
	_current_moon = object as Moon
	if _current_moon:
		if _brush_preview.get_parent() != _current_moon:
			if _brush_preview.get_parent():
				_brush_preview.get_parent().remove_child(_brush_preview)
			_current_moon.add_child(_brush_preview)
	else:
		_brush_preview.visible = false

func _forward_3d_gui_input(viewport_camera: Camera3D, event: InputEvent) -> int:
	if _current_moon == null or not _active_toggle.button_pressed:
		_brush_preview.visible = false
		return EditorPlugin.AFTER_GUI_INPUT_PASS

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_sculpting = true
			_last_stamp_time = 0
			_try_stamp(viewport_camera, event.position)
		else:
			_sculpting = false
		return EditorPlugin.AFTER_GUI_INPUT_STOP

	if event is InputEventMouseMotion:
		_update_brush_preview(viewport_camera, event.position)
		if _sculpting:
			var now := Time.get_ticks_msec()
			if now - _last_stamp_time >= STAMP_INTERVAL_MSEC:
				_try_stamp(viewport_camera, event.position)
			return EditorPlugin.AFTER_GUI_INPUT_STOP

	return EditorPlugin.AFTER_GUI_INPUT_PASS

func _update_brush_preview(viewport_camera: Camera3D, screen_pos: Vector2) -> void:
	var dir := Moon.raycast_sphere(viewport_camera, screen_pos, _current_moon.global_position, _current_moon.base_radius)
	if dir == Vector3.ZERO:
		_brush_preview.visible = false
		return
	_refresh_brush_preview_mesh()
	var normal := dir
	var arbitrary := Vector3.RIGHT if absf(normal.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var tangent := normal.cross(arbitrary).normalized()
	var basis := Basis.looking_at(tangent, normal)
	# Sit slightly above the surface so the ring doesn't z-fight with the terrain.
	var pos := _current_moon.get_surface_point(dir) + normal * (_current_moon.base_radius * 0.004)
	_brush_preview.global_transform = Transform3D(basis, pos)
	_brush_preview.visible = true

func _refresh_brush_preview_mesh() -> void:
	var torus := TorusMesh.new()
	var outer: float = maxf(_radius_slider.value * _current_moon.base_radius, 0.05)
	torus.outer_radius = outer
	torus.inner_radius = outer * 0.92
	torus.rings = 6
	torus.ring_segments = 32
	_brush_preview.mesh = torus

func _build_brush_preview() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "_MoonSculptBrushPreview"
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.95, 0.2, 0.9)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.visible = false
	return mi

func _try_stamp(viewport_camera: Camera3D, screen_pos: Vector2) -> void:
	var dir := Moon.raycast_sphere(viewport_camera, screen_pos, _current_moon.global_position, _current_moon.base_radius)
	if dir == Vector3.ZERO:
		return
	_last_stamp_time = Time.get_ticks_msec()

	var feature := TerrainFeature.new()
	feature.kind = _kind_option.get_selected_id() as TerrainFeature.Kind
	feature.direction = dir
	feature.angular_radius = _radius_slider.value
	var sign := 1.0 if _raise_button.button_pressed else -1.0
	feature.height = sign * _strength_slider.value
	feature.impassable = _impassable_toggle.button_pressed
	feature.speed_multiplier = _speed_slider.value
	feature.risk_multiplier = _risk_slider.value

	var new_features: Array[TerrainFeature] = _current_moon.terrain_features.duplicate()
	new_features.append(feature)
	var old_features: Array[TerrainFeature] = _current_moon.terrain_features

	var undo_redo := get_undo_redo()
	undo_redo.create_action("Sculpt moon terrain", UndoRedo.MERGE_DISABLE, _current_moon)
	undo_redo.add_do_property(_current_moon, "terrain_features", new_features)
	undo_redo.add_undo_property(_current_moon, "terrain_features", old_features)
	undo_redo.commit_action()

func _on_kind_selected(_index: int) -> void:
	var kind: TerrainFeature.Kind = _kind_option.get_selected_id() as TerrainFeature.Kind
	var preset: Dictionary = KIND_PRESETS.get(kind, {})
	if preset.is_empty():
		return
	_raise_button.button_pressed = preset["raise"]
	_lower_button.button_pressed = not preset["raise"]
	_impassable_toggle.button_pressed = preset["impassable"]
	_strength_slider.value = preset["strength"]
	_speed_slider.value = preset["speed"]
	_risk_slider.value = preset["risk"]

func _toggle_settings_popup() -> void:
	if _settings_popup.visible:
		_settings_popup.hide()
		return
	var btn_rect := _settings_button.get_global_rect()
	var popup_pos := Vector2i(btn_rect.position.x, btn_rect.end.y)
	_settings_popup.popup(Rect2i(popup_pos, Vector2i.ZERO))

func _build_toolbar() -> HBoxContainer:
	var box := HBoxContainer.new()
	box.name = "MoonSculptToolbar"
	box.add_child(VSeparator.new())

	_active_toggle = Button.new()
	_active_toggle.text = "Скульптинг"
	_active_toggle.tooltip_text = "Пока включено: ЛКМ + перетаскивание в 3D-виде лепит рельеф Moon. Для орбиты камеры используйте среднюю кнопку мыши."
	_active_toggle.toggle_mode = true
	_active_toggle.toggled.connect(func(pressed): if not pressed: _brush_preview.visible = false)
	box.add_child(_active_toggle)

	_settings_button = Button.new()
	_settings_button.text = "⚙"
	_settings_button.tooltip_text = "Настройки кисти (тип зоны, радиус, сила, скорость, риск)"
	_settings_button.pressed.connect(_toggle_settings_popup)
	box.add_child(_settings_button)

	return box

func _build_settings_popup() -> PopupPanel:
	var popup := PopupPanel.new()
	popup.name = "MoonSculptSettings"

	var vbox := VBoxContainer.new()
	popup.add_child(vbox)

	var kind_row := HBoxContainer.new()
	vbox.add_child(kind_row)
	_kind_option = OptionButton.new()
	_kind_option.add_item("Гора", TerrainFeature.Kind.MOUNTAIN)
	_kind_option.add_item("Кратер", TerrainFeature.Kind.CRATER)
	_kind_option.add_item("Плато", TerrainFeature.Kind.PLATEAU)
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

	_radius_slider = _make_slider(BRUSH_MIN_RADIUS, BRUSH_MAX_RADIUS, 0.01, 0.18)
	_radius_value_label = _add_slider_row(vbox, "Радиус", _radius_slider)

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
	label.custom_minimum_size = Vector2(70, 0)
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
