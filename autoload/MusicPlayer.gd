extends Node
## Background music: the title theme loops on the menu screens; once the run
## starts, the rest of assets/soundtrack plays in a reshuffled loop. Survives
## scene changes since it's an autoload, so music doesn't restart on popups.

const TITLE_TRACK := "res://assets/soundtrack/viacheslavstarostin-space-ambient-cinematic-music-338203.mp3"

const GAMEPLAY_TRACKS := [
	"res://assets/soundtrack/MyVeryOwnDeadShip.ogg",
	"res://assets/soundtrack/airy.mp3",
	"res://assets/soundtrack/monume-space-ambient-547940.mp3",
	"res://assets/soundtrack/pulse.mp3",
	"res://assets/soundtrack/sector.mp3",
	"res://assets/soundtrack/tunetank-cinematic-space-ambient-music-409240.mp3",
	"res://assets/soundtrack/urgent.mp3",
]

enum Mode { NONE, TITLE, GAMEPLAY }

var _player: AudioStreamPlayer
var _mode: Mode = Mode.NONE
var _shuffled: Array = []
var _shuffle_index: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = AudioStreamPlayer.new()
	_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_player.bus = Settings.MUSIC_BUS
	add_child(_player)
	_player.finished.connect(_on_finished)

func play_title() -> void:
	if _mode == Mode.TITLE:
		return
	_mode = Mode.TITLE
	_play_stream(TITLE_TRACK, true)

func play_gameplay() -> void:
	if _mode == Mode.GAMEPLAY:
		return
	_mode = Mode.GAMEPLAY
	_reshuffle()
	_play_next_gameplay_track()

func _reshuffle() -> void:
	_shuffled = GAMEPLAY_TRACKS.duplicate()
	_shuffled.shuffle()
	_shuffle_index = 0

func _play_next_gameplay_track() -> void:
	if _shuffle_index >= _shuffled.size():
		_reshuffle()
	var path: String = _shuffled[_shuffle_index]
	_shuffle_index += 1
	_play_stream(path, false)

func _play_stream(path: String, loop: bool) -> void:
	var stream = load(path)
	stream.loop = loop
	_player.stream = stream
	_player.play()

func _on_finished() -> void:
	if _mode == Mode.GAMEPLAY:
		_play_next_gameplay_track()
