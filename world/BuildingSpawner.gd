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
const MIN_SEPARATION := 0.55 ## radians, enforced between buildings and vs. base (tiles average ~0.5 rad apart at the default subdivision)
const SPAWN_INTERVAL_MIN := 20.0
const SPAWN_INTERVAL_MAX := 45.0

var buildings: Array[OutpostBuilding] = []

var _container: Node3D
var _active: bool = false
var _cooldown: float = 8.0
var _occupied_tiles: Dictionary = {} # tile index -> true

func initialize(spawn_container: Node3D) -> void:
	_container = spawn_container
	var pocket_idx: int = GameState.moon.impossible_pocket_tile
	_spawn_building(pocket_idx)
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
	for _attempt in 30:
		var idx := moon.random_passable_tile_index()
		if idx < 0 or _occupied_tiles.has(idx):
			continue
		var dir: Vector3 = moon.tiles[idx].direction
		if dir.angle_to(GameState.base_direction) < MIN_SEPARATION:
			continue
		var too_close := false
		for b in buildings:
			if dir.angle_to(b.direction) < MIN_SEPARATION:
				too_close = true
				break
		if too_close:
			continue
		_spawn_building(idx)
		return

func _spawn_building(tile_idx: int) -> void:
	var dir: Vector3 = GameState.moon.tiles[tile_idx].direction
	var building: OutpostBuilding = BUILDING_SCENE.instantiate()
	_container.add_child(building)
	building.setup(dir, MODEL_POOL[randi() % MODEL_POOL.size()])
	buildings.append(building)
	_occupied_tiles[tile_idx] = true
	EventBus.building_spawned.emit(building)
