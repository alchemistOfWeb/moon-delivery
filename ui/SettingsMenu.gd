class_name SettingsMenu
extends CanvasLayer
## Language + resolution screen, reused both as a standalone main-menu screen
## and as a PauseMenu overlay. Writes straight through to Settings.gd, which
## persists immediately.

@onready var title_label: Label = $Panel/VBox/TitleLabel
@onready var language_label: Label = $Panel/VBox/LanguageRow/Label
@onready var language_option: OptionButton = $Panel/VBox/LanguageRow/OptionButton
@onready var resolution_label: Label = $Panel/VBox/ResolutionRow/Label
@onready var resolution_option: OptionButton = $Panel/VBox/ResolutionRow/OptionButton
@onready var fullscreen_label: Label = $Panel/VBox/FullscreenRow/Label
@onready var fullscreen_check: CheckButton = $Panel/VBox/FullscreenRow/CheckButton
@onready var music_volume_label: Label = $Panel/VBox/MusicVolumeRow/Label
@onready var music_volume_slider: HSlider = $Panel/VBox/MusicVolumeRow/HSlider
@onready var sfx_volume_label: Label = $Panel/VBox/SfxVolumeRow/Label
@onready var sfx_volume_slider: HSlider = $Panel/VBox/SfxVolumeRow/HSlider
@onready var back_button: Button = $Panel/VBox/BackButton

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	visible = false
	for res in Settings.RESOLUTIONS:
		resolution_option.add_item("%dx%d" % [res.x, res.y])
	language_option.item_selected.connect(_on_language_selected)
	resolution_option.item_selected.connect(_on_resolution_selected)
	fullscreen_check.toggled.connect(_on_fullscreen_toggled)
	music_volume_slider.value_changed.connect(Settings.set_music_volume)
	sfx_volume_slider.value_changed.connect(Settings.set_sfx_volume)
	back_button.pressed.connect(close)
	EventBus.language_changed.connect(_refresh_text)
	_refresh_text()

func open() -> void:
	visible = true
	_sync_from_settings()

func close() -> void:
	visible = false

func _sync_from_settings() -> void:
	language_option.select(0 if Settings.language == Settings.Language.RU else 1)
	resolution_option.select(Settings.resolution_index)
	fullscreen_check.button_pressed = Settings.fullscreen
	music_volume_slider.set_value_no_signal(Settings.music_volume)
	sfx_volume_slider.set_value_no_signal(Settings.sfx_volume)

func _on_language_selected(index: int) -> void:
	Settings.set_language(Settings.Language.RU if index == 0 else Settings.Language.EN)

func _on_resolution_selected(index: int) -> void:
	Settings.set_resolution_index(index)

func _on_fullscreen_toggled(pressed: bool) -> void:
	Settings.set_fullscreen(pressed)

func _refresh_text() -> void:
	title_label.text = Settings.t("settings_title")
	language_label.text = Settings.t("settings_language")
	resolution_label.text = Settings.t("settings_resolution")
	fullscreen_label.text = Settings.t("settings_fullscreen")
	music_volume_label.text = Settings.t("settings_music_volume")
	sfx_volume_label.text = Settings.t("settings_sfx_volume")
	back_button.text = Settings.t("btn_back")
	var lang_selection := language_option.selected
	language_option.clear()
	language_option.add_item(Settings.t("lang_ru"))
	language_option.add_item(Settings.t("lang_en"))
	language_option.select(maxi(lang_selection, 0) if lang_selection >= 0 else (0 if Settings.language == Settings.Language.RU else 1))
