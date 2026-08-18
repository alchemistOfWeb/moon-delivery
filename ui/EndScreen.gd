class_name EndScreen
extends CanvasLayer
## You Win / Game Over overlay shown once the run ends.

@onready var title_label: Label = $Panel/VBox/TitleLabel
@onready var restart_button: Button = $Panel/VBox/RestartButton
@onready var quit_button: Button = $Panel/VBox/QuitButton

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	restart_button.pressed.connect(_on_restart)
	quit_button.pressed.connect(_on_quit)
	EventBus.game_won.connect(_on_won)
	EventBus.game_over.connect(_on_lost)

func _on_won() -> void:
	title_label.text = "You Win!"
	_show_screen()

func _on_lost(_reason: String) -> void:
	title_label.text = "Game Over"
	_show_screen()

func _show_screen() -> void:
	visible = true
	get_tree().paused = true

func _on_restart() -> void:
	get_tree().paused = false
	GameState.reset()
	get_tree().reload_current_scene()

func _on_quit() -> void:
	get_tree().quit()
