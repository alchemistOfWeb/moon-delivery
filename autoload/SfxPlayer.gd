extends Node
## One-shot sound effects, played through a small round-robin pool of
## AudioStreamPlayers so overlapping triggers (two deliveries the same
## frame, a reroute right after a select click, ...) don't cut each other off.

const SOUNDS := {
	"select": "res://assets/sound/phaserUp5.ogg",
	"dispatch": "res://assets/sound/spaceEngineSmall_004.ogg",
	"delivery": "res://assets/sound/pepSound2.ogg",
	"lost": "res://assets/sound/spaceTrash1.ogg",
	"investment": "res://assets/sfx/investment_ping.wav",
	"error": "res://assets/sfx/route_unreachable.wav",
}

const POOL_SIZE := 6
## spaceEngineSmall_004 is a 5s clip - only the first second is used, with a
## fade-out into the cutoff so it doesn't just chop off mid-note.
const DISPATCH_MAX_DURATION_SEC := 1.0
const DISPATCH_FADE_OUT_SEC := 0.4

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _fade_tweens: Array = [] ## one slot per player - null or an in-flight fade-out Tween

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for key in SOUNDS.keys():
		_streams[key] = load(SOUNDS[key])
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		p.bus = Settings.SFX_BUS
		add_child(p)
		_players.append(p)
		_fade_tweens.append(null)

	EventBus.rover_selected.connect(func(_r): play("select"))
	EventBus.rover_dispatched.connect(func(_r): play("dispatch", DISPATCH_MAX_DURATION_SEC, DISPATCH_FADE_OUT_SEC))
	EventBus.order_delivered.connect(func(_order, _rover, _reward, _on_time): play("delivery"))
	EventBus.rover_lost.connect(func(_r, _reason): play("lost"))
	EventBus.investment_received.connect(func(_amount): play("investment"))
	EventBus.route_unreachable.connect(func(_r): play("error"))

var _next_player: int = 0

## `max_duration_sec` (if > 0) caps how much of the clip is actually heard,
## regardless of its real length - useful for a long source file you only
## want a snippet of. `fade_out_sec` tweens the volume down to silent over
## the tail of that (possibly capped) duration instead of cutting off hard.
func play(key: String, max_duration_sec: float = 0.0, fade_out_sec: float = 0.0) -> void:
	var stream: AudioStream = _streams.get(key)
	if stream == null:
		return
	var idx := _next_player
	_next_player = (_next_player + 1) % _players.size()
	var player: AudioStreamPlayer = _players[idx]

	var old_tween: Tween = _fade_tweens[idx]
	if old_tween:
		old_tween.kill()
		_fade_tweens[idx] = null

	player.volume_db = 0.0
	player.stream = stream
	player.play()

	var play_duration: float = stream.get_length()
	if max_duration_sec > 0.0:
		play_duration = minf(play_duration, max_duration_sec)
	if play_duration >= stream.get_length() and fade_out_sec <= 0.0:
		return # plays out naturally, nothing to schedule

	var fade: float = minf(fade_out_sec, play_duration)
	var tween := create_tween()
	if fade > 0.0:
		tween.tween_interval(maxf(0.0, play_duration - fade))
		tween.tween_property(player, "volume_db", -40.0, fade)
	else:
		tween.tween_interval(play_duration)
	tween.tween_callback(player.stop)
	_fade_tweens[idx] = tween
