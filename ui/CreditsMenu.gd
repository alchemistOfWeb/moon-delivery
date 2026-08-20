class_name CreditsMenu
extends CanvasLayer
## Developer credit + third-party asset attribution, opened from the main
## menu. Read-only text, no settings to write through - closer to
## RulesPopup than SettingsMenu, minus the pause-on-open (only ever shown
## from the main menu, where nothing is running to pause).

@onready var title_label: Label = $Panel/VBox/TitleLabel
@onready var body_label: Label = $Panel/VBox/BodyScroll/BodyLabel
@onready var back_button: Button = $Panel/VBox/BackButton

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	visible = false
	back_button.pressed.connect(close)
	EventBus.language_changed.connect(_refresh_text)
	_refresh_text()

func open() -> void:
	visible = true

func close() -> void:
	visible = false

func _refresh_text() -> void:
	title_label.text = Settings.t("credits_title")
	body_label.text = Settings.t("credits_body")
	back_button.text = Settings.t("btn_back")
