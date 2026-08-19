class_name RoverBar
extends CanvasLayer
## Bottom fleet bar: one RoverCard per owned rover, plus a "+" slot to buy more.

const ROVER_CARD_SCENE := preload("res://ui/RoverCard.tscn")

@onready var cards_container: HBoxContainer = $Panel/HBox/CardsContainer
@onready var add_button: Button = $Panel/HBox/AddButton

func _ready() -> void:
	add_button.pressed.connect(func(): EventBus.buy_rover_requested.emit())
	EventBus.rover_purchased.connect(_add_rover_card)
	EventBus.rover_lost.connect(func(r, _reason): _remove_rover_card(r))
	EventBus.money_changed.connect(func(_a, _d): _refresh_add_button())
	EventBus.language_changed.connect(_refresh_add_button)
	_refresh_add_button()

func _add_rover_card(rover: Rover) -> void:
	var card: RoverCard = ROVER_CARD_SCENE.instantiate()
	cards_container.add_child(card)
	card.setup(rover)
	_refresh_add_button()

func _remove_rover_card(rover: Rover) -> void:
	for card in cards_container.get_children():
		if card.rover == rover:
			card.queue_free()
			break
	_refresh_add_button()

func _refresh_add_button() -> void:
	var full := GameState.rovers.size() >= GameState.MAX_ROVER_SLOTS
	add_button.disabled = full
	add_button.text = Settings.t("slots_full") if full else "+"
