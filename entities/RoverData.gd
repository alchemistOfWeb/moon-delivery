class_name RoverData
extends Resource
## Stats for one purchasable rover type.

@export var id: StringName = &""
@export var name_key: StringName = &"" ## Settings.STRINGS lookup key
@export var model_scene: PackedScene
@export var speed: int = 4 ## units/s on full-passability terrain, not overloaded
@export var cargo_capacity: int = 90 ## kg
@export var discharge_rate: float = 2.0 ## %/s while moving, regardless of terrain
@export var purchase_cost: float = 500.0
@export var model_scale: float = 1.0
@export var tint: Color = Color.WHITE ## applied to the shared rover model for visual variety
