class_name PauseMenu
extends CanvasLayer
## Escape menu: continue/restart/settings/quit. Stays interactive while the
## tree is paused since it's the thing driving the pause.

@onready var title_label: Label = $Panel/VBox/TitleLabel
@onready var continue_button: Button = $Panel/VBox/ContinueButton
@onready var restart_button: Button = $Panel/VBox/RestartButton
@onready var main_menu_button: Button = $Panel/VBox/MainMenuButton
@onready var settings_button: Button = $Panel/VBox/SettingsButton
@onready var quit_button: Button = $Panel/VBox/QuitButton
@onready var settings_menu: SettingsMenu = $SettingsMenu

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	continue_button.pressed.connect(close)
	restart_button.pressed.connect(_on_restart)
	main_menu_button.pressed.connect(_on_main_menu)
	settings_button.pressed.connect(settings_menu.open)
	quit_button.pressed.connect(func(): get_tree().quit())
	EventBus.language_changed.connect(_refresh_text)
	_refresh_text()

func toggle() -> void:
	if visible:
		close()
	else:
		open()

func open() -> void:
	visible = true
	get_tree().paused = true

func close() -> void:
	visible = false
	get_tree().paused = false

func _on_restart() -> void:
	get_tree().paused = false
	GameState.reset()
	get_tree().reload_current_scene()

func _on_main_menu() -> void:
	get_tree().paused = false
	GameState.reset()
	MusicPlayer.play_title()
	get_tree().change_scene_to_file("res://ui/MainMenu.tscn")

func _refresh_text() -> void:
	title_label.text = Settings.t("pause_title")
	continue_button.text = Settings.t("pause_continue")
	restart_button.text = Settings.t("pause_restart")
	main_menu_button.text = Settings.t("pause_main_menu")
	settings_button.text = Settings.t("pause_settings")
	quit_button.text = Settings.t("pause_quit")
