class_name HUD
extends CanvasLayer
## Top-left money + rating readout, plus a short-lived toast for feedback
## like "route unreachable" or "rover lost".

@onready var money_label: Label = $Panel/HBox/MoneyLabel
@onready var rating_label: Label = $Panel/HBox/RatingLabel
@onready var toast_label: Label = $ToastLabel

var _toast_timer: float = 0.0

func _ready() -> void:
	EventBus.money_changed.connect(_on_money_changed)
	EventBus.rating_changed.connect(_on_rating_changed)
	EventBus.route_unreachable.connect(_on_route_unreachable)
	EventBus.rover_lost.connect(_on_rover_lost)
	EventBus.language_changed.connect(_refresh_static_text)
	toast_label.visible = false
	_refresh_static_text()

func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			toast_label.visible = false

func _refresh_static_text() -> void:
	_on_money_changed(GameState.money, 0.0)
	_on_rating_changed(GameState.rating, 0)

func _on_money_changed(amount: float, _delta: float) -> void:
	money_label.text = Settings.t("hud_money", [str(int(round(amount)))])

func _on_rating_changed(amount: int, _delta: int) -> void:
	rating_label.text = Settings.t("hud_rating", [str(amount)])
	rating_label.modulate = Color(1, 0.45, 0.4) if amount < 0 else Color(1, 1, 1)

func _on_route_unreachable(_rover: Rover) -> void:
	_show_toast(Settings.t("toast_route_unreachable"))

func _on_rover_lost(_rover: Rover, reason: String) -> void:
	_show_toast(Settings.t("toast_energy_depleted") if reason == "energy" else Settings.t("toast_rover_lost"))

func _show_toast(text: String) -> void:
	toast_label.text = text
	toast_label.visible = true
	_toast_timer = 3.5
