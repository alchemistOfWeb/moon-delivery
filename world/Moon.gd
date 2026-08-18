@tool
class_name Moon
extends Node3D
## The moon: a plain Godot SphereMesh primitive, sized and textured entirely
## in Moon.tscn/the Inspector - no script builds or deforms the mesh.
## terrain_features is a separate, invisible gameplay-only layer (obstacles
## and speed/risk zones) that get_surface_point/is_blocked/get_zone_factors
## expose for entity placement, NavGraph, and Rover movement.

@export var terrain_features: Array[TerrainFeature] = []

## Direction of the always-unreachable pocket (gameplay-only, invisible).
## BuildingSpawner places the guaranteed-impossible order here.
@export var impossible_pocket_direction: Vector3 = Vector3.ZERO

@onready var mesh_instance: MeshInstance3D = $MeshVisual

## The sphere's size comes from whatever SphereMesh you set on MeshVisual in
## the Inspector - this only reads it, never sets it.
var base_radius: float:
	get:
		var mv := mesh_instance if mesh_instance else (get_node_or_null("MeshVisual") as MeshInstance3D)
		if mv and mv.mesh is SphereMesh:
			return (mv.mesh as SphereMesh).radius
		return 28.0

func _ready() -> void:
	if terrain_features.is_empty():
		terrain_features = _build_default_terrain()

func get_surface_point(dir: Vector3) -> Vector3:
	return dir.normalized() * base_radius

func is_blocked(dir: Vector3) -> bool:
	var d := dir.normalized()
	for feature in terrain_features:
		if feature.impassable and feature.contains(d):
			return true
	return false

## x = speed multiplier, y = risk multiplier, blended across overlapping zones.
func get_zone_factors(dir: Vector3) -> Vector2:
	var d := dir.normalized()
	var speed := 1.0
	var risk := 1.0
	for feature in terrain_features:
		if feature.impassable:
			continue
		var w := feature.weight_at(d)
		if w <= 0.0:
			continue
		speed = lerp(speed, feature.speed_multiplier, w)
		risk = lerp(risk, feature.risk_multiplier, w)
	return Vector2(speed, risk)

func random_direction() -> Vector3:
	var v := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
	while v.length() < 0.001:
		v = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
	return v.normalized()

## Analytic ray/sphere hit test against this moon - used for mouse picking
## instead of a physics collider, so nothing needs to keep a separate
## CollisionShape3D in sync with the SphereMesh's radius.
static func raycast_sphere(camera: Camera3D, screen_pos: Vector2, center: Vector3, radius: float) -> Vector3:
	var from := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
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
	return (from + dir * t - center).normalized()

func _make_feature(kind: TerrainFeature.Kind, direction: Vector3, angular_radius: float, impassable: bool, speed_multiplier: float, risk_multiplier: float) -> TerrainFeature:
	var f := TerrainFeature.new()
	f.kind = kind
	f.direction = direction
	f.angular_radius = angular_radius
	f.impassable = impassable
	f.speed_multiplier = speed_multiplier
	f.risk_multiplier = risk_multiplier
	return f

func _ring_directions(center: Vector3, angular_dist: float, count: int) -> Array[Vector3]:
	var c := center.normalized()
	var arbitrary := Vector3.UP if absf(c.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
	var u := c.cross(arbitrary).normalized()
	var v := c.cross(u).normalized()
	var result: Array[Vector3] = []
	for i in count:
		var theta := TAU * float(i) / float(count)
		var d := (c * cos(angular_dist) + (u * cos(theta) + v * sin(theta)) * sin(angular_dist)).normalized()
		result.append(d)
	return result

func _build_default_terrain() -> Array[TerrainFeature]:
	var list: Array[TerrainFeature] = []

	# Fast/safe open plateaus
	list.append(_make_feature(TerrainFeature.Kind.PLATEAU, Vector3(0.6, 0.2, -0.5), 0.3, false, 1.3, 0.6))
	list.append(_make_feature(TerrainFeature.Kind.PLATEAU, Vector3(-0.7, -0.1, -0.3), 0.28, false, 1.25, 0.65))
	list.append(_make_feature(TerrainFeature.Kind.PLATEAU, Vector3(-0.2, 0.6, 0.6), 0.25, false, 1.2, 0.7))
	list.append(_make_feature(TerrainFeature.Kind.PLATEAU, Vector3(0.1, -0.75, -0.4), 0.3, false, 1.3, 0.6))

	# Slow/risky but passable rugged mountain slopes
	list.append(_make_feature(TerrainFeature.Kind.MOUNTAIN, Vector3(0.75, -0.4, 0.3), 0.32, false, 0.65, 1.6))
	list.append(_make_feature(TerrainFeature.Kind.MOUNTAIN, Vector3(-0.5, 0.5, -0.6), 0.3, false, 0.7, 1.5))
	list.append(_make_feature(TerrainFeature.Kind.MOUNTAIN, Vector3(0.2, 0.3, -0.85), 0.28, false, 0.7, 1.55))

	# Hard obstacles: impassable peaks and craters
	list.append(_make_feature(TerrainFeature.Kind.MOUNTAIN, Vector3(-0.85, -0.45, 0.1), 0.22, true, 1.0, 1.0))
	list.append(_make_feature(TerrainFeature.Kind.MOUNTAIN, Vector3(0.15, 0.85, -0.35), 0.2, true, 1.0, 1.0))
	list.append(_make_feature(TerrainFeature.Kind.CRATER, Vector3(0.55, 0.55, 0.4), 0.24, true, 1.0, 1.0))
	list.append(_make_feature(TerrainFeature.Kind.CRATER, Vector3(-0.3, -0.7, 0.55), 0.2, true, 1.0, 1.0))

	# Guaranteed-impossible pocket: fully ringed by overlapping impassable mountains,
	# so the delivery point placed at its center can never be reached.
	var pocket_center := Vector3(0.35, -0.25, 0.9).normalized()
	impossible_pocket_direction = pocket_center
	var ring_count := 10
	var ring_angular_dist := 0.38
	var separation := 2.0 * asin(sin(ring_angular_dist) * sin(PI / ring_count))
	var ring_radius := separation * 0.75
	for d in _ring_directions(pocket_center, ring_angular_dist, ring_count):
		list.append(_make_feature(TerrainFeature.Kind.MOUNTAIN, d, ring_radius, true, 1.0, 1.0))

	return list
