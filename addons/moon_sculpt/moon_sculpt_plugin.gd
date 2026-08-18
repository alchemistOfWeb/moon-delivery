@tool
extends EditorPlugin
## Circular brush for painting Moon.terrain_features (the invisible gameplay
## obstacle/speed/risk layer) in the 3D viewport. Never touches the visual
## SphereMesh - only appends TerrainFeature entries to the exported array,
## using Moon's own analytic raycast_sphere() for hit-testing. Moon.gd draws
## the actual editor-only feedback discs whenever the array changes.

const BRUSH_MIN_RADIUS := 0.03
const BRUSH_MAX_RADIUS := 0.8
const SLIDER_MIN := 0.1
const SLIDER_MAX := 3.0
const STAMP_INTERVAL_MSEC := 60

const KIND_PRESETS := {
	TerrainFeature.Kind.MOUNTAIN: {"impassable": false, "speed": 0.7, "risk": 1.5},
	TerrainFeature.Kind.CRATER: {"impassable": true, "speed": 1.0, "risk": 1.0},
	TerrainFeature.Kind.PLATEAU: {"impassable": false, "speed": 1.25, "risk": 0.65},
}

var _toolbar: HBoxContainer
var _active_toggle: Button
var _kind_option: OptionButton
var _impassable_toggle: Button
var _radius_slider: HSlider
var _radius_value_label: Label
var _speed_slider: HSlider
var _speed_value_label: Label
var _risk_slider: HSlider
var _risk_value_label: Label

var _current_moon: Moon
var _sculpting: bool = false
var _last_stamp_time: int = 0

func _enter_tree() -> void:
	_toolbar = _build_toolbar()
	add_control_to_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_MENU, _toolbar)

func _exit_tree() -> void:
	remove_control_from_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_MENU, _toolbar)
	_toolbar.queue_free()

func _handles(object: Object) -> bool:
	return object is Moon

func _edit(object: Object) -> void:
	_current_moon = object as Moon

func _forward_3d_gui_input(viewport_camera: Camera3D, event: InputEvent) -> int:
	if _current_moon == null or not _active_toggle.button_pressed:
		return EditorPlugin.AFTER_GUI_INPUT_PASS

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_sculpting = true
			_last_stamp_time = 0
			_try_stamp(viewport_camera, event.position)
		else:
			_sculpting = false
		return EditorPlugin.AFTER_GUI_INPUT_STOP

	if event is InputEventMouseMotion and _sculpting:
		var now := Time.get_ticks_msec()
		if now - _last_stamp_time >= STAMP_INTERVAL_MSEC:
			_try_stamp(viewport_camera, event.position)
		return EditorPlugin.AFTER_GUI_INPUT_STOP

	return EditorPlugin.AFTER_GUI_INPUT_PASS

func _try_stamp(viewport_camera: Camera3D, screen_pos: Vector2) -> void:
	var dir := Moon.raycast_sphere(viewport_camera, screen_pos, _current_moon.global_position, _current_moon.base_radius)
	if dir == Vector3.ZERO:
		return
	_last_stamp_time = Time.get_ticks_msec()

	var feature := TerrainFeature.new()
	feature.kind = _kind_option.get_selected_id() as TerrainFeature.Kind
	feature.direction = dir
	feature.angular_radius = _radius_slider.value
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
	_impassable_toggle.button_pressed = preset["impassable"]
	_speed_slider.value = preset["speed"]
	_risk_slider.value = preset["risk"]

func _build_toolbar() -> HBoxContainer:
	var box := HBoxContainer.new()
	box.name = "MoonSculptToolbar"
	box.add_child(VSeparator.new())

	_active_toggle = Button.new()
	_active_toggle.text = "Скульптинг Луны"
	_active_toggle.tooltip_text = "Пока включено: ЛКМ + перетаскивание в 3D-виде красит зоны рельефа Moon (кратеры/горы/плато). Для орбиты камеры используйте среднюю кнопку мыши."
	_active_toggle.toggle_mode = true
	box.add_child(_active_toggle)

	_kind_option = OptionButton.new()
	_kind_option.add_item("Гора", TerrainFeature.Kind.MOUNTAIN)
	_kind_option.add_item("Кратер", TerrainFeature.Kind.CRATER)
	_kind_option.add_item("Плато", TerrainFeature.Kind.PLATEAU)
	_kind_option.item_selected.connect(_on_kind_selected)
	box.add_child(_kind_option)

	_impassable_toggle = Button.new()
	_impassable_toggle.text = "Непроходимо"
	_impassable_toggle.toggle_mode = true
	box.add_child(_impassable_toggle)

	box.add_child(VSeparator.new())

	box.add_child(_make_label("Радиус"))
	_radius_slider = _make_slider(BRUSH_MIN_RADIUS, BRUSH_MAX_RADIUS, 0.01, 0.18)
	box.add_child(_radius_slider)
	_radius_value_label = _make_value_label()
	box.add_child(_radius_value_label)
	_radius_slider.value_changed.connect(func(v): _radius_value_label.text = "%.2f" % v)
	_radius_value_label.text = "%.2f" % _radius_slider.value

	box.add_child(_make_label("Скорость"))
	_speed_slider = _make_slider(SLIDER_MIN, SLIDER_MAX, 0.05, 0.7)
	box.add_child(_speed_slider)
	_speed_value_label = _make_value_label()
	box.add_child(_speed_value_label)
	_speed_slider.value_changed.connect(func(v): _speed_value_label.text = "%.2f" % v)
	_speed_value_label.text = "%.2f" % _speed_slider.value

	box.add_child(_make_label("Риск"))
	_risk_slider = _make_slider(SLIDER_MIN, SLIDER_MAX, 0.05, 1.5)
	box.add_child(_risk_slider)
	_risk_value_label = _make_value_label()
	box.add_child(_risk_value_label)
	_risk_slider.value_changed.connect(func(v): _risk_value_label.text = "%.2f" % v)
	_risk_value_label.text = "%.2f" % _risk_slider.value

	return box

func _make_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l

func _make_value_label() -> Label:
	var l := Label.new()
	l.custom_minimum_size = Vector2(36, 0)
	return l

func _make_slider(min_v: float, max_v: float, step: float, default_v: float) -> HSlider:
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.value = default_v
	s.custom_minimum_size = Vector2(80, 0)
	return s
