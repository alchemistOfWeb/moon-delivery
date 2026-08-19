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

var language: Language = Language.RU
var resolution_index: int = 1
var fullscreen: bool = true

const STRINGS := {
	"menu_title": {"ru": "Лунная доставка", "en": "Moon Delivery"},
	"menu_start": {"ru": "Начать игру", "en": "Start Game"},
	"menu_settings": {"ru": "Настройки", "en": "Settings"},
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

	"investment_message": {"ru": "В вас инвестировали %s $", "en": "You received a %s $ investment"},
	"btn_ok": {"ru": "ОК", "en": "OK"},

	"rules_title": {"ru": "Правила и управление", "en": "Rules & Controls"},
	"rules_body": {
		"ru": "Цель: снабжай поселения грузом и не давай рейтингу упасть до -50 (проигрыш) - дотяни до 100 и выиграешь.\n\nУправление:\nЛКМ по роверу - выбрать его. ЛКМ по тайлу - отправить выбранный ровер туда.\nПКМ - снять выбор.\nЗажать ЛКМ/ПКМ и двигать мышью - вращать камеру.\nКолесо мыши - зум.\nEsc - меню паузы.\n\nНа поверхности есть зоны риска - при выборе ровера они подсвечиваются на сфере, а наведение на маршрут показывает суммарный шанс потери. Заехав на такую клетку, ровер может быть потерян навсегда вместе с грузом.\n\nДоставка до дедлайна даёт деньги и +1 к рейтингу. Просрочка (красный таймер) денег не лишает, но и рейтинг не поднимает; полностью просроченный заказ и потеря ровера в зоне риска штрафуют рейтинг. Следи за энергией ровера и весом груза - перегруз замедляет.",
		"en": "Goal: keep settlements supplied and don't let your rating drop to -50 (loss) - reach 100 and you win.\n\nControls:\nLeft-click a rover to select it. Left-click a tile to send the selected rover there.\nRight-click to deselect.\nHold left/right mouse and move to orbit the camera.\nMouse wheel to zoom.\nEsc for the pause menu.\n\nThe surface has risk zones - selecting a rover highlights them on the sphere, and hovering a route shows the combined loss chance. Entering one of these tiles can permanently lose the rover along with its cargo.\n\nDelivering before the deadline pays out and gives +1 rating. A late delivery (red timer) still pays, just no rating change; a fully expired order or a rover lost in a risk zone costs rating. Watch rover energy and cargo weight - overloading slows you down.",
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
}

func _ready() -> void:
	_load()
	_apply_display()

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

func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("settings", "language", language)
	cfg.set_value("settings", "resolution_index", resolution_index)
	cfg.set_value("settings", "fullscreen", fullscreen)
	cfg.save(CONFIG_PATH)
