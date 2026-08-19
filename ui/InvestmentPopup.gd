class_name InvestmentPopup
extends CanvasLayer
## Random investor windfall notification (see GameState._roll_investment).
## Purely informational - doesn't pause the game, just needs dismissing.

@onready var message_label: Label = $Panel/VBox/MessageLabel
@onready var ok_button: Button = $Panel/VBox/OkButton

func _ready() -> void:
	visible = false
	ok_button.pressed.connect(close)
	EventBus.investment_received.connect(_on_investment_received)
	EventBus.language_changed.connect(_refresh_static_text)
	_refresh_static_text()

func _on_investment_received(amount: float) -> void:
	message_label.text = Settings.t("investment_message", [str(int(amount))])
	visible = true

func close() -> void:
	visible = false

func _refresh_static_text() -> void:
	ok_button.text = Settings.t("btn_ok")
