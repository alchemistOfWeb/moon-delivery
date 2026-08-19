class_name RoverShopPopup
extends CanvasLayer
## Opened by the "+" fleet slot. The 3 cards are real scene nodes
## (ui/ShopCard.tscn) placed directly in this scene - this script only
## binds data to them, it doesn't build any UI.

@onready var title_label: Label = $Panel/VBox/TitleRow/TitleLabel
@onready var close_button: Button = $Panel/VBox/TitleRow/CloseButton
@onready var cards: Array[ShopCard] = [
	$Panel/VBox/RowsContainer/ShopCardScout,
	$Panel/VBox/RowsContainer/ShopCardHauler,
	$Panel/VBox/RowsContainer/ShopCardHeavy,
]

var _built := false

func _ready() -> void:
	visible = false
	close_button.pressed.connect(close)
	EventBus.buy_rover_requested.connect(open)
	EventBus.money_changed.connect(func(_a, _d): _refresh())
	EventBus.rover_purchased.connect(func(_r): _refresh())
	EventBus.language_changed.connect(_refresh)

## Card setup needs GameState.rover_types, which Main only populates in its
## own _ready() - this popup is a sibling, so building on open() (always
## after the world exists) avoids relying on node-ready ordering.
func open() -> void:
	if not _built:
		for i in cards.size():
			cards[i].setup(GameState.rover_types[i])
		_built = true
	_refresh()
	visible = true

func close() -> void:
	visible = false

func _refresh() -> void:
	title_label.text = Settings.t("shop_title")
	if not _built:
		return
	for card in cards:
		card.refresh()
