class_name RulesPopup
extends CanvasLayer
## One-time rules/controls popup shown the moment a run starts - pauses the
## game until dismissed, so a new player reads it before touching anything.

@onready var title_label: Label = $Panel/VBox/TitleLabel
@onready var body_label: Label = $Panel/VBox/BodyScroll/BodyLabel
@onready var start_button: Button = $Panel/VBox/StartButton

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	start_button.pressed.connect(close)
	EventBus.language_changed.connect(_refresh_text)
	_refresh_text()

func open() -> void:
	visible = true
	get_tree().paused = true

func close() -> void:
	visible = false
	get_tree().paused = false

func _refresh_text() -> void:
	title_label.text = Settings.t("rules_title")
	body_label.text = Settings.t("rules_body")
	start_button.text = Settings.t("rules_start")
