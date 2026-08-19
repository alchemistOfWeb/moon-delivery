extends Control

@onready var title_label: Label = $VBox/TitleLabel
@onready var start_button: Button = $VBox/StartButton
@onready var settings_button: Button = $VBox/SettingsButton
@onready var quit_button: Button = $VBox/QuitButton
@onready var settings_menu: SettingsMenu = $SettingsMenu

func _ready() -> void:
	start_button.pressed.connect(_on_start)
	settings_button.pressed.connect(settings_menu.open)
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
	quit_button.text = Settings.t("menu_quit")
