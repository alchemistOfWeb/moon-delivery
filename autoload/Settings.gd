extends Node
## Persisted user preferences (language, resolution) plus the ru/en string table.
## Deliberately separate from GameState: settings must survive "start over", so
## GameState.reset() never touches this autoload.

const CONFIG_PATH := "user://settings.cfg"

enum Language { RU, EN }

const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1366, 768),
	Vector2i(1440, 900),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
]

const MUSIC_BUS := "Music"
const SFX_BUS := "SFX"

var language: Language = Language.RU
var resolution_index: int = 1
var fullscreen: bool = true
var music_volume: float = 0.8 ## linear 0..1, see _apply_volumes()
var sfx_volume: float = 0.8

const STRINGS := {
	"menu_title": {"ru": "Лунная доставка", "en": "Moon Delivery"},
	"menu_start": {"ru": "Начать игру", "en": "Start Game"},
	"menu_settings": {"ru": "Настройки", "en": "Settings"},
	"menu_credits": {"ru": "Титры", "en": "Credits"},
	"menu_quit": {"ru": "Выйти", "en": "Quit"},

	"planet_select_title": {"ru": "Выбор планеты", "en": "Select Planet"},
	"planet_label": {"ru": "Планета", "en": "Planet"},
	"difficulty_label": {"ru": "Сложность", "en": "Difficulty"},
	"planet_small": {"ru": "Маленькая", "en": "Small"},
	"planet_medium": {"ru": "Средняя", "en": "Medium"},
	"planet_large": {"ru": "Большая", "en": "Large"},
	"difficulty_low": {"ru": "Низкая", "en": "Low"},
	"difficulty_medium": {"ru": "Средняя", "en": "Medium"},
	"difficulty_high": {"ru": "Высокая", "en": "High"},
	"btn_done": {"ru": "Готово", "en": "Done"},
	"btn_back": {"ru": "Вернуться", "en": "Back"},

	"settings_title": {"ru": "Настройки", "en": "Settings"},
	"settings_language": {"ru": "Язык", "en": "Language"},
	"settings_resolution": {"ru": "Разрешение", "en": "Resolution"},
	"settings_fullscreen": {"ru": "Полноэкранный режим", "en": "Fullscreen"},
	"settings_music_volume": {"ru": "Громкость музыки", "en": "Music Volume"},
	"settings_sfx_volume": {"ru": "Громкость звуков", "en": "SFX Volume"},
	"lang_ru": {"ru": "Русский", "en": "Russian"},
	"lang_en": {"ru": "Английский", "en": "English"},

	"hud_money": {"ru": "Деньги: %s", "en": "Money: %s"},
	"hud_rating": {"ru": "Рейтинг: %s", "en": "Rating: %s"},
	"toast_route_unreachable": {"ru": "Маршрут недоступен: место отрезано непроходимой местностью", "en": "Route unreachable: cut off by impassable terrain"},
	"toast_rover_lost": {"ru": "Ровер потерян в опасной зоне!", "en": "Rover lost in a danger zone!"},
	"toast_energy_depleted": {"ru": "Ровер потерян: закончилась энергия!", "en": "Rover lost: out of energy!"},

	"status_at_base": {"ru": "На базе", "en": "At base"},
	"status_moving": {"ru": "В пути", "en": "En route"},
	"status_stopped": {"ru": "Стоит", "en": "Stopped"},
	"status_in_settlement": {"ru": "В поселении", "en": "In settlement"},
	"btn_inventory": {"ru": "Инвентарь", "en": "Inventory"},
	"slots_full": {"ru": "Слоты заполнены", "en": "Slots full"},

	"shop_title": {"ru": "Купить ровер", "en": "Buy Rover"},
	"shop_stats": {"ru": "Скорость %d · разряд %.1f%%/с · груз %d кг", "en": "Speed %d · drain %.1f%%/s · cargo %d kg"},
	"shop_cost": {"ru": "%s₽", "en": "%s cr"},

	"inventory_title": {"ru": "Инвентарь: %s", "en": "Inventory: %s"},
	"inventory_weight": {"ru": "Вес: %.0f / %d кг", "en": "Weight: %.0f / %d kg"},
	"inventory_speed": {"ru": "Скорость: %.1f", "en": "Speed: %.1f"},
	"inventory_energy": {"ru": "Энергия: %.1f%%", "en": "Energy: %.1f%%"},
	"inventory_cost_pay": {"ru": "К оплате: -%s₽", "en": "To pay: -%s cr"},
	"inventory_cost_refund": {"ru": "Возврат: +%s₽", "en": "Refund: +%s cr"},
	"inventory_cost_none": {"ru": "К оплате: 0₽", "en": "To pay: 0 cr"},

	"pause_title": {"ru": "Пауза", "en": "Paused"},
	"pause_continue": {"ru": "Продолжить", "en": "Continue"},
	"pause_restart": {"ru": "Начать заново", "en": "Restart"},
	"pause_main_menu": {"ru": "Выйти в главное меню", "en": "Exit to Main Menu"},
	"pause_settings": {"ru": "Настройки", "en": "Settings"},
	"pause_quit": {"ru": "Выйти", "en": "Quit"},

	"end_good_game": {"ru": "Good Game", "en": "Good Game"},
	"end_congratulations": {"ru": "Congratulations!", "en": "Congratulations!"},
	"end_restart": {"ru": "Начать заново", "en": "Restart"},
	"end_main_menu": {"ru": "Выйти в главное меню", "en": "Exit to Main Menu"},
	"end_settings": {"ru": "Настройки", "en": "Settings"},
	"end_quit": {"ru": "Выйти", "en": "Quit"},

	"risk_total": {"ru": "Общий риск: %d%%", "en": "Total risk: %d%%"},

	"terrain_mountain": {"ru": "Горы", "en": "Mountains"},
	"terrain_tall_mountains": {"ru": "Высокие горы", "en": "Tall mountains"},
	"terrain_craters": {"ru": "Кратеры", "en": "Craters"},
	"terrain_big_crater": {"ru": "Большой кратер", "en": "Big crater"},
	"terrain_bugs_red": {"ru": "Космические жуки (красные)", "en": "Space bugs (red)"},
	"terrain_bugs_yellow": {"ru": "Космические жуки (жёлтые)", "en": "Space bugs (yellow)"},
	"terrain_bugs_purple": {"ru": "Космические жуки (фиолетовые)", "en": "Space bugs (purple)"},

	"investment_message": {"ru": "В вас инвестировали %s $", "en": "You received a %s $ investment"},
	"btn_ok": {"ru": "ОК", "en": "OK"},

	"rules_title": {"ru": "Правила и управление", "en": "Rules & Controls"},
	"rules_body": {
		"ru": "Цель: снабжай поселения грузом и не давай рейтингу упасть до -50 (проигрыш) - дотяни до 100 и выиграешь.\n\nУправление:\nЛКМ по роверу - выбрать его. ЛКМ по тайлу - отправить выбранный ровер туда.\nЛКМ по тайлу, пока ровер уже едет, - перенаправить его: он доедет до ближайшей клетки и с неё свернёт на новый маршрут.\nShift+ЛКМ - добавить ещё одну точку маршрута в очередь после текущей цели; можно повторять сколько угодно раз.\nПКМ - снять выбор.\nЗажать ЛКМ/ПКМ и двигать мышью - вращать камеру.\nКолесо мыши - зум.\nEsc - меню паузы.\n\nНа поверхности есть зоны риска - при выборе ровера они подсвечиваются на сфере, а наведение на маршрут показывает суммарный шанс потери. Заехав на такую клетку, ровер может быть потерян навсегда вместе с грузом.\n\nДоставка до дедлайна даёт деньги и +1 к рейтингу. Просрочка (красный таймер) денег не лишает, но и рейтинг не поднимает; полностью просроченный заказ и потеря ровера в зоне риска штрафуют рейтинг. Следи за энергией ровера и весом груза - перегруз замедляет.",
		"en": "Goal: keep settlements supplied and don't let your rating drop to -50 (loss) - reach 100 and you win.\n\nControls:\nLeft-click a rover to select it. Left-click a tile to send the selected rover there.\nLeft-click a tile while the rover is already moving to reroute it: it finishes reaching the nearest hex, then bends onto the new route from there.\nShift+left-click to queue another destination after the current one - repeat as many times as you like.\nRight-click to deselect.\nHold left/right mouse and move to orbit the camera.\nMouse wheel to zoom.\nEsc for the pause menu.\n\nThe surface has risk zones - selecting a rover highlights them on the sphere, and hovering a route shows the combined loss chance. Entering one of these tiles can permanently lose the rover along with its cargo.\n\nDelivering before the deadline pays out and gives +1 rating. A late delivery (red timer) still pays, just no rating change; a fully expired order or a rover lost in a risk zone costs rating. Watch rover energy and cargo weight - overloading slows you down.",
	},
	"rules_start": {"ru": "Понятно, начать", "en": "Got it, start"},

	"item_oxygen": {"ru": "Кислород", "en": "Oxygen"},
	"item_water": {"ru": "Вода", "en": "Water"},
	"item_food": {"ru": "Еда", "en": "Food"},
	"item_parts": {"ru": "Запчасти", "en": "Parts"},
	"item_tools": {"ru": "Инструменты", "en": "Tools"},
	"unit_kg": {"ru": "кг", "en": "kg"},

	"rover_scout": {"ru": "Разведчик", "en": "Scout"},
	"rover_hauler": {"ru": "Тягач", "en": "Hauler"},
	"rover_heavy": {"ru": "Тяжёлый тягач", "en": "Heavy Hauler"},

	"credits_title": {"ru": "Титры", "en": "Credits"},
	"credits_body": {
		"ru": "Разработка: Nikita Kuznetsov\n\nИспользованные материалы:\n\nKenney (Space Kit) — CC0\nkenney.nl\n\n50+ Monsters Pack 3D — CC0\n\nНабор курсоров «Orange» — CC BY, автор DarzsBalArp\nrw-designer.com/cursor-set/orange-7",
		"en": "Developed by: Nikita Kuznetsov\n\nAssets used:\n\nKenney (Space Kit) — CC0\nkenney.nl\n\n50+ Monsters Pack 3D — CC0\n\n\"Orange\" cursor set — CC BY, by DarzsBalArp\nrw-designer.com/cursor-set/orange-7",
	},
}

func _ready() -> void:
	_ensure_bus(MUSIC_BUS)
	_ensure_bus(SFX_BUS)
	_load()
	_apply_display()
	_apply_volumes()

## MusicPlayer/SfxPlayer route their AudioStreamPlayers through these buses
## so the two volume sliders can be controlled independently - the project
## has no custom bus layout, so create them once here if missing.
func _ensure_bus(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) != -1:
		return
	var idx := AudioServer.bus_count
	AudioServer.add_bus(idx)
	AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, "Master")

## Translates `key`, formatting with `params` via String.format-style `%` if given.
func t(key: String, params: Array = []) -> String:
	var entry: Dictionary = STRINGS.get(key, {})
	var lang_key := "ru" if language == Language.RU else "en"
	var s: String = entry.get(lang_key, key)
	if params.is_empty():
		return s
	return s % params

func set_language(lang: Language) -> void:
	if language == lang:
		return
	language = lang
	_save()
	EventBus.language_changed.emit()

func set_resolution_index(idx: int) -> void:
	resolution_index = clampi(idx, 0, RESOLUTIONS.size() - 1)
	_apply_display()
	_save()

func set_fullscreen(value: bool) -> void:
	if fullscreen == value:
		return
	fullscreen = value
	_apply_display()
	_save()

func set_music_volume(value: float) -> void:
	music_volume = clampf(value, 0.0, 1.0)
	_apply_volumes()
	_save()

func set_sfx_volume(value: float) -> void:
	sfx_volume = clampf(value, 0.0, 1.0)
	_apply_volumes()
	_save()

func _apply_volumes() -> void:
	_apply_bus_volume(MUSIC_BUS, music_volume)
	_apply_bus_volume(SFX_BUS, sfx_volume)

func _apply_bus_volume(bus_name: String, volume: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	AudioServer.set_bus_mute(idx, volume <= 0.0001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(volume, 0.0001)))

func _apply_display() -> void:
	var window := get_window()
	window.mode = Window.MODE_FULLSCREEN if fullscreen else Window.MODE_WINDOWED
	## Set regardless of fullscreen: harmless while fullscreen (a fullscreen
	## window ignores size), but means the size is already correct the moment
	## you switch to windowed instead of needing a second change to "kick" it.
	window.size = RESOLUTIONS[resolution_index]
	if not fullscreen:
		window.move_to_center()

func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) != OK:
		return
	language = cfg.get_value("settings", "language", Language.RU) as Language
	resolution_index = cfg.get_value("settings", "resolution_index", 1) as int
	fullscreen = cfg.get_value("settings", "fullscreen", true) as bool
	music_volume = cfg.get_value("settings", "music_volume", 0.8) as float
	sfx_volume = cfg.get_value("settings", "sfx_volume", 0.8) as float

func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("settings", "language", language)
	cfg.set_value("settings", "resolution_index", resolution_index)
	cfg.set_value("settings", "music_volume", music_volume)
	cfg.set_value("settings", "sfx_volume", sfx_volume)
	cfg.set_value("settings", "fullscreen", fullscreen)
	cfg.save(CONFIG_PATH)
