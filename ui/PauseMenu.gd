class_name PauseMenu
extends CanvasLayer
## Escape menu: continue/restart/quit. Stays interactive while the tree is
## paused since it's the thing driving the pause.

@onready var continue_button: Button = $Panel/VBox/ContinueButton
@onready var restart_button: Button = $Panel/VBox/RestartButton
@onready var quit_button: Button = $Panel/VBox/QuitButton

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	continue_button.pressed.connect(close)
	restart_button.pressed.connect(_on_restart)
	quit_button.pressed.connect(_on_quit)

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

func _on_quit() -> void:
	get_tree().quit()
