class_name RoverData
extends Resource
## Stats for one purchasable rover type.

@export var id: StringName = &""
@export var display_name: String = ""
@export var base_speed: float = 4.0 ## m/s on neutral terrain, unloaded
@export var battery_drain_rate: float = 2.0 ## %/s while moving on neutral terrain
@export var cargo_capacity: float = 90.0 ## kg
@export var purchase_cost: float = 500.0
@export var model_scale: float = 1.0
@export var tint: Color = Color.WHITE ## applied to the shared rover model for visual variety
