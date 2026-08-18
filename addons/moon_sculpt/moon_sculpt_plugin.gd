@tool
extends EditorPlugin
## Adds a circular brush toolbar to the 3D viewport for sculpting a selected
## Moon node's terrain_features live. Each stamp is a normal TerrainFeature
## resource appended to the array (undoable, and hand-editable afterwards in
## the Inspector just like any other entry).

const BRUSH_MIN_RADIUS := 0.03
const BRUSH_MAX_RADIUS := 0.8
const BRUSH_MIN_STRENGTH := 0.05
const BRUSH_MAX_STRENGTH := 3.0
const STAMP_INTERVAL := 0.06 # seconds between stamps while dragging

var _toolbar: HBoxContainer
var _active_toggle: Button
var _kind_option: OptionButton
var _raise_button: Button
var _lower_button: Button
var _mode_group: ButtonGroup
var _radius_slider: HSlider
var _radius_value_label: Label
var _strength_slider: HSlider
var _strength_value_label: Label

var _current_moon: Moon
var _sculpting: bool = false
var _stamp_cooldown: float = 0.0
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
			_stamp_cooldown = 0.0
			_try_stamp(viewport_camera, event.position)
		else:
			_sculpting = false
		return EditorPlugin.AFTER_GUI_INPUT_STOP

	if event is InputEventMouseMotion and _sculpting:
		var now := Time.get_ticks_msec()
		if now - _last_stamp_time >= int(STAMP_INTERVAL * 1000.0):
			_try_stamp(viewport_camera, event.position)
		return EditorPlugin.AFTER_GUI_INPUT_STOP

	return EditorPlugin.AFTER_GUI_INPUT_PASS

func _try_stamp(viewport_camera: Camera3D, screen_pos: Vector2) -> void:
	var dir := _raycast_sphere_direction(viewport_camera, screen_pos)
	if dir == Vector3.ZERO:
		return
	_last_stamp_time = Time.get_ticks_msec()

	var feature := TerrainFeature.new()
	feature.kind = _kind_option.get_selected_id() as TerrainFeature.Kind
	feature.direction = dir
	feature.angular_radius = _radius_slider.value
	var sign := 1.0 if _raise_button.button_pressed else -1.0
	feature.height = sign * _strength_slider.value
	feature.impassable = feature.kind != TerrainFeature.Kind.PLATEAU and _strength_slider.value >= 1.2
	match feature.kind:
		TerrainFeature.Kind.PLATEAU:
			feature.speed_multiplier = 1.25
			feature.risk_multiplier = 0.65
		TerrainFeature.Kind.MOUNTAIN:
			feature.speed_multiplier = 0.7
			feature.risk_multiplier = 1.5
		TerrainFeature.Kind.CRATER:
			feature.speed_multiplier = 1.0
			feature.risk_multiplier = 1.0

	var new_features: Array[TerrainFeature] = _current_moon.terrain_features.duplicate()
	new_features.append(feature)
	var old_features: Array[TerrainFeature] = _current_moon.terrain_features

	var undo_redo := get_undo_redo()
	undo_redo.create_action("Sculpt moon terrain", UndoRedo.MERGE_DISABLE, _current_moon)
	undo_redo.add_do_property(_current_moon, "terrain_features", new_features)
	undo_redo.add_undo_property(_current_moon, "terrain_features", old_features)
	undo_redo.commit_action()

func _raycast_sphere_direction(viewport_camera: Camera3D, screen_pos: Vector2) -> Vector3:
	var from := viewport_camera.project_ray_origin(screen_pos)
	var dir := viewport_camera.project_ray_normal(screen_pos)
	var center := _current_moon.global_position
	var radius := _current_moon.base_radius
	var oc := from - center
	var b := oc.dot(dir)
	var c := oc.dot(oc) - radius * radius
	var disc := b * b - c
	if disc < 0.0:
		return Vector3.ZERO
	var sqrt_disc := sqrt(disc)
	var t := -b - sqrt_disc
	if t < 0.0:
		t = -b + sqrt_disc
	if t < 0.0:
		return Vector3.ZERO
	var hit_point := from + dir * t
	return (hit_point - center).normalized()

func _build_toolbar() -> HBoxContainer:
	var box := HBoxContainer.new()
	box.name = "MoonSculptToolbar"
	box.add_child(VSeparator.new())

	_active_toggle = Button.new()
	_active_toggle.text = "Скульптинг Луны"
	_active_toggle.tooltip_text = "Пока включено: ЛКМ + перетаскивание в 3D-виде лепит рельеф Moon."
	_active_toggle.toggle_mode = true
	box.add_child(_active_toggle)

	_kind_option = OptionButton.new()
	_kind_option.add_item("Гора", TerrainFeature.Kind.MOUNTAIN)
	_kind_option.add_item("Кратер", TerrainFeature.Kind.CRATER)
	_kind_option.add_item("Плато", TerrainFeature.Kind.PLATEAU)
	box.add_child(_kind_option)

	_mode_group = ButtonGroup.new()
	_raise_button = Button.new()
	_raise_button.text = "Поднять"
	_raise_button.toggle_mode = true
	_raise_button.button_pressed = true
	_raise_button.button_group = _mode_group
	box.add_child(_raise_button)

	_lower_button = Button.new()
	_lower_button.text = "Опустить"
	_lower_button.toggle_mode = true
	_lower_button.button_group = _mode_group
	box.add_child(_lower_button)

	box.add_child(VSeparator.new())

	box.add_child(Label.new())
	box.get_child(-1).text = "Радиус"
	_radius_slider = HSlider.new()
	_radius_slider.min_value = BRUSH_MIN_RADIUS
	_radius_slider.max_value = BRUSH_MAX_RADIUS
	_radius_slider.step = 0.01
	_radius_slider.value = 0.18
	_radius_slider.custom_minimum_size = Vector2(90, 0)
	box.add_child(_radius_slider)
	_radius_value_label = Label.new()
	_radius_value_label.custom_minimum_size = Vector2(36, 0)
	box.add_child(_radius_value_label)
	_radius_slider.value_changed.connect(func(v): _radius_value_label.text = "%.2f" % v)
	_radius_value_label.text = "%.2f" % _radius_slider.value

	box.add_child(Label.new())
	box.get_child(-1).text = "Сила"
	_strength_slider = HSlider.new()
	_strength_slider.min_value = BRUSH_MIN_STRENGTH
	_strength_slider.max_value = BRUSH_MAX_STRENGTH
	_strength_slider.step = 0.05
	_strength_slider.value = 1.0
	_strength_slider.custom_minimum_size = Vector2(90, 0)
	box.add_child(_strength_slider)
	_strength_value_label = Label.new()
	_strength_value_label.custom_minimum_size = Vector2(36, 0)
	box.add_child(_strength_value_label)
	_strength_slider.value_changed.connect(func(v): _strength_value_label.text = "%.2f" % v)
	_strength_value_label.text = "%.2f" % _strength_slider.value

	return box
