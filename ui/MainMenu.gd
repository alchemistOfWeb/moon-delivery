extends Control

@onready var title_label: Label = $VBox/TitleLabel
@onready var start_button: Button = $VBox/StartButton
@onready var settings_button: Button = $VBox/SettingsButton
@onready var credits_button: Button = $VBox/CreditsButton
@onready var quit_button: Button = $VBox/QuitButton
@onready var settings_menu: SettingsMenu = $SettingsMenu
@onready var credits_menu: CreditsMenu = $CreditsMenu

func _ready() -> void:
	start_button.pressed.connect(_on_start)
	settings_button.pressed.connect(settings_menu.open)
	credits_button.pressed.connect(credits_menu.open)
	quit_button.pressed.connect(func(): get_tree().quit())
	EventBus.language_changed.connect(_refresh_text)
	_refresh_text()
	MusicPlayer.play_title()

func _on_start() -> void:
	get_tree().change_scene_to_file("res://ui/PlanetSelect.tscn")

func _refresh_text() -> void:
	title_label.text = Settings.t("menu_title")
	start_button.text = Settings.t("menu_start")
	settings_button.text = Settings.t("menu_settings")
	credits_button.text = Settings.t("menu_credits")
	quit_button.text = Settings.t("menu_quit")
