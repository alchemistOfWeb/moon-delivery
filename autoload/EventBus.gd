extends Node
## Global signal bus. All cross-system communication goes through here instead
## of direct node references, so systems stay decoupled.

signal order_spawned(order: Order)
signal order_expired(order: Order, penalty: int)
signal order_delivered(order: Order, rover: Rover, reward: float, on_time: bool)

signal rover_purchased(rover: Rover)
signal rover_state_changed(rover: Rover)
signal rover_selected(rover: Rover)
signal rover_deselected
signal rover_lost(rover: Rover, reason: String)
## Fired the moment a rover commits to heading somewhere - fresh dispatch,
## mid-route reroute, or a shift-click queued leg. Purely a feedback hook
## (see autoload/SfxPlayer.gd); gameplay state lives on rover_state_changed.
signal rover_dispatched(rover: Rover)

signal money_changed(amount: float, delta: float)
signal rating_changed(amount: int, delta: int)
signal game_over
signal game_won

signal route_unreachable(rover: Rover)
signal investment_received(amount: float)

## UI intents, routed through the bus so RoverBar/RoverCard stay decoupled from Main.
signal inventory_requested(rover: Rover)
signal buy_rover_requested
signal rover_type_selected_for_purchase(rover_data: RoverData)

signal language_changed
