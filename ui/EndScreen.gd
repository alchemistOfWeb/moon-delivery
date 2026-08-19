class_name EndScreen
extends CanvasLayer
## "Good Game" (rating <= -50) / "Congratulations!" (rating >= 100, plus a
## confetti burst) overlay shown once the run ends.

@onready var title_label: Label = $Panel/VBox/TitleLabel
@onready var restart_button: Button = $Panel/VBox/RestartButton
@onready var main_menu_button: Button = $Panel/VBox/MainMenuButton
@onready var settings_button: Button = $Panel/VBox/SettingsButton
@onready var quit_button: Button = $Panel/VBox/QuitButton
@onready var settings_menu: SettingsMenu = $SettingsMenu
@onready var confetti: GPUParticles2D = $Confetti

var _won: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	restart_button.pressed.connect(_on_restart)
	main_menu_button.pressed.connect(_on_main_menu)
	settings_button.pressed.connect(settings_menu.open)
	quit_button.pressed.connect(func(): get_tree().quit())
	EventBus.game_won.connect(_on_won)
	EventBus.game_over.connect(_on_lost)
	EventBus.language_changed.connect(_refresh_text)

func _on_won() -> void:
	_won = true
	confetti.restart()
	confetti.emitting = true
	_show_screen()

func _on_lost() -> void:
	_won = false
	_show_screen()

func _show_screen() -> void:
	_refresh_text()
	visible = true
	get_tree().paused = true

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
	title_label.text = Settings.t("end_congratulations") if _won else Settings.t("end_good_game")
	restart_button.text = Settings.t("end_restart")
	main_menu_button.text = Settings.t("end_main_menu")
	settings_button.text = Settings.t("end_settings")
	quit_button.text = Settings.t("end_quit")
