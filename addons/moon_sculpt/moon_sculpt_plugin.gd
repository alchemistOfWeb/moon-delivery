@tool
extends EditorPlugin
## Tile-edit tool for the Moon's hex grid, in the 3D viewport. Works no
## matter which node under a planet scene is selected (Moon itself, or any
## of its children like MeshVisual) - selecting a child is a very natural
## thing to do by accident, so _handles()/_edit() walk up to the nearest
## Moon ancestor instead of requiring the exact root node.
##
## Two mutually exclusive modes (clicking one turns the other off):
## - "Гексы": click a hex to open a small popup with its exact
##   passability/risk sliders (point editing) plus "Add settlement".
## - "Кисть": hold and drag LMB across the sphere to paint every hex the
##   cursor crosses with the current brush preset - see the panel docked to
##   the right of the 3D viewport. Passability, risk and the decorative
##   visual variant are independent settings that are never combined in one
##   stroke: a mode selector at the top of the panel picks exactly one of
##   the three to paint, and only that one's preset grid is shown/applied.
##   (They used to be three simultaneously-stackable checkboxes; that made
##   it easy to leave "Визуал" armed on NONE and silently wipe decorations
##   while just touching up risk elsewhere - painting is now always one
##   channel at a time.) The whole drag (mouse down to mouse up) is a single
##   undo step.
## "Риск" toggles the same risk-bucket tile coloring the game uses when a
## rover is selected, so danger zones are visible while editing too.
## "Проходимость" is the analogous map for passability - editor/dev-mode
## only, not used anywhere in the actual game. The two are mutually
## exclusive, same pattern as "Гексы"/"Кисть" above.
##
## Deliberately does NOT use EditorInterface.edit_resource() to show the
## tile - that hands the editor's "currently edited object" to the HexTile
## resource, which knocks the Moon node out of this plugin's _handles()/
## _edit() binding and silently breaks every click after the first. A
## self-contained popup keeps Moon as the edited object the whole time, so
## clicking never stops working.

const SETTLEMENT_SCENE_PATH := "res://entities/Settlement.tscn"
const HOVER_COLOR := Color(0.65, 0.65, 0.65, 0.45)

const RISK_PRESETS: Array[float] = [0.0, 1.0, 3.0, 5.0, 10.0, 15.0]
const PASSABILITY_PRESETS: Array[float] = [100.0, 90.0, 80.0, 50.0, 30.0, 0.0]
const VISUAL_PRESETS := [
	{"variant": HexTile.VisualVariant.NONE, "label": "Нет"},
	{"variant": HexTile.VisualVariant.MOUNTAIN, "label": "Горы"},
	{"variant": HexTile.VisualVariant.TALL_MOUNTAINS, "label": "Высокие горы"},
	{"variant": HexTile.VisualVariant.CRATERS, "label": "Кратеры"},
	{"variant": HexTile.VisualVariant.BIG_CRATER, "label": "Большой кратер"},
	{"variant": HexTile.VisualVariant.BUGS_RED, "label": "Жуки (красные)"},
	{"variant": HexTile.VisualVariant.BUGS_YELLOW, "label": "Жуки (жёлтые)"},
	{"variant": HexTile.VisualVariant.BUGS_PURPLE, "label": "Жуки (фиолетовые)"},
]

var _toolbar: HBoxContainer
var _edit_toggle: Button
var _paint_toggle: Button
var _risk_toggle: Button
var _passability_toggle: Button
var _settings_button: Button
var _settings_popup: PopupPanel
var _brush_panel: PanelContainer

var _tile_label: Label
var _passability_slider: HSlider
var _passability_value_label: Label
var _risk_slider: HSlider
var _risk_value_label: Label
var _add_settlement_button: Button

var _current_moon: Moon
var _selected_tile_index: int = -1
var _updating_sliders: bool = false

## --- Brush state (see "Кисть" mode above) ---
## Exactly one channel paints at a time - see _paint_tile.
enum BrushMode { PASSABILITY, RISK, VISUAL }
var _brush_mode: BrushMode = BrushMode.PASSABILITY
var _brush_passability_value: float = PASSABILITY_PRESETS[0]
var _brush_risk_value: float = RISK_PRESETS[0]
var _brush_visual_value: HexTile.VisualVariant = HexTile.VisualVariant.NONE

var _passability_section: Control
var _risk_section: Control
var _visual_section: Control

var _painting: bool = false
var _stroke_touched: Dictionary = {} ## tile_idx -> true, tiles already handled this stroke
var _stroke_has_changes: bool = false

func _enter_tree() -> void:
	## Toolbar first and unconditionally: _edit_toggle/_paint_toggle etc. are
	## read on every _forward_3d_gui_input call, so if anything below throws
	## (e.g. a container not ready yet), the toolbar buttons still exist and
	## the plugin degrades instead of spamming "access on Nil" errors.
	_toolbar = _build_toolbar()
	add_control_to_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_MENU, _toolbar)

	_settings_popup = _build_settings_popup()
	EditorInterface.get_base_control().add_child(_settings_popup)

	_brush_panel = _build_brush_panel()
	_brush_panel.visible = false
	add_control_to_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_SIDE_RIGHT, _brush_panel)

func _exit_tree() -> void:
	if is_instance_valid(_toolbar):
		remove_control_from_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_MENU, _toolbar)
		_toolbar.queue_free()
	if is_instance_valid(_brush_panel):
		remove_control_from_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_SIDE_RIGHT, _brush_panel)
		_brush_panel.queue_free()
	if is_instance_valid(_settings_popup):
		_settings_popup.queue_free()

func _handles(object: Object) -> bool:
	return _find_moon(object) != null

func _edit(object: Object) -> void:
	var new_moon := _find_moon(object)
	if new_moon != _current_moon and is_instance_valid(_current_moon):
		_current_moon.set_risk_highlight(false)
		_current_moon.set_passability_highlight(false)
		_current_moon.clear_hover_tile()
	_current_moon = new_moon
	_selected_tile_index = -1
	_painting = false
	_settings_popup.hide()
	_risk_toggle.button_pressed = false
	_passability_toggle.button_pressed = false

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
	if _current_moon == null or not is_instance_valid(_paint_toggle) or not is_instance_valid(_edit_toggle):
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if _paint_toggle.button_pressed:
		return _handle_paint_input(viewport_camera, event)
	if _edit_toggle.button_pressed:
		return _handle_edit_input(viewport_camera, event)
	_current_moon.clear_hover_tile()
	return EditorPlugin.AFTER_GUI_INPUT_PASS

func _handle_edit_input(viewport_camera: Camera3D, event: InputEvent) -> int:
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
## sliders behave. mark_dirty() (not rebuild() directly) so many ticks in
## the same frame collapse into a single mesh rebuild - see Moon.mark_dirty.
func _set_tile_property(property: StringName, value: float) -> void:
	var tile: HexTile = _current_moon.tiles[_selected_tile_index]
	var old_value: float = tile.get(property)
	var undo_redo := get_undo_redo()
	undo_redo.create_action("Edit tile %s" % property, UndoRedo.MERGE_ENDS)
	undo_redo.add_do_property(tile, property, value)
	undo_redo.add_undo_property(tile, property, old_value)
	undo_redo.add_do_method(_current_moon, "mark_dirty")
	undo_redo.add_undo_method(_current_moon, "mark_dirty")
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
	if pressed:
		_passability_toggle.button_pressed = false
	if is_instance_valid(_current_moon):
		_current_moon.set_risk_highlight(pressed)

func _on_passability_toggle(pressed: bool) -> void:
	if pressed:
		_risk_toggle.button_pressed = false
	if is_instance_valid(_current_moon):
		_current_moon.set_passability_highlight(pressed)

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

## --- Paint brush (continuous multi-hex painting) ---

func _handle_paint_input(viewport_camera: Camera3D, event: InputEvent) -> int:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_begin_paint_stroke()
			_paint_at(viewport_camera, event.position)
		else:
			_end_paint_stroke()
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if event is InputEventMouseMotion:
		_update_hover_preview(viewport_camera, event.position)
		if _painting:
			_paint_at(viewport_camera, event.position)
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	return EditorPlugin.AFTER_GUI_INPUT_PASS

func _begin_paint_stroke() -> void:
	_painting = true
	_stroke_touched.clear()
	_stroke_has_changes = false
	get_undo_redo().create_action("Paint tiles")

## The whole stroke - however many tiles it touched - is one undo step;
## values were already applied live as the cursor crossed each tile (see
## _paint_tile), so this just records the history without re-running it
## (commit_action(false)).
func _end_paint_stroke() -> void:
	_painting = false
	if not _stroke_has_changes:
		return
	var undo_redo := get_undo_redo()
	undo_redo.add_do_method(_current_moon, "mark_dirty")
	undo_redo.add_undo_method(_current_moon, "mark_dirty")
	undo_redo.commit_action(false)

func _paint_at(viewport_camera: Camera3D, screen_pos: Vector2) -> void:
	var dir := Moon.raycast_sphere(viewport_camera, screen_pos, _current_moon.global_position, _current_moon.base_radius)
	if dir == Vector3.ZERO:
		return
	var idx := _current_moon.find_nearest_tile_index(dir)
	if idx < 0 or _stroke_touched.has(idx):
		return
	_stroke_touched[idx] = true
	_paint_tile(idx)

## Applies whichever single channel is currently selected (_brush_mode) to
## one tile, live (so the sphere updates as you drag) while also staging
## do/undo pairs on the in-progress stroke action for later undo/redo.
## Deliberately never touches more than one of passability/risk/visual per
## tile - they're independent settings, not something a stroke should mix.
func _paint_tile(tile_idx: int) -> void:
	var tile: HexTile = _current_moon.tiles[tile_idx]
	var undo_redo := get_undo_redo()
	var changed := false
	## Only PASSABILITY/RISK ever need the big sphere mesh rebuilt, and even
	## then only while the matching highlight map is actually being shown -
	## see the mark_dirty() call below.
	var needs_mesh_refresh := false

	match _brush_mode:
		BrushMode.PASSABILITY:
			if not is_equal_approx(tile.passability, _brush_passability_value):
				var old_v := tile.passability
				tile.passability = _brush_passability_value
				undo_redo.add_do_property(tile, "passability", _brush_passability_value)
				undo_redo.add_undo_property(tile, "passability", old_v)
				changed = true
				needs_mesh_refresh = _current_moon.is_passability_highlight_active()
		BrushMode.RISK:
			if not is_equal_approx(tile.risk, _brush_risk_value):
				var old_v := tile.risk
				tile.risk = _brush_risk_value
				undo_redo.add_do_property(tile, "risk", _brush_risk_value)
				undo_redo.add_undo_property(tile, "risk", old_v)
				changed = true
				needs_mesh_refresh = _current_moon.is_risk_highlight_active()
		BrushMode.VISUAL:
			## Decorations are independent scene nodes (see _paint_visual) -
			## adding/removing one already shows up live with no mesh rebuild
			## needed at all. Skipping mark_dirty() here is what keeps
			## decoration painting fast on a several-thousand-tile planet -
			## calling it unconditionally used to force a full sphere mesh
			## rebuild (recolor + renormal + retangent every tile, every
			## planet-wide) on every single decoration placed, which is what
			## made painting a mountain take ~10 seconds on Medium+.
			if tile.visual_variant != _brush_visual_value:
				_paint_visual(tile_idx, tile, undo_redo)
				changed = true

	if changed:
		_stroke_has_changes = true
		if needs_mesh_refresh:
			## Live, same-frame refresh. The stroke's own mark_dirty do/undo
			## pair (see _end_paint_stroke) is registered with
			## commit_action(false), so it only ever *replays* on a future
			## undo/redo - it never actually executes right now. Without this
			## call an active risk/passability map wouldn't visibly update
			## until something else forced a rebuild, e.g. toggling the
			## highlight off and on.
			_current_moon.mark_dirty()

## Swaps the tile's decoration node for the brush's current variant (or
## removes it for NONE) - live add_child/remove_child plus matching
## do/undo registrations on the stroke's UndoRedo action, the same pattern
## _on_add_settlement_pressed uses for a single click, just applied
## immediately instead of deferred to commit_action().
func _paint_visual(tile_idx: int, tile: HexTile, undo_redo: EditorUndoRedoManager) -> void:
	var old_variant := tile.visual_variant
	tile.visual_variant = _brush_visual_value
	undo_redo.add_do_property(tile, "visual_variant", _brush_visual_value)
	undo_redo.add_undo_property(tile, "visual_variant", old_variant)

	var scene_root := EditorInterface.get_edited_scene_root()
	var old_decoration := _current_moon.get_decoration(tile_idx)
	if old_decoration:
		_current_moon.remove_child(old_decoration)
		undo_redo.add_do_method(_current_moon, "remove_child", old_decoration)
		undo_redo.add_undo_method(_current_moon, "add_child", old_decoration)
		undo_redo.add_undo_method(old_decoration, "set_owner", scene_root)
		undo_redo.add_undo_reference(old_decoration)

	if _brush_visual_value == HexTile.VisualVariant.NONE:
		return
	## Pivot needs to be in the tree (owner set) *before* populate_decoration
	## - it uses ModelUtil.snap_to_base, which measures against the pivot's
	## resolved global_transform. Only the add_child/remove_child of the
	## pivot itself needs replaying on undo/redo; its populated children
	## just ride along as part of the same subtree either way, so
	## populate_decoration is a one-time live call, not a "do" method.
	var new_pivot := _current_moon.build_decoration_pivot(tile_idx)
	_current_moon.add_child(new_pivot)
	new_pivot.owner = scene_root
	_current_moon.populate_decoration(new_pivot, tile_idx, _brush_visual_value)
	undo_redo.add_do_method(_current_moon, "add_child", new_pivot)
	undo_redo.add_do_method(new_pivot, "set_owner", scene_root)
	undo_redo.add_undo_method(_current_moon, "remove_child", new_pivot)
	undo_redo.add_do_reference(new_pivot)

## --- UI construction ---

func _build_toolbar() -> HBoxContainer:
	var box := HBoxContainer.new()
	box.name = "MoonSculptToolbar"
	box.add_child(VSeparator.new())

	_edit_toggle = Button.new()
	_edit_toggle.text = "Гексы"
	_edit_toggle.tooltip_text = "Пока включено: ЛКМ по гексу открывает панель с его passability/risk. Для орбиты камеры используйте среднюю кнопку мыши."
	_edit_toggle.toggle_mode = true
	_edit_toggle.toggled.connect(_on_edit_toggle)
	box.add_child(_edit_toggle)

	_paint_toggle = Button.new()
	_paint_toggle.text = "Кисть"
	_paint_toggle.tooltip_text = "Зажмите и ведите ЛКМ по сфере, чтобы красить гексы текущими пресетами (панель справа). Для орбиты камеры используйте среднюю кнопку мыши."
	_paint_toggle.toggle_mode = true
	_paint_toggle.toggled.connect(_on_paint_toggle)
	box.add_child(_paint_toggle)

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

	_passability_toggle = Button.new()
	_passability_toggle.text = "Проходимость"
	_passability_toggle.tooltip_text = "Показать карту проходимости (только для режима разработки - в самой игре не используется)."
	_passability_toggle.toggle_mode = true
	_passability_toggle.toggled.connect(_on_passability_toggle)
	box.add_child(_passability_toggle)

	return box

## "Гексы" and "Кисть" are mutually exclusive but each can also be turned
## fully off (unlike a ButtonGroup, which always keeps exactly one pressed) -
## with both off, clicks/drags in the viewport go back to normal editor
## navigation instead of being intercepted.
func _on_edit_toggle(pressed: bool) -> void:
	if pressed:
		_paint_toggle.button_pressed = false
	elif is_instance_valid(_current_moon):
		_current_moon.clear_hover_tile()

func _on_paint_toggle(pressed: bool) -> void:
	if pressed:
		_edit_toggle.button_pressed = false
	_brush_panel.visible = pressed
	_painting = false
	if not pressed and is_instance_valid(_current_moon):
		_current_moon.clear_hover_tile()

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

## Docked to the right of the 3D viewport (not a popup) so it stays open and
## visible the whole time "Кисть" is active, instead of dismissing itself
## the moment you click into the viewport to paint.
func _build_brush_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "MoonSculptBrushPanel"
	panel.custom_minimum_size = Vector2(180, 0)

	var vbox := VBoxContainer.new()
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "Кисть"
	vbox.add_child(title)
	vbox.add_child(HSeparator.new())

	## Passability/risk/visual are independent settings, never combined in
	## one stroke - this picks exactly one to paint; only its preset grid
	## below is shown (see _update_brush_section_visibility).
	var mode_group := ButtonGroup.new()
	var mode_labels := {
		BrushMode.PASSABILITY: "Проходимость",
		BrushMode.RISK: "Риск",
		BrushMode.VISUAL: "Визуал (декорации)",
	}
	for mode in [BrushMode.PASSABILITY, BrushMode.RISK, BrushMode.VISUAL]:
		var mode_btn := Button.new()
		mode_btn.text = mode_labels[mode]
		mode_btn.toggle_mode = true
		mode_btn.button_group = mode_group
		mode_btn.button_pressed = mode == _brush_mode
		mode_btn.pressed.connect(_on_brush_mode_selected.bind(mode))
		vbox.add_child(mode_btn)

	vbox.add_child(HSeparator.new())

	_passability_section = _build_preset_grid(
		vbox, PASSABILITY_PRESETS, "%d%%",
		func(v): return is_equal_approx(v, _brush_passability_value),
		func(v): _brush_passability_value = v,
	)
	_risk_section = _build_preset_grid(
		vbox, RISK_PRESETS, "%d%%",
		func(v): return is_equal_approx(v, _brush_risk_value),
		func(v): _brush_risk_value = v,
	)
	_visual_section = _build_visual_grid(vbox)
	_update_brush_section_visibility()

	return panel

func _on_brush_mode_selected(mode: BrushMode) -> void:
	_brush_mode = mode
	_update_brush_section_visibility()

func _update_brush_section_visibility() -> void:
	_passability_section.visible = _brush_mode == BrushMode.PASSABILITY
	_risk_section.visible = _brush_mode == BrushMode.RISK
	_visual_section.visible = _brush_mode == BrushMode.VISUAL

## A radio-style grid of numeric presets. `is_active`/`on_select` read and
## write the brush's current value for this channel.
func _build_preset_grid(
	parent: VBoxContainer, presets: Array, format: String,
	is_active: Callable, on_select: Callable
) -> Control:
	var grid := GridContainer.new()
	grid.columns = 3
	parent.add_child(grid)

	var group := ButtonGroup.new()
	for value in presets:
		var btn := Button.new()
		btn.text = format % value
		btn.toggle_mode = true
		btn.button_group = group
		btn.button_pressed = is_active.call(value)
		btn.pressed.connect(on_select.bind(value))
		grid.add_child(btn)
	return grid

func _build_visual_grid(parent: VBoxContainer) -> Control:
	var box := VBoxContainer.new()
	parent.add_child(box)

	var group := ButtonGroup.new()
	for entry in VISUAL_PRESETS:
		var variant: HexTile.VisualVariant = entry["variant"]
		var btn := Button.new()
		btn.text = entry["label"]
		btn.toggle_mode = true
		btn.button_group = group
		btn.button_pressed = variant == _brush_visual_value
		btn.pressed.connect(func(): _brush_visual_value = variant)
		box.add_child(btn)
	return box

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
