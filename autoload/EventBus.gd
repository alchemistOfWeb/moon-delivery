extends Node
## Global signal bus. All cross-system communication goes through here
## instead of direct node references, so systems stay decoupled.

signal order_spawned(order: Order)
signal order_overdue_tick(order: Order, penalty: float)
signal order_expired(order: Order)
signal order_delivered(order: Order, rover: Rover)

signal building_spawned(building: OutpostBuilding)

signal rover_purchased(rover: Rover)
signal rover_state_changed(rover: Rover)
signal rover_selected(rover: Rover)
signal rover_deselected

signal money_changed(amount: float, delta: float)
signal game_over(reason: String)
signal game_won

signal map_point_clicked(building: OutpostBuilding)
signal route_unreachable(rover: Rover, building: OutpostBuilding)

## UI intents, routed through the bus so RoverBar/RoverCard stay decoupled from Main.
signal load_cargo_requested(rover: Rover)
signal return_to_base_requested(rover: Rover)
signal buy_rover_requested
signal rover_type_selected_for_purchase(rover_data: RoverData)
