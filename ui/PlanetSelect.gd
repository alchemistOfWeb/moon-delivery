extends Control
## Planet size + difficulty picker between the main menu and Main.tscn.
## Defaults to small/medium - medium and large planets are disabled for now
## (see PlanetSelect.tscn's MediumButton/LargeButton). All 6 buttons are real
## scene nodes with their toggle-group wired in the editor - this script only
## reacts to presses and updates labels, it builds nothing.

@onready var title_label: Label = $VBox/TitleLabel
@onready var planet_label: Label = $VBox/PlanetLabel
@onready var difficulty_label: Label = $VBox/DifficultyLabel
@onready var back_button: Button = $VBox/BottomRow/BackButton
@onready var done_button: Button = $VBox/BottomRow/DoneButton

@onready var planet_buttons: Dictionary = {
	GameState.PlanetSize.SMALL: $VBox/PlanetRow/SmallButton,
	GameState.PlanetSize.MEDIUM: $VBox/PlanetRow/MediumButton,
	GameState.PlanetSize.LARGE: $VBox/PlanetRow/LargeButton,
}
@onready var difficulty_buttons: Dictionary = {
	GameState.Difficulty.LOW: $VBox/DifficultyRow/LowButton,
	GameState.Difficulty.MEDIUM: $VBox/DifficultyRow/MediumButton,
	GameState.Difficulty.HIGH: $VBox/DifficultyRow/HighButton,
}

var _selected_planet: GameState.PlanetSize = GameState.PlanetSize.SMALL
var _selected_difficulty: GameState.Difficulty = GameState.Difficulty.MEDIUM

func _ready() -> void:
	for size in planet_buttons.keys():
		planet_buttons[size].pressed.connect(_on_planet_pressed.bind(size))
	for diff in difficulty_buttons.keys():
		difficulty_buttons[diff].pressed.connect(_on_difficulty_pressed.bind(diff))
	back_button.pressed.connect(func(): get_tree().change_scene_to_file("res://ui/MainMenu.tscn"))
	done_button.pressed.connect(_on_done)
	EventBus.language_changed.connect(_refresh_text)
	_refresh_text()

func _on_planet_pressed(size: GameState.PlanetSize) -> void:
	_selected_planet = size

func _on_difficulty_pressed(diff: GameState.Difficulty) -> void:
	_selected_difficulty = diff

func _on_done() -> void:
	GameState.planet_size = _selected_planet
	GameState.difficulty = _selected_difficulty
	GameState.money = GameState.start_money()
	get_tree().change_scene_to_file("res://Main.tscn")

func _refresh_text() -> void:
	title_label.text = Settings.t("planet_select_title")
	planet_label.text = Settings.t("planet_label")
	difficulty_label.text = Settings.t("difficulty_label")
	back_button.text = Settings.t("btn_back")
	done_button.text = Settings.t("btn_done")
	planet_buttons[GameState.PlanetSize.SMALL].text = Settings.t("planet_small")
	planet_buttons[GameState.PlanetSize.MEDIUM].text = Settings.t("planet_medium")
	planet_buttons[GameState.PlanetSize.LARGE].text = Settings.t("planet_large")
	difficulty_buttons[GameState.Difficulty.LOW].text = Settings.t("difficulty_low")
	difficulty_buttons[GameState.Difficulty.MEDIUM].text = Settings.t("difficulty_medium")
	difficulty_buttons[GameState.Difficulty.HIGH].text = Settings.t("difficulty_high")
