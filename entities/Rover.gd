class_name Rover
extends Node3D
## A single rover: follows a NavGraph tile path glued to the planet surface,
## drains/charges energy, and carries cargo that slows it down once
## overloaded. Invisible while at base or inside a settlement (points 7/10).
##
## Movement renders as a rounded-corner path, not a polyline through exact
## tile centers: each hop between tiles is split into a straight middle
## portion and (for interior tiles) a short spherical quadratic-bezier
## corner that starts curving toward the *next* hex before reaching the
## current one, so multi-tile routes read as one smooth arc instead of
## snapping to a new heading at every tile boundary. `path`/`path_index`
## (tile indices) stay the source of truth for game logic - risk rolls,
## passability lookups, arrival detection - render segments are a purely
## visual layer built from them at dispatch time.

enum State { AT_BASE, MOVING, STOPPED, IN_SETTLEMENT, LOST }

const CORNER_FRACTION := 0.3 ## fraction of each hop's length spent rounding into/out of a turn

var data: RoverData
var energy_percent: float = 100.0
var cargo: Dictionary = {} # ItemDef -> int
var state: State = State.AT_BASE
var direction: Vector3 = Vector3.UP ## current position on the sphere, as a unit direction

var path: PackedInt32Array = PackedInt32Array() ## tile indices - logic source of truth
var path_index: int = 0 ## index into `path` of the tile most recently entered

var _render_segments: Array = [] ## visual layer only, see class doc
var _render_seg_index: int = 0
var _render_t: float = 0.0

## Shift-click queue: extra legs appended after whatever the rover is already
## committed to, consumed one at a time in _arrive() - can be stacked
## arbitrarily deep.
var queued_directions: Array[Vector3] = []

## Plain-click reroute while already moving: can't teleport mid-flight, so the
## new target is held here until the hop already in progress finishes (see
## _on_tile_entered), then a fresh path is built starting from that tile.
var _redirect_target: Vector3 = Vector3.ZERO
var _redirect_pending: bool = false

@onready var model_pivot: Node3D = $ModelPivot
@onready var night_light: OmniLight3D = $NightLight

func setup(rover_data: RoverData) -> void:
	data = rover_data
	energy_percent = 100.0
	direction = GameState.base_direction
	state = State.AT_BASE
	_build_model()
	_update_transform()
	_update_visibility()

func _process(delta: float) -> void:
	match state:
		State.AT_BASE:
			energy_percent = minf(energy_percent + 1.0 * delta, 100.0)
		State.IN_SETTLEMENT:
			energy_percent = minf(energy_percent + 0.5 * delta, 100.0)
		State.MOVING:
			_advance(delta)
		State.STOPPED, State.LOST:
			pass
	_update_night_light()

func dispatch_to(target_dir: Vector3) -> bool:
	if state == State.MOVING or state == State.LOST:
		return false
	queued_directions.clear()
	if not _begin_path_to(target_dir):
		EventBus.route_unreachable.emit(self)
		return false
	EventBus.rover_dispatched.emit(self)
	return true

## Reroute a rover that's already en route: the hop already committed to
## finishes normally (the rover physically can't jump mid-flight), and the
## turn onto the new path happens the moment that hop's tile is entered - see
## _on_tile_entered. Clears any shift-click queue, since a plain reroute
## replaces whatever was planned next.
func redirect_to(target_dir: Vector3) -> bool:
	if state != State.MOVING:
		return false
	queued_directions.clear()
	_redirect_target = target_dir
	_redirect_pending = true
	EventBus.rover_dispatched.emit(self)
	return true

## Shift-click: append another destination after whatever's already planned
## (current path, or the end of an already-queued chain) - repeatable any
## number of times. Reachability is only checked once each leg actually
## starts, in _arrive().
func queue_to(target_dir: Vector3) -> void:
	queued_directions.append(target_dir)
	EventBus.rover_dispatched.emit(self)

## Where a new shift-click leg would start from: the end of whatever's
## already queued, or the end of the current path if nothing's queued yet -
## used for the Shift-hover preview (see Main._update_hover).
func queue_anchor_direction() -> Vector3:
	if not queued_directions.is_empty():
		return queued_directions[queued_directions.size() - 1]
	if not path.is_empty():
		return GameState.moon.tiles[path[path.size() - 1]].direction
	return direction

func _begin_path_to(target_dir: Vector3) -> bool:
	var tile_path := GameState.nav_graph.find_tile_path(direction, target_dir)
	if tile_path.is_empty():
		return false
	path = tile_path
	path_index = 0
	_render_segments = _build_render_segments(tile_path)
	_render_seg_index = 0
	_render_t = 0.0
	state = State.MOVING
	_update_visibility()
	EventBus.rover_state_changed.emit(self)
	return true

func is_at_base() -> bool:
	return state == State.AT_BASE

func cargo_weight() -> float:
	var w := 0.0
	for item: ItemDef in cargo.keys():
		w += item.weight_kg * cargo[item]
	return w

## No capacity clamp - overloading is allowed, it just costs speed (point 6).
func set_cargo_qty(item: ItemDef, qty: int) -> void:
	qty = maxi(qty, 0)
	if qty <= 0:
		cargo.erase(item)
	else:
		cargo[item] = qty

func is_overloaded() -> bool:
	return cargo_weight() > float(data.cargo_capacity)

func effective_speed() -> float:
	return compute_speed(float(data.speed), float(data.cargo_capacity), cargo_weight())

## Formula from the spec: full base speed up to capacity, then linearly down
## to 0 as the overload reaches 100% of capacity. Static so the inventory
## popup can preview it against a not-yet-applied cargo change.
static func compute_speed(base_speed: float, capacity: float, weight: float) -> float:
	var cap: float = maxf(capacity, 0.0001)
	if weight <= cap:
		return base_speed
	var overload_frac := (weight - cap) / cap
	return maxf(base_speed * (1.0 - overload_frac), 0.0)

func status_text() -> String:
	match state:
		State.AT_BASE:
			return Settings.t("status_at_base")
		State.MOVING:
			return Settings.t("status_moving")
		State.STOPPED:
			return Settings.t("status_stopped")
		State.IN_SETTLEMENT:
			return Settings.t("status_in_settlement")
	return ""

func _advance(delta: float) -> void:
	if _render_segments.is_empty() or _render_seg_index >= _render_segments.size():
		_arrive()
		return

	energy_percent = maxf(energy_percent - data.discharge_rate * delta, 0.0)
	if energy_percent <= 0.0:
		_get_lost("energy")
		return

	var moon: Moon = GameState.moon
	var current_tile_idx: int = path[path_index]
	var tile_speed_fraction: float = moon.tiles[current_tile_idx].passability / 100.0
	var speed: float = effective_speed() * tile_speed_fraction

	var seg: Dictionary = _render_segments[_render_seg_index]
	var seg_length: float = maxf(seg["length"], 0.0001)
	_render_t += (speed * delta) / seg_length
	if _render_t >= 1.0:
		direction = _segment_position(seg, 1.0)
		_complete_render_segment(seg)
	else:
		direction = _segment_position(seg, _render_t)

	if state == State.MOVING:
		_update_transform()

func _complete_render_segment(seg: Dictionary) -> void:
	var tile_idx: int = seg["tile_idx"]
	if tile_idx >= 0:
		var replaced := _on_tile_entered(tile_idx)
		if state != State.MOVING or replaced:
			return # lost mid-transit, or _on_tile_entered already started a fresh path
	_render_seg_index += 1
	_render_t = 0.0
	if _render_seg_index >= _render_segments.size():
		_arrive()

## Called once per tile actually entered - this is where the risk roll
## happens (point 2: "при заезде на ячейку", not per second), and where a
## pending redirect_to() actually takes hold once it's safe to turn. Returns
## true if the current `_render_segments`/`_render_seg_index` were just
## replaced with a fresh path, so the caller must not keep advancing the old
## (now-stale) segment list.
func _on_tile_entered(tile_idx: int) -> bool:
	path_index += 1
	var risk: float = GameState.moon.tiles[tile_idx].risk
	if risk > 0.0 and randf() * 100.0 < risk:
		_get_lost("risk")
		return false
	if _redirect_pending:
		_redirect_pending = false
		if _begin_path_to(_redirect_target):
			return true
		EventBus.route_unreachable.emit(self)
		_arrive()
		return true
	return false

## Permanent loss (energy depleted or a risk roll went bad): the rover and
## whatever cargo it carried are simply gone (point 5). Listeners (Main,
## RoverBar, HUD) clean up the roster/UI/notification off the signal.
func _get_lost(reason: String) -> void:
	path = PackedInt32Array()
	_render_segments = []
	state = State.LOST
	EventBus.rover_state_changed.emit(self)
	EventBus.rover_lost.emit(self, reason)
	queue_free()

func _arrive() -> void:
	path = PackedInt32Array()
	path_index = 0
	_render_segments = []
	_render_seg_index = 0
	_render_t = 0.0
	if not queued_directions.is_empty():
		var next_dir: Vector3 = queued_directions.pop_front()
		if _begin_path_to(next_dir):
			return
		EventBus.route_unreachable.emit(self)
	var moon: Moon = GameState.moon
	var tile_idx := moon.find_nearest_tile_index(direction)
	if tile_idx == GameState.base_tile_index:
		state = State.AT_BASE
		direction = GameState.base_direction
	else:
		var settlement := GameState.find_settlement_at_tile(tile_idx)
		if settlement:
			state = State.IN_SETTLEMENT
			settlement.try_fulfill(self)
		else:
			state = State.STOPPED
	_update_transform()
	_update_visibility()
	EventBus.rover_state_changed.emit(self)

func _update_visibility() -> void:
	var on_surface := state == State.MOVING or state == State.STOPPED
	model_pivot.visible = on_surface
	_update_night_light()

## Headlamp: only lit while the model itself is out on the surface, and only
## on the dark side of the planet (point 4 under "Поселения/база/роверы").
func _update_night_light() -> void:
	var on_surface := state == State.MOVING or state == State.STOPPED
	night_light.visible = on_surface and global_transform.basis.y.dot(GameState.sun_direction) < 0.05

func _update_transform() -> void:
	var pos := GameState.moon.get_surface_point(direction)
	var normal := direction.normalized()
	var forward := _compute_forward(normal)
	## Local, not global: Rover lives under Moon/RoversContainer, and Moon now
	## spins (see Main.gd) - a local transform rides along with it for free.
	transform = Transform3D(Basis.looking_at(forward, normal), pos)

## Faces along the current render segment's tangent (a little ahead of the
## current parameter t) so orientation turns continuously through corners
## instead of snapping to a new heading at each tile boundary.
func _compute_forward(normal: Vector3) -> Vector3:
	if not _render_segments.is_empty() and _render_seg_index < _render_segments.size():
		var seg: Dictionary = _render_segments[_render_seg_index]
		var t_ahead: float = minf(_render_t + 0.05, 1.0)
		var ahead: Vector3 = _segment_position(seg, t_ahead)
		var forward: Vector3 = ahead - normal * normal.dot(ahead)
		if forward.length() >= 0.001:
			return forward.normalized()
	var fallback := normal.cross(Vector3.RIGHT)
	if fallback.length() < 0.001:
		fallback = normal.cross(Vector3.FORWARD)
	return fallback.normalized()

func _build_model() -> void:
	var model := data.model_scene.instantiate()
	model.scale = Vector3.ONE * data.model_scale
	ModelUtil.apply_tint(model, data.tint)
	model_pivot.add_child(model)
	ModelUtil.snap_to_base(model, model_pivot)

## --- Rounded-corner render path (see class doc) ---

static func _segment_position(seg: Dictionary, t: float) -> Vector3:
	if seg["kind"] == "straight":
		return (seg["a"] as Vector3).slerp(seg["b"], t).normalized()
	return _bezier_point(seg["a"], seg["c"], seg["b"], t)

## Spherical quadratic Bezier via De Casteljau (nested slerp): passes near
## (not exactly through) the control point `c`, smoothly connecting `a` to
## `b` - this is what "rounds the corner" at an interior tile.
static func _bezier_point(a: Vector3, c: Vector3, b: Vector3, t: float) -> Vector3:
	var p0 := a.slerp(c, t)
	var p1 := c.slerp(b, t)
	return p0.slerp(p1, t).normalized()

static func _build_render_segments(tile_path: PackedInt32Array) -> Array:
	var moon: Moon = GameState.moon
	var segments: Array = []
	var n := tile_path.size()
	if n < 2:
		return segments

	var dirs: Array[Vector3] = []
	for idx in tile_path:
		dirs.append(moon.tiles[idx].direction.normalized())

	for i in range(n - 1):
		var a: Vector3 = dirs[i]
		var b: Vector3 = dirs[i + 1]
		var start: Vector3 = a if i == 0 else a.slerp(b, CORNER_FRACTION)
		var last_hop: bool = i == n - 2
		var end: Vector3 = b if last_hop else a.slerp(b, 1.0 - CORNER_FRACTION)
		var straight_tile_idx: int = tile_path[i + 1] if last_hop else -1
		segments.append(_straight_segment(start, end, moon.base_radius, straight_tile_idx))

		if not last_hop:
			var corner_c: Vector3 = dirs[i + 1]
			var next_b: Vector3 = dirs[i + 2]
			var exit_point: Vector3 = corner_c.slerp(next_b, CORNER_FRACTION)
			segments.append(_corner_segment(end, corner_c, exit_point, moon.base_radius, tile_path[i + 1]))

	return segments

static func _straight_segment(a: Vector3, b: Vector3, radius: float, tile_idx: int) -> Dictionary:
	return {
		"kind": "straight",
		"a": a, "b": b,
		"length": radius * a.angle_to(b),
		"tile_idx": tile_idx,
	}

static func _corner_segment(a: Vector3, c: Vector3, b: Vector3, radius: float, tile_idx: int) -> Dictionary:
	var samples := 4
	var length := 0.0
	var prev := a
	for s in range(1, samples + 1):
		var t := float(s) / float(samples)
		var pt := _bezier_point(a, c, b, t)
		length += radius * prev.angle_to(pt)
		prev = pt
	return {
		"kind": "corner",
		"a": a, "c": c, "b": b,
		"length": length,
		"tile_idx": tile_idx,
	}
