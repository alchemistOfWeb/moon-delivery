class_name BuildingSpawner
extends Node
## Places OutpostBuildings at random valid spots on the moon over time, plus
## one fixed building in the guaranteed-unreachable pocket at startup.

const BUILDING_SCENE := preload("res://entities/OutpostBuilding.tscn")
const MODEL_POOL := [
	"res://assets/kenney_space_kit/Models/GLTF format/hangar_smallA.glb",
	"res://assets/kenney_space_kit/Models/GLTF format/hangar_smallB.glb",
	"res://assets/kenney_space_kit/Models/GLTF format/hangar_roundA.glb",
	"res://assets/kenney_space_kit/Models/GLTF format/structure.glb",
	"res://assets/kenney_space_kit/Models/GLTF format/structure_detailed.glb",
	"res://assets/kenney_space_kit/Models/GLTF format/machine_generator.glb",
]

const MAX_BUILDINGS := 8
const MIN_SEPARATION := 0.3 ## radians, enforced between buildings and vs. base
const SPAWN_INTERVAL_MIN := 20.0
const SPAWN_INTERVAL_MAX := 45.0

var buildings: Array[OutpostBuilding] = []

var _container: Node3D
var _active: bool = false
var _cooldown: float = 8.0

func initialize(spawn_container: Node3D) -> void:
	_container = spawn_container
	_spawn_building(GameState.moon.impossible_pocket_direction)
	_active = true

func _process(delta: float) -> void:
	if not _active or buildings.size() >= MAX_BUILDINGS:
		return
	_cooldown -= delta
	if _cooldown <= 0.0:
		_cooldown = randf_range(SPAWN_INTERVAL_MIN, SPAWN_INTERVAL_MAX)
		_try_spawn_random_building()

func _try_spawn_random_building() -> void:
	var moon := GameState.moon
	for _attempt in 20:
		var dir := moon.random_direction()
		if moon.is_blocked(dir):
			continue
		if dir.angle_to(GameState.base_direction) < MIN_SEPARATION:
			continue
		var too_close := false
		for b in buildings:
			if dir.angle_to(b.direction) < MIN_SEPARATION:
				too_close = true
				break
		if too_close:
			continue
		_spawn_building(dir)
		return

func _spawn_building(dir: Vector3) -> void:
	var building: OutpostBuilding = BUILDING_SCENE.instantiate()
	_container.add_child(building)
	building.setup(dir, MODEL_POOL[randi() % MODEL_POOL.size()])
	buildings.append(building)
	EventBus.building_spawned.emit(building)
