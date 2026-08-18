class_name HUD
extends CanvasLayer
## Top bar: money and time remaining until the 2-hour survival win, plus a
## short-lived toast for feedback like "route unreachable".

@onready var money_label: Label = $Panel/HBox/MoneyLabel
@onready var timer_label: Label = $Panel/HBox/TimerLabel
@onready var toast_label: Label = $ToastLabel

var _toast_timer: float = 0.0

func _ready() -> void:
	EventBus.money_changed.connect(_on_money_changed)
	EventBus.route_unreachable.connect(_on_route_unreachable)
	toast_label.visible = false
	_on_money_changed(GameState.money, 0.0)

func _process(delta: float) -> void:
	var remaining := maxf(GameState.WIN_TIME_SECONDS - GameState.elapsed_seconds, 0.0)
	timer_label.text = "До победы: %s" % _format_time(remaining)

	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			toast_label.visible = false

func _on_money_changed(amount: float, _delta: float) -> void:
	money_label.text = "Деньги: %d" % int(round(amount))
	money_label.modulate = Color(1, 0.45, 0.4) if amount < 0.0 else Color(1, 1, 1)

func _on_route_unreachable(_rover: Rover, _building: OutpostBuilding) -> void:
	toast_label.text = "Маршрут недоступен: место отрезано непроходимой местностью"
	toast_label.visible = true
	_toast_timer = 3.0

func _format_time(seconds: float) -> String:
	var total := int(seconds)
	var h := total / 3600
	var m := (total % 3600) / 60
	var s := total % 60
	return "%02d:%02d:%02d" % [h, m, s]
